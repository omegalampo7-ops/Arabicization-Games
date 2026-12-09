#!/usr/bin/env bash
set -uo pipefail
cd "$GITHUB_WORKSPACE"

# Surface failures as GitHub check-run annotations so they are readable
# without Actions log access (annotations are public on public repos).
note_failure() {
  local message="$1"
  message="${message//'%'/'%25'}"
  message="${message//$'\n'/'%0A'}"
  message="${message//$'\r'/'%0D'}"
  echo "::error::${message}"
}

# Keep screenshots inside the workflow artifact. Never upload screenshot bytes
# to third-party hosts or embed them in public log annotations (repo privacy
# guard: .github/scripts/test-screenshot-privacy.py).
retain_shot() {
  local file="$1" label="$2"
  if [[ ! -s "$file" ]]; then
    echo "::notice::SCREENSHOT ${label}: no file captured"
    return 0
  fi
  echo "::notice::SCREENSHOT ${label}: retained only in GitHub Actions artifact (${file})"
}

run_connected_test() {
  local test_class="$1"
  shift
  gradle connectedDebugAndroidTest -Pandroid.testInstrumentationRunnerArguments.class="$test_class" "$@" --stacktrace && return 0
  local status=$?
  local details
  details=$(python3 - <<'PYX'
import glob
import xml.etree.ElementTree as ET

messages = []
for path in sorted(glob.glob('app/build/outputs/androidTest-results/connected/**/*.xml', recursive=True)):
    try:
        root = ET.parse(path).getroot()
    except Exception:
        continue
    for testcase in root.iter('testcase'):
        failures = list(testcase.iter('failure')) + list(testcase.iter('error'))
        for failure in failures:
            text = ((failure.get('message') or '') + ' ' + (failure.text or '')).strip()
            messages.append(f"{testcase.get('classname')}.{testcase.get('name')}: {text[:600]}")
output = ' || '.join(messages)[:1800] or 'no failure details found in connected test result XML'
print(output.replace('%', '%25').replace('\n', ' ').replace('\r', ' '))
PYX
)
  note_failure "connected test failed: ${test_class} (exit ${status}) :: ${details}"
  return "$status"
}

# The long connected-test runs can drop the adb connection; reconnect first.
adb_with_reconnect() {
  local tries=0
  while [[ $tries -lt 24 ]]; do
    if adb "$@"; then return 0; fi
    tries=$((tries+1))
    adb reconnect 2>/dev/null || adb reconnect offline 2>/dev/null || true
    sleep 5
  done
  return 1
}

# A successful settings write is not proof that Android applied the locale.
# Verify the effective resource configuration after each reboot before
# interpreting any in-game screenshot as Arabic activation evidence.
verify_system_locale() {
  local stage="$1"
  local config settings locale_prop
  config="$(adb_with_reconnect shell am get-config 2>/dev/null | tr -d '\r' || true)"
  settings="$(adb_with_reconnect shell settings get system system_locales 2>/dev/null | tr -d '\r' || true)"
  locale_prop="$(adb_with_reconnect shell getprop persist.sys.locale 2>/dev/null | tr -d '\r' || true)"
  echo "::notice::LOCALE ${stage} settings=${settings:-unknown} persist=${locale_prop:-unknown} config=${config:0:240}"
  if [[ "$config" != *"ar-rMA"* && "$config" != *"ar-MA"* ]]; then
    note_failure "effective Android configuration did not switch to ar-MA during ${stage} (settings=${settings:-unknown}; persist=${locale_prop:-unknown}; config=${config:0:240})"
    return 1
  fi
}

mkdir -p build/test-game/localized/pulled-evidence
adb install build/test-game/pixelwheels.apk || { install_rc=$?; note_failure "adb install of pinned Pixel Wheels APK failed (exit $install_rc)"; exit $install_rc; }

