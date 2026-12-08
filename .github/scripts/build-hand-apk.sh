#!/usr/bin/env bash
# Rebuild the hand-translated APK with the bundle that is in this repo, so a
# bundle change can be looked at on screen before anything ships.
#
# Only the one entry is replaced inside the original APK: re-zipping the whole
# tree compresses resources.arsc and Android then refuses to install it.
set -euo pipefail

HAND_APK_URL="${HAND_APK_URL:-https://raw.githubusercontent.com/omegalampo7-ops/Arabicization-Games/ci-screenshots/hand/mind-ar-hand.apk}"
BUNDLE="${BUNDLE:-hand/ar-visual.properties}"
OUT=build/hand-rebuild
mkdir -p "$OUT"

[ -f "$BUNDLE" ] || { echo "::error::bundle not found at $BUNDLE"; exit 1; }
curl --fail --location --retry 3 --retry-all-errors -o "$OUT/base.apk" "$HAND_APK_URL" || {
  echo "::error::the published hand APK is not reachable"; exit 1; }
cp "$OUT/base.apk" "$OUT/work.apk"

mkdir -p "$OUT/entry/assets/bundles"
cp "$BUNDLE" "$OUT/entry/assets/bundles/bundle_ar.properties"
( cd "$OUT/entry" && zip -q -X "$OUT/work.apk" assets/bundles/bundle_ar.properties )

BT="$(find "$ANDROID_HOME/build-tools" -type f -name apksigner | sort -V | tail -n1)"
BT="$(dirname "$BT")"
[ -x "$BT/zipalign" ] || { echo "::error::zipalign not found next to apksigner"; exit 1; }

"$BT/zipalign" -p -f 4 "$OUT/work.apk" "$OUT/aligned.apk"

if [ ! -f "$OUT/ci.jks" ]; then
  keytool -genkeypair -keystore "$OUT/ci.jks" -storepass arabifyci -keypass arabifyci \
    -alias ci -keyalg RSA -keysize 2048 -validity 30 -dname "CN=arabify-ci" >/dev/null 2>&1
fi
"$BT/apksigner" sign --ks "$OUT/ci.jks" --ks-pass pass:arabifyci --key-pass pass:arabifyci \
  --out "$OUT/hand-rebuilt.apk" "$OUT/aligned.apk"
"$BT/apksigner" verify "$OUT/hand-rebuilt.apk" >/dev/null || { echo "::error::signature does not verify"; exit 1; }

echo "::notice::HAND-REBUILD $(stat -c%s "$OUT/hand-rebuilt.apk") bytes from $(stat -c%s "$OUT/base.apk"); bundle sha256 $(sha256sum "$BUNDLE" | cut -c1-16); signed with a throwaway CI key, NOT the release key"
