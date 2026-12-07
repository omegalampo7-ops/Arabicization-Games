#!/usr/bin/env bash
# Read a game menu screenshot and report where a printed label sits.
#
# Mindustry draws its menu on a libGDX surface, so uiautomator cannot see the
# buttons and every tour step carries a coordinate measured once by hand. This
# prints the centre of a label found by tesseract, as "x y", for screens whose
# labels OCR cleanly; and it is the verifier used on a captured frame, to prove
# the frame really is the screen it is about to be published as.
#
# Usage: find-menu-tile.sh <screenshot.png> <label-regex>
#   The regex is matched case-insensitively against each OCR word, so `^mods$`
#   finds the Mods tile and does not match "mods" inside a sentence.
# Exits 1 with no output when no word matches, so an empty result can never be
# read as a pass.
set -uo pipefail

shot="${1:?screenshot path required}"
label="${2:?label regex required}"
# Third argument: tesseract language list. Arabic screens need ara+eng.
lang="${3:-eng}"
[[ -s "$shot" ]] || exit 1

packages="tesseract-ocr"
[[ "$lang" == *ara* ]] && packages="$packages tesseract-ocr-ara"
if ! command -v tesseract >/dev/null 2>&1 || ! tesseract --list-langs 2>/dev/null | grep -qx "${lang%%+*}"; then
  # Same install path the screenshot OCR uses; the runner image has no tesseract.
  sudo apt-get update -qq >/dev/null 2>&1 || true
  # shellcheck disable=SC2086
  sudo apt-get install -y -qq $packages >/dev/null 2>&1 || exit 1
fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
tesseract "$shot" "$work/ocr" -l "$lang" tsv >/dev/null 2>&1 || exit 1
[[ -s "$work/ocr.tsv" ]] || exit 1

hits="$(awk -F'\t' -v pat="$label" '
  BEGIN { pat = tolower(pat) }
  NR > 1 && NF >= 12 {
    word = $12
    if (word == "" || word == " ") next
    # Low-confidence noise is what turns a label match into a wrong tap.
    if (($11 + 0) < 40) next
    if (tolower(word) !~ pat) next
    printf "%d %d\n", $7 + int($9 / 2), $8 + int($10 / 2)
    exit
  }
' "$work/ocr.tsv")"

[[ -n "$hits" ]] || exit 1
printf '%s\n' "$hits"
