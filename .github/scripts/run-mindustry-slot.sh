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
# --- the exact published 0.3.1 APK, from the GitHub release asset (no itch, no 429) ---
REL="build/pub-exact/mindustry-ar-0.3.1.apk"
mkdir -p build/pub-exact
curl -fsSL -o "$REL" "https://github.com/omegalampo7-ops/Arabicization-Games/releases/download/mindustry-ar-0.3.1/mindustry-ar-0.3.1.apk" || { echo "::error::release download failed"; exit 1; }
echo "RELEASE-APK-SHA256 $(sha256sum "$REL" | cut -d' ' -f1) $(stat -c%s "$REL")"
[[ "$(sha256sum "$REL" | cut -d' ' -f1)" == "f34a7662ce1271949af19846a725d3acfa4b9e9d7b1f2f68414d4ce4955dc989" ]] || { echo "::error::release apk hash mismatch"; exit 1; }
echo "RELEASE-BUNDLE $(unzip -p "$REL" assets/bundles/bundle_ar.properties | sha256sum | cut -d' ' -f1)"
echo "RELEASE-FONT $(unzip -p "$REL" assets/fonts/font.woff | sha256sum | cut -d' ' -f1) $(unzip -p "$REL" assets/fonts/font.woff | wc -c)"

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
adb install -r "$REL" || { echo "::error::install failed"; exit 1; }
adb shell cmd package compile -m speed -f $PKGN >/dev/null 2>&1 || true
adb shell monkey -p $PKGN -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 || true
sleep 55; shot e-01-menu
tap(){ local x="$1" y="$2" name="$3" wait="$4"
  adb shell input swipe "$x" "$y" "$x" "$y" 120 >/dev/null 2>&1
  sleep "$wait"
  local before after
  before=$(md5sum "$OUT/$(ls -t "$OUT" | grep '^e-' | head -1)" | cut -d' ' -f1)
  shot "$name"
  after=$(md5sum "$OUT/$name.png" | cut -d' ' -f1)
  if [ "$before" == "$after" ]; then echo "TAP $name x=$x y=$y CHANGED=no"; else echo "TAP $name x=$x y=$y CHANGED=yes"; fi
}
tap 666 1334 e-02-settings 16
adb shell input keyevent KEYCODE_BACK; sleep 6
tap 415 835 e-03-campaign 20
tap 320 1180 e-04-planet 20
tap 540 1200 e-05-sector 14
echo "FOCUS $(adb shell dumpsys window 2>/dev/null | grep -m1 mCurrentFocus | tr -d '\r')"
echo "CRASH fatals=$(adb logcat -d | grep -c 'FATAL EXCEPTION')"
adb logcat -d -b crash -v time > "$OUT/logcat-crash.txt" 2>&1 || true
cd "$GITHUB_WORKSPACE" || exit 0
git config user.name ci; git config user.email ci@example.com
: > /tmp/entries.txt
for f in $OUT/e-*.png $OUT/*.log; do
  [ -f "$f" ] || continue
  H=$(git hash-object -w "$f") || continue
  printf '100644 blob %s\t%s\n' "$H" "$(basename "$f")" >> /tmp/entries.txt
done
TREE=$(git mktree < /tmp/entries.txt) || exit 0
COMMIT=$(git commit-tree "$TREE" -m "exact published 0.3.1 frames") || exit 0
git push -f origin "$COMMIT:refs/heads/mind-exact" > "$OUT/push.log" 2>&1
echo "PUBLISH $(tail -2 "$OUT/push.log" | tr '\n' ' ')"
exit 0
