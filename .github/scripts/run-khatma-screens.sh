#!/usr/bin/env bash
# Khatma (com.omegalampo.khatma) smoke run: does it open at all, and what do the
# three states the owner asked for actually show. The device locale is already
# ar-EG by the time this runs, so the app renders RTL.
#
# First pass only observes: it captures the first frame, dumps the view
# hierarchy so the real tap targets are known, and keeps the filtered logcat.
# Tap-driven states are added once the hierarchy shows where the controls are.
set -uo pipefail
cd "${GITHUB_WORKSPACE:-.}"

KHATMA_APK_URL="https://raw.githubusercontent.com/omegalampo7-ops/Arabicization-Games/ci-screenshots/hand/khatma.apk"
KHATMA_APK=build/test-game/khatma.apk
PKG=com.omegalampo.khatma
OUT=build/demo

mkdir -p "$OUT" build/test-game
if ! curl --fail --location --retry 3 --retry-all-errors -o "$KHATMA_APK" "$KHATMA_APK_URL"; then
  echo "::notice::KHATMA not published; skipping the khatma captures"
  exit 0
fi
echo "::notice::KHATMA apk downloaded"

adb shell pm uninstall "$PKG" >/dev/null 2>&1 || true
if ! adb install -r "$KHATMA_APK" >/dev/null 2>&1; then
  echo "::error::KHATMA install failed"
  adb install -r "$KHATMA_APK" 2>&1 | tail -5 || true
  exit 0
fi

adb logcat -c >/dev/null 2>&1 || true
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 || \
  adb shell am start -n "$PKG/.MainActivity" >/dev/null 2>&1 || true
sleep 12

fg="$(adb shell dumpsys activity activities 2>/dev/null | grep -E 'topResumedActivity' | tail -n 1 | tr -d '\r')"
echo "::notice::KHATMA foreground: ${fg:0:160}"
if [[ "$fg" != *"$PKG"* ]]; then
  echo "::error::KHATMA is not in the foreground after launch"
fi

adb exec-out screencap -p > "$OUT/khatma-1-initial.png" 2>/dev/null || true
[[ -s "$OUT/khatma-1-initial.png" ]] && echo "::notice::SCREENSHOT khatma-initial captured"

adb shell uiautomator dump /sdcard/khatma-ui.xml >/dev/null 2>&1 || true
adb pull /sdcard/khatma-ui.xml "$OUT/khatma-ui.xml" >/dev/null 2>&1 || true
if [[ -s "$OUT/khatma-ui.xml" ]]; then
  echo "::notice::KHATMA ui dump captured ($(wc -c < "$OUT/khatma-ui.xml") bytes)"
else
  echo "::warning::KHATMA uiautomator dump unavailable"
fi

adb logcat -d -v brief 2>/dev/null | grep -E "$PKG|AndroidRuntime|FATAL" | tail -200 > "$OUT/khatma-logcat.txt" || true
echo "::notice::KHATMA logcat lines: $(wc -l < "$OUT/khatma-logcat.txt" 2>/dev/null || echo 0)"
exit 0
