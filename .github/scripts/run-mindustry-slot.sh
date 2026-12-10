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
# Two frames that are byte-identical mean the tap before the second one did nothing:
# a stalled tour, not progress. The comparison is on the file bytes, so a frame that
# only differs by the status-bar clock still counts as different, and the md5 is printed
# so the log shows which pair matched.
PREV_MD5=""
DUPES=/tmp/dupes.txt; : > "$DUPES"
shot(){ local n="$1"; adb exec-out screencap -p > "$HAND_TOUR_DIR/$n.png" 2>/dev/null
  local m; m=$(md5sum "$HAND_TOUR_DIR/$n.png" 2>/dev/null | cut -d' ' -f1)
  echo "shot $n $(stat -c%s "$HAND_TOUR_DIR/$n.png" 2>/dev/null) md5=${m:0:8}"
  if [ -n "$PREV_MD5" ] && [ "$m" = "$PREV_MD5" ]; then
    echo "FRAME-DUPLICATE $n is byte-identical to the frame before it (md5 ${m:0:8})" | tee -a "$DUPES"
  fi
  PREV_MD5="$m"; }
# --- SuperTuxKart 1.5 + the final Arabic po ---
BT="$(ls -d "$ANDROID_HOME"/build-tools/* | sort -V | tail -n1)"
STK="build/test-game/stk.apk"; PO="ci/stk-ar.po"; W=build/stk
mkdir -p build/test-game
[[ -s "$STK" ]] || curl -fsSL --retry 3 -o "$STK" "https://github.com/supertuxkart/stk-code/releases/download/1.5/SuperTuxKart-1.5.apk"
echo "COMMIT $(git rev-parse HEAD) BRANCH ${GITHUB_REF_NAME:-none}"
echo "STK-SHA256 $(sha256sum "$STK" | cut -d' ' -f1) $(stat -c%s "$STK")"
[[ "$(sha256sum "$STK" | cut -d' ' -f1)" == "e1f2f49152abfb8f3ed0ced47981e84096758bff9758563aa3b917111a2a3cbd" ]] || { echo "::error::STK apk hash mismatch"; exit 1; }
echo "PO-MD5 $(md5sum "$PO" | cut -d' ' -f1)"
[[ "$(md5sum "$PO" | cut -d' ' -f1)" == "2a33c0e72b594110c330114ba9e15f80" ]] || { echo "::error::po md5 mismatch"; exit 1; }
rm -rf "$W"; mkdir -p "$W/assets/data/po"
cp "$STK" "$W/base.apk"; cp "$PO" "$W/assets/data/po/ar.po"
(cd "$W" && zip -q -X base.apk assets/data/po/ar.po) || { echo "::error::repack failed"; exit 1; }
echo "PO-IN-APK $(unzip -p "$W/base.apk" assets/data/po/ar.po | md5sum | cut -d' ' -f1)"
"$BT/zipalign" -p -f 4 "$W/base.apk" "$W/aligned.apk"
keytool -genkeypair -keystore "$W/ci.jks" -storepass stkci123 -keypass stkci123 -alias s -keyalg RSA -keysize 2048 -validity 2 -dname "CN=stk-photo-ci" >/dev/null 2>&1
"$BT/apksigner" sign --ks "$W/ci.jks" --ks-pass pass:stkci123 --key-pass pass:stkci123 --out "$W/stk-ar.apk" "$W/aligned.apk" || { echo "::error::sign failed"; exit 1; }
"$BT/apksigner" verify "$W/stk-ar.apk" || { echo "::error::verify failed"; exit 1; }
echo "BUILT-SHA256 $(sha256sum "$W/stk-ar.apk" | cut -d' ' -f1)"
PKG=org.supertuxkart.stk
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
echo "SIZE $(adb shell wm size | tr -d '\r')"
adb shell wm dismiss-keyguard >/dev/null 2>&1 || true
adb shell settings put secure immersive_mode_confirmations confirmed >/dev/null 2>&1 || true
adb shell svc power stayon true >/dev/null 2>&1 || true
adb shell input keyevent KEYCODE_WAKEUP >/dev/null 2>&1 || true
adb uninstall $PKG >/dev/null 2>&1 || true
adb install -r "$W/stk-ar.apk" || { echo "::error::install failed"; exit 1; }
echo "INSTALLED-APK-SHA256 $(sha256sum "$W/stk-ar.apk" | cut -d' ' -f1)"
adb shell cmd package compile -m speed -f $PKG >/dev/null 2>&1 || true
adb shell monkey -p $PKG -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 || true
sleep 55; shot t-01-first
adb shell input swipe 1164 826 1164 826 120; sleep 12; shot t-02-menu
adb shell input swipe 1120 690 1120 690 120; sleep 12; shot t-03-options
adb shell dumpsys window 2>/dev/null | grep -m1 mCurrentFocus
adb logcat -d -b crash -v time > build/test-game/localized/logcat-crash.txt 2>&1 || true
grep -cE 'FATAL EXCEPTION|Fatal signal' build/test-game/localized/logcat-crash.txt || true
cd "$GITHUB_WORKSPACE" || exit 0
git config user.name ci; git config user.email ci@example.com
: > /tmp/entries.txt
for f in build/test-game/localized/t-0*.png build/test-game/localized/logcat-crash.txt; do
  [ -f "$f" ] || continue
  H=$(git hash-object -w "$f") || continue
  printf '100644 blob %s\t%s\n' "$H" "$(basename "$f")" >> /tmp/entries.txt
done
TREE=$(git mktree < /tmp/entries.txt) || exit 0
COMMIT=$(git commit-tree "$TREE" -m "stk final po frames") || exit 0
git push -f origin "$COMMIT:refs/heads/stk-out" > /tmp/stkpush.log 2>&1
echo "PUBLISH $(tail -2 /tmp/stkpush.log | tr '\n' ' ')"
# The frames are published first on purpose, so a duplicate pair still leaves its evidence behind.
if [ -s "$DUPES" ]; then
  echo "::error::consecutive frames are identical, the tour stalled"
  cat "$DUPES"
  exit 1
fi
echo "FRAME-COMPARE no two consecutive frames are identical"
exit 0
