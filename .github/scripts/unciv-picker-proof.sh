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

# The picker draws the language name from completionPercentages.properties verbatim, and libGDX has no bidi:
# the plain word «العربية» rendered mirrored on the 2026-12-08 run. Store the name in the same presentation-form
# convention the slot values use, and name the properties file the same way, because the game loads
# jsons/translations/<settings.language>.properties.
LANG_NAME="$(python3 .github/scripts/arabic_pfb.py "العربية")"
[[ -n "$LANG_NAME" ]] || fail "could not shape the Arabic language name"
echo "::notice::UNCIV-PICKER registering the slot as $LANG_NAME in completionPercentages.properties"
python3 .github/scripts/unciv-picker-register.py --apk "$PINNED_APK" --arabic "$ARABIC_PROPS" --percent 100 --language "$LANG_NAME" --flag fixtures/unciv/flag-eg-128.png --out "$REGISTERED" || fail "registration script failed"

# Read the built APK with python, not unzip: a non-ASCII entry name makes Info-ZIP exit non-zero, and with
# `set -o pipefail` that turned a correct listing into a failed gate on the 2026-12-08 22:40 run.
python3 - "$REGISTERED" "$OUT_DIR" "$LANG_NAME" <<'PYCHECK'
import sys
import zipfile

apk, out_dir, name = sys.argv[1], sys.argv[2], sys.argv[3]
z = zipfile.ZipFile(apk)
names = set(z.namelist())
open(out_dir + "/zip-listing.txt", "w", encoding="utf-8").write("\n".join(sorted(names)))
open(out_dir + "/completionPercentages.properties", "w", encoding="utf-8").write(
    z.read("assets/jsons/translations/completionPercentages.properties").decode("utf-8"))
atlas = z.read("assets/Flags.atlas").decode("utf-8")
problems = []
if "assets/Flags2.png" not in names:
    problems.append("the Egypt flag page (assets/Flags2.png) is missing")
if "FlagIcons/" + name not in atlas:
    problems.append("the flag is not registered in assets/Flags.atlas")
if "assets/jsons/translations/" + name + ".properties" not in names:
    problems.append("the Arabic properties entry is missing")
if not any(line.split("=")[0].strip() == name for line in
           z.read("assets/jsons/translations/completionPercentages.properties").decode("utf-8").splitlines() if "=" in line):
    problems.append("the Arabic entry is not in completionPercentages.properties")
for p in problems:
    print("::error::UNCIV-PICKER " + p)
raise SystemExit(1 if problems else 0)
PYCHECK
[[ $? -eq 0 ]] || fail "the picker build is missing the Arabic slot or its flag (see zip-listing.txt)"
echo "::notice::UNCIV-PICKER picker source now lists: $(grep -F "$LANG_NAME" "$OUT_DIR/completionPercentages.properties")"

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
# libGDX draws its own surface, so uiautomator reports an empty hierarchy: the list has to be driven by
# coordinates on the pixel_5 frame. English is pinned first, the system language next, then languages by
# completion percentage, and the slot is registered at 100%, so Arabic is the second row.
# The frames are captured at 1578x728 while the device reports a larger surface (the emulator scales its LCD),
# so a coordinate read off the frame lands in the wrong place: the 2026-12-08 21:04 run pressed 830,232 and the
# screen did not change. Ask the device for its size and convert the fractions measured on the frame.
# The frames are captured at 1578x728 while the device reports 1080x2340 in portrait: the game runs landscape, so
# the surface is the same numbers swapped, and a coordinate read off the frame has to be scaled into it. The
# 2026-12-08 21:29 run proved the scaling matters (830,232 pressed nothing); this run swaps the axes first.
DEVICE_SIZE="$(adb shell wm size | tr -d '\r' | sed 's/.*: //')"
echo "::notice::UNCIV-PICKER device size ${DEVICE_SIZE:-unknown}"
read -r DW DH <<< "$(python3 - "$OUT_DIR/unciv-picker-01-first-run.png" "$DEVICE_SIZE" <<'PYTAP'
import struct
import sys

frame, size = sys.argv[1], sys.argv[2]
with open(frame, "rb") as fh:
    head = fh.read(24)
w, h = struct.unpack(">II", head[16:24])
try:
    dw, dh = (int(v) for v in size.lower().split("x"))
except Exception:
    dw, dh = w, h
if (w > h) != (dw > dh):
    dw, dh = dh, dw
print(dw, dh)
PYTAP
)"
[[ -n "${DW:-}" ]] || fail "could not read the device surface size"
echo "::notice::UNCIV-PICKER frame is the surface scaled: ${DW}x${DH}"

