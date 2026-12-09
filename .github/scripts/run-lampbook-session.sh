#!/usr/bin/env bash
# LampBook acceptance session: install the release APK on the emulator, drive the
# screens the owner named, and record the whole thing as a video.
#
# Controls are found by their Arabic label through a uiautomator dump, not by
# coordinates copied from a screenshot of an older build, because the 2.2 layout
# moved the tabs. Every miss is logged and the walk carries on: a run that keeps
# the video and the frames is more useful than a run that stops at the first
# label it could not find.
set -uo pipefail
PKG=${PKG:-com.omegasong.lampbook}
APK=${APK:-hand/lampbook-release.apk}
OUT=${OUT:-build/demo}
VIDEO_SECONDS=${VIDEO_SECONDS:-45}
mkdir -p "$OUT"
: > "$OUT/session-log.txt"

note() { echo "$*" | tee -a "$OUT/session-log.txt"; }

shot() { adb exec-out screencap -p > "$OUT/$1.png" 2>/dev/null; note "frame $1"; }

dump() {
  adb shell timeout 15 uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
  adb pull /sdcard/ui.xml "$OUT/ui-$1.xml" >/dev/null 2>&1
}

# tap_label <label> <tag>: centre of the node whose text or description holds the label
tap_label() {
  local label="$1" tag="$2" coords
  dump "$tag"
  if ! coords=$(python3 .github/scripts/lamp-tap.py "$OUT/ui-$tag.xml" "$label"); then
    note "MISS tap $label"
    return 1
  fi
  note "tap $label at $coords"
  adb shell input tap $coords
  sleep 2
}

note "installing $APK"
# A rebuild of the same versionCode can carry a different signing key, and then
# install refuses the update. Remove the old copy first; nothing on the device is
# worth keeping between runs.
adb uninstall "$PKG" 2>&1 | tee -a "$OUT/session-log.txt" | tail -1
adb install -r -d "$APK" 2>&1 | tee -a "$OUT/session-log.txt" | tail -2
adb shell dumpsys package "$PKG" | grep -m2 -E "versionName|versionCode" | tee -a "$OUT/session-log.txt"

adb shell am force-stop "$PKG" >/dev/null 2>&1
adb shell am start -W -n "$PKG/.Main" > "$OUT/session-start.txt" 2>&1
grep -E "Status|Activity|TotalTime" "$OUT/session-start.txt" | tee -a "$OUT/session-log.txt"
sleep 15
shot session-01-open

# Record while the interactions happen; the file lands on the device and is
# pulled after the recording finishes.
adb shell rm -f /sdcard/lamp-session.mp4 >/dev/null 2>&1
adb shell screenrecord --time-limit "$VIDEO_SECONDS" --bit-rate 6000000 /sdcard/lamp-session.mp4 &
RECORDER=$!
sleep 2

note "rotate: drag across the 3D area"
adb shell input swipe 360 1000 200 780 500
sleep 1
adb shell input swipe 220 820 420 1020 500
sleep 1
shot session-02-rotate

note "zoom: double tap on the scene"
adb shell input tap 360 900
adb shell input tap 360 900
sleep 3
shot session-03-zoom

note "travel to Saturn"
if tap_label "سافر إلى" travel; then
  tap_label "زحل" saturn || note "Saturn row not in the travel list"
  sleep 6
  shot session-04-saturn
  tap_label "رجوع" back1 || adb shell input keyevent KEYCODE_BACK
  sleep 3
fi

note "travel to Jupiter"
if tap_label "سافر إلى" travel2; then
  tap_label "المشتري" jupiter || note "Jupiter row not in the travel list"
  sleep 6
  shot session-05-jupiter
  tap_label "رجوع" back2 || adb shell input keyevent KEYCODE_BACK
  sleep 3
fi

note "simulators tab: the weight table has to be complete and scroll inside the panel"
if tap_label "المحاكيات" simtab; then
  sleep 3
  shot session-06-simulators
  adb shell input swipe 360 1300 360 800 600
  sleep 2
  shot session-07-simulators-scrolled
fi

note "vehicles tab"
if tap_label "المركبات" vehtab; then
  sleep 3
  shot session-08-vehicles
  adb shell input swipe 360 1300 360 800 600
  sleep 2
  shot session-09-vehicles-scrolled
fi

wait "$RECORDER" 2>/dev/null
sleep 2
adb pull /sdcard/lamp-session.mp4 "$OUT/lamp-session.mp4" >/dev/null 2>&1
if [[ -s "$OUT/lamp-session.mp4" ]]; then
  note "video: $(stat -c%s "$OUT/lamp-session.mp4") bytes"
else
  note "MISS video file"
fi

adb logcat -d -v brief > "$OUT/session-logcat.txt" 2>&1
adb shell dumpsys activity activities | grep -m2 -i "topResumedActivity" | tee -a "$OUT/session-log.txt"
note "done"
