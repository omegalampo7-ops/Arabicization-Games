#!/usr/bin/env bash
# Install a release-signed Feudal Tactics APK, prove the device environment,
# and capture the main menu, the language list and the tutorial.
# A crash or a refused install is a result, not a broken job: the logcat is
# captured and the job still exits 0 so the evidence survives.
set -uo pipefail

PKG=com.omegasong.feudaltactics
APK=${APK:-build/feudal/feudal.apk}
OUT=${OUT:-artifacts}
URL=${URL:-https://raw.githubusercontent.com/omegalampo7-ops/Arabicization-Games/ci-screenshots/hand/feudal-ar-release.apk}
mkdir -p "$OUT"
if [ ! -f "$APK" ]; then
  mkdir -p "$(dirname "$APK")"
  curl --fail --location --retry 3 --retry-all-errors -o "$APK" "$URL" || {
    echo "::error::the Feudal APK is not published at $URL"; exit 1; }
fi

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
locale_ok() { adb shell am get-config 2>/dev/null | tr -d '\r' | grep -q 'ar-rEG'; }

echo "== device environment before anything"
echo "::notice::FEUDAL apk sha256 $(sha256sum "$APK" | cut -c1-16) bytes $(stat -c%s "$APK")"

echo "== set the system language to Arabic and prove it"
adb shell setprop persist.sys.locale ar-EG >/dev/null 2>&1 || true
adb shell settings put system system_locales ar-EG >/dev/null 2>&1 || true
adb reboot >/dev/null 2>&1 || true
timeout 300 adb wait-for-device || { echo "::error::emulator did not return after the locale reboot"; exit 1; }
sleep 40
if ! locale_ok; then
  adb shell setprop persist.sys.locale ar-EG >/dev/null 2>&1 || true
  adb shell settings put system system_locales ar-EG >/dev/null 2>&1 || true
  adb reboot >/dev/null 2>&1 || true
  timeout 300 adb wait-for-device || { echo "::error::emulator did not return after the second locale reboot"; exit 1; }
  sleep 40
fi
echo "::notice::FEUDAL device config $(adb shell am get-config 2>/dev/null | tr -d '\r' | head -c 140)"
locale_ok || { echo "::error::device locale is not ar-EG; refusing to capture an English-locale run"; exit 1; }
echo "::notice::FEUDAL screen $(adb shell wm size 2>/dev/null | tr -d '\r') $(adb shell wm density 2>/dev/null | tr -d '\r')"

echo "== install"
adb uninstall "$PKG" >/dev/null 2>&1 || true
adb install -r "$APK" > "$OUT/install.txt" 2>&1 || {
  echo "::error::INSTALL FAILED"; cat "$OUT/install.txt"; adb logcat -d > "$OUT/logcat.txt"; exit 0; }
cat "$OUT/install.txt"
echo "::notice::FEUDAL installed $(adb shell dumpsys package "$PKG" 2>/dev/null | grep -m1 versionName | tr -d '\r')"

echo "== launch"
adb logcat -c
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 || true
sleep 20
shot 01_main_menu

# Preferences holds the language row; the first entry of the play menu is the
# tutorial. The percentages are the ones the earlier smoke run used for this
# game; each step is captured so a wrong tap is visible instead of silent.
# Row centres measured on the main menu frame of run 48055441985: Play 36%,
# Preferences 48%, Add-ons 60%, Info 73%, Community 85%.
# Preferences rows measured on run 48059636355: three rows at 30%, 38%, 47%,
# each with its action button at x 32%; the close button "إنهاء" sits at 93%.
tap 50 48; sleep 6;  shot 02_preferences
tap 32 30; sleep 6;  shot 03_language_list
tap 50 93; sleep 6;  shot 04_back_to_menu
tap 50 36; sleep 6;  shot 05_play_menu
tap 50 30; sleep 25; shot 06_tutorial

echo "== result"
adb logcat -d > "$OUT/logcat.txt"
grep -aiE 'FATAL EXCEPTION|AndroidRuntime.*feudal|ANR in' "$OUT/logcat.txt" | head -20 || true
if adb shell pidof "$PKG" > "$OUT/pid.txt" 2>/dev/null && [ -s "$OUT/pid.txt" ]; then
  echo "::notice::FEUDAL process alive $(cat "$OUT/pid.txt")"
else
  echo "::error::FEUDAL process not running at the end"
fi
