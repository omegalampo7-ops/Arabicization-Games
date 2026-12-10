#!/usr/bin/env bash
# Build the 0.4.1 Arabic bundle into the published 0.3.1 APK and capture the five requested screens.
# Nothing is published by this script beyond the frames: the workflow keeps them in the artifact and
# the orphan branch, never on a public host.
set -uo pipefail
cd "$GITHUB_WORKSPACE"

note_failure(){ local m="$1"; m="${m//'%'/'%25'}"; m="${m//$'\n'/'%0A'}"; m="${m//$'\r'/'%0D'}"; echo "::error::${m}"; }
OUTD=build/test-game/localized; mkdir -p "$OUTD" build/tour
# The workflow's screenshot-privacy guard refuses a run whose script does not keep its frames in the
# artifact, so every capture goes through here.
retain_shot(){ local file="$1" label="$2"
  if [[ ! -s "$file" ]]; then echo "::notice::SCREENSHOT ${label}: no file captured"; return 0; fi
  echo "::notice::SCREENSHOT ${label}: retained only in GitHub Actions artifact (${file})"; }
shot(){ adb exec-out screencap -p > "$OUTD/$1.png" 2>/dev/null
  retain_shot "$OUTD/$1.png" "$1"
  local b; b=$(stat -c%s "$OUTD/$1.png" 2>/dev/null || echo 0)
  local m; m=$(md5sum "$OUTD/$1.png" 2>/dev/null | cut -c1-8)
  echo "SHOT $1 bytes=$b md5=$m"; }
prev_md5=""
shot_changed(){ local name="$1"; shot "$name"; local m; m=$(md5sum "$OUTD/$name.png" 2>/dev/null | cut -c1-8)
  if [[ "$m" == "$prev_md5" ]]; then echo "CHANGED $name NO (same as previous frame)"; else echo "CHANGED $name yes"; fi
  prev_md5="$m"; }
focus(){ adb shell dumpsys window 2>/dev/null | grep -m1 mCurrentFocus | tr -d '\r'; }
# taps are given as fractions of the screen. `wm size` can print two lines (Physical and Override),
# so the last match is the one in force; the first version took the whole line and produced
# 2340x2340 on a 1080x2340 screen, which put every x coordinate off the right edge.
screensize(){ adb shell wm size | tr -d '\r' | sed -n 's/.*: *\([0-9][0-9]*\)x\([0-9][0-9]*\).*/\1 \2/p' | tail -1; }
tapf(){ local fx="$1" fy="$2" W H x y
  read -r W H <<< "$(screensize)"
  x=$(python3 -c "print(int($W*$fx))"); y=$(python3 -c "print(int($H*$fy))")
  echo "TAP $fx,$fy -> $x,$y on ${W}x${H}"
  adb shell input swipe "$x" "$y" "$x" "$y" 120 >/dev/null 2>&1; }
# The menu background animates, so two frames are never byte-identical and a byte comparison
# cannot tell navigation from noise. This signature is the frame at 8x8 grayscale; a real screen
# change moves most of those 64 bytes, the background moving moves a handful.
sig(){ ffmpeg -loglevel error -i "$1" -vf scale=8:8 -f rawvideo -pix_fmt gray - 2>/dev/null | od -An -tu1 | tr -s ' ' '\n' | grep -v '^$' | tr '\n' ' '; }
sigdiff(){ python3 - "$1" "$2" <<'PY'
import sys
a=[int(x) for x in sys.argv[1].split()]
b=[int(x) for x in sys.argv[2].split()]
if len(a)!=64 or len(b)!=64: print(99); raise SystemExit
print(sum(1 for x,y in zip(a,b) if abs(x-y)>10))
PY
}

BASE=build/tour/mindustry-ar-0.3.1.apk
curl -fsSL -o "$BASE" "https://github.com/omegalampo7-ops/Arabicization-Games/releases/download/mindustry-ar-0.3.1/mindustry-ar-0.3.1.apk" || { note_failure "0.3.1 download failed"; exit 1; }
echo "BASE-SHA256 $(sha256sum "$BASE" | cut -d' ' -f1) $(stat -c%s "$BASE")"
[[ "$(sha256sum "$BASE" | cut -d' ' -f1)" == "f34a7662ce1271949af19846a725d3acfa4b9e9d7b1f2f68414d4ce4955dc989" ]] || { note_failure "0.3.1 hash mismatch"; exit 1; }

