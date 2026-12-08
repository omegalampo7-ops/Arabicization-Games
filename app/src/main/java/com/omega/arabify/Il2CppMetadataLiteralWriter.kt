package com.omega.arabify

import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder

/**
 * Writer for the string literals inside a Unity IL2CPP `global-metadata.dat`.
 *
 * Measured on a real Unity 6000.4.2f1 IL2CPP game (metadata v39, 8,637,956
 * bytes): after the sanity magic 0xFAB11BAF and the format version the header
 * is a table of sections where every section is THREE little-endian int32
 * fields - offset, size, count - contiguous, 4-byte aligned, with the chain
 * ending exactly at the file size (31 sections, zero padding violations on
 * that file). Section 0 is the literal offset table (4-byte blob-relative
 * offsets, one per literal) and section 1 is the literal data blob (raw
 * concatenated bytes, no terminator).
 *
 * The writer rebuilds the blob, recomputes the offset table, updates the
 * blob's size field, then shifts every later section by the size delta while
 * restoring 4-byte alignment with zero padding. Literal counts never change,
 * so no literal index, metadata usage or token is disturbed. Every invariant
 * is re-verified on the produced bytes; anything unexpected returns null and
 * the caller keeps the original file untouched.
 *
 * Scope: v39 only. The classic geometry (8-byte length/index entries) is not
 * written yet, and this writer makes no claim about on-device rendering.
 */
internal object Il2CppMetadataLiteralWriter {

    internal const val MAGIC = 0xFAB11BAFL
    internal const val SUPPORTED_VERSION = 39
    private const val ALIGN = 4
    private const val MAX_SECTIONS = 256
    private const val MAX_LITERALS = 2_000_000
    private const val MAX_GROWTH_BYTES = 16L * 1024L * 1024L
    private const val MAX_LITERAL_TEXT = 120

    internal data class Section(
        val headerOffset: Int,
        val offset: Int,
        val size: Int,
        val count: Int,
    )

    internal data class Result(
        val bytes: ByteArray,
        val metadataVersion: Int,
        val literalCount: Int,
        val literalsReplaced: Int,
        val blobDelta: Int,
        val sectionsShifted: Int,
    )

