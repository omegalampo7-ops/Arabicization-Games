#!/usr/bin/env bash
# One question: can a guide who lost the app ask for their profile to be deleted?
#
# The app keeps the guide key in its own storage. A guide who reinstalled, changed phone or cleared
# data has no key, and before this change the deletion screen refused to send without one. This lane
# installs the build under test, opens «حذف بياناتي» from a fresh install with no profile at all,
# names a phone number, and photographs what the app says.
set -uo pipefail
cd "${GITHUB_WORKSPACE:-$(pwd)}"

OUT=${OUT:-build/demo}
PKG=com.egyptguide.app
URL=${EGYPT_URL:-https://github.com/omegalampo7-ops/egypt-guide/releases/download/emulator-test/egypt-guide-emulator.apk}
CONTACT=${CONTACT:-01000000000}
mkdir -p "$OUT"
LOG="$OUT/egypt-lostkey-log.txt"
: > "$LOG"

note() { echo "$*" | tee -a "$LOG"; }
shot() { adb exec-out screencap -p > "$OUT/$1.png" 2>/dev/null; note "frame $1"; }
dump() {
  adb shell timeout 20 uiautomator dump /sdcard/uiL.xml >/dev/null 2>&1
  adb pull /sdcard/uiL.xml "$OUT/egypt-lostkey-$1.xml" >/dev/null 2>&1
  echo "$OUT/egypt-lostkey-$1.xml"
}
labels() { grep -o 'text="[^"]*"' "$1" 2>/dev/null | head -30 | tr '\n' ' '; }
tap_label() {  # <dump> <label...>
  local d="$1"; shift
  local lab c
  for lab in "$@"; do
    if c=$(python3 .github/scripts/lamp-tap.py "$d" "$lab" 2>/dev/null); then
      adb shell input tap $c
      note "tapped «$lab» at $c"
      return 0
    fi
  done
  note "MISS no label among: $*"
  return 1
}

note "=== lost-key deletion request ==="
note "downloading $URL"
mkdir -p build
curl --fail --location --retry 3 --retry-all-errors -o build/egypt-lostkey.apk "$URL" || {
  echo "::error::the build under test could not be downloaded"; exit 1;
}
note "sha256 $(sha256sum build/egypt-lostkey.apk | cut -d' ' -f1)"

adb shell am force-stop com.google.android.gms || true
sleep 5
adb uninstall "$PKG" >/dev/null 2>&1 || true
adb install -r -d build/egypt-lostkey.apk 2>&1 | tail -2 | tee -a "$LOG"
adb shell dumpsys package "$PKG" | grep -m2 -E "versionName|codePath" | tee -a "$LOG"
adb shell am force-stop "$PKG" >/dev/null 2>&1 || true
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 || true
sleep 25

D=$(dump 01-launch)
shot egypt-lostkey-01-launch
note "launch: $(labels "$D")"

# The consent gate, the language dialog and the notification dialog can come up in any order.
for round in 1 2 3 4 5; do
  if grep -q "قبل ما تبدأ" "$D" 2>/dev/null; then
    while read -r x y; do
      [[ -z "${x:-}" ]] && continue
      adb shell input tap "$x" "$y"
      note "consent box at $x,$y"
      sleep 1
    done < <(python3 .github/scripts/egypt-checkboxes.py "$D")
    tap_label "$D" "أوافق وأبدأ" "موافق، يلا نبدأ" "موافق وأبدأ" || true
    sleep 12
  elif grep -q "Language / اللغة" "$D" 2>/dev/null; then
    tap_label "$D" "العربية  (ar)" "العربية (ar)" "العربية" || true
    sleep 2
    D2=$(dump "0$round-lang")
    tap_label "$D2" "OK" || true
    sleep 8
  elif grep -q "send you notifications" "$D" 2>/dev/null; then
    tap_label "$D" "Don’t allow" "Don't allow" || true
    sleep 4
  else
    break
  fi
  D=$(dump "0$round-after")
  note "round $round: $(labels "$D")"
done

# «حذف بياناتي» sits at the bottom of the guides tab on a fresh install.
tap_label "$D" "حذف بياناتي" || true
sleep 6
D=$(dump 02-delete-screen)
shot egypt-lostkey-02-delete-screen
note "delete screen: $(labels "$D")"

read -r CX CY < <(python3 .github/scripts/egypt-editfields.py "$D" 2>/dev/null | sed -n '2p' | cut -d'|' -f1)
if [[ -n "${CX:-}" && -n "${CY:-}" ]]; then
  adb shell input tap "$CX" "$CY"; sleep 2
  adb shell input text "$CONTACT"; sleep 2
  adb shell input keyevent 4; sleep 2
  note "typed «$CONTACT» into the contact field at $CX,$CY"
else
  note "MISS the contact field; fields were: $(python3 .github/scripts/egypt-editfields.py "$D" 2>/dev/null | tr '\n' ' ')"
fi

D=$(dump 03-filled)
shot egypt-lostkey-03-filled
note "filled: $(labels "$D")"
tap_label "$D" "ابعت الطلب من غير ملف" "Send the request without the profile" || true
sleep 12
D=$(dump 04-after-send)
shot egypt-lostkey-04-after-send
note "after send: $(labels "$D")"
if grep -q "تم استلام طلبك" "$D" 2>/dev/null; then
  note "REQUEST ACCEPTED by the app"
elif grep -q "الطلب اتبعت" "$D" 2>/dev/null; then
  note "REQUEST ACCEPTED (button state)"
else
  note "REQUEST NOT CONFIRMED - read the frame"
fi
note "=== lost-key deletion request done ==="
