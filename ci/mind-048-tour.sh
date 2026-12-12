#!/usr/bin/env bash
# Five-screen tour of the reviewed 0.4.8 bundle, on an emulator.
# Coordinates are the ones measured on the pixel_5 (1080x2340) layout in the
# earlier tours (00 menu, 02 settings, 03 campaign, 04 tech tree, 05 HUD).
# Self-contained: it force-stops the game and starts from the main menu, so it
# does not depend on whatever screen the previous step left behind.
set -uo pipefail
ADB="${ADB:-adb}"
OUT="${OUT:-build/test-game/localized/real}"
mkdir -p "$OUT"
$ADB shell am force-stop io.anuke.mindustry >/dev/null 2>&1 || true
$ADB shell monkey -p io.anuke.mindustry -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 || true
sleep 45
# Mindustry Arabic 0.4.5 on a real screen: main menu, settings, campaign, tech tree, in-game HUD.
# The device locale is switched to ar-EG first, because the game follows the device language.
set +e
MODE=${MODE:-ar}
if [ "$MODE" = "en" ]; then LOCALE=en-US; LANG_CODE=en; COUNTRY_CODE=US; else LOCALE=ar-EG; LANG_CODE=ar; COUNTRY_CODE=EG; fi
OUT="${OUT:-/tmp/mind-$MODE}"; rm -rf "$OUT"; mkdir -p "$OUT"
ADB=${ADB:-$ANDROID_HOME/platform-tools/adb}
LOG=$OUT/mind.log
say() { echo "$@" >> $LOG; echo "$@" >&3; }
focus() { $ADB shell dumpsys window 2>/dev/null | grep -m1 'mCurrentFocus' | tr -d '\r'; }
shot() { $ADB exec-out screencap -p > $OUT/$1.png 2>/dev/null; say "SHOT $1 bytes=$(stat -c%s $OUT/$1.png 2>/dev/null)"; }
# تحذير «جارٍ العرض بملء الشاشة» بيظهر تاني كل ما اللعبة تدخل وضع ملء الشاشة، وبيغطي الصورة
hint() { for i in 1 2 3; do case "$(focus)" in *ImmersiveModeConfirmation*) $ADB shell input tap 234 645; sleep 2;; *) return;; esac; done; }
same() { [ -s "$OUT/$1.png" ] && [ -s "$OUT/$2.png" ] && [ "$(sha256sum <$OUT/$1.png|cut -d' ' -f1)" = "$(sha256sum <$OUT/$2.png|cut -d' ' -f1)" ]; }
tap() { say "TAP $1 -> $2 $3"; $ADB shell input tap $2 $3; sleep ${4:-4}; }

APK_URL=https://github.com/omegalampo7-ops/Arabicization-Games/releases/download/mindustry-ar-0.4.6/mindustry-ar-0.4.6.apk
curl -sL -o /tmp/mind.apk "$APK_URL"
say "APK bytes=$(stat -c%s /tmp/mind.apk 2>/dev/null) sha256=$(sha256sum /tmp/mind.apk 2>/dev/null | cut -d' ' -f1)"
[ "$(stat -c%s /tmp/mind.apk 2>/dev/null)" = "78201271" ] || say "APK SIZE UNEXPECTED (expected 78201271)"
# 0.4.6 خرج من الأداة نفسها بعد ما اتضافت قاعدة لف النص الطويل، فمفيش ترقيع هنا.
APK=/tmp/mind.apk
OLD=$($ADB shell pm list packages 2>/dev/null | grep -i -E 'mindustry|anuke' | head -1 | sed 's/package://' | tr -d '\r')
[ -n "$OLD" ] && $ADB uninstall "$OLD" >> $LOG 2>&1
$ADB install -r $APK >> $LOG 2>&1; say "INSTALL exit=$? apk=$APK"
PKG=$($ADB shell pm list packages 2>/dev/null | grep -i -E 'mindustry|anuke' | head -1 | sed 's/package://' | tr -d '\r')
say "PKG $PKG"
ACT=$($ADB shell cmd package resolve-activity --brief "$PKG" 2>/dev/null | tail -1 | tr -d '\r')
say "ACTIVITY $ACT"

