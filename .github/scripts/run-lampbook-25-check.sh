#!/usr/bin/env bash
# LampBook acceptance: install the release over whatever build is on the emulator,
# then photograph the two screens the owner named for 2.6 — the home tab strip
# with all six tabs visible on first open, and the «محاكيات» panel.
#
# Run 48284795098 proved the app draws its own UI: its uiautomator dump holds no
# text and no content-desc at all, so no control can be found by label. Every tap
# therefore tries the label first and falls back to geometry from the frame, and
# every frame is kept so a wrong tap is visible instead of guessed at.
set -uo pipefail
PKG=${PKG:-com.omegasong.lampbook}
APK=${APK:-hand/lampbook-release.apk}
OUT=${OUT:-build/demo}
mkdir -p "$OUT"
LOG="$OUT/lamp26-log.txt"
: > "$LOG"

note() { echo "$*" | tee -a "$LOG"; }
shot() { adb exec-out screencap -p > "$OUT/$1.png" 2>/dev/null; note "frame $1"; }
dump() {
  adb shell timeout 15 uiautomator dump /sdcard/ui26.xml >/dev/null 2>&1
  adb pull /sdcard/ui26.xml "$OUT/lamp26-$1.xml" >/dev/null 2>&1
}
labels() { grep -o 'text="[^"]*"' "$1" 2>/dev/null | head -30 | tr '\n' ' '; }

note "=== LampBook 2.6 check ==="
note "installing $APK over the existing build"
adb install -r "$APK" 2>&1 | tail -3 | tee -a "$LOG"

adb shell am force-stop "$PKG" >/dev/null 2>&1 || true
adb shell am start -W -n "$PKG/.Main" >/dev/null 2>&1 || true
sleep 3
shot lamp26-1-home
dump 1-home
note "home labels: $(labels "$OUT/lamp26-1-home.xml")"

# 2.6 shows six tabs in the strip at y=345 on this 1080x2340 screen. Measured
# from the frame pixels, the pills span 103-279, 288-400, 410-581, 591-696,
# 705-791 and 800-977, so «محاكيات» (second from the left) centres at x=344.
# Run 48289128299 tapped 270, which is inside the first pill, and opened
# «المركبات والبشر» instead.
TAPXY=""
if coords=$(python3 .github/scripts/lamp-tap.py "$OUT/lamp26-1-home.xml" "محاكيات" 2>/dev/null); then
  TAPXY="$coords"
  note "محاكيات found by label at $TAPXY"
else
  TAPXY="344 345"
  note "no labels in the dump (app draws its own text); geometric tap at $TAPXY"
fi
adb shell input tap $TAPXY
sleep 2
shot lamp26-2-sims
dump 2-sims
note "sims labels: $(labels "$OUT/lamp26-2-sims.xml")"

adb shell dumpsys activity activities 2>/dev/null | grep -i -m2 'topResumedActivity' | tee -a "$LOG" || true
note "=== LampBook 2.6 check done ==="
