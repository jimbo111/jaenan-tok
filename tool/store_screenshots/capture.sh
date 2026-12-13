#!/bin/bash
# Captures the raw app screenshots for the App Store set.
#
# Builds tool/store_screenshots/main_demo.dart once for the iOS simulator,
# installs it under its own bundle id (so the real app and its data on the
# simulator are left alone), and launches it once per scene and language on
# each device class.
#
#   tool/store_screenshots/run.sh                # capture + compose, one command
#   tool/store_screenshots/capture.sh            # build + capture everything
#   SKIP_BUILD=1 tool/store_screenshots/capture.sh
#   DEVICES="iphone-medium" LANGS="ko" SCENES="home" tool/store_screenshots/capture.sh
#
# The open-source tree does not ship ios/Runner.xcodeproj. The build runs in
# a copy of the repo under $TMPDIR and borrows the Xcode project from
# $XCODEPROJ (default: ios/Runner.xcodeproj here, else ../jaenan_tok/ios/).
set -euo pipefail

REPO="$(cd "$(dirname "$0")/../.." && pwd)"
# Outside the repo, so the copy is not picked up by `flutter analyze`.
WORK="${WORK:-${TMPDIR:-/tmp}/jaenantok-store-screenshots/app}"
STORE="${STORE:-$REPO/docs/appstore/재난톡}"
RAW="${RAW:-$STORE/screenshots/_raw}"
BUNDLE_ID="com.jaenantok.storeshots"
RUNTIME="${RUNTIME:-}"   # e.g. com.apple.CoreSimulator.SimRuntime.iOS-27-0; default: newest

DEVICES="${DEVICES:-iphone-medium iphone-large iphone-duo ipad-13}"
LANGS="${LANGS:-en}"
SCENES="${SCENES:-emergency home tools dm peers findme findmeDark}"
# Devices and languages that also get an App Preview recording.
PREVIEW_DEVICES="${PREVIEW_DEVICES-iphone-medium iphone-large ipad-13}"
PREVIEW_LANGS="${PREVIEW_LANGS-en}"
PREVIEW_SECONDS="${PREVIEW_SECONDS:-31}"
THEME="${THEME:-light}"
SETTLE="${SETTLE:-6}"

device_type() {
  case "$1" in
    iphone-medium) echo "com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro" ;;
    iphone-large)  echo "com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro-Max" ;;
    iphone-duo)    echo "com.apple.CoreSimulator.SimDeviceType.iPhone-Duo" ;;
    ipad-13)       echo "com.apple.CoreSimulator.SimDeviceType.iPad-Pro-13-inch-M5-12GB" ;;
    *) echo "unknown device class: $1" >&2; exit 1 ;;
  esac
}

build_app() {
  local xcodeproj="${XCODEPROJ:-}"
  if [ -z "$xcodeproj" ]; then
    for candidate in "$REPO/ios/Runner.xcodeproj" "$REPO/../jaenan_tok/ios/Runner.xcodeproj"; do
      if [ -d "$candidate" ]; then xcodeproj="$candidate"; break; fi
    done
  fi
  [ -d "$xcodeproj" ] || { echo "No Runner.xcodeproj found; set XCODEPROJ" >&2; exit 1; }

  mkdir -p "$WORK"
  rsync -a --delete \
    --exclude .git --exclude build --exclude .dart_tool --exclude docs \
    --exclude screenshots --exclude android --exclude ios/Pods \
    --exclude ios/Runner.xcodeproj --exclude ios/.symlinks \
    "$REPO/" "$WORK/"
  rsync -a --delete "$xcodeproj/" "$WORK/ios/Runner.xcodeproj/"
  # Current Xcode refuses the pods' default deployment target; pin it in
  # the copy only.
  sed -i '' -e "s/^# platform :ios, .*/platform :ios, '15.0'/" \
    -e "s/^\( *\)flutter_additional_ios_build_settings(target)$/&; target.build_configurations.each { |c| c.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '15.0' }/" \
    "$WORK/ios/Podfile"

  (cd "$WORK" && flutter pub get &&
    flutter build ios --simulator --debug -t tool/store_screenshots/main_demo.dart)
}

# Dynamic Type size per device class. The iPad layout is the phone layout
# stretched over a much wider screen, so its text is small in a store
# thumbnail; the largest standard size keeps it readable. Accessibility
# sizes are not used: the SOS button label wraps there.
content_size() {
  case "$1" in
    ipad-13) echo "extra-extra-extra-large" ;;
    *)       echo "large" ;;
  esac
}

app_path() { echo "$WORK/build/ios/iphonesimulator/Runner.app"; }

