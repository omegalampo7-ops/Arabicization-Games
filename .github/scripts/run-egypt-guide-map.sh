#!/usr/bin/env bash
# Egypt Guide 0.3.2: install the published store APK, open the map tab and
# photograph the screen, counter included, on the same emulator as the other
# lanes.
#
# The APK carries arm64-v8a and armeabi-v7a native libraries only, and this
# emulator is x86_64. A blank map is not evidence that the app is broken, so the
# log is searched for the map library and the frame is kept either way.
set -uo pipefail
cd "${GITHUB_WORKSPACE:-$(pwd)}"

OUT=${OUT:-build/demo}
PKG=com.egyptguide.app
URL=https://github.com/omegalampo7-ops/egypt-guide/releases/download/store-apk/egypt-guide-release.apk
SHA=9ca094e79743cafb396e62418abc8568ad60b826a441cc989a46d71394ee3567
# A change can be looked at before it ships: with .github/egypt-debug-build.txt in
# the tree this lane installs the build under test from the private emulator-test
# tag instead of the store APK, skips its sha check, and runs the map only.
# Nothing in this repo writes to latest-apk or store-apk.
# The test profile needs its own phone and licence every run: once register_guide refuses a second
# profile per phone or per licence, a fixed pair would be rejected after the first run (and the row
# left behind by run 48299278508 still holds 01000000000 / 9990001).
RUNNO=${GITHUB_RUN_NUMBER:-1}
TEST_PHONE="010$(printf '%08d' "$RUNNO")"
TEST_LICENCE="$(printf '%07d' "$RUNNO")"
# A run that someone watches live needs its identity known before it starts, so the file wins.
if [[ -f .github/egypt-test-identity.txt ]]; then
  read -r TEST_PHONE TEST_LICENCE < .github/egypt-test-identity.txt || true
fi
# A pause between the send and the delete, so a counter can be read while the row exists.
SUBMIT_PAUSE=0
if [[ -f .github/egypt-pause-after-submit.txt ]]; then
  SUBMIT_PAUSE=$(tr -dc '0-9' < .github/egypt-pause-after-submit.txt)
  [[ -z "$SUBMIT_PAUSE" ]] && SUBMIT_PAUSE=0
fi

DEBUG_BUILD=0
if [[ -f .github/egypt-debug-build.txt ]]; then
  DEBUG_BUILD=1
  URL=https://github.com/omegalampo7-ops/egypt-guide/releases/download/emulator-test/egypt-guide-emulator.apk
  SHA=""
fi
mkdir -p "$OUT"
: > "$OUT/egypt-log.txt"
note() { echo "$*" | tee -a "$OUT/egypt-log.txt"; }
shot() { adb exec-out screencap -p > "$OUT/$1.png" 2>/dev/null; note "frame $1"; }

note "downloading $URL"
mkdir -p build
curl --fail --location --retry 3 --retry-all-errors -o build/egypt-guide.apk "$URL" || {
  echo "::error::the Egypt Guide APK could not be downloaded"; exit 1;
}
if [[ -n "$SHA" ]]; then
  printf '%s  %s\n' "$SHA" build/egypt-guide.apk | sha256sum --check - || {
    echo "::error::the Egypt Guide APK does not match the published sha256"; exit 1;
  }
  note "sha256 matches the published value"
else
  note "debug build lane: sha256 $(sha256sum build/egypt-guide.apk | cut -d' ' -f1)"
fi

# The last LampBook run ended on "Process system isn't responding"; free the Play
# processes and let the device settle before installing.
adb shell am force-stop com.google.android.gms || true
adb shell am force-stop com.android.vending || true
adb shell am force-stop com.google.android.googlequicksearchbox || true
sleep 10

adb uninstall "$PKG" >/dev/null 2>&1 || true
adb install -r -d build/egypt-guide.apk 2>&1 | tail -2 | tee -a "$OUT/egypt-log.txt"
adb shell dumpsys package "$PKG" | grep -m3 -E "versionName|primaryCpuAbi|codePath" | tee -a "$OUT/egypt-log.txt"
adb logcat -c || true
adb shell am force-stop "$PKG" >/dev/null 2>&1 || true
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 > "$OUT/egypt-start.txt" 2>&1 || true
tail -3 "$OUT/egypt-start.txt" | tee -a "$OUT/egypt-log.txt"
sleep 25
shot egypt-01-home
adb shell dumpsys activity activities | grep -m2 -i topResumedActivity | tee -a "$OUT/egypt-log.txt"

