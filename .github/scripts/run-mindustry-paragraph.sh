#!/usr/bin/env bash
# The one thing left to prove on screen: a real paragraph, wrapped in logical
# order before shaping, drawn on a libGDX surface that has neither HarfBuzz nor
# bidi. Buttons already read correctly; a paragraph is where line order breaks.
#
# This script only observes. It walks Campaign -> planet -> sector -> pause ->
# database -> item and keeps a frame after every step, so the next tap can be
# placed from what the screen actually shows instead of from a guess. It never
# fails the run on a missing screen: the frames are the evidence.
set -uo pipefail
cd "${GITHUB_WORKSPACE:-.}"

PKG=io.anuke.mindustry
OUT=build/demo
HAND_APK_URL="https://raw.githubusercontent.com/omegalampo7-ops/Arabicization-Games/ci-screenshots/hand/mind-ar-hand.apk"
mkdir -p "$OUT" build/test-game

shot() {
  local name="$1"
  adb exec-out screencap -p > "$OUT/$name.tmp" 2>/dev/null && [[ -s "$OUT/$name.tmp" ]] && mv "$OUT/$name.tmp" "$OUT/$name"
  echo "::notice::PARAGRAPH frame $name $([[ -s "$OUT/$name" ]] && echo captured || echo missing)"
}

tap() { adb shell input tap "$1" "$2" >/dev/null 2>&1 || true; echo "::notice::PARAGRAPH tap $1 $2 ($3)"; }

sum_of() { md5sum "$1" 2>/dev/null | cut -d" " -f1; }

# Tap, then prove the screen moved. A tap that leaves the frame byte-identical
# is a miss, and the last run showed four misses in a row without one line of
# output saying so; here a miss is retried once at a small offset and reported.
tap_expect() {
  local x="$1" y="$2" label="$3" shotname="$4" before after
  before="$(sum_of "$OUT/last-frame.png")"
  adb shell input tap "$x" "$y" >/dev/null 2>&1 || true
  sleep 8
  shot "$shotname"
  cp "$OUT/$shotname" "$OUT/last-frame.png" 2>/dev/null || true
  after="$(sum_of "$OUT/$shotname")"
  if [[ "$after" == "$before" ]]; then
    echo "::warning::PARAGRAPH tap $label at $x,$y did not change the screen; retrying once at +40,+40"
    adb shell input tap "$((x+40))" "$((y+40))" >/dev/null 2>&1 || true
    sleep 8
    shot "${shotname%.png}-retry.png"
  fi
}

for attempt in $(seq 1 24); do
  [[ "$(adb get-state 2>/dev/null | tr -d '\r')" == "device" ]] && break
  adb reconnect >/dev/null 2>&1 || true
  sleep 5
done
[[ "$(adb get-state 2>/dev/null | tr -d '\r')" == "device" ]] || { echo "::error::emulator never became adb-ready"; exit 1; }

# The bundle only loads when the device locale is Arabic.
adb shell settings put system system_locales ar-EG >/dev/null 2>&1 || true
adb reboot >/dev/null 2>&1 || true
timeout 300 adb wait-for-device || { echo "::error::emulator did not return after the locale reboot"; exit 1; }
sleep 40
adb shell wm dismiss-keyguard >/dev/null 2>&1 || true
adb shell settings put secure immersive_mode_confirmations confirmed >/dev/null 2>&1 || true
adb shell settings put global policy_control immersive.confirmations=confirmed >/dev/null 2>&1 || true
adb shell svc power stayon true >/dev/null 2>&1 || true

curl --fail --location --retry 3 --retry-all-errors -o build/test-game/mind-ar-hand.apk "$HAND_APK_URL" || {
  echo "::error::the hand-translated APK is not published"; exit 1; }
adb install -r build/test-game/mind-ar-hand.apk >/dev/null 2>&1 || { echo "::error::install failed"; exit 1; }
adb shell cmd package compile -m speed -f "$PKG" >/dev/null 2>&1 || true
adb shell am force-stop "$PKG" >/dev/null 2>&1 || true
adb shell am start -W -n "$PKG/mindustry.android.AndroidLauncher" >/dev/null 2>&1 || true
sleep 25
shot paragraph-01-menu.png

tap 411 850 "Campaign"
sleep 10
shot paragraph-02-after-campaign.png
sleep 8
shot paragraph-03-after-campaign-late.png

cp "$OUT/paragraph-03-after-campaign-late.png" "$OUT/last-frame.png" 2>/dev/null || true
# The planet screen is Arabic and already carries a two-line hint. Walk on from
# what it shows, and prove each tap moved the screen.
# The same screen drew Arabic at the campaign frame and English at the sector
# frame inside one process. Keep an unfiltered logcat around each of those two
# moments so a bundle reload can be found in the exact window between them.
adb logcat -d -v time > "$OUT/paragraph-logcat-02-campaign.txt" 2>/dev/null || true
tap_expect 324 1128 "planet Serpulo" "paragraph-04-after-planet.png"
tap_expect 539 2243 "confirm" "paragraph-05-after-confirm.png"
adb logcat -d -v time > "$OUT/paragraph-logcat-05-sector.txt" 2>/dev/null || true
# Come back to the same sector screen inside the same process and look again:
# a screen that is English on the first visit and Arabic on the second points
# at a bundle that is replaced during the transition, not at the screen.
adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1 || true
sleep 4
tap_expect 324 1128 "planet Serpulo again" "paragraph-05b-planet-again.png"
tap_expect 539 2243 "confirm again" "paragraph-05c-sector-again.png"

# On the second visit the sector map is Arabic, and its own button opens the
# tech tree - the screen the owner asked for by name.
tap_expect 780 2262 "tech tree" "paragraph-06-tech-tree.png"
adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1 || true
sleep 5
# Select the sector in the middle of the planet, then launch it.
tap_expect 539 1172 "sector hex" "paragraph-07-sector-selected.png"
tap_expect 537 2144 "launch" "paragraph-08-launching.png"
sleep 30
shot paragraph-09-ingame.png
sleep 20
shot paragraph-10-ingame-late.png
# The pause button sits in the top-left corner; the database entry is inside it.
tap_expect 70 90 "pause" "paragraph-11-pause.png"
tap_expect 540 1120 "database entry" "paragraph-12-database.png"
tap_expect 190 420 "first database item" "paragraph-13-item.png"
tap_expect 190 620 "second database item" "paragraph-14-item2.png"
tap_expect 540 1150 "sector" "paragraph-07-after-sector.png"
tap_expect 539 2243 "confirm/launch" "paragraph-08-ingame.png"
tap_expect 70 90 "pause" "paragraph-09-pause-menu.png"

adb shell dumpsys activity activities 2>/dev/null | grep -E 'topResumedActivity' | tail -n 1 | tr -d '\r' | sed 's/^/::notice::PARAGRAPH foreground /'
adb logcat -d -v brief 2>/dev/null | grep -E "$PKG|AndroidRuntime|FATAL" | tail -120 > "$OUT/paragraph-logcat.txt" || true
echo "::notice::PARAGRAPH done"
