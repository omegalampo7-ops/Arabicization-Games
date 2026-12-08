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
    ap.add_argument("--flag", help="128x128 PNG to register as FlagIcons/<language> (square, same size as the shipped flags)")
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

    atlas = None
    flag_bytes = None
    if a.flag:
        with open(a.flag, "rb") as fh:
            flag_bytes = fh.read()
        if flag_bytes[:8] != b"\x89PNG\r\n\x1a\n":
            print("error: --flag is not a PNG", file=sys.stderr)
            return 2
        atlas_name = "assets/Flags.atlas"
        if atlas_name not in src.namelist():
            print("error: %s missing from %s" % (atlas_name, a.apk), file=sys.stderr)
            return 2
        atlas = src.read(atlas_name).decode("utf-8")
        pages = [ln for ln in atlas.splitlines() if ln.endswith(".png")]
        page = "Flags2.png"
        if page in pages:
            page = "Flags3.png"
        # A second page keeps the shipped page untouched: repacking Flags.png would move every
        # other flag's coordinates. libGDX reads pages sequentially, one header block each.
        atlas = atlas.rstrip("\n") + (
            "\n\n%s\nsize: 128, 128\nformat: RGBA8888\n"
            "filter: MipMapLinearLinear, MipMapLinearLinear\nrepeat: none\n"
            "FlagIcons/%s\n  rotate: false\n  xy: 0, 0\n  size: 128, 128\n"
            "  orig: 128, 128\n  offset: 0, 0\n  index: -1\n" % (page, a.language)
        )

    target = DIR + a.language + ".properties"
    tmp = a.out + ".tmp"
    with zipfile.ZipFile(tmp, "w", zipfile.ZIP_DEFLATED) as dst:
        for item in src.infolist():
            data = src.read(item.filename)
            if item.filename == PCT:
                data = ("\n".join(out_lines) + "\n").encode("utf-8")
            elif item.filename == target:
                data = arabic
            elif atlas is not None and item.filename == "assets/Flags.atlas":
                data = atlas.encode("utf-8")
            dst.writestr(item, data)
        if target not in src.namelist():
            dst.writestr(target, arabic)
        if flag_bytes is not None:
            # the atlas header names the page bare; the file sits next to Flags.atlas
            dst.writestr("assets/" + page, flag_bytes)
    src.close()
    shutil.move(tmp, a.out)
    print("registered %s = %s in %s" % (a.language, a.percent, PCT))
    print("wrote %s (%d keys) -> %s" % (target, len(pairs), a.out))
    if flag_bytes is not None:
        print("registered FlagIcons/%s on atlas page %s" % (a.language, page))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
