#!/usr/bin/env bash
# Prove the Unity text path on a real game: swap English literals for Arabic
# inside global-metadata.dat, re-sign, install on the running emulator and
# screenshot the running game so the Arabic is visible on screen.
#
# Literals keep their exact byte length, so no metadata table moves.
set -uo pipefail

OUT=build/unity-text-patch
SHOT_DIR=build/test-game/localized
APK_IN=build/unity-baseline/doggiehood-emulator.apk
PKG=io.github.derekwinters.doggiehood.emulator
SHOT="$SHOT_DIR/unity-text-patch-doggiehood.png"

fail() { echo "::error::UNITY-TEXT-PATCH $*"; }
note() { echo "::notice::UNITY-TEXT-PATCH $*"; }

mkdir -p "$OUT" "$SHOT_DIR"

if [[ ! -f "$APK_IN" ]]; then
  fail "baseline APK missing at $APK_IN"
  exit 1
fi
if [[ ! -s .github/unity-text-patch.txt ]]; then
  fail "no pairs in .github/unity-text-patch.txt"
  exit 1
fi

if ! python3 .github/scripts/unity-metadata-text-patch.py \
      --apk-in "$APK_IN" \
      --apk-out "$OUT/doggiehood-text-patch-unsigned.apk" \
      --report "$OUT/report.json" \
      --pair-file .github/unity-text-patch.txt; then
  fail "metadata text patch failed"
  exit 1
fi
python3 - "$OUT/report.json" <<'PY' || exit 1
import json
import sys
report = json.load(open(sys.argv[1], encoding="utf-8"))
for pair in report["pairs"]:
    print(f"::notice::UNITY-TEXT-PATCH pair english={pair['english']!r} arabic={pair['arabic']} "
          f"bytes={pair['bytes']} arabicBytes={pair['arabicBytes']} offsets={pair['offsets']}")
PY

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
  --out "$OUT/doggiehood-text-patch.apk" "$OUT/doggiehood-text-patch-unsigned.apk" || {
  fail "apksigner sign failed"
  exit 1
}
"$apksigner_bin" verify "$OUT/doggiehood-text-patch.apk" || {
  fail "apksigner verify failed"
  exit 1
}
note "signed apk=$(stat -c%s "$OUT/doggiehood-text-patch.apk") bytes"

adb uninstall "$PKG" >/dev/null 2>&1 || true
if ! adb install "$OUT/doggiehood-text-patch.apk" > "$OUT/install.txt" 2>&1; then
  fail "install failed: $(tail -3 "$OUT/install.txt" | tr '\n' ' ')"
  exit 1
fi
note "installed $(tail -1 "$OUT/install.txt")"

adb shell monkey -p "$PKG" 1 >/dev/null 2>&1 || true
sleep 30
if ! adb shell pidof "$PKG" > "$OUT/process.txt" 2>/dev/null; then
  fail "text-patched game is not running"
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
adb logcat -d -v time > "$OUT/logcat.txt" 2>/dev/null || true
note "screenshot=$SHOT"
exit 0
