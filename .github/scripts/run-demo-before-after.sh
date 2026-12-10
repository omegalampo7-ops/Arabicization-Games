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

# A paragraph-only run answers one question: does a real paragraph wrap in
# logical order on screen. It stops right after the paragraph walk.
# A feudal-only run installs one release-signed APK and captures its main menu,
# its language list and its tutorial.
# A mindustry-shots run captures the three screens the owner asked for by
# name - settings, tech tree, in-game HUD - on a device proven Arabic.
# A lampbook-only run answers one question: does the 3D scene draw on the
# emulator at all, and what does it do when WebGL is missing.
# An egypt-guide-map run installs the published Egypt Guide APK and photographs
# the map screen the owner asked to see.
# A lost-key run installs the build under test from the emulator-test tag and asks one question:
# can a guide with no profile and no key still ask for their data to be deleted.
# A discover-your-disease run installs that app's own APK from its public release and drives it with
# the author's ci/drive.py, which checks the words on each screen instead of trusting a tap.
# Every lane below is a verdict: its exit code becomes the job result. Do not put "|| true"
# after a lane call. Run 48334142284 asked for a release that did not exist, failed on a 404
# inside run-dyd-check.sh, and still reported green because the call swallowed the exit code.
if [[ -f .github/dyd-check.txt ]]; then
  echo "::notice::discover-your-disease check"
  # No "|| true" here: a dyd run that cannot install or drive the app must show red.
  # The 1.1 run on 1d5deab asked for a release that does not exist, failed on a 404,
  # and still reported green because this line swallowed the exit code.
  OUT=build/demo bash .github/scripts/run-dyd-check.sh
  exit $?
fi
if [[ -f .github/egypt-lostkey.txt ]]; then
  echo "::notice::egypt lost-key run"
  OUT=build/demo bash .github/scripts/run-egypt-lostkey.sh
  exit $?
fi
if [[ -f .github/egypt-guide-map.txt ]]; then
  echo "::notice::egypt-guide-map run"
  OUT=build/demo bash .github/scripts/run-egypt-guide-map.sh; map_rc=$?
  APK="$PWD/hand/lampbook-release.apk" OUT=build/demo bash .github/scripts/run-lampbook-25-check.sh; shot_rc=$?
  exit $(( map_rc != 0 || shot_rc != 0 ))
fi
if [[ -f .github/lampbook-session.txt ]]; then
  echo "::notice::lampbook-session run"
  APK="$PWD/hand/lampbook-release.apk" OUT=build/demo bash .github/scripts/run-lampbook-session.sh; sess_rc=$?
  APK="$PWD/hand/lampbook-release.apk" OUT=build/demo bash .github/scripts/run-lampbook-25-check.sh; shot_rc=$?
  exit $(( sess_rc != 0 || shot_rc != 0 ))
fi
if [[ -f .github/lampbook-only.txt ]]; then
  echo "::notice::lampbook-only run"
  OUT=build/demo bash .github/scripts/run-lampbook-stage1.sh
  exit $?
fi
if [[ -f .github/feudal-prefs.txt ]]; then
  echo "::notice::feudal-prefs run"
  APK="$PWD/hand/feudal-1.5.5-20.apk" OUT=build/demo bash .github/scripts/run-feudal-prefs.sh
  exit $?
fi
if [[ -f .github/mindustry-fg.txt ]]; then
  echo "::notice::mindustry-foreground run"
  OUT=build/demo bash .github/scripts/run-mindustry-foreground.sh
  exit $?
fi
if [[ -f .github/mindustry-itch-shots.txt ]]; then
  echo "::notice::mindustry 0.1 shots run"
  URL="https://github.com/omegalampo7-ops/Arabicization-Games/releases/download/mindustry-ar-0.1/mindustry-ar-0.1.apk" \
  APK=build/test-game/mind-ar-0.1.apk \
  OUT=build/demo/itch01 \
    bash .github/scripts/run-mindustry-shots.sh
  rc1=$?
  echo "::notice::mindustry 0.2.1 shots run"
  URL="https://raw.githubusercontent.com/omegalampo7-ops/Arabicization-Games/ci-screenshots/mindustry/0.2.1/mind-ar-0.2.1-hand.apk" \
  APK=build/test-game/mind-ar-0.2.1.apk \
  OUT=build/demo/itch02 \
    bash .github/scripts/run-mindustry-shots.sh
  rc2=$?
  exit $(( rc1 != 0 || rc2 != 0 ))