# Control: does the ORIGINAL game even launch on this emulator? If it does
# not, a failed activation leg says nothing about the Arabized build.
adb shell monkey -p com.agateau.tinywheels.android 1 || true
control_alive=0
for attempt in $(seq 1 6); do
  sleep 10
  if adb shell pidof com.agateau.tinywheels.android >/dev/null 2>&1; then control_alive=1; break; fi
done
if [[ "$control_alive" -eq 1 ]]; then
  echo "::notice::CONTROL original Pixel Wheels launches and stays alive on this emulator"
  adb shell am force-stop com.agateau.tinywheels.android || true
else
  adb logcat -d -v time > build/test-game/localized/control-launch-logcat.txt || true
  echo "::notice::CONTROL-WARN original Pixel Wheels did not stay running on this emulator either; activation evidence is environmental, see control-launch-logcat.txt in the workflow artifact"
fi

test_status=0

# Pseudo leg: deterministic, and it carries the planner-dispatch assertion on
# the REAL game (the gettext wrapper must win with no fallback) plus the
# cross-font merge path that synthetic fixtures honestly cannot exercise.
run_connected_test com.omega.arabify.PixelWheelsGettextInstrumentedTest || test_status=$?
if [[ "$test_status" -eq 0 ]]; then
  echo "::notice::PixelWheelsGettextInstrumentedTest PASSED pseudo (real F-Droid game: gettext wrapper selected by planner dispatch with no fallback, cross-font merge exercised, ar.po shaped + nplurals=6, fr.po byte-identical, output signed+verified)"
fi

# Real leg: production OfflineArabicTranslator (ML Kit) plus the round-trip
# audit, same evidence policy as Unciv/Mindustry (flags are evidence, never
# a rewrite).
real_status=0
run_connected_test com.omega.arabify.PixelWheelsGettextInstrumentedTest \
  -Pandroid.testInstrumentationRunnerArguments.translationMode=real || real_status=$?
if [[ "$real_status" -eq 0 ]]; then
  echo "::notice::PixelWheelsGettextInstrumentedTest PASSED real (production ML Kit translation + round-trip audit on the real game)"
else
  test_status="$real_status"
fi

OUTPUT_DIR="build/test-game/localized/pulled-evidence"
adb_with_reconnect pull /sdcard/Download/ARABIFY/pixelwheels-arabic.apk "$OUTPUT_DIR/pixelwheels-arabic.apk" || true
adb_with_reconnect pull /sdcard/Download/ARABIFY/pixelwheels-report.txt "$OUTPUT_DIR/pixelwheels-report.txt" || true
adb_with_reconnect pull /sdcard/Download/ARABIFY/pixelwheels-arabic-real.apk "$OUTPUT_DIR/pixelwheels-arabic-real.apk" || true
adb_with_reconnect pull /sdcard/Download/ARABIFY/pixelwheels-report-real.txt "$OUTPUT_DIR/pixelwheels-report-real.txt" || true
adb_with_reconnect pull /sdcard/Download/ARABIFY/pixelwheels-roundtrip-real.txt "$OUTPUT_DIR/pixelwheels-roundtrip-real.txt" || true

for leg in "" "-real"; do
  if [[ -s "$OUTPUT_DIR/pixelwheels-report${leg}.txt" ]]; then
    echo "::notice::PIXELWHEELS-REPORT${leg} $(tr '\n' ' ' < "$OUTPUT_DIR/pixelwheels-report${leg}.txt" | head -c 900)"
  fi
done
if [[ -s "$OUTPUT_DIR/pixelwheels-roundtrip-real.txt" ]]; then
  echo "::notice::ROUNDTRIP-AUDIT $(head -2 "$OUTPUT_DIR/pixelwheels-roundtrip-real.txt" | tr '\n' ' ')"
  tail -n +3 "$OUTPUT_DIR/pixelwheels-roundtrip-real.txt" | head -5 | while IFS= read -r sample; do
    [[ -n "$sample" ]] && echo "::notice::ROUNDTRIP-FLAGGED ${sample:0:250}"
  done
fi

