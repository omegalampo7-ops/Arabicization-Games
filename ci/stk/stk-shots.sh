#!/usr/bin/env bash
# SuperTuxKart 1.5 Arabic APK - headless emulator screenshots.
# Reached through ci/RUN_STK from .github/scripts/run-mindustry-slot.sh, the same way ci/RUN_FEUDAL
# reaches the Feudal Tactics capture. The emulator is already booted by the workflow step.
set -u
ROOT="${GITHUB_WORKSPACE:-$PWD}"
SHOTS="$ROOT/build/test-game/localized/stk"; LOG="$SHOTS/log"; mkdir -p "$LOG"
PKG=org.supertuxkart.stk
ACT="$PKG/$PKG.SuperTuxKartActivity"
MD5=4f37bc29827d1e0ab3d0a2f6814dc6e8
# The workflow step passes no environment, so the temporary release URL is the default here.
# The release and its tag are deleted as soon as the screenshots land.
STK_APK_URL="${STK_APK_URL:-https://github.com/omegalampo7-ops/Arabicization-Games/releases/download/temp-stk-shots/stk.part-00.bin}"
set -x

# The APK is 175 MiB and must not sit in this public repo, so it arrives one of two ways:
# the parts committed under apk/ (private-repo layout), or a URL given in STK_APK_URL.
if ls apk/stk.part-*.bin >/dev/null 2>&1; then
  cat apk/stk.part-*.bin > /tmp/stk.apk
elif [ -n "${STK_APK_URL:-}" ]; then
  # A URL ending in part-00.bin means the APK is hosted as two parts next to each other.
  base="${STK_APK_URL%part-00.bin}"
  if [ "$base" != "$STK_APK_URL" ]; then
    curl -fsSL --retry 3 --retry-all-errors "${base}part-00.bin" -o /tmp/stk.p0 || { echo "FAIL: part-00 download"; exit 1; }
    curl -fsSL --retry 3 --retry-all-errors "${base}part-01.bin" -o /tmp/stk.p1 || { echo "FAIL: part-01 download"; exit 1; }
    ls -l /tmp/stk.p0 /tmp/stk.p1 | tee -a "$LOG/timeline.txt"
    cat /tmp/stk.p0 /tmp/stk.p1 > /tmp/stk.apk
  else
    curl -fsSL --retry 3 --retry-all-errors "$STK_APK_URL" -o /tmp/stk.apk || { echo "FAIL: could not download STK apk"; exit 1; }
  fi
else
  echo "FAIL: no STK apk - apk/stk.part-*.bin is absent and STK_APK_URL is unset"
  exit 1
fi
ls -l /tmp/stk.apk | tee -a "$LOG/timeline.txt"
md5sum /tmp/stk.apk | tee "$LOG/apk.md5"
printf '%s  %s\n' "$MD5" /tmp/stk.apk | md5sum --check - || { echo "FAIL: md5 mismatch"; exit 1; }

adb devices | tee -a "$LOG/timeline.txt"
adb root >/dev/null 2>&1 || true; sleep 3
adb shell setprop persist.sys.locale ar-EG
adb shell setprop persist.sys.language ar
adb shell setprop persist.sys.country EG
adb shell 'setprop ctl.restart zygote' || true
sleep 20
for i in $(seq 1 60); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
echo "locale=$(adb shell getprop persist.sys.locale | tr -d '\r')" | tee -a "$LOG/timeline.txt"
adb shell settings put global stay_on_while_plugged_in 3 || true
# Run 48765316686: the game rendered, but Android's immersive-mode confirmation dialog
# ("جارٍ العرض بملء الشاشة") covered every frame, so all 20 shots were the same dialog.
# Pre-confirm immersive mode, and tap the dialog's OK button as a fallback.
adb shell settings put secure immersive_mode_confirmations confirmed || true
adb install -r -g /tmp/stk.apk 2>&1 | tee "$LOG/install.txt"
ok=0
for i in $(seq 1 60); do
  p=$(adb shell pm path "$PKG" 2>/dev/null | tr -d '\r')
  if [ -n "$p" ]; then echo "package registered after $((i*5))s: $p" | tee -a "$LOG/timeline.txt"; ok=1; break; fi
  sleep 5
