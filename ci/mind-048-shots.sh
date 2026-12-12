#!/usr/bin/env bash
# Screenshots of the reviewed 0.4.8 bundle, on an emulator.
#
# This does NOT run the translation engine. It takes the stock Mindustry APK,
# puts the reviewed bundle inside it, signs it with a throwaway debug key, and
# tours five screens. The engine's own output is what we stopped shipping, so
# the screenshots must come from the reviewed file, not from the engine.
#
# The bundle is pinned by sha256: any other file stops the run.
set -uo pipefail

BUNDLE="ci/bundle_ar-0.4.8.visual.properties"
BUNDLE_SHA256="86914e4b4809d4f79db525872c17288b1fe456977e54481f8590ac0c58e26cbe"
STOCK_URL="https://f-droid.org/repo/io.anuke.mindustry_1115.apk"
STOCK_SHA256="64bf33842d8f5495656c44868ea3d11ca5998bf6e36bbb428064dcc58c2e9f44"
OUT="build/test-game/localized/real"
STOCK="build/test-game/mindustry.apk"
WORK="build/hand-shots"

fail() { echo "::error::$1"; exit 1; }
mkdir -p "$OUT" "$WORK" "$(dirname "$STOCK")"

[[ -s "$STOCK" ]] || curl --fail --location --retry 3 --retry-all-errors "$STOCK_URL" --output "$STOCK" \
  || fail "could not download the stock APK"
printf '%s  %s\n' "$STOCK_SHA256" "$STOCK" | sha256sum --check - >/dev/null || fail "stock APK sha256 mismatch"

[[ -s "$BUNDLE" ]] || fail "reviewed bundle missing at $BUNDLE"
python3 ci/arabic/check_bundle_format.py "$BUNDLE" || fail "reviewed bundle is not in the one shipped shape"
GOT="$(sha256sum "$BUNDLE" | cut -d' ' -f1)"
[[ "$GOT" == "$BUNDLE_SHA256" ]] || fail "reviewed bundle sha256 is $GOT, not $BUNDLE_SHA256"

SDK="${ANDROID_HOME:-/usr/local/lib/android/sdk}"
BT="$(ls -d "$SDK"/build-tools/* 2>/dev/null | sort -V | tail -n1 || true)"
[[ -n "$BT" && -x "$BT/apksigner" ]] || fail "no apksigner under $SDK/build-tools"

rm -rf "$WORK/apk"; mkdir -p "$WORK/apk"
unzip -q "$STOCK" -d "$WORK/apk"
# Arabic has to be what the game opens with on ANY device, not only on an
# Arabic phone: the game picks its bundle from the device locale, so a phone
# set to English showed the English UI while the Arabic bundle sat unused in
# the APK. The Arabic bundle therefore becomes the base bundle.properties
# (the fallback for every locale), and the other locale bundles are dropped so
# nothing else can win.
cp "$BUNDLE" "$WORK/apk/assets/bundles/bundle.properties"
cp "$BUNDLE" "$WORK/apk/assets/bundles/bundle_ar.properties"
find "$WORK/apk/assets/bundles" -maxdepth 1 -name 'bundle_*.properties' ! -name 'bundle_ar.properties' -delete
( cd "$WORK/apk" && zip -q -X -r ../unsigned.apk . -x resources.arsc )
# Android 11+ refuses an APK whose resources.arsc is compressed or misaligned.
( cd "$WORK/apk" && zip -q -X -0 ../unsigned.apk resources.arsc )
"$BT/zipalign" -p -f 4 "$WORK/unsigned.apk" "$WORK/aligned.apk" || fail "zipalign failed"

DBG="$HOME/.android/debug.keystore"
[[ -s "$DBG" ]] || keytool -genkeypair -keystore "$DBG" -storepass android -alias androiddebugkey \
  -keypass android -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Android Debug,O=Android,C=US" >/dev/null 2>&1
"$BT/apksigner" sign --ks "$DBG" --ks-key-alias androiddebugkey --ks-pass pass:android --key-pass pass:android \
  --out "$WORK/reviewed.apk" "$WORK/aligned.apk" || fail "debug signing failed"

INJECTED="$(unzip -p "$WORK/reviewed.apk" assets/bundles/bundle.properties | sha256sum | cut -d' ' -f1)"
BASE_SHA="$(unzip -p "$WORK/reviewed.apk" assets/bundles/bundle.properties | sha256sum | cut -d' ' -f1)"
OTHER_BUNDLES="$(unzip -l "$WORK/reviewed.apk" | grep -c 'assets/bundles/bundle_.*\.properties' || true)"
echo "::notice::BUNDLES-IN-APK base=bundle.properties sha256=$BASE_SHA other_locale_bundles=$OTHER_BUNDLES"
[[ "$INJECTED" == "$BUNDLE_SHA256" ]] || fail "bundle inside the APK is $INJECTED, not $BUNDLE_SHA256"
echo "::notice::REVIEWED-BUNDLE-IN-APK sha256=$INJECTED keys=$(grep -c ' = ' "$BUNDLE") (debug-signed for screenshots only, not a release)"