$ADB root >/dev/null 2>&1; sleep 3; $ADB wait-for-device
say "LOCALE BEFORE $($ADB shell getprop persist.sys.locale | tr -d '\r')"
$ADB shell "setprop persist.sys.locale $LOCALE; setprop persist.sys.language $LANG_CODE; setprop persist.sys.country $COUNTRY_CODE" >/dev/null 2>&1
$ADB reboot >/dev/null 2>&1; sleep 10
timeout 240 $ADB wait-for-device
for i in $(seq 1 60); do [ "$($ADB shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 4; done
sleep 12
say "LOCALE AFTER $($ADB shell getprop persist.sys.locale | tr -d '\r')"
$ADB shell wm size | tr -d '\r' | sed 's/^/SIZE /' >> $LOG
$ADB shell input keyevent 82 >/dev/null 2>&1; sleep 2
# The first attempt (run 48812593752) went green with five frames of the launcher: the activity was
# started too early after the locale reboot and never took the window. Wait for it, and refuse to
# photograph anything that is not the game.
GAME=0
for attempt in 1 2 3 4 5 6; do
  $ADB shell am start -n "$ACT" >/dev/null 2>&1
  for i in $(seq 1 15); do
    sleep 6
    f=$(focus)
    case "$f" in
      *mindustry*) GAME=1; say "FOCUS GAME on attempt $attempt: $f"; break;;
      *ImmersiveModeConfirmation*) $ADB shell input tap 960 620;;
      *permissioncontroller*|*GrantPermissions*) $ADB shell input keyevent 66;;
    esac
  done
  [ "$GAME" = "1" ] && break
  say "NOT FOCUSED attempt $attempt: $(focus)"
done
if [ "$GAME" != "1" ]; then
  say "FAIL: the game never took the window after 6 attempts; the frames below are not the game"
  $ADB logcat -d 2>/dev/null | grep -i -m20 -E 'anuke|mindustry|FATAL' | tr '\n' ' ' | sed 's/^/GAMELOGCAT /' >> $LOG
fi
# The Android full-screen hint ("جارٍ العرض بملء الشاشة" / "حسنا") sits over the top of the game and took
# the first tap: run 48814319184 photographed it twice. It is a system window, so the focus check passes
# while it is still on screen. Tap its button, then check the frame actually changed.
shot 00-before-hint
$ADB shell input tap 210 650 >/dev/null 2>&1; sleep 3
$ADB shell input tap 210 650 >/dev/null 2>&1; sleep 5
shot 00-after-hint
same 00-before-hint 00-after-hint && say "MISS hint: the dismiss tap did not change the frame"
shot 01-menu

# Coordinates come from the 01-menu frame of run 48816346674, not from the old script: the gear sits at
# about (335,673) in the half-size frame, so (670,1346) full size. The earlier tap at (1855,90) missed and
# photographed the menu twice.
tap gear 670 1346 12
# The language list is the one screen that answers "is the Arabic bundle loaded
# at all": if Arabic is listed, the game has the bundle and chose English; if
# the list has no Arabic, the bundle is not being read.
tap language 589 1264 10
shot 02c-language
shot 02-settings
same 01-menu 02-settings && say "MISS settings: frame identical to the menu"
# BACK leaves the game entirely (runs 48816346674 and 48818468183 both landed on the launcher here).
# The settings screen has its own «رجوع» button at the bottom centre: (270,1160) half size.
tap back 540 2320 6
shot 02b-back-to-menu
same 02-settings 02b-back-to-menu && say "MISS back: still on settings"

# campaign: the first menu button, "الحملة", at about (185,412) half size
tap campaign 370 824 14
shot 03-campaign
same 02b-back-to-menu 03-campaign && say "MISS campaign: frame identical to the menu"

# الكوكب: كارت «سيربول» على الشمال (300,1170) بعده «حسنًا» في النص السفلي (525,2325)
tap planet 300 1170 6
tap ok 525 2325 16
shot 04-planet
# شجرة التقنية: زرارها في الشريط السفلي على اليمين (735,2325) — من صورة 04-planet
tap tech 735 2325 12
hint
shot 04-tech
$ADB shell input keyevent 4 >/dev/null 2>&1; sleep 5
# قطاع: المسدس في نص الكوكب (555,1260) وبعده «إطلاق» (540,2220)
tap sector 555 1260 6
tap launch 540 2220 25
hint
shot 05-hud
hint
sleep 4
shot 05c-hud-clean
sleep 8
shot 05b-hud-later
say "FOCUS-END $(focus)"

say "TEXTS $( $ADB shell uiautomator dump /sdcard/m.xml >/dev/null 2>&1; $ADB shell cat /sdcard/m.xml 2>/dev/null | head -c 400 )"
$ADB logcat -d 2>/dev/null | grep -i -m8 -E "FATAL|AndroidRuntime|Exception" | tr '\n' ' ' | sed 's/^/LOGCAT /' >> $LOG


echo "::notice::TOUR-SHOTS $(ls -1 "$OUT"/0*.png 2>/dev/null | wc -l) frames in $OUT"
