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
# to third-party hosts or embed them in public log annotations.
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
  gradle connectedDebugAndroidTest -Pandroid.testInstrumentationRunnerArguments.class="$test_class" --stacktrace && return 0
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

mkdir -p build/test-game/localized
# --- capture lane: Feudal Tactics first, then Mindustry 0.1 vs 0.2.1 ---
HAND_TOUR_DIR="build/test-game/localized"
mkdir -p "$HAND_TOUR_DIR"
shot(){ adb exec-out screencap -p > "$HAND_TOUR_DIR/$1.png" 2>/dev/null; echo "shot $1 $(stat -c%s "$HAND_TOUR_DIR/$1.png" 2>/dev/null)"; }

FIX_APK="build/test-game/mind-ar-0.2.6fix3.apk"
curl -fsSL -o "$FIX_APK" "https://raw.githubusercontent.com/omegalampo7-ops/Arabicization-Games/ci-screenshots/mindustry/0.2.6fix3/mind-ar-0.2.6fix3.apk" || { echo "::error::0.2.6fix download failed"; exit 1; }
FIX_SHA="$(sha256sum "$FIX_APK" | cut -d' ' -f1)"
echo "FIX-APK-SHA256 $FIX_SHA $(stat -c%s "$FIX_APK")"
[[ "$FIX_SHA" == "7352d0278765b93c6e750532212f305b763ae7a22a9a28f991beddb4cca50aff" ]] || { echo "::error::0.2.6fix hash mismatch $FIX_SHA"; exit 1; }
AAPT2="$(find "$ANDROID_HOME/build-tools" -type f -name aapt2 | sort -V | tail -n1)"
echo "FIX-APK-BADGING $("$AAPT2" dump badging "$FIX_APK" 2>/dev/null | head -1)"
echo "FIX-APK-BUNDLE-SHA256 $(unzip -p "$FIX_APK" assets/bundles/bundle_ar.properties | sha256sum | cut -d' ' -f1)"
cp "$FIX_APK" "$HAND_TOUR_DIR/mind-ar-0.2.6fix3.apk"

AUTH="$(git config --get http.https://github.com/.extraheader 2>/dev/null | sed 's/.*basic //')"
if [[ -n "$AUTH" ]]; then
  GHTOK="$(printf '%s' "$AUTH" | base64 -d 2>/dev/null | sed 's/^x-access-token://')"
  curl -sL -H "Authorization: Bearer $GHTOK" -H "Accept: application/octet-stream" -o build/test-game/feudal.apk "https://api.github.com/repos/omegalampo7-ops/Arabicization-Games/releases/assets/859003595"
fi
FEUDAL_SHA="$(sha256sum build/test-game/feudal.apk 2>/dev/null | cut -d' ' -f1)"
echo "FEUDAL-SHA256 $FEUDAL_SHA $(stat -c%s build/test-game/feudal.apk 2>/dev/null)"

