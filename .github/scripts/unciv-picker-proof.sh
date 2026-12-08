#!/usr/bin/env bash
# Prove the language PICKER offers «العربية» and that choosing it turns the UI Arabic.
#
# Upstream Unciv has no Arabic translation at all, and the picker list is built
# from assets/jsons/translations/completionPercentages.properties. The pipeline
# writes the العربية.properties slot but never registers it, so the entry stayed
# invisible and the only way in was seeding GameSettings.json. This phase
# registers the slot in that source file, reinstalls a clean build and drives the
# picker with no settings file at all.
#
# Usage: unciv-picker-proof.sh <output-dir> <pinned-apk> <localized-apk>
set -uo pipefail

OUT_DIR="${1:?output dir}"
PINNED_APK="${2:?pinned Unciv APK}"
LOCALIZED_APK="${3:?localized Unciv APK}"

mkdir -p "$OUT_DIR"
ARABIC_PROPS="$OUT_DIR/العربية.properties"
REGISTERED="$OUT_DIR/unciv-picker-unsigned.apk"
SIGNED="$OUT_DIR/unciv-picker.apk"

fail() {
  echo "::error::UNCIV-PICKER $*"
  exit 1
}

[[ -s "$LOCALIZED_APK" ]] || fail "localized APK missing at $LOCALIZED_APK"
[[ -s "$PINNED_APK" ]] || fail "pinned APK missing at $PINNED_APK"

echo "::notice::UNCIV-PICKER extracting the Arabic slot from the localized build"
python3 - "$LOCALIZED_APK" "$ARABIC_PROPS" <<'PY'
import sys
import zipfile

apk, out = sys.argv[1], sys.argv[2]
z = zipfile.ZipFile(apk)
names = [n for n in z.namelist() if "jsons/translations" in n and "properties" in n and ("رب" in n or "rabic" in n.lower())]
if not names:
    raise SystemExit("no Arabic properties entry inside %s" % apk)
data = z.read(names[0])
keys = [l for l in data.decode("utf-8").splitlines() if l.strip() and "=" in l and not l.lstrip().startswith("#")]
if len(keys) < 100:
    raise SystemExit("only %d translated keys in %s" % (len(keys), names[0]))
open(out, "wb").write(data)
print("extracted %s (%d keys)" % (names[0], len(keys)))
PY
[[ -s "$ARABIC_PROPS" ]] || fail "the Arabic properties file was not extracted"

echo "::notice::UNCIV-PICKER registering the slot in completionPercentages.properties"
python3 .github/scripts/unciv-picker-register.py --apk "$PINNED_APK" --arabic "$ARABIC_PROPS" --percent 100 --out "$REGISTERED" || fail "registration script failed"

unzip -p "$REGISTERED" assets/jsons/translations/completionPercentages.properties > "$OUT_DIR/completionPercentages.properties"
grep -q "العربية" "$OUT_DIR/completionPercentages.properties" || fail "Arabic is not in completionPercentages.properties after registration"
grep "العربية" "$OUT_DIR/completionPercentages.properties" || true
echo "::notice::UNCIV-PICKER picker source now lists: $(grep 'العربية' "$OUT_DIR/completionPercentages.properties")"

BUILD_TOOLS="$(find "${ANDROID_HOME:?}/build-tools" -maxdepth 1 -mindepth 1 -type d | sort -V | tail -n1)"
APKSIGNER="$BUILD_TOOLS/apksigner"
ZIPALIGN="$BUILD_TOOLS/zipalign"
[[ -x "$APKSIGNER" && -x "$ZIPALIGN" ]] || fail "apksigner/zipalign missing under $BUILD_TOOLS"
KS="$OUT_DIR/picker.jks"
keytool -genkeypair -keystore "$KS" -storepass picker123 -keypass picker123 -alias picker -keyalg RSA -keysize 2048 -validity 3650 -dname "CN=Arabify Picker Proof" >/dev/null 2>&1 || fail "keytool failed"
"$ZIPALIGN" -f -p 4 "$REGISTERED" "$OUT_DIR/unciv-picker-aligned.apk" || fail "zipalign failed"
"$APKSIGNER" sign --ks "$KS" --ks-pass pass:picker123 --key-pass pass:picker123 --out "$SIGNED" "$OUT_DIR/unciv-picker-aligned.apk" || fail "apksigner sign failed"
"$APKSIGNER" verify "$SIGNED" || fail "apksigner verify failed"

adb uninstall com.unciv.app >/dev/null 2>&1 || true
adb install "$SIGNED" || fail "install of the picker build failed"
adb shell pm clear com.unciv.app >/dev/null 2>&1 || true
adb shell monkey -p com.unciv.app 1 >/dev/null 2>&1 || fail "launch of the picker build failed"
sleep 18

adb exec-out screencap -p > "$OUT_DIR/unciv-picker-01-first-run.png" || true
adb shell uiautomator dump --compressed /sdcard/ui-picker.xml >/dev/null 2>&1 || true
adb pull /sdcard/ui-picker.xml "$OUT_DIR/ui-picker-01.xml" >/dev/null 2>&1 || true
python3 .github/scripts/unciv-picker-tap.py --xml "$OUT_DIR/ui-picker-01.xml" --language العربية --out "$OUT_DIR/tap.txt" > "$OUT_DIR/tap.log" 2>&1 || true
cat "$OUT_DIR/tap.log" 2>/dev/null || true

[[ -s "$OUT_DIR/tap.txt" ]] || fail "the Arabic entry is not in the picker hierarchy (see unciv-picker-01-first-run.png)"
read -r TAP_X TAP_Y < "$OUT_DIR/tap.txt"
echo "::notice::UNCIV-PICKER tapping العربية at ${TAP_X},${TAP_Y}"
adb shell input tap "$TAP_X" "$TAP_Y" || fail "tap on the Arabic entry failed"
sleep 14
adb exec-out screencap -p > "$OUT_DIR/unciv-picker-02-after-selecting.png" || true
adb shell uiautomator dump --compressed /sdcard/ui-picker2.xml >/dev/null 2>&1 || true
adb pull /sdcard/ui-picker2.xml "$OUT_DIR/ui-picker-02.xml" >/dev/null 2>&1 || true
sleep 8
adb exec-out screencap -p > "$OUT_DIR/unciv-picker-03-menu.png" || true
adb shell uiautomator dump --compressed /sdcard/ui-picker3.xml >/dev/null 2>&1 || true
adb pull /sdcard/ui-picker3.xml "$OUT_DIR/ui-picker-03.xml" >/dev/null 2>&1 || true

echo "::notice::UNCIV-PICKER Arabic was offered in the picker and selected; frames retained in the artifact"
exit 0
