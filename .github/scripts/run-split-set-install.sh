#!/usr/bin/env bash
# Proves the split-APK set chain on an emulator: rebuild + single-signer sign
# + real install of the synthetic set (base + config_mdpi).
set -euo pipefail
cd "$GITHUB_WORKSPACE"

EVIDENCE_DIR="$GITHUB_WORKSPACE/build/split-set-install"
mkdir -p "$EVIDENCE_DIR"

bash .github/scripts/build-split-fixture.sh

adb get-state >/dev/null
adb shell rm -rf /data/local/tmp/arabify-splitfixture
adb shell mkdir -p /data/local/tmp/arabify-splitfixture
adb push build/split-fixture/base.apk /data/local/tmp/arabify-splitfixture/base.apk >/dev/null
adb push build/split-fixture/split_config_mdpi.apk /data/local/tmp/arabify-splitfixture/split_config_mdpi.apk >/dev/null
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
adb shell rm -rf /data/local/tmp/arabify-splitfixture

if [[ "$test_status" -ne 0 ]]; then
  xml_count=0
  while IFS= read -r result_xml; do
    xml_count=$((xml_count + 1))
    grep -oE '(failure|error) message="[^"]*"' "$result_xml" | head -3 | while IFS= read -r failure_line; do
      echo "::error::SplitSetInstall: ${failure_line}" >&2
    done
  done < <(find app/build/outputs/androidTest-results -name '*.xml' 2>/dev/null)
  if [[ "$xml_count" -eq 0 ]]; then
    echo "::error::SplitSetInstall: no instrumented test result XMLs - the test class may not have run at all" >&2
  fi
  tail -n 6 "$EVIDENCE_DIR/instrumentation.log" 2>/dev/null | sed 's/["%]//g' | while IFS= read -r log_line; do
    [[ -n "$log_line" ]] && echo "::error::SplitSetInstall logcat: ${log_line:0:400}" >&2
  done
  echo "::error::SplitApkSetInstallInstrumentedTest failed with exit $test_status; device and crash evidence were captured." >&2
  exit "$test_status"
fi

grep -q 'split-set-installed=true members=2' "$EVIDENCE_DIR/instrumentation.log"

echo "::notice::SplitApkSetInstallInstrumentedTest PASSED: rebuilt split set (base + config_mdpi) re-signed with one signer and installed through pm install-create/write/commit on an API 35 x86_64 emulator."
