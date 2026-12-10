#!/usr/bin/env bash
# Three Mindustry screens the owner asked for by name, on a device proven Arabic:
# Settings, the tech tree, and the in-game HUD. Images only - this run changes nothing.
#
# The screen is read as the game's own: every tap first checks that io.anuke.mindustry owns
# the foreground, because an earlier version of this script happily photographed the Android
# home screen and the Google app and called them "settings" and "HUD".
#
# This image runs the game on a software GPU (swiftshader). The 78 MB hand build died about
# thirteen seconds in with "Failed to bind to texture: invalid color buffer", so a run that
# loses the game retries once at two thirds of the resolution, which needs less of the same
# memory. Frames from that retry carry a -lo suffix and are labelled in the log.
set -uo pipefail

PKG=io.anuke.mindustry
# The launcher class is mindustry.android.AndroidLauncher. "$PKG.android.AndroidLauncher"
# builds io.anuke.mindustry.android.AndroidLauncher, which does not exist: `am start` answers
# result code -92 and every frame after it is the Android home screen, not the game.
ACT=${ACT:-mindustry.android.AndroidLauncher}
OUT=${OUT:-build/demo}
URL=${URL:-https://raw.githubusercontent.com/omegalampo7-ops/Arabicization-Games/ci-screenshots/hand/mind-ar-hand.apk}
APK=${APK:-build/test-game/mind-ar-hand.apk}
SUFFIX=${SUFFIX:-}
SCALE=${SCALE:-1}
mkdir -p "$OUT" "$(dirname "$APK")"

has() { case "$1" in *"$2"*) return 0;; *) return 1;; esac; }
shot() { adb exec-out screencap -p > "$OUT/$1$SUFFIX.png" 2>/dev/null; echo "captured $1$SUFFIX"; }
sum_of() { md5sum "$1" 2>/dev/null | cut -d" " -f1; }
fg() { adb shell dumpsys activity activities 2>/dev/null | tr -d '\r' | grep -m1 topResumedActivity || echo "topResumedActivity=<none>"; }
fg_ok() { has "$(fg)" "$PKG"; }
wait_fg() { local n=0; while [ "$n" -lt "$1" ]; do fg_ok && return 0; sleep 2; n=$((n + 2)); done; return 1; }
locale_ok() { has "$(adb shell am get-config 2>/dev/null | tr -d '\r')" 'ar-rEG'; }
tx() { awk -v v="$1" -v s="$SCALE" 'BEGIN{printf "%d", v*s}'; }

tap_shot() { # tap_shot X Y LABEL SHOT
  local x="$1" y="$2" label="$3" name="$4" before after px py
  fg_ok || { echo "::warning::SHOTS before the $label tap the game is not on screen: $(fg)"; return 1; }
  before="$(sum_of "$OUT/.last.png")"
  px="$(tx "$x")"; py="$(tx "$y")"
  adb shell input tap "$px" "$py" >/dev/null 2>&1 || true
  sleep 7
  shot "$name"
  cp "$OUT/$name$SUFFIX.png" "$OUT/.last.png" 2>/dev/null || true
  after="$(sum_of "$OUT/$name$SUFFIX.png")"
  [ "$after" = "$before" ] && echo "::warning::SHOTS tap $label at $px,$py did not change the screen"
  return 0
}

launch() {
  adb shell am force-stop "$PKG" >/dev/null 2>&1 || true
  local out
  out="$(adb shell am start -W -n "$PKG/$ACT" 2>&1 | tr -d '\r' | tr '\n' ' ')"
  echo "::notice::SHOTS am start: $(printf '%s' "$out" | head -c 220)"
  wait_fg 60 || { echo "::warning::SHOTS the game never took the foreground: $(fg)"; return 1; }
  echo "::notice::SHOTS foreground after launch $(fg)"
  return 0
}

settle() { # settle FLOOR CEILING - wait until the picture stops changing
  local prev="" cur="" start now
  start=$(date +%s)
  while :; do
    cur=$(adb exec-out screencap -p 2>/dev/null | md5sum | cut -d' ' -f1)
    now=$(date +%s)
    if [ -n "$prev" ] && [ "$cur" = "$prev" ] && [ $((now - start)) -ge "$1" ]; then
      echo "::notice::SHOTS screen stopped changing after $((now - start))s"
      return 0
    fi
    if [ $((now - start)) -ge "$2" ]; then
      echo "::warning::SHOTS screen never stopped changing in $2s"
      return 0
    fi
    prev="$cur"
    sleep 8
  done
}

