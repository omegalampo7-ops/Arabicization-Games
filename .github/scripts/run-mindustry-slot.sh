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
# --- Arabic needs the font the hand-built APK ships: stock font.woff has no Arabic glyphs ---
BT="$(ls -d "$ANDROID_HOME"/build-tools/* | sort -V | tail -n1)"
STOCK="build/test-game/mindustry.apk"
FIX="build/test-game/mind-ar-0.2.6fix3.apk"
echo "STOCK-SHA256 $(sha256sum "$STOCK" | cut -d' ' -f1) $(stat -c%s "$STOCK")"
[[ "$(sha256sum "$STOCK" | cut -d' ' -f1)" == "64bf33842d8f5495656c44868ea3d11ca5998bf6e36bbb428064dcc58c2e9f44" ]] || { echo "::error::stock hash mismatch"; exit 1; }
curl -fsSL -o "$FIX" "https://raw.githubusercontent.com/omegalampo7-ops/Arabicization-Games/ci-screenshots/mindustry/0.2.6fix3/mind-ar-0.2.6fix3.apk" || { echo "::error::fix3 download failed"; exit 1; }
echo "FIX-SHA256 $(sha256sum "$FIX" | cut -d' ' -f1)"
[[ "$(sha256sum "$FIX" | cut -d' ' -f1)" == "7352d0278765b93c6e750532212f305b763ae7a22a9a28f991beddb4cca50aff" ]] || { echo "::error::fix3 hash mismatch"; exit 1; }
echo "STOCK-FONT $(unzip -p "$STOCK" assets/fonts/font.woff | sha256sum | cut -d' ' -f1) $(unzip -p "$STOCK" assets/fonts/font.woff | wc -c)"
echo "FIX-FONT $(unzip -p "$FIX" assets/fonts/font.woff | sha256sum | cut -d' ' -f1) $(unzip -p "$FIX" assets/fonts/font.woff | wc -c)"
build(){ local W="$1" SRC="$2"
  rm -rf "$W"; mkdir -p "$W/assets/bundles" "$W/assets/fonts"
  cp "$STOCK" "$W/base.apk"
  cp "$SRC" "$W/assets/bundles/bundle_ar.properties"
  unzip -p "$FIX" assets/fonts/font.woff > "$W/assets/fonts/font.woff"
  (cd "$W" && zip -q -X base.apk assets/bundles/bundle_ar.properties assets/fonts/font.woff) || { echo "::error::repack failed"; return 1; }
  echo "BUILD-BUNDLE-IN-APK $(unzip -p "$W/base.apk" assets/bundles/bundle_ar.properties | sha256sum | cut -d' ' -f1)"
  echo "BUILD-FONT-IN-APK $(unzip -p "$W/base.apk" assets/fonts/font.woff | sha256sum | cut -d' ' -f1)"
  "$BT/zipalign" -p -f 4 "$W/base.apk" "$W/aligned.apk"
  keytool -genkeypair -keystore "$W/ci.jks" -storepass photoci1 -keypass photoci1 -alias p -keyalg RSA -keysize 2048 -validity 2 -dname "CN=photo-ci" >/dev/null 2>&1
  "$BT/apksigner" sign --ks "$W/ci.jks" --ks-pass pass:photoci1 --key-pass pass:photoci1 --out "$W/photo.apk" "$W/aligned.apk" || { echo "::error::sign failed"; return 1; }
  echo "BUILD-APK-SHA256 $(sha256sum "$W/photo.apk" | cut -d' ' -f1)"
}
python3 - <<'PY'
src='ci/bundle_ar-0.4.visual.properties'
lines=open(src,encoding='utf-8').read().split('\n')
n=0
for i,l in enumerate(lines):
    if l.startswith('sector.groundZero.name'):
        lines[i]='sector.groundZero.name = \u0646\u0642\u0637\u0629 \u0627\u0644\u0635\u0641\u0631'; n+=1
t='\n'.join(lines)
open('/tmp/bundleA.properties','w',encoding='utf-8').write(t)
print('A-REPLACED',n,'A-PF-LINES',len([l for l in t.split('\n') if any('\ufe70'<=c<='\ufeff' for c in l)]))
PY
PKGN=io.anuke.mindustry
adb root >/dev/null 2>&1 || true
sleep 3
adb wait-for-device
adb shell 'setprop persist.sys.locale ar-EG; setprop persist.sys.language ar; setprop persist.sys.country EG' >/dev/null 2>&1 || true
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
runlane(){ local T="$1"
  adb uninstall $PKGN >/dev/null 2>&1 || true
  adb install -r "build/$T/photo.apk" || { echo "::error::install failed $T"; return 1; }
  echo "INSTALLED-APK-SHA256-$T $(sha256sum "build/$T/photo.apk" | cut -d' ' -f1)"
  adb shell cmd package compile -m speed -f $PKGN >/dev/null 2>&1 || true
  adb shell monkey -p $PKGN -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 || true
  sleep 55; shot "$T-01-menu"
  adb shell input tap 410 870; sleep 20; shot "$T-02-campaign"
  adb shell input tap 320 1180; sleep 18; shot "$T-03-serpulo"
  adb shell input tap 540 1200; sleep 12; shot "$T-04-sector-label"
}
build build/vA /tmp/bundleA.properties && runlane vA
build build/vB ci/bundle_ar-0.4.visual.properties && runlane vB
adb shell dumpsys window 2>/dev/null | grep -m1 mCurrentFocus
adb logcat -d -b crash -v time > build/test-game/localized/logcat-crash.txt 2>&1 || true
grep -cE 'FATAL EXCEPTION|Fatal signal' build/test-game/localized/logcat-crash.txt || true
exit 0
