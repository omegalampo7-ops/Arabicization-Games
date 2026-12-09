#!/usr/bin/env bash
# Build Pixel Wheels from source with Arabic enabled.
#
# Injecting an ar.po into the upstream APK cannot work: the game's po parser
# keeps a whitelist of plural expressions, Arabic's six-form rule is not in it,
# and the load fails ("Unknown plural expression") so the game stays English.
# Run 48180982841 proved that from the game's own logcat. So the game is built
# here, with the rule registered and a font set that can draw Arabic.
#
# The checkout is pinned; the patch lives in .github/scripts/pixelwheels-ar-patch.py
# and the catalogue in fixtures/pixelwheels/ar.po when it exists.
set -uo pipefail

PW_REPO="${PW_REPO:-https://github.com/agateau/pixelwheels.git}"
PW_REF="${PW_REF:-master}"   # a branch or tag: GitHub refuses a depth-1 fetch by SHA
OUT="${OUT:-build/test-game/pixelwheels-ar}"
APK_OUT="$OUT/android-itchio-debug.apk"

mkdir -p "$OUT"
rm -rf "$OUT/src"

echo "::notice::PIXELWHEELS-SOURCE clone $PW_REPO @ $PW_REF"
if ! git clone --quiet --depth 1 --branch "$PW_REF" "$PW_REPO" "$OUT/src"; then
  echo "::error::could not clone Pixel Wheels at $PW_REF"
  exit 1
fi
echo "::notice::PIXELWHEELS-SOURCE at $(git -C "$OUT/src" rev-parse --short HEAD)"

# Pixel Wheels does not commit its generated assets: sprites.atlas, the maps and
# the packed sounds are produced by core/assets-src, which needs Aseprite. Take
# them from the pinned upstream APK instead (the assets are CC BY-SA 4.0 and we
# redistribute them anyway), then let the patch add Arabic on top.
PINNED_APK="${PINNED_APK:-build/test-game/pixelwheels.apk}"
if [[ ! -s "$PINNED_APK" ]]; then
  echo "::error::the pinned Pixel Wheels APK is missing at $PINNED_APK"
  exit 1
fi
MERGE="$(mktemp -d)"
if ! unzip -q -o "$PINNED_APK" 'assets/*' -d "$MERGE"; then
  echo "::error::could not read the assets out of the pinned APK"
  exit 1
fi
cp -r "$MERGE/assets/." "$OUT/src/android/assets/"
echo "::notice::PIXELWHEELS-ASSETS merged from the pinned APK: $(find "$MERGE/assets" -type f | wc -l) files"

if ! python3 .github/scripts/pixelwheels-ar-patch.py "$OUT/src"; then
  echo "::error::the Arabic patch did not apply"
  exit 1
fi

# The runner already provides JDK 17 and the Android SDK; Gradle comes from the
# wrapper in the checkout.
# Maven Central rate-limits shared runner IPs with HTTP 429, which kills the build
# while it resolves a dependency. Retry a few times with a pause instead of
# failing the whole run for it.
built=0
for attempt in 1 2 3; do
  if ( cd "$OUT/src" && ./gradlew :android:assembleDebug --console=plain ); then
    built=1
    break
  fi
  echo "::warning::Pixel Wheels source build attempt $attempt failed; retrying in 45s"
  sleep 45
done
if [[ "$built" != 1 ]]; then
  echo "::error::the Pixel Wheels source build failed"
  exit 1
fi

BUILT="$OUT/src/android/build/outputs/apk/itchio/debug/android-itchio-debug.apk"
[[ -s "$BUILT" ]] || BUILT="$(find "$OUT/src/android/build/outputs/apk" -name '*.apk' -print -quit)"
if [[ ! -s "$BUILT" ]]; then
  echo "::error::no APK came out of the build"
  exit 1
fi
cp "$BUILT" "$APK_OUT"

# Verify the three things the patch is supposed to do, inside the built APK.
WORK="$(mktemp -d)"
unzip -q -o "$APK_OUT" "assets/po/ar.po" "assets/ui/languages.xml" "assets/fonts/*" -d "$WORK" || {
  echo "::error::the built APK is missing the Arabic assets"
  exit 1
}
grep -q 'id="ar"' "$WORK/assets/ui/languages.xml" || { echo "::error::languages.xml has no Arabic entry"; exit 1; }
grep -q 'nplurals=6' "$WORK/assets/po/ar.po" || { echo "::error::ar.po does not carry the six Arabic plural forms"; exit 1; }
grep -q 'n==0?0:n==1?1:n==2?2' "$WORK/assets/po/ar.po" || { echo "::error::ar.po does not use the registered Arabic plural rule"; exit 1; }
# Check the font the Arabic font set actually names, not a hard-coded family,
# so swapping the face does not fail the run.
ar_font="$(tr '\n' ' ' < "$WORK/assets/ui/languages.xml" | grep -o 'id="arabic"[^>]*defaultFontName="[^"]*"' | sed 's/.*defaultFontName="\([^"]*\)".*/\1/' | head -1)"
[[ -n "$ar_font" ]] || { echo "::error::languages.xml has no Arabic font set"; exit 1; }
ls "$WORK/assets/fonts/" | grep -qxF "$ar_font" || { echo "::error::the Arabic font $ar_font is not in the APK"; exit 1; }

echo "::notice::PIXELWHEELS-AR-APK $(stat -c%s "$APK_OUT") bytes sha256 $(sha256sum "$APK_OUT" | cut -c1-16) entries=$(grep -c '^msgid ' "$WORK/assets/po/ar.po")"
