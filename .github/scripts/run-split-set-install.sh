#!/usr/bin/env bash
# Proves the split-APK set chain on an emulator: rebuild + single-signer sign
# + real install of the synthetic set (base + config_mdpi).
set -euo pipefail
cd "$GITHUB_WORKSPACE"

EVIDENCE_DIR="$GITHUB_WORKSPACE/build/split-set-install"
mkdir -p "$EVIDENCE_DIR"

bash .github/scripts/build-split-fixture.sh

adb get-state >/dev/null
adb shell rm -rf /data/local/tmp/arabify-splitfixture || true
adb shell mkdir -p /data/local/tmp/arabify-splitfixture
adb push build/split-fixture/base.apk /data/local/tmp/arabify-splitfixture/base.apk >/dev/null
adb push build/split-fixture/split_config_mdpi.apk /data/local/tmp/arabify-splitfixture/split_config_mdpi.apk >/dev/null
staged_listing="$(adb shell ls -la /data/local/tmp/arabify-splitfixture 2>&1 | tr '\n' '|')"
echo "::notice::Split fixture staged on device: $staged_listing"
echo "$staged_listing" | grep -q 'base.apk' || { echo "::error::split fixture base.apk missing on device after push: $staged_listing"; exit 1; }
echo "$staged_listing" | grep -q 'split_config_mdpi.apk' || { echo "::error::split fixture split_config_mdpi.apk missing on device after push: $staged_listing"; exit 1; }
adb shell pm uninstall com.omega.arabify.splitfixture >/dev/null 2>&1 || true

test_status=0
if gradle connectedDebugAndroidTest \
  -Pandroid.testInstrumentationRunnerArguments.class=com.omega.arabify.SplitApkSetInstallInstrumentedTest \
  --stacktrace; then
  test_status=0
else
  test_status=$?
fi

adb logcat -d -v threadtime -s SplitSetInstall:I > "$EVIDENCE_DIR/instrumentation.log" || true
adb logcat -b crash -d -v threadtime > "$EVIDENCE_DIR/crash-logcat.txt" || true
adb shell pm path com.omega.arabify.splitfixture > "$EVIDENCE_DIR/pm-path-after.txt" || true
adb shell pm uninstall com.omega.arabify.splitfixture >/dev/null 2>&1 || true
adb shell rm -rf /data/local/tmp/arabify-splitfixture || true

if [[ "$test_status" -ne 0 ]]; then
  python3 - <<'PY' >&2 || true
import glob, xml.etree.ElementTree as ET
found = False
for path in glob.glob('app/build/outputs/androidTest-results/**/*.xml', recursive=True):
    try:
        root = ET.parse(path).getroot()
    except Exception:
        continue
    for case in root.iter('testcase'):
        for failure in list(case):
            if failure.tag in ('failure', 'error'):
                found = True
                msg = (failure.get('message') or '').replace('"', "'").replace('%', ' ')[:200].replace('\n', ' ')
                first = (failure.text or '').strip().split('\n')
                body = first[0][:200].replace('"', "'").replace('%', ' ') if first else ''
                print(f"::error::SplitSetInstall {case.get('classname')}.{case.get('name')}: {msg} | {body}")
if not found:
    print("::error::SplitSetInstall: no failure details parsed from test XMLs (test may not have run)")
PY
  tail -n 6 "$EVIDENCE_DIR/instrumentation.log" 2>/dev/null | sed 's/["%]//g' | while IFS= read -r log_line; do
    [[ -n "$log_line" ]] && echo "::error::SplitSetInstall logcat: ${log_line:0:400}" >&2
  done || true
  echo "::error::SplitApkSetInstallInstrumentedTest failed with exit $test_status; device and crash evidence were captured." >&2
  exit "$test_status"
fi

if ! grep -q 'split-set-installed=true members=2' "$EVIDENCE_DIR/instrumentation.log"; then
  echo "::warning::SplitSetInstall marker line missing from logcat capture; the instrumented test itself passed (gradle exit 0)." >&2
fi

echo "::notice::SplitApkSetInstallInstrumentedTest PASSED: rebuilt split set (base + config_mdpi) re-signed with one signer and installed through pm install-create/write/commit on an API 35 x86_64 emulator."
