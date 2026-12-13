#!/usr/bin/env python3
"""Composes the App Store frames from the raw captures.

Each image is frame.html rendered by headless Chrome at the exact store
size, then flattened to an RGB PNG (App Store Connect rejects alpha).
Also writes the gallery (index.html) and one zip per language and size.

    tool/store_screenshots/compose.py               # everything
    tool/store_screenshots/compose.py iPhone-6.3    # filter by substring

Environment: LANGS (default "en"; "en ko" adds Korean), STORE (output
folder, default docs/appstore/재난톡 in this repo).
"""
import html
import os
import pathlib
import shutil
import subprocess
import sys
import tempfile
import urllib.parse
import urllib.request

TOOL = pathlib.Path(__file__).resolve().parent
REPO = TOOL.parent.parent
STORE = pathlib.Path(os.environ.get("STORE") or REPO / "docs" / "appstore" / "재난톡").resolve()
OUT = STORE / "screenshots"
RAW = pathlib.Path(os.environ.get("RAW") or OUT / "_raw")
FONTS = REPO / "build" / "store_screenshots" / "fonts"
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"

FONT_URL = ("https://cdn.jsdelivr.net/gh/orioncactus/pretendard@v1.3.9/"
            "packages/pretendard/dist/web/static/woff2/Pretendard-{}.woff2")
FONT_WEIGHTS = ["Black", "ExtraBold", "SemiBold", "Medium"]

# folder name -> canvas size, raw capture class, frame shape, device width
# as a fraction of the canvas, and a note for the gallery.
SIZES = {
    "iPhone-6.3in": dict(
        w=1206, h=2622, raw="iphone-medium", device="iphone", dw=0.84,
        label="iPhone, Dynamic Island (medium)", note="Required. Captured on iPhone 17 Pro.",
        slot='iPhone 6.3" Display. Required.'),
    "iPhone-6.9in": dict(
        w=1320, h=2868, raw="iphone-large", device="iphone", dw=0.84,
        label="iPhone, Dynamic Island (large)", note="Captured on iPhone 17 Pro Max.",
        slot='iPhone 6.9" Display.'),
    "iPhone-Duo-outer": dict(
        w=1398, h=2034, raw="iphone-medium", device="iphone", dw=0.60,
        label="iPhone Duo, outer display",
        slot="iPhone Duo, outer display. Provisional, see below.",
        note="Provisional: no iPhone Duo simulator runtime was installed, "
             "so this reuses the iPhone 17 Pro capture."),
    "iPhone-Duo-inner": dict(
        w=2007, h=2853, raw="ipad-13", device="ipad", dw=0.84, tablet=True,
        label="iPhone Duo, inner display",
        slot="iPhone Duo, inner display. Provisional, see below.",
        note="Provisional: no iPhone Duo simulator runtime was installed, "
             "so this reuses the iPad 13-inch capture."),
    "iPad-13in": dict(
        w=2064, h=2752, raw="ipad-13", device="ipad", dw=0.84, tablet=True,
        label="iPad 13-inch", note="Required for iPad. Captured on iPad Pro 13-inch (M5).",
        slot='iPad 13" Display. Required because the app runs on iPad.'),
}

# Prefer a real Duo capture once capture.sh can make one.
DUO_RAW = "iphone-duo"

