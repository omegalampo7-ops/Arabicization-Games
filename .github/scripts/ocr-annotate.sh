#!/usr/bin/env bash
# Read a frame with OCR and print what it says as a public check-run annotation (text only).
# The frame itself is never uploaded or embedded. Usage: ocr-annotate.sh FRAME.png LABEL
frame="$1"; label="$2"
[[ -s "$frame" ]] || { echo "::notice::ON-SCREEN OCR ${label}: no frame"; exit 0; }
if ! command -v tesseract >/dev/null 2>&1; then
  sudo apt-get update -qq >/dev/null 2>&1
  sudo apt-get install -y -qq tesseract-ocr tesseract-ocr-ara >/dev/null 2>&1 || { echo "::notice::ON-SCREEN OCR ${label}: tesseract install failed"; exit 0; }
fi
tesseract "$frame" "${frame%.png}.ocr" -l ara+eng >/dev/null 2>&1 || { echo "::notice::ON-SCREEN OCR ${label}: tesseract failed"; exit 0; }
python3 - "${frame%.png}.ocr.txt" "$label" <<'PY'
import re, sys
t = open(sys.argv[1], encoding="utf-8", errors="replace").read()
ara = len(re.findall("[\u0600-\u06FF]", t))
flat = re.sub(r"\s+", " ", t).strip()[:500].replace("%", "%25")
print(f"::notice::ON-SCREEN OCR {sys.argv[2]}: arabic_letters_read={ara} text=[{flat}]")
PY
exit 0
