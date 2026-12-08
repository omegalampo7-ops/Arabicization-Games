#!/usr/bin/env bash
# One decisive question first: after `am start`, is io.anuke.mindustry the
# foreground activity? Print the proof line and the full refusal reason, and
# stop there. Screenshots and taps only run after the package owns the
# foreground, so a dead launch can never be captured as a "success".
set -uo pipefail

adb wait-for-device
for _ in $(seq 1 60); do
  [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break
  sleep 3
done
echo "boot_completed=$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')"

PKG=${PKG:-io.anuke.mindustry}
OUT=${OUT:-build/demo}
URL=${URL:-https://raw.githubusercontent.com/omegalampo7-ops/Arabicization-Games/ci-screenshots/hand/mind-ar-hand.apk}
APK=${APK:-build/test-game/mind-ar-hand.apk}
mkdir -p "$OUT" "$(dirname "$APK")"

# grep -q closes the pipe early, and pipefail turns that SIGPIPE into a failed
# check, so every "is it there" test reads the text first and matches in the shell.
has() { case "$1" in *"$2"*) return 0;; *) return 1;; esac; }

tap_shot() { # tap_shot X Y LABEL SHOT
  local x="$1" y="$2" label="$3" name="$4" before after
  if ! fg_is_pkg; then
    echo "::warning::SHOTS lost the foreground before tapping $label ($(fg)); relaunching once"
    adb shell am start -W -n "${ACT:-$PKG/.android.AndroidLauncher}" >/dev/null 2>&1 || true
    sleep 25
    if ! fg_is_pkg; then
      echo "::error::SHOTS still not foreground before $label: $(fg) — stopping instead of tapping the launcher"
      exit 0
    fi
  fi
  before="$(md5sum "$OUT/.last.png" 2>/dev/null | cut -d' ' -f1)"
  adb shell input tap "$x" "$y" >/dev/null 2>&1 || true
  sleep 6
  shot "$name"
  cp "$OUT/$name.png" "$OUT/.last.png" 2>/dev/null || true
  after="$(md5sum "$OUT/$name.png" 2>/dev/null | cut -d' ' -f1)"
  if [[ "$after" == "$before" ]]; then
    echo "::warning::SHOTS tap $label at $x,$y did not change the screen; retrying once"
    sleep 3
    adb shell input tap "$x" "$y" >/dev/null 2>&1 || true
    sleep 8
    shot "$name"
  fi
}


shot() { adb exec-out screencap -p > "$OUT/$1.png" 2>/dev/null; echo "captured $1"; }
locale_ok() { has "$(adb shell am get-config 2>/dev/null | tr -d '\r')" 'ar-rEG'; }
fg() { adb shell dumpsys activity activities 2>/dev/null | tr -d '\r' | grep -m1 topResumedActivity || echo "topResumedActivity=<none>"; }
focus() { adb shell dumpsys window 2>/dev/null | tr -d '\r' | grep -m1 -E 'mCurrentFocus|mFocusedApp' || echo "focus=<none>"; }
pkg_ready() { has "$(adb shell pm path "$PKG" 2>/dev/null | tr -d '\r')" 'package:'; }
wait_pkg() { local n=0; while [ "$n" -lt "$1" ]; do pkg_ready && return 0; sleep 2; n=$((n + 2)); done; return 1; }
fg_is_pkg() { has "$(fg)" "$PKG"; }
# A boot-completed flag alone is not readiness: run 48121359003 passed it while
# the device still showed the boot screen, so every tap went to the launcher.
# Wait for the boot animation to stop, the package manager to answer, and the
# screen to stop changing between two captures 8s apart.
wait_settled() {
  local n a b
  for n in $(seq 1 40); do
    [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] || { sleep 3; continue; }
    [ "$(adb shell getprop init.svc.bootanim 2>/dev/null | tr -d '\r')" = "stopped" ] || { sleep 3; continue; }
    adb shell pm path android >/dev/null 2>&1 || { sleep 3; continue; }
    a=$(adb exec-out screencap -p 2>/dev/null | md5sum | cut -d' ' -f1)
    sleep 8
    b=$(adb exec-out screencap -p 2>/dev/null | md5sum | cut -d' ' -f1)
    if [ -n "$a" ] && [ "$a" = "$b" ]; then echo "::notice::SHOTS device settled"; return 0; fi
  done
  echo "::warning::SHOTS the screen never stopped changing; continuing anyway"
  return 1
}

