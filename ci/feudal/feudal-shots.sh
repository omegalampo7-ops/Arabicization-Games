#!/usr/bin/env bash
# Feudal Tactics (Arabic build) - capture screenshots from the SIGNED APK on a real Android emulator.
# Run:  APK=/path/to/feudal-ar-release.apk bash feudal-shots.sh
# Works whether the emulator is already booted (preferred: let the workflow boot it) or not.
set -uo pipefail
PKG=com.omegasong.feudaltactics
# The launcher class keeps the upstream namespace: the manifest declares
# de.sesu8642.feudaltactics.android.AndroidLauncher, not $PKG.android.AndroidLauncher. With the old
# value am start failed with "Error type 3" and the captures were not the app.
ACT=de.sesu8642.feudaltactics.android.AndroidLauncher
APK=${APK:-feudal-ar-release.apk}
EXPECT=1560a4e859fd418db629f113121123c1a3e0da61d9c94f9160ac907264c7ef4b
OUT=${OUT:-artifacts}
mkdir -p "$OUT"

shot() { adb exec-out screencap -p > "$OUT/$1.png" 2>/dev/null; echo "shot $1 bytes=$(stat -c%s "$OUT/$1.png" 2>/dev/null)"; }

if ! adb devices | awk 'NR>1 && $2=="device"' | grep -q .; then
  echo "no device attached: booting emulator t"
  "$ANDROID_HOME/emulator/emulator" -avd t -no-window -no-audio -no-boot-anim -no-snapshot -gpu swiftshader_indirect > emu.log 2>&1 &
fi
for i in $(seq 1 90); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 4; done
echo "boot_completed=$(adb shell getprop sys.boot_completed | tr -d '\r')"

adb root > /dev/null 2>&1 || true
sleep 3
adb shell setprop persist.sys.locale ar-EG 2>/dev/null || true
adb shell settings put system system_locales ar-EG > /dev/null 2>&1 || true
adb shell stop > /dev/null 2>&1; sleep 2; adb shell start > /dev/null 2>&1; sleep 8
for i in $(seq 1 45); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 4; done

echo "locale=$(adb shell getprop persist.sys.locale | tr -d '\r')"
echo "model=$(adb shell getprop ro.product.model | tr -d '\r') sdk=$(adb shell getprop ro.build.version.sdk | tr -d '\r')"
echo "wm_size=$(adb shell wm size | tr -d '\r') density=$(adb shell wm density | tr -d '\r')"
echo "apk_sha256=$(sha256sum "$APK" | cut -d' ' -f1)"
echo "apk_sha256_expected=$EXPECT"

adb uninstall "$PKG" > /dev/null 2>&1
adb install -r "$APK" || { echo INSTALL_FAILED; adb logcat -d > "$OUT/logcat-install.txt"; exit 0; }
# adb install returns before PackageManager has registered the package. Run 48760238957 started the
# activity 0.25 s too early: "START ... result code=-92" then monkey "No activities found to run",
# and every capture was the launcher. Wait until pm path answers before launching.
ready=0
for i in $(seq 1 60); do
  if [ -n "$(adb shell pm path "$PKG" 2>/dev/null | tr -d '\r')" ]; then ready=1; break; fi
  sleep 1
done
echo "package_ready=$ready after ${i}s"
adb logcat -c
# API 34/35 no longer print mResumedActivity, so that grep came back empty even with the app on
# screen (run 48761473189: am start said "Status: ok, COLD, TotalTime 1779" and still counted as
# not foreground, so nothing was captured). Ask dumpsys window for the focused window, then fall
# back to topResumedActivity.
foreground() {
  local f
  f=$(adb shell dumpsys window 2>/dev/null | tr -d '\r' | grep -E 'mCurrentFocus|mFocusedApp' | head -2)
  if [ -z "$f" ]; then
    f=$(adb shell dumpsys activity activities 2>/dev/null | tr -d '\r' | grep -E 'topResumedActivity|mResumedActivity' | head -2)
  fi
  printf '%s' "$f"
}
launched=0
for try in 1 2 3; do
  adb shell am start -W -n "$PKG/$ACT" > "$OUT/am_start_$try.txt" 2>&1
  sleep 3
  cur=$(foreground)
  echo "try$try resumed: $cur" | tee -a "$OUT/am_start.txt"
  case "$cur" in *"$PKG"*) launched=1; break;; esac
  sleep 4
done
echo "launched=$launched"
if [ "$launched" != "1" ]; then
  echo "APP NOT IN FOREGROUND - captures would not be the app"
  adb logcat -d > "$OUT/logcat.txt"
  ls -l "$OUT"
  exit 1
fi

read -r W H <<< "$(adb shell wm size | tr -d '\r' | sed 's/.*: //' | tr 'x' ' ')"
# A plain `input tap` press/release is too short for this libgdx build: taps 54%/50% on the
# "نعم" button only changed its highlight (458,417 vs 460,875) and never dismissed the dialog.
# A same-point swipe holds the press for 150 ms, which the game does register.
tap() { adb shell input swipe $((W * $1 / 100)) $((H * $2 / 100)) $((W * $1 / 100)) $((H * $2 / 100)) 150; echo "tap $1% $2% (150ms hold)"; }

# The 48763866437 run only reached menus (taps at 61%/51%/74% hit Preferences and About).
# Real in-game text lives inside a match, so walk Play -> into the match instead.
# Run 48765127272: 31% missed the "العب" button (its band is 31-38.7% of the screen, centre 35%),
# and 85% landed on the community link and opened Chrome. Aim at the button centres this time.
# Run 48767113264: 35% opened Play and the game asked "هل تعرف كيف تلعب؟" with نعم/لا.
# That button sits at x 47-60%, y 48-51% of the screen, centre (54%, 50%); taps at 25/75% missed it.
sleep 12; shot 01_main_12s
tap 50 35; sleep 8; shot 02_play_menu
tap 54 50; sleep 10; shot 03_after_yes
tap 50 20; sleep 6; shot 04_step2
tap 50 35; sleep 6; shot 05_step3
tap 50 50; sleep 6; shot 06_step4
sleep 25; shot 07_match

adb logcat -d > "$OUT/logcat.txt"
grep -iE "feudaltactics|AndroidRuntime|FATAL|libgdx" "$OUT/logcat.txt" | tail -30 || true
adb shell pidof "$PKG" > "$OUT/pid.txt" 2>/dev/null
if [ -s "$OUT/pid.txt" ]; then echo "PROCESS ALIVE $(cat $OUT/pid.txt)"; else echo "PROCESS NOT RUNNING"; fi
ls -l "$OUT"
