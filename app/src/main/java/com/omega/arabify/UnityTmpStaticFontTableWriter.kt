package com.omega.arabify

import java.nio.ByteBuffer
import java.nio.ByteOrder

/**
 * Splice writer for the static/dynamic TMP_FontAsset tables read by
 * [UnityTmpStaticFontTables].
 *
 * Stage 4b deliberately touches only the two tables that a new Arabic glyph
 * needs: the glyph table and the character table. Everything else in the
 * payload - atlas geometry, rect pools, feature records, weight arrays, style
 * block, legacy FaceInfo - is copied through byte for byte. Atlas pages and
 * the rect pools are stage 4d's problem; until then a writer that silently
 * re-derived an unmeasured region would be a guess.
 *
 * Refusals: duplicate glyph index, duplicate unicode, an unresolvable mode
 * offset, or a table shape the reader would not accept again.
 */
internal object UnityTmpStaticFontTableWriter {

    /**
     * Returns a new payload with [glyphs] and [characters] appended to their
     * tables, or null when the result would not read back cleanly.
     */
    fun appendGlyphsAndCharacters(
        payload: ByteArray,
        tables: UnityTmpStaticFontTables.Tables,
        longIds: Boolean,
        glyphs: List<UnityTmpStaticFontTables.Glyph>,
        characters: List<UnityTmpStaticFontTables.Character>,
    ): ByteArray? {
        if (glyphs.isEmpty() && characters.isEmpty()) return payload.copyOf()
        if (tables.endOffset != payload.size) return null

        val existingGlyphIndexes = tables.glyphs.mapTo(HashSet()) { it.index }
        if (glyphs.any { it.index in existingGlyphIndexes }) return null
        if (glyphs.map { it.index }.toSet().size != glyphs.size) return null

        val existingUnicodes = tables.characters.mapTo(HashSet()) { it.unicode }
        if (characters.any { it.unicode in existingUnicodes }) return null
        if (characters.map { it.unicode }.toSet().size != characters.size) return null
        if (characters.any { it.glyphIndex !in existingGlyphIndexes &&
                glyphs.none { added -> added.index == it.glyphIndex } }
        ) {
            return null
        }
        if (glyphs.any { it.index > 0xFFFFFFFFL } ||
            characters.any { it.unicode !in 0..0x10FFFF }
        ) {
            return null
        }

        val order = ByteOrder.LITTLE_ENDIAN
        val glyphCountOffset = tables.glyphTableOffset - 4
        val characterCountOffset = tables.characterTableOffset - 4
        val oldGlyphEnd = tables.characterTableOffset - 4
        val oldCharacterEnd = tables.characterTableOffset +
            tables.characters.size * UnityTmpStaticFontTables.CHARACTER_RECORD_BYTES
        if (glyphCountOffset < 0 || characterCountOffset < 0 ||
            oldGlyphEnd < tables.glyphTableOffset || oldCharacterEnd > tables.endOffset
        ) {
            return null
        }

        val glyphBytes = ByteArray(glyphs.size * UnityTmpStaticFontTables.GLYPH_RECORD_BYTES)
        val glyphBuffer = ByteBuffer.wrap(glyphBytes).order(order)
        glyphs.forEach { glyph ->
            glyphBuffer.putInt(glyph.index.toInt())
            glyphBuffer.putFloat(glyph.width)
            glyphBuffer.putFloat(glyph.height)
            glyphBuffer.putFloat(glyph.bearingX)
            glyphBuffer.putFloat(glyph.bearingY)
            glyphBuffer.putFloat(glyph.advance)
            glyphBuffer.putInt(glyph.rectX)
            glyphBuffer.putInt(glyph.rectY)
            glyphBuffer.putInt(glyph.rectWidth)
            glyphBuffer.putInt(glyph.rectHeight)
            glyphBuffer.putFloat(glyph.scale)
            glyphBuffer.putInt(glyph.atlasIndex)
            glyphBuffer.putInt(glyph.classDefinitionType)
        }
        val characterBytes = ByteArray(
            characters.size * UnityTmpStaticFontTables.CHARACTER_RECORD_BYTES
        )
        val characterBuffer = ByteBuffer.wrap(characterBytes).order(order)
        characters.forEach { character ->
            characterBuffer.putInt(character.elementType)
            characterBuffer.putInt(character.unicode)
            characterBuffer.putInt(character.glyphIndex.toInt())
            characterBuffer.putFloat(character.scale)
        }

        val head = payload.copyOfRange(0, glyphCountOffset)
        val body = payload.copyOfRange(glyphCountOffset, oldGlyphEnd)
        val charactersOld = payload.copyOfRange(characterCountOffset, oldCharacterEnd)
        val tail = payload.copyOfRange(oldCharacterEnd, payload.size)

        val out = java.io.ByteArrayOutputStream(
            payload.size + glyphBytes.size + characterBytes.size
        )
        out.write(head)
        val newGlyphCount = ByteBuffer.allocate(4).order(order)
            .putInt(tables.glyphs.size + glyphs.size).array()
        out.write(newGlyphCount)
        out.write(body, 4, body.size - 4) // existing glyph records only
        out.write(glyphBytes)
        val newCharacterCount = ByteBuffer.allocate(4).order(order)
            .putInt(tables.characters.size + characters.size).array()
        out.write(newCharacterCount)
        out.write(charactersOld, 4, charactersOld.size - 4) // existing character records
        out.write(characterBytes)
        out.write(tail)

        val result = out.toByteArray()
        // Read back: the result must parse cleanly with the new counts, or
        // nothing is returned. No half-written asset ever leaves this writer.
        val readBack = UnityTmpStaticFontTables.parse(result, tables.modeOffset, longIds)
            ?: return null
        if (readBack.glyphs.size != tables.glyphs.size + glyphs.size) return null
        if (readBack.characters.size != tables.characters.size + characters.size) return null
        if (readBack.endOffset != result.size) return null
        return result
    }

}