for attempt in $(seq 1 24); do
  [ "$(adb get-state 2>/dev/null | tr -d '\r')" = "device" ] && break
  adb reconnect >/dev/null 2>&1 || true; sleep 5
done

adb shell setprop persist.sys.locale ar-EG >/dev/null 2>&1 || true
adb shell settings put system system_locales ar-EG >/dev/null 2>&1 || true
adb reboot >/dev/null 2>&1 || true
timeout 300 adb wait-for-device || { echo "::error::emulator did not return after the locale reboot"; exit 1; }
wait_settled
if ! locale_ok; then
  adb shell setprop persist.sys.locale ar-EG >/dev/null 2>&1 || true
  adb shell settings put system system_locales ar-EG >/dev/null 2>&1 || true
  adb reboot >/dev/null 2>&1 || true
  timeout 300 adb wait-for-device || { echo "::error::emulator did not return after the second locale reboot"; exit 1; }
  sleep 40
fi
echo "::notice::SHOTS device config $(adb shell am get-config 2>/dev/null | tr -d '\r' | head -c 140)"
echo "::notice::SHOTS screen $(adb shell wm size 2>/dev/null | tr -d '\r') $(adb shell wm density 2>/dev/null | tr -d '\r')"
locale_ok || { echo "::error::device locale is not ar-EG; refusing to run"; exit 1; }
adb shell wm dismiss-keyguard >/dev/null 2>&1 || true
adb shell svc power stayon true >/dev/null 2>&1 || true
# run 48102812103: a «واجهة مستخدم النظام لا يستجيب» dialog covered the menu and
# swallowed every tap, and one blind tap hit its «إغلاق التطبيق» button (black
# frame 04 while System UI restarted). Suppress system error dialogs outright.
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1 || true

if [ ! -f "$APK" ]; then
  curl --fail --location --retry 3 --retry-all-errors -o "$APK" "$URL" || { echo "::error::APK not reachable at $URL"; exit 1; }
fi
echo "::notice::SHOTS apk sha256 $(sha256sum "$APK" | cut -c1-16) bytes $(stat -c%s "$APK")"

adb uninstall "$PKG" >/dev/null 2>&1 || true
adb install -r "$APK" > "$OUT/install.txt" 2>&1
rc=$?
cat "$OUT/install.txt"
if [ "$rc" -ne 0 ]; then
  echo "::error::INSTALL FAILED rc=$rc"; adb logcat -d > "$OUT/logcat.txt"; exit 0
fi
if ! wait_pkg 120; then
  echo "::error::package never registered after install"; adb logcat -d > "$OUT/logcat.txt"; exit 0
fi
echo "::notice::SHOTS installed $(adb shell dumpsys package "$PKG" 2>/dev/null | grep -m1 versionName | tr -d '\r')"
echo "== package state"
adb shell dumpsys package "$PKG" 2>/dev/null | tr -d '\r' | grep -m6 -E 'enabled=|stopped=|suspended=|hidden=' || true
echo "== launcher activity"
ACT=$(adb shell cmd package resolve-activity --brief "$PKG" 2>/dev/null | tr -d '\r' | tail -1)
echo "resolve-activity: $ACT"

echo "== start"
adb logcat -c
# run 48114913042: the system killed the game right after launch to refresh the
# configuration it picked up from the locale reboot ("TimedProcessReaper:
# Scheduling killing of process to refresh configuration"), so the launcher was
# in front. Retry the launch until the package really owns the foreground.
FG=""
for attempt in 1 2 3; do
  adb shell am force-stop "$PKG" >/dev/null 2>&1 || true
  sleep 3
  START_OUT=$(adb shell am start -W -n "${ACT:-$PKG/.android.AndroidLauncher}" 2>&1 | tr -d '\r')
  echo "$START_OUT"
  for _ in $(seq 1 30); do
    sleep 3
    FG=$(fg)
    case "$FG" in *"$PKG"*) break;; esac
  done
  case "$FG" in
    *"$PKG"*) echo "::notice::SHOTS foreground confirmed on attempt $attempt"; break;;
    *) echo "::warning::SHOTS attempt $attempt left the app out of the foreground ($FG); retrying"; sleep 20;;
  esac
