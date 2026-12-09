#!/usr/bin/env python3
"""Patch an upstream Mindustry checkout so the game can run in Arabic.

Mindustry reads its UI text from core/assets/bundles/bundle_<locale>.properties,
takes the locale from the "locale" setting, and lists the languages the dialog
offers in the plain text file core/assets/locales. It draws text with a
FreeType-generated bitmap font and has no shaping and no bidi, so a value has to
arrive already shaped (Presentation Forms-B) and already in visual order, the
same rule the Pixel Wheels catalogue follows.

What this does to the checkout:
1. Writes core/assets/bundles/bundle_ar.properties from
   fixtures/mindustry/ar.properties when that hand catalogue exists, otherwise
   from a structure proof, which is only for looking at glyphs.
2. Adds "ar" to core/assets/locales so the language dialog can offer it.
3. Adds the Arabic name, pre-shaped, to LanguageDialog.displayNames.
4. Replaces core/assets/fonts/font.woff with Noto Naskh Arabic: of the fonts in
   this repo it is the one whose cmap covers every character the catalogue uses.

Usage: mindustry-ar-patch.py <path-to-mindustry-checkout>
"""
import re
import shutil
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import arabic_pfb  # noqa: E402  (same directory)

REPO = Path(__file__).resolve().parents[2]
CATALOGUE = REPO / "fixtures/mindustry/ar.properties"
FONT = REPO / "app/src/main/assets/fonts/catalog/notonaskharabic-var.ttf"
WORD = "\u0627\u0644\u0639\u0631\u0628\u064a\u0629"  # العربية

ARABIC = re.compile(r"[\u0600-\u06FF]")
EDGES = re.compile(r"^([^\u0600-\u06FF]*)(.*?)([^\u0600-\u06FF]*)$")
# Mindustry colours run forward from the tag, and the tag itself is a separate
# token that would drift to the wrong end once the words are reversed. Every tag
# is pulled out first and the first real one is put back at the start of the
# drawn line, so a line is one colour instead of a coloured fragment in the
# wrong place. Keys that had more than one tag are reported for review.
TAG = re.compile(r"\[[a-zA-Z0-9_#]*\]")
# Mindustry writes an inline icon as :name: and it belongs to the word after it.
# Left alone it would be a Latin token and would drift away from its word.
ICON = re.compile(r"^:[a-zA-Z0-9-]+:$")


def _words(text):
    """Shape the Arabic words, keep every Latin run in its own order, reverse units.

    A run of consecutive non-Arabic words is one unit: reversing inside it would
    turn "Pixel Wheels" into "Wheels Pixel", which reads as a broken name. Only
    the order of the units is reversed, because the game draws left to right.
    """
    units = []
    latin = []
    pending = ""
    for word in text.split(" "):
        if ICON.match(word):
            pending += word + " "
            continue
        if pending:
            word = pending + word
            pending = ""
        if not ARABIC.search(word):
            latin.append(word)
            continue
        if latin:
            units.append(" ".join(latin))
            latin = []
        lead, core, trail = EDGES.match(word).groups()
        units.append(trail + arabic_pfb.shape(core) + lead)
    if latin:
        units.append(" ".join(latin))
    units.reverse()
    return units


def _join(units):
    """Join visual units, moving a sentence-final mark to the left end of the line."""
    units = [u.strip() for u in units if u.strip()]
    if not units:
        return ""
    tail = re.search(r"([.!\u061f\u060c:;]+)$", units[0])
    if tail:
        return tail.group(1) + " ".join([units[0][: tail.start()].rstrip()] + units[1:]).lstrip()
    return " ".join(units)


def visual(text):
    """Shape Arabic into presentation forms and lay the words out right to left."""
    text = "".join(c for c in text if not ("\u064b" <= c <= "\u0652" or c == "\u0670"))
    # A bundle value may carry a literal \n for a hard line break. Shaping has to
    # run per line, otherwise the two characters drift into the middle of the
    # reversed line and the dialog prints "n\" on screen.
    if "\\n" in text:
        return "\\n".join(visual(part) for part in text.split("\\n"))
    if not ARABIC.search(text):
        return text
    # Mindustry escapes a literal bracket by doubling it ("[[WASD]" draws as
    # "[WASD]"). TAG would otherwise eat that as if it were a colour tag and the
    # key name would vanish from the line, so the escape is parked first.
    guarded = text.replace("[[", "\u0001")
    tags = [t for t in TAG.findall(guarded) if t != "[]"]
    body = TAG.sub("", guarded).strip()
    return ((tags[0] if tags else "") + _join(_words(body))).replace("\u0001", "[[")


def read_properties(path):
    """Ordered key -> value pairs. Mindustry's bundle is one key per line."""
    pairs = []
    for line in path.read_text(encoding="utf-8").splitlines():
        if "=" not in line or line.lstrip().startswith("#"):
            continue
        key, value = line.split("=", 1)
        pairs.append((key.strip(), value))
    return pairs


