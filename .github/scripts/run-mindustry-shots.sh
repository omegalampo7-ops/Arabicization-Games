#!/usr/bin/env bash
# Three Mindustry screens the owner asked for by name, on a device proven
# Arabic: Settings, the tech tree, and the in-game HUD.
# Images only - this run changes nothing.
set -uo pipefail

PKG=io.anuke.mindustry
# The launcher class is mindustry.android.AndroidLauncher. "$PKG.android.AndroidLauncher"
# builds io.anuke.mindustry.android.AndroidLauncher, which does not exist: `am start` answers
# result code -92 and every frame after it is the Android home screen, not the game.
ACT=${ACT:-mindustry.android.AndroidLauncher}
OUT=${OUT:-build/demo}
URL=${URL:-https://raw.githubusercontent.com/omegalampo7-ops/Arabicization-Games/ci-screenshots/hand/mind-ar-hand.apk}
APK=build/test-game/mind-ar-hand.apk
mkdir -p "$OUT" "$(dirname "$APK")"

shot() { adb exec-out screencap -p > "$OUT/$1.png" 2>/dev/null; echo "captured $1"; }
sum_of() { md5sum "$1" 2>/dev/null | cut -d" " -f1; }
locale_ok() { adb shell am get-config 2>/dev/null | tr -d '\r' | grep -q 'ar-rEG'; }
fg() { adb shell dumpsys activity activities 2>/dev/null | tr -d '\r' | grep -m1 topResumedActivity || echo "topResumedActivity=<none>"; }
fg_ok() { case "$(fg)" in *"$PKG"*) return 0;; *) return 1;; esac; }
wait_fg() { local n=0; while [ "$n" -lt "$1" ]; do fg_ok && return 0; sleep 2; n=$((n + 2)); done; return 1; }
restart_game() {
  adb shell am force-stop "$PKG" >/dev/null 2>&1 || true
  adb shell am start -W -n "$PKG/$ACT" >/dev/null 2>&1 || true
  wait_fg 60 || { echo "::error::SHOTS the game did not come back: $(fg)"; exit 1; }
  sleep 20
}

tap_shot() { # tap_shot X Y LABEL SHOT
  local x="$1" y="$2" label="$3" name="$4" before after
  fg_ok || { echo "::error::SHOTS before the $label tap the game is not on screen: $(fg)"; exit 1; }
  before="$(sum_of "$OUT/.last.png")"
  adb shell input tap "$x" "$y" >/dev/null 2>&1 || true
  sleep 7
  shot "$name"
  cp "$OUT/$name.png" "$OUT/.last.png" 2>/dev/null || true
  after="$(sum_of "$OUT/$name.png")"
  if [[ "$after" == "$before" ]]; then
    echo "::warning::SHOTS tap $label at $x,$y did not change the screen"
    adb shell input tap "$((x+30))" "$((y+30))" >/dev/null 2>&1 || true
    sleep 7
    shot "${name%.png}-retry.png"
    cp "$OUT/${name%.png}-retry.png" "$OUT/.last.png" 2>/dev/null || true
  fi
}

for attempt in $(seq 1 24); do
  [[ "$(adb get-state 2>/dev/null | tr -d '\r')" == "device" ]] && break
  adb reconnect >/dev/null 2>&1 || true
  sleep 5
done

adb shell setprop persist.sys.locale ar-EG >/dev/null 2>&1 || true
adb shell settings put system system_locales ar-EG >/dev/null 2>&1 || true
adb reboot >/dev/null 2>&1 || true
timeout 300 adb wait-for-device || { echo "::error::emulator did not return"; exit 1; }
sleep 40
if ! locale_ok; then
  adb shell setprop persist.sys.locale ar-EG >/dev/null 2>&1 || true
  adb shell settings put system system_locales ar-EG >/dev/null 2>&1 || true
  adb reboot >/dev/null 2>&1 || true
  timeout 300 adb wait-for-device || { echo "::error::emulator did not return (2)"; exit 1; }
  sleep 40
fi
echo "::notice::SHOTS device config $(adb shell am get-config 2>/dev/null | tr -d '\r' | head -c 140)"
echo "::notice::SHOTS screen $(adb shell wm size 2>/dev/null | tr -d '\r') $(adb shell wm density 2>/dev/null | tr -d '\r')"
locale_ok || { echo "::error::device locale is not ar-EG; refusing to capture"; exit 1; }

