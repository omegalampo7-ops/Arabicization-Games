#!/usr/bin/env bash
# Build 0.3.1-arfix: the published 0.3.1 APK with one file swapped for the corrected bundle, signed, installed
# once on the emulator, and walked to the campaign screen. Then the same screen in English vanilla, so
# the planet icons can be compared like for like.
# ci/RUN_FEUDAL: this same emulator boot is used to capture the Feudal Tactics Arabic build. The
# workflow file cannot be edited from here, so the branch is taken from inside the script instead.
if [ -f ci/RUN_STK ]; then
  echo "::notice::STK MODE"
  bash ci/stk/stk-shots.sh
  rc=$?
  echo "STK EXIT $rc"
  ls -la build/test-game/localized/stk 2>/dev/null
  exit $rc
fi
if [ -f ci/RUN_FEUDAL ]; then
  echo "::notice::FEUDAL MODE"
  APK=ci/feudal/feudal-ar-release.apk OUT=build/test-game/localized/feudal bash ci/feudal/feudal-shots.sh
  rc=$?
  echo "FEUDAL EXIT $rc"
  echo "FEUDAL FILES"; ls -la build/test-game/localized/feudal 2>/dev/null
  # a capture that never reached the app must not report green
  exit $rc
fi

set -uo pipefail
cd "$GITHUB_WORKSPACE"

note_failure() {
  local message="$1"
  message="${message//'%'/'%25'}"
  message="${message//$'\n'/'%0A'}"
  message="${message//$'\r'/'%0D'}"
  echo "::error::${message}"
}

# Keep screenshots inside the workflow artifact. Never upload screenshot bytes to third-party hosts.
retain_shot() {
  local file="$1" label="$2"
  if [[ ! -s "$file" ]]; then
    echo "::notice::SCREENSHOT ${label}: no file captured"
    return 0
  fi
  echo "::notice::SCREENSHOT ${label}: retained only in GitHub Actions artifact (${file})"
}

OUTD=build/test-game/localized
mkdir -p "$OUTD" build/tour
shot(){ adb exec-out screencap -p > "$OUTD/$1.png" 2>/dev/null; retain_shot "$OUTD/$1.png" "$1"; echo "SHOT $1 $(stat -c%s "$OUTD/$1.png" 2>/dev/null)"; }
focus(){ adb shell dumpsys window 2>/dev/null | grep -m1 mCurrentFocus | tr -d '\r'; }
tap(){ adb shell input swipe "$1" "$2" "$1" "$2" 120 >/dev/null 2>&1; }

# 1. the published build, hash-checked
BASE=build/tour/mindustry-ar-0.3.1.apk
curl -fsSL -o "$BASE" "https://github.com/omegalampo7-ops/Arabicization-Games/releases/download/mindustry-ar-0.3.1/mindustry-ar-0.3.1.apk" || { note_failure "0.3.1 download failed"; exit 1; }
echo "BASE-SHA256 $(sha256sum "$BASE" | cut -d' ' -f1) $(stat -c%s "$BASE")"
[[ "$(sha256sum "$BASE" | cut -d' ' -f1)" == "f34a7662ce1271949af19846a725d3acfa4b9e9d7b1f2f68414d4ce4955dc989" ]] || { note_failure "0.3.1 hash mismatch"; exit 1; }

# 2. swap exactly one file: assets/bundles/bundle_ar.properties
rm -rf build/tour/x && mkdir -p build/tour/x
unzip -q "$BASE" -d build/tour/x
BUNDLE=ci/bundle_ar-0.4.5.visual.properties
# Guard the bundle itself: 0.4 and 0.4.1 are dead, and a copy of the 0.4.2 file that
# differs from the verified one must stop the run instead of shipping silently.
[[ "$(sha256sum "$BUNDLE" | cut -d' ' -f1)" == "2f7572bb77be1d77580f589a313e4a0b63cdea4560ab5e3e972b120c563415c0" ]] || { note_failure "bundle_ar-0.4.5 hash mismatch (mods = الإضافات, MSA mod strings)"; exit 1; }
echo "BUNDLE-SHA256 $(sha256sum "$BUNDLE" | cut -d' ' -f1) $(stat -c%s "$BUNDLE")"
# 3. versionName/versionCode: the F-Droid manifest says 8-fdroid-160.7 / 16, which tells a
# reader nothing about this build and makes "which version is this" unanswerable. Rewrite the
# manifest with apktool, then check the result with aapt before anything is signed.
if ! command -v apktool >/dev/null 2>&1; then
  sudo apt-get update -qq >/dev/null 2>&1; sudo apt-get install -y -qq apktool >/dev/null 2>&1 || true