# Order matters: the first three show in search results.
#
# "tablet" overrides the device placement on tablet-shaped captures. The
# iPad layout is the phone layout on a much wider screen, so at 84% width
# its text is half the size it is in the phone frames. Where the content
# that matters sits on the left, the device is drawn larger than the canvas
# and cropped instead.
FRAMES = [
    dict(scene="emergency", name="01-sos-with-location", layout="top",
         tablet=dict(dw=1.3, anchor="left"),
         ko=("SOS에 위치가|함께 옵니다", "받은 좌표는 지도 앱에서 바로 열립니다"),
         en=("An SOS that|shows where", "Coordinates open straight in your maps app.")),
    dict(scene="home", name="02-offline-channels", layout="top",
         tablet=dict(dw=1.3, anchor="left"),
         ko=("인터넷 없이도|연결됩니다", "기지국도 서버도 없이, 블루투스만으로"),
         en=("Works with|no internet", "No cell towers, no servers. Just Bluetooth.")),
    dict(scene="tools", name="03-text-119-and-rescue-tools", layout="bottom",
         ko=("119 문자 신고와|구조 신호", "SOS를 보낸 뒤 바로 쓰는 긴급 도구"),
         en=("Text 119 and|signal rescuers", "Emergency tools, right after you send an SOS.")),
    dict(scene="dm", name="04-encrypted-direct-message", layout="top",
         ko=("둘만 읽는|암호화 메시지", "1:1 대화는 종단간 암호화로 보호됩니다"),
         en=("Messages only|you two can read", "Direct messages are end-to-end encrypted.")),
    dict(scene="peers", name="05-nearby-people", layout="top",
         ko=("주변 사람이|한눈에 보입니다", "신호 세기와 추정 거리를 함께 표시합니다"),
         en=("See who is|within reach", "Signal strength and estimated distance for each person.")),
    dict(scene="findmeDark", name="06-find-me-signal", layout="full",
         ko=("갇혔을 때|나를 찾는 신호", "큰 사이렌과 밝은 화면으로 위치를 알립니다"),
         en=("Trapped?|Help them find you", "A loud siren and a bright screen mark where you are.")),
]
LANG_NAMES = {"en": "English", "ko": "한국어"}
LANGS = {lang: LANG_NAMES[lang] for lang in os.environ.get("LANGS", "en").split()}
PREVIEW_LANGS = ["en"]


def file_name(frame, size):
    return f"{frame['name']}_{size['w']}x{size['h']}.png"


def ensure_fonts():
    """Fetches Pretendard (OFL) once. Returns its file URL, or None when
    offline, in which case frame.html falls back to Apple SD Gothic Neo."""
    FONTS.mkdir(parents=True, exist_ok=True)
    try:
        for weight in FONT_WEIGHTS:
            target = FONTS / f"Pretendard-{weight}.woff2"
            if not target.exists():
                urllib.request.urlretrieve(FONT_URL.format(weight), target)
    except OSError as error:
        print(f"Pretendard not available ({error}); using the system font", file=sys.stderr)
        return None
    return FONTS.as_uri()


def image_size(path):
    out = subprocess.run(["sips", "-g", "pixelWidth", "-g", "pixelHeight", "-g", "hasAlpha", str(path)],
                         capture_output=True, text=True, check=True).stdout
    fields = dict(line.strip().split(": ") for line in out.splitlines() if ": " in line)
    return int(fields["pixelWidth"]), int(fields["pixelHeight"]), fields["hasAlpha"]


def flatten(src, dst):
    """Rewrites src as an opaque sRGB PNG. A BMP round trip drops the alpha
    channel without recompressing the pixels."""
    with tempfile.TemporaryDirectory() as tmp:
        bmp = pathlib.Path(tmp) / "frame.bmp"
        subprocess.run(["sips", "-s", "format", "bmp", str(src), "--out", str(bmp)],
                       capture_output=True, check=True)
        subprocess.run(["sips", "-s", "format", "png", "-m",
                        "/System/Library/ColorSync/Profiles/sRGB Profile.icc",
                        str(bmp), "--out", str(dst)], capture_output=True, check=True)