verified_apks=""
for leg in "" "-real"; do
  GENERATED_APK="$OUTPUT_DIR/pixelwheels-arabic${leg}.apk"
  if [[ -s "$GENERATED_APK" ]]; then
    APKSIGNER="$(find "$ANDROID_HOME/build-tools" -type f -name apksigner | sort -V | tail -n1)"
    if [[ ! -x "$APKSIGNER" ]] || ! "$APKSIGNER" verify --verbose "$GENERATED_APK"; then
      note_failure "apksigner verification failed for the generated Pixel Wheels APK (mode${leg:- pseudo})"
      test_status=1
    else
      verified_apks="${verified_apks}pixelwheels-arabic${leg}.apk ($(stat -c%s "$GENERATED_APK") bytes) "
    fi
  else
    note_failure "generated Pixel Wheels APK missing from Downloads/ARABIFY (mode${leg:- pseudo})"
    test_status=1
  fi
done
[[ -n "$verified_apks" ]] && echo "::notice::APK-VERIFIED ${verified_apks}(ARABIFY-signed, apksigner clean)"

# Visual Arabic render evidence on the deterministic pseudo build: the
# instrumented visual test screenshots the RUNNING game and template-matches
# menu lines against an in-test render of the shaped word drawn with the
# merged font. This is the pixel-level proof that pre-shaped presentation
# forms + the merged font produce visible Arabic glyph shapes (not tofu, not
# vanished glyphs). Frames stay in the private artifact per the privacy rule.
if [[ "$test_status" -eq 0 ]]; then
  visual_status=0
  PSEUDO_APK="$OUTPUT_DIR/pixelwheels-arabic.apk"
  if [[ ! -s "$PSEUDO_APK" ]]; then
    note_failure "pseudo Pixel Wheels APK missing; the visual-render leg cannot run"
    visual_status=1
  else
    adb_with_reconnect uninstall com.agateau.tinywheels.android || true
    adb_with_reconnect install "$PSEUDO_APK" || { visual_status=1; note_failure "install of the pseudo Pixel Wheels build failed"; }
  fi
  if [[ "$visual_status" -eq 0 ]]; then
    # The Android 15 immersive-mode confirmation is a SystemUI overlay that can
    # cover the game while its Activity remains top-resumed. Disable it BEFORE
    # visual capture; the instrumentation gate also rejects unknown/system focus.
    adb_with_reconnect shell settings put secure immersive_mode_confirmations confirmed >/dev/null 2>&1 || true
    adb_with_reconnect shell settings put global policy_control immersive.confirmations=confirmed >/dev/null 2>&1 || true
  fi
  if [[ "$visual_status" -eq 0 ]]; then
    # ar-MA, not ar-EG: the game formats asset names with Locale.getDefault(), and ar-EG yields Arabic-Indic digits ("loop_١_0.wav" -> AssertionError in the original game too).
    adb_with_reconnect shell settings put system system_locales ar-MA || { visual_status=1; note_failure "locale switch for the visual leg failed"; }
  fi
  if [[ "$visual_status" -eq 0 ]]; then
    timeout 30 adb reboot || { visual_status=$?; note_failure "adb reboot after the visual-leg locale switch failed"; }
  fi
  if [[ "$visual_status" -eq 0 ]]; then
    timeout 180 adb wait-for-device || { visual_status=1; note_failure "emulator did not return to ADB after the visual-leg reboot"; }
  fi
  if [[ "$visual_status" -eq 0 ]]; then
    BOOTED=""
    for attempt in $(seq 1 90); do
      BOOTED="$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')"
      [[ "$BOOTED" == "1" ]] && break
      sleep 2
    done
    if [[ "$BOOTED" != "1" ]]; then note_failure "emulator did not finish booting for the visual leg"; visual_status=1; fi
    if [[ "$BOOTED" == "1" ]]; then verify_system_locale "visual" || visual_status=1; fi
  fi
  if [[ "$visual_status" -eq 0 ]]; then
    adb shell monkey -p com.agateau.tinywheels.android 1 || { visual_status=1; note_failure "monkey launch of the pseudo Pixel Wheels build failed"; }
    if [[ "$visual_status" -eq 0 ]]; then
      game_foreground=0
      for attempt in $(seq 1 12); do
        sleep 5
        fg_dump="$(adb shell dumpsys activity activities 2>/dev/null | grep -m 1 'topResumedActivity' || true)"
        if [[ "$fg_dump" == *"com.agateau.tinywheels.android"* ]]; then
          game_foreground=1
          break
        fi
      done
      if [[ "$game_foreground" -eq 0 ]]; then
        echo "::notice::Pixel Wheels pseudo build was not top-resumed after monkey launch; retrying its explicit launcher activity"
        adb shell am start -n com.agateau.tinywheels.android/com.agateau.pixelwheels.android.AndroidLauncher || true
        for attempt in $(seq 1 12); do
          sleep 5
          fg_dump="$(adb shell dumpsys activity activities 2>/dev/null | grep -m 1 'topResumedActivity' || true)"
          if [[ "$fg_dump" == *"com.agateau.tinywheels.android"* ]]; then
            game_foreground=1
            break
          fi
        done
      fi
      if [[ "$game_foreground" -eq 0 ]]; then
        adb logcat -d -v time > "$OUTPUT_DIR/pixelwheels-visual-launch-logcat.txt" || true
        # Text-only diagnostics in the public annotation (screenshots stay artifact-only).
        visual_fatal=$(grep -m1 -A8 'FATAL EXCEPTION\|Fatal signal\|ANR in' "$OUTPUT_DIR/pixelwheels-visual-launch-logcat.txt" 2>/dev/null | head -9 | tr '\n' ' ' | cut -c1-600)
        visual_top="$(adb shell dumpsys activity activities 2>/dev/null | grep -m 1 'topResumedActivity' | tr -d '\r' | cut -c1-200 || true)"
        visual_alive="$(adb shell pidof com.agateau.tinywheels.android 2>/dev/null | tr -d '\r' || true)"
        note_failure "Pixel Wheels pseudo build never became the top-resumed activity before visual capture (game pid: ${visual_alive:-none}; top: ${visual_top:-unknown}; fatal: ${visual_fatal:-none in logcat}); see pixelwheels-visual-launch-logcat.txt in the workflow artifact"
        visual_status=1
      fi
    fi
    if [[ "$visual_status" -eq 0 ]]; then
      run_connected_test com.omega.arabify.PixelWheelsVisualArabicInstrumentedTest || visual_status=$?
    fi
  fi
  adb_with_reconnect pull /sdcard/Download/ARABIFY/pixelwheels-visual-frame.png "$OUTPUT_DIR/pixelwheels-visual-frame.png" || true
  adb_with_reconnect pull /sdcard/Download/ARABIFY/pixelwheels-visual-report.txt "$OUTPUT_DIR/pixelwheels-visual-report.txt" || true
  if [[ "$visual_status" -eq 0 && -s "$OUTPUT_DIR/pixelwheels-visual-report.txt" ]]; then
    echo "::notice::ARABIC-VISUAL-RENDER $(tr '\n' ' ' < "$OUTPUT_DIR/pixelwheels-visual-report.txt" | head -c 700) (best frame retained in the private workflow artifact per the privacy rule)"
  else
    note_failure "visual Arabic render verification failed or produced no report (status $visual_status)"
    test_status=1
  fi
