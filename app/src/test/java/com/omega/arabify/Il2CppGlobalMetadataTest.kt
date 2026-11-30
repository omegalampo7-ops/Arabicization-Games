package com.omega.arabify

import java.nio.ByteBuffer
import java.nio.ByteOrder
import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

class Il2CppGlobalMetadataTest {

    private fun buildMetadata(
        version: Int = 29,
        literals: List<String> = listOf("Start Game", "Options", "player_score_value", "OK"),
        trailingGarbage: Int = 0,
        byteSizeCountField: Boolean = false
    ): ByteArray {
        val dataBlob = literals.joinToString("") { it }.toByteArray(Charsets.US_ASCII)
        val tableOffset = 24 + trailingGarbage
        val tableBytes = literals.size * 8
        val dataOffset = tableOffset + tableBytes
        val buffer = ByteBuffer.allocate(dataOffset + dataBlob.size).order(ByteOrder.LITTLE_ENDIAN)
        buffer.putInt(0, Il2CppGlobalMetadata.MAGIC.toInt())
        buffer.putInt(4, version)
        buffer.putInt(8, tableOffset)
        // Older documentation describes an entry count here; a real metadata
        // v31 file (Daggerfall Unity IL2CPP build) carries the byte size.
        buffer.putInt(12, if (byteSizeCountField) tableBytes else literals.size)
        buffer.putInt(16, dataOffset)
        buffer.putInt(20, dataBlob.size)
        var index = 0
        literals.forEachIndexed { i, literal ->
            buffer.putInt(tableOffset + i * 8, literal.length)
            buffer.putInt(tableOffset + i * 8 + 4, index)
            index += literal.length
        }
        System.arraycopy(dataBlob, 0, buffer.array(), dataOffset, dataBlob.size)
        return buffer.array()
    }


    private fun buildV39Metadata(
        version: Int = 39,
        literals: List<String> = listOf("", "Start Game", "Options", "player_score_value", "\u0000\u0001\u0009"),
        corruptOffsets: Boolean = false,
    ): ByteArray {
        // v39 geometry (real NeonDrop file): pair 0 is the table offset and
        // its BYTE size, pair 1 carries (entry count, blob file offset), the
        // table holds 4-byte blob-relative offsets, and each literal spans
        // from one byte after its offset to the next offset.
        val offsets = IntArray(literals.size)
        val blob = StringBuilder()
        literals.forEachIndexed { i, literal ->
            offsets[i] = blob.length
            blob.append('\n').append(literal)
        }
        val tableOffset = 24
        val tableBytes = literals.size * 4
        val blobOffset = tableOffset + tableBytes
        val blobBytes = blob.toString().toByteArray(Charsets.ISO_8859_1)
        val buffer = ByteBuffer.allocate(blobOffset + blobBytes.size).order(ByteOrder.LITTLE_ENDIAN)
        buffer.putInt(0, Il2CppGlobalMetadata.MAGIC.toInt())
        buffer.putInt(4, version)
        buffer.putInt(8, tableOffset)
        buffer.putInt(12, tableBytes)
        buffer.putInt(16, literals.size)
        buffer.putInt(20, blobOffset)
        literals.forEachIndexed { i, _ ->
            buffer.putInt(tableOffset + i * 4, if (corruptOffsets && i == 2) 999 else offsets[i])
        }
        System.arraycopy(blobBytes, 0, buffer.array(), blobOffset, blobBytes.size)
        return buffer.array()
    }

    @Test
    fun `parses the v39 offset-table geometry observed on real Unity 6 metadata`() {
        val inventory = Il2CppGlobalMetadata.inspect(buildV39Metadata())
        assertEquals(39, inventory.metadataVersion)
        assertEquals(5, inventory.literalCount)
        // Last literal is skipped (no successor bounds it); of the rest,
        // "Start Game" (space) and "Options" (8 letters) count, the empty
        // string and the snake_case identifier do not.
        assertEquals(2, inventory.translatableEnglishCount)
        assertTrue(inventory.literalDataBytes > 0)
    }

    @Test
    fun `refuses a v39-shaped table whose offsets are not monotonic`() {
        assertThrows(IllegalArgumentException::class.java) {
            Il2CppGlobalMetadata.inspect(buildV39Metadata(corruptOffsets = true))
        }
    }

    @Test
    fun `parses the string literal table and counts English UI candidates`() {
        val inventory = Il2CppGlobalMetadata.inspect(buildMetadata())
        assertEquals(29, inventory.metadataVersion)
        assertEquals(4, inventory.literalCount)
        // "Start Game" (space), "Options" (8 letters), "OK" (too short,
        // no space) is excluded; the snake_case identifier is excluded.
        assertEquals(2, inventory.translatableEnglishCount)
        assertTrue(inventory.literalDataBytes > 0)
    }

    @Test
    fun `accepts the byte-size count field observed on real metadata v31`() {
        val inventory = Il2CppGlobalMetadata.inspect(
            buildMetadata(version = 31, byteSizeCountField = true)
        )
        assertEquals(31, inventory.metadataVersion)
        assertEquals(4, inventory.literalCount)
        assertEquals(2, inventory.translatableEnglishCount)
    }

    @Test
    fun `rejects a bad magic`() {
        val bytes = buildMetadata()
        bytes[0] = 0
        assertThrows(IllegalArgumentException::class.java) {
            Il2CppGlobalMetadata.inspect(bytes)
        }
    }

    @Test
    fun `rejects a truncated header`() {
        assertThrows(IllegalArgumentException::class.java) {
            Il2CppGlobalMetadata.inspect(ByteArray(10))
        }
    }

    @Test
    fun `rejects an out-of-bounds literal entry`() {
        val bytes = buildMetadata()
        val buffer = ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN)
        // Corrupt the first literal's length to run past the data blob.
        buffer.putInt(24, 1 shl 20)
        assertThrows(IllegalArgumentException::class.java) {
            Il2CppGlobalMetadata.inspect(bytes)
        }
    }

    @Test
    fun `rejects a literal count field matching neither known semantics`() {
        val bytes = buildMetadata()
        val buffer = ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN)
        // 4 literals: neither entry count (4) nor byte size (32).
        buffer.putInt(12, 50_000_000)
        assertThrows(IllegalArgumentException::class.java) {
            Il2CppGlobalMetadata.inspect(bytes)
        }
    }

    @Test
    fun `accepts an empty literal table`() {
        val inventory = Il2CppGlobalMetadata.inspect(buildMetadata(literals = emptyList()))
        assertEquals(0, inventory.literalCount)
        assertEquals(0, inventory.translatableEnglishCount)
    }

    @Test
    fun `rejects a data region running past the buffer`() {
        val bytes = buildMetadata()
        val buffer = ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN)
        buffer.putInt(20, bytes.size + 64)
        assertThrows(IllegalArgumentException::class.java) {
            Il2CppGlobalMetadata.inspect(bytes)
        }
    }
}
