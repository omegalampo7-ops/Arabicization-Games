#!/usr/bin/env bash
# English -> one Latin-script target (tr, es) on the real Unciv build.
#
# Called from run-unciv-slot.sh when .github/lang-matrix.txt lists targets, so
# the workflow YAML stays untouched. Evidence lands in
# build/test-game/localized/ and in the job annotations.
set -uo pipefail
cd "${GITHUB_WORKSPACE:-$(pwd)}"

TARGET="${1:-}"
case "$TARGET" in
  tr) DISPLAY_NAME="Türkçe" ; SYS_LOCALE="tr-TR" ;;
  es) DISPLAY_NAME="Español" ; SYS_LOCALE="es-ES" ;;
  *) echo "::error::LATIN-SLOT unknown target '${TARGET}'"; exit 2 ;;
esac

OUT="build/test-game/localized"
mkdir -p "$OUT"
fail() { echo "::error::LATIN-SLOT-$TARGET $1"; exit 1; }

echo "::notice::LATIN-SLOT ${TARGET}: start (display name ${DISPLAY_NAME}, locale ${SYS_LOCALE})"

# The original game must be installed: the test reads its installed APK and
# rebuilds it with the target slot.
# adb can be left with a dead server between matrix targets; revive it once.
if [[ "$(adb get-state 2>/dev/null | tr -d '\r')" != "device" ]]; then
  adb kill-server >/dev/null 2>&1 || true
  adb start-server >/dev/null 2>&1 || true
  for _ in $(seq 1 30); do
    [[ "$(adb get-state 2>/dev/null | tr -d '\r')" == "device" ]] && break
    sleep 2
  done
fi
[[ "$(adb get-state 2>/dev/null | tr -d '\r')" == "device" ]] || fail "no adb device"
# The Arabic lane leaves its own signed build installed; the original
# F-Droid APK cannot replace it without a signature-conflict uninstall.
adb uninstall com.unciv.app >/dev/null 2>&1 || true
adb install build/test-game/unciv.apk >/dev/null 2>&1 || fail "could not install the original Unciv APK"

echo "::notice::LATIN-SLOT ${TARGET}: running the instrumented slot test (ML Kit model download + full rebuild + signing)"
gradle connectedDebugAndroidTest \
  -Pandroid.testInstrumentationRunnerArguments.class=com.omega.arabify.UncivLatinSlotInstrumentedTest \
  -Pandroid.testInstrumentationRunnerArguments.target="$TARGET" >"$OUT/latin-$TARGET-gradle.log" 2>&1
test_rc=$?
if [[ $test_rc -ne 0 ]]; then
  python3 - "$OUT/latin-$TARGET-gradle.log" <<'PYX' || true
import glob, sys
import xml.etree.ElementTree as ET
messages = []
for path in sorted(glob.glob('app/build/outputs/androidTest-results/connected/**/*.xml', recursive=True)):
    try:
        root = ET.parse(path).getroot()
    except Exception:
        continue
    for testcase in root.iter('testcase'):
        for failure in list(testcase.iter('failure')) + list(testcase.iter('error')):
            text = ((failure.get('message') or '') + ' ' + (failure.text or '')).strip()
            messages.append(f"{testcase.get('classname')}.{testcase.get('name')}: {text[:600]}")
detail = ' || '.join(messages)[:1500] or open(sys.argv[1], encoding='utf-8', errors='replace').read()[-1500:]
print('::error::LATIN-SLOT-TEST-FAILED ' + detail.replace('%', '%25').replace('\n', ' ').replace('\r', ' '))
PYX
  fail "instrumented test failed (exit ${test_rc})"
fi

# adb can drop during the long ML Kit run (observed on the Arabic lane).
for _ in $(seq 1 24); do
  [[ "$(adb get-state 2>/dev/null | tr -d '\r')" == "device" ]] && break
  adb reconnect >/dev/null 2>&1 || true
  sleep 5
done
[[ "$(adb get-state 2>/dev/null | tr -d '\r')" == "device" ]] || fail "adb never recovered after the test"

adb pull "/sdcard/Download/ARABIFY/unciv-$TARGET.apk" "$OUT/unciv-$TARGET.apk" >/dev/null 2>&1 \
  || fail "localized APK was not published to Downloads"
adb pull "/sdcard/Download/ARABIFY/unciv-$TARGET-report.txt" "$OUT/unciv-$TARGET-report.txt" >/dev/null 2>&1 || true
if [[ -s "$OUT/unciv-$TARGET-report.txt" ]]; then
  while IFS= read -r line; do
    [[ -n "$line" ]] && echo "::notice::LATIN-REPORT-$TARGET ${line}"
  done < "$OUT/unciv-$TARGET-report.txt"
fi

APKSIGNER="$(find "$ANDROID_HOME/build-tools" -type f -name apksigner 2>/dev/null | sort -V | tail -n1)"
if [[ -x "$APKSIGNER" ]]; then
  "$APKSIGNER" verify --verbose "$OUT/unciv-$TARGET.apk" >"$OUT/unciv-$TARGET-apksigner.txt" 2>&1 \
    || fail "apksigner rejected the generated APK"
  echo "::notice::LATIN-SLOT ${TARGET}: apksigner verify OK"
fi

echo "::notice::LATIN-SLOT ${TARGET}: installing the rebuilt game and booting it in ${DISPLAY_NAME}"
adb uninstall com.unciv.app >/dev/null 2>&1 || true
adb install "$OUT/unciv-$TARGET.apk" >/dev/null 2>&1 || fail "install of the rebuilt game failed"

