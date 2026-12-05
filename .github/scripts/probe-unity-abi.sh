#!/usr/bin/env bash
# Runs inside the emulator runner's shell. Answers one question with evidence: can this x86_64 image install
# and start an ARM-only Unity game? Every Unity APK checked so far ships arm64-v8a or armeabi-v7a only.
set -uo pipefail

for apk in build/probe/carrunner.apk build/probe/flappy.apk; do
  name=$(basename "$apk")
  echo "== install ${name}"
  adb install -r "$apk" 2>&1 | tail -5
  echo "install-exit=${PIPESTATUS[0]}"
done

echo "== packages matching car/flappy/neon"
adb shell pm list packages | grep -Ei "car|flappy|neon" || echo "none installed"

echo "== device ABI support"
adb shell getprop ro.product.cpu.abilist || true
echo "== native bridge (empty means no ARM translation)"
adb shell getprop ro.dalvik.vm.native.bridge || true
adb shell getprop ro.enable.native.bridge.exec || true

echo "== third-party packages on the image"
adb shell pm list packages -3 || true

for pkg in $(adb shell pm list packages -3 | sed 's/package://' | tr -d '\r'); do
  echo "== launch ${pkg}"
  adb shell monkey -p "${pkg}" -c android.intent.category.LAUNCHER 1 2>&1 | tail -3
  sleep 15
  adb shell dumpsys window 2>/dev/null | grep -E "mCurrentFocus|mFocusedApp" | head -3 || true
  adb exec-out screencap -p > "build/probe/${pkg}.png" 2>/dev/null || true
  ls -l "build/probe/${pkg}.png" 2>/dev/null || echo "no capture for ${pkg}"
done