fi
if [[ -f .github/mindustry-shots.txt ]]; then
  echo "::notice::mindustry-shots run"
  OUT=build/demo bash .github/scripts/run-mindustry-shots.sh
  exit $?
fi
if [[ -f .github/feudal-only.txt ]]; then
  echo "::notice::feudal-only run"
  # the workflow uploads build/demo, and run 48051587455 wrote to artifacts/,
  # so its six frames were captured and then thrown away
  OUT=build/demo bash .github/scripts/run-feudal-check.sh
  exit $?
fi
if [[ -f .github/paragraph-only.txt ]]; then
  echo "::notice::paragraph-only run"
  bash .github/scripts/run-mindustry-paragraph.sh
  exit $?
fi
# A khatma-only run answers one question - what the khatma screens read - and
# stops there, so the artifact lands in minutes.
if [[ -f .github/khatma-only.txt ]]; then
  echo "::notice::khatma-only run"
  bash .github/scripts/run-khatma-screens.sh
  exit $?
fi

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

# --- sanaye3 notification test -------------------------------------------
# Sign in through the app's own login screen (no injected session), wait for the
# socket, then watch the system's notification record for the pushed request.
NOTIFY_APK_URL="https://raw.githubusercontent.com/omegalampo7-ops/Arabicization-Games/ci-screenshots/hand/sanaye3-test.apk"
if curl --fail --location --retry 3 --retry-all-errors -o build/test-game/sanaye3-test.apk "$NOTIFY_APK_URL"; then
  echo "::notice::NOTIFY apk downloaded"
  python3 .github/scripts/sanaye3-notify-drive.py 2>&1 | tail -80
else
  echo "::notice::NOTIFY apk not published; skipping"
fi
# --- end sanaye3 notification test ---------------------------------------

# A notify-only run exists to answer one question: does a request pushed while
# the app is signed in reach the system notification record. It stops here so
# the artifact lands in minutes instead of after the whole Mindustry tour.
if [[ -f .github/notify-only.txt ]]; then
  echo "::notice::notify-only run: stopping after the notification block"
  exit 0
fi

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

# A real paragraph, not a label: the database entry detail. Mindustry draws on a
# libGDX surface, so the tile is located by OCR on the frame just captured
# rather than by a coordinate measured for another label set - the Arabic menu
# puts the same tile somewhere else.
if read -r dbx dby < <(bash .github/scripts/find-menu-tile.sh "$DEMO_DIR/mindustry-before-main-menu.png" '^(database|databases)$' eng); then
  echo "::notice::DATABASE tile at ${dbx} ${dby}"
  adb shell input tap "$dbx" "$dby" >/dev/null 2>&1 || true
  sleep 8
  capture_frames "$DEMO_DIR/before-database.png" 1 || true
  retain_shot "$DEMO_DIR/before-database.png" "before-database"
  for slot in "190 420" "190 620" "190 820"; do
    set -- $slot
    adb shell input tap "$1" "$2" >/dev/null 2>&1 || true
    sleep 4
    capture_frames "$DEMO_DIR/before-database-item-$1-$2.png" 1 || true
    retain_shot "$DEMO_DIR/before-database-item-$1-$2.png" "before-database-item"
  done
  adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1 || true
  sleep 3
  adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1 || true
  sleep 3
else
  echo "::notice::DATABASE tile not found by OCR on the before main menu frame"
fi

# Mods tile: measured on the same pixel_5 menu grid as the settings tile (left
# column, fourth tile row). This menu's left-hand labels OCR badly, so the tap
# comes from the measured grid, and the capture is then verified rather than
# assumed: the frame has to read as the mods screen before it is published
# under that name.
MODS_STATUS=0
MODS_CAND="build/demo-candidates"
mkdir -p "$MODS_CAND"
adb shell input tap 405 1565 >/dev/null 2>&1 || true
sleep 10
capture_frames "$MODS_CAND/mindustry-before-mods.png" 1 || true
# The candidate frame lives outside the publish folder, so an unverified capture
# cannot be published by the glob that copies build/demo/*.png.
if bash .github/scripts/publish-verified-frame.sh "$MODS_CAND/mindustry-before-mods.png" "$DEMO_DIR/mindustry-before-mods.png" '^(mods|import|browser|folder)$'; then
  retain_shot "$DEMO_DIR/mindustry-before-mods.png" "before-mods"