done
echo "::notice::SHOTS topResumedActivity $FG"
echo "::notice::SHOTS focus $(focus)"
echo "::notice::SHOTS pid $(adb shell pidof "$PKG" 2>/dev/null | tr -d '\r')"
echo "::notice::SHOTS am-start-output $(echo "$START_OUT" | tr '\n' ' ' | head -c 300)"

adb logcat -d > "$OUT/logcat.txt"
echo "== refusal reason (crash buffer)"
adb logcat -d -b crash 2>/dev/null | tr -d '\r' | tail -40 || true
echo "== AndroidRuntime / anuke / taskmanager lines"
grep -aE 'AndroidRuntime|anuke|ActivityTaskManager|ActivityManager.*(proc|died|kill)' "$OUT/logcat.txt" | tail -40 || true

if echo "$FG" | grep -q "$PKG"; then
  echo "::notice::SHOTS FOREGROUND CONFIRMED"
else
  echo "== crash buffer"; adb shell logcat -b crash -d 2>&1 | tr -d '\r' | tail -40
  echo "== anuke lines"; adb shell logcat -d 2>&1 | tr -d '\r' | grep -i anuke | tail -20
  echo "::error::SHOTS NOT FOREGROUND: $FG — no screenshot taken, no tap sent"
  exit 0
fi

# the system "immersive mode" dialog covers the game until it is dismissed;
# run 48069762923 caught it over the menu and its focus line named it
adb shell settings put secure immersive_mode_confirmations confirmed >/dev/null 2>&1 || true
adb shell input tap 151 679 >/dev/null 2>&1 || true
sleep 4
shot shots-00-before-taps
echo "::notice::SHOTS focus before taps $(adb shell dumpsys window 2>/dev/null | tr -d '\r' | grep -m1 -E 'mCurrentFocus|mFocusedApp')"
shot shots-01-menu
# The settings dialog was still open after the «رجوع» tap in run 48097199025
# because the button sits at the very bottom of the screen (its border starts at
# y=2234, not 2142), and the next tap landed on «اللعبة» inside the dialog. So
# the campaign comes first, straight from the menu, and settings afterwards.
# The campaign tile ignored a plain 388,832 tap in run 48131834814 while the
# settings tile opened on the same run, so the tap reaches the game. Try the
# press shapes libGDX is known to read differently: a held press, the icon
# centre, and two taps 300 ms apart. Each attempt is its own frame.
echo "== opening the campaign, attempt 1: a 120 ms held press on the label"
adb shell input swipe 388 832 388 832 120 >/dev/null 2>&1 || true
sleep 8
shot shots-02a-campaign-hold
echo "== attempt 2: the icon centre (388,748)"
adb shell input tap 388 748 >/dev/null 2>&1 || true
sleep 8
shot shots-02b-campaign-icon
echo "== attempt 3: two taps on the label 300 ms apart"
adb shell input tap 388 832 >/dev/null 2>&1 || true
sleep 0.3
adb shell input tap 388 832 >/dev/null 2>&1 || true
sleep 8
shot shots-02c-campaign-double
sleep 12
shot shots-03-campaign-late
tap_shot 540 1170 "campaign middle" "shots-04-sector-tap"
sleep 10
shot shots-05-sector-late
tap_shot 540 2100 "campaign bottom" "shots-06-launch"
sleep 12
shot shots-07-after-bottom
tap_shot 691 1320 "side panel" "shots-08-side-panel"
sleep 8
shot shots-09-side-panel-late
tap_shot 540 2285 "open the sector" "shots-10-sector-panel"
sleep 8
shot shots-11-sector-panel-late
# run 48108844700 ended on the sector panel: «إطلاق» at (540,2140),
# «رجوع» at (340,2260), «شجرة التقنية» at (745,2260).
tap_shot 745 2260 "tech tree button" "shots-12-tech-tree"
sleep 10
shot shots-13-tech-tree-late
tap_shot 340 2260 "back from the tech tree" "shots-14-back"
sleep 6
shot shots-15-back-late
tap_shot 540 2140 "launch" "shots-16-ingame"
sleep 30
shot shots-17-ingame-late
sleep 20
shot shots-18-ingame-later
