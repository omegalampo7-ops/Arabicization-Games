#!/usr/bin/env bash
# Build the Mindustry Arabic APK and sign it with the one fixed release key.
#
# The keystore never lives in this repository. It comes from the environment:
#   HAND_KEYSTORE_B64    base64 of the PKCS12 keystore  (a repository secret)
#   HAND_KEYSTORE_PASS   the keystore password          (a repository secret)
#   HAND_KEYSTORE_ALIAS  the alias inside it            (default: mindustry)
#
# The decoded keystore is written under $RUNNER_TEMP (or $TMPDIR) with mode 600,
# used, and removed by a trap on exit. Neither the keystore nor the password is
# ever echoed: apksigner reads the password from the environment (env:KS_PASS),
# never from argv, so it cannot show up in a process list or a log.
#
# After signing, ci/check-signing-key.sh compares the certificate inside the APK
# with ci/expected-signer-sha256.txt. A different key exits 1 here, so a build
# signed with the wrong key cannot be published by mistake.
#
#   HAND_KEYSTORE_B64=... HAND_KEYSTORE_PASS=... bash ci/mindustry-release-build.sh [out.apk]
#
# Output: the signed APK, its sha256 on stdout, and the signer the gate printed.
set -euo pipefail
cd "$(dirname "$0")/.."   # repository root, wherever this is run from

OUT_APK="${1:-build/mindustry-ar-release.apk}"
STOCK="build/test-game/mindustry.apk"
STOCK_URL="https://f-droid.org/repo/io.anuke.mindustry_1115.apk"
STOCK_SHA256="64bf33842d8f5495656c44868ea3d11ca5998bf6e36bbb428064dcc58c2e9f44"
BUNDLE="ci/bundle_ar-0.4.8.visual.properties"
# The reviewed bundle is pinned by content, not by path. A file at that path
# whose bytes are not these bytes is not the reviewed bundle, and the build
# stops. A successor bundle means a deliberate edit to this line in the same
# commit that adds the file, so a release can never quietly ship a bundle
# nobody reviewed.
BUNDLE_SHA256="86914e4b4809d4f79db525872c17288b1fe456977e54481f8590ac0c58e26cbe"
WORK="build/hand-build"
ALIAS="${HAND_KEYSTORE_ALIAS:-mindustry}"
TMPBASE="${RUNNER_TEMP:-${TMPDIR:-/tmp}}"

die() { echo "::error::$1" >&2; exit 1; }

# --- the key: from the secret, never from the repo -------------------------
[[ -n "${HAND_KEYSTORE_B64:-}" ]] || die "HAND_KEYSTORE_B64 is not set. The release keystore comes from the repository secret, never from this repo."
[[ -n "${HAND_KEYSTORE_PASS:-}" ]] || die "HAND_KEYSTORE_PASS is not set."

KS="$(mktemp "$TMPBASE/hand-release-XXXXXX.jks")"
cleanup() { rm -f "$KS"; }
trap cleanup EXIT INT TERM

umask 077
printf '%s' "$HAND_KEYSTORE_B64" | base64 -d > "$KS" || die "HAND_KEYSTORE_B64 is not valid base64"
[[ -s "$KS" ]] || die "decoded keystore is empty"
chmod 600 "$KS"

keytool -list -keystore "$KS" -storepass:env HAND_KEYSTORE_PASS -alias "$ALIAS" >/dev/null 2>&1 \
  || die "the keystore does not open with HAND_KEYSTORE_PASS, or has no alias $ALIAS"

# --- build: stock APK + the committed bundle ------------------------------
SDK="${ANDROID_HOME:-/usr/local/lib/android/sdk}"
BT="$(ls -d "$SDK"/build-tools/* 2>/dev/null | sort -V | tail -n1 || true)"
[[ -n "$BT" && -x "$BT/apksigner" ]] || die "no apksigner under $SDK/build-tools"

mkdir -p "$(dirname "$OUT_APK")" "$WORK"
if [[ ! -s "$STOCK" ]]; then
  curl --fail --location --retry 3 --retry-all-errors "$STOCK_URL" --output "$STOCK" \
    || die "could not download the stock APK"
fi
printf '%s  %s\n' "$STOCK_SHA256" "$STOCK" | sha256sum --check - >/dev/null \
  || die "stock APK sha256 mismatch"
[[ -s "$BUNDLE" ]] || die "bundle missing at $BUNDLE"
ACTUAL="$(sha256sum "$BUNDLE" | cut -d' ' -f1)"
[[ "$ACTUAL" == "$BUNDLE_SHA256" ]] || die "BUNDLE GATE FAILED: $BUNDLE is $ACTUAL, not the reviewed $BUNDLE_SHA256. A bundle that is not the reviewed one is not published."
# --- the shape: every line must be "key = value", nothing else -------------
# The engine's writer emitted 67 keys as "key=value", 135 blank lines, 9 comment
# lines and 5 orphan lines (a real newline instead of an escaped \n inside a
# multi-line value). None of that may reach a release. The checker is shared
# with the translation side, so both ends agree on one shape.
python3 ci/arabic/check_bundle_format.py "$BUNDLE" \
  || die "BUNDLE FORMAT GATE FAILED: the bundle is not in the one shipped shape (key = value, no blank/comment/orphan/duplicate lines)."

rm -rf "$WORK/apk"; mkdir -p "$WORK/apk"
unzip -q "$STOCK" -d "$WORK/apk"
# Arabic is the base bundle, not a locale bundle: the game picks its bundle
# from the device locale, so an English phone showed English while the Arabic
# bundle sat unused. The Arabic file becomes bundle.properties (the fallback
# for every locale) and the other locale bundles are dropped.
cp "$BUNDLE" "$WORK/apk/assets/bundles/bundle.properties"
cp "$BUNDLE" "$WORK/apk/assets/bundles/bundle_ar.properties"
find "$WORK/apk/assets/bundles" -maxdepth 1 -name 'bundle_*.properties' ! -name 'bundle_ar.properties' -delete
( cd "$WORK/apk" && zip -q -X -r ../unsigned.apk . -x resources.arsc )
# Android 11+ refuses an APK whose resources.arsc is compressed or misaligned.
( cd "$WORK/apk" && zip -q -X -0 ../unsigned.apk resources.arsc )
"$BT/zipalign" -p -f 4 "$WORK/unsigned.apk" "$WORK/aligned.apk"

# --- sign with the fixed key, then gate it --------------------------------
export KS_PASS="$HAND_KEYSTORE_PASS"
"$BT/apksigner" sign --ks "$KS" --ks-key-alias "$ALIAS" \
  --ks-pass env:KS_PASS --key-pass env:KS_PASS \
  --out "$OUT_APK" "$WORK/aligned.apk" \
  || die "apksigner failed"
unset KS_PASS

"$BT/apksigner" verify "$OUT_APK" || die "signature verification failed"

bash ci/check-signing-key.sh "$OUT_APK" || die "SIGNER GATE FAILED: this APK is not signed with the fixed release key. Do not publish it."

unzip -p "$OUT_APK" assets/bundles/bundle_ar.properties > "$WORK/bundle-in-apk.properties" 2>/dev/null || true
if [[ -s "$WORK/bundle-in-apk.properties" ]]; then
  A="$(sha256sum < "$WORK/bundle-in-apk.properties" | cut -d' ' -f1)"
  [[ "$A" == "$BUNDLE_SHA256" ]] || die "the bundle inside the APK is $A, not the reviewed $BUNDLE_SHA256"
fi

echo "::notice::RELEASE-APK $(stat -c %s "$OUT_APK") bytes"
sha256sum "$OUT_APK"