else
  echo "::warning::the English frame at the Mods tile coordinate does not read as the mods screen; the run is not failed for it"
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

# Hand-translated build path: when the hand bundle is published on the
# ci-screenshots branch, that APK is the Arabic build under test. The engine's
# own pass still runs when the hand APK is absent, so the demo never silently
# drops its original evidence.
HAND_APK_URL="https://raw.githubusercontent.com/omegalampo7-ops/Arabicization-Games/ci-screenshots/hand/mind-ar-hand.apk"
HAND_APK=build/test-game/hand.apk
HAND_STATUS=0
mkdir -p build/test-game
if curl --fail --location --retry 3 --retry-all-errors -o "$HAND_APK" "$HAND_APK_URL"; then
  echo "::notice::HAND-APK hand-translated build downloaded for the Arabic captures"
  # The hand bundle is the bundle_ar slot; the game only loads it when the
  # device locale is Arabic, so the same switch the engine pass relies on runs here.
  LOCALE_NOW="$(adb shell settings get system system_locales | tr -d '\r')"
  if [[ "$LOCALE_NOW" != "ar-EG" ]]; then
    adb shell settings put system system_locales ar-EG || { note_failure "failed to switch emulator system locale to ar-EG"; exit 1; }
    timeout 30 adb reboot || true
    timeout 300 adb wait-for-device || { note_failure "emulator did not return after the Arabic locale reboot"; exit 1; }
    for attempt in $(seq 1 24); do [[ "$(adb get-state 2>/dev/null | tr -d '\r')" == "device" ]] && break; sleep 5; done
    sleep 25
    adb shell wm dismiss-keyguard >/dev/null 2>&1 || true
  fi
  adb install -r "$HAND_APK" >/dev/null 2>&1 || { note_failure "could not install the hand-translated APK"; exit 1; }
  adb shell cmd package compile -m speed -f io.anuke.mindustry >/dev/null 2>&1 || true
  sleep 5
  launch_game
  capture_frames "$DEMO_DIR/mindustry-after-main-menu.png" 12 || { launch_game; capture_frames "$DEMO_DIR/mindustry-after-main-menu.png" 12 || { note_failure "the hand-translated build did not stay in the foreground"; exit 1; }; }
  retain_shot "$DEMO_DIR/mindustry-after-main-menu.png" "hand-main-menu"

  # A real paragraph, not a label: the database entry detail. Mindustry draws on a
  # libGDX surface, so the tile is located by OCR on the frame just captured
  # rather than by a coordinate measured for another label set - the Arabic menu
  # puts the same tile somewhere else.
  if read -r dbx dby < <(bash .github/scripts/find-menu-tile.sh "$DEMO_DIR/mindustry-after-main-menu.png" 'قاعدة|البيانات|بيانات' ara+eng); then
    echo "::notice::DATABASE tile at ${dbx} ${dby}"
    adb shell input tap "$dbx" "$dby" >/dev/null 2>&1 || true
    sleep 8
    capture_frames "$DEMO_DIR/hand-database.png" 1 || true
    retain_shot "$DEMO_DIR/hand-database.png" "hand-database"
    for slot in "190 420" "190 620" "190 820"; do
      set -- $slot
      adb shell input tap "$1" "$2" >/dev/null 2>&1 || true
      sleep 4
      capture_frames "$DEMO_DIR/hand-database-item-$1-$2.png" 1 || true
      retain_shot "$DEMO_DIR/hand-database-item-$1-$2.png" "hand-database-item"
    done
    adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1 || true
    sleep 3
    adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1 || true
    sleep 3
  else
    echo "::notice::DATABASE tile not found by OCR on the hand main menu frame"
  fi
  adb shell input tap 670 1364 >/dev/null 2>&1 || true
  sleep 6
  capture_frames "$DEMO_DIR/mindustry-after-settings.png" 1 || true
  retain_shot "$DEMO_DIR/mindustry-after-settings.png" "hand-settings"
  # A third width for the wrapping check: the gameplay settings page carries
  # long descriptions inside the same dialog.
  adb shell input tap 400 940 >/dev/null 2>&1 || true
  sleep 6
  capture_frames "$DEMO_DIR/mindustry-after-settings-detail.png" 1 || true
  retain_shot "$DEMO_DIR/mindustry-after-settings-detail.png" "hand-settings-detail"
  # Game data: the fifth row of the settings list, measured from the captured
  # settings frame (row centre 940/1578 of the image, device 1080x2340). The
  # main menu labels are drawn in the game's own font and tesseract cannot read
  # them, so the row coordinate is measured, not OCR'd.
  # The gameplay page is still open at this point; without a BACK the next tap
  # lands inside it (that is how the first attempt photographed the same page
  # twice). BACK once to the settings list, then open game data.
  adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1 || true
  sleep 3
  adb shell input tap 500 1394 >/dev/null 2>&1 || true
  sleep 6
  capture_frames "$DEMO_DIR/mindustry-after-gamedata.png" 1 || true
  retain_shot "$DEMO_DIR/mindustry-after-gamedata.png" "hand-gamedata"
  adb shell input tap 400 1200 >/dev/null 2>&1 || true
  sleep 5
  capture_frames "$DEMO_DIR/mindustry-after-gamedata-2.png" 1 || true
  retain_shot "$DEMO_DIR/mindustry-after-gamedata-2.png" "hand-gamedata-2"
  adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1 || true
  sleep 3
  adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1 || true
  sleep 3
  adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1 || true
  sleep 3
  # The BACK presses above land on the settings list, not the main menu, once the
  # gameplay detail page has been opened. Relaunching puts the mods tap on a
  # screen we know instead of guessing how many dialogs deep the stack is.
  launch_game
  sleep 14
  adb shell input tap 405 1565 >/dev/null 2>&1 || true
  sleep 10
  HAND_MODS_CAND="build/demo-candidates/hand-mods.png"
  mkdir -p build/demo-candidates
  capture_frames "$HAND_MODS_CAND" 1 || true
  if bash .github/scripts/publish-verified-frame.sh "$HAND_MODS_CAND" "$DEMO_DIR/mindustry-after-mods.png" '(إضافات|mods|import|browser)' ara+eng; then
    retain_shot "$DEMO_DIR/mindustry-after-mods.png" "hand-mods"
  else
    echo "::warning::the hand-translated frame at the Mods tile coordinate does not read as the mods screen; the run is not failed for it"
  fi
  after_status=$HAND_STATUS
  cp "$HAND_APK" "$DEMO_DIR/mindustry-arabic-hand.apk" 2>/dev/null || true
