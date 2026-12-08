#!/usr/bin/env bash
# LampBook stage 1 on the emulator: does the 3D scene draw at all, does it move,
# does the app stay up, and does a WebGL-less WebView fall back to the flat
# NASA image instead of a black stage. Images and logs only.
set -uo pipefail
PKG=${PKG:-com.omegasong.lampbook}
OUT=${OUT:-build/demo}
APK=${APK:-hand/lampbook-release.apk}
mkdir -p "$OUT"
# The release APK stores its dex as `../dex/classes.dex` instead of `classes.dex`
# at the archive root, so Android rejects it with INSTALL_FAILED_INVALID_APK
# "code is missing" (run 48094197078). This builds a clearly-labelled DIAGNOSTIC
# copy: it only moves the dex to the root and re-signs with a throwaway debug
# key. It is not the release artifact and its signature is not the owner's.
needs_repack() {
  python3 - "$1" <<'PY'
import sys, zipfile
names = set(zipfile.ZipFile(sys.argv[1]).namelist())
sys.exit(0 if ('classes.dex' not in names and any(n.endswith('classes.dex') for n in names)) else 1)
PY
}
if [ -f "$APK" ] && needs_repack "$APK"; then
  echo "::warning::LAMP DIAGNOSTIC COPY - this APK stores its dex outside the archive root; moving it to classes.dex and re-signing with a throwaway debug key. NOT the release artifact."
  SDK="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-/usr/local/lib/android/sdk}}"
  BT="$(ls -d "$SDK"/build-tools/*/ 2>/dev/null | sort -V | tail -1)"
  DIAG=build/lampbook-diagnostic
  rm -rf "$DIAG"; mkdir -p "$DIAG"
  python3 - "$APK" "$DIAG/base.apk" <<'PY'
import sys, zipfile
src, dst = sys.argv[1], sys.argv[2]
zin = zipfile.ZipFile(src)
zout = zipfile.ZipFile(dst, 'w', zipfile.ZIP_DEFLATED)
moved = 0
for info in zin.infolist():
    n = info.filename
    if n.startswith('META-INF/'):
        continue
    data = zin.read(n)
    if n.endswith('classes.dex'):
        zout.writestr('classes.dex', data); moved += 1
    else:
        zout.writestr(n, data)
zout.close()
print("repack: moved %d dex to the root, %d entries" % (moved, len(zipfile.ZipFile(dst).namelist())))
PY
  if [ -n "$BT" ] && [ -x "${BT}zipalign" ] && [ -x "${BT}apksigner" ]; then
    "${BT}zipalign" -p -f 4 "$DIAG/base.apk" "$DIAG/aligned.apk"
    keytool -genkeypair -keystore "$DIAG/debug.keystore" -storepass android -keypass android \
      -alias diag -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=LampBook Diagnostic" >/dev/null 2>&1
    "${BT}apksigner" sign --ks "$DIAG/debug.keystore" --ks-pass pass:android --key-pass pass:android \
      --out "$DIAG/lampbook-diagnostic.apk" "$DIAG/aligned.apk"
    "${BT}apksigner" verify --print-certs "$DIAG/lampbook-diagnostic.apk" | head -3 || true
  else
    echo "::error::LAMP no apksigner in the SDK at $SDK; cannot build the diagnostic copy"
  fi
  if [ -s "$DIAG/lampbook-diagnostic.apk" ]; then
    echo "::notice::LAMP DIAGNOSTIC apk sha256 $(sha256sum "$DIAG/lampbook-diagnostic.apk" | cut -c1-16) bytes $(stat -c%s "$DIAG/lampbook-diagnostic.apk")"
    APK="$DIAG/lampbook-diagnostic.apk"
  else
    echo "::error::LAMP diagnostic copy was not produced; the run below uses the original APK and will fail"
  fi
fi

adb wait-for-device
for _ in $(seq 1 60); do
  [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break
  sleep 3
done
echo "::notice::LAMP boot_completed=$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')"
echo "::notice::LAMP screen $(adb shell wm size 2>/dev/null | tr -d '\r') $(adb shell wm density 2>/dev/null | tr -d '\r')"

adb uninstall "$PKG" >/dev/null 2>&1 || true
echo "== install"; adb install -r "$APK" 2>&1 | tail -3
for _ in $(seq 1 20); do
  case "$(adb shell pm path "$PKG" 2>/dev/null | tr -d '\r')" in package:*) break;; esac
  sleep 2
done
PKGPATH="$(adb shell pm path "$PKG" 2>/dev/null | tr -d '\r')"
echo "::notice::LAMP package $PKGPATH"
case "$PKGPATH" in
  package:*) ;;
  *) echo "::error::LAMP install failed - the APK never registered, no screenshots taken"; exit 1;;
esac