# Prints the UDID of the dedicated simulator for a device class, creating it
# on first use.
simulator_for() {
  local class="$1" name="store-shots-$1" udid
  udid="$(xcrun simctl list devices available | sed -n "s/^ *$name (\([0-9A-F-]*\)).*/\1/p" | head -1)"
  if [ -z "$udid" ]; then
    local runtime="$RUNTIME"
    if [ -z "$runtime" ]; then
      runtime="$(xcrun simctl list runtimes | sed -n 's/^iOS .* - \(com\.apple\.CoreSimulator\.SimRuntime\.iOS-[0-9-]*\)$/\1/p' | tail -1)"
    fi
    udid="$(xcrun simctl create "$name" "$(device_type "$class")" "$runtime" 2>/dev/null)" || return 1
  fi
  echo "$udid"
}

now_ms() { python3 -c 'import time; print(int(time.time() * 1000))'; }

# Records the self-driving "preview" scene. Writes preview.mov and
# preview.offset: the seconds into the recording at which the walkthrough
# started, so cut.py can line the captions up.
record_preview() {
  local udid="$1" container="$2" lang="$3" out="$4"
  local log; log="$(mktemp)"
  xcrun simctl terminate "$udid" "$BUNDLE_ID" >/dev/null 2>&1 || true
  rm -f "$container/tmp/preview_started_at" "$out/preview.mov"
  printf 'SHOT=preview\nSHOT_LANG=%s\nSHOT_THEME=%s\n' "$lang" "$THEME" \
    > "$container/tmp/store_shot.env"

  xcrun simctl io "$udid" recordVideo --codec=h264 --force "$out/preview.mov" 2>"$log" &
  local recorder=$!
  until grep -q "Recording started" "$log"; do sleep 0.1; done
  local recording_from; recording_from="$(now_ms)"

  xcrun simctl launch "$udid" "$BUNDLE_ID" >/dev/null
  sleep "$PREVIEW_SECONDS"
  kill -INT "$recorder"; wait "$recorder" 2>/dev/null || true
  rm -f "$log"

  local started; started="$(cat "$container/tmp/preview_started_at")"
  python3 -c "print(($started - $recording_from) / 1000)" > "$out/preview.offset"
  echo "   $lang/preview ($(cat "$out/preview.offset")s in)"
}

capture_device() {
  local class="$1" udid
  # iPhone Duo needs a runtime this Xcode may not have installed yet.
  if ! udid="$(simulator_for "$class")"; then
    echo "== $class: no simulator for this device type on the installed runtimes, skipped" >&2
    return 0
  fi
  echo "== $class ($udid)"
  xcrun simctl bootstatus "$udid" -b >/dev/null
  xcrun simctl ui "$udid" appearance "$THEME"
  xcrun simctl ui "$udid" content_size "$(content_size "$class")"
  # No signal bars: the app's whole point is that it works without them.
  xcrun simctl status_bar "$udid" override --time 9:41 \
    --batteryState charged --batteryLevel 100 --cellularBars 0 --wifiBars 0
  xcrun simctl install "$udid" "$(app_path)"
  local container
  container="$(xcrun simctl get_app_container "$udid" "$BUNDLE_ID" data)"
  mkdir -p "$container/tmp"

  for lang in $LANGS; do
    mkdir -p "$RAW/$class/$lang"
    for scene in $SCENES; do
      xcrun simctl terminate "$udid" "$BUNDLE_ID" >/dev/null 2>&1 || true
      printf 'SHOT=%s\nSHOT_LANG=%s\nSHOT_THEME=%s\n' "$scene" "$lang" "$THEME" \
        > "$container/tmp/store_shot.env"
      xcrun simctl launch "$udid" "$BUNDLE_ID" >/dev/null
      sleep "$SETTLE"
      xcrun simctl io "$udid" screenshot --type=png "$RAW/$class/$lang/$scene.png" 2>/dev/null
      echo "   $lang/$scene"
    done
  done
  case " $PREVIEW_DEVICES " in *" $class "*)
    for lang in $PREVIEW_LANGS; do
      mkdir -p "$RAW/$class/$lang"
      record_preview "$udid" "$container" "$lang" "$RAW/$class/$lang"
    done ;;
  esac
  xcrun simctl terminate "$udid" "$BUNDLE_ID" >/dev/null 2>&1 || true
  if [ -z "${KEEP_BOOTED:-}" ]; then xcrun simctl shutdown "$udid"; fi
}

if [ -z "${SKIP_BUILD:-}" ]; then build_app; fi

# A separate bundle id keeps this build out of the real app's container.
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier $BUNDLE_ID" "$(app_path)/Info.plist"
codesign --force --sign - "$(app_path)" >/dev/null 2>&1 || true

for class in $DEVICES; do capture_device "$class"; done
echo "Raw screenshots: $RAW"