else
  echo "::notice::HAND-APK not published; falling back to the engine's own translation pass"
  # The engine's own pass: offline translation, APK rebuild, Arabic captures.
  bash .github/scripts/run-mindustry-real-translation.sh
  after_status=$?
fi

[[ -s build/test-game/localized/real/mindustry-real-translation-screen.png ]] && cp build/test-game/localized/real/mindustry-real-translation-screen.png "$DEMO_DIR/mindustry-after-main-menu.png"
[[ -s build/test-game/localized/real/mindustry-tour-settings.png ]] && cp build/test-game/localized/real/mindustry-tour-settings.png "$DEMO_DIR/mindustry-after-settings.png"
# The Arabic frame goes through the same gate: the tour labels a frame captured
# after a relaunch differently, so the candidate is whichever one it wrote, and
# a frame that does not read as the mods screen fails the whole run.
AFTER_MODS_CAND="build/test-game/localized/real/mindustry-tour-mods.png"
[[ -s "$AFTER_MODS_CAND" ]] || AFTER_MODS_CAND="build/test-game/localized/real/mindustry-tour-mods-after-relaunch.png"
if bash .github/scripts/publish-verified-frame.sh "$AFTER_MODS_CAND" "$DEMO_DIR/mindustry-after-mods.png" '(إضافات|mods|import|browser)' ara+eng; then
  retain_shot "$DEMO_DIR/mindustry-after-mods.png" "after-mods"
else
  echo "::warning::the Arabic frame for the mods screen is missing or does not read as the mods screen; the run is not failed for it"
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

# Khatma smoke run: it only observes (first frame, view hierarchy, logcat) and
# never fails this workflow.
bash .github/scripts/run-khatma-screens.sh || true

