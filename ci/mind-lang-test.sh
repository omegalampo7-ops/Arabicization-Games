#!/usr/bin/env bash
# The in-game language setting is what selects the bundle. This builds the APK
# the way 0.4.5 was built (English base + bundle_ar Arabic), then sets the game's
# own language to Arabic through the UI and photographs the menu after a restart.
set -uo pipefail
BUNDLE="ci/bundle_ar-0.4.8.visual.properties"
STOCK_URL="https://f-droid.org/repo/io.anuke.mindustry_1115.apk"
STOCK_SHA="64bf33842d8f5495656c44868ea3d11ca5998bf6e36bbb428064dcc58c2e9f44"
STOCK="build/test-game/mindustry.apk"; WORK="build/lang"; OUT="build/test-game/localized/real"
fail(){ echo "::error::$1"; exit 1; }
mkdir -p "$WORK" "$OUT" "$(dirname "$STOCK")"
[[ -s "$STOCK" ]] || curl --fail -L --retry 3 "$STOCK_URL" --output "$STOCK" || fail "download failed"
printf '%s  %s\n' "$STOCK_SHA" "$STOCK" | sha256sum --check - >/dev/null || fail "stock sha mismatch"
[[ -s "$BUNDLE" ]] || fail "bundle missing"
SDK="${ANDROID_HOME:-/usr/local/lib/android/sdk}"; BT="$(ls -d "$SDK"/build-tools/* | sort -V | tail -n1)"
rm -rf "$WORK/apk"; mkdir -p "$WORK/apk"; unzip -q "$STOCK" -d "$WORK/apk"
cp "$BUNDLE" "$WORK/apk/assets/bundles/bundle_ar.properties"
( cd "$WORK/apk" && zip -q -X -r ../u.apk . -x resources.arsc && zip -q -X -0 ../u.apk resources.arsc )
"$BT/zipalign" -p -f 4 "$WORK/u.apk" "$WORK/a.apk" || fail zipalign
DBG="$HOME/.android/debug.keystore"
[[ -s "$DBG" ]] || keytool -genkeypair -keystore "$DBG" -storepass android -alias androiddebugkey -keypass android -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Android Debug,O=Android,C=US" >/dev/null 2>&1
"$BT/apksigner" sign --ks "$DBG" --ks-key-alias androiddebugkey --ks-pass pass:android --key-pass pass:android --out "$WORK/g.apk" "$WORK/a.apk" || fail sign
adb uninstall io.anuke.mindustry >/dev/null 2>&1 || true
adb install "$WORK/g.apk" || fail install
adb shell pm clear io.anuke.mindustry >/dev/null 2>&1 || true
dump(){ adb shell uiautomator dump /sdcard/w.xml >/dev/null 2>&1; adb shell cat /sdcard/w.xml 2>/dev/null; }
fg(){ adb shell dumpsys window 2>/dev/null | grep -m1 -E 'mCurrentFocus|mFocusedApp' | tr -d '\r'; }
launch(){
  adb shell monkey -p io.anuke.mindustry -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
  sleep 30
  local f; f="$(fg)"
  echo "::notice::FOREGROUND-AFTER-LAUNCH $f"
  case "$f" in
    *io.anuke.mindustry*) return 0;;
  esac
  # The game left the foreground. Record why before touching anything.
  adb logcat -d -b crash 2>/dev/null | tail -20 > "$OUT/crash-after-launch.txt" || true
  adb logcat -d 2>/dev/null | grep -iE 'mindustry|FATAL|AndroidRuntime' | tail -40 >> "$OUT/crash-after-launch.txt" || true
  adb shell monkey -p io.anuke.mindustry -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
  sleep 35
  echo "::notice::FOREGROUND-AFTER-RETRY $(fg)"
}
launch
dump > "$OUT/lang-00-menu.xml"
adb exec-out screencap -p > "$OUT/lang-00-menu.png" 2>/dev/null || true
# Settings
adb shell input tap 670 1346; sleep 8
dump > "$OUT/lang-01-settings.xml"
# Language row
adb shell input tap 589 1264; sleep 8
dump > "$OUT/lang-02-list.xml"
adb exec-out screencap -p > "$OUT/lang-02-list.png" 2>/dev/null || true
echo "::notice::LANG-LIST arabic_nodes=$(grep -o 'text="[^"]*"' "$OUT/lang-02-list.xml" | grep -c 'العربية\|Arabic')"
grep -o 'text="[^"]*"' "$OUT/lang-02-list.xml" | sort -u | head -40