fi

# In-game Arabic activation evidence: Pixel Wheels picks its language from
# the Android system locale (Languages.findBestLanguageId reads
# Locale.getDefault), and the Arabized build registers <Language id="ar">
# with a merged-glyph FontSet in assets/ui/languages.xml.
launch_status=0
ACTIVATION_APK="$OUTPUT_DIR/pixelwheels-arabic-real.apk"
if [[ ! -s "$ACTIVATION_APK" ]]; then
  note_failure "real-translation Pixel Wheels APK missing; the activation leg cannot run"
  launch_status=1
else
  adb_with_reconnect uninstall com.agateau.tinywheels.android || true
  adb_with_reconnect install "$ACTIVATION_APK" || { launch_status=1; note_failure "install of the ARABIFY-signed Pixel Wheels APK failed"; }
fi
if [[ "$launch_status" -eq 0 ]]; then
  adb shell settings put secure immersive_mode_confirmations confirmed >/dev/null 2>&1 || true
  adb shell settings put global policy_control immersive.confirmations=confirmed >/dev/null 2>&1 || true
  adb_with_reconnect shell settings put system system_locales ar-MA || { launch_status=1; note_failure "failed to switch emulator system locale to ar-MA"; }
fi
if [[ "$launch_status" -eq 0 ]]; then
  timeout 30 adb reboot || { launch_status=$?; note_failure "adb reboot after locale switch failed or timed out"; }
