#!/usr/bin/env python3
"""Patch an upstream Pixel Wheels checkout so it can render Arabic.

Three things have to change in the game itself, not in an injected APK:

1. PoParser keeps a whitelist of plural expressions. Arabic's six-form rule is
   not in it, so the game logs "Failed to parse ar.po: Unknown plural
   expression" and falls back to English (run 48180982841 proved exactly that).
2. languages.xml has no Arabic entry, so the game has no font set to draw
   Arabic with. Amiri (OFL) is copied in and registered as its own font set.
3. ar.po: the real catalogue when fixtures/pixelwheels/ar.po exists, otherwise
   a structure proof that puts the shaped word "العربية" plus an index on every
   string. The proof is for looking at glyphs, never for shipping.

Usage: pixelwheels-ar-patch.py <path-to-pixelwheels-checkout>
"""
import re
import shutil
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import arabic_pfb  # noqa: E402  (same directory)

ARABIC_EXPR = "n==0?0:n==1?1:n==2?2:n%100>=3&&n%100<=10?3:n%100>=11&&n%100<=99?4:5"
WORD = "\u0627\u0644\u0639\u0631\u0628\u064a\u0629"  # العربية


def patch_plural_expression(root: Path) -> None:
    path = root / "core/src/com/agateau/translations/PoParser.java"
    text = path.read_text()
    anchor = '        sPluralExpressionByString.put("0", n -> 0);'
    if ARABIC_EXPR in text:
        print("plural expression already registered")
        return
    if anchor not in text:
        raise SystemExit("PoParser anchor not found; upstream moved it")
    block = (
        "        // Arabic: zero, one, two, few (3-10), many (11-99), other\n"
        "        sPluralExpressionByString.put(\n"
        '                "' + ARABIC_EXPR + '",\n'
        "                n ->\n"
        "                        n == 0 ? 0\n"
        "                                : n == 1 ? 1\n"
        "                                        : n == 2 ? 2\n"
        "                                                : n % 100 >= 3 && n % 100 <= 10\n"
        "                                                        ? 3\n"
        "                                                        : n % 100 >= 11 && n % 100 <= 99 ? 4 : 5);\n"
    )
    path.write_text(text.replace(anchor, block + anchor, 1))
    print("registered the Arabic plural expression")


def patch_languages(root: Path, font_name: str) -> None:
    path = root / "android/assets/ui/languages.xml"
    text = path.read_text()
    if 'id="ar"' in text:
        print("Arabic language entry already present")
        return
    block = (
        '    <Language id="ar" name="' + arabic_pfb.shape("\u0627\u0644\u0639\u0631\u0628\u064a\u0629") + '" fontSet="arabic"/>\n\n'
        '    <FontSet id="arabic"\n'
        '        defaultFontName="' + font_name + '"\n'
        '        defaultBoldFontName="' + font_name + '"\n'
        '        defaultFontSize="24"\n\n'
        '        titleFontName="' + font_name + '"\n'
        '        titleFontSize="34"\n\n'
        '        hudFontName="' + font_name + '"\n'
        '    />\n\n'
    )
    anchor = '    <FontSet id="xolonium-kwajong"'
    if anchor not in text:
        raise SystemExit("languages.xml anchor not found; upstream moved it")
    path.write_text(text.replace(anchor, block + anchor, 1))
    print("registered the Arabic language and its font set")


def install_font(root: Path) -> str:
    source = Path(__file__).resolve().parents[2] / "app/src/main/assets/fonts/Amiri-Regular.ttf"
    license_source = Path(__file__).resolve().parents[2] / "app/src/main/assets/fonts/licenses/OFL-amiri.txt"
    if not source.is_file():
        raise SystemExit("Amiri-Regular.ttf is missing from app/src/main/assets/fonts")
    shutil.copyfile(source, root / "android/assets/fonts/Amiri-Regular.ttf")
    shutil.copyfile(license_source, root / "android/assets/fonts/OFL-amiri.txt")
    print("copied Amiri and its OFL licence into the game assets")
    return "Amiri-Regular.ttf"


def build_catalogue(root: Path) -> str:
    """Real catalogue if we have one, otherwise a glyph-proof catalogue."""
    real = Path(__file__).resolve().parents[2] / "fixtures/pixelwheels/ar.po"
    target = root / "android/assets/po/ar.po"
    if real.is_file():
        shutil.copyfile(real, target)
        print("installed the hand-written catalogue from fixtures/pixelwheels/ar.po")
        return "real"

    template = (root / "android/assets/po/de.po").read_text()
    header = (
        'msgid ""\nmsgstr ""\n'
        '"Content-Type: text/plain; charset=UTF-8\\n"\n'
        '"Language: ar\\n"\n'
        '"Plural-Forms: nplurals=6; plural=' + ARABIC_EXPR + ';\\n"\n'
    )
    entries, index = [], 0
    for block in re.split(r"\n\n+", template):
        msgid = re.search(r'^msgid "((?:[^"\\]|\\.)*)"', block, re.M)
        if not msgid or not msgid.group(1):
            continue
        index += 1
        value = arabic_pfb.shape(WORD) + " " + str(index)
        lines = []
        context = re.search(r'^msgctxt "((?:[^"\\]|\\.)*)"', block, re.M)
        if context:
            lines.append('msgctxt "%s"' % context.group(1))
        lines.append('msgid "%s"' % msgid.group(1))
        plural = re.search(r'^msgid_plural "((?:[^"\\]|\\.)*)"', block, re.M)
        if plural:
            lines.append('msgid_plural "%s"' % plural.group(1))
            lines.extend('msgstr[%d] "%s"' % (i, value) for i in range(6))
        else:
            lines.append('msgstr "%s"' % value)
        entries.append("\n".join(lines))
    target.write_text(header + "\n" + "\n\n".join(entries) + "\n")
    print("wrote a glyph-proof ar.po with %d entries (not a translation)" % index)
    return "proof"


def main(argv):
    if len(argv) != 1:
        raise SystemExit(__doc__)
    root = Path(argv[0]).resolve()
    patch_plural_expression(root)
    font = install_font(root)
    patch_languages(root, font)
    kind = build_catalogue(root)
    print("PIXELWHEELS-AR-PATCH catalogue=%s font=%s" % (kind, font))


if __name__ == "__main__":
    main(sys.argv[1:])
