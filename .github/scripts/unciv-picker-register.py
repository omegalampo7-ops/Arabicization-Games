#!/usr/bin/env python3
"""Register an Arabic language slot in Unciv's language picker.

Unciv builds its language picker from ONE asset file,
assets/jsons/translations/completionPercentages.properties (see
core/src/com/unciv/ui/components/widgets/LanguageTable.kt, which maps
Translations.percentCompleteOfLanguages, read by TranslationFileReader from
that same path). A translation file that is not listed there is never offered,
which is why the Arabic slot stayed invisible even though the game reads
assets/jsons/translations/<language>.properties for the selected language.

This script copies an Unciv APK, adds (or replaces) the Arabic properties entry
and appends the Arabic line to the percentages file. The output is unsigned;
sign it before installing.

Usage:
  unciv-picker-register.py --apk in.apk --arabic العربية.properties \
      --percent 100 --language العربية --out out-unsigned.apk
"""
import argparse
import os
import shutil
import sys
import zipfile

PCT = "assets/jsons/translations/completionPercentages.properties"
DIR = "assets/jsons/translations/"


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--apk", required=True)
    ap.add_argument("--arabic", required=True)
    ap.add_argument("--percent", default="100")
    ap.add_argument("--language", default="العربية")
    ap.add_argument("--out", required=True)
    a = ap.parse_args()

    with open(a.arabic, "rb") as fh:
        arabic = fh.read()
    if not arabic.strip():
        print("error: arabic properties file is empty", file=sys.stderr)
        return 2
    lines = [ln for ln in arabic.decode("utf-8").splitlines() if ln.strip()]
    pairs = [ln for ln in lines if "=" in ln and not ln.lstrip().startswith("#")]
    if len(pairs) < 100:
        print("error: only %d translated keys, refusing to register a slot this thin" % len(pairs),
              file=sys.stderr)
        return 2

    src = zipfile.ZipFile(a.apk)
    if PCT not in src.namelist():
        print("error: %s missing from %s" % (PCT, a.apk), file=sys.stderr)
        return 2
    pct_text = src.read(PCT).decode("utf-8")
    if any(ln.split("=")[0].strip() == a.language for ln in pct_text.splitlines() if "=" in ln):
        print("note: %s already registered in %s" % (a.language, PCT))

    entry = "%s = %s" % (a.language, a.percent)
    out_lines = []
    placed = False
    for ln in pct_text.splitlines():
        out_lines.append(ln)
        if not placed and "=" in ln and ln.split("=")[0].strip().lower() > a.language.lower():
            out_lines.insert(len(out_lines) - 1, entry)
            placed = True
    if not placed:
        out_lines.append(entry)

    target = DIR + a.language + ".properties"
    tmp = a.out + ".tmp"
    with zipfile.ZipFile(tmp, "w", zipfile.ZIP_DEFLATED) as dst:
        for item in src.infolist():
            data = src.read(item.filename)
            if item.filename == PCT:
                data = ("\n".join(out_lines) + "\n").encode("utf-8")
            elif item.filename == target:
                data = arabic
            dst.writestr(item, data)
        if target not in src.namelist():
            dst.writestr(target, arabic)
    src.close()
    shutil.move(tmp, a.out)
    print("registered %s = %s in %s" % (a.language, a.percent, PCT))
    print("wrote %s (%d keys) -> %s" % (target, len(pairs), a.out))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
