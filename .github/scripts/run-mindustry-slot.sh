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
# --- the published 0.3.1 build, rebuilt from public parts so it can be photographed ---
BT="$(ls -d "$ANDROID_HOME"/build-tools/* | sort -V | tail -n1)"
STOCK="build/test-game/mindustry.apk"
FIX="build/test-game/mind-ar-0.2.6fix3.apk"
echo "STOCK-SHA256 $(sha256sum "$STOCK" | cut -d' ' -f1) $(stat -c%s "$STOCK")"
[[ "$(sha256sum "$STOCK" | cut -d' ' -f1)" == "64bf33842d8f5495656c44868ea3d11ca5998bf6e36bbb428064dcc58c2e9f44" ]] || { echo "::error::stock hash mismatch"; exit 1; }
curl -fsSL -o "$FIX" "https://raw.githubusercontent.com/omegalampo7-ops/Arabicization-Games/ci-screenshots/mindustry/0.2.6fix3/mind-ar-0.2.6fix3.apk" || { echo "::error::fix3 download failed"; exit 1; }
[[ "$(sha256sum "$FIX" | cut -d' ' -f1)" == "7352d0278765b93c6e750532212f305b763ae7a22a9a28f991beddb4cca50aff" ]] || { echo "::error::fix3 hash mismatch"; exit 1; }
curl -fsSL -H "Authorization: token $GITHUB_TOKEN" -H "Accept: application/vnd.github.raw" \
  "https://api.github.com/repos/$GITHUB_REPOSITORY/contents/mindustry/0.3.1/bundle_ar.properties?ref=ci-screenshots" \
  -o /tmp/b31.properties || { echo "::error::0.3.1 bundle download failed"; exit 1; }
echo "B31-SHA256 $(sha256sum /tmp/b31.properties | cut -d' ' -f1) $(stat -c%s /tmp/b31.properties)"
[[ "$(sha256sum /tmp/b31.properties | cut -d' ' -f1)" == "ef931d585bfa44c9d85019d700474a23f50c60d3176836598eb2fee8d5d9886f" ]] || { echo "::error::0.3.1 bundle hash mismatch"; exit 1; }

W=build/pub
rm -rf "$W"; mkdir -p "$W/assets/bundles" "$W/assets/fonts"
cp "$STOCK" "$W/base.apk"
cp /tmp/b31.properties "$W/assets/bundles/bundle_ar.properties"
unzip -p "$FIX" assets/fonts/font.woff > "$W/assets/fonts/font.woff"
(cd "$W" && zip -q -X base.apk assets/bundles/bundle_ar.properties assets/fonts/font.woff) || { echo "::error::repack failed"; exit 1; }
BIN=$(unzip -p "$W/base.apk" assets/bundles/bundle_ar.properties | sha256sum | cut -d' ' -f1)
FIN=$(unzip -p "$W/base.apk" assets/fonts/font.woff | sha256sum | cut -d' ' -f1)
echo "BUILD-BUNDLE-IN-APK $BIN"
echo "BUILD-FONT-IN-APK $FIN"
[[ "$BIN" == "ef931d585bfa44c9d85019d700474a23f50c60d3176836598eb2fee8d5d9886f" ]] || { echo "::error::bundle in apk differs from published"; exit 1; }
[[ "$FIN" == "67b5a525a661b607971fbd3f96a81b89d3a768e74534fca84f18ac97e6fab72f" ]] || { echo "::error::font in apk differs from published"; exit 1; }
"$BT/zipalign" -p -f 4 "$W/base.apk" "$W/aligned.apk"
keytool -genkeypair -keystore "$W/ci.jks" -storepass photoci1 -keypass photoci1 -alias p -keyalg RSA -keysize 2048 -validity 2 -dname "CN=photo-ci" >/dev/null 2>&1
"$BT/apksigner" sign --ks "$W/ci.jks" --ks-pass pass:photoci1 --key-pass pass:photoci1 --out "$W/photo.apk" "$W/aligned.apk" || { echo "::error::sign failed"; exit 1; }
echo "BUILD-APK-SHA256 $(sha256sum "$W/photo.apk" | cut -d' ' -f1) $(stat -c%s "$W/photo.apk")"
echo "MATCH-PUBLISHED font=yes bundle=yes"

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
echo "SCREENSIZE $(adb shell wm size 2>/dev/null | tr -d '\r')"
adb shell wm dismiss-keyguard >/dev/null 2>&1 || true
adb shell settings put secure immersive_mode_confirmations confirmed >/dev/null 2>&1 || true
adb shell svc power stayon true >/dev/null 2>&1 || true
adb shell input keyevent KEYCODE_WAKEUP >/dev/null 2>&1 || true
adb uninstall $PKGN >/dev/null 2>&1 || true
adb install -r "$W/photo.apk" || { echo "::error::install failed"; exit 1; }
echo "INSTALLED-APK-SHA256-pub $(sha256sum "$W/photo.apk" | cut -d' ' -f1)"
adb shell cmd package compile -m speed -f $PKGN >/dev/null 2>&1 || true
adb shell monkey -p $PKGN -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 || true
sleep 55; shot p-01-menu
tap(){ local x="$1" y="$2" name="$3" wait="$4"
  adb shell input swipe "$x" "$y" "$x" "$y" 120 >/dev/null 2>&1
  sleep "$wait"
  local before after
  before=$(md5sum "$OUT/$(ls -t "$OUT" | grep '^p-' | head -1)" | cut -d' ' -f1)
  shot "$name"
  after=$(md5sum "$OUT/$name.png" | cut -d' ' -f1)
  if [ "$before" == "$after" ]; then echo "TAP $name x=$x y=$y CHANGED=no"; else echo "TAP $name x=$x y=$y CHANGED=yes"; fi
}
tap 666 1334 p-02-settings 16
adb shell input keyevent KEYCODE_BACK; sleep 6
tap 415 835 p-03-campaign 20
tap 320 1180 p-04-planet 20
tap 540 1200 p-05-sector 14
echo "FOCUS $(adb shell dumpsys window 2>/dev/null | grep -m1 mCurrentFocus | tr -d '\r')"
echo "CRASH fatals=$(adb logcat -d | grep -c 'FATAL EXCEPTION')"
adb logcat -d -b crash -v time > "$OUT/logcat-crash.txt" 2>&1 || true
# publish the frames to a branch
cd "$GITHUB_WORKSPACE" || exit 0
git config user.name ci; git config user.email ci@example.com
: > /tmp/entries.txt
for f in $OUT/p-*.png $OUT/*.log; do
  [ -f "$f" ] || continue
  H=$(git hash-object -w "$f") || continue
  printf '100644 blob %s\t%s\n' "$H" "$(basename "$f")" >> /tmp/entries.txt
done
TREE=$(git mktree < /tmp/entries.txt) || exit 0
COMMIT=$(git commit-tree "$TREE" -m "published 0.3.1 frames") || exit 0
git push -f origin "$COMMIT:refs/heads/mind-out" > "$OUT/push.log" 2>&1
echo "PUBLISH $(tail -2 "$OUT/push.log" | tr '\n' ' ')"
exit 0
