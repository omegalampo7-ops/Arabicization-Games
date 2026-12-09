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
VIDEO_SECONDS=${VIDEO_SECONDS:-60}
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

# The 2.2 shell is a WebView: a uiautomator dump exposes one node with no text,
# so the walk uses coordinates measured on a 1080x2340 frame of this build and
# takes a screenshot after every action, which is what the review reads.
# The 2.2 shell is a WebView: a uiautomator dump exposes one node with no text,
# so the walk uses coordinates measured on a 1080x2340 frame of this build.
# Measured on run 48249529609: the menu button is at (82,203) and «سافر إلى» is
# the second row of that menu at (540,531). KEYCODE_BACK closes the menu AND
# leaves the app (frame session-05 of that run was the launcher), so the walk
# never presses back.
adb shell rm -f /sdcard/lamp-session.mp4 >/dev/null 2>&1
adb shell screenrecord --time-limit "$VIDEO_SECONDS" --bit-rate 2000000 --size 540x1170 /sdcard/lamp-session.mp4 &
RECORDER=$!
sleep 2

note "rotate: drag across the 3D area"
adb shell input swipe 540 1100 300 900 600
sleep 1
adb shell input swipe 300 900 700 1200 600
sleep 1
shot session-02-rotate

note "zoom: double tap on the scene"
adb shell input tap 540 1000
adb shell input tap 540 1000
sleep 3
shot session-03-zoom

note "menu -> safar ila (row measured at 540,531)"
adb shell input tap 82 203
sleep 3
shot session-04-menu
adb shell input tap 540 531
sleep 4
shot session-05-travel-list

note "first candidate row of the travel list"
adb shell input tap 540 700
sleep 4
shot session-06-travel-a

note "reopen the travel list and try the next row"
adb shell input tap 82 203
sleep 2
adb shell input tap 540 531
sleep 3
adb shell input tap 540 950
sleep 4
shot session-07-travel-b

# 2.3 fixes both touch this sheet: #sheetbody is now the scroll box, and #tabs
# carries a fade mask at both ends. Drag inside the sheet before touching the
# strip, because a tab tap can close it.
note "2.3: drag inside the sheet; the content has to move"
adb shell input swipe 540 1750 540 1050 900
sleep 2
shot session-07b-sheet-dragged
adb shell input swipe 540 1750 540 1050 900
sleep 2
shot session-07c-sheet-dragged-again

note "tab strip: swipe it towards its left end"
adb shell input swipe 900 341 200 341 500
sleep 1
adb shell input swipe 900 341 150 341 500
sleep 1
adb shell input swipe 900 341 150 341 500
sleep 2
shot session-08-tabs-left-end
# Run 48254133711 frame 09 shows where the tabs land after those swipes: the
# «محاكيات» tab sits at (312,306) on the device frame, not at the strip edge the
# earlier tap used, which is why that tap opened «الفضاء السحيق» instead.
note "tap the simulators tab where it now sits"
adb shell input tap 312 306
sleep 5
shot session-09-simulators
note "scroll inside the panel: two slow drags"
adb shell input swipe 540 1900 540 1200 900
sleep 2
adb shell input swipe 540 1900 540 1200 900
sleep 3
shot session-10-simulators-scrolled
note "back to the top of the panel"
adb shell input swipe 540 1200 540 2000 900
sleep 2
note "strip to its far end, then the vehicles tab"
adb shell input swipe 900 341 120 341 500
sleep 1
adb shell input swipe 900 341 120 341 500
sleep 2
shot session-11-strip-far-end
adb shell input tap 200 306
sleep 5
shot session-12-vehicles

wait "$RECORDER" 2>/dev/null
sleep 2
# A second clip at a much smaller frame size: if the low frame rate were the
# encoder's fault this one would come out far smoother, and if it stays slow the
# limit is the emulator's software renderer, which is what the numbers say.
note "second clip at 360x780 to compare frame rate"
adb shell rm -f /sdcard/lamp-small.mp4 >/dev/null 2>&1
adb shell screenrecord --time-limit 10 --bit-rate 2000000 --size 360x780 /sdcard/lamp-small.mp4 &
SMALL_RECORDER=$!
sleep 1
adb shell input swipe 800 1100 300 900 700
sleep 1
adb shell input swipe 300 900 800 1200 700
wait "$SMALL_RECORDER" 2>/dev/null
sleep 1
adb pull /sdcard/lamp-small.mp4 "$OUT/lamp-small.mp4" >/dev/null 2>&1 || true
if [[ -s "$OUT/lamp-small.mp4" ]]; then
  note "small video: $(stat -c%s "$OUT/lamp-small.mp4") bytes"
fi
adb pull /sdcard/lamp-session.mp4 "$OUT/lamp-session.mp4" >/dev/null 2>&1
if [[ -s "$OUT/lamp-session.mp4" ]]; then
  note "video: $(stat -c%s "$OUT/lamp-session.mp4") bytes"
else
  note "MISS video file"
fi

adb logcat -d -v brief > "$OUT/session-logcat.txt" 2>&1
adb shell dumpsys activity activities | grep -m2 -i "topResumedActivity" | tee -a "$OUT/session-log.txt"
note "done"