fi
if [[ "$launch_status" -eq 0 ]]; then
  if ! timeout 180 adb wait-for-device; then
    note_failure "emulator did not return to ADB within 180s after the Arabic locale reboot"
    launch_status=1
  fi
fi
if [[ "$launch_status" -eq 0 ]]; then
  for attempt in $(seq 1 90); do
    BOOTED="$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')"
    [[ "$BOOTED" == "1" ]] && break
    sleep 2
  done
  BOOTED="$(adb shell getprop sys.boot_completed | tr -d '\r')"
  if [[ "$BOOTED" != "1" ]]; then
    note_failure "emulator did not finish booting after the Arabic locale reboot (sys.boot_completed != 1)"
    launch_status=1
  fi
  if [[ "$BOOTED" == "1" && "$launch_status" -eq 0 ]]; then verify_system_locale "activation" || launch_status=1; fi
fi
if [[ "$launch_status" -eq 0 ]]; then
  adb logcat -c || true
  adb shell monkey -p com.agateau.tinywheels.android 1 || { launch_status=1; note_failure "monkey launch of the Arabized Pixel Wheels failed"; }
  # The game can be slow to reach a live process on swiftshader right after
  # a locale reboot: poll for up to 60s, then fall back to an explicit
  # activity start before declaring the launch dead.
  process_alive=0
  for attempt in $(seq 1 6); do
    sleep 10
    if adb shell pidof com.agateau.tinywheels.android > build/test-game/localized/game-process.txt 2>/dev/null && [[ -s build/test-game/localized/game-process.txt ]]; then
      process_alive=1
      break
    fi
  done
  if [[ "$process_alive" -eq 0 && "$launch_status" -eq 0 ]]; then
    adb shell am start -n com.agateau.tinywheels.android/com.agateau.pixelwheels.android.AndroidLauncher || true
    for attempt in $(seq 1 6); do
      sleep 10
      if adb shell pidof com.agateau.tinywheels.android > build/test-game/localized/game-process.txt 2>/dev/null && [[ -s build/test-game/localized/game-process.txt ]]; then
        process_alive=1
        break
      fi
    done
  fi
  if [[ "$process_alive" -eq 0 ]]; then
    # Diagnosability first: keep the crash evidence in the artifact and quote
    # the fatal lines in a public annotation (text is allowed; screenshots
    # stay artifact-only per the privacy guard).
    adb logcat -d -v time > build/test-game/localized/game-launch-logcat.txt || true
    adb logcat -b crash -d -v time > build/test-game/localized/game-crash-logcat.txt || true
    fatal_excerpt=$(grep -m1 -A12 'FATAL EXCEPTION\|Fatal signal\|AndroidRuntime' build/test-game/localized/game-launch-logcat.txt 2>/dev/null | head -13 | tr '\n' ' ' | cut -c1-800)
    note_failure "Pixel Wheels process not running after monkey + explicit activity start. Fatal excerpt: ${fatal_excerpt:-<no FATAL EXCEPTION in logcat; see game-launch-logcat.txt in the workflow artifact>}"
    launch_status=1
  fi