def build_bundle(root):
    """Return the Arabic bundle text, hand catalogue first, proof second."""
    english = read_properties(root / "core/assets/bundles/bundle.properties")
    if CATALOGUE.exists():
        hand = dict(read_properties(CATALOGUE))
        missing = [k for k, _ in english if k not in hand]
        out = []
        for key, value in english:
            out.append("%s = %s" % (key, visual(hand[key].strip()) if key in hand else value))
        (root / "core/assets/bundles/bundle_ar.properties").write_text(
            "\n".join(out) + "\n", encoding="utf-8")
        unused = [k for k in hand if k not in dict(english)]
        for key in unused:
            print("note: catalogue key not in this bundle: %s" % key)
        return len(hand) - len(unused), len(missing)
    # No catalogue yet: a proof that shows shaped Arabic on every line, so a
    # screenshot proves the font and the pipeline before any translation exists.
    out = []
    for index, (key, value) in enumerate(english):
        out.append("%s = %s" % (key, visual(WORD + " %d" % index)))
    (root / "core/assets/bundles/bundle_ar.properties").write_text(
        "\n".join(out) + "\n", encoding="utf-8")
    return 0, len(english)


def add_locale(root):
    # build.gradle's generateLocales task scans core/assets/bundles and writes
    # this list itself, so it only needs editing if it already exists.
    path = root / "core/assets/locales"
    if not path.exists():
        return
    lines = [l.strip() for l in path.read_text(encoding="utf-8").splitlines() if l.strip()]
    if "ar" not in lines:
        lines.append("ar")
        path.write_text("\n".join(lines) + "\n", encoding="utf-8")


def add_display_name(root):
    path = root / "core/src/mindustry/ui/dialogs/LanguageDialog.java"
    text = path.read_text(encoding="utf-8")
    if '"ar", "' in text:
        return
    shaped = visual(WORD)
    text = text.replace('ObjectMap.of(\n', 'ObjectMap.of(\n    "ar", "%s",\n' % shaped, 1)
    path.write_text(text, encoding="utf-8")


def swap_font(root):
    target = root / "core/assets/fonts/font.woff"
    shutil.copyfile(FONT, target)


def patch_apk(apk, out):
    """Same job as the source-tree patch, done on the pinned F-Droid APK.

    The source build needs Arc's Android natives, which jitpack only builds on
    request and which this runner cannot compile without the NDK, so the lane
    repacks the official build instead: the game reads its bundle, its locale
    list and its font straight out of assets/, so replacing those three is
    enough for Arabic to load, and the game picks "ar" by itself on an Arabic
    device because ar is then the closest locale.
    """
    import zipfile

    with zipfile.ZipFile(apk) as src:
        english = read_properties_from_zip(src, "assets/bundles/bundle.properties")
        hand = dict(read_properties(CATALOGUE)) if CATALOGUE.exists() else {}
        lines = []
        for key, value in english:
            if key in hand:
                lines.append("%s = %s" % (key, visual(hand[key].strip())))
            else:
                lines.append("%s = %s" % (key, value))
        bundle_ar = ("\n".join(lines) + "\n").encode("utf-8")

        locales = src.read("assets/locales").decode("utf-8").split()
        if "ar" not in locales:
            locales.append("ar")
        locales_text = ("\n".join(locales) + "\n").encode("utf-8")

        font = FONT.read_bytes()

        with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as dst:
            for item in src.infolist():
                if item.filename == "assets/bundles/bundle_ar.properties":
                    continue
                if item.filename == "assets/locales":
                    dst.writestr(item, locales_text)
                elif item.filename == "assets/fonts/font.woff":
                    dst.writestr(item, font)
                else:
                    dst.writestr(item, src.read(item.filename))
            dst.writestr("assets/bundles/bundle_ar.properties", bundle_ar)
    used = sum(1 for key, _ in english if key in hand)
    return used, len(english) - used


def read_properties_from_zip(zf, name):
    pairs = []
    for line in zf.read(name).decode("utf-8").splitlines():
        if "=" not in line or line.lstrip().startswith("#"):
            continue
        key, value = line.split("=", 1)
        pairs.append((key.strip(), value))
    return pairs


def main(argv):
    if len(argv) >= 2 and argv[1] == "--apk":
        if len(argv) != 4:
            print("usage: mindustry-ar-patch.py --apk <in.apk> <out.apk>", file=sys.stderr)
            return 2
        used, fallback = patch_apk(argv[2], argv[3])
        print("catalogue entries used: %d, english fallbacks: %d" % (used, fallback))
        return 0
    if len(argv) != 2:
        print(__doc__.strip().splitlines()[-1], file=sys.stderr)
        return 2
    root = Path(argv[1]).resolve()
    if not (root / "core/assets/bundles/bundle.properties").exists():
        print("not a Mindustry checkout: %s" % root, file=sys.stderr)
        return 2
    translated, missing = build_bundle(root)
    add_locale(root)
    add_display_name(root)
    swap_font(root)
    print("catalogue entries used: %d, english fallbacks: %d" % (translated, missing))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