adb shell timeout 20 uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
adb pull /sdcard/ui.xml "$OUT/egypt-home.xml" >/dev/null 2>&1
note "home dump: $(grep -o 'text="[^"]*"' "$OUT/egypt-home.xml" 2>/dev/null | head -20 | tr '\n' ' ')"

# 0.3.4 renamed the gate button to «أوافق وأبدأ» and keeps it disabled until
# all three boxes are ticked. Run 48289128299 still looked for the 0.3.2
# wording «موافق، يلا نبدأ», missed it, and left the app on the launcher for
# the rest of the stage. Accept whichever wording the build shows.
consent_label() {  # <dump>; prints "x y" when the accept button is on screen
  for lab in "أوافق وأبدأ" "موافق، يلا نبدأ" "موافق وأبدأ"; do
    if coords=$(python3 .github/scripts/lamp-tap.py "$1" "$lab" exact 2>/dev/null); then
      echo "$coords"
      return 0
    fi
  done
  return 1
}

# 0.3.2 opens on a consent screen: three checkboxes and «موافق، يلا نبدأ». The
# map tab is behind it, so this run accepts the app's own terms on the test
# device and says so, instead of reporting a map tab that was never reachable.
DUMP="$OUT/egypt-home.xml"
# Run 48264218430 tapped one checkbox and stopped: the dump lists only the boxes
# that are still unchecked, and the screen redraws after each tap. So dump again
# after every round and keep going until no unchecked box is left.
for round in 1 2 3 4 5; do
  adb shell timeout 20 uiautomator dump /sdcard/uic.xml >/dev/null 2>&1
  adb pull /sdcard/uic.xml "$OUT/egypt-consent-$round.xml" >/dev/null 2>&1
  tapped=0
  while read -r x y; do
    [[ -z "${x:-}" ]] && continue
    adb shell input tap "$x" "$y"
    note "consent checkbox at $x,$y (round $round)"
    tapped=$((tapped + 1))
    sleep 2
  done < <(python3 .github/scripts/egypt-checkboxes.py "$OUT/egypt-consent-$round.xml")
  note "round $round tapped: $tapped"
  [[ "$tapped" == "0" ]] && break
  sleep 2
done

adb shell timeout 20 uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
adb pull /sdcard/ui.xml "$OUT/egypt-consent.xml" >/dev/null 2>&1
if coords=$(consent_label "$OUT/egypt-consent.xml"); then
  adb shell input tap $coords
  note "consent accepted at $coords"
  sleep 6
  adb shell timeout 15 uiautomator dump /sdcard/uiGate.xml >/dev/null 2>&1
  adb pull /sdcard/uiGate.xml "$OUT/egypt-consent-after.xml" >/dev/null 2>&1
  if grep -q "قبل ما تبدأ" "$OUT/egypt-consent-after.xml" 2>/dev/null; then
    note "STILL on the consent gate after tapping accept"
  else
    note "consent gate cleared"
  fi
  sleep 20
  shot egypt-01b-after-consent
  adb shell timeout 20 uiautomator dump /sdcard/ui1.xml >/dev/null 2>&1
  adb pull /sdcard/ui1.xml "$OUT/egypt-main.xml" >/dev/null 2>&1
  DUMP="$OUT/egypt-main.xml"
  note "main dump: $(grep -o 'text="[^"]*"' "$DUMP" 2>/dev/null | head -25 | tr '\n' ' ')"
else
  note "MISS the consent button"
fi

# Run 48265585076 cleared the consent screen and landed on the app's language
# picker ("Language / اللغة" with العربية (ar) first, then OK). Pick Arabic and
# confirm before looking for the map tab.
if python3 .github/scripts/lamp-tap.py "$DUMP" "OK" exact >/dev/null 2>&1; then
  if lang=$(python3 .github/scripts/lamp-tap.py "$DUMP" "العربية"); then
    adb shell input tap $lang
    note "language picked at $lang"
    sleep 3
  fi
  if okc=$(python3 .github/scripts/lamp-tap.py "$DUMP" "OK" exact); then
    adb shell input tap $okc
    note "language confirmed at $okc"
    sleep 15
    shot egypt-01c-after-language
    adb shell timeout 20 uiautomator dump /sdcard/ui1b.xml >/dev/null 2>&1
    adb pull /sdcard/ui1b.xml "$OUT/egypt-app.xml" >/dev/null 2>&1
    DUMP="$OUT/egypt-app.xml"
    note "app dump: $(grep -o 'text="[^"]*"' "$DUMP" 2>/dev/null | head -30 | tr '\n' ' ')"
  fi
fi

# Run 48267024691 cleared the language picker and landed on Android's
# notification permission dialog ("Allow Egypt Guide to send you notifications?").
# A screenshot does not need notifications or location, so decline each system
# dialog and re-read the screen, up to three times.
deny_system_dialog() {
  local dump="$1" btn
  for btn in "Don’t allow" "Don't allow" "Deny"; do
    if c=$(python3 .github/scripts/lamp-tap.py "$dump" "$btn" exact); then
      adb shell input tap $c
      note "declined system dialog with $btn at $c"
      return 0
    fi
  done
  return 1
}

for round in 1 2 3; do
  if ! grep -q -E "notifications|location|Allow Egypt" "$DUMP" 2>/dev/null; then
    break
  fi
  if ! deny_system_dialog "$DUMP"; then
    note "a system dialog is up but no deny button was found"
    break
  fi
  sleep 8
  adb shell timeout 20 uiautomator dump /sdcard/uid.xml >/dev/null 2>&1
  adb pull /sdcard/uid.xml "$OUT/egypt-after-dialog-$round.xml" >/dev/null 2>&1
  DUMP="$OUT/egypt-after-dialog-$round.xml"
  shot "egypt-01d-after-dialog-$round"
  note "after dialog $round: $(grep -o 'text="[^"]*"' "$DUMP" 2>/dev/null | head -25 | tr '\n' ' ')"
done

# Build 2.4 (sha256 f8b0723) restarts on the consent screen after the language is
# confirmed, and the boxes come back unticked. Run 48272710773 photographed that
# screen and then found no map tab, so accept once more before the hunt.
for round in 1 2 3 4 5; do
  adb shell timeout 20 uiautomator dump /sdcard/uic2.xml >/dev/null 2>&1
  adb pull /sdcard/uic2.xml "$OUT/egypt-consent-again-$round.xml" >/dev/null 2>&1
  if ! coords=$(consent_label "$OUT/egypt-consent-again-$round.xml"); then
    note "no consent button on round $round; the screen moved on"
    break
  fi
  tapped=0
  while read -r x y; do
    [[ -z "${x:-}" ]] && continue
    adb shell input tap "$x" "$y"
    note "second consent checkbox at $x,$y (round $round)"
    tapped=$((tapped + 1))
    sleep 2
  done < <(python3 .github/scripts/egypt-checkboxes.py "$OUT/egypt-consent-again-$round.xml")
  note "second consent round $round tapped: $tapped"
  if [[ "$tapped" == "0" ]]; then
    adb shell input tap $coords
    note "consent accepted again at $coords"
    sleep 20
  fi
  sleep 2
done
shot egypt-01e-after-second-consent
adb shell timeout 20 uiautomator dump /sdcard/uid2.xml >/dev/null 2>&1
adb pull /sdcard/uid2.xml "$OUT/egypt-after-second-consent.xml" >/dev/null 2>&1
DUMP="$OUT/egypt-after-second-consent.xml"
note "post-consent dump: $(grep -o 'text="[^"]*"' "$DUMP" 2>/dev/null | head -30 | tr '\n' ' ')"

# Run 48281880033 lost the app before the map hunt: logcat shows
# DynamiteLoaderV2Impl "Module config changed, forcing restart due to module
# ads.dynamite" followed by SIGKILL, so Google Play services killed the process
# while it was in the foreground and the dump showed the launcher. On top of that
# the app puts up to three interstitials in the way — the consent gate, the
# language dialog and the notification-permission dialog. Run 48295487473 spent
# its whole stage behind the last one, so nothing could be tapped. Clear whatever
# is on screen, in any order, then look for the tab bar again.
clear_interstitial() {  # <dump> <tag>; returns 0 when it acted on the screen
  local d="$1" tag="$2" c c2
  if grep -q "قبل ما تبدأ" "$d" 2>/dev/null; then
    if c=$(consent_label "$d"); then
      while read -r x y; do
        [[ -z "${x:-}" ]] && continue
        adb shell input tap "$x" "$y"
        note "$tag: consent box at $x,$y"
        sleep 1
      done < <(python3 .github/scripts/egypt-checkboxes.py "$d")
      if c2=$(consent_label "$d"); then
        adb shell input tap $c2
        note "$tag: consent accepted at $c2"
        sleep 15
        return 0
      fi
    fi
    note "$tag: consent gate is up but the accept button was not found"
    return 0
  fi
  if grep -q "Language / اللغة" "$d" 2>/dev/null; then
    for lab in "العربية  (ar)" "العربية (ar)" "العربية"; do
      if c=$(python3 .github/scripts/lamp-tap.py "$d" "$lab" 2>/dev/null); then
        adb shell input tap $c
        note "$tag: language picked at $c"
        break
      fi
    done
    sleep 2
    adb shell timeout 20 uiautomator dump /sdcard/uiLang.xml >/dev/null 2>&1
    adb pull /sdcard/uiLang.xml "$OUT/$tag-lang.xml" >/dev/null 2>&1
    if c=$(python3 .github/scripts/lamp-tap.py "$OUT/$tag-lang.xml" "OK" 2>/dev/null); then
      adb shell input tap $c
      note "$tag: language confirmed at $c"
    fi
    sleep 8
    return 0
  fi
  if grep -q "send you notifications" "$d" 2>/dev/null; then
    for lab in "Don’t allow" "Don't allow"; do
      if c=$(python3 .github/scripts/lamp-tap.py "$d" "$lab" 2>/dev/null); then
        adb shell input tap $c
        note "$tag: notification dialog declined at $c"
        sleep 4
        return 0
      fi
    done
    note "$tag: notification dialog is up but no decline button was found"
    return 0
  fi
  return 1
}

ensure_app_home() {
  local tag="$1" d round
  for round in 1 2 3 4 5 6; do
    adb shell timeout 20 uiautomator dump /sdcard/uiE.xml >/dev/null 2>&1
    adb pull /sdcard/uiE.xml "$OUT/egypt-ensure-$tag-$round.xml" >/dev/null 2>&1
    d="$OUT/egypt-ensure-$tag-$round.xml"
    # An app-not-responding dialog belongs to the system, not to the app under test. Run 48326216282
    # photographed the Pixel Launcher's ANR dialog on every single frame and the lane read it as the
    # app screen, so every label missed and the run still reported success. Clear it and look again.
    if grep -q "isn't responding" "$d" 2>/dev/null; then
      if coords=$(python3 .github/scripts/lamp-tap.py "$d" "Wait" 2>/dev/null); then
        adb shell input tap $coords
        note "dismissed an app-not-responding dialog with «Wait» ($tag, round $round)"
      else
        adb shell input keyevent 4
        note "sent BACK to an app-not-responding dialog ($tag, round $round)"
      fi
      sleep 6
      adb shell monkey -p com.egyptguide.app -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 || true
      sleep 10
      continue
    fi
    if grep -q "أنا مرشد" "$d" 2>/dev/null; then
      note "app home is up ($tag, round $round)"
      echo "$d"
      return 0
    fi
    if clear_interstitial "$d" "${tag}-round${round}"; then
      continue
    fi
    note "ensure ($tag, round $round): nothing recognised; relaunching the app"
    adb shell monkey -p com.egyptguide.app -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 || true
    sleep 12
    shot "egypt-ensure-$tag-$round-relaunch"
  done
  note "ensure dump ($tag): $(grep -o 'text="[^"]*"' "$d" 2>/dev/null | head -20 | tr '\n' ' ')"
  echo "$d"
}

DUMP=$(ensure_app_home map | tail -n1)
coords=""
# The bottom tab bar is drawn after the welcome card, so the dump taken straight
# after the consent gate has no «الخريطة» in it: run 48291946398 reported a miss
# and the app stayed on the guides tab for the whole map stage. Give the bar time
# to appear, then fall back to the tab's measured position on 1080x2340
# (x=756, y=2106, read off the guides frame).
for attempt in 1 2 3; do
  for label in "الخريطة" "خريطة" "Map"; do
    if coords=$(python3 .github/scripts/lamp-tap.py "$DUMP" "$label"); then
      note "map tab found by label $label at $coords (attempt $attempt)"
      break 2
    fi
  done
  note "no map label in dump attempt $attempt; waiting for the tab bar"
  sleep 5
  adb shell timeout 20 uiautomator dump "/sdcard/uiM$attempt.xml" >/dev/null 2>&1
  adb pull "/sdcard/uiM$attempt.xml" "$OUT/egypt-map-tab-$attempt.xml" >/dev/null 2>&1
  DUMP="$OUT/egypt-map-tab-$attempt.xml"
done
if [[ -n "$coords" ]]; then
  adb shell input tap $coords
else
  note "no map label after 3 dumps; tapping the map tab at its measured position"
  adb shell input tap 756 2106
  coords="756 2106"
fi
sleep 20
shot egypt-02-map
sleep 20
shot egypt-03-map-later

adb shell timeout 20 uiautomator dump /sdcard/ui2.xml >/dev/null 2>&1
adb pull /sdcard/ui2.xml "$OUT/egypt-map.xml" >/dev/null 2>&1
note "map dump: $(grep -o 'text="[^"]*"' "$OUT/egypt-map.xml" 2>/dev/null | head -25 | tr '\n' ' ')"

adb logcat -d -v brief > "$OUT/egypt-logcat.txt" 2>&1
note "native library lines:"
grep -i -e maplibre -e UnsatisfiedLink -e "couldn't find" -e "is 32-bit" -e dlopen "$OUT/egypt-logcat.txt" | tail -25 | tee -a "$OUT/egypt-log.txt"
note "crash lines:"
grep -e AndroidRuntime -e FATAL "$OUT/egypt-logcat.txt" | tail -20 | tee -a "$OUT/egypt-log.txt"
note "done"

# ---------------------------------------------------------------- GUIDE-REGISTRATION-STAGE
# Owner request 11:45: walk the guide registration flow on the emulator with
# obviously fake data (name IKHTIBAR-TEST, licence TEST-0001, no real photo),
# photograph every step, quote the post-submit message, then check the tourist
# side does not show the guide before approval. Never approve anything.
reg_dump() {
  adb shell timeout 20 uiautomator dump /sdcard/reg.xml >/dev/null 2>&1
  adb pull /sdcard/reg.xml "$OUT/$1.xml" >/dev/null 2>&1
  echo "$OUT/$1.xml"
}
reg_tap_label() {
  local dump="$1"; shift
  local needle
  for needle in "$@"; do
    if coords=$(python3 .github/scripts/lamp-tap.py "$dump" "$needle" 2>/dev/null); then
      adb shell input tap $coords
      note "tapped «$needle» at $coords"
      return 0
    fi
  done
  note "MISS no label among: $*"
  return 1
}

if [[ -f .github/egypt-map-only.txt ]]; then
  note "map-only lane: registration and cleanup are skipped"
else
note "test profile for this run: phone $TEST_PHONE licence $TEST_LICENCE"
note "=== registration stage ==="
# Run 48274546075 reached the map and then found the launcher in the dump: the
# app had left the foreground, so the guide tab was never on screen. Runs
# 48289128299 and 48295487473 never got past the gate or the notification dialog
# at all, so every registration step ran on a screen without the form. Use the
# same interstitial handler as the map stage and only continue once «أنا مرشد»
# is really up.
D=$(ensure_app_home reg | tail -n1)
note "reg home dump: $(grep -o 'text="[^"]*"' "$D" 2>/dev/null | head -20 | tr '\n' ' ')"
if ! grep -q "أنا مرشد" "$D" 2>/dev/null; then
  note "STILL no tab bar before the registration stage; continuing anyway"
fi
# A pending profile from an earlier run must not be submitted again: that would
# leave a second row behind. Run 48302952566 checked the guides home screen, which
# never carries the pending line, missed the profile and submitted a second time.
# Open the «أنا مرشد» tab first and check what it actually shows.
SKIP_FORM=0
if coords=$(python3 .github/scripts/lamp-tap.py "$D" "أنا مرشد" 2>/dev/null); then
  adb shell input tap $coords
  note "opened «أنا مرشد» at $coords to look for an existing profile"
  sleep 6
  D=$(reg_dump egypt-reg-00b-profile-check)
  note "profile check: $(grep -o 'text="[^"]*"' "$D" 2>/dev/null | head -20 | tr '\n' ' ')"
  if grep -q "بياناتك تحت المراجعة" "$D" 2>/dev/null || grep -q "امسح ملف المرشد" "$D" 2>/dev/null; then
    note "a guide profile already exists on this account; skipping the form"
    SKIP_FORM=1
  fi
else
  note "MISS the «أنا مرشد» tab while checking for an existing profile"
fi
if [[ "$SKIP_FORM" == "0" ]]; then
D=$(reg_dump egypt-reg-00-start)
reg_tap_label "$D" "أنا مرشد" "انا مرشد" || true
sleep 6
D=$(reg_dump egypt-reg-01-guide-tab)
shot egypt-reg-01-guide-tab
note "guide tab: $(grep -o 'text="[^"]*"' "$D" 2>/dev/null | head -40 | tr '\n' ' ')"

reg_tap_label "$D" "سجّل كمرشد" "سجل كمرشد" "سجّل" "تسجيل" || true
sleep 8
D=$(reg_dump egypt-reg-02-form)
shot egypt-reg-02-form
note "form: $(grep -o 'text="[^"]*"' "$D" 2>/dev/null | head -60 | tr '\n' ' ')"
note "form fields: $(python3 .github/scripts/egypt-editfields.py "$D" 2>/dev/null | tr '\n' ' ')"
# Run 48279691472 filled the name with junk ("IKHTIBAR-TESTv500 by") and never
# moved the page: the price tap kept the focus in the name field, and the scroll
# gesture crossed that field while the keyboard was up. Fill each field from a
# fresh dump by its own coordinates, close the keyboard after each, then scroll
# along the left margin where no field sits.
clear_field() {
  adb shell input keyevent 123 >/dev/null 2>&1
  for _ in $(seq 1 40); do adb shell input keyevent 67 >/dev/null 2>&1; done
}
field_coords() {  # <dump> <index>
  python3 .github/scripts/egypt-editfields.py "$1" 2>/dev/null | sed -n "${2}p" | cut -d'|' -f1
}
fill_field() {  # <x> <y> <text> <tag>
  adb shell input tap "$1" "$2"; sleep 2
  clear_field
  adb shell input text "$3"; sleep 2
  adb shell input keyevent 4; sleep 2
  note "typed «$3» into $1,$2 ($4)"
}

D=$(reg_dump egypt-reg-03a-fields)
read -r NX NY < <(field_coords "$D" 1)
read -r PX PY < <(field_coords "$D" 2)
note "name field at ${NX:-none},${NY:-none}; price field at ${PX:-none},${PY:-none}"

if [[ -n "${NX:-}" && -n "${NY:-}" ]]; then
  fill_field "$NX" "$NY" "IKHTIBAR-TEST" name
fi
if [[ -n "${PX:-}" && -n "${PY:-}" ]]; then
  fill_field "$PX" "$PY" "500" price
fi

# Run 48284795098 sent the form with no language selected: the chips were never
# tapped after the fill rewrite, and the app answered «اختار لغة واحدة على الأقل».
# Pick two chips by their own label from a fresh dump.
D=$(reg_dump egypt-reg-03b-langs)
for lang in "عربي" "انجليزي"; do
  if coords=$(python3 .github/scripts/lamp-tap.py "$D" "$lang" 2>/dev/null); then
    adb shell input tap $coords
    note "language $lang tapped at $coords"
    sleep 1
  else
    note "MISS language $lang in $D"
  fi
done

D=$(reg_dump egypt-reg-03-filled)
shot egypt-reg-03-filled
note "filled fields: $(python3 .github/scripts/egypt-editfields.py "$D" 2>/dev/null | tr '\n' ' ')"

# Scroll from the left margin: x=20 is outside the form card, so the gesture
# cannot land in a text field.
adb shell input swipe 20 1900 20 700 400; sleep 3
adb shell input swipe 20 1900 20 700 400; sleep 3
D=$(reg_dump egypt-reg-04-scrolled)
shot egypt-reg-04-scrolled
note "scrolled form: $(grep -o 'text="[^"]*"' "$D" 2>/dev/null | head -50 | tr '\n' ' ')"
note "scrolled fields: $(python3 .github/scripts/egypt-editfields.py "$D" 2>/dev/null | tr '\n' ' ')"
# The scrolled dump of run 48281880033 lists, below the fold: «رقم رخصة المرشد
# السياحي» (من ٥ لـ١٢ رقم), «واتساب / تليفون», «نبذة عنك», three consent boxes
# and the «ابعت للمراجعة» button. Fill the licence and the phone with the fake
# values the owner approved, tick the three boxes, then send. The bio stays empty.
read -r LX LY < <(python3 .github/scripts/egypt-editfields.py "$D" 2>/dev/null | sed -n '2p' | cut -d'|' -f1)
if [[ -n "${LX:-}" && -n "${LY:-}" ]]; then
  adb shell input tap "$LX" "$LY"; sleep 2
  clear_field
  # The app wants 5-12 digits: run 48284795098 sent TEST-0001 and got
  # «رقم الرخصة لازم يكون من ٥ لـ١٢ رقم», so the fake number is digits only.
  adb shell input text "$TEST_LICENCE"; sleep 2
  adb shell input keyevent 4; sleep 2
  note "typed licence $TEST_LICENCE into $LX,$LY"
else
  note "MISS the licence field in the scrolled dump"
fi

D=$(reg_dump egypt-reg-05-licence)
note "licence fields: $(python3 .github/scripts/egypt-editfields.py "$D" 2>/dev/null | tr '\n' ' ')"
shot egypt-reg-05-licence

# Run 48291946398 got the form as far as the phone: the app answered «اكتب رقم
# تليفون نوصلك عليه.» The owner approved 01000000000 as the obvious test number.
# The scrolled form lists four fields: price, licence, phone, bio.
read -r HX HY < <(python3 .github/scripts/egypt-editfields.py "$D" 2>/dev/null | sed -n '3p' | cut -d'|' -f1)
if [[ -n "${HX:-}" && -n "${HY:-}" ]]; then
  fill_field "$HX" "$HY" "$TEST_PHONE" phone
else
  note "MISS the phone field in the scrolled dump"
fi
D=$(reg_dump egypt-reg-05b-phone)
note "phone fields: $(python3 .github/scripts/egypt-editfields.py "$D" 2>/dev/null | tr '\n' ' ')"
shot egypt-reg-05b-phone

for round in 1 2 3; do
  D=$(reg_dump "egypt-reg-06-consent-$round")
  ticked=0
  while read -r x y; do
    [[ -z "${x:-}" ]] && continue
    adb shell input tap "$x" "$y"
    note "ticked consent box at $x,$y (round $round)"
    ticked=$((ticked + 1))
    sleep 1
  done < <(python3 .github/scripts/egypt-checkboxes.py "$D")
  note "round $round ticked: $ticked"
  [[ "$ticked" == "0" ]] && break
  sleep 1
done
shot egypt-reg-06-consent

D=$(reg_dump egypt-reg-07-ready)
note "ready dump: $(grep -o 'text="[^"]*"' "$D" 2>/dev/null | head -40 | tr '\n' ' ')"
if coords=$(python3 .github/scripts/lamp-tap.py "$D" "ابعت للمراجعة" 2>/dev/null); then
  adb shell input tap $coords
  note "submitted with «ابعت للمراجعة» at $coords"
  sleep 15
  shot egypt-reg-08-after-submit
  D=$(reg_dump egypt-reg-08-after-submit)
  note "AFTER SUBMIT: $(grep -o 'text="[^"]*"' "$D" 2>/dev/null | head -60 | tr '\n' ' ')"
else
  note "MISS the submit button; dump is $D"
  shot egypt-reg-07-ready
fi

# ---------------------------------------------------------------- CLEANUP-STAGE
# Owner: delete the test row the moment it exists, never approve anything, and
# show the guide count back where it started. The pending card lives in the
# «أنا مرشد» tab. Only specific delete labels are tried: a bare «حذف» would
# match «حذف بياناتي», which wipes the account instead of the row.
fi

# The owner's step 2: a guide waiting for review must not show on the tourist
# side. Run 48302952566 deleted the profile without ever opening «المرشدين», so
# that half of the test was never photographed. Look at the list before deleting.
TG=""
for lab in "المرشدين" "المرشدون"; do
  if coords=$(python3 .github/scripts/lamp-tap.py "$D" "$lab" 2>/dev/null); then
    adb shell input tap $coords
    note "tourist side: opened «$lab» at $coords"
    sleep 8
    TG=$(reg_dump egypt-tourist-01-guides)
    shot egypt-tourist-01-guides
    note "tourist guides: $(grep -o 'text="[^"]*"' "$TG" 2>/dev/null | head -40 | tr '\n' ' ')"
    if grep -q "IKHTIBAR" "$TG" 2>/dev/null; then
      note "TOURIST SIDE SHOWS THE TEST GUIDE BEFORE APPROVAL"
    else
      note "tourist side does not list the test guide"
    fi
    break
  fi
done
[[ -z "$TG" ]] && note "could not open the tourist guides tab"

# The owner watches the counter while the row exists: hold here, then delete.
if [[ "${SUBMIT_PAUSE:-0}" != "0" ]]; then
  note "SUBMIT-AT $(date -u +%Y-%m-%dT%H:%M:%SZ) phone $TEST_PHONE licence $TEST_LICENCE"
  note "pausing ${SUBMIT_PAUSE}s before the delete so the counter can be read"
  sleep "$SUBMIT_PAUSE"
  note "pause over, deleting now"
fi

# ---------------------------------------------------------------- LOST-KEY-AFTER-REGISTER
# A guide who reinstalled the app holds no key, so the app cannot delete their profile for them and
# the deletion screen refuses to send without one. This lane proves the request path end to end on a
# real profile: register it, wipe the app data so the key is genuinely gone, then send the request by
# phone number. The guide row and the request stay on the server for the owner to read and to purge
# from the panel; this lane deletes nothing.
if [[ -f .github/egypt-lostkey-after-register.txt ]]; then
  note "=== lost-key request after a real registration ==="
  note "registered phone $TEST_PHONE licence $TEST_LICENCE"
  adb shell pm clear "$PKG" >/dev/null 2>&1
  note "app data cleared with pm clear: the guide key is gone"
  sleep 4
  adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 || true
  sleep 25
  D=$(ensure_app_home lostkey | tail -n1)
  shot egypt-lostkey2-01-home
  note "home after the wipe: $(grep -o 'text="[^"]*"' "$D" 2>/dev/null | head -20 | tr '\n' ' ')"
  # The app has to be on screen before anything is typed into it. A frame that shows the system's own
  # dialog is not the app, and the run must say so instead of reporting a miss as a result.
  if ! grep -q "حذف بياناتي" "$D" 2>/dev/null; then
    note "LOSTKEY2 FAILED: the app is not on screen after the wipe, so nothing was sent"
    echo "::error::the lost-key lane never reached the app screen"
    exit 1
  fi
  reg_tap_label "$D" "حذف بياناتي" || true
  sleep 6
  D=$(reg_dump egypt-lostkey2-02-delete-screen)
  shot egypt-lostkey2-02-delete-screen
  note "delete screen: $(grep -o 'text="[^"]*"' "$D" 2>/dev/null | head -40 | tr '\n' ' ')"
  read -r CX CY < <(python3 .github/scripts/egypt-editfields.py "$D" 2>/dev/null | sed -n '2p' | cut -d'|' -f1)
  if [[ -n "${CX:-}" && -n "${CY:-}" ]]; then
    adb shell input tap "$CX" "$CY"; sleep 2
    adb shell input text "$TEST_PHONE"; sleep 2
    adb shell input keyevent 4; sleep 2
    note "typed «$TEST_PHONE» into the contact field at $CX,$CY"
  else
    note "MISS the contact field; fields were: $(python3 .github/scripts/egypt-editfields.py "$D" 2>/dev/null | tr '\n' ' ')"
  fi
  D=$(reg_dump egypt-lostkey2-03-filled)
  shot egypt-lostkey2-03-filled
  note "filled: $(grep -o 'text="[^"]*"' "$D" 2>/dev/null | head -40 | tr '\n' ' ')"
  reg_tap_label "$D" "ابعت الطلب من غير ملف" "Send the request without the profile" || true
  sleep 15
  D=$(reg_dump egypt-lostkey2-04-after-send)
  shot egypt-lostkey2-04-after-send
  note "after send: $(grep -o 'text="[^"]*"' "$D" 2>/dev/null | head -40 | tr '\n' ' ')"
  if grep -q "الطلب اتبعت" "$D" 2>/dev/null; then
    note "REQUEST ACCEPTED (button reads «الطلب اتبعت»)"
  else
    note "REQUEST NOT CONFIRMED - read the frame"
  fi
  note "LOSTKEY2-AT $(date -u +%Y-%m-%dT%H:%M:%SZ) phone $TEST_PHONE"
  note "the guide row and the deletion request are left on the server on purpose"
  note "=== lost-key request done ==="
  exit 0
fi

note "=== cleanup stage ==="
# Run 48299278508 got the submit through: the app answered «بياناتك تحت المراجعة.
# هتظهر للسياح بعد الموافقة.» and the profile lives in the «أنا مرشد» tab behind
# the control «امسح ملف المرشد», which my first label list did not know. Open the
# tab, then delete with that control.
D=$(reg_dump egypt-clean-00-start)
if coords=$(python3 .github/scripts/lamp-tap.py "$D" "أنا مرشد" 2>/dev/null); then
  adb shell input tap $coords
  note "cleanup: opened the guide tab at $coords"
  sleep 6
fi
D=$(reg_dump egypt-clean-01-guide-tab)
shot egypt-clean-01-guide-tab
note "cleanup tab: $(grep -o 'text="[^"]*"' "$D" 2>/dev/null | head -40 | tr '\n' ' ')"
deleted=0
for lab in "امسح ملف المرشد" "حذف الطلب" "إلغاء الطلب" "سحب الطلب" "امسح الطلب" "حذف طلبي"; do
  if coords=$(python3 .github/scripts/lamp-tap.py "$D" "$lab" 2>/dev/null); then
    adb shell input tap $coords
    note "tapped «$lab» at $coords"
    sleep 4
    D=$(reg_dump egypt-clean-02-confirm)
    shot egypt-clean-02-confirm
    note "confirm dialog: $(grep -o 'text="[^"]*"' "$D" 2>/dev/null | head -30 | tr '\n' ' ')"
    for ok in "امسح الملف" "متأكد" "حذف" "موافق" "تأكيد" "نعم" "امسح"; do
      if c2=$(python3 .github/scripts/lamp-tap.py "$D" "$ok" 2>/dev/null); then
        adb shell input tap $c2
        note "confirmed the delete with «$ok» at $c2"
        deleted=1
        break
      fi
    done
    break
  fi
done
[[ "$deleted" == "0" ]] && note "no delete control on the guide tab; dump is $D"
sleep 6
D=$(reg_dump egypt-clean-03-after)
shot egypt-clean-03-after
note "after delete: $(grep -o 'text="[^"]*"' "$D" 2>/dev/null | head -40 | tr '\n' ' ')"
if grep -q "بياناتك تحت المراجعة" "$D" 2>/dev/null; then
  note "STILL pending: the profile is not deleted"
elif grep -q "سجّل كمرشد" "$D" 2>/dev/null; then
  note "profile deleted: the guide tab is back to «سجّل كمرشد»"
else
  note "profile state unclear after the delete; dump is $D"
fi
for lab in "الخريطة" "خريطة"; do
  if coords=$(python3 .github/scripts/lamp-tap.py "$D" "$lab" 2>/dev/null); then
    adb shell input tap $coords
    note "map tab tapped for the after frame at $coords"
    break
  fi
done
sleep 15
shot egypt-09-map-after-delete
note "=== cleanup stage done ==="
fi
