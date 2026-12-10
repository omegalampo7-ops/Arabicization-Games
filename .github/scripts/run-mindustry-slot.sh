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

# --- 0.4 bundle photo: stock APK + committed bundle, throwaway key (never published) ---
BT="$(ls -d "$ANDROID_HOME"/build-tools/* | sort -V | tail -n1)"
STOCK="build/test-game/mindustry.apk"
BUNDLE="ci/bundle_ar-0.4.visual.properties"
BSHA="$(sha256sum "$BUNDLE" | cut -d' ' -f1)"
echo "BUNDLE-SHA256 $BSHA"
[[ "$BSHA" == "94cdb59cadc7accf23f18dcc036690e61c5da4387d64475f290d97a1126f58dd" ]] || { echo "::error::bundle hash mismatch"; exit 1; }
W=build/hand-build; rm -rf "$W"; mkdir -p "$W/assets/bundles"
cp "$STOCK" "$W/base.apk"
cp "$BUNDLE" "$W/assets/bundles/bundle_ar.properties"
(cd "$W" && zip -q -X base.apk assets/bundles/bundle_ar.properties) || { echo "::error::repack failed"; exit 1; }
echo "ENTRY-STORE-METHOD $(unzip -lv "$W/base.apk" resources.arsc | awk 'NR==3{print $2, $3, $7}')"
"$BT/zipalign" -p -f 4 "$W/base.apk" "$W/aligned.apk"
keytool -genkeypair -keystore "$W/ci.jks" -storepass photoci1 -keypass photoci1 -alias p -keyalg RSA -keysize 2048 -validity 2 -dname "CN=photo-ci" >/dev/null 2>&1
"$BT/apksigner" sign --ks "$W/ci.jks" --ks-pass pass:photoci1 --key-pass pass:photoci1 --out "$W/photo.apk" "$W/aligned.apk" || { echo "::error::sign failed"; exit 1; }
echo "BUILT-APK-SHA256 $(sha256sum "$W/photo.apk" | cut -d' ' -f1)"
echo "BUNDLE-IN-APK $(unzip -p "$W/photo.apk" assets/bundles/bundle_ar.properties | sha256sum | cut -d' ' -f1)"
PKGN=io.anuke.mindustry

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
adb uninstall $PKGN >/dev/null 2>&1 || true
adb install -r "$W/photo.apk" || { echo "::error::install failed"; exit 1; }
adb shell cmd package compile -m speed -f $PKGN >/dev/null 2>&1 || true
relaunch(){ adb shell am force-stop $PKGN >/dev/null 2>&1 || true; adb shell am start -W -n $PKGN/mindustry.android.AndroidLauncher >/dev/null 2>&1 || true; sleep 45; }
relaunch
shot a-01-menu
# settings (menu: 687,1385) then the Game tab (364,610) then back
adb shell input tap 687 1385; sleep 6; shot a-02-settings; sleep 2; shot a-02b-settings
adb shell input tap 364 1485; sleep 3
adb shell input tap 364 610; sleep 4; shot a-03-settings-game
adb shell input tap 364 692; sleep 4; shot a-04-settings-graphics
# campaign -> Serpulo -> try to land
relaunch
adb shell input tap 410 870; sleep 10; shot b-01-campaign
adb shell input tap 320 1180; sleep 8; shot b-02-serpulo
adb shell input tap 540 2250; sleep 12; shot b-03-after-ok
sleep 8; shot b-03b-after-ok
adb shell input tap 540 1200; sleep 6; shot b-04-sector-tap
adb shell input tap 540 2250; sleep 8; shot b-05-confirm
adb shell input tap 540 1500; sleep 10; shot b-06-next
adb shell input tap 540 2250; sleep 25; shot b-07-landing
sleep 15; shot b-08-ingame
# custom game route: map list, pick a map, start
relaunch
adb shell input tap 410 1110; sleep 8; shot c-01-custom
adb shell input tap 540 1000; sleep 5; shot c-02-pick
adb shell input tap 540 1700; sleep 5; shot c-03-lower
adb shell input tap 540 1500; sleep 20; shot c-04-start
sleep 20; shot c-05-ingame
adb logcat -d -b crash -v time > build/test-game/localized/logcat-crash.txt 2>&1 || true
adb shell dumpsys activity activities 2>/dev/null | grep -E 'topResumedActivity|mResumedActivity' | head -2 > build/test-game/localized/foreground.txt || true
grep -cE 'FATAL EXCEPTION|Fatal signal' build/test-game/localized/logcat-crash.txt || true
exit 0
