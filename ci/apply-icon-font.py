"""0.5.0: put the icon glyphs back into the Arabic font, and give the locale a readable name.

Two defects the emulator run found, neither of them in the bundle text:

1. Three tofu boxes on the campaign screen. The shipped font.woff is Noto Naskh Arabic only;
   it carries no icon glyphs, so every icon character inside a text string renders as a box.
   U+26A0 in campaign.rework.serpulo / save.export.needsload / save.assets.missing.info /
   asset.image.packfailed is one of them. icon.ttf (the game's own icon font) has the glyphs;
   this script copies all 138 of them into font.woff. The font is also instanced to its default
   weight, because a static font cannot be left with a stale gvar glyph count.

2. The language list showed "ar". LanguageDialog.displayNames is a hardcoded table in the game
   code with no Arabic entry, and getDisplayName falls back to the locale code. We cannot
   recompile the game, so the code itself becomes the label: assets/locales gets the line
   العربية, and the bundle is shipped under that name too. bundle_ar.properties stays in place
   so a device that already saved locale=ar keeps working.

Usage: python3 ci/apply-font-and-locales.py BASE.apk BUNDLE.visual.properties OUT.apk
"""
import sys
import zipfile

ICON_FONT = 'assets/fonts/icon.ttf'
MAIN_FONT = 'assets/fonts/font.woff'
ARABIC_LOCALE = '\u0627\u0644\u0639\u0631\u0628\u064a\u0629'
ARABIC_BUNDLE = 'assets/bundles/bundle_%s.properties' % ARABIC_LOCALE


def merged_font(icon_bytes, font_bytes):
    from fontTools.ttLib import TTFont
    from fontTools.pens.ttGlyphPen import TTGlyphPen
    from fontTools.varLib.instancer import instantiateVariableFont
    import io

    dst = TTFont(io.BytesIO(font_bytes))
    if 'fvar' in dst:
        instantiateVariableFont(dst, {a.axisTag: a.defaultValue for a in dst['fvar'].axes}, inplace=True)
    src = TTFont(io.BytesIO(icon_bytes))
    scmap, dcmap = src.getBestCmap(), dst.getBestCmap()
    todo = sorted(c for c in scmap if c not in dcmap)
    sgs, glyf, hmtx, shmtx = src.getGlyphSet(), dst['glyf'], dst['hmtx'], src['hmtx']
    order = list(dst.getGlyphOrder())
    for c in todo:
        name = 'icon%04X' % c
        pen = TTGlyphPen(sgs)
        sgs[scmap[c]].draw(pen)
        glyf[name] = pen.glyph()
        hmtx[name] = shmtx[scmap[c]]
        order.append(name)
    glyf.glyphOrder = order
    dst.setGlyphOrder(order)
    for t in dst['cmap'].tables:
        if t.isUnicode():
            for c in todo:
                t.cmap[c] = 'icon%04X' % c
    dst.flavor = 'woff'
    out = io.BytesIO()
    dst.save(out)
    return out.getvalue(), len(todo)


def main(base, bundle_path, out_path):
    bundle = open(bundle_path, 'rb').read()
    zin = zipfile.ZipFile(base)
    font, added = merged_font(zin.read(ICON_FONT), zin.read(MAIN_FONT))
    locales = zin.read('assets/locales').decode('utf-8')
    if not locales.endswith('\n'):
        locales += '\n'
    if ARABIC_LOCALE not in locales.split('\n'):
        locales += ARABIC_LOCALE + '\n'
    zout = zipfile.ZipFile(out_path, 'w', zipfile.ZIP_DEFLATED)
    for it in zin.infolist():
        data = zin.read(it.filename)
        if it.filename == 'assets/bundles/bundle_ar.properties':
            data = bundle
        elif it.filename == MAIN_FONT:
            data = font
        elif it.filename == 'assets/locales':
            data = locales.encode('utf-8')
        zi = zipfile.ZipInfo(it.filename, date_time=it.date_time)
        zi.compress_type = it.compress_type
        zi.external_attr = it.external_attr
        zout.writestr(zi, data)
    zi = zipfile.ZipInfo(ARABIC_BUNDLE, date_time=(1981, 1, 1, 1, 1, 2))
    zi.compress_type = zipfile.ZIP_DEFLATED
    zi.external_attr = 0o644 << 16
    zout.writestr(zi, bundle)
    zout.close()
    print('icon glyphs added: %d' % added)
    print('font bytes: %d' % len(font))


if __name__ == '__main__':
    main(*sys.argv[1:4])