walk() {
  launch || return 1
  settle 45 200
  shot shots-01-menu
  cp "$OUT/shots-01-menu$SUFFIX.png" "$OUT/.last.png" 2>/dev/null || true

  # Settings opens as an overlay with its own «رجوع» at the bottom. A KEYCODE_BACK on the
  # main menu is "quit the game", which is how an earlier run lost the app right here.
  tap_shot 667 1417 "settings" "shots-02-settings" || return 1
  tap_shot 534 2251 "settings back" "shots-03-back-to-menu" || return 1

  # The campaign screen offers two planets; «موافق» is the confirm button at the bottom.
  tap_shot 430 838 "campaign" "shots-04-campaign" || return 1
  tap_shot 540 2242 "choose campaign" "shots-05-planet" || return 1
  # On the planet view the bottom row is «رجوع» on the left and «شجرة التقنية» on the right,
  # with «إطلاق» above them. The tech tree is the third screen asked for.
  tap_shot 802 2266 "tech tree" "shots-07-tech-tree" || return 1

  # A fresh session for the in-game part: walking back out of the tech tree means pressing
  # back, and back on the main menu quits the game.
  launch || return 1
  settle 20 120
  cp "$OUT/shots-01-menu$SUFFIX.png" "$OUT/.last.png" 2>/dev/null || true
  tap_shot 430 838 "campaign again" "shots-08a-campaign-again" || return 1
  tap_shot 540 2242 "choose campaign again" "shots-08b-planet-again" || return 1
  fg_ok || { echo "::warning::SHOTS the game left before the launch tap"; return 1; }
  adb shell input tap "$(tx 540)" "$(tx 2152)" >/dev/null 2>&1 || true
  sleep 45
  fg_ok || { echo "::warning::SHOTS the game left during loading"; return 1; }
  shot shots-09-after-launch
  sleep 30
  fg_ok || { echo "::warning::SHOTS no game on screen for the HUD shot"; return 1; }
  shot shots-11-hud
  sleep 25
  fg_ok || { echo "::warning::SHOTS the game left before the late HUD shot"; return 1; }
  shot shots-12-hud-late
  return 0
}

for attempt in $(seq 1 24); do
  [ "$(adb get-state 2>/dev/null | tr -d '\r')" = "device" ] && break
  adb reconnect >/dev/null 2>&1 || true
  sleep 5
done

# The locale recipe this image honours: write it, reboot, read the config back.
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
echo "::notice::SHOTS device config $(adb shell am get-config 2>/dev/null | tr -d '\r' | head -c 140)"
echo "::notice::SHOTS screen $(adb shell wm size 2>/dev/null | tr -d '\r') $(adb shell wm density 2>/dev/null | tr -d '\r')"
locale_ok || { echo "::error::device locale is not ar-EG; refusing to capture"; exit 1; }

adb shell wm dismiss-keyguard >/dev/null 2>&1 || true
adb shell svc power stayon true >/dev/null 2>&1 || true

curl --fail --location --retry 3 --retry-all-errors -o "$APK" "$URL" || { echo "::error::APK not reachable at $URL"; exit 1; }
echo "::notice::SHOTS apk $(basename "$APK") sha256 $(sha256sum "$APK" | cut -d" " -f1) bytes $(stat -c%s "$APK")"
adb uninstall "$PKG" >/dev/null 2>&1 || true
adb install -r "$APK" > "$OUT/install.txt" 2>&1
rc=$?
cat "$OUT/install.txt"
if [ "$rc" -ne 0 ]; then
  echo "::error::INSTALL FAILED rc=$rc"
  exit 0
fi

if walk; then
  ok=1
else
  echo "::warning::SHOTS the first pass stopped early; retrying at 720x1560 with less GPU memory in use"
  adb shell wm size 720x1560 >/dev/null 2>&1 || true
  adb shell wm density 320 >/dev/null 2>&1 || true
  SUFFIX="-lo"
  SCALE=0.6667
  ok=0
  walk && ok=1
fi

adb shell dumpsys activity activities 2>/dev/null | grep -E 'topResumedActivity' | tail -n 1 | tr -d '\r' | sed 's/^/::notice::SHOTS foreground /'
adb logcat -d -v time > "$OUT/shots-logcat.txt" 2>/dev/null || true
grep -aE 'FATAL EXCEPTION|ANR in io.anuke|Failed to bind to texture' "$OUT/shots-logcat.txt" | head -5 || true
echo "::notice::SHOTS done ok=$ok"
exit $(( ok == 1 ? 0 : 1 ))
