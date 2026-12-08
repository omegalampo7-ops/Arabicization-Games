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

# The planet screen is Arabic and already carries a two-line hint. Walk on from
# what it shows: the Serpulo card, then the confirm button at the bottom.
tap 312 1083 "planet Serpulo"
sleep 8
shot paragraph-04-after-planet.png
tap 539 2243 "confirm"
sleep 10
shot paragraph-05-after-confirm.png
sleep 6
shot paragraph-06-sector-map-late.png
# A sector in the middle of the map, then the confirm button again.
tap 540 1150 "sector"
sleep 8
shot paragraph-07-after-sector.png
tap 539 2243 "confirm/launch"
sleep 14
shot paragraph-08-ingame.png
# The pause menu carries the database entry.
tap 70 90 "pause"
sleep 5
shot paragraph-09-pause-menu.png

adb shell dumpsys activity activities 2>/dev/null | grep -E 'topResumedActivity' | tail -n 1 | tr -d '\r' | sed 's/^/::notice::PARAGRAPH foreground /'
adb logcat -d -v brief 2>/dev/null | grep -E "$PKG|AndroidRuntime|FATAL" | tail -120 > "$OUT/paragraph-logcat.txt" || true
echo "::notice::PARAGRAPH done"