adb shell wm dismiss-keyguard >/dev/null 2>&1 || true
adb shell svc power stayon true >/dev/null 2>&1 || true

curl --fail --location --retry 3 --retry-all-errors -o "$APK" "$URL" || { echo "::error::APK not reachable"; exit 1; }
echo "::notice::SHOTS apk sha256 $(sha256sum "$APK" | cut -c1-16) bytes $(stat -c%s "$APK")"
adb install -r "$APK" >/dev/null 2>&1 || { echo "::error::install failed"; exit 1; }
adb shell am force-stop "$PKG" >/dev/null 2>&1 || true
start_out="$(adb shell am start -W -n "$PKG/$ACT" 2>&1 | tr -d '\r' | tr '\n' ' ')"
echo "::notice::SHOTS am start: $(printf '%s' "$start_out" | head -c 240)"
wait_fg 60 || { echo "::error::SHOTS the game never took the foreground: $(fg)"; exit 1; }
echo "::notice::SHOTS foreground after launch $(fg)"
sleep 25
shot shots-01-menu
cp "$OUT/shots-01-menu.png" "$OUT/.last.png" 2>/dev/null || true

# Settings is the sixth button of the main menu grid.
# Settings opens as an overlay with its own «رجوع» at the bottom. A KEYCODE_BACK on the main
# menu is "quit the game" - that is how run 48478761140 lost the app right after this shot.
tap_shot 667 1417 "settings" "shots-02-settings"
tap_shot 534 2251 "settings back" "shots-03-back-to-menu"
cp "$OUT/shots-03-back-to-menu.png" "$OUT/.last.png" 2>/dev/null || true

# Campaign -> planet -> sector map -> tech tree.
tap_shot 430 838 "campaign" "shots-04-campaign"
tap_shot 324 1128 "planet serpulo" "shots-05-planet"
tap_shot 539 2243 "confirm" "shots-06-sector-map"
tap_shot 780 2262 "tech tree" "shots-07-tech-tree"

# A fresh session for the in-game part. Walking back out of the tech tree means pressing back,
# and back on the main menu quits the game, so the campaign walk starts over instead.
restart_game
cp "$OUT/shots-01-menu.png" "$OUT/.last.png" 2>/dev/null || true
tap_shot 430 838 "campaign again" "shots-08a-campaign-again"
tap_shot 324 1128 "planet again" "shots-08b-planet-again"
tap_shot 539 2243 "confirm again" "shots-08c-sector-map-again"

# Select the middle sector and launch it; the launch button sits in the bottom
# panel and moves up once a sector is selected, so try two heights.
tap_shot 539 1172 "sector hex" "shots-08-sector-selected"
fg_ok || { echo "::error::SHOTS the game left before the launch tap: $(fg)"; exit 1; }
adb shell input tap 540 2090 >/dev/null 2>&1 || true
sleep 35
fg_ok || { echo "::error::SHOTS the game left during loading: $(fg)"; exit 1; }
shot shots-09-after-launch
if [[ "$(sum_of "$OUT/shots-09-after-launch.png")" == "$(sum_of "$OUT/shots-08-sector-selected.png")" ]]; then
  echo "::warning::SHOTS launch did not take at 2090; trying 2144"
  adb shell input tap 540 2144 >/dev/null 2>&1 || true
  sleep 35
  shot shots-10-after-launch-2
fi
sleep 25
fg_ok || { echo "::error::SHOTS no game on screen for the HUD shot: $(fg)"; exit 1; }
shot shots-11-hud
sleep 20
fg_ok || { echo "::error::SHOTS the game left before the late HUD shot: $(fg)"; exit 1; }
shot shots-12-hud-late

adb shell dumpsys activity activities 2>/dev/null | grep -E 'topResumedActivity' | tail -n 1 | tr -d '\r' | sed 's/^/::notice::SHOTS foreground /'
adb logcat -d -v time > "$OUT/shots-logcat.txt" 2>/dev/null || true
grep -aE 'FATAL EXCEPTION|ANR in io.anuke' "$OUT/shots-logcat.txt" | head -5 || true
echo "::notice::SHOTS done"
