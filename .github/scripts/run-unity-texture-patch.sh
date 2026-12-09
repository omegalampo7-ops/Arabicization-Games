#!/usr/bin/env bash
# Prove the Unity write path on a real game: rewrite RGBA32 textures inside the
# untouched doggiehood -emulator.apk, re-sign, install on the running emulator
# and screenshot the result so the painted mark is visible in the running game.
#
# Input APK is the one the unity baseline leg already downloaded and verified.
set -uo pipefail

OUT=build/unity-texture-patch
SHOT_DIR=build/test-game/localized
APK_IN=build/unity-baseline/doggiehood-emulator.apk
PKG=io.github.derekwinters.doggiehood.emulator
SHOT="$SHOT_DIR/unity-texture-patch-doggiehood.png"

fail() { echo "::error::UNITY-TEXTURE-PATCH $*"; }
note() { echo "::notice::UNITY-TEXTURE-PATCH $*"; }

mkdir -p "$OUT" "$SHOT_DIR"

if [[ ! -f "$APK_IN" ]]; then
  fail "baseline APK missing at $APK_IN"
  exit 1
fi

if ! python3 -c "import UnityPy, PIL" >/dev/null 2>&1; then
  python3 -m pip install --user --quiet "UnityPy==1.25.4" "Pillow" || {
    fail "could not install UnityPy"
    exit 1
  }
fi
note "unitypy=$(python3 -c 'import UnityPy; print(UnityPy.__version__)')"

mapfile -t TEXTURES < <(grep -v '^[[:space:]]*$' .github/unity-texture-patch.txt)
if [[ ${#TEXTURES[@]} -eq 0 ]]; then
  fail "no texture names in .github/unity-texture-patch.txt"
  exit 1
fi
args=()
for t in "${TEXTURES[@]}"; do args+=(--texture "$t"); done

if ! python3 .github/scripts/unity-texture-patch.py \
      --apk-in "$APK_IN" \
      --apk-out "$OUT/doggiehood-texture-patch-unsigned.apk" \
      --report "$OUT/report.json" "${args[@]}"; then
  fail "texture patch failed"
  exit 1
fi
note "patched=$(python3 -c 'import json;print(json.load(open("build/unity-texture-patch/report.json"))["texturesPatched"])') entries=$(python3 -c 'import json;print(json.load(open("build/unity-texture-patch/report.json"))["entriesReplaced"])')"

keytool -genkeypair -keystore "$OUT/ci.jks" -storepass arabifyci -keypass arabifyci \
  -alias ci -keyalg RSA -keysize 2048 -validity 2 -dname "CN=arabify-ci" >/dev/null 2>&1 || {
  fail "keytool failed"
  exit 1
}

apksigner_bin=$(command -v apksigner || true)
if [[ -z "$apksigner_bin" ]]; then
  for candidate in "$ANDROID_HOME"/build-tools/*/apksigner "$ANDROID_SDK_ROOT"/build-tools/*/apksigner; do
    [[ -x "$candidate" ]] && apksigner_bin="$candidate"
  done
fi
if [[ -z "$apksigner_bin" ]]; then
  fail "apksigner not found"
  exit 1
fi

"$apksigner_bin" sign --ks "$OUT/ci.jks" --ks-pass pass:arabifyci --key-pass pass:arabifyci \
  --out "$OUT/doggiehood-texture-patch.apk" "$OUT/doggiehood-texture-patch-unsigned.apk" || {
  fail "apksigner sign failed"
  exit 1
}
"$apksigner_bin" verify --print-certs "$OUT/doggiehood-texture-patch.apk" \
  > "$OUT/signature.txt" 2>&1 || {
  fail "apksigner verify failed"
  exit 1
}
note "signed $(head -2 "$OUT/signature.txt" | tr '\n' ' ')"

adb uninstall "$PKG" >/dev/null 2>&1 || true
if ! adb install "$OUT/doggiehood-texture-patch.apk" > "$OUT/install.txt" 2>&1; then
  fail "install failed: $(tail -3 "$OUT/install.txt" | tr '\n' ' ')"
  exit 1
fi
note "installed $(tail -1 "$OUT/install.txt")"

adb shell monkey -p "$PKG" 1 >/dev/null 2>&1 || true
sleep 30
if ! adb shell pidof "$PKG" > "$OUT/process.txt" 2>/dev/null; then
  fail "patched game is not running"
  adb logcat -d -v time > "$OUT/logcat.txt" 2>/dev/null || true
  exit 1
fi
note "running pid=$(cat "$OUT/process.txt")"

adb exec-out screencap -p > "$SHOT" || {
  fail "screencap failed"
  exit 1
}
python3 - "$SHOT" <<'PY' || exit 1
import sys
from PIL import Image
path = sys.argv[1]
with Image.open(path) as image:
    image.load()
    width, height = image.size
if width < 100 or height < 100:
    raise SystemExit(f"screenshot too small: {width}x{height}")
print(f"screenshot {width}x{height}")
PY
adb shell uiautomator dump /sdcard/unity-patch-window.xml >/dev/null 2>&1 || true
adb shell cat /sdcard/unity-patch-window.xml > "$OUT/window.xml" 2>/dev/null || true
adb logcat -d -v time > "$OUT/logcat.txt" 2>/dev/null || true
note "screenshot=$SHOT"
exit 0