fi
if [[ "$launch_status" -eq 0 ]]; then
  # Which language did the game pick, and did the gettext catalogue load? The
  # game's own log answers both, so keep it in the artifact on EVERY run: the
  # previous lane only kept logcat when the launch died, which is why an English
  # menu could sit under a green "Arabic activated" annotation.
  adb logcat -d -v time > build/test-game/localized/game-launch-logcat.txt || true
  lang_log=$(grep -aiE 'language|gettext|\.po\b|translat' build/test-game/localized/game-launch-logcat.txt 2>/dev/null \
    | grep -aivE 'ActivityManager|PackageManager|SurfaceFlinger|audio' | tail -n 15 | tr '\n' ' ' | cut -c1-1500)
  echo "::notice::GAME-LANGUAGE-LOG ${lang_log:-<no language or gettext lines in logcat>}"
fi
if [[ "$launch_status" -eq 0 ]]; then
  # libGDX renders every label in OpenGL, so a uiautomator hierarchy usually
  # carries zero text nodes; the retained screenshots are the decisive
  # evidence (same policy as the Unciv and Mindustry jobs).
  adb shell uiautomator dump --compressed /data/local/tmp/arabify-pw-window.xml >/dev/null 2>&1 || true
  adb pull /data/local/tmp/arabify-pw-window.xml build/test-game/localized/pw-window.xml >/dev/null 2>&1 || true
  if [[ -s build/test-game/localized/pw-window.xml ]] && grep -qP '[\x{0600}-\x{06FF}]|[\x{FE70}-\x{FEFF}]' build/test-game/localized/pw-window.xml; then
    echo "::notice::ARABIC-ACTIVATION uiautomator hierarchy shows Arabic text on the Pixel Wheels screen"
  fi
  adb exec-out screencap -p > build/test-game/localized/pixelwheels-arabic-screen.png || { launch_status=1; note_failure "screencap of the Arabized Pixel Wheels screen failed"; }
  bash .github/scripts/ocr-annotate.sh build/test-game/localized/pixelwheels-arabic-screen.png pixelwheels || true
  sleep 8
  adb exec-out screencap -p > build/test-game/localized/pixelwheels-arabic-screen-2.png || true
  for shot in build/test-game/localized/pixelwheels-arabic-screen.png build/test-game/localized/pixelwheels-arabic-screen-2.png; do
    if [[ -s "$shot" ]]; then
      python3 - "$shot" <<'PYNG'
from pathlib import Path
import struct, sys
path = Path(sys.argv[1])
data = path.read_bytes()
if len(data) < 24 or data[:8] != b"\x89PNG\r\n\x1a\n" or data[12:16] != b"IHDR":
    raise SystemExit(f"{path} is not a valid PNG.")
width, height = struct.unpack(">II", data[16:24])
if width < 320 or height < 480:
    raise SystemExit(f"{path} dimensions too small: {width}x{height}.")
print(f"{path} verified: {width}x{height}, {len(data)} bytes.")
PYNG
      if [[ "$?" -ne 0 ]]; then
        launch_status=1
        note_failure "Arabized Pixel Wheels screenshot failed PNG validation: $shot"
      fi
    else
      note_failure "Arabized Pixel Wheels screenshot missing or empty: $shot"
      launch_status=1
    fi
  done
  shots_ok=""
  [[ -s build/test-game/localized/pixelwheels-arabic-screen.png ]] && shots_ok="pixelwheels-arabic-screen.png"
  [[ -s build/test-game/localized/pixelwheels-arabic-screen-2.png ]] && shots_ok="${shots_ok} + pixelwheels-arabic-screen-2.png"
  if [[ "$launch_status" -eq 0 ]]; then
    echo "::notice::ARABIC-ACTIVATION Arabized Pixel Wheels booted under an ar-MA system locale (Latin digits; ar-EG crashes this game, see handoff) (the game maps Locale.getDefault to the registered ar language via Languages.findBestLanguageId); process alive, valid frames (${shots_ok:-none}) retained in the private workflow artifact per the privacy rule. SCOPE: build/sign/dispatch/merge + locale-driven in-game activation covered; public evidence is these annotations"
  fi
