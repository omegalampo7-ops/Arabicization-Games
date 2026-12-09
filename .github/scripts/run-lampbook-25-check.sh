#!/usr/bin/env bash
# LampBook 2.5 acceptance: install over whatever build is on the emulator, then
# photograph the three screens the owner named. Controls are found by their
# Arabic label in a uiautomator dump, and every miss leaves the dump and the
# label list in the log so a failed tap is diagnosable without a new run.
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
labels() { grep -o 'text="[^"]*"' "$1" 2>/dev/null | head -50 | tr '\n' ' '; }

tap_label() {
  local label="$1" tag="$2" coords
  dump "$tag"
  if ! coords=$(python3 .github/scripts/lamp-tap.py "$OUT/lamp25-$tag.xml" "$label"); then
    note "MISS tap $label; dump is $OUT/lamp25-$tag.xml"
    note "labels on $tag: $(labels "$OUT/lamp25-$tag.xml")"
    return 1
  fi
  note "tap $label at $coords"
  adb shell input tap $coords
  return 0
}

note "=== LampBook 2.5 check ==="
note "installing $APK over the existing build"
adb install -r "$APK" 2>&1 | tail -3 | tee -a "$LOG"

adb shell am force-stop "$PKG" >/dev/null 2>&1 || true
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 || true
sleep 3
shot lamp25-1-home
dump 1-home
note "home labels: $(labels "$OUT/lamp25-1-home.xml")"

if tap_label "الفضاء السحيق" 2-deep; then
  sleep 1
  shot lamp25-2-deep
  dump 2-deep
  note "deep labels: $(labels "$OUT/lamp25-2-deep.xml")"
  if tap_label "محاكيات" 3-sims; then
    sleep 2
    shot lamp25-3-sims
    dump 3-sims
    note "sims labels: $(labels "$OUT/lamp25-3-sims.xml")"
  else
    shot lamp25-3-sims-miss
  fi
else
  shot lamp25-2-deep-miss
fi

adb shell dumpsys activity activities 2>/dev/null | grep -i -m2 'topResumedActivity' | tee -a "$LOG" || true
note "=== LampBook 2.5 check done ==="