def render(lang, size_key, size, frame, fonts):
    raw_class = size["raw"]
    device, dw, anchor = size["device"], size["dw"], "center"
    if "duo" in size_key and (RAW / DUO_RAW / lang / f"{frame['scene']}.png").exists():
        raw_class, device, dw = DUO_RAW, "iphone", 0.84
    elif size.get("tablet") and "tablet" in frame:
        dw = frame["tablet"]["dw"]
        anchor = frame["tablet"].get("anchor", "center")
    shot = RAW / raw_class / lang / f"{frame['scene']}.png"
    if not shot.exists():
        sys.exit(f"Missing raw capture {shot}; run capture.sh first")

    headline, sub = frame[lang]
    query = dict(w=size["w"], h=size["h"], shot=shot.as_uri(), device=device, dw=dw, anchor=anchor,
                 layout=frame["layout"], lang=lang, h1=headline, sub=sub)
    if fonts:
        query["fonts"] = fonts
    url = (TOOL / "frame.html").as_uri() + "?" + urllib.parse.urlencode(query)

    target = OUT / lang / size_key / file_name(frame, size)
    target.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        rendered = pathlib.Path(tmp) / "frame.png"
        subprocess.run(
            [CHROME, "--headless", f"--screenshot={rendered}",
             f"--window-size={size['w']},{size['h']}", "--hide-scrollbars",
             "--force-device-scale-factor=1", "--allow-file-access-from-files",
             "--virtual-time-budget=5000", f"--user-data-dir={tmp}/profile", url],
            capture_output=True, check=True)
        flatten(rendered, target)

    width, height, alpha = image_size(target)
    if (width, height) != (size["w"], size["h"]) or alpha != "no":
        sys.exit(f"{target}: got {width}x{height} alpha={alpha}, want {size['w']}x{size['h']} opaque")
    print(f"{target.relative_to(OUT)}  {width}x{height}")
    return target


GALLERY_CSS = """
  :root { --red: #C62828; --ink: #1A1413; --muted: #6B5F5D; --line: #E4DCDA; --bg: #FAF8F7; }
  * { box-sizing: border-box; }
  body { margin: 0; padding: 40px clamp(16px, 4vw, 56px) 96px; background: var(--bg); color: var(--ink);
         font: 15px/1.5 -apple-system, "Apple SD Gothic Neo", "Pretendard", sans-serif; }
  h1 { font-size: 28px; line-height: 1.2; margin: 0 0 6px; letter-spacing: -0.02em; }
  .lede { color: var(--muted); margin: 0 0 20px; max-width: 70ch; }
  nav { display: flex; gap: 8px; margin-bottom: 8px; }
  nav a { padding: 6px 14px; border: 1px solid var(--line); border-radius: 999px; color: inherit;
           text-decoration: none; background: #fff; }
  h2 { font-size: 22px; margin: 48px 0 0; padding-top: 16px; border-top: 2px solid var(--ink); }
  section { margin-top: 28px; }
  section header { display: flex; align-items: end; justify-content: space-between; gap: 16px;
                    flex-wrap: wrap; margin-bottom: 12px; }
  h3 { font-size: 16px; margin: 0; }
  section header p { margin: 2px 0 0; color: var(--muted); font-size: 13px; }
  .row { display: flex; gap: 16px; overflow-x: auto; padding-bottom: 12px; }
  figure { margin: 0; flex: 0 0 220px; }
  figure img { display: block; width: 100%; height: auto; border-radius: 10px; border: 1px solid #CFC8C6; }
  figcaption { display: grid; gap: 2px; margin-top: 8px; font-size: 13px; }
  figcaption span { color: var(--muted); }
  a { color: var(--red); }
  a.all { padding: 8px 16px; border-radius: 8px; background: var(--red); color: #fff;
           text-decoration: none; font-weight: 600; white-space: nowrap; }
  a:focus-visible { outline: 2px solid var(--ink); outline-offset: 2px; }
  a.all:hover { background: #A91F1F; }
"""


