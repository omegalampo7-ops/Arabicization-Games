#!/usr/bin/env bash
# LampBook stage 1 on the emulator: does the 3D scene draw at all, does it move,
# does the app stay up, and does a WebGL-less WebView fall back to the flat
# NASA image instead of a black stage. Images and logs only.
set -uo pipefail
PKG=${PKG:-com.omegasong.lampbook}
OUT=${OUT:-build/demo}
APK=${APK:-hand/lampbook-release.apk}
mkdir -p "$OUT"

adb wait-for-device
for _ in $(seq 1 60); do
  [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break
  sleep 3
done
echo "::notice::LAMP boot_completed=$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')"
echo "::notice::LAMP screen $(adb shell wm size 2>/dev/null | tr -d '\r') $(adb shell wm density 2>/dev/null | tr -d '\r')"

adb uninstall "$PKG" >/dev/null 2>&1 || true
echo "== install"; adb install -r "$APK" 2>&1 | tail -3
for _ in $(seq 1 20); do
  case "$(adb shell pm path "$PKG" 2>/dev/null | tr -d '\r')" in package:*) break;; esac
  sleep 2
done
PKGPATH="$(adb shell pm path "$PKG" 2>/dev/null | tr -d '\r')"
echo "::notice::LAMP package $PKGPATH"
case "$PKGPATH" in
  package:*) ;;
  *) echo "::error::LAMP install failed - the APK never registered, no screenshots taken"; exit 1;;
esac

act=$(adb shell cmd package resolve-activity --brief "$PKG" 2>/dev/null | tr -d '\r' | tail -1)
echo "::notice::LAMP launcher activity: $act"
adb logcat -c >/dev/null 2>&1 || true
echo "== am start"; adb shell am start -W -n "$act" 2>&1 | tr -d '\r'
sleep 12
echo "::notice::LAMP foreground $(adb shell dumpsys activity activities 2>/dev/null | tr -d '\r' | grep -m1 topResumedActivity)"
echo "::notice::LAMP pid $(adb shell pidof "$PKG" 2>/dev/null | tr -d '\r')"
adb exec-out screencap -p > "$OUT/lamp-01.png" 2>/dev/null; echo "captured lamp-01"
sleep 10
adb exec-out screencap -p > "$OUT/lamp-02.png" 2>/dev/null; echo "captured lamp-02"
sleep 15
adb exec-out screencap -p > "$OUT/lamp-03.png" 2>/dev/null; echo "captured lamp-03"
adb shell input swipe 800 1400 250 1400 500 >/dev/null 2>&1 || true
echo "drag across the scene"; sleep 3
adb exec-out screencap -p > "$OUT/lamp-04-after-drag.png" 2>/dev/null; echo "captured lamp-04"
sleep 5
adb exec-out screencap -p > "$OUT/lamp-05-later.png" 2>/dev/null; echo "captured lamp-05"
echo "== gfxinfo"; adb shell dumpsys gfxinfo "$PKG" 2>/dev/null | tr -d '\r' | grep -E 'Total frames|Janky|50th|90th|99th|HISTOGRAM' | head -8
echo "== crash buffer"; adb shell logcat -b crash -d 2>&1 | tr -d '\r' | tail -30
echo "== webgl / console / egl"; adb shell logcat -d 2>&1 | tr -d '\r' | grep -iE 'webgl|chromium|console|three|EGL|GLSurface|fallback|nasa' | tail -40
echo "== app lines"; adb shell logcat -d 2>&1 | tr -d '\r' | grep -i lampbook | tail -20
