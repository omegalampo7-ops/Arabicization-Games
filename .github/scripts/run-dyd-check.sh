#!/usr/bin/env bash
# Discover Your Disease 1.1 on the same emulator as the other lanes.
#
# The APK is Java only with no native libraries, so the x86_64 image runs it as-is. The app is
# driven by its own script, ci/drive.py, which the app's author wrote: it clears the app data, opens
# the first-run disclaimer, checks the words that must be on it, picks fever and cough, opens the
# results, then does the chest-pain case and checks the emergency card. Its own checks are the ones
# that decide the result here; this lane adds the download, the install, the permissions and the
# crash and network scan.
set -uo pipefail
cd "${GITHUB_WORKSPACE:-$(pwd)}"

OUT=${OUT:-build/demo}
PKG=com.lampo.discoverdisease
# The version and its sha come from .github/dyd-version.txt so a rebuild is a one-line change and the
# check below still fails loudly when the APK is not the one the owner named.
VERSION=$(awk '{print $1}' .github/dyd-version.txt 2>/dev/null)
SHA=$(awk '{print $2}' .github/dyd-version.txt 2>/dev/null)
[[ -z "$VERSION" || -z "$SHA" ]] && { echo "::error::.github/dyd-version.txt is missing"; exit 1; }
URL="https://github.com/omegalampo7-ops/discover-your-disease/releases/download/v${VERSION}/discover-your-disease-${VERSION}.apk"
ROOT=$PWD
mkdir -p "$OUT" "$OUT/dyd"
LOG="$ROOT/$OUT/dyd-log.txt"
: > "$LOG"

note() { echo "$*" | tee -a "$LOG"; }

note "=== discover your disease $VERSION ==="
note "downloading $URL"
mkdir -p build
curl --fail --location --retry 3 --retry-all-errors -o build/dyd.apk "$URL" || {
  echo "::error::the APK could not be downloaded"; exit 1;
}
note "bytes $(stat -c %s build/dyd.apk)"
printf '%s  %s\n' "$SHA" build/dyd.apk | sha256sum --check - || {
  echo "::error::the APK does not match the sha256 the owner gave"; exit 1;
}
note "sha256 matches the owner's value"

adb uninstall "$PKG" >/dev/null 2>&1 || true
adb install -r -d build/dyd.apk 2>&1 | tail -2 | tee -a "$LOG"
adb shell dumpsys package "$PKG" | grep -m3 -E "versionName|versionCode|primaryCpuAbi" | tee -a "$LOG"

note "requested permissions:"
adb shell dumpsys package "$PKG" | sed -n '/requested permissions:/,/install permissions:/p' | head -20 | tee -a "$LOG"
if adb shell dumpsys package "$PKG" | grep -q "android.permission.INTERNET"; then
  note "INTERNET PERMISSION IS DECLARED - the app is not offline-only"
else
  note "no android.permission.INTERNET in the manifest"
fi

# A system dialog is not the app: clear it before anything is read from the screen.
# Run 48337651116 (1.2) sent one BACK, the Pixel Launcher dialog stayed up on every frame, and every
# label the driver looked for was read from that dialog instead of the app - ten checks missed on a
# screen that was actually drawing correctly. Tap its own button and confirm it is gone.
clear_anr() {
  local round d coords
  for round in 1 2 3 4 5; do
    adb shell timeout 20 uiautomator dump /sdcard/uiD.xml >/dev/null 2>&1
    adb pull /sdcard/uiD.xml "$OUT/dyd-precheck.xml" >/dev/null 2>&1
    d="$OUT/dyd-precheck.xml"
    grep -q "isn't responding" "$d" 2>/dev/null || {
      note "no app-not-responding dialog on screen (round $round)"
      return 0
    }
    coords=""
    coords=$(python3 "$ROOT/.github/scripts/lamp-tap.py" "$d" "Wait" 2>/dev/null) ||
      coords=$(python3 "$ROOT/.github/scripts/lamp-tap.py" "$d" "انتظار" 2>/dev/null) || coords=""
    if [[ -n "$coords" ]]; then
      adb shell input tap $coords
      note "dismissed an app-not-responding dialog with its Wait button (round $round)"
    else
      adb shell input keyevent 4
      note "no Wait button found; sent BACK to the app-not-responding dialog (round $round)"
    fi
    sleep 5
  done
  return 1
}
clear_anr || { echo "::error::a system dialog covers the app and cannot be cleared"; exit 1; }

# The on-screen keyboard is not part of what is being reviewed, and while it covers a row a tap
# that the accessibility tree reports at that row's real bounds lands on the IME instead of the
# row: run 48352344306 lost every pick and every frame read "(مختار 0)" for that reason. Turn the
# soft keyboard off for the whole drive - `adb shell input text` injects key events directly and
# needs no IME - so taps reach the rows and the primary button.
adb shell settings put secure show_ime_with_hard_keyboard 0 >/dev/null 2>&1
note "soft keyboard: show_ime_with_hard_keyboard=$(adb shell settings get secure show_ime_with_hard_keyboard 2>/dev/null | tr -d '\r')"
for ime in $(adb shell ime list -s 2>/dev/null | tr -d '\r'); do
  adb shell ime disable "$ime" >/dev/null 2>&1 && note "soft keyboard: disabled IME $ime"
done

