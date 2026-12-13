#!/usr/bin/env python3
"""Cuts the App Store app previews from the recordings capture.sh makes.

The footage is the app's own self-driving walkthrough (Scene.preview in
main_demo.dart). This script trims it, places it in the same frame the
screenshots use and fades a headline in for each beat.

Output follows Apple's app preview specifications
(https://developer.apple.com/help/app-store-connect/reference/app-preview-specifications):
H.264 High at level 4.0, 30 fps, yuv420p, about 10 Mbps, 15 to 30 seconds,
with a silent stereo AAC track, at the one size each display class accepts.

    tool/store_screenshots/preview.py
"""
import pathlib
import shutil
import subprocess
import sys
import tempfile
import urllib.parse

import compose

FFMPEG = shutil.which("ffmpeg") or "/opt/homebrew/bin/ffmpeg"
FFPROBE = shutil.which("ffprobe") or "/opt/homebrew/bin/ffprobe"

NAME = "01-offline-sos-walkthrough"
LENGTH = 24.0   # seconds; Apple accepts 15 to 30
POSTER_AT = 6.0  # the SOS bubble with its coordinates and Open in Maps
FADE = 0.3

# Seconds into the walkthrough at which each headline comes in. These follow
# the schedule in main_demo.dart (_playPreview): change both together.
BEATS = [
    (0.0, "Works with|no internet"),
    (4.4, "An SOS that|shows where"),
    (9.7, "Text 119 and|signal rescuers"),
    (15.0, "Trapped?|Help them find you"),
    (19.5, "See who is|within reach"),
]

# folder -> canvas Apple accepts for the class, the recording it is cut
# from, where the footage sits on the canvas and the screen corner radius.
PREVIEWS = {
    "iPhone-6.9in": dict(w=886, h=1920, raw="iphone-large", vh=1480, y=372, r=74, bezel=14),
    "iPhone-6.3in": dict(w=886, h=1920, raw="iphone-medium", vh=1480, y=372, r=74, bezel=14),
    # The iPad status bar shows the date, which simctl cannot hide and Apple
    # advises against in a preview, so the strip is cropped off the footage.
    "iPad-13in": dict(w=1200, h=1600, raw="ipad-13", vh=1196, y=340, r=26, bezel=16, crop_top=64),
}


def probe(path, entries, stream="v:0"):
    out = subprocess.run(
        [FFPROBE, "-v", "error", "-select_streams", stream, "-show_entries", entries,
         "-of", "default=nw=1", str(path)], capture_output=True, text=True, check=True).stdout
    return dict(line.split("=", 1) for line in out.splitlines() if "=" in line)


def layer(tmp, name, width, height, transparent=False, **query):
    """Renders one preview_frame.html layer to a PNG."""
    target = pathlib.Path(tmp) / f"{name}.png"
    url = (compose.TOOL / "preview_frame.html").as_uri() + "?" + urllib.parse.urlencode(query)
    subprocess.run(
        [compose.CHROME, "--headless", f"--screenshot={target}", f"--window-size={width},{height}",
         "--hide-scrollbars", "--force-device-scale-factor=1", "--allow-file-access-from-files",
         "--virtual-time-budget=5000", f"--user-data-dir={tmp}/profile",
         *(["--default-background-color=00000000"] if transparent else []), url],
        capture_output=True, check=True)
    return target


