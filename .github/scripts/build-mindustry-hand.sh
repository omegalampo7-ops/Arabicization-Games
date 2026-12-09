#!/usr/bin/env bash
# Put the hand Arabic catalogue into Mindustry and produce an installable APK.
#
# The lane used to build Mindustry from source (tag v152). That path is closed:
# v152's android/build.gradle pulls Arc's Android natives from jitpack at the
# pinned commit (run 48249618561: "Could not resolve all files for
# configuration ':android:natives'"), jitpack answers 404 for that commit, and
# building those natives here would need the NDK and a long native compile.
#
# So the lane repacks the official F-Droid build instead. Mindustry reads its
# bundle, its locale list and its font straight out of assets/, which means
# replacing three entries in the APK is enough: assets/bundles/bundle_ar.properties
# (hand catalogue, shaped, visual order), assets/locales (+ "ar") and
# assets/fonts/font.woff (Noto Naskh Arabic). On an Arabic device the game then
# picks "ar" by itself, because it is the closest locale the APK offers.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
OUT="$REPO_ROOT/build/test-game"
PINNED="$OUT/mindustry.apk"
PINNED_SHA=64bf33842d8f5495656c44868ea3d11ca5998bf6e36bbb428064dcc58c2e9f44
mkdir -p "$OUT"

if [[ ! -s "$PINNED" ]]; then
  curl --fail --location --retry 3 --retry-all-errors \
    "https://f-droid.org/repo/io.anuke.mindustry_1115.apk" --output "$PINNED"
fi
echo "$PINNED_SHA  $PINNED" | sha256sum --check - || {
  echo "::error::the pinned Mindustry APK does not match its recorded sha256"; exit 1; }

PATCHED="$OUT/mindustry-ar-hand-unsigned.apk"
python3 "$REPO_ROOT/.github/scripts/mindustry-ar-patch.py" --apk "$PINNED" "$PATCHED" \
  | tee "$OUT/mindustry-patch.txt"

BUILD_TOOLS="$(find "${ANDROID_HOME:-/usr/local/lib/android/sdk}/build-tools" -maxdepth 1 -mindepth 1 -type d | sort -V | tail -n1)"
ZIPALIGN="$BUILD_TOOLS/zipalign"
APKSIGNER="$BUILD_TOOLS/apksigner"
KEYSTORE="$OUT/mindustry-hand.keystore"
[[ -x "$ZIPALIGN" && -x "$APKSIGNER" ]] || { echo "::error::zipalign/apksigner missing in $BUILD_TOOLS"; exit 1; }

if [[ ! -s "$KEYSTORE" ]]; then
  keytool -genkeypair -keystore "$KEYSTORE" -alias arabify \
    -storepass arabify -keypass arabify -keyalg RSA -keysize 2048 -validity 10000 \
    -dname "CN=Arabify Hand Build, O=Arabify" >/dev/null 2>&1
fi

"$ZIPALIGN" -p -f 4 "$PATCHED" "$OUT/mindustry-ar-hand-aligned.apk"
"$APKSIGNER" sign --ks "$KEYSTORE" --ks-key-alias arabify \
  --ks-pass pass:arabify --key-pass pass:arabify \
  --out "$OUT/mindustry-ar-hand.apk" "$OUT/mindustry-ar-hand-aligned.apk"
"$APKSIGNER" verify --print-certs "$OUT/mindustry-ar-hand.apk" | head -5

rm -f "$PATCHED" "$OUT/mindustry-ar-hand-aligned.apk"
sha256sum "$OUT/mindustry-ar-hand.apk" | tee "$OUT/mindustry-ar-hand.sha256"
ls -l "$OUT/mindustry-ar-hand.apk"