# Seed the game's own language setting. Base64 keeps non-ASCII display names
# out of the adb shell quoting layer entirely.
PAYLOAD=$(printf '{"language":"%s"}' "$DISPLAY_NAME" | base64 -w0)
SEED_MODE=""
# adbd root is not always available (image/userdebug state varies, and adbd can
# come back unrooted after a reboot). Try root, then the app-private run-as
# path the Arabic lane already uses, and only then fail: a missing seed means
# the run verified nothing, so it must not be reported as a pass.
for attempt in 1 2; do
  if adb root >/dev/null 2>&1; then
    sleep 2
    adb wait-for-device
    if adb shell "mkdir -p /data/data/com.unciv.app/files && echo '$PAYLOAD' | base64 -d > /data/data/com.unciv.app/files/GameSettings.json" >/dev/null 2>&1; then
      SEED_MODE="adb root"
      break
    fi
    adb unroot >/dev/null 2>&1 || true
  fi
  adb kill-server >/dev/null 2>&1 || true
  adb start-server >/dev/null 2>&1 || true
  adb wait-for-device
  sleep 3
done
if [[ -z "$SEED_MODE" ]]; then
  if adb shell "run-as com.unciv.app sh -c \"mkdir -p files && echo '$PAYLOAD' | base64 -d > files/GameSettings.json\"" >/dev/null 2>&1; then
    SEED_MODE="run-as"
  fi
fi
[[ -n "$SEED_MODE" ]] || fail "could not seed GameSettings.json (adb root unavailable and run-as refused)"
SEEDED=$(adb shell "cat /data/data/com.unciv.app/files/GameSettings.json" 2>/dev/null | tr -d '\r')
[[ -n "$SEEDED" ]] || SEEDED=$(adb shell "run-as com.unciv.app cat files/GameSettings.json" 2>/dev/null | tr -d '\r')
echo "::notice::LATIN-SLOT ${TARGET}: GameSettings.json = ${SEEDED} (seeded via ${SEED_MODE})"
adb unroot >/dev/null 2>&1 || true
sleep 2
adb wait-for-device

adb shell settings put system system_locales "$SYS_LOCALE" >/dev/null 2>&1 \
  || fail "could not switch the emulator locale to ${SYS_LOCALE}"
adb reboot >/dev/null 2>&1 || true
adb wait-for-device || fail "emulator did not come back after the locale reboot"
for _ in $(seq 1 90); do
  [[ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" == "1" ]] && break
  sleep 2
done
[[ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" == "1" ]] || fail "emulator did not finish booting"

adb shell cmd package compile -m speed -f com.unciv.app >"$OUT/latin-$TARGET-dexopt.txt" 2>&1 || true
sleep 3
adb shell settings put secure immersive_mode_confirmations confirmed >/dev/null 2>&1 || true
adb shell settings put global policy_control immersive.confirmations=confirmed >/dev/null 2>&1 || true
adb shell monkey -p com.unciv.app 1 >/dev/null 2>&1 || fail "monkey launch failed"
sleep 15
adb shell pidof com.unciv.app >"$OUT/latin-$TARGET-process.txt" 2>/dev/null || fail "game process not running after launch"

adb exec-out screencap -p > "$OUT/unciv-$TARGET-screen.png" || fail "screencap failed"
[[ -s "$OUT/unciv-$TARGET-screen.png" ]] || fail "screenshot is empty"

# One tap, then a second frame: the first screen is the main menu, the second
# proves the text survives a screen change.
wm_size="$(adb shell wm size 2>/dev/null | grep -oE '[0-9]+x[0-9]+' | tail -1)"
if [[ -n "$wm_size" ]]; then
  adb shell input tap $(( ${wm_size%x*} / 2 )) $(( ${wm_size#*x} / 2 )) >/dev/null 2>&1 || true
  sleep 4
  adb exec-out screencap -p > "$OUT/unciv-$TARGET-screen-after-tap.png" || true
fi

adb shell rm -f /data/local/tmp/latin-window.xml >/dev/null 2>&1 || true
adb shell uiautomator dump --compressed /data/local/tmp/latin-window.xml >/dev/null 2>&1 || true
adb pull /data/local/tmp/latin-window.xml "$OUT/unciv-$TARGET-window.xml" >/dev/null 2>&1 || true
adb logcat -d -v time > "$OUT/latin-$TARGET-logcat.txt" 2>/dev/null || true

python3 - "$OUT/unciv-$TARGET-window.xml" "$OUT/unciv-$TARGET-screen.png" "$TARGET" <<'PYX'
import re, struct, sys
xml_path, png_path, target = sys.argv[1], sys.argv[2], sys.argv[3]
try:
    xml = open(xml_path, encoding='utf-8', errors='replace').read()
except OSError:
    xml = ''
texts = [t.strip() for t in re.findall(r'text="([^"]*)"', xml) if t.strip()]
data = open(png_path, 'rb').read()
ok_png = len(data) > 24 and data[:8] == b'\x89PNG\r\n\x1a\n'
w = h = 0
if ok_png:
    w, h = struct.unpack('>II', data[16:24])
print(f"::notice::LATIN-VISUAL {target}: png_ok={ok_png} size={w}x{h} bytes={len(data)} text_nodes={len(texts)}")
if texts:
    print("::notice::LATIN-VISUAL-TEXT " + target + ": " + ' | '.join(texts)[:600].replace('%', '%25').replace('\n', ' '))
PYX

echo "::notice::LATIN-SLOT ${TARGET}: done; screenshots and reports are in the workflow artifact"
exit 0