def cut(lang, folder, spec, fonts):
    raw = compose.RAW / spec["raw"] / lang
    movie, offset = raw / "preview.mov", raw / "preview.offset"
    if not movie.exists():
        print(f"No recording for {folder} ({movie}); skipped", file=sys.stderr)
        return None
    start = float(offset.read_text())
    source = probe(movie, "stream=width,height:format=duration")
    # simctl stops writing frames once the screen is still, so a recording
    # can end before the capture did. The last frame is held to fill the cut.
    if float(source["duration"]) < start + BEATS[-1][0] + 2:
        sys.exit(f"{movie} ends before the last beat: record it again")

    w, h, vh = spec["w"], spec["h"], spec["vh"]
    crop_top = spec.get("crop_top", 0)
    vw = round(vh * int(source["width"]) / (int(source["height"]) - crop_top) / 2) * 2
    geometry = dict(w=w, h=h, x=(w - vw) // 2, y=spec["y"], vw=vw, vh=vh,
                    r=spec["r"], bezel=spec["bezel"])
    if fonts:
        geometry["fonts"] = fonts

    target = compose.STORE / "previews" / lang / folder / f"{NAME}_{w}x{h}.mp4"
    target.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        base = layer(tmp, "base", w, h, layer="base", **geometry)
        mask = layer(tmp, "mask", vw, vh, layer="mask", **geometry)
        inputs = ["-ss", f"{start:.3f}", "-t", str(LENGTH), "-i", str(movie),
                  "-loop", "1", "-t", str(LENGTH), "-i", str(base), "-i", str(mask)]
        graph = [f"[0:v]fps=30,tpad=stop_mode=clone:stop_duration={LENGTH},crop=iw:ih-{crop_top}:0:{crop_top},scale={vw}:{vh}:flags=lanczos,format=rgba[footage]",
                 "[2:v]format=gray[shape]",
                 "[footage][shape]alphamerge[screen]",
                 f"[1:v][screen]overlay={geometry['x']}:{geometry['y']}[v0]"]
        ends = [at for at, _ in BEATS[1:]] + [LENGTH + FADE]
        for i, ((at, headline), end) in enumerate(zip(BEATS, ends)):
            caption = layer(tmp, f"caption{i}", w, h, transparent=True,
                            layer="caption", h1=headline, **geometry)
            inputs += ["-loop", "1", "-t", str(LENGTH), "-i", str(caption)]
            fade_in = f"fade=in:st={at}:d={FADE}:alpha=1," if at > 0 else ""
            graph.append(f"[{i + 3}:v]format=rgba,{fade_in}"
                         f"fade=out:st={end - FADE}:d={FADE}:alpha=1[c{i}]")
            graph.append(f"[v{i}][c{i}]overlay=shortest=1[v{i + 1}]")
        graph.append(f"[v{len(BEATS)}]format=yuv420p[out]")

        subprocess.run(
            [FFMPEG, "-v", "error", "-y", *inputs,
             "-f", "lavfi", "-t", str(LENGTH), "-i", "anullsrc=channel_layout=stereo:sample_rate=48000",
             "-filter_complex", ";".join(graph), "-map", "[out]", "-map", f"{len(BEATS) + 3}:a",
             "-c:v", "libx264", "-profile:v", "high", "-level:v", "4.0", "-preset", "slow",
             "-b:v", "10M", "-maxrate", "12M", "-bufsize", "20M", "-r", "30",
             "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709",
             "-c:a", "aac", "-b:a", "256k", "-movflags", "+faststart", "-t", str(LENGTH), str(target)],
            check=True)

    poster = target.with_name(f"{NAME}_{w}x{h}_poster.png")
    subprocess.run([FFMPEG, "-v", "error", "-y", "-ss", str(POSTER_AT), "-i", str(target),
                    "-frames:v", "1", "-update", "1", str(poster)], check=True)
    verify(target, w, h)
    return target


def verify(path, w, h):
    video = probe(path, "stream=codec_name,profile,level,width,height,pix_fmt,r_frame_rate:format=duration")
    audio = probe(path, "stream=codec_name,channels,sample_rate", "a:0")
    megabytes = path.stat().st_size / 1e6
    want = dict(codec_name="h264", profile="High", level="40", width=str(w), height=str(h),
                pix_fmt="yuv420p", r_frame_rate="30/1")
    wrong = {k: video.get(k) for k, v in want.items() if video.get(k) != v}
    if audio.get("codec_name") != "aac" or audio.get("channels") != "2":
        wrong["audio"] = audio
    if not 15 <= float(video["duration"]) <= 30:
        wrong["duration"] = video["duration"]
    if megabytes > 500:
        wrong["size"] = megabytes
    if wrong:
        sys.exit(f"{path}: outside the app preview spec: {wrong}")
    print(f"{path.relative_to(compose.STORE)}  {w}x{h} h264 High@4.0 30 fps "
          f"{float(video['duration']):.1f}s {megabytes:.1f} MB, stereo AAC")


def write_gallery(made):
    cards = []
    for lang, folder, path in made:
        rel = path.relative_to(compose.STORE / "previews").as_posix()
        poster = rel.replace(".mp4", "_poster.png")
        cards.append(
            f'<figure><video controls muted playsinline preload="metadata" poster="{poster}" src="{rel}"></video>'
            f'<figcaption><strong>{folder}</strong><span>{path.name}</span>'
            f'<span><a download href="{rel}">Download video</a> · '
            f'<a download href="{poster}">Download poster</a></span></figcaption></figure>')
    (compose.STORE / "previews" / "index.html").write_text(f"""<!doctype html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>재난톡 App Store previews</title>
<style>{compose.GALLERY_CSS}
  figure {{ flex: 0 0 260px; }}
  video {{ display: block; width: 100%; height: auto; border-radius: 10px; border: 1px solid #CFC8C6; background: #000; }}
</style></head><body>
<h1>재난톡 App Store previews</h1>
<p class="lede">English. H.264 High, 30 fps, {LENGTH:.0f} seconds, silent stereo AAC track. Set the poster frame to
{POSTER_AT:.1f} s in App Store Connect; the poster PNG beside each video is that frame.
The iPhone file is the same size for every iPhone display class. See <a href="../README.txt">README.txt</a>
for the slot each folder goes into, and <a href="../screenshots/">the screenshots</a>.</p>
<div class="row">{"".join(cards)}</div>
</body></html>
""", encoding="utf-8")


def main():
    fonts = compose.ensure_fonts()
    made = []
    for lang in compose.PREVIEW_LANGS:
        for folder, spec in PREVIEWS.items():
            path = cut(lang, folder, spec, fonts)
            if path:
                made.append((lang, folder, path))
    if not made:
        sys.exit("No recordings found; run capture.sh first")
    write_gallery(made)
    compose.write_readme()
    print(f"Gallery: {compose.STORE / 'previews' / 'index.html'}")


if __name__ == "__main__":
    main()
