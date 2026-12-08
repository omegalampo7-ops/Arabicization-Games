#!/usr/bin/env bash
# Probe whether the half-drawn Arabic menu labels are a font problem.
#
# The 2026-12-09 00:08 run left the game on its main menu after picking العربية, and four of the
# seven labels render as one or two glyphs with the rest of the word missing («Multiplayer»,
# «Map editor», «Load game», «Start new game»), while «لعبة سريعة», «إضافات» and «خيارات» render
# whole. Unciv draws text one character at a time through Android's Paint with the system font, so
# the suspects are (a) the default typeface has no Arabic and the fallback chain resolves the
# Presentation-Forms-B code points inconsistently, or (b) the per-character pixmap is sized from
# measureText and clips the ink.
#
# This phase relaunches the game with several font families from the device, screenshots the menu
# each time, and records what /system/fonts offers, so the next fix is chosen from evidence.
#
# Usage: unciv-font-probe.sh <output-dir>
set -uo pipefail

OUT_DIR="${1:?output dir}"
PKG=com.unciv.app
SETTINGS="/data/data/$PKG/files/GameSettings.json"
mkdir -p "$OUT_DIR"

note() { echo "::notice::UNCIV-FONT $*"; }
warn() { echo "::warning::UNCIV-FONT $*"; }

AS_ROOT=0
if adb root >/dev/null 2>&1; then
  sleep 2
  adb wait-for-device || true
  if adb shell id 2>/dev/null | grep -q "uid=0"; then
    AS_ROOT=1
  fi
fi
note "adb root available: ${AS_ROOT}"

adb shell "ls /system/fonts" > "$OUT_DIR/device-fonts.txt" 2>&1 || warn "could not list /system/fonts"
ARABIC_FONTS="$(grep -icE 'arab|naskh' "$OUT_DIR/device-fonts.txt" || true)"
note "system fonts mentioning arab/naskh: ${ARABIC_FONTS}"
grep -iE 'arab|naskh' "$OUT_DIR/device-fonts.txt" | head -20 | while read -r f; do note "device font: $f"; done

read_settings() {
  if [[ "$AS_ROOT" -eq 1 ]]; then
    adb shell "cat $SETTINGS" 2>/dev/null
  else
    adb shell "run-as $PKG cat files/GameSettings.json" 2>/dev/null
  fi
}

write_settings() {
  local src="$1"
  adb push "$src" /data/local/tmp/GameSettings.json >/dev/null 2>&1 || return 1
  if [[ "$AS_ROOT" -eq 1 ]]; then
    local uid gid
    uid="$(adb shell stat -c %u "/data/data/$PKG" 2>/dev/null | tr -d '\r')"
    gid="$(adb shell stat -c %g "/data/data/$PKG" 2>/dev/null | tr -d '\r')"
    adb shell "mkdir -p /data/data/$PKG/files && cp /data/local/tmp/GameSettings.json $SETTINGS && chown ${uid:-$(id -u)}:${gid:-$(id -g)} $SETTINGS && chmod 600 $SETTINGS" >/dev/null 2>&1 || return 1
  else
    adb shell "run-as $PKG sh -c 'mkdir -p files && cp /data/local/tmp/GameSettings.json files/GameSettings.json'" >/dev/null 2>&1 || return 1
  fi
  return 0
}

relaunch_and_shot() {
  local out="$1"
  adb shell "am force-stop $PKG" >/dev/null 2>&1 || true
  sleep 2
  adb shell "monkey -p $PKG -c android.intent.category.LAUNCHER 1" >/dev/null 2>&1 || warn "monkey launch failed for $out"
  sleep 18
  adb exec-out screencap -p > "$OUT_DIR/$out" || warn "screencap failed for $out"
  note "captured $out"
}

read_settings > "$OUT_DIR/settings-before.json" 2>/dev/null || true
if [[ -s "$OUT_DIR/settings-before.json" ]] && grep -q "language" "$OUT_DIR/settings-before.json"; then
  note "settings before probe: $(tr -d '\n' < "$OUT_DIR/settings-before.json" | head -c 300)"
else
  warn "no GameSettings.json on device before the probe"
fi

# Families to try. The empty name is the current default, kept as the baseline in the same run so
# the comparison is not across builds.
FAMILIES="__default__ NotoNaskhArabic NotoSansArabic DroidNaskh-Regular"
for FAM in $FAMILIES; do
  python3 - "$OUT_DIR/settings-before.json" "$OUT_DIR/settings-$FAM.json" "$FAM" <<'PY' || { warn "could not build settings for $FAM"; continue; }
import json, sys
src, dst, fam = sys.argv[1], sys.argv[2], sys.argv[3]
try:
    data = json.load(open(src, encoding="utf-8"))
except Exception:
    data = {"language": "العربية"}
if fam == "__default__":
    data["fontFamilyData"] = {"localName": "Default Font", "invariantName": ""}
else:
    data["fontFamilyData"] = {"localName": fam, "invariantName": fam}
json.dump(data, open(dst, "w", encoding="utf-8"), ensure_ascii=False)
print("wrote", dst, "->", data.get("fontFamilyData"), "language:", data.get("language"))
PY
  if write_settings "$OUT_DIR/settings-$FAM.json"; then
    note "relaunching with font family: $FAM"
    relaunch_and_shot "menu-font-$FAM.png"
  else
    warn "could not write settings for $FAM"
  fi
done

# Leave the device as found: restore the settings the picker wrote.
if [[ -s "$OUT_DIR/settings-before.json" ]]; then
  write_settings "$OUT_DIR/settings-before.json" && note "restored the picker settings"
fi

if [[ "$AS_ROOT" -eq 1 ]]; then
  adb unroot >/dev/null 2>&1 || true
  sleep 2
  adb wait-for-device || true
fi
exit 0