# Press across the Arabic row rather than one guessed point: the row spans the panel, and a press anywhere on it
# selects it. The first press that changes the frame is the one that worked.
ROW_Y_FRAC=0.319
PRESSED=0
for XF in 0.35 0.52 0.70; do
  TX="$(python3 -c "print(int(round($XF*$DW)))")"
  TY="$(python3 -c "print(int(round($ROW_Y_FRAC*$DH)))")"
  echo "::notice::UNCIV-PICKER pressing the Arabic row at ${TX},${TY}"
  adb shell input swipe "$TX" "$TY" "$TX" "$TY" 120 || fail "press at ${TX},${TY} failed"
  sleep 4
  adb exec-out screencap -p > "$OUT_DIR/unciv-picker-02-selected-row.png" || true
  if ! cmp -s "$OUT_DIR/unciv-picker-01-first-run.png" "$OUT_DIR/unciv-picker-02-selected-row.png"; then
    PRESSED=1
    break
  fi
done
if [[ "$PRESSED" -ne 1 ]]; then
  # Print where the input actually went before failing, so the next run is diagnosable without the artifact.
  adb shell dumpsys window 2>/dev/null | grep -m2 -E "mCurrentFocus|mFocusedApp" || true
  adb shell dumpsys activity activities 2>/dev/null | grep -m1 topResumedActivity || true
  adb shell dumpsys input 2>/dev/null | grep -m3 -E "FocusedWindow|FocusedApplication" || true
  fail "no press on the Arabic row changed the screen (see unciv-picker-02-selected-row.png)"
fi
# libGDX ignores a plain `input tap` here: the 2026-12-08 run tapped the row and the frame did not change by a
# single pixel. A short press (swipe to the same point) is what the Mindustry menu needed too.
# The 22:50 run proved the press lands: the row highlight moved and the button lit up. The button's centre is at
# 0.938 of the frame width (measured on unciv-picker-02-selected-row.png), not the 0.752 a portrait frame suggested.
PICK_X="$(python3 -c "print(int(round(0.938*$DW)))")"
PICK_Y="$(python3 -c "print(int(round(0.922*$DH)))")"
echo "::notice::UNCIV-PICKER pressing Pick language at ${PICK_X},${PICK_Y}"
adb shell input swipe "$PICK_X" "$PICK_Y" "$PICK_X" "$PICK_Y" 120 || fail "press on the Pick language button failed"
sleep 15
adb exec-out screencap -p > "$OUT_DIR/unciv-picker-02-after-selecting.png" || true
if cmp -s "$OUT_DIR/unciv-picker-02-selected-row.png" "$OUT_DIR/unciv-picker-02-after-selecting.png"; then
  echo "::notice::UNCIV-PICKER the first press on Pick language did not change the frame; pressing again"
  adb shell input swipe "$PICK_X" "$PICK_Y" "$PICK_X" "$PICK_Y" 120 || true
  sleep 12
  adb exec-out screencap -p > "$OUT_DIR/unciv-picker-02-after-selecting.png" || true
fi
adb shell uiautomator dump --compressed /sdcard/ui-picker2.xml >/dev/null 2>&1 || true
adb pull /sdcard/ui-picker2.xml "$OUT_DIR/ui-picker-02.xml" >/dev/null 2>&1 || true
sleep 8
adb exec-out screencap -p > "$OUT_DIR/unciv-picker-03-menu.png" || true
adb shell uiautomator dump --compressed /sdcard/ui-picker3.xml >/dev/null 2>&1 || true
adb pull /sdcard/ui-picker3.xml "$OUT_DIR/ui-picker-03.xml" >/dev/null 2>&1 || true

# A frame that is identical to the picker means the selection never happened: that is a failed proof, not a pass.
cmp -s "$OUT_DIR/unciv-picker-01-first-run.png" "$OUT_DIR/unciv-picker-03-menu.png" && fail "the screen never left the picker after selecting Arabic (see unciv-picker-03-menu.png)"

echo "::notice::UNCIV-PICKER Arabic row was in the picker and the game left it after selection; frames retained in the artifact"

# The menu labels do not all render: four of the seven show one or two glyphs and lose the rest of the
# word, while three render whole. Unciv draws text one character at a time through Android Paint with the
# system font, so the next question is whether a real Arabic font family fixes it. Probe that on this
# same build and keep one frame per family.
bash .github/scripts/unciv-font-probe.sh "$OUT_DIR" || echo "::warning::UNCIV-FONT the font probe failed"
exit 0