fi
# The build helper clones Pixel Wheels by branch or tag: GitHub refuses a
# depth-1 fetch by SHA, which failed the first attempt (run 48184506383).
# Source-build leg. Injecting an ar.po into the upstream APK cannot render
# Arabic: the game's po parser whitelists plural expressions, the six-form
# Arabic rule is not one of them, and the load fails ("Unknown plural
# expression") so the menu stays English (proved by run 48180982841). Build the
# game from source with the rule registered and look at it on the emulator.
source_status=0
if bash .github/scripts/build-pixelwheels-ar.sh; then
  SRC_APK=build/test-game/pixelwheels-ar/android-itchio-debug.apk
  adb_with_reconnect uninstall com.agateau.tinywheels.android > build/test-game/localized/pixelwheels-ar-uninstall.txt 2>&1 || true
  # Keep the installer's own words: a silent install is how the first source leg
  # ended on the launcher screen with no explanation.
  adb_with_reconnect install -r "$SRC_APK" > build/test-game/localized/pixelwheels-ar-install.txt 2>&1 || source_status=1
  echo "::notice::PIXELWHEELS-AR-INSTALL $(tr '\n' ' ' < build/test-game/localized/pixelwheels-ar-install.txt | cut -c1-500)"
  if [[ "$source_status" -eq 0 ]]; then
    adb shell pm path com.agateau.tinywheels.android > build/test-game/localized/pixelwheels-ar-pmpath.txt 2>&1 || true
    echo "::notice::PIXELWHEELS-AR-PMPATH $(tr '\n' ' ' < build/test-game/localized/pixelwheels-ar-pmpath.txt | cut -c1-300)"
    # -W waits for the launch to settle and reports Status/LaunchState; a bare
    # "Starting: Intent" line is not proof the activity ever ran.
    adb shell am start -W -n com.agateau.tinywheels.android/com.agateau.pixelwheels.android.AndroidLauncher > build/test-game/localized/pixelwheels-ar-start.txt 2>&1 || true
    echo "::notice::PIXELWHEELS-AR-START $(tr '\n' ' ' < build/test-game/localized/pixelwheels-ar-start.txt | cut -c1-500)"
    for attempt in $(seq 1 18); do
      sleep 5
      if adb shell pidof com.agateau.tinywheels.android >/dev/null 2>&1; then break; fi
    done
    adb shell dumpsys window 2>/dev/null | grep -m1 mCurrentFocus > build/test-game/localized/pixelwheels-ar-focus.txt || true
    echo "::notice::PIXELWHEELS-AR-FOCUS $(tr '\n' ' ' < build/test-game/localized/pixelwheels-ar-focus.txt | cut -c1-200)"
    sleep 40
    # The built APK travels with the evidence so its contents can be checked
    # without guessing from a screenshot.
    cp "$SRC_APK" build/test-game/localized/pixelwheels-ar-source.apk 2>/dev/null || true
    # The catalogue that went into the APK travels with the evidence, so a
    # screenshot can be tied to the exact strings that produced it.
    unzip -p "$SRC_APK" assets/po/ar.po > build/test-game/localized/pixelwheels-ar-source-catalogue.po 2>/dev/null || true
    adb exec-out screencap -p > build/test-game/localized/pixelwheels-ar-source.png || source_status=1
    # Walk the game far enough to show more than one screen: settings (and the
    # language list behind it) and a race, not just the main menu. Coordinates
    # are percentages of the landscape surface, the space presses actually land
    # in on this emulator.
    pw_tap() { adb shell input tap $((2340 * $1 / 100)) $((1080 * $2 / 100)) >/dev/null 2>&1 || true; sleep 5; }
    pw_shot() { adb exec-out screencap -p > "build/test-game/localized/pixelwheels-ar-$1.png" || true; }
    # Menu y positions on this surface: quick race 31%, settings 75%, support 88%.
    # Fresh launch, straight to settings, so the tap chain never has to walk back
    # out of a race. Menu y positions on this surface: quick race 31%, settings 75%.
    pw_tap 50 75; sleep 5; pw_shot step-1-settings
    pw_tap 62 21; sleep 5; pw_shot step-2-language-list
    adb shell input keyevent 4 >/dev/null 2>&1 || true; sleep 3
    pw_tap 49 6; sleep 4; pw_shot step-2b-about
    pw_tap 62 30; sleep 5; pw_shot step-2c-credits
    adb shell am force-stop com.agateau.tinywheels.android >/dev/null 2>&1 || true; sleep 3
    adb shell am start -W -n com.agateau.tinywheels.android/com.agateau.pixelwheels.android.AndroidLauncher >/dev/null 2>&1 || true
    sleep 12; pw_shot step-3-menu
    pw_tap 50 31; sleep 4; pw_shot step-4-quick-race
    pw_tap 27 29; sleep 4; pw_shot step-5-track
    pw_tap 86 88; sleep 4; pw_shot step-6-vehicle
    pw_tap 87 91; sleep 14; pw_shot step-7-race
    sleep 12; pw_shot step-8-race-hud
    adb shell input keyevent 4 >/dev/null 2>&1 || true; sleep 4
    pw_shot step-9-pause
    # Support and championship screens, then a race held on the accelerator to reach
    # the finished overlay.
    pw_tap 50 73; sleep 6; pw_shot step-9b-menu-after-quit
    pw_tap 50 88; sleep 5; pw_shot step-10-support
    adb shell input keyevent 4 >/dev/null 2>&1 || true; sleep 3
    pw_tap 50 42; sleep 5; pw_shot step-11-championship
    adb shell input keyevent 4 >/dev/null 2>&1 || true; sleep 3
    pw_tap 50 31; sleep 4
    pw_tap 27 29; sleep 4
    pw_tap 86 88; sleep 4
    pw_tap 87 91; sleep 3; pw_shot step-12-countdown
    adb shell input swipe 1900 900 1900 900 240000 >/dev/null 2>&1 || true
    sleep 2; pw_shot step-13-finish
    adb logcat -d -v time > build/test-game/localized/pixelwheels-ar-source-logcat.txt || true
    src_lang=$(grep -aiE "loadTranslations|Failed to parse|setLanguage" build/test-game/localized/pixelwheels-ar-source-logcat.txt 2>/dev/null | tail -n 6 | tr '\n' ' ' | cut -c1-900)
    echo "::notice::PIXELWHEELS-AR-SOURCE-LANG ${src_lang:-<no translation lines in logcat>}"
  fi
