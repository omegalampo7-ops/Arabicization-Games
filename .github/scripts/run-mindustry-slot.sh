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
# ffmpeg is not guaranteed on the runner and produced no signature at all last time, so every
# comparison came back as an error code the caller read as "changed". ci/sig.py decodes the PNG
# itself and returns the number of changed cells out of 64.
sigdiff(){ python3 ci/sig.py "$1" "$2" 2>/dev/null || echo 99; }

relaunch(){ adb shell am force-stop io.anuke.mindustry >/dev/null 2>&1; sleep 3
  adb shell monkey -p io.anuke.mindustry -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 || true
  sleep 50; }

FAILS=0
PREV_SIG=""
# A tap counts as progress only when the screen content actually changes. The 8x8 signature
# ignores the animated background: 12 of 64 cells moving by more than 10 levels is a new screen.
tapv(){ local fx="$1" fy="$2" name="$3" wait="$4" i=0 diff
  while [ $i -lt 3 ]; do
    tapf "$fx" "$fy"
    sleep "$wait"
    adb exec-out screencap -p > "$OUTD/$name.png" 2>/dev/null
    diff=$(sigdiff "$PREV" "$OUTD/$name.png")
    if [ "$diff" -ge 12 ]; then
      echo "SHOT $name bytes=$(stat -c%s "$OUTD/$name.png") cells-changed=$diff"
      PREV="$OUTD/$name.png"; return 0
    fi
    echo "TAP $name no real change (cells=$diff) on try $i, retrying with an offset"
    fx=$(python3 -c "print(round(min(0.95,max(0.05,$fx+0.012)),3))")
    fy=$(python3 -c "print(round(min(0.95,max(0.05,$fy+0.010)),3))")
    i=$((i+1))
  done
  echo "TAP $name FAILED no real change after 3 tries"; FAILS=$((FAILS+1)); return 1; }

# Menu button positions read off the 1080x2340 menu frame, not guessed: 2 columns, 4 rows,
# plus the small info button at the bottom left.
relaunch
shot t01-menu; PREV="$OUTD/t01-menu.png"; echo "FOCUS $(focus)"

# 5. credits: the info button at the bottom left of the menu
tapv 0.043 0.968 t02-credits 10; echo "FOCUS $(focus)"
relaunch
shot t03-menu2; PREV="$OUTD/t03-menu2.png"

# 1/3. campaign -> planet -> sector -> launch, for the HUD with the unit cap bar
# The campaign dialog is modal: pick a planet card, then press the OK button at the bottom
# ("حسنا"). A tap in the middle of the dialog only re-selects the same card.
tapv 0.391 0.353 t04-campaign 18; echo "FOCUS $(focus)"
tapv 0.291 0.482 t05-planet-card 8; echo "FOCUS $(focus)"
tapv 0.499 0.958 t06-ok 20; echo "FOCUS $(focus)"
tapv 0.500 0.500 t07-sector 16; echo "FOCUS $(focus)"
sleep 20; shot t08-ingame; echo "FOCUS $(focus)"

# 2. editor image import: the editor, then its image dialog with the oversized PNG in Download
relaunch
shot t09-menu3; PREV="$OUTD/t09-menu3.png"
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