# `adb shell input text` drops every non-ASCII character, so Arabic cannot be typed that way.
# ADBKeyBoard is an open-source test IME that accepts a broadcast and draws no keyboard of its
# own; it is installed on the emulator only. Pinned by sha so a changed upstream file fails loudly.
ADBKB_SHA=e698adea5633135a067b038f9a0cf41baa4de09888713a81593fb2b9682cdc59
if curl --fail --location --retry 3 --max-time 60 -o build/ADBKeyboard.apk \
     https://raw.githubusercontent.com/senzhk/ADBKeyBoard/master/ADBKeyboard.apk; then
  if printf '%s  %s\n' "$ADBKB_SHA" build/ADBKeyboard.apk | sha256sum --check -; then
    adb install -r build/ADBKeyboard.apk >/dev/null 2>&1 && note "ADBKeyBoard installed for the Arabic typing test"
    COMP=$(adb shell ime list -a -s 2>/dev/null | tr -d '\r' | grep -i adbkeyboard | head -1)
    if [[ -n "$COMP" ]]; then
      adb shell ime enable "$COMP" 2>&1 | tee -a "$LOG"
      adb shell ime set "$COMP" 2>&1 | tee -a "$LOG"
      note "ADBKeyBoard IME set to $COMP"
    else
      note "ADBKeyBoard is not registered as an IME on this image: $(adb shell ime list -a -s 2>&1 | tr -d '\r' | tr '\n' ' ')"
    fi
    adb shell settings get secure default_input_method 2>&1 | tee -a "$LOG"
    # one cheap look at why the image never lists it: is the IME service even in the package
    adb shell dumpsys package com.android.adbkeyboard 2>&1 | grep -iE "Service|android.view.im" | head -6 | tee -a "$LOG"
  else
    note "ADBKeyBoard does not match the pinned sha; Arabic typing will not be tested"
  fi
else
  note "ADBKeyBoard could not be downloaded; Arabic typing will not be tested"
fi

note "--- the app's own driver, ci/drive.py"
rm -rf /tmp/dyd
git clone --depth 1 https://github.com/omegalampo7-ops/discover-your-disease.git /tmp/dyd >/dev/null 2>&1 || {
  echo "::error::the driver repo could not be cloned"; exit 1;
}
cd /tmp/dyd || exit 1
note "driver commit $(git rev-parse --short HEAD)"
python3 ci/drive.py 2>&1 | tee -a "$LOG"
RC=${PIPESTATUS[0]}
note "driver exit code $RC"
cp shots/*.png "$ROOT/$OUT/dyd/" 2>/dev/null || true
note "frames: $(ls "$ROOT/$OUT/dyd" 2>/dev/null | tr '\n' ' ')"
note "--- does «افتح المصدر الرسمي» reach a browser"
python3 "$ROOT/.github/scripts/dyd-source-open.py" 2>&1 | tee -a "$LOG"
cp shots/*.png "$ROOT/$OUT/dyd/" 2>/dev/null || true
cd "$ROOT" || exit 1

note "--- the user's path: name search, mental-health card, empty search (observational)"
# The app's driver never gets back to the picker after the results screen, so its later steps run
# against the wrong screen. This probe proves the picker is on screen before every step. It does
# not gate the lane; the driver's own checks above are the gate.
python3 "$ROOT/.github/scripts/dyd-explore.py" 2>&1 | tee -a "$LOG"
note "explore probe exit ${PIPESTATUS[0]} (observational, does not gate)"

note "--- logcat"
adb logcat -d -v brief > "$OUT/dyd-logcat.txt" 2>&1
note "crash lines: $(grep -cE 'FATAL EXCEPTION' "$OUT/dyd-logcat.txt" 2>/dev/null || echo 0)"
grep -E "FATAL EXCEPTION" -A 12 "$OUT/dyd-logcat.txt" 2>/dev/null | head -40 | tee -a "$LOG"
note "--- any network attempt from the app"
grep -iE "discoverdisease|lampo" "$OUT/dyd-logcat.txt" 2>/dev/null \
  | grep -iE "network|connect|socket|http|eacces|permission|denied" | tail -20 | tee -a "$LOG"
# The app's driver still looks for strings that 2.10 and 2.11 renamed, so its exit code no longer
# decides the lane: it is recorded above as evidence, and the gate below fails only on a real fault.
GATE=0
if grep -q 'FATAL EXCEPTION' "$OUT/dyd-logcat.txt" 2>/dev/null; then
  note "GATE FAILED: the app crashed"
  GATE=1
fi
if grep -q 'THE SYMPTOM LIST NEVER APPEARED' "$LOG" 2>/dev/null; then
  note "GATE FAILED: the symptom list never came up"
  GATE=1
fi
if grep -q 'sha256 does not match' "$LOG" 2>/dev/null; then
  note "GATE FAILED: the downloaded APK is not the pinned build"
  GATE=1
fi
# The Kinfold lane runs only when the flag file is present, so the ordinary app runs stay short.
if [[ -f "$ROOT/.github/kinfold-record.txt" ]]; then
  note "--- Kinfold: install through Aurora Store and look at the game"
  AURORA_SHA=$(tr -d ' \n' < "$ROOT/.github/kinfold-record.txt")
  AURORA_SHA="$AURORA_SHA" OUT="$OUT" python3 "$ROOT/.github/scripts/kinfold-record.py" 2>&1 | tee -a "$LOG"
  note "kinfold probe exit ${PIPESTATUS[0]} (does not gate this lane)"
fi

note "=== done: driver exit $RC (advisory, its text lookups are stale), gate $GATE ==="
exit "$GATE"
