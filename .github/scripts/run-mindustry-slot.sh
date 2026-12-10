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
# --- 1) does Mindustry shape Arabic itself? one string in plain logical order, rest untouched ---
BT="$(ls -d "$ANDROID_HOME"/build-tools/* | sort -V | tail -n1)"
STOCK="build/test-game/mindustry.apk"
echo "STOCK-SHA256 $(sha256sum "$STOCK" | cut -d' ' -f1) $(stat -c%s "$STOCK")"
[[ "$(sha256sum "$STOCK" | cut -d' ' -f1)" == "64bf33842d8f5495656c44868ea3d11ca5998bf6e36bbb428064dcc58c2e9f44" ]] || { echo "::error::stock hash mismatch"; exit 1; }
echo "STOCK-BUNDLE-EN $(unzip -p "$STOCK" assets/bundles/bundle.properties | grep -m1 'sector.groundZero.name')"
echo "STOCK-BUNDLE-AR $(unzip -p "$STOCK" assets/bundles/bundle_ar.properties | grep -m1 'sector.groundZero.name')"
W=build/logical; rm -rf "$W"; mkdir -p "$W/assets/bundles"
cp "$STOCK" "$W/base.apk"
python3 - "$W" <<'PY'
import sys, re
src='ci/bundle_ar-0.4.visual.properties'
out=sys.argv[1]+'/assets/bundles/bundle_ar.properties'
lines=open(src,encoding='utf-8').read().split('\n')
n=0
for i,l in enumerate(lines):
    if l.startswith('sector.groundZero.name'):
        lines[i]='sector.groundZero.name = \u0646\u0642\u0637\u0629 \u0627\u0644\u0635\u0641\u0631'
        n+=1
open(out,'w',encoding='utf-8').write('\n'.join(lines))
print('REPLACED', n)
t=open(out,encoding='utf-8').read()
print('PF-LINES', len([l for l in t.split('\n') if any('\ufe70'<=c<='\ufeff' for c in l)]))
print('NEW-LINE', [l for l in t.split('\n') if l.startswith('sector.groundZero.name')][0])
PY
(cd "$W" && zip -q -X base.apk assets/bundles/bundle_ar.properties) || { echo "::error::repack failed"; exit 1; }
"$BT/zipalign" -p -f 4 "$W/base.apk" "$W/aligned.apk"
keytool -genkeypair -keystore "$W/ci.jks" -storepass photoci1 -keypass photoci1 -alias p -keyalg RSA -keysize 2048 -validity 2 -dname "CN=photo-ci" >/dev/null 2>&1
"$BT/apksigner" sign --ks "$W/ci.jks" --ks-pass pass:photoci1 --key-pass pass:photoci1 --out "$W/photo.apk" "$W/aligned.apk" || { echo "::error::sign failed"; exit 1; }
echo "BUILT-SHA256 $(sha256sum "$W/photo.apk" | cut -d' ' -f1)"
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
adb uninstall $PKGN >/dev/null 2>&1 || true
adb install -r "$W/photo.apk" || { echo "::error::install failed"; exit 1; }
adb shell cmd package compile -m speed -f $PKGN >/dev/null 2>&1 || true
diffpx(){ python3 -c "
import sys
from PIL import Image
a=Image.open(sys.argv[1]).convert('RGB'); b=Image.open(sys.argv[2]).convert('RGB')
pa=a.load(); pb=b.load(); w,h=a.size; n=0
for y in range(0,h,2):
    for x in range(0,w,2):
        if pa[x,y]!=pb[x,y]: n+=1
print('DIFF changed_px_sampled=%d of %d' % (n,(w//2)*(h//2)))
" "$1" "$2"; }
echo "UIA $(adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml 2>/dev/null | head -c 200)"
adb shell monkey -p $PKGN -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 || true
sleep 50; shot l-01-menu
adb shell input tap 410 870; sleep 12; shot l-02-campaign; diffpx "$HAND_TOUR_DIR/l-01-menu.png" "$HAND_TOUR_DIR/l-02-campaign.png"
adb shell input tap 320 1180; sleep 10; shot l-03-serpulo; diffpx "$HAND_TOUR_DIR/l-02-campaign.png" "$HAND_TOUR_DIR/l-03-serpulo.png"
adb shell input tap 540 1200; sleep 8; shot l-04-logical-label; diffpx "$HAND_TOUR_DIR/l-03-serpulo.png" "$HAND_TOUR_DIR/l-04-logical-label.png"
adb shell input swipe 540 1200 540 1200 160; sleep 8; shot l-05-longpress; diffpx "$HAND_TOUR_DIR/l-04-logical-label.png" "$HAND_TOUR_DIR/l-05-longpress.png"
# --- 2) the same screen on the untouched English build: are the brackets the game's own? ---
adb shell 'setprop persist.sys.locale en-US; setprop persist.sys.language en; setprop persist.sys.country US' >/dev/null 2>&1 || true
adb shell settings put system system_locales en-US >/dev/null 2>&1 || true
adb reboot >/dev/null 2>&1 || true
timeout 300 adb wait-for-device || true
for attempt in $(seq 1 150); do [[ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" == "1" ]] && break; sleep 2; done
sleep 6
echo "LOCALE2 $(adb shell getprop persist.sys.locale 2>/dev/null | tr -d '\r')"
adb shell wm dismiss-keyguard >/dev/null 2>&1 || true
adb shell svc power stayon true >/dev/null 2>&1 || true
adb uninstall $PKGN >/dev/null 2>&1 || true
adb install -r "$STOCK" || { echo "::error::stock install failed"; exit 1; }
adb shell cmd package compile -m speed -f $PKGN >/dev/null 2>&1 || true
adb shell monkey -p $PKGN -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 || true
sleep 50; shot n-01-menu
adb shell input tap 410 870; sleep 12; shot n-02-campaign
adb shell input tap 320 1180; sleep 10; shot n-03-serpulo
adb shell input tap 540 1200; sleep 8; shot n-04-sector-label; diffpx "$HAND_TOUR_DIR/n-03-serpulo.png" "$HAND_TOUR_DIR/n-04-sector-label.png"
adb shell dumpsys window 2>/dev/null | grep -m1 mCurrentFocus
adb logcat -d -b crash -v time > build/test-game/localized/logcat-crash.txt 2>&1 || true
grep -cE 'FATAL EXCEPTION|Fatal signal' build/test-game/localized/logcat-crash.txt || true
exit 0
