"""Put the game's icon glyphs into the shipped font.

The shipped font.woff is Noto Naskh Arabic only: 1551 codepoints, no icon glyphs. Mindustry draws
icon characters that appear inside text strings with the default font, so every one of them renders
as a tofu box. A scan of all 3496 values in the 0.4.9 bundle against that cmap found exactly one
missing character, U+26A0 WARNING SIGN, in campaign.rework.serpulo, save.export.needsload,
save.assets.missing.info and asset.image.packfailed; the icon characters that appear in code-built
labels are missing for the same reason.

icon.ttf is the game's own icon font and has 138 glyphs (137 PUA + U+26A0). This copies all of them
into font.woff. The font is also instanced to its default weight, because the variable original
cannot be saved with a correct gvar glyph count once glyphs are appended.

The game loads the default font with incremental = true, so a glyph added to the cmap is generated
on demand and needs no code change.

Usage: python3 ci/apply-icon-font.py BASE.apk BUNDLE.visual.properties OUT.apk
The bundle is only copied in unchanged; this script does not touch the locale list.
"""
import sys
import zipfile

ICON_FONT = 'assets/fonts/icon.ttf'
MAIN_FONT = 'assets/fonts/font.woff'


def merged_font(icon_bytes, font_bytes):
    import io

    from fontTools.ttLib import TTFont
    from fontTools.pens.ttGlyphPen import TTGlyphPen
    from fontTools.varLib.instancer import instantiateVariableFont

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
    zout = zipfile.ZipFile(out_path, 'w', zipfile.ZIP_DEFLATED)
    for it in zin.infolist():
        data = zin.read(it.filename)
        if it.filename == 'assets/bundles/bundle_ar.properties':
            data = bundle
        elif it.filename == MAIN_FONT:
            data = font
        zi = zipfile.ZipInfo(it.filename, date_time=it.date_time)
        zi.compress_type = it.compress_type
        zi.external_attr = it.external_attr
        zout.writestr(zi, data)
    zout.close()
    print('icon glyphs added: %d' % added)
    print('font bytes: %d' % len(font))


if __name__ == '__main__':
    main(*sys.argv[1:4])
