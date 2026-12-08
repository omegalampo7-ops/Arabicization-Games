#!/usr/bin/env bash
# Installs the debug APK on a running emulator, switches the system language to Arabic,
# launches the game and captures screenshots of the main screens.
# Exits 0 even when the app fails to start: a crash is a result, not a broken job.
set -uo pipefail

PKG=de.sesu8642.feudaltactics
ACT=$PKG.android.AndroidLauncher
APK=${APK:-android/build/outputs/apk/debug/android-debug.apk}
OUT=${OUT:-artifacts}
mkdir -p "$OUT"

shot() { adb exec-out screencap -p > "$OUT/$1.png" 2>/dev/null; echo "captured $1"; }

screen_size() {
  shot .probe >/dev/null 2>&1
  python3 - "$OUT/.probe.png" <<'PY'
import struct, sys
d = open(sys.argv[1], 'rb').read(33)
w, h = struct.unpack('>II', d[16:24])
print(f"{w} {h}")
PY
}

tap() { # tap PERCENT_X PERCENT_Y
  read -r W H <<< "$(screen_size)"
  adb shell input tap $((W * $1 / 100)) $((H * $2 / 100))
  echo "tap $1% $2% -> $((W * $1 / 100)),$((H * $2 / 100))"
}

echo "== set system language to Arabic"
adb shell setprop persist.sys.locale ar-EG || true
adb shell settings put system system_locales ar-EG || true
adb shell am broadcast -a android.intent.action.LOCALE_CHANGED >/dev/null 2>&1 || true
sleep 2

echo "== install"
adb uninstall "$PKG" >/dev/null 2>&1 || true
adb install -r -t "$APK" || { echo "INSTALL FAILED"; adb logcat -d > "$OUT/logcat.txt"; exit 0; }

echo "== launch"
adb logcat -c
adb shell am start -W -n "$PKG/$ACT" || echo "am start returned an error"
sleep 15
shot 01_main_menu

tap 50 61; sleep 5;  shot 02_preferences
adb shell input keyevent KEYCODE_BACK; sleep 3

tap 50 51; sleep 5;  shot 03_play_menu
tap 50 74; sleep 6;  shot 04_game_setup
tap 86 95; sleep 35; shot 05_ingame; sleep 25; shot 06_ingame_after_60s

echo "== logcat"
adb logcat -d > "$OUT/logcat.txt"
echo "--- app related lines ---"
grep -iE "feudaltactics|AndroidRuntime|FATAL" "$OUT/logcat.txt" | tail -40 || true
adb shell pidof "$PKG" > "$OUT/pid.txt" 2>/dev/null || true
if [ -s "$OUT/pid.txt" ]; then echo "PROCESS ALIVE: $(cat "$OUT/pid.txt")"; else echo "PROCESS NOT RUNNING"; fi
