#!/usr/bin/env bash
set -uo pipefail
cd "$GITHUB_WORKSPACE"
OUT=build/tap-through
mkdir -p "$OUT"

note() { echo "::notice::TAP-THROUGH $1"; }
fail() {
  local m="$1"; m="${m//'%'/'%25'}"; m="${m//$'\n'/'%0A'}"
  echo "::error::TAP-THROUGH FAILED: ${m}"
}
# Visible text of the current screen, so a failure can be read from annotations without log access.
screen_texts() {
  adb shell rm -f /data/local/tmp/tt.xml >/dev/null 2>&1 || true
  adb shell uiautomator dump --compressed /data/local/tmp/tt.xml >/dev/null 2>&1 || true
  adb pull /data/local/tmp/tt.xml "$OUT/tt.xml" >/dev/null 2>&1 || { echo "(no hierarchy)"; return; }
  python3 - "$OUT/tt.xml" <<'PY'
import re,sys
x=open(sys.argv[1],encoding='utf-8',errors='replace').read()
t=[a or b for a,b in re.findall(r'text="([^"]*)"|content-desc="([^"]*)"',x) if (a or b)]
j=' | '.join(t)
print((j if len(j)<=1300 else j[:300]+' ... TAIL: '+j[-1000:]).replace('%','%25'))
PY
}

for attempt in $(seq 1 24); do
  [[ "$(adb get-state 2>/dev/null | tr -d '\r')" == "device" ]] && break
  adb reconnect 2>/dev/null || true; sleep 5
done
adb install -r app/build/outputs/apk/debug/app-debug.apk || { fail "install of ARABIFY failed"; exit 1; }
adb install build/test-game/minesweeper.apk || { fail "install of the original Minesweeper failed"; exit 1; }
adb shell svc power stayon true >/dev/null 2>&1 || true
adb shell settings put global window_animation_scale 0 >/dev/null 2>&1 || true
adb shell settings put global transition_animation_scale 0 >/dev/null 2>&1 || true
adb shell settings put global animator_duration_scale 0 >/dev/null 2>&1 || true
# The cold emulator often shows a launcher "isn't responding" dialog; let it settle and press Home first.
sleep 45
adb shell input keyevent KEYCODE_HOME >/dev/null 2>&1 || true
adb shell input keyevent KEYCODE_WAKEUP >/dev/null 2>&1 || true
# Test shortcut, stated in the report: Android asks a real user to allow "install unknown apps"
# for ARABIFY once, in Settings. This run pre-allows it, so that step is NOT covered here.
adb shell appops set com.omega.arabify REQUEST_INSTALL_PACKAGES allow || note "appops shortcut failed"

status=0
run_flow() { # $1 = flow file, $2 = log name
  ( cd "$OUT" && timeout 1200 maestro test --format junit --output "$OUT/maestro-$2.xml" --debug-output "$OUT/maestro-debug-$2" "$GITHUB_WORKSPACE/.maestro/flows/$1" ) > "$OUT/maestro.log" 2>&1
}
run_flow arabify-tap-a-start-localization.yaml a || status=$?
if [[ "$status" -eq 0 ]]; then
  # Localization runs inside the app. Watch it from outside (no Maestro running, so uiautomator can dump).
  state=waiting; last=""
  for i in $(seq 1 60); do
    sleep 15
    # The progress and result text sits below the fold: scroll down before reading.
    adb shell input swipe 540 1800 540 600 300 >/dev/null 2>&1 || true
    adb shell input swipe 540 1800 540 600 300 >/dev/null 2>&1 || true
    texts="$(screen_texts)"
    if [[ "$texts" == *"الملفات:"* || "$texts" == *"اكتمل إنشاء"* ]]; then state=done; last="$texts"; break; fi
    if [[ "$texts" == *"تعذر"* || "$texts" == *"فشل"* || "$texts" == *"خطأ"* ]]; then state=error; last="$texts"; break; fi
    last="$texts"
    (( i % 8 == 0 )) && note "localization still running after $((i*15))s (TAIL of screen text): ${last: -400}"
  done
  note "localization watch ended: state=$state after about $((i*15))s. Screen head: ${last:0:250} ... TAIL: ${last: -700}"
  note "LOCALIZATION-RESULT $(printf '%s' "$last" | tr '|' '\n' | grep -E 'اكتمل إنشاء|أسباب ترك' | tr '\n' ' ' | cut -c1-500)"
  # Product question, independent of any system dialog: is a real signed APK on disk after localization?