    /** Parses the section table; null when any invariant does not hold. */
    internal fun sections(bytes: ByteArray): List<Section>? {
        if (bytes.size < 8 + 3 * 12) return null
        val buffer = ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN)
        if ((buffer.getInt(0).toLong() and 0xFFFFFFFFL) != MAGIC) return null
        val result = ArrayList<Section>()
        var position = 8
        var previousEnd = -1
        while (position + 12 <= bytes.size && result.size < MAX_SECTIONS) {
            val offset = buffer.getInt(position)
            val size = buffer.getInt(position + 4)
            val count = buffer.getInt(position + 8)
            if (offset <= 0 || size < 0 || offset.toLong() + size > bytes.size) break
            if (previousEnd >= 0) {
                if (offset % ALIGN != 0) return null
                // Padding is measured from the ALIGNED end of the previous section: a section
                // whose size is not a multiple of 4 (the literal blob) ends mid-word, so the gap
                // to the next aligned start can be up to ALIGN-1 bytes beyond the aligned end.
                // Measuring from the raw end rejected the writer's own valid output.
                val padding = offset - align(previousEnd)
                if (padding < 0 || padding >= ALIGN) return null
            }
            result += Section(position, offset, size, count)
            previousEnd = offset + size
            position += 12
        }
        if (result.size < 3) return null
        if (previousEnd != bytes.size) return null
        // The section table is the whole header: section 0 starts right after it.
        if (result[0].offset != 8 + 12 * result.size) return null
        if (result[1].offset != result[0].offset + result[0].size) return null
        return result
    }

    /** Literal start offsets inside the blob, or null when the table is unusable. */
    internal fun literalOffsets(bytes: ByteArray, sections: List<Section>): IntArray? {
        val table = sections[0]
        val blob = sections[1]
        if (table.size % 4 != 0) return null
        val count = table.size / 4
        if (count !in 1..MAX_LITERALS) return null
        if (table.count != count) return null
        val buffer = ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN)
        val offsets = IntArray(count)
        var previous = -1
        for (index in 0 until count) {
            val value = buffer.getInt(table.offset + index * 4)
            if (value < 0 || value > blob.size) return null
            if (value < previous) return null
            if (index == 0 && value != 0) return null
            offsets[index] = value
            previous = value
        }
        return offsets
    }

    internal fun literalText(
        bytes: ByteArray,
        sections: List<Section>,
        offsets: IntArray,
        index: Int,
    ): String? {
        if (index !in offsets.indices) return null
        val blob = sections[1]
        val start = offsets[index]
        val end = if (index + 1 < offsets.size) offsets[index + 1] else blob.size
        if (end < start || end > blob.size) return null
        return String(bytes, blob.offset + start, end - start, Charsets.UTF_8)
    }

    /**
     * English UI-string candidates, using the same conservative heuristic as
     * [Il2CppGlobalMetadata]: printable ASCII only, at least one letter, and
     * either a space or enough length to be a phrase. Format placeholders and
     * markup are excluded because a replacement must not disturb them.
     */
    internal fun translatableCandidates(
        bytes: ByteArray,
        sections: List<Section>,
        limit: Int,
    ): List<Pair<Int, String>>? {
        val offsets = literalOffsets(bytes, sections) ?: return null
        val result = ArrayList<Pair<Int, String>>()
        for (index in offsets.indices) {
            if (result.size >= limit) break
            val text = literalText(bytes, sections, offsets, index) ?: continue
            if (!looksLikeEnglishUi(text)) continue
            result += index to text
        }
        return result
    }

    internal fun isSafeReplacement(text: String): Boolean {
        if (text.isEmpty() || text.length > MAX_LITERAL_TEXT) return false
        if (text.contains('{') || text.contains('}') || text.contains('%') ||
            text.contains('<') || text.contains('>')
        ) {
            return false
        }
        return text.any { it in '\u0600'..'\u06FF' }
    }

    /** Replaces the given literal indices; null on any doubt. */
    internal fun replaceLiterals(source: ByteArray, replacements: Map<Int, String>): Result? {
        if (replacements.isEmpty()) return null
        val sections = sections(source) ?: return null
        val offsets = literalOffsets(source, sections) ?: return null
        val blob = sections[1]
        val count = offsets.size
        if (replacements.keys.any { it !in 0 until count }) return null
        if (replacements.values.any { !isSafeReplacement(it) }) return null

        val builder = ByteArrayOutputStream(blob.size + 4096)
        val newOffsets = IntArray(count)
        var replaced = 0
        for (index in 0 until count) {
            newOffsets[index] = builder.size()
            val start = offsets[index]
            val end = if (index + 1 < count) offsets[index + 1] else blob.size
            if (end < start) return null
            val text = replacements[index]
            if (text != null) {
                builder.write(text.toByteArray(Charsets.UTF_8))
                replaced++
            } else {
                builder.write(source, blob.offset + start, end - start)
            }
        }
        if (replaced == 0) return null
        val newBlob = builder.toByteArray()
        val delta = newBlob.size - blob.size
        if (delta.toLong() > MAX_GROWTH_BYTES || delta.toLong() < -MAX_GROWTH_BYTES) return null

        val tableBytes = ByteBuffer.allocate(count * 4).order(ByteOrder.LITTLE_ENDIAN).also { table ->
            newOffsets.forEach { table.putInt(it) }
        }.array()

        val out = ByteArrayOutputStream(source.size + maxOf(delta, 0) + 64)
        out.write(source, 0, sections[0].offset)
        if (out.size() != sections[0].offset) return null
        out.write(tableBytes)
        if (out.size() != blob.offset) return null
        out.write(newBlob)
        var shifted = 0
        val placedOffsets = IntArray(sections.size)
        placedOffsets[0] = sections[0].offset
        placedOffsets[1] = sections[1].offset
        for (index in 2 until sections.size) {
            val section = sections[index]
            val previous = sections[index - 1]
            // Keep the original gap modulo ALIGN, measured from the aligned previous end, and
            // anchor it to where the NEW previous section actually ends. Anchoring to
            // section.offset + delta added up to ALIGN bytes of spurious padding whenever the
            // blob delta was not a multiple of 4, which the verifier then rejected.
            val originalGap = section.offset - align(previous.offset + previous.size)
            val target = align(out.size()) + originalGap
            while (out.size() < target) out.write(0)
            if (out.size() != target) return null
            out.write(source, section.offset, section.size)
            placedOffsets[index] = target
            shifted++
        }
        val result = out.toByteArray()
        if (result.size != out.size()) return null

        val header = ByteBuffer.wrap(result).order(ByteOrder.LITTLE_ENDIAN)
        for (index in sections.indices) {
            val section = sections[index]
            val newOffset = placedOffsets[index]
            val newSize = if (index == 1) newBlob.size else section.size
            header.putInt(section.headerOffset, newOffset)
            header.putInt(section.headerOffset + 4, newSize)
            header.putInt(section.headerOffset + 8, section.count)
        }

        // Re-verify the produced file before anyone is allowed to use it.
        val verified = sections(result) ?: return null
        if (verified.size != sections.size) return null
        if (verified.last().let { it.offset + it.size } != result.size) return null
        val verifiedOffsets = literalOffsets(result, verified) ?: return null
        if (verifiedOffsets.size != count) return null
        val verifiedBlob = verified[1]
        for (index in 0 until count) {
            val start = verifiedOffsets[index]
            val end = if (index + 1 < count) verifiedOffsets[index + 1] else verifiedBlob.size
            val text = replacements[index]
            if (text != null) {
                val expected = text.toByteArray(Charsets.UTF_8)
                if (end - start != expected.size) return null
                for (i in expected.indices) {
                    if (result[verifiedBlob.offset + start + i] != expected[i]) return null
                }
            } else {
                val oldStart = offsets[index]
                val oldEnd = if (index + 1 < count) offsets[index + 1] else blob.size
                if (end - start != oldEnd - oldStart) return null
                for (i in 0 until (end - start)) {
                    if (result[verifiedBlob.offset + start + i] != source[blob.offset + oldStart + i]) return null
                }
            }
        }
        val version = ByteBuffer.wrap(source).order(ByteOrder.LITTLE_ENDIAN).getInt(4)
        return Result(result, version, count, replaced, delta, shifted)
    }

    private fun align(value: Int): Int = (value + ALIGN - 1) / ALIGN * ALIGN

    private fun looksLikeEnglishUi(text: String): Boolean {
        if (text.length !in 2..MAX_LITERAL_TEXT) return false
        var letters = 0
        var spaces = 0
        for (character in text) {
            when {
                character == ' ' -> spaces++
                character in 'A'..'Z' || character in 'a'..'z' -> letters++
                character.code < 0x21 || character.code > 0x7E -> return false
                character == '{' || character == '}' || character == '%' ||
                    character == '<' || character == '>' -> return false
            }
        }
        if (letters == 0) return false
        return spaces > 0 || text.length >= 8
    }
}