done
if [ "$ok" != "1" ]; then echo "FAIL: $PKG never registered"; adb logcat -d | tail -200 > "$LOG/logcat.txt"; exit 1; fi

foreground() {
  local f
  f=$(adb shell dumpsys window 2>/dev/null | grep -E 'mCurrentFocus|mFocusedApp' | tr -d '\r' | head -2)
  if [ -z "$f" ]; then
    f=$(adb shell dumpsys activity activities 2>/dev/null | grep -E 'topResumedActivity|mResumedActivity' | tr -d '\r' | head -2)
  fi
  printf '%s' "$f"
}
adb shell am start -W -n "$ACT" 2>&1 | tee "$LOG/launch.txt"
sleep 8
# fallback: dismiss the immersive dialog if it still appears (its button sits mid-screen)
adb shell input tap 540 1170 || true
sleep 3
fg=0
for i in $(seq 1 90); do
  r=$(foreground)
  echo "$r" >> "$LOG/resumed.txt"
  case "$r" in *"$PKG"*) fg=1; echo "foreground after $((i*5))s: $r" | tee -a "$LOG/timeline.txt"; break;; esac
  sleep 5
done
if [ "$fg" != "1" ]; then
  echo "FAIL: $PKG never reached the foreground"
  adb logcat -d -v brief | tail -600 > "$LOG/logcat.txt"
  exit 1
fi
# Run 48766998770: the game renders, but the first-run control dialog ("اختر نوع التحكم الذي
# تفضّله" with مقياس التسارع / الجيروسكوب / عجلة القيادة and a "تطبيق" button) covers the screen,
# so all 20 frames were that dialog. The game runs in landscape, so input tap uses 2340x1080:
# "تطبيق" sits at 49.6% x, 76.6% y of the landscape frame = (1161, 827).
sleep 10
adb exec-out screencap -p > "$SHOTS/dialog-00.png" 2>/dev/null
adb shell input tap 1161 827 || true
sleep 8
adb exec-out screencap -p > "$SHOTS/dialog-01-after-apply.png" 2>/dev/null
# A second first-run dialog follows: STK asks to enable the add-on/update server and links
# https://supertuxkart.net/Privacy, with a red X (لا) and a green check (نعم).
# Declining keeps the run offline, which is what we want on an emulator.
# Red X centre: 35.0% x, 73.9% y of the landscape frame = (819, 798).
adb shell input tap 819 798 || true
sleep 10
adb exec-out screencap -p > "$SHOTS/dialog-02-after-no.png" 2>/dev/null
# A third first-run dialog follows: "هل تريد لعب الدرس التعليمي للعبة؟" (red X = لا, green check = نعم).
# Red X centre: 40.2% x, 66.3% y of the landscape frame = (940, 716). Declining goes to the menu.
sleep 6
adb shell input tap 940 716 || true
sleep 10
adb exec-out screencap -p > "$SHOTS/menu-01.png" 2>/dev/null
# Menu reached (menu-01: وضع القصة / لاعب واحد / لعب جماعي بشاشة مقسومة / أونلاين / الإضافات).
# One tap only highlighted وضع القصة (race-01 shows it focused, screen unchanged), so tap twice.
adb shell input tap 400 786 || true
sleep 6
adb shell input tap 400 786 || true
sleep 15
adb exec-out screencap -p > "$SHOTS/race-01.png" 2>/dev/null
sleep 10
adb exec-out screencap -p > "$SHOTS/race-02.png" 2>/dev/null
for i in $(seq 1 20); do
  sleep 8
  r=$(foreground)
  case "$r" in
    *"$PKG"*) adb exec-out screencap -p > "$SHOTS/shot-$(printf %02d "$i").png" ;;
    *) echo "shot $i skipped, foreground is: $r" | tee -a "$LOG/skipped.txt" ;;
  esac
done
adb shell pidof "$PKG" > "$LOG/pid.txt" 2>&1 || echo "NOT RUNNING" >> "$LOG/pid.txt"
adb logcat -d -v brief | tail -600 > "$LOG/logcat.txt" || true
adb shell wm size > "$LOG/wm.txt" 2>&1
for f in "$SHOTS"/shot-*.png; do echo "$(stat -c%s "$f") $(sha256sum "$f" | cut -c1-16) $f" | tee -a "$LOG/timeline.txt"; done
