#!/usr/bin/env bash
# Photograph the hand-built Mindustry Arabic build on an Android emulator.
#
# Run by hand wherever an emulator lives (a workstation or a CI runner), never
# from a workflow file in this repository: the bundle and the counting tool are
# ordinary files under ci/, and the screenshots go to the ci-screenshots branch
# with a plain git push.
#
# It builds the APK itself from the bundle committed in the repo and signs it
# with a throwaway key generated in a temp dir. That signature is for the photo
# only: the published file is signed separately with the release key.
#
#   ANDROID_HOME=/path/to/sdk bash ci/photo-hand-build.sh
#
# Output: build/test-game/localized/*.png plus built-apk-sha256.txt
set -uo pipefail
cd "$(dirname "$0")/.."   # repository root, wherever this is run from

BT="$(ls -d "${ANDROID_HOME:-/usr/local/lib/android/sdk}"/build-tools/* | sort -V | tail -n1)"
STOCK="build/test-game/mindustry.apk"
BUNDLE="ci/bundle_ar-0.3.visual.properties"
OUT="build/test-game/localized"
WORK="build/hand-build"

note_failure() {
  local message="$1"
  message="${message//'%'/'%25'}"; message="${message//$'\n'/'%0A'}"; message="${message//$'\r'/'%0D'}"
  echo "::error::${message}"
}

retain_shot() {
  local file="$1" label="$2"
  if [[ ! -s "$file" ]]; then echo "::notice::SCREENSHOT ${label}: no file captured"; return 0; fi
  echo "shot ${label}: ${file}"
}

shot() { adb exec-out screencap -p > "$OUT/$1.png" 2>/dev/null || true; }

same_frame() {  # 1 when the two shots are byte-identical (a missed tap, not a new screen)
  [[ -s "$1" && -s "$2" ]] || return 1
  [[ "$(sha256sum <"$1" | cut -d' ' -f1)" == "$(sha256sum <"$2" | cut -d' ' -f1)" ]]
}

mkdir -p "$OUT" "$WORK"

if [[ ! -s "$STOCK" ]]; then
  echo "downloading the pinned stock APK"
  curl --fail --location --retry 3 --retry-all-errors "https://f-droid.org/repo/io.anuke.mindustry_1115.apk" --output "$STOCK" \
    || { note_failure "could not download the stock APK"; exit 1; }
  printf '%s  %s\n' '64bf33842d8f5495656c44868ea3d11ca5998bf6e36bbb428064dcc58c2e9f44' "$STOCK" | sha256sum --check - \
    || { note_failure "stock APK sha256 mismatch"; exit 1; }
fi
[[ -s "$BUNDLE" ]] || { note_failure "bundle missing at $BUNDLE"; exit 1; }
echo "::notice::bundle sha256 $(sha256sum "$BUNDLE" | cut -d' ' -f1)"

# --- build: stock APK + our bundle, then align and sign with a CI-only key ---
rm -rf "$WORK/apk"; mkdir -p "$WORK/apk"
unzip -q "$STOCK" -d "$WORK/apk" || { note_failure "unzip of stock APK failed"; exit 1; }
cp "$BUNDLE" "$WORK/apk/assets/bundles/bundle_ar.properties"
(cd "$WORK/apk" && zip -q -X -r ../unsigned.apk .) || { note_failure "repack failed"; exit 1; }
"$BT/zipalign" -p -f 4 "$WORK/unsigned.apk" "$WORK/aligned.apk" || { note_failure "zipalign failed"; exit 1; }
keytool -genkeypair -keystore "$WORK/ci.jks" -storepass handphotoci -keypass handphotoci \
  -alias handphoto -keyalg RSA -keysize 2048 -validity 2 -dname "CN=hand-photo-ci" >/dev/null 2>&1 \
  || { note_failure "keytool failed"; exit 1; }
"$BT/apksigner" sign --ks "$WORK/ci.jks" --ks-pass pass:handphotoci --key-pass pass:handphotoci \
  --out "$WORK/hand-photo.apk" "$WORK/aligned.apk" || { note_failure "apksigner failed"; exit 1; }
"$BT/apksigner" verify "$WORK/hand-photo.apk" || { note_failure "signature verification failed"; exit 1; }
APK_SHA="$(sha256sum "$WORK/hand-photo.apk" | cut -d' ' -f1)"
echo "::notice::built APK sha256 ${APK_SHA}"
echo "$APK_SHA" > "$OUT/built-apk-sha256.txt"
unzip -p "$WORK/hand-photo.apk" assets/bundles/bundle_ar.properties > "$WORK/bundle-in-apk.properties" 2>/dev/null
BUNDLE_IN_APK="$(sha256sum "$WORK/bundle-in-apk.properties" | cut -d' ' -f1)"
echo "::notice::bundle inside APK sha256 ${BUNDLE_IN_APK}"
if [[ "$BUNDLE_IN_APK" != "$(sha256sum "$BUNDLE" | cut -d' ' -f1)" ]]; then
  note_failure "bundle inside the built APK does not match the committed bundle"
  exit 1
fi

# --- install and photograph ---
adb get-state >/dev/null || { note_failure "no adb device"; exit 1; }
adb install -r "$WORK/hand-photo.apk" || adb install "$WORK/hand-photo.apk" || { note_failure "install failed"; exit 1; }
adb shell am force-stop io.anuke.mindustry >/dev/null 2>&1 || true
adb shell am start -W -n io.anuke.mindustry/mindustry.android.AndroidLauncher >/dev/null 2>&1 || true
sleep 45
shot 01-menu
retain_shot "$OUT/01-menu.png" "main menu"

# settings: the gear sits top-right on the menu; the tap is verified by the frame
# changing, never assumed.
adb shell input tap 1855 90 >/dev/null 2>&1 || true
sleep 6
shot 02-settings
retain_shot "$OUT/02-settings.png" "settings"
if same_frame "$OUT/01-menu.png" "$OUT/02-settings.png"; then
  note_failure "settings frame identical to the menu frame: the tap missed, this is not evidence"
fi
adb shell input swipe 960 800 960 300 300 >/dev/null 2>&1 || true
sleep 3
shot 03-settings-scrolled
retain_shot "$OUT/03-settings-scrolled.png" "settings scrolled"
if same_frame "$OUT/02-settings.png" "$OUT/03-settings-scrolled.png"; then
  note_failure "scrolled settings frame identical to the previous one: the swipe missed"
fi

adb shell dumpsys activity activities 2>/dev/null | grep -m1 -i 'mResumedActivity' || true
echo "::notice::frames captured: $(ls -1 "$OUT"/*.png 2>/dev/null | wc -l)"