def write_readme():
    """Says which App Store Connect slot each folder is for."""
    lines = [
        "재난톡 (JaenanTok) App Store media",
        "",
        "Generated by tool/store_screenshots (capture.sh, compose.py, preview.py).",
        "In App Store Connect open the app version, then the English localization,",
        "and drop each folder into the slot named here, in file-name order.",
        "",
        "SCREENSHOTS  screenshots/en/<folder>/   PNG, sRGB, no alpha",
        "",
    ]
    for key, size in SIZES.items():
        lines.append(f"  {key:<18}{size['w']} x {size['h']}   {size['slot']}")
    lines += [
        "",
        "  Each iPhone slot Apple lists as optional falls back to the next larger",
        "  one, so the 6.3 and 6.9 inch sets cover every iPhone.",
        "  The two iPhone Duo folders are provisional: no iPhone Duo simulator",
        "  runtime was installed, so they reuse the iPhone 17 Pro and iPad captures",
        "  at the Duo canvas sizes. Recapture on an iOS 27.1 runtime before using them.",
        "",
        "APP PREVIEWS  previews/en/<folder>/   H.264, 30 fps, silent stereo AAC",
        "",
        "  iPhone-6.9in      886 x 1920    iPhone 6.9\" Display, App Preview",
        "  iPhone-6.3in      886 x 1920    iPhone 6.3\" Display, App Preview",
        "  iPad-13in         1200 x 1600   iPad 13\" Display, App Preview",
        "",
        "  Apple accepts 886 x 1920 for every current iPhone class. After upload,",
        "  set the poster frame to 0:06; the _poster.png beside each video is that",
        "  frame. Previews need Safari on a Mac to upload.",
        "",
        "Specifications:",
        "  https://developer.apple.com/help/app-store-connect/reference/screenshot-specifications",
        "  https://developer.apple.com/help/app-store-connect/reference/app-preview-specifications",
        "",
    ]
    (STORE / "README.txt").write_text("\n".join(lines), encoding="utf-8")


def write_zips():
    zips = OUT / "zips"
    shutil.rmtree(zips, ignore_errors=True)
    zips.mkdir()
    for lang in LANGS:
        for size_key in SIZES:
            folder = OUT / lang / size_key
            if folder.is_dir():
                subprocess.run(["zip", "-q", "-j", str(zips / f"{lang}-{size_key}.zip"),
                                *sorted(str(p) for p in folder.glob("*.png"))], check=True)


def write_gallery():
    sections = []
    for lang, lang_name in LANGS.items():
        groups = []
        for size_key, size in SIZES.items():
            folder = OUT / lang / size_key
            if not folder.is_dir():
                continue
            cards = []
            for frame in FRAMES:
                rel = f"{lang}/{size_key}/{file_name(frame, size)}"
                if not (OUT / rel).exists():
                    continue
                headline = html.escape(frame[lang][0].replace("|", " "))
                cards.append(
                    f'<figure><a href="{rel}"><img loading="lazy" src="{rel}" alt="{headline}"></a>'
                    f'<figcaption><strong>{headline}</strong>'
                    f'<span>{file_name(frame, size)}</span>'
                    f'<a download href="{rel}">Download</a></figcaption></figure>')
            groups.append(
                f'<section><header><div><h3>{html.escape(size["label"])}</h3>'
                f'<p>{size["w"]} × {size["h"]} px. {html.escape(size["note"])}</p></div>'
                f'<a class="all" download href="zips/{lang}-{size_key}.zip">Download all ({len(cards)})</a>'
                f'</header><div class="row">{"".join(cards)}</div></section>')
        sections.append(f'<h2 id="{lang}">{lang_name}</h2>{"".join(groups)}')

    nav = "".join(f'<a href="#{lang}">{name}</a>' for lang, name in LANGS.items())
    (OUT / "index.html").write_text(f"""<!doctype html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>재난톡 App Store screenshots</title>
<style>
{GALLERY_CSS}</style></head><body>
<h1>재난톡 App Store screenshots</h1>
<p class="lede">Portrait PNG, sRGB, no alpha. Upload in file-name order. Regenerate with
<code>tool/store_screenshots/run.sh</code>. See <a href="../README.txt">README.txt</a> for the slot each
folder goes into, and <a href="../previews/">the app previews</a>.</p>
<nav>{nav}</nav>
{"".join(sections)}
</body></html>
""", encoding="utf-8")


def main():
    filters = sys.argv[1:]
    fonts = ensure_fonts()
    for lang in LANGS:
        for size_key, size in SIZES.items():
            for frame in FRAMES:
                label = f"{lang}/{size_key}/{frame['name']}"
                if all(f in label for f in filters):
                    render(lang, size_key, size, frame, fonts)
    write_zips()
    write_gallery()
    write_readme()
    print(f"Gallery: {OUT / 'index.html'}")


if __name__ == "__main__":
    main()
