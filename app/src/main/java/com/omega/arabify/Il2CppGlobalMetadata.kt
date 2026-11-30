package com.omega.arabify

import java.nio.ByteBuffer
import java.nio.ByteOrder

/**
 * Read-only inspector for Unity IL2CPP `global-metadata.dat`.
 *
 * The file starts with Il2CppGlobalMetadataHeader: a 32-bit sanity magic
 * (0xFAB11BAF), a 32-bit format version, then absolute offset/count pairs
 * for every metadata section. The first two pairs describe the string
 * literal table (one 8-byte entry per literal: length + index into the
 * string literal data blob) and the string literal data blob itself. This
 * layout is stable across metadata versions 24-31.x; newer versions only
 * append sections after it.
 *
 * Verified against a real metadata v31 file (Daggerfall Unity Android
 * v1.1.1.9 IL2CPP build, MIT-licensed): the literal table's "count" field
 * does NOT consistently hold an entry count. On that file it holds the
 * table's byte size (176448 = 22056 * 8), while older documentation
 * describes entry-count semantics. The reliable entry count across both
 * conventions is the section geometry: the literal table is always
 * immediately followed by the literal data blob, so
 * entries = (dataOffset - tableOffset) / 8. The header field is then
 * cross-checked against BOTH semantics and a file that matches neither is
 * refused (the caller degrades to the plain refusal message).
 *
 * Scope: this is deliberately read-only. No string is modified, no claim of
 * IL2CPP translation support is made. The inventory lets the app report
 * honestly what an IL2CPP game carries instead of a bare refusal, and it is
 * the verified foundation any future writer must reproduce first.
 */
internal object Il2CppGlobalMetadata {

    internal const val MAGIC = 0xFAB11BAFL
    private const val HEADER_MIN_BYTES = 24
    private const val MAX_LITERALS = 2_000_000
    private const val MAX_LITERAL_BYTES = 512L * 1024 * 1024

    internal data class Inventory(
        val metadataVersion: Int,
        val literalCount: Int,
        val literalDataBytes: Long,
        /** Literals that look like user-visible English UI strings. */
        val translatableEnglishCount: Int
    )

    internal fun inspect(bytes: ByteArray): Inventory {
        require(bytes.size >= HEADER_MIN_BYTES) {
            "global-metadata.dat too small for a header (${'$'}{bytes.size} bytes)."
        }
        val buffer = ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN)
        val magic = buffer.getInt(0).toLong() and 0xFFFFFFFFL
        require(magic == MAGIC) {
            "global-metadata.dat magic mismatch: 0x${'$'}{magic.toString(16)}."
        }
        val version = buffer.getInt(4)
        require(version in 21..40) {
            "global-metadata.dat version $version is outside the known 21..40 range."
        }
        val literalTableOffset = buffer.getInt(8)
        val literalTableCountField = buffer.getInt(12)
        val literalDataOffset = buffer.getInt(16)
        val literalDataCount = buffer.getInt(20)
        require(literalTableOffset >= HEADER_MIN_BYTES && literalDataOffset >= literalTableOffset) {
            "global-metadata.dat string literal table is out of bounds."
        }
        val tableBytes = literalDataOffset - literalTableOffset
        require(tableBytes % 8 == 0) {
            "global-metadata.dat string literal table is misaligned."
        }
        val literalCount = tableBytes / 8
        require(literalCount <= MAX_LITERALS) {
            "global-metadata.dat declares an implausible literal count: $literalCount."
        }
        require(literalTableCountField == literalCount || literalTableCountField == tableBytes) {
            "global-metadata.dat literal count field matches neither entry-count nor byte-size semantics."
        }
        require(literalTableOffset.toLong() + tableBytes <= bytes.size) {
            "global-metadata.dat string literal table runs past the buffer."
        }
        require(
            literalDataOffset >= 0 &&
                literalDataCount >= 0 &&
                literalDataOffset.toLong() + literalDataCount <= bytes.size &&
                literalDataCount <= MAX_LITERAL_BYTES
        ) {
            "global-metadata.dat string literal data region is out of bounds."
        }

        var translatable = 0
        for (index in 0 until literalCount) {
            val entryOffset = literalTableOffset + index * 8
            val length = buffer.getInt(entryOffset)
            val dataIndex = buffer.getInt(entryOffset + 4)
            require(length >= 0 && dataIndex >= 0 && dataIndex.toLong() + length <= literalDataCount) {
                "global-metadata.dat literal #$index points outside the data blob."
            }
            if (looksLikeEnglishUiString(bytes, literalDataOffset + dataIndex, length)) {
                translatable++
            }
        }
        return Inventory(
            metadataVersion = version,
            literalCount = literalCount,
            literalDataBytes = literalDataCount.toLong(),
            translatableEnglishCount = translatable
        )
    }

    /**
     * Conservative English-UI-string heuristic: 2..120 bytes, printable
     * ASCII only, at least one letter, and either a space or enough length
     * to be a phrase candidate. Symbolic names (class/member identifiers)
     * dominate the table, so this intentionally undercounts rather than
     * overclaims.
     */
    private fun looksLikeEnglishUiString(bytes: ByteArray, offset: Int, length: Int): Boolean {
        if (length !in 2..120) return false
        if (offset < 0 || offset.toLong() + length > bytes.size) return false
        var letters = 0
        var spaces = 0
        for (i in 0 until length) {
            val c = bytes[offset + i].toInt() and 0xFF
            if (c == 0x20) {
                spaces++
            } else if (c in 0x41..0x5A || c in 0x61..0x7A) {
                letters++
            } else if (c < 0x21 || c > 0x7E) {
                return false
            }
        }
        if (letters == 0) return false
        return spaces > 0 || length >= 8
    }
}