LS="$(adb shell run-as com.omega.arabify ls -l cache 2>&1 | grep -i 'arabify-.*apk' | awk '{print $5" bytes "$NF}' | tr '\n' ';')"
note "OUTPUT-FILES in app cache after localization: ${LS:-none listed}"
OUTAPK="$(adb shell run-as com.omega.arabify ls cache 2>/dev/null | tr -d '\r' | grep -E '^arabify-[0-9]+-(signed|unsigned)\.apk$' | head -n1)"
if [[ -n "$OUTAPK" ]]; then
  adb exec-out run-as com.omega.arabify cat "cache/$OUTAPK" > "$OUT/localized.apk" 2>/dev/null || true
  APKSIGNER0="$(find "$ANDROID_HOME/build-tools" -type f -name apksigner | sort -V | tail -n1)"
  VOUT="$("$APKSIGNER0" verify -v --print-certs "$OUT/localized.apk" 2>&1)"; VRC=$?
  note "OUTPUT-APK $OUTAPK pulled: $(stat -c%s "$OUT/localized.apk" 2>/dev/null || echo 0) bytes; apksigner verify exit=$VRC; $(echo "$VOUT" | grep -E '^Verifies|DOES NOT|Verified using|Signer #1 certificate DN' | head -n6 | tr '\n' ' ')"
fi
[[ "$state" == "done" ]] || { status=1; echo "localization did not finish: $state" > "$OUT/maestro.log"; }
fi
part_b_ran=0
if [[ "$status" -eq 0 ]]; then part_b_ran=1; run_flow arabify-tap-b-install.yaml b || status=$?; fi
tail -n 25 "$OUT/maestro.log" | tr '\n' ' ' | cut -c1-900 > "$OUT/maestro-tail.txt"
# Install proof, read from the device rather than from a system screen. The app receives the
# PackageInstaller result itself and finishes, so no "Open/Done" screen is shown. Wait for the
# installer window to go away and the package to appear, then read the installed signer.
inst_path() { adb shell pm path com.joeld.minesweeper 2>/dev/null | tr -d '\r' | sed -n 's/^package://p' | head -n1; }
INST_STATE="not checked"
if [[ "$part_b_ran" -eq 1 ]]; then
INST_STATE="absent"
for i in $(seq 1 60); do
  focus="$(adb shell dumpsys window 2>/dev/null | grep -m1 mCurrentFocus || true)"
  if [[ -n "$(inst_path)" && "$focus" != *ackageinstaller* ]]; then INST_STATE="installed within $((i*3))s"; break; fi
  sleep 3
done
INST_DN="none"; INST_RC="n/a"; INST_SHA=""; LOCAL_SHA=""
INSTP="$(inst_path)"
if [[ -n "$INSTP" ]]; then
  rm -f "$OUT/installed-minesweeper.apk"
  adb pull "$INSTP" "$OUT/installed-minesweeper.apk" > "$OUT/pull.log" 2>&1 || true
  INST_SIZE="$(stat -c%s "$OUT/installed-minesweeper.apk" 2>/dev/null || echo 0)"
  INST_SHA="$(sha256sum "$OUT/installed-minesweeper.apk" 2>/dev/null | cut -d' ' -f1)"
  LOCAL_SHA="$(sha256sum "$OUT/localized.apk" 2>/dev/null | cut -d' ' -f1)"
  APKSI="$(find "$ANDROID_HOME/build-tools" -type f -name apksigner | sort -V | tail -n1)"
  "$APKSI" verify --print-certs "$OUT/installed-minesweeper.apk" > "$OUT/signer.txt" 2>&1; INST_RC=$?
  INST_DN="$(grep -m1 'Signer #1 certificate DN' "$OUT/signer.txt" | sed 's/^[[:space:]]*//')"
  note "INSTALL-RESULT com.joeld.minesweeper ${INST_STATE}; pulled ${INST_SIZE} bytes; sha256 installed=${INST_SHA:0:16} signed=${LOCAL_SHA:0:16}; apksigner exit=${INST_RC}; ${INST_DN:-no DN line}; apksigner head: $(head -c 300 "$OUT/signer.txt" 2>/dev/null | tr '\n' ' ')"