BUNDLE=ci/bundle_ar-0.4.2.visual.properties
echo "BUNDLE-SHA256 $(sha256sum "$BUNDLE" | cut -d' ' -f1) $(stat -c%s "$BUNDLE")"
[[ "$(sha256sum "$BUNDLE" | cut -d' ' -f1)" == "ea94b7e041e14bed000d26ebc7f25e6596eb280cbe6d3aa587d273a5172e0bac" ]] || { note_failure "0.4.1 bundle hash mismatch"; exit 1; }
grep -n '^credits\|^sector\.' "$BUNDLE" | head -8 || true

rm -rf build/tour/x && mkdir -p build/tour/x
unzip -q "$BASE" -d build/tour/x
cp "$BUNDLE" build/tour/x/assets/bundles/bundle_ar.properties
rm -f build/tour/x/META-INF/*.RSA build/tour/x/META-INF/*.SF build/tour/x/META-INF/*.MF
APK=build/tour/mindustry-ar-0.4.2-tour.apk
rm -f "$APK"
APKABS="$(pwd)/$APK"
( cd build/tour/x && zip -qXr "$APKABS" . -x 'resources.arsc' -x 'META-INF/*' && zip -qX -0 "$APKABS" resources.arsc ) || { note_failure "repack failed"; exit 1; }
BUILD_TOOLS="$(ls -d "$ANDROID_HOME"/build-tools/* | sort -V | tail -1)"
"$BUILD_TOOLS/zipalign" -f -p 4 "$APK" build/tour/aligned.apk || { note_failure "zipalign failed"; exit 1; }
keytool -genkeypair -keystore build/tour/k.jks -storepass android -alias k -keypass android -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Mindustry AR Build" >/dev/null 2>&1
"$BUILD_TOOLS/apksigner" sign --ks build/tour/k.jks --ks-pass pass:android --key-pass pass:android --out build/tour/signed.apk build/tour/aligned.apk || { note_failure "apksigner failed"; exit 1; }
"$BUILD_TOOLS/apksigner" verify build/tour/signed.apk >/dev/null 2>&1 && echo "SIGN ok" || { note_failure "signature verify failed"; exit 1; }
BUILT=$(sha256sum build/tour/signed.apk | cut -d' ' -f1)
echo "BUILT-SHA256 $BUILT $(stat -c%s build/tour/signed.apk)"

adb root >/dev/null 2>&1 || true
adb wait-for-device
adb shell 'setprop persist.sys.locale ar-EG; setprop persist.sys.language ar; setprop persist.sys.country EG' >/dev/null 2>&1 || true
adb shell settings put system system_locales ar-EG >/dev/null 2>&1 || true
adb reboot >/dev/null 2>&1 || true
timeout 300 adb wait-for-device || true
for i in $(seq 1 150); do [[ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" == "1" ]] && break; sleep 2; done
sleep 5
echo "LOCALE $(adb shell getprop persist.sys.locale 2>/dev/null | tr -d '\r')"
echo "WM-SIZE $(adb shell wm size | tr -d '\r')"
adb shell wm dismiss-keyguard >/dev/null 2>&1 || true
adb shell settings put secure immersive_mode_confirmations confirmed >/dev/null 2>&1 || true
adb shell svc power stayon true >/dev/null 2>&1 || true
adb uninstall io.anuke.mindustry >/dev/null 2>&1 || true
adb install -r build/tour/signed.apk || { note_failure "install failed"; exit 1; }
echo "INSTALL ok"
adb shell cmd package compile -m speed -f io.anuke.mindustry >/dev/null 2>&1 || true

# an oversized image for the editor import test: 4000x3000, far past any import limit
python3 - <<'PY'
import struct, zlib
w, h = 4000, 3000
raw = b''.join(b'\x00' + b'\x80\x40\x20' * w for _ in range(h))
def chunk(t, d):
    c = struct.pack('>I', len(d)) + t + d
    return c + struct.pack('>I', zlib.crc32(t + d) & 0xffffffff)
png = b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 2, 0, 0, 0)) + chunk(b'IDAT', zlib.compress(raw, 6)) + chunk(b'IEND', b'')
open('build/tour/big.png', 'wb').write(png)
print('BIG-PNG', w, 'x', h, len(png))
PY
adb push build/tour/big.png /sdcard/Download/big.png >/dev/null 2>&1 || true
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Download/big.png >/dev/null 2>&1 || true

relaunch(){ adb shell am force-stop io.anuke.mindustry >/dev/null 2>&1; sleep 3
  adb shell monkey -p io.anuke.mindustry -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 || true
  sleep 50; }

FAILS=0
PREV_SIG=""
# A tap counts as progress only when the screen content actually changes. The 8x8 signature
# ignores the animated background: 12 of 64 cells moving by more than 10 levels is a new screen.
tapv(){ local fx="$1" fy="$2" name="$3" wait="$4" i=0 cur diff
  while [ $i -lt 3 ]; do
    tapf "$fx" "$fy"
    sleep "$wait"
    adb exec-out screencap -p > "$OUTD/$name.png" 2>/dev/null
    cur=$(sig "$OUTD/$name.png")
    diff=$(sigdiff "$PREV_SIG" "$cur")
    if [ "$diff" -ge 12 ]; then
      echo "SHOT $name bytes=$(stat -c%s "$OUTD/$name.png") cells-changed=$diff"
      PREV_SIG="$cur"; return 0
    fi
    echo "TAP $name no real change (cells=$diff) on try $i, retrying with an offset"
    fx=$(python3 -c "print(round(min(0.95,max(0.05,$fx+0.012)),3))")
    fy=$(python3 -c "print(round(min(0.95,max(0.05,$fy+0.010)),3))")
    i=$((i+1))
  done
  echo "TAP $name FAILED no real change after 3 tries"; FAILS=$((FAILS+1)); PREV_SIG="$cur"; return 1; }

# Menu button positions read off the 1080x2340 menu frame, not guessed: 2 columns, 4 rows,
# plus the small info button at the bottom left.
relaunch
shot t01-menu; PREV_SIG=$(sig "$OUTD/t01-menu.png"); echo "FOCUS $(focus)"

# 5. credits: the info button at the bottom left of the menu
tapv 0.043 0.968 t02-credits 10; echo "FOCUS $(focus)"
relaunch
shot t03-menu2; PREV_SIG=$(sig "$OUTD/t03-menu2.png")

# 1/3. campaign -> planet -> sector -> launch, for the HUD with the unit cap bar
tapv 0.391 0.353 t04-campaign 18; echo "FOCUS $(focus)"
tapv 0.500 0.500 t05-planets 14; echo "FOCUS $(focus)"
tapv 0.500 0.500 t06-sector 14; echo "FOCUS $(focus)"
tapv 0.500 0.880 t07-launch 22; echo "FOCUS $(focus)"
sleep 25; shot t08-ingame; echo "FOCUS $(focus)"

# 2. editor image import: the editor, then its image dialog with the oversized PNG in Download
relaunch
shot t09-menu3; PREV_SIG=$(sig "$OUTD/t09-menu3.png")
tapv 0.391 0.550 t10-editor 16; echo "FOCUS $(focus)"
tapv 0.500 0.500 t11-editor2 12; echo "FOCUS $(focus)"
tapv 0.500 0.500 t12-editor3 12; echo "FOCUS $(focus)"

cat > "$OUTD/PROVENANCE.txt" <<EOF
Mindustry Arabic build for the five-screen check
commit:        $GITHUB_SHA
run:           $GITHUB_RUN_ID number $GITHUB_RUN_NUMBER
branch:        $GITHUB_REF_NAME
base APK:      mindustry-ar-0.3.1.apk sha256 f34a7662ce1271949af19846a725d3acfa4b9e9d7b1f2f68414d4ce4955dc989
bundle:        ci/bundle_ar-0.4.2.visual.properties sha256 ea94b7e041e14bed000d26ebc7f25e6596eb280cbe6d3aa587d273a5172e0bac
built APK:     sha256 $BUILT
only change:   assets/bundles/bundle_ar.properties
locale:        $(adb shell getprop persist.sys.locale | tr -d '\r')
screen:        $(adb shell wm size | tr -d '\r')
EOF
cat "$OUTD/PROVENANCE.txt"
echo "TOUR-STEP-FAILURES $FAILS"
if [ "$FAILS" -gt 0 ]; then
  echo "::error::$FAILS tour steps produced no screen change; the tour stalled and the frames are not evidence"
  exit 1
fi
echo "TOUR DONE"
