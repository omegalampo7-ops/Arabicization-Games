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

wait "$RECORDER" 2>/dev/null
sleep 2
adb pull /sdcard/lamp-session.mp4 "$OUT/lamp-session.mp4" >/dev/null 2>&1
if [[ -s "$OUT/lamp-session.mp4" ]]; then
  note "video: $(stat -c%s "$OUT/lamp-session.mp4") bytes"
else
  note "MISS video file"
fi

# Run 48256417357 tapped a fixed (312,306) and opened «الفضاء السحيق»: frame 08
# of that run puts the strip at y=345 with «محاكيات» clipped at the left edge and
# more tabs still off screen, so no fixed coordinate can name a tab. Instead each
# phase reopens the sheet from a fresh launch, drives the strip to its end, taps
# one pill, and photographs whatever that pill opened. The frames name the tabs;
# this script claims nothing it did not see.
open_sheet() {
  adb shell am force-stop "$PKG" >/dev/null 2>&1
  adb shell am start -W -n "$PKG/.Main" >/dev/null 2>&1
  sleep 15
  adb shell input tap 82 203
  sleep 3
  adb shell input tap 540 531
  sleep 4
  adb shell input tap 540 700
  sleep 5
  for _ in 1 2 3 4; do adb shell input swipe 950 345 130 345 400; sleep 1; done
  sleep 2
}

# A second clip covers the tab phases; screenrecord caps a single clip at 180s,
# so the two halves of the session are two files.
adb shell rm -f /sdcard/lamp-tabs.mp4 >/dev/null 2>&1
adb shell screenrecord --time-limit 175 --bit-rate 2000000 --size 540x1170 /sdcard/lamp-tabs.mp4 &
TAB_RECORDER=$!
sleep 2

note "strip: drive it to its far end from a fresh sheet"
open_sheet
shot session-08-strip-end

# Run 48262210247 answered the first question: pill 1 at x=110 is «محاكيات», and
# its frame puts «المركبات والبشر» at (262,345) once that tab is open. Only the
# simulators tab needs its own phase now.
for i in 1; do
  x=$(( 110 + (i - 1) * 215 ))
  note "pill $i: fresh sheet, strip to the end, tap x=$x"
  if [[ "$i" != "1" ]]; then open_sheet; fi
  adb shell input tap "$x" 345
  sleep 6
  shot "session-09-tab-$i"
  adb shell input swipe 540 1900 540 1150 900
  sleep 2
  adb shell input swipe 540 1900 540 1150 900
  sleep 3
  shot "session-10-tab-$i-scrolled"
  adb shell dumpsys activity activities | grep -m1 -i topResumedActivity | tee -a "$OUT/session-log.txt"
done

note "vehicles tab: open the simulators tab, then the tab beside it"
open_sheet
adb shell input tap 110 345
sleep 6
shot session-11-simulators
adb shell input tap 262 345
sleep 6
shot session-11-vehicles
adb shell input swipe 540 1900 540 1150 900
sleep 2
adb shell input swipe 540 1900 540 1150 900
sleep 3
shot session-11-vehicles-scrolled

wait "$TAB_RECORDER" 2>/dev/null
sleep 2
adb pull /sdcard/lamp-tabs.mp4 "$OUT/lamp-tabs.mp4" >/dev/null 2>&1
if [[ -s "$OUT/lamp-tabs.mp4" ]]; then
  note "tab video: $(stat -c%s "$OUT/lamp-tabs.mp4") bytes"
fi

adb logcat -d -v brief > "$OUT/session-logcat.txt" 2>&1
adb shell dumpsys activity activities | grep -m2 -i "topResumedActivity" | tee -a "$OUT/session-log.txt"
note "done"
