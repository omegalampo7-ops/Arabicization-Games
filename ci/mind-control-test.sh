#!/usr/bin/env bash
# Control: the stock APK repacked unchanged.: does the game read assets/bundles/bundle.properties
# at all? The Arabic bundle is injected unchanged except one key whose value is
# replaced by plain ASCII (play = ZZZTEST). If the first menu button reads
# ZZZTEST the file is read and the problem is the Arabic text; if it still reads
# "Campaign" the file is not read at all.
set -uo pipefail
BUNDLE="ci/bundle_ar-0.4.8.visual.properties"
STOCK_URL="https://f-droid.org/repo/io.anuke.mindustry_1115.apk"
STOCK_SHA256="64bf33842d8f5495656c44868ea3d11ca5998bf6e36bbb428dcc58c2e9f44"
STOCK="build/test-game/mindustry.apk"
WORK="build/zzz"
OUT="build/test-game/localized/real"
fail() { echo "::error::$1"; exit 1; }
mkdir -p "$WORK" "$OUT" "$(dirname "$STOCK")"

[[ -s "$STOCK" ]] || curl --fail --location --retry 3 "$STOCK_URL" --output "$STOCK" || fail "download failed"
printf '%s  %s\n' 64bf33842d8f5495656c44868ea3d11ca5998bf6e36bbb428064dcc58c2e9f44 "$STOCK" | sha256sum --check - >/dev/null || fail "stock sha mismatch"
[[ -s "$BUNDLE" ]] || fail "bundle missing"


SDK="${ANDROID_HOME:-/usr/local/lib/android/sdk}"
BT="$(ls -d "$SDK"/build-tools/* 2>/dev/null | sort -V | tail -n1 || true)"
rm -rf "$WORK/apk"; mkdir -p "$WORK/apk"
unzip -q "$STOCK" -d "$WORK/apk"
# Nothing is changed: this only unpacks and repacks the stock APK. If the menu
# labels are blank here too, repackaging is what breaks the bundle, not the
# Arabic content.
( cd "$WORK/apk" && zip -q -X -r ../unsigned.apk . -x resources.arsc )
( cd "$WORK/apk" && zip -q -X -0 ../unsigned.apk resources.arsc )
"$BT/zipalign" -p -f 4 "$WORK/unsigned.apk" "$WORK/aligned.apk" || fail "zipalign failed"
DBG="$HOME/.android/debug.keystore"
[[ -s "$DBG" ]] || keytool -genkeypair -keystore "$DBG" -storepass android -alias androiddebugkey -keypass android -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Android Debug,O=Android,C=US" >/dev/null 2>&1
"$BT/apksigner" sign --ks "$DBG" --ks-key-alias androiddebugkey --ks-pass pass:android --key-pass pass:android --out "$WORK/control.apk" "$WORK/aligned.apk" || fail "sign failed"
echo "::notice::CONTROL-BUNDLE entries=$(unzip -l "$WORK/control.apk" | grep -c 'assets/bundles/bundle.properties$') play_line=$(unzip -p "$WORK/control.apk" assets/bundles/bundle.properties | grep -c '^play = ZZZTEST$')"

adb uninstall io.anuke.mindustry >/dev/null 2>&1 || true
adb install "$WORK/control.apk" || fail "install failed"
adb shell pm clear io.anuke.mindustry >/dev/null 2>&1 || true
adb shell monkey -p io.anuke.mindustry -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 || true
sleep 40
adb exec-out screencap -p > "$OUT/control-menu.png" 2>/dev/null || true
echo "::notice::CONTROL-SHOT bytes=$(stat -c%s "$OUT/control-menu.png" 2>/dev/null || echo 0)"