act=$(adb shell cmd package resolve-activity --brief "$PKG" 2>/dev/null | tr -d '\r' | tail -1)
echo "::notice::LAMP launcher activity: $act"
adb logcat -c >/dev/null 2>&1 || true
echo "== am start"; adb shell am start -W -n "$act" 2>&1 | tr -d '\r'
sleep 12
echo "::notice::LAMP foreground $(adb shell dumpsys activity activities 2>/dev/null | tr -d '\r' | grep -m1 topResumedActivity)"
echo "::notice::LAMP pid $(adb shell pidof "$PKG" 2>/dev/null | tr -d '\r')"
adb exec-out screencap -p > "$OUT/lamp-01.png" 2>/dev/null; echo "captured lamp-01"
sleep 10
adb exec-out screencap -p > "$OUT/lamp-02.png" 2>/dev/null; echo "captured lamp-02"
sleep 15
adb exec-out screencap -p > "$OUT/lamp-03.png" 2>/dev/null; echo "captured lamp-03"
# uiautomator exposes the WebView DOM, so tap targets are found by their Arabic
# text instead of guessed pixel coordinates. Falls back to a measured position.
dump_ui() { timeout 20 adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1 || echo "::warning::LAMP uiautomator dump timed out"; timeout 15 adb shell cat /sdcard/ui.xml 2>/dev/null | tr -d '\r'; }
tap_text() { # tap_text TEXT FALLBACK_X FALLBACK_Y
  local want="$1" fx="$2" fy="$3" xml center
  xml="$(dump_ui)"
  center="$(printf '%s' "$xml" | python3 -c '
import sys, re
want = sys.argv[1]
data = sys.stdin.read()
for m in re.finditer(r"text=\"([^\"]*)\"[^>]*bounds=\"\[(\d+),(\d+)\]\[(\d+),(\d+)\]\"", data):
    if want in m.group(1):
        x1, y1, x2, y2 = map(int, m.groups()[1:])
        print((x1 + x2) // 2, (y1 + y2) // 2)
        break
' "$want")"
  if [ -n "$center" ]; then
    echo "::notice::LAMP tap_text $want -> $center"
    adb shell input tap $center >/dev/null 2>&1 || true
  else
    echo "::warning::LAMP tap_text $want not in the UI dump, falling back to $fx,$fy"
    adb shell input tap "$fx" "$fy" >/dev/null 2>&1 || true
  fi
}

echo "== الجوار (level: cosmos, first frame without any zoom)"
tap_text "الجوار" 500 386
sleep 10
adb exec-out screencap -p > "$OUT/lamp-04-cosmos-open.png" 2>/dev/null; echo "captured lamp-04-cosmos-open"
dump_ui | grep -o 'text="[^"]*"' > "$OUT/ui-cosmos.txt" 2>/dev/null || true
echo "== tap measured star centres; keep the panel text of each"
for xy in "532 924" "538 1180" "719 998" "386 1209"; do
  set -- $xy
  adb shell input tap "$1" "$2" >/dev/null 2>&1 || true
  sleep 5
  dump_ui | grep -o 'text="[^"]*"' > "$OUT/ui-star-$1-$2.txt" 2>/dev/null || true
  adb exec-out screencap -p > "$OUT/lamp-05-star-$1-$2.png" 2>/dev/null; echo "captured star tap $1,$2"
done
echo "== المجرات at open, no zoom"
tap_text "المجرات" 700 386
sleep 10
adb exec-out screencap -p > "$OUT/lamp-06-galaxies-open.png" 2>/dev/null; echo "captured lamp-06-galaxies-open"
dump_ui | grep -o 'text="[^"]*"' > "$OUT/ui-galaxies.txt" 2>/dev/null || true
GOTHIT=""
for xy in "532 924" "538 1180" "719 998" "386 1209" "739 1044" "199 1346"; do
  set -- $xy
  adb shell input tap "$1" "$2" >/dev/null 2>&1 || true
  sleep 4
  adb exec-out screencap -p > "$OUT/lamp-07-galaxy-$1-$2-zoom.png" 2>/dev/null; echo "captured zoom after $1,$2"
  dump_ui | grep -o 'text="[^"]*"' > "$OUT/ui-galaxy-$1-$2.txt" 2>/dev/null || true
  if grep -q "الكوكبة" "$OUT/ui-galaxy-$1-$2.txt" 2>/dev/null; then
    GOTHIT="$1 $2"; echo "::notice::LAMP a galaxy panel opened after tapping $1,$2"
    sleep 8
    adb exec-out screencap -p > "$OUT/lamp-08-galaxy-settled.png" 2>/dev/null; echo "captured lamp-08-galaxy-settled"
    grep -o 'text="[^"]*"' "$OUT/ui-galaxy-$1-$2.txt" | head -20
    break
  fi
done
echo "::notice::LAMP galaxy tap that opened a panel: ${GOTHIT:-none}"
echo "== رجوع inside the galaxies level"
tap_text "رجوع" 800 500
sleep 8
adb exec-out screencap -p > "$OUT/lamp-09-back.png" 2>/dev/null; echo "captured lamp-09-back"
dump_ui | grep -o 'text="[^"]*"' > "$OUT/ui-back.txt" 2>/dev/null || true
sleep 6
adb exec-out screencap -p > "$OUT/lamp-10-back-late.png" 2>/dev/null; echo "captured lamp-10-back-late"
echo "== محاكيات: the weight box and the sea-depth box"
tap_text "محاكيات" 800 386
sleep 6
adb exec-out screencap -p > "$OUT/lamp-11-sims.png" 2>/dev/null; echo "captured lamp-11-sims"
adb shell input swipe 540 1900 540 700 500 >/dev/null 2>&1 || true
sleep 3
adb exec-out screencap -p > "$OUT/lamp-12-sims-scroll1.png" 2>/dev/null; echo "captured lamp-12"
adb shell input swipe 540 1900 540 700 500 >/dev/null 2>&1 || true
sleep 3
adb exec-out screencap -p > "$OUT/lamp-13-sims-scroll2.png" 2>/dev/null; echo "captured lamp-13"
dump_ui > "$OUT/ui-sims.xml" 2>/dev/null || true
echo "== any SeekBar in the dump (the depth slider)"
grep -o 'class="android.widget.SeekBar"[^>]*bounds="[^"]*"' "$OUT/ui-sims.xml" 2>/dev/null | head -5 || echo "no SeekBar node exposed"
SB="$(python3 - "$OUT/ui-sims.xml" <<'PY'
import re,sys
try: data=open(sys.argv[1],encoding='utf-8',errors='ignore').read()
except Exception: sys.exit(0)
for m in re.finditer(r'class="android\.widget\.SeekBar"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', data):
    print(m.group(0).split('bounds=')[1]); break
PY
)"
echo "::notice::LAMP seekbar bounds ${SB:-none}"
if [ -n "$SB" ]; then
  for frac in 20 55 90; do
    set -- $(python3 - "$SB" "$frac" <<'PY'
import sys,re
b=sys.argv[1]; f=int(sys.argv[2])
x1,y1,x2,y2=map(int,re.findall(r'\d+',b))
print(int(x1+(x2-x1)*f/100), (y1+y2)//2)
PY
)
    adb shell input tap "$1" "$2" >/dev/null 2>&1 || true
    sleep 3
    adb exec-out screencap -p > "$OUT/lamp-14-sea-$1.png" 2>/dev/null; echo "captured sea tap $1"
  done
else
  for xy in "850 1500" "540 1500" "200 1500"; do
    set -- $xy
    adb shell input tap "$1" "$2" >/dev/null 2>&1 || true
    sleep 3
    adb exec-out screencap -p > "$OUT/lamp-14-sea-fallback-$1.png" 2>/dev/null; echo "captured sea fallback $1"
  done
fi
echo "== back to النظام الشمسي through the tab"
tap_text "النظام الشمسي" 800 386
sleep 8
adb exec-out screencap -p > "$OUT/lamp-15-solar-tab.png" 2>/dev/null; echo "captured lamp-15"
echo "== fps window (gfxinfo reset, then a fixed 20s window)"
adb shell dumpsys gfxinfo "$PKG" reset >/dev/null 2>&1 || true
sleep 20
FPSRAW="$(adb shell dumpsys gfxinfo "$PKG" 2>/dev/null | tr -d '\r')"
echo "$FPSRAW" | grep -E 'Total frames|Janky frames' | head -3
TF="$(echo "$FPSRAW" | grep -m1 'Total frames' | grep -oE '[0-9]+' | head -1)"
TF="${TF:-0}"
echo "::notice::LAMP fps_window frames=$TF seconds=20 fps=$(python3 -c "print(round($TF/20.0,1))" 2>/dev/null || echo unknown)"
echo "::notice::LAMP fps_note this counts frames the app's view hierarchy submitted in that window; 0 while the screen visibly changes means the WebView draws outside this counter and the number must not be quoted as the app's fps"
echo "== gfxinfo"; adb shell dumpsys gfxinfo "$PKG" 2>/dev/null | tr -d '\r' | grep -E 'Total frames|Janky|50th|90th|99th|HISTOGRAM' | head -8
echo "== crash buffer"; adb shell logcat -b crash -d 2>&1 | tr -d '\r' | tail -30
echo "== LampBookWeb (console + the app's own texture test)"
adb shell logcat -d -v time -s LampBookWeb 2>/dev/null | tr -d '\r' > "$OUT/lampbookweb.txt"
echo "LampBookWeb lines: $(wc -l < "$OUT/lampbookweb.txt")"
cat "$OUT/lampbookweb.txt"
echo "== LAMPBOOK_TEXTEST_RESULT"
grep -a 'LAMPBOOK_TEXTEST_RESULT' "$OUT/lampbookweb.txt" || echo "NO LAMPBOOK_TEXTEST_RESULT LINE"
echo "== webgl / console / egl / errors"; adb shell logcat -d 2>&1 | tr -d '\r' | grep -aiE 'SecurityError|three|webgl|chromium|console|EGL|GLSurface|fallback|nasa|textest' | tail -60
echo "== app lines"; adb shell logcat -d 2>&1 | tr -d '\r' | grep -i lampbook | tail -30