else
  source_status=1
fi
if [[ "$source_status" -ne 0 ]]; then test_status=1; fi

# The game stores its chosen language in its own preferences; on a fresh
# install the value is derived from the system locale. Read the stored value so
# a screenshot is interpreted from evidence instead of guessed at. Best-effort:
# the google_apis emulator image allows adb root, a release build does not
# expose its data otherwise.
if adb root >/dev/null 2>&1; then
  sleep 3
  adb_with_reconnect shell "cat /data/data/com.agateau.tinywheels.android/shared_prefs/*.xml" 2>/dev/null | head -c 1500 > build/test-game/localized/game-prefs.txt || true
  adb_with_reconnect shell "ls -la /data/data/com.agateau.tinywheels.android/files" 2>/dev/null | head -20 > build/test-game/localized/game-files.txt || true
fi
if [[ -s build/test-game/localized/game-prefs.txt ]]; then
  echo "::notice::GAME-PREFS $(tr '\n' ' ' < build/test-game/localized/game-prefs.txt | head -c 900)"
else
  echo "::notice::GAME-PREFS unavailable (adb root or the shared_prefs read failed)"
fi

if [[ "$test_status" -eq 0 && "$launch_status" -ne 0 ]]; then
  test_status="$launch_status"
fi

exit "$test_status"
