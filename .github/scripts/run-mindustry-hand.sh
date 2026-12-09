#!/usr/bin/env bash
# Mindustry hand-localization pass: put the hand Arabic catalogue into the
# pinned official build, install it, and photograph what it actually draws.
#
# The owner rejected the machine-translated output of the app on 8 Dec, so this
# lane does not touch the injected APK at all. Every string comes from
# fixtures/mindustry/ar.properties, shaped at build time.
set -uo pipefail
cd "${GITHUB_WORKSPACE:-$(pwd)}"

SHOTS=build/test-game/localized/hand
mkdir -p "$SHOTS"

fail() { echo "::error::$1"; exit 1; }

bash .github/scripts/build-mindustry-hand.sh || fail "the Arabic Mindustry build failed"

adb shell settings put system system_locales ar-EG || true
timeout 30 adb reboot || true
timeout 240 adb wait-for-device || fail "emulator did not come back after the Arabic locale reboot"
for _ in $(seq 1 120); do
  [[ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" == "1" ]] && break
  sleep 2
done
sleep 5

# Run 48256328949 died without an exception: the log shows [AndroidGraphics]
# [pause] and then "System.exit called, status: 0", with only 604 MB of RAM free
# on a freshly rebooted emulator whose Play services were all still starting.
# Free what can be freed and let the system settle before launching.
adb shell am force-stop com.google.android.gms || true
adb shell am force-stop com.android.vending || true
adb shell am force-stop com.google.android.googlequicksearchbox || true
adb shell am force-stop com.google.android.apps.wellbeing || true
adb shell am force-stop com.android.chrome || true
sleep 30

# The repack carries our own signature, so the pinned build installed by the
# real-translation test above has to go first.
adb uninstall io.anuke.mindustry >/dev/null 2>&1 || true
adb install -r -d build/test-game/mindustry-ar-hand.apk || fail "installing the Arabic Mindustry build failed"

# A fresh install has no preferences, so the game takes the system locale.
adb shell am force-stop io.anuke.mindustry || true
adb logcat -c || true
adb shell am start -W -n io.anuke.mindustry/mindustry.android.AndroidLauncher > "$SHOTS/start.txt" 2>&1 || true
cat "$SHOTS/start.txt"
grep -q 'Status: ok' "$SHOTS/start.txt" || fail "the game did not report a successful start"

# First frame of the game takes the longest: assets unpack, the atlas builds.
# Documented startup race: right after an install Android refreshes the package
# and the game quits on the pause - run 48256328949 logged "System.exit called,
# status: 0" with no exception at all. Relaunch once, as the other CI passes
# do, before calling it a failure.
capture_menu() {
  sleep 120
  adb exec-out screencap -p > "$SHOTS/menu.png" || true
  adb shell dumpsys activity activities > "$SHOTS/activities.txt" 2>&1 || true
  grep -q mindustry "$SHOTS/activities.txt"
}

if ! capture_menu; then
  echo "::warning::the game left the foreground after install; relaunching once"
  adb logcat -d -v brief > "$SHOTS/logcat-first.txt" 2>&1 || true
  adb shell am start -W -n io.anuke.mindustry/mindustry.android.AndroidLauncher >> "$SHOTS/start.txt" 2>&1 || true
  if ! capture_menu; then
    echo "::error::Mindustry is not in the foreground at screenshot time"
  adb logcat -d -v brief > "$SHOTS/logcat.txt" 2>&1 || true
  grep -e AndroidRuntime -e FATAL -e mindustry "$SHOTS/logcat.txt" | tail -40 || true
  mkdir -p build/test-game/localized/real
  cp "$SHOTS/activities.txt" build/test-game/localized/real/ 2>/dev/null || true
  cp "$SHOTS/logcat.txt" build/test-game/localized/real/ 2>/dev/null || true
  exit 1
  fi
fi
adb shell dumpsys activity activities | grep -i -m3 'topResumedActivity\|mResumedActivity' > "$SHOTS/focus.txt" 2>&1 || true
adb logcat -d -v brief > "$SHOTS/logcat.txt" 2>&1 || true
grep -i 'Setting locale\|locale' "$SHOTS/logcat.txt" | head -20 || true

[[ -s "$SHOTS/menu.png" ]] || fail "no screenshot of the menu"
python3 - "$SHOTS/menu.png" <<'PY'
import struct, sys
data = open(sys.argv[1], 'rb').read()
if not data.startswith(b'\x89PNG'):
    print('::error::the menu frame is not a PNG'); sys.exit(1)
w, h = struct.unpack('>II', data[16:24])
print('menu frame: %dx%d, %d bytes' % (w, h, len(data)))
PY
# The workflow uploads build/test-game/localized/real/, so the hand frame has to
# land there too; otherwise the run succeeds and the picture is thrown away.
mkdir -p build/test-game/localized/real
cp "$SHOTS/menu.png" build/test-game/localized/real/mindustry-hand-menu.png
echo "::notice::SCREENSHOT menu retained in the artifact at build/test-game/localized/real/mindustry-hand-menu.png"

# Run 48270593712 built and photographed the full-catalogue repack, but the APK
# never left the runner: the workflow's artifact upload only covers
# build/test-game/localized/real. Copy the tested APK and its hash there so the
# published download is the same file the emulator ran.
if [[ -s build/test-game/mindustry-ar-hand.apk ]]; then
  cp -f build/test-game/mindustry-ar-hand.apk build/test-game/localized/real/
  sha256sum build/test-game/mindustry-ar-hand.apk > build/test-game/localized/real/mindustry-ar-hand.sha256
  ls -l build/test-game/localized/real/mindustry-ar-hand.apk | tee -a build/test-game/localized/real/mindustry-ar-hand.sha256
fi
cp -f "$SHOTS"/*.png build/test-game/localized/real/ 2>/dev/null || true
