#!/usr/bin/env bash
# LampBook 2.5 acceptance: install over whatever build is on the emulator, then
# photograph the three screens the owner named.
#
# Run 48284795098 proved the app draws its own UI: its uiautomator dump holds no
# text and no content-desc at all, so no control can be found by label. The taps
# below are geometric, taken from the 2.5 home frame on this 1080x2340 screen,
# and every frame is kept so a wrong tap is visible instead of guessed at.
set -uo pipefail
PKG=${PKG:-com.omegasong.lampbook}
APK=${APK:-hand/lampbook-release.apk}
OUT=${OUT:-build/demo}
mkdir -p "$OUT"
LOG="$OUT/lamp25-log.txt"
: > "$LOG"

note() { echo "$*" | tee -a "$LOG"; }
shot() { adb exec-out screencap -p > "$OUT/$1.png" 2>/dev/null; note "frame $1"; }
dump() {
  adb shell timeout 15 uiautomator dump /sdcard/ui25.xml >/dev/null 2>&1
  adb pull /sdcard/ui25.xml "$OUT/lamp25-$1.xml" >/dev/null 2>&1
}
labels() { grep -o 'text="[^"]*"' "$1" 2>/dev/null | head -30 | tr '\n' ' '; }

note "=== LampBook 2.5 check ==="
note "installing $APK over the existing build"
adb install -r "$APK" 2>&1 | tail -3 | tee -a "$LOG"

adb shell am force-stop "$PKG" >/dev/null 2>&1 || true
adb shell am start -W -n "$PKG/.Main" >/dev/null 2>&1 || true
sleep 3
shot lamp25-1-home
dump 1-home
note "home labels: $(labels "$OUT/lamp25-1-home.xml")"

# Strip geometry on 1080x2340: the tab row sits at y=345. In the 2.5 home frame
# «الفضاء السحيق» is the second pill at x=225, with «محاكيات» clipped at the left
# edge; once the strip centres on the tapped pill, «محاكيات» sits near x=350.
adb shell input tap 225 345
note "tap الفضاء السحيق at 225,345"
sleep 1
shot lamp25-2-deep
dump 2-deep
note "deep labels: $(labels "$OUT/lamp25-2-deep.xml")"

adb shell input tap 350 345
note "tap محاكيات at 350,345"
sleep 2
shot lamp25-3-sims
dump 3-sims
note "sims labels: $(labels "$OUT/lamp25-3-sims.xml")"

adb shell dumpsys activity activities 2>/dev/null | grep -i -m2 'topResumedActivity' | tee -a "$LOG" || true
note "=== LampBook 2.5 check done ==="