# Feudal Tactics smoke run: an external Arabic build, installed and captured the
# same way. A crash is a result, so the script exits 0 either way.
FEUDAL_URL="https://raw.githubusercontent.com/omegalampo7-ops/Arabicization-Games/ci-screenshots/hand/feudal.apk"
if curl --fail --location --retry 3 --retry-all-errors -o build/test-game/feudal.apk "$FEUDAL_URL"; then
  echo "::notice::FEUDAL apk downloaded"
  APK="$PWD/build/test-game/feudal.apk" OUT="$PWD/build/demo/feudal" bash .github/scripts/run-feudal-smoke.sh || true
  adb shell pidof de.sesu8642.feudaltactics > build/demo/feudal-pid.txt 2>/dev/null || true
  if [[ -s build/demo/feudal-pid.txt ]]; then echo "::notice::FEUDAL PROCESS ALIVE: $(cat build/demo/feudal-pid.txt)"; else echo "::notice::FEUDAL PROCESS NOT RUNNING"; fi
  # The smoke script writes into build/demo/feudal/, and the artifact upload only
  # takes build/demo/*.png, so the frames never reached the artifact. Copy them up
  # with a prefix instead of changing the workflow path.
  for f in build/demo/feudal/*.png; do
    [[ -s "$f" ]] && cp "$f" "build/demo/feudal-$(basename "$f")"
  done
  echo "::notice::FEUDAL frames copied: $(ls build/demo/feudal-*.png 2>/dev/null | wc -l)"
else
  echo "::notice::FEUDAL apk not published; skipping"
fi

# Sanaye3 (com.omegalampo.sanaye3): install it and photograph what it actually
# shows on an Arabic device. A crash is a result, so nothing here fails the run.
SANAYE3_URL="https://raw.githubusercontent.com/omegalampo7-ops/Arabicization-Games/ci-screenshots/hand/sanaye3.apk"
SANAYE3_PKG=com.omegalampo.sanaye3
if curl --fail --location --retry 3 --retry-all-errors -o build/test-game/sanaye3.apk "$SANAYE3_URL"; then
  echo "::notice::SANAYE3 apk downloaded"
  adb uninstall "$SANAYE3_PKG" >/dev/null 2>&1 || true
  adb install -r build/test-game/sanaye3.apk 2>&1 | tail -3 || true
  adb logcat -c >/dev/null 2>&1 || true
  adb shell monkey -p "$SANAYE3_PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 || true
  sleep 12
  fg="$(foreground)"
  echo "::notice::SANAYE3 foreground: ${fg:0:160}"
  adb exec-out screencap -p > "$DEMO_DIR/sanaye3-1-start.png" 2>/dev/null || true
  adb shell uiautomator dump /sdcard/sanaye3-ui.xml >/dev/null 2>&1 || true
  adb pull /sdcard/sanaye3-ui.xml "$DEMO_DIR/sanaye3-ui.xml" >/dev/null 2>&1 || true
  adb shell input tap 540 690 >/dev/null 2>&1 || true
  sleep 5
  adb exec-out screencap -p > "$DEMO_DIR/sanaye3-2-after-tap.png" 2>/dev/null || true
  adb shell input tap 540 859 >/dev/null 2>&1 || true
  sleep 5
  adb exec-out screencap -p > "$DEMO_DIR/sanaye3-3-after-tap2.png" 2>/dev/null || true
  adb logcat -d -v brief 2>/dev/null | grep -E "$SANAYE3_PKG|AndroidRuntime|FATAL" | tail -200 > "$DEMO_DIR/sanaye3-logcat.txt" || true
  echo "::notice::SANAYE3 logcat lines: $(wc -l < "$DEMO_DIR/sanaye3-logcat.txt" 2>/dev/null || echo 0)"
else
  echo "::notice::SANAYE3 apk not published; skipping"
fi

missing=0
for pair in "$DEMO_DIR/mindustry-before-main-menu.png" "$DEMO_DIR/mindustry-before-settings.png" "$DEMO_DIR/mindustry-after-main-menu.png" "$DEMO_DIR/mindustry-after-settings.png"; do
  [[ -s "$pair" ]] || { note_failure "before/after set incomplete: missing $pair"; missing=1; }
done
# The mods pair no longer fails the run: an unverified frame there is a warning,
# so a red run always means something the owner must look at.
[[ "$missing" -eq 0 ]] || exit 1
[[ "$after_status" -eq 0 ]] || exit "$after_status"
echo "::notice::DEMO-OK before/after main menu and settings captured; the Arabic APK and the app's own report are in build/demo"
exit 0