adb root >/dev/null 2>&1 || true
sleep 3
adb wait-for-device
adb shell 'setprop persist.sys.locale ar-EG' >/dev/null 2>&1 || true
adb shell 'setprop persist.sys.language ar; setprop persist.sys.country EG' >/dev/null 2>&1 || true
adb shell settings put system system_locales ar-EG >/dev/null 2>&1 || true
adb reboot >/dev/null 2>&1 || true
timeout 300 adb wait-for-device || true
for attempt in $(seq 1 150); do [[ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" == "1" ]] && break; sleep 2; done
sleep 5
echo "LOCALE $(adb shell getprop persist.sys.locale 2>/dev/null | tr -d '\r')"
adb shell wm dismiss-keyguard >/dev/null 2>&1 || true
adb shell settings put secure immersive_mode_confirmations confirmed >/dev/null 2>&1 || true
adb shell svc power stayon true >/dev/null 2>&1 || true
adb shell input keyevent KEYCODE_WAKEUP >/dev/null 2>&1 || true

# --- Feudal Tactics ---
if [[ "$FEUDAL_SHA" == "1560a4e859fd418db629f113121123c1a3e0da61d9c94f9160ac907264c7ef4b" ]]; then
  adb install -r build/test-game/feudal.apk || adb install build/test-game/feudal.apk || echo "::error::feudal install failed"
  adb shell cmd package compile -m speed -f com.omegasong.feudaltactics >/dev/null 2>&1 || true
  echo "FEUDAL-ACTIVITY $(adb shell cmd package resolve-activity --brief com.omegasong.feudaltactics 2>/dev/null | tail -1 | tr -d '\r')"
  adb shell monkey -p com.omegasong.feudaltactics -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 || true
  sleep 30; shot 00-feudal-menu
  adb shell input tap 364 838
  sleep 10; shot 01-feudal-play
  sleep 6; shot 02-feudal-play-late
  adb shell input keyevent KEYCODE_BACK
  sleep 6; shot 03-feudal-back
  adb shell input tap 364 1726
  sleep 12; shot 04-feudal-info
  sleep 2; shot 04b-feudal-info
  adb shell input keyevent KEYCODE_BACK
  sleep 6; shot 05-feudal-back
  adb shell input tap 364 838
  sleep 8; shot 06-feudal-play2
  adb shell input keyevent KEYCODE_BACK
  sleep 5; shot 07-feudal-end
  adb shell am force-stop com.omegasong.feudaltactics >/dev/null 2>&1 || true
else
  echo "::error::feudal APK hash mismatch; feudal tour skipped"
fi

# --- English baseline on the stock F-Droid build, same taps ---
STOCK_APK="build/test-game/mindustry.apk"
echo "STOCK-APK-SHA256 $(sha256sum "$STOCK_APK" | cut -d' ' -f1)"
adb uninstall io.anuke.mindustry >/dev/null 2>&1 || true
adb install -r "$STOCK_APK" || adb install "$STOCK_APK" || echo "::error::stock install failed"
adb shell cmd package compile -m speed -f io.anuke.mindustry >/dev/null 2>&1 || true
adb shell am force-stop io.anuke.mindustry >/dev/null 2>&1 || true
adb shell am start -W -n io.anuke.mindustry/mindustry.android.AndroidLauncher >/dev/null 2>&1 || true
sleep 85
shot en-00-menu
adb shell input tap 687 1385
sleep 6; shot en-00b-settings
sleep 2; shot en-00c-settings
# Hardware BACK exits the activity from the main menu; use the on-screen Back button.
adb shell input tap 364 1485
sleep 3
adb shell input tap 364 610
sleep 4; shot en-00d-settings-game
sleep 1; shot en-00e-settings-game
adb shell input tap 364 1485
sleep 3
adb shell input tap 667 1068
sleep 12; shot en-01-join
sleep 2; shot en-01b-join
adb shell input tap 540 1489
sleep 5; shot en-02-join
adb shell input tap 950 630
sleep 1; shot en-02b-join
sleep 3; shot en-02c-join
adb shell input swipe 540 1600 540 1000 400
sleep 5; shot en-03-join
sleep 2; shot en-03b-join
adb shell input keyevent KEYCODE_BACK
sleep 3; shot en-09-menu
adb shell input tap 687 1385
sleep 6; shot en-10-settings
sleep 2; shot en-10b-settings
adb shell am force-stop io.anuke.mindustry >/dev/null 2>&1 || true

# --- 0.2.6fix build, same taps ---
adb uninstall io.anuke.mindustry >/dev/null 2>&1 || true
adb install -r "$FIX_APK" || adb install "$FIX_APK" || { echo "::error::0.2.6fix install failed"; exit 1; }
adb shell cmd package compile -m speed -f io.anuke.mindustry >/dev/null 2>&1 || true
echo "INSTALLED-VERSION $(adb shell dumpsys package io.anuke.mindustry 2>/dev/null | grep -m1 versionCode | tr -d '\r')"
adb shell am force-stop io.anuke.mindustry >/dev/null 2>&1 || true
adb shell am start -W -n io.anuke.mindustry/mindustry.android.AndroidLauncher >/dev/null 2>&1 || true
sleep 85
shot fix-00-menu
adb shell input tap 687 1385
sleep 6; shot fix-00b-settings
sleep 2; shot fix-00c-settings
# Hardware BACK exits the activity from the main menu; use the on-screen Back button.
adb shell input tap 364 1485
sleep 3
adb shell input tap 364 610
sleep 4; shot fix-00d-settings-game
sleep 1; shot fix-00e-settings-game
adb shell input tap 364 692
sleep 4; shot fix-00f-settings-graphics
sleep 1; shot fix-00g-settings-graphics
adb shell input tap 364 1485
sleep 3
adb shell input tap 667 1068
sleep 12; shot fix-01-join
sleep 2; shot fix-01b-join
adb shell input tap 540 1557
sleep 5; shot fix-02-join
adb shell input tap 950 630
sleep 1; shot fix-02b-join
sleep 3; shot fix-02c-join
adb shell input swipe 540 1600 540 1000 400
sleep 5; shot fix-03-join
sleep 2; shot fix-03b-join
adb shell input tap 740 2224
sleep 3; shot fix-04-addserver
adb shell input tap 540 1200
sleep 1
adb shell input keyevent 123
adb shell input keyevent 67 67 67 67 67 67 67 67 67 67 67 67 67 67 67 67 67 67 67 67
sleep 1
adb shell input text "127.0.0.1"
sleep 2; shot fix-04b-typed
adb shell input keyevent 4
sleep 2
adb shell input tap 719 2231
sleep 4; shot fix-05-added
adb shell input swipe 540 700 540 1800 300
sleep 1; adb shell input swipe 540 700 540 1800 300
sleep 1; adb shell input swipe 540 700 540 1800 300
sleep 3; shot fix-05b-top
adb shell input tap 965 940
sleep 8; shot fix-06-connect
sleep 5; shot fix-06b-connect
sleep 5; shot fix-06c-connect
adb shell input keyevent KEYCODE_BACK
sleep 2; adb shell input keyevent KEYCODE_BACK
sleep 3; shot fix-08-menu
adb shell input tap 687 1385
sleep 6; shot fix-09-settings
sleep 2; shot fix-09b-settings
adb shell dumpsys activity activities 2>/dev/null | grep -E 'topResumedActivity|mResumedActivity' | head -4 > build/test-game/localized/foreground.txt || true
adb logcat -d -b crash -v time > build/test-game/localized/logcat-crash.txt 2>&1 || true
adb logcat -d -v time > build/test-game/localized/logcat-full.txt 2>&1 || true
# --- gameplay and long-text lane on the 0.2.6fix build: fresh launch per screen ---
relaunch(){
  adb shell am force-stop io.anuke.mindustry >/dev/null 2>&1 || true
  adb shell am start -W -n io.anuke.mindustry/mindustry.android.AndroidLauncher >/dev/null 2>&1 || true
  sleep 40
}
# Add-ons screen (long description text in a narrow panel)
relaunch
adb shell input tap 410 1650
sleep 6; shot g-01-addons
sleep 2; shot g-01b-addons
# Load game
relaunch
adb shell input tap 670 870
sleep 6; shot g-02-loadgame
# Campaign
relaunch
adb shell input tap 410 870
sleep 10; shot g-03-campaign
sleep 8; shot g-03b-campaign
adb shell input tap 540 1200
sleep 6; shot g-03c-campaign-tap
# Custom game: map list, then a map, then play
relaunch
adb shell input tap 410 1110
sleep 8; shot g-04-custom
adb shell input tap 540 1000
sleep 5; shot g-04b-custom-pick
adb shell input tap 540 1700
sleep 5; shot g-04c-custom-lower
# Editor
relaunch
adb shell input tap 410 1370
sleep 8; shot g-05-editor
# Join: unreachable host so the failure message is shown
relaunch
adb shell input tap 670 1110
sleep 8; shot g-06-join
# --- try to reach real gameplay: Serpulo, then the sector map, then a landing ---
relaunch
adb shell input tap 410 870
sleep 10; shot p-01-campaign
adb shell input tap 320 1180
sleep 8; shot p-02-serpulo
adb shell input tap 540 2250
sleep 12; shot p-03-after-ok
sleep 8; shot p-03b-after-ok
adb shell input tap 540 1200
sleep 6; shot p-04-sector-tap
adb shell input tap 540 2250
sleep 8; shot p-05-confirm
adb shell input tap 540 1500
sleep 10; shot p-06-next
adb shell input tap 540 2250
sleep 25; shot p-07-landing
sleep 15; shot p-08-ingame
adb shell dumpsys activity activities 2>/dev/null | grep -E 'topResumedActivity|mResumedActivity' | head -2 > build/test-game/localized/foreground-p.txt || true
# --- service app signup probe: launch, screenshot and dump the view tree ---
if [ -f apptest/sanaye3-1.1.8.apk.b64 ]; then
  base64 -d apptest/sanaye3-1.1.8.apk.b64 > /tmp/sanaye3.apk
  adb install -r /tmp/sanaye3.apk || echo "::warning::sanaye3 install failed"
  adb shell monkey -p com.omegalampo.sanaye3 -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 || true
  sleep 14
  adb exec-out screencap -p > build/test-game/localized/sanaye3-00-launch.png || true
  adb shell uiautomator dump /sdcard/s0.xml >/dev/null 2>&1 || true
  adb pull /sdcard/s0.xml build/test-game/localized/sanaye3-00.xml || true
  adb shell input swipe 540 1300 540 800 300 || true
  sleep 3
  adb exec-out screencap -p > build/test-game/localized/sanaye3-01-scrolled.png || true
  adb shell uiautomator dump /sdcard/s1.xml >/dev/null 2>&1 || true
  adb pull /sdcard/s1.xml build/test-game/localized/sanaye3-01.xml || true
fi

grep -nE 'FATAL EXCEPTION|AndroidRuntime|Fatal signal|tombstone' build/test-game/localized/logcat-crash.txt build/test-game/localized/logcat-full.txt > build/test-game/localized/crash-grep.txt 2>&1 || true
echo "CRASH-GREP-LINES $(wc -l < build/test-game/localized/crash-grep.txt)"
head -40 build/test-game/localized/crash-grep.txt || true
exit 0
