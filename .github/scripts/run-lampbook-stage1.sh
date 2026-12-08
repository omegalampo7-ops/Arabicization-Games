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
# chips row measured from the previous frames: الشمس is the gold chip at
# (1010,1715), then عطارد 745, الزهرة 600, الأرض 440, المريخ 275, المشتري ~110.
echo "== tap the sun (stage centre)"; adb shell input tap 540 1020 >/dev/null 2>&1 || true
sleep 6
adb exec-out screencap -p > "$OUT/lamp-04-tap-sun.png" 2>/dev/null; echo "captured lamp-04"
echo "== switch to الأرض, and time the switch frames"
adb shell dumpsys gfxinfo "$PKG" reset >/dev/null 2>&1 || true
adb shell input tap 440 1715 >/dev/null 2>&1 || true
sleep 7
adb exec-out screencap -p > "$OUT/lamp-05-chip-earth.png" 2>/dev/null; echo "captured lamp-05"
echo "== switch stats الأرض (this is the transition window, not an fps figure)"
adb shell dumpsys gfxinfo "$PKG" 2>/dev/null | tr -d '\r' | grep -E 'Total frames|Janky frames|50th|90th|99th|Number Missed Vsync|Slow UI thread' | head -8
echo "== switch to المريخ"
adb shell input tap 275 1715 >/dev/null 2>&1 || true
sleep 7
adb exec-out screencap -p > "$OUT/lamp-06-chip-mars.png" 2>/dev/null; echo "captured lamp-06"
echo "== scroll the chip row and tap the rightmost chip"; adb shell input swipe 150 1715 950 1715 400 >/dev/null 2>&1 || true
sleep 3
adb exec-out screencap -p > "$OUT/lamp-07-chips-scrolled.png" 2>/dev/null; echo "captured lamp-07"
adb shell input tap 950 1715 >/dev/null 2>&1 || true
sleep 7
adb exec-out screencap -p > "$OUT/lamp-08-chip-scrolled-tap.png" 2>/dev/null; echo "captured lamp-08"
adb shell input swipe 800 1400 250 1400 500 >/dev/null 2>&1 || true
sleep 4
adb exec-out screencap -p > "$OUT/lamp-09-after-drag.png" 2>/dev/null; echo "captured lamp-09"
sleep 8
adb exec-out screencap -p > "$OUT/lamp-10-later.png" 2>/dev/null; echo "captured lamp-10"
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