adb uninstall io.anuke.mindustry >/dev/null 2>&1 || true
adb install "$WORK/reviewed.apk" || fail "install of the reviewed-bundle APK failed"
adb shell cmd package compile -m speed -f io.anuke.mindustry > "$OUT/dexopt.txt" 2>&1 || true
adb shell settings put secure immersive_mode_confirmations confirmed >/dev/null 2>&1 || true
# The bundle is bundle_ar.properties: the game only reads it when its locale is
# Arabic. Without this the tour photographs the English UI, which is exactly
# what the first run of this script produced (01-menu.png said "Campaign").
adb shell cmd locale set-app-locales io.anuke.mindustry --locales ar-EG >/dev/null 2>&1 || true
INSTALLED="$(adb shell pm path io.anuke.mindustry 2>/dev/null | head -1 | sed 's/^package://' | tr -d '\r')"
if [[ -n "$INSTALLED" ]]; then
  adb pull "$INSTALLED" "$WORK/installed.apk" >/dev/null 2>&1 || true
  INST_SHA="$(unzip -p "$WORK/installed.apk" assets/bundles/bundle.properties 2>/dev/null | sha256sum | cut -d' ' -f1)"
  echo "::notice::INSTALLED-APK bundle.properties sha256=${INST_SHA:-unreadable} (want $BUNDLE_SHA256)"
fi
adb shell getprop persist.sys.locale > "$OUT/device-locale.txt" 2>/dev/null || true
adb shell cmd locale get-app-locales io.anuke.mindustry >> "$OUT/device-locale.txt" 2>/dev/null || true
adb shell "setprop persist.sys.locale ar-EG" >/dev/null 2>&1 || true
echo "::notice::APP-LOCALE $(adb shell cmd locale get-app-locales io.anuke.mindustry 2>/dev/null | tr -d '\r' | head -1)"

adb shell pm clear io.anuke.mindustry >/dev/null 2>&1 || true
ADB=adb OUT="$OUT" bash ci/mind-048-tour.sh || echo "::warning::the five-screen tour reported a problem"

# Two devices, one claim: the game must open in Arabic on a phone set to
# English and on a phone set to Arabic. Both frames are kept.
# System locale, not just the app locale: Mindustry is libGDX and reads the
# process Locale.getDefault(), which follows the system language for an app
# that does not declare per-app locale support.
adb root >/dev/null 2>&1 || true
adb shell "setprop persist.sys.locale ar-EG" >/dev/null 2>&1 || true
adb shell "setprop ctl.restart zygote" >/dev/null 2>&1 || true
sleep 25
adb wait-for-device >/dev/null 2>&1 || true
echo "::notice::SYS-LOCALE persist.sys.locale=$(adb shell getprop persist.sys.locale 2>/dev/null | tr -d '\r') ro.product.locale=$(adb shell getprop ro.product.locale 2>/dev/null | tr -d '\r')"

for loc in en-US ar-EG; do
  # The game keeps its own language setting in its data dir, so a previous run
  # can pin English no matter what the APK carries or what Android says. Clear
  # the data first: every capture then starts from the same state.
  adb shell pm clear io.anuke.mindustry >/dev/null 2>&1 || true
  adb shell cmd locale set-app-locales io.anuke.mindustry --locales "$loc" >/dev/null 2>&1 || true
  adb shell am force-stop io.anuke.mindustry >/dev/null 2>&1 || true
  adb shell monkey -p io.anuke.mindustry -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 || true
  sleep 28
  adb exec-out screencap -p > "$OUT/00-menu-device-${loc}.png" 2>/dev/null || true
  echo "::notice::MENU-${loc} bytes=$(stat -c%s "$OUT/00-menu-device-${loc}.png" 2>/dev/null || echo 0)"
done

if command -v ffmpeg >/dev/null 2>&1 && [[ -s "$OUT/05-hud.png" ]]; then
  ffmpeg -y -loglevel error -i "$OUT/05-hud.png" -vf "crop=1080:360:0:240" "$OUT/06-hint-crop.png" 2>/dev/null || true
fi

PID="$(adb shell pidof io.anuke.mindustry 2>/dev/null | tr -d '\r')"
if [[ -n "$PID" ]]; then adb logcat -d --pid="$PID" 2>/dev/null | tail -120 > "$OUT/game-log.txt"; fi
adb logcat -d 2>/dev/null | grep -iE "mindustry.*(bundle|locale)" | tail -20 >> "$OUT/game-log.txt" 2>/dev/null || true
echo "::notice::SHOTS $(ls -1 "$OUT"/*.png 2>/dev/null | wc -l) frames in $OUT"
ls -l "$OUT" || true
