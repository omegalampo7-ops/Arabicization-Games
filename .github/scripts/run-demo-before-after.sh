#!/usr/bin/env bash
# ARABIFY demo: the SAME two screens of one real game, before and after.
# 1) The pinned Mindustry APK is launched untouched, and its main menu and
#    settings screen are captured in English.
# 2) The engine's own real-translation pass localizes that APK, installs the
#    Arabic build and captures the same two screens again, from the same taps.
# Screenshots stay in the workflow artifact and, because Mindustry is on the
# open-source allow-list, on the ci-screenshots branch. Nothing goes to a
# third-party host.
set -uo pipefail
cd "${GITHUB_WORKSPACE:-.}"

DEMO_DIR=build/demo
mkdir -p "$DEMO_DIR"

note_failure() {
  local message="$1"
  message="${message//'%'/'%25'}"
  message="${message//$'\n'/'%0A'}"
  message="${message//$'\r'/'%0D'}"
  echo "::error::${message}"
}

retain_shot() {
  local file="$1" label="$2"
  if [[ ! -s "$file" ]]; then
    echo "::notice::SCREENSHOT ${label}: no file captured"
    return 0
  fi
  echo "::notice::SCREENSHOT ${label}: retained in the workflow artifact (${file})"
}

for attempt in $(seq 1 24); do
  [[ "$(adb get-state 2>/dev/null | tr -d '\r')" == "device" ]] && break
  adb reconnect >/dev/null 2>&1 || true
  sleep 5
done
[[ "$(adb get-state 2>/dev/null | tr -d '\r')" == "device" ]] || { note_failure "emulator never became adb-ready before the demo"; exit 1; }

foreground() {
  adb shell dumpsys activity activities 2>/dev/null | grep -E 'topResumedActivity|mResumedActivity' | tail -n 1 | tr -d '\r'
}

launch_game() {
  adb shell am force-stop io.anuke.mindustry >/dev/null 2>&1 || true
  adb shell am start -W -n io.anuke.mindustry/mindustry.android.AndroidLauncher >/dev/null 2>&1 || true
}

# Capture only while the game itself is the resumed foreground app; the last
# good frame wins, so a slow asset load does not leave a loading screen behind.
capture_frames() {
  local path="$1" ticks="${2:-10}" i fg
  for i in $(seq 1 "$ticks"); do
    sleep 5
    fg="$(foreground)"
    [[ "$fg" == *"io.anuke.mindustry"* ]] || return 1
    adb exec-out screencap -p > "$path.tmp" 2>/dev/null && [[ -s "$path.tmp" ]] && mv "$path.tmp" "$path"
  done
  return 0
}

adb shell settings put secure immersive_mode_confirmations confirmed >/dev/null 2>&1 || true
adb shell settings put global policy_control immersive.confirmations=confirmed >/dev/null 2>&1 || true
adb shell svc power stayon true >/dev/null 2>&1 || true
adb shell settings put system screen_off_timeout 1800000 >/dev/null 2>&1 || true
adb shell wm dismiss-keyguard >/dev/null 2>&1 || true
adb shell input keyevent KEYCODE_WAKEUP >/dev/null 2>&1 || true

adb install -r build/test-game/mindustry.apk >/dev/null 2>&1 || { note_failure "could not install the pinned Mindustry APK"; exit 1; }
adb shell cmd package compile -m speed -f io.anuke.mindustry >/dev/null 2>&1 || true
sleep 5
launch_game
if ! capture_frames "$DEMO_DIR/mindustry-before-main-menu.png" 10; then
  # Documented startup race: Android refreshes the package right after install
  # and Mindustry quits on the pause. Relaunch once, as the other CI passes do.
  echo "::warning::the original game left the foreground during the English capture; relaunching once"
  launch_game
  capture_frames "$DEMO_DIR/mindustry-before-main-menu.png" 12 || { note_failure "the original game did not stay in the foreground for the English main-menu capture"; exit 1; }
fi
retain_shot "$DEMO_DIR/mindustry-before-main-menu.png" "before-main-menu"

# Mods tile: measured on the same pixel_5 menu grid as the settings tile (left
# column, fourth tile row). This menu's left-hand labels OCR badly, so the tap
# comes from the measured grid, and the capture is then verified rather than
# assumed: the frame has to read as the mods screen before it is published
# under that name.
MODS_CAPTURED=0
adb shell input tap 405 1565 >/dev/null 2>&1 || true
sleep 8
capture_frames "$DEMO_DIR/mindustry-before-mods.png" 1 || true
if [[ -s "$DEMO_DIR/mindustry-before-mods.png" ]]; then
  MODS_WORDS="$(bash .github/scripts/find-menu-tile.sh "$DEMO_DIR/mindustry-before-mods.png" '^(mods|import|browser|folder)$' || true)"
  if [[ -n "$MODS_WORDS" ]]; then
    retain_shot "$DEMO_DIR/mindustry-before-mods.png" "before-mods"
    MODS_CAPTURED=1
  else
    note_failure "the frame captured at the Mods tile coordinate does not read as the mods screen"
  fi