fi
fi
if [[ "$status" -ne 0 ]]; then
  INST_LOG="$(adb logcat -d 2>/dev/null | grep -E 'ArabifyInstall|InstallInstalling|INSTALL_FAILED|InstallStart|Exception|SecurityException' | grep -v 'Maestro' | tail -n 14 | cut -c1-230 | tr '\n' '|')"
  note "INSTALLER-DIAG appop REQUEST_INSTALL_PACKAGES: $(adb shell appops get com.omega.arabify REQUEST_INSTALL_PACKAGES 2>&1 | tr -d '\r' | head -n1); copy-kept: $(adb shell run-as com.omega.arabify ls -l files/original-copy 2>&1 | tr '\n' ';' | cut -c1-200)"
  note "INSTALLER-DIAG minesweeper installed: $(adb shell pm list packages com.joeld.minesweeper 2>&1 | tr -d '\r' | head -n1); state: ${INST_STATE}; signer: ${INST_DN:-none} (apksigner exit ${INST_RC}); focus: $(adb shell dumpsys window 2>/dev/null | grep -m1 mCurrentFocus | cut -c1-120); log: ${INST_LOG:-none}"
  CRASH="$(adb logcat -b crash -d 2>/dev/null | tail -n 12 | tr '\n' ' ' | cut -c1-700)"
  APPLOG="$(adb logcat -d 2>/dev/null | grep -E 'AndroidRuntime|FATAL|com.omega.arabify|ANR in' | tail -n 12 | tr '\n' ' ' | cut -c1-900)"
  STEPS="$(grep -E 'COMPLETED|FAILED|Failed|Error|exception' "$OUT/maestro.log" | head -n 8 | tr '\n' ' ' | cut -c1-600)"
  fail "maestro steps: ${STEPS}. crash buffer: ${CRASH}. app log: ${APPLOG}."
  fail "maestro flow exit $status. Last maestro output: $(cat "$OUT/maestro-tail.txt"). Screen now shows: $(screen_texts)"
  adb exec-out screencap -p > "$OUT/failure-screen.png" || true
  exit 1
fi
note "UI flow completed: picked Minesweeper, tapped start, localized on the emulator, deleted the original through the system dialog, installed through the system installer."

# Did the thumb path actually put the Arabic build on the device?
signer="$(adb shell dumpsys package com.joeld.minesweeper | grep -i -m1 'versionName' | tr -d '\r')"
note "installed Minesweeper after the flow: ${signer}"
adb shell pm path com.joeld.minesweeper > "$OUT/pm-path.txt" || true
[[ -s "$OUT/pm-path.txt" ]] || { fail "Minesweeper is not installed after the install step"; exit 1; }
# The install counts when the package on the device is byte-identical to the signed Arabic build
# whose signature was verified above, or when its signer DN carries the ARABIFY name.
if [[ -n "${INST_SHA:-}" && -n "${LOCAL_SHA:-}" && "$INST_SHA" == "$LOCAL_SHA" ]]; then
  note "installed Minesweeper is byte-identical to the signed Arabic build (sha256 ${INST_SHA})"
elif grep -q "ARABIFY" "$OUT/signer.txt" 2>/dev/null; then
  note "installed Minesweeper signer: $(tr '\n' ' ' < "$OUT/signer.txt")"
else
  fail "cannot show the installed Minesweeper is the signed Arabic build: sha256 installed=${INST_SHA:-none} signed=${LOCAL_SHA:-none}; apksigner exit=${INST_RC:-n/a}; output: $(head -c 400 "$OUT/signer.txt" 2>/dev/null | tr '\n' ' ')"
  exit 1
fi
unzip -l "$OUT/installed-minesweeper.apk" | grep -q "values-ar\|resources.arsc" || true
aapt_bin="$(find "$ANDROID_HOME/build-tools" -type f -name aapt | sort -V | tail -n1)"
"$aapt_bin" dump resources "$OUT/installed-minesweeper.apk" 2>/dev/null | grep -c "locale.*ar" > "$OUT/ar-locale-count.txt" || true
note "arabic locale resource configs in the installed APK: $(cat "$OUT/ar-locale-count.txt" 2>/dev/null)"

# Switch the emulator to Arabic and look at the game on screen.
adb shell settings put system system_locales ar-EG || true
timeout 30 adb reboot || true
timeout 180 adb wait-for-device || { fail "emulator did not return after locale switch"; exit 1; }
for attempt in $(seq 1 90); do
  [[ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" == "1" ]] && break
  sleep 2
done
adb shell input keyevent KEYCODE_WAKEUP >/dev/null 2>&1 || true
adb shell monkey -p com.joeld.minesweeper 1 >/dev/null 2>&1 || true
sleep 10
texts=""
ok=0
for attempt in 1 2 3; do
  texts="$(screen_texts)"
  if [[ "$texts" == *"لعبة جديدة"* && "$texts" == *"سهل"* ]]; then ok=1; break; fi
  sleep 4
done
adb exec-out screencap -p > "$OUT/minesweeper-after-tap-through.png" || true
note "ON-SCREEN TEXT of Minesweeper after the thumb path: ${texts}"
if [[ "$ok" -ne 1 ]]; then
  fail "the game launched but the expected Arabic labels were not on screen"
  exit 1
fi
note "RESULT: thumb path produced Arabic on screen (hierarchy text checked: لعبة جديدة, سهل)."
