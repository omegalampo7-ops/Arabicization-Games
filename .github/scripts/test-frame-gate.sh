#!/usr/bin/env bash
# Prove the frame gate without an emulator.
#
# Run 47777835144 published an English frame whose verification had failed, and
# a missing Arabic frame left the run green. Both were holes in the gate, not in
# the capture. This test pins the behaviour: a frame that reads as the screen is
# published, a frame from another screen is not, and a missing frame is not, with
# a non-zero exit each time so a caller cannot miss it.
#
# Needs python3 with Pillow and tesseract, the same two the gate uses in CI.
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
fail=0

python3 - "$work" <<'PY'
import sys
from PIL import Image, ImageDraw
out = sys.argv[1]
def frame(name, text):
    im = Image.new("RGB", (1080, 400), (0, 0, 0))
    ImageDraw.Draw(im).text((80, 140), text, fill=(255, 255, 255), font_size=140)
    im.save(f"{out}/{name}")
frame("mods.png", "Mods")
frame("other.png", "Campaign")
PY

publish="$work/publish"
mkdir -p "$publish"

echo "== a frame that reads as the screen must be published"
if bash "$here/publish-verified-frame.sh" "$work/mods.png" "$publish/before-mods.png" '^(mods|import|browser|folder)$' >/dev/null 2>&1; then
  [[ -s "$publish/before-mods.png" ]] && echo "PASS published" || { echo "FAIL exited 0 but published nothing"; fail=1; }
else
  echo "FAIL a verifiable frame was rejected"; fail=1
fi

echo "== a frame from another screen must not be published"
if bash "$here/publish-verified-frame.sh" "$work/other.png" "$publish/after-mods.png" '^(mods|import|browser|folder)$' >/dev/null 2>&1; then
  echo "FAIL an unverifiable frame exited 0"; fail=1
else
  [[ -e "$publish/after-mods.png" ]] && { echo "FAIL an unverifiable frame reached the publish folder"; fail=1; } || echo "PASS rejected and not published"
fi

echo "== a missing frame must not be published"
if bash "$here/publish-verified-frame.sh" "$work/absent.png" "$publish/missing-mods.png" '^(mods|import|browser|folder)$' >/dev/null 2>&1; then
  echo "FAIL a missing frame exited 0"; fail=1
else
  [[ -e "$publish/missing-mods.png" ]] && { echo "FAIL a missing frame produced a file"; fail=1; } || echo "PASS missing frame rejected"
fi

echo "== the publish folder holds only what verified"
ls -1 "$publish"
[[ "$fail" -eq 0 ]] || { echo "GATE-TEST FAILED"; exit 1; }
echo "GATE-TEST PASSED"