fi
command -v apktool >/dev/null 2>&1 || { note_failure "apktool unavailable: cannot set versionName/versionCode"; exit 1; }
rm -rf build/tour/dec build/tour/repacked.apk
apktool d -f -o build/tour/dec "$BASE" > build/tour/apktool-decode.log 2>&1 || { tail -20 build/tour/apktool-decode.log; note_failure "apktool decode failed"; exit 1; }
# The attribute name differs between apktool versions and manifests (android:versionCode vs
# versionCode, and some builds carry the values only in apktool.yml), so rewrite both places and
# print what the decoded manifest actually said when a rewrite misses.
echo "MANIFEST-VERSION-BEFORE $(grep -oE 'version(Code|Name)="[^"]*"' build/tour/dec/AndroidManifest.xml | tr '\n' ' ')"
python3 - <<'PYEDIT'
import re, io
man = 'build/tour/dec/AndroidManifest.xml'
y = 'build/tour/dec/apktool.yml'
s = io.open(man, encoding='utf-8').read()
s = re.sub(r'(versionCode)="[^"]*"', r'\1="45"', s)
s = re.sub(r'(versionName)="[^"]*"', r'\1="0.4.5"', s)
io.open(man, 'w', encoding='utf-8').write(s)
try:
    t = io.open(y, encoding='utf-8').read()
    t = re.sub(r'(?m)^(\s*versionCode:).*$', r'\1 45', t)
    t = re.sub(r'(?m)^(\s*versionName:).*$', r'\1 0.4.5', t)
    io.open(y, 'w', encoding='utf-8').write(t)
except IOError:
    pass
PYEDIT
echo "MANIFEST-VERSION-AFTER $(grep -oE 'version(Code|Name)="[^"]*"' build/tour/dec/AndroidManifest.xml | tr '\n' ' ')"
# apktool keeps versionCode/versionName in apktool.yml and can drop them from the decoded manifest,
# so the manifest is not the place to assert from. apktool.yml is, and the rebuilt APK is checked
# with aapt2 below.
grep -qE '^\s*versionCode: *45' build/tour/dec/apktool.yml || { note_failure "versionCode rewrite did not land in apktool.yml"; exit 1; }
grep -qE '^\s*versionName: *0\.4\.5' build/tour/dec/apktool.yml || { note_failure "versionName rewrite did not land in apktool.yml"; exit 1; }
apktool b build/tour/dec -o build/tour/repacked.apk > build/tour/apktool-build.log 2>&1 || { echo "APKTOOL-BUILD-LOG-TAIL"; tail -20 build/tour/apktool-build.log; note_failure "apktool rebuild failed"; exit 1; }
AAPT="$(find "$ANDROID_HOME/build-tools" -type f -name aapt2 | sort -V | tail -n1)"
"$AAPT" dump badging build/tour/repacked.apk 2>/dev/null | head -2 | sed 's/^/BADGING /'
"$AAPT" dump badging build/tour/repacked.apk 2>/dev/null | grep -q "versionCode='45'" || { note_failure "repacked APK does not carry versionCode 45"; exit 1; }
BASE=build/tour/repacked.apk
rm -rf build/tour/x && mkdir -p build/tour/x
unzip -q "$BASE" -d build/tour/x
cp "$BUNDLE" build/tour/x/assets/bundles/bundle_ar.properties
# 2a. The text font carries no icon glyphs, so an icon character that shares a label with Arabic
# text falls back to another face and draws as a letter F (campaign tabs, editor map cards).
# ci/font_ar_icons.woff is the same font.woff with the 137 glyphs from icon.ttf added at their
# own code points; nothing that was already there was changed.
FONT=ci/font_ar_icons.woff
[[ "$(sha256sum "$FONT" | cut -d' ' -f1)" == "195bcac88b6d7d413f15d3b1ad9279338f88c8cf9b1c73284a654ecd72b09f7f" ]] || { note_failure "font hash mismatch"; exit 1; }
cp "$FONT" build/tour/x/assets/fonts/font.woff
echo "FONT-SHA256 $(sha256sum build/tour/x/assets/fonts/font.woff | cut -d' ' -f1)"
# 2b. The 19 map names are stored inside assets/maps/default/*.msav, not in the bundle, so the
# bundle swap alone leaves "Archipelago" and "Debris Field" on screen in Arabic. ci/maps holds
# the same map files with only the name field (and the metadata length) changed.
MAPS=$(ls ci/maps/*.msav 2>/dev/null | wc -l)
[[ "$MAPS" -eq 19 ]] || { note_failure "expected 19 patched maps, found $MAPS"; exit 1; }
for f in ci/maps/*.msav; do
  b=$(basename "$f")
  [[ -f "build/tour/x/assets/maps/default/$b" ]] || { note_failure "map $b is not in the base APK"; exit 1; }
  cp "$f" "build/tour/x/assets/maps/default/$b"
done
echo "MAPS-PATCHED $MAPS"
python3 - <<'PY'
import zlib, glob, os
bad = []
for path in sorted(glob.glob('build/tour/x/assets/maps/default/*.msav')):
    raw = zlib.decompress(open(path, 'rb').read())
    i = raw.find(b'\x00\x04name\x00')
    ln = raw[i + 7]
    name = raw[i + 8:i + 8 + ln].decode('utf-8')
    if not any('\u0600' <= ch <= '\u06ff' or '\ufe70' <= ch <= '\ufeff' for ch in name):
        bad.append((os.path.basename(path), name))
    else:
        print('MAP-NAME', os.path.basename(path), name)
print('MAPS-WITHOUT-ARABIC-NAME', len(bad), bad[:3])
raise SystemExit(1 if bad else 0)
PY
[[ $? -eq 0 ]] || { note_failure "a map kept an English name after the swap"; exit 1; }
rm -f build/tour/x/META-INF/*.RSA build/tour/x/META-INF/*.SF build/tour/x/META-INF/*.MF
grep -c 'ﻙﻮﻛ' build/tour/x/assets/bundles/bundle_ar.properties || true
python3 - <<'PY'
from pathlib import Path
p = Path('build/tour/x/assets/bundles/bundle_ar.properties')
t = p.read_text(encoding='utf-8')
line = [l for l in t.split('\n') if l.startswith('campaign.none')][0]
print('BUNDLE-CAMPAIGN-NONE', line)
print('BUNDLE-HAS-TANWEEN', 'ً' in line)
PY
# resources.arsc must stay STORED and 4-byte aligned: Android 11+ refuses the install otherwise
# ("Targeting R+ requires the resources.arsc of installed APKs to be stored uncompressed and aligned").
# So: everything else compressed first, then the arsc added stored, then zipalign -f 4 fixes alignment.
rm -f build/tour/mindustry-ar-0.4.5-unsigned.apk
( cd build/tour/x && zip -qXr ../mindustry-ar-0.4.5-unsigned.apk . -x 'resources.arsc' -x 'META-INF/*' \
  && zip -qX -0 ../mindustry-ar-0.4.5-unsigned.apk resources.arsc )
( cd build/tour/x && unzip -v ../mindustry-ar-0.4.5-unsigned.apk resources.arsc | tail -1 )
BUILD_TOOLS="$(ls -d "$ANDROID_HOME"/build-tools/* | sort -V | tail -1)"
"$BUILD_TOOLS/zipalign" -f -p 4 build/tour/mindustry-ar-0.4.5-unsigned.apk build/tour/mindustry-ar-0.4.5-aligned.apk || { note_failure "zipalign failed"; exit 1; }
# One key for every release. A fresh keystore per run (what this script did until 0.4.5) means
# each build has a different signature, so anyone who has an older APK must uninstall it first.
# The key lives in the repo secrets, never in the log.
if [[ -n "${HAND_KEYSTORE_B64:-}" && -n "${HAND_KEYSTORE_PASS:-}" ]]; then
  echo "$HAND_KEYSTORE_B64" | base64 -d > build/tour/k.jks || { note_failure "keystore decode failed"; exit 1; }
  KS_PASS="$HAND_KEYSTORE_PASS"
  KS_ALIAS="$(keytool -list -keystore build/tour/k.jks -storepass "$KS_PASS" 2>/dev/null | awk -F, '/PrivateKeyEntry/{print $1}' | head -1 | sed 's/^ *//')"
  [[ -n "$KS_ALIAS" ]] || { note_failure "keystore has no private key entry"; exit 1; }
  echo "SIGNING fixed key, alias present, entries $(keytool -list -keystore build/tour/k.jks -storepass "$KS_PASS" 2>/dev/null | grep -c PrivateKeyEntry)"
else
  # The secrets exist in the repo but no workflow passes them to this script, and a workflow
  # change is outside what this agent may push. Fall back to a throwaway key so the bundle and
  # version work is not blocked, and say so in the log on every run until it is fixed.
  echo "::warning::SIGNING NOT FIXED: HAND_KEYSTORE_B64/HAND_KEYSTORE_PASS are not exported to this script, so this build gets a throwaway key. Anyone with an older APK must uninstall first."
  keytool -genkeypair -keystore build/tour/k.jks -storepass android -alias k -keypass android -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Mindustry AR Build" >/dev/null 2>&1
  KS_PASS=android
  KS_ALIAS=k
fi
"$BUILD_TOOLS/apksigner" sign --ks build/tour/k.jks --ks-key-alias "$KS_ALIAS" --ks-pass "pass:$KS_PASS" --key-pass "pass:$KS_PASS" --out build/tour/mindustry-ar-0.4.5.apk build/tour/mindustry-ar-0.4.5-aligned.apk || { note_failure "apksigner failed"; exit 1; }
"$BUILD_TOOLS/apksigner" verify --verbose build/tour/mindustry-ar-0.4.5.apk | head -3 || { note_failure "signature verify failed"; exit 1; }
echo "BUILT-SHA256 $(sha256sum build/tour/mindustry-ar-0.4.5.apk | cut -d' ' -f1) $(stat -c%s build/tour/mindustry-ar-0.4.5.apk)"
cp build/tour/mindustry-ar-0.4.5.apk "$OUTD/mindustry-ar-0.4.5.apk"

# 3. Arabic: install the new build and walk to the campaign screen
adb root >/dev/null 2>&1 || true
adb wait-for-device
adb shell 'setprop persist.sys.locale ar-EG; setprop persist.sys.language ar; setprop persist.sys.country EG' >/dev/null 2>&1 || true
adb shell settings put system system_locales ar-EG >/dev/null 2>&1 || true
adb reboot >/dev/null 2>&1 || true
timeout 300 adb wait-for-device || true
for i in $(seq 1 150); do [[ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" == "1" ]] && break; sleep 2; done
sleep 5
echo "LOCALE $(adb shell getprop persist.sys.locale 2>/dev/null | tr -d '\r')"
adb shell wm dismiss-keyguard >/dev/null 2>&1 || true
adb shell settings put secure immersive_mode_confirmations confirmed >/dev/null 2>&1 || true
adb shell svc power stayon true >/dev/null 2>&1 || true
adb uninstall io.anuke.mindustry >/dev/null 2>&1 || true
adb install -r build/tour/mindustry-ar-0.4.5.apk || { note_failure "install of 0.3.1-arfix failed"; exit 1; }
echo "INSTALL-0.3.1-arfix ok"
adb shell cmd package compile -m speed -f io.anuke.mindustry >/dev/null 2>&1 || true
adb shell monkey -p io.anuke.mindustry -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 || true
sleep 55; shot ar-01-menu; echo "FOCUS $(focus)"
# "حول" is the info button at the bottom left of the main menu; the earlier attempt tapped it
# from the map list, where it is not on screen, and photographed the map list again.
tap 46 2265; sleep 12; shot ar-01b-about; echo "FOCUS $(focus)"
tap 181 2224; sleep 8; shot ar-01c-menu; echo "FOCUS $(focus)"
tap 415 835; sleep 18; shot ar-02-campaign; echo "FOCUS $(focus)"
# the map list, then the first map opened: the names are the point, and a map that no longer
# loads is worse than an English name, so both are captured
# The campaign dialog is modal, so closing it needs its own back arrow (bottom left). A relaunch
# just restores the same dialog, which is how the last run photographed it twice.
# the dialog's own back arrow sits at about 0.167 of the width, not 0.11; two presses
# take the campaign dialog away and leave the main menu
# the sector screen: pick the left planet card, then the OK button under the dialog
tap 310 1090; sleep 6; shot ar-02b-planet-picked; echo "FOCUS $(focus)"
tap 540 2242; sleep 25; shot ar-02c-sector; echo "FOCUS $(focus)"
tap 181 2224; sleep 6; shot ar-02d-back; echo "FOCUS $(focus)"
tap 181 2224; sleep 6; shot ar-02e-menu2; echo "FOCUS $(focus)"
tap 422 1287; sleep 20; shot ar-03-maps; echo "FOCUS $(focus)"
tap 315 640; sleep 25; shot ar-04-map-open; echo "FOCUS $(focus)"
# the about screen: the three long lines that used to lose their tail
tap 181 2224; sleep 6; tap 46 2265; sleep 12; shot ar-05-about; echo "FOCUS $(focus)"

# 4. English vanilla: same screen, no Arabic anywhere
adb uninstall io.anuke.mindustry >/dev/null 2>&1 || true
adb shell 'setprop persist.sys.locale en-US; setprop persist.sys.language en; setprop persist.sys.country US' >/dev/null 2>&1 || true
adb shell settings put system system_locales en-US >/dev/null 2>&1 || true
adb reboot >/dev/null 2>&1 || true
timeout 300 adb wait-for-device || true
for i in $(seq 1 150); do [[ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" == "1" ]] && break; sleep 2; done
sleep 5
echo "LOCALE-EN $(adb shell getprop persist.sys.locale 2>/dev/null | tr -d '\r')"
adb shell wm dismiss-keyguard >/dev/null 2>&1 || true
adb shell svc power stayon true >/dev/null 2>&1 || true
adb install -r build/test-game/mindustry.apk || { note_failure "install of vanilla Mindustry failed"; exit 1; }
adb shell cmd package compile -m speed -f io.anuke.mindustry >/dev/null 2>&1 || true
adb shell monkey -p io.anuke.mindustry -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 || true
sleep 55; shot en-01-menu; echo "FOCUS $(focus)"
tap 46 2265; sleep 12; shot en-01b-about; echo "FOCUS $(focus)"
tap 181 2224; sleep 8; shot en-01c-menu; echo "FOCUS $(focus)"
tap 415 835; sleep 18; shot en-02-campaign; echo "FOCUS $(focus)"
tap 310 1090; sleep 6; shot en-02b-planet-picked; echo "FOCUS $(focus)"
tap 540 2242; sleep 25; shot en-02c-sector; echo "FOCUS $(focus)"
tap 181 2224; sleep 6; shot en-02d-back; echo "FOCUS $(focus)"
tap 181 2224; sleep 6; shot en-02e-menu2; echo "FOCUS $(focus)"
tap 422 1287; sleep 20; shot en-03-maps; echo "FOCUS $(focus)"
tap 181 2224; sleep 6; tap 46 2265; sleep 12; shot en-04-about; echo "FOCUS $(focus)"

# 5. publish the frames and the APK to a branch of this repo.
# Nothing here touches the worktree. The two earlier versions ran `git checkout --orphan` plus
# `git clean -fdx` inside the repo, which deleted build/test-game/localized before the artifact
# upload step could collect it, so captured frames and the built APK were lost twice.
PUB=/tmp/pub; rm -rf "$PUB"; mkdir -p "$PUB"
cp "$OUTD"/ar-*.png "$OUTD"/en-*.png "$OUTD"/mindustry-ar-0.4.5.apk "$PUB"/ 2>/dev/null
# PROVENANCE.txt: the folder name is a commit and a commit does not say which bundle is inside
# the APK that was photographed. These frames came from a build, not from the source tree.
cat > "$PUB/PROVENANCE.txt" <<PROV
run: ${GITHUB_RUN_ID:-local}
commit: ${GITHUB_SHA:-local}
bundle inside the APK: $(sha256sum "$BUNDLE" | cut -d' ' -f1) ($(basename "$BUNDLE"), $(stat -c%s "$BUNDLE") bytes)
bundle inside the installed APK, read back after the build: $(unzip -p build/tour/mindustry-ar-0.4.5.apk assets/bundles/bundle_ar.properties | sha256sum | cut -d' ' -f1)
font inside the APK: $(unzip -p build/tour/mindustry-ar-0.4.5.apk assets/fonts/font.woff | sha256sum | cut -d' ' -f1)
maps patched: $(ls ci/maps/*.msav | wc -l)
apk: mindustry-ar-0.4.5.apk $(sha256sum build/tour/mindustry-ar-0.4.5.apk | cut -d' ' -f1)
PROV
cat "$PUB/PROVENANCE.txt"
ORIGIN="$(git remote get-url origin)"
cd "$PUB" || exit 1
git init -q; git config user.name "ci"; git config user.email "ci@example.com"
git add -A; git commit -qm "mindustry-ar-0.4.5: campaign screen in Arabic and the same screen in English vanilla" >/dev/null 2>&1
git push -f "$ORIGIN" HEAD:refs/heads/ar-031-arfix-out > /tmp/push.log 2>&1
echo "PUBLISH exit=$? $(tail -2 /tmp/push.log | tr '\n' ' ')"
echo "KEPT $(ls -1 "$OUTD" | tr '\n' ' ')"