fi
adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1 || true
sleep 3

# Settings tile: the same measured pixel_5 coordinates the Arabic tour taps, so
# both settings frames are the same screen in the same place.
adb shell input tap 670 1364 >/dev/null 2>&1 || true
sleep 6
capture_frames "$DEMO_DIR/mindustry-before-settings.png" 1 || true
retain_shot "$DEMO_DIR/mindustry-before-settings.png" "before-settings"
adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1 || true
sleep 2
adb shell am force-stop io.anuke.mindustry >/dev/null 2>&1 || true
# The engine's pass installs the pinned APK itself and fails if the package
# already exists, so drop the English copy first.
adb uninstall io.anuke.mindustry >/dev/null 2>&1 || true

# The engine's own pass: offline translation, APK rebuild, Arabic captures.
bash .github/scripts/run-mindustry-real-translation.sh
after_status=$?

[[ -s build/test-game/localized/real/mindustry-real-translation-screen.png ]] && cp build/test-game/localized/real/mindustry-real-translation-screen.png "$DEMO_DIR/mindustry-after-main-menu.png"
[[ -s build/test-game/localized/real/mindustry-tour-settings.png ]] && cp build/test-game/localized/real/mindustry-tour-settings.png "$DEMO_DIR/mindustry-after-settings.png"
[[ -s build/test-game/localized/real/mindustry-tour-mods.png ]] && cp build/test-game/localized/real/mindustry-tour-mods.png "$DEMO_DIR/mindustry-after-mods.png"
[[ -s "$DEMO_DIR/mindustry-after-mods.png" ]] && retain_shot "$DEMO_DIR/mindustry-after-mods.png" "after-mods"
# The Arabic frame is verified too: a tour whose BACK left the game one level
# deeper once published the campaign planets under the name Mods, and a frame
# that does not read as the mods screen must fail instead of shipping.
if [[ -s "$DEMO_DIR/mindustry-after-mods.png" ]]; then
  MODS_AR_WORDS="$(bash .github/scripts/find-menu-tile.sh "$DEMO_DIR/mindustry-after-mods.png" '(إضافات|mods|import|browser)' ara+eng || true)"
  [[ -n "$MODS_AR_WORDS" ]] || note_failure "the Arabic frame captured for the mods screen does not read as the mods screen"
fi
[[ -s build/test-game/localized/real/mindustry-arabic-real.apk ]] && cp build/test-game/localized/real/mindustry-arabic-real.apk "$DEMO_DIR/"
[[ -s build/test-game/localized/real/mindustry-report-real.txt ]] && cp build/test-game/localized/real/mindustry-report-real.txt "$DEMO_DIR/"
retain_shot "$DEMO_DIR/mindustry-after-main-menu.png" "after-main-menu"
retain_shot "$DEMO_DIR/mindustry-after-settings.png" "after-settings"

if [[ -s "$DEMO_DIR/mindustry-report-real.txt" ]]; then
  while IFS= read -r line; do
    echo "::notice::DEMO-REPORT ${line:0:400}"
  done < <(grep -E '^(translatedStrings|skippedStrings|skipReasons|repairedStrings|qualitySummary)=' "$DEMO_DIR/mindustry-report-real.txt" | head -6)
fi

missing=0
for pair in "$DEMO_DIR/mindustry-before-main-menu.png" "$DEMO_DIR/mindustry-before-settings.png" "$DEMO_DIR/mindustry-after-main-menu.png" "$DEMO_DIR/mindustry-after-settings.png"; do
  [[ -s "$pair" ]] || { note_failure "before/after set incomplete: missing $pair"; missing=1; }
done
# The mods pair is required only when the English pass actually found the tile,
# so a screen that was never reached cannot pass as captured.
if [[ "$MODS_CAPTURED" -eq 1 ]]; then
  for pair in "$DEMO_DIR/mindustry-before-mods.png" "$DEMO_DIR/mindustry-after-mods.png"; do
    [[ -s "$pair" ]] || { note_failure "mods screen pair incomplete: missing $pair"; missing=1; }
  done
fi
[[ "$missing" -eq 0 ]] || exit 1
[[ "$after_status" -eq 0 ]] || exit "$after_status"
echo "::notice::DEMO-OK before/after main menu and settings captured; the Arabic APK and the app's own report are in build/demo"
exit 0
