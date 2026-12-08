#!/usr/bin/env bash
# Install the Feudal Tactics 1.5.5 (20) APK the other team built, prove the
# device is Arabic at 1080x2340, and capture the five screens the owner asked
# for, in order. Images only: nothing here fixes, edits or ships anything.
#
# Two lessons from the shots run 48063665843 are baked in:
#  1. `adb install` returning 0 does not mean the package is registered; a
#     launch fired before the package add completes is dropped with no process
#     start at all (logcat: START ... result code=-92, no "Start proc"). Wait
#     for `pm path`, and check the foreground before every tap.
#  2. Never send the launcher output to /dev/null. A refused start must show up
#     as text, or every later frame is a silent wrong capture.
set -uo pipefail

PKG=${PKG:-com.omegasong.feudaltactics}
OUT=${OUT:-build/demo}
APK=${APK:-hand/feudal-1.5.5-20.apk}
mkdir -p "$OUT"

# grep -q closes the pipe early, and pipefail turns that SIGPIPE into a
# failed check, so every "is it there" test must read the text first.
has() { case "$1" in *"$2"*) return 0;; *) return 1;; esac; }

shot() { adb exec-out screencap -p > "$OUT/$1.png" 2>/dev/null; echo "captured $1"; }
locale_ok() { has "$(adb shell am get-config 2>/dev/null | tr -d '\r')" 'ar-rEG'; }
fg() { adb shell dumpsys activity activities 2>/dev/null | tr -d '\r' | grep -m1 topResumedActivity || echo "topResumedActivity=unknown"; }
fg_is_pkg() { has "$(fg)" "$PKG"; }
pkg_ready() { has "$(adb shell pm path "$PKG" 2>/dev/null | tr -d '\r')" 'package:'; }
wait_pkg() { local n=0; while [ "$n" -lt "$1" ]; do pkg_ready && return 0; sleep 2; n=$((n + 2)); done; return 1; }

launch() {
  local attempt act out
  act=$(adb shell cmd package resolve-activity --brief "$PKG" 2>/dev/null | tr -d '\r' | tail -1)
  echo "== launcher activity: $act"
  for attempt in 1 2 3; do
    adb shell am force-stop "$PKG" >/dev/null 2>&1 || true
    sleep 2
    if [ -n "$act" ]; then
      out=$(adb shell am start -W -n "$act" 2>&1 | tr -d '\r')
    else
      out=$(adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 2>&1 | tail -3)
    fi
    echo "== am start attempt $attempt"; echo "$out"
    sleep 18
    if fg_is_pkg; then echo "::notice::FEUDAL foreground $(fg)"; return 0; fi
    echo "::warning::FEUDAL not in the foreground after attempt $attempt: $(fg)"
  done
  return 1
}

tap() { # tap X Y LABEL
  local x="$1" y="$2" label="$3"
  if ! fg_is_pkg; then
    echo "::warning::FEUDAL refusing to tap $label: foreground is not the game ($(fg))"
    return 1
  fi
  adb shell input tap "$x" "$y" >/dev/null 2>&1 || true
  echo "tap $label at $x,$y"; sleep 6; return 0
}

for attempt in $(seq 1 24); do
  [ "$(adb get-state 2>/dev/null | tr -d '\r')" = "device" ] && break
  adb reconnect >/dev/null 2>&1 || true; sleep 5
done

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
echo "::notice::FEUDAL screen $(adb shell wm size 2>/dev/null | tr -d '\r') $(adb shell wm density 2>/dev/null | tr -d '\r')"
locale_ok || { echo "::error::device locale is not ar-EG; refusing to capture an English-locale run"; exit 1; }
adb shell wm size 2>/dev/null | tr -d '\r' | grep -q '1080x2340' || echo "::warning::FEUDAL screen is not 1080x2340"

adb shell wm dismiss-keyguard >/dev/null 2>&1 || true
adb shell svc power stayon true >/dev/null 2>&1 || true

[ -f "$APK" ] || { echo "::error::APK not found at $APK"; exit 1; }
echo "::notice::FEUDAL apk sha256 $(sha256sum "$APK" | cut -c1-16) bytes $(stat -c%s "$APK")"

echo "== install"
adb uninstall "$PKG" >/dev/null 2>&1 || true
adb install -r "$APK" > "$OUT/install.txt" 2>&1
rc=$?
cat "$OUT/install.txt"
if [ "$rc" -ne 0 ]; then
  echo "::error::FEUDAL INSTALL FAILED (rc=$rc)"; adb logcat -d > "$OUT/logcat.txt"; exit 0
fi
if ! wait_pkg 90; then
  echo "::error::FEUDAL package never registered after install"; adb logcat -d > "$OUT/logcat.txt"; exit 0
fi
echo "::notice::FEUDAL installed $(adb shell dumpsys package "$PKG" 2>/dev/null | grep -m1 versionName | tr -d '\r')"

adb logcat -c
launch || { echo "::error::FEUDAL never reached the foreground"; adb logcat -d > "$OUT/logcat.txt"; exit 0; }

# 1) main menu, then the preferences screen
shot 01_main_menu
tap 540 1123 "preferences (50%,48%)" && shot 02_preferences
# 2) the close button of the preferences dialog: does it close the dialog?
tap 1004 2176 "close (93%,93%)" && shot 03_after_close
adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1 || true; sleep 5
shot 04_after_back_key
# 3) play menu -> achievements grid -> achievement details
tap 540 842 "play (50%,36%)" && shot 05_play_prompt
# run 48069758743 showed that Play opens "هل تعرف كيف تلعب؟ نعم/لا" before the
# play menu, and the tap meant for the achievements landed on that prompt
tap 583 1240 "yes (54%,53%)" && shot 06_play_menu
tap 540 936 "achievements (50%,40%)" && shot 07_achievements_grid
tap 540 491 "first achievement card (50%,21%)" && shot 08_achievement_details
echo "::notice::FEUDAL foreground at the end $(fg)"

adb logcat -d > "$OUT/logcat.txt"
grep -aiE 'FATAL EXCEPTION|AndroidRuntime.*feudal|ANR in' "$OUT/logcat.txt" | head -20 || true
if adb shell pidof "$PKG" > "$OUT/pid.txt" 2>/dev/null && [ -s "$OUT/pid.txt" ]; then
  echo "::notice::FEUDAL process alive $(cat "$OUT/pid.txt")"
else
  echo "::error::FEUDAL process not running at the end"
fi
