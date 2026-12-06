#!/usr/bin/env bash
# The device half of A10, on a FIXTURE (fixtures/binding-button), not a game.
#
# The instrumented test localizes the fixture through the real pipeline
# (AndroidResourceLocalizer.transformEnglishStringsToUnsigned), signs it, installs
# it, reads the label off the device hierarchy, presses the button and asserts the
# interact action fired. This script only puts the fixture APK on the device and
# runs that one test class; it makes no claim of its own.
set -euo pipefail
cd "$GITHUB_WORKSPACE"

EVIDENCE_DIR="$GITHUB_WORKSPACE/build/binding-fixture-device"
mkdir -p "$EVIDENCE_DIR"

gradle :fixtures:binding-button:assembleDebug
FIXTURE_APK="fixtures/binding-button/build/outputs/apk/debug/binding-button-debug.apk"
if [[ ! -s "$FIXTURE_APK" ]]; then
  echo "::error::the binding fixture APK was not built; the device proof cannot run"
  exit 1
fi

adb get-state >/dev/null
adb shell mkdir -p /sdcard/Download/ARABIFY
adb push "$FIXTURE_APK" /sdcard/Download/ARABIFY/binding-button-debug.apk >/dev/null
staged="$(adb shell ls -la /sdcard/Download/ARABIFY 2>&1 | tr '\n' '|')"
echo "::notice::Binding fixture (not a game) staged on device: $staged"
echo "$staged" | grep -q 'binding-button-debug.apk' || {
  echo "::error::the binding fixture APK is missing on the device after push: $staged"
  exit 1
}
adb shell pm uninstall com.omega.fixture.binding >/dev/null 2>&1 || true

adb logcat -G 4M || true
test_status=0
if gradle connectedDebugAndroidTest \
  -Pandroid.testInstrumentationRunnerArguments.class=com.omega.arabify.BindingFixtureDeviceInstrumentedTest \
  --stacktrace; then
  test_status=0
else
  test_status=$?
fi

adb logcat -d -v threadtime > "$EVIDENCE_DIR/device-logcat.txt" || true
adb shell pm uninstall com.omega.fixture.binding >/dev/null 2>&1 || true

if [[ "$test_status" -ne 0 ]]; then
  python3 - <<'PY' >&2 || true
import glob, xml.etree.ElementTree as ET
for path in glob.glob('app/build/outputs/androidTest-results/**/*.xml', recursive=True):
    try:
        root = ET.parse(path).getroot()
    except Exception:
        continue
    for case in root.iter('testcase'):
        for failure in list(case.iter('failure')) + list(case.iter('error')):
            print(f"::error::FIXTURE-DEVICE-FAILED {case.get('name')}: {(failure.text or '')[:600]}")
PY
  exit "$test_status"
fi
