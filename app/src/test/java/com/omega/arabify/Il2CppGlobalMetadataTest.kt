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
        trailingGarbage: Int = 0
    ): ByteArray {
        val dataBlob = literals.joinToString("") { it }.toByteArray(Charsets.US_ASCII)
        val tableOffset = 24 + trailingGarbage
        val tableBytes = literals.size * 8
        val dataOffset = tableOffset + tableBytes
        val buffer = ByteBuffer.allocate(dataOffset + dataBlob.size).order(ByteOrder.LITTLE_ENDIAN)
        buffer.putInt(0, Il2CppGlobalMetadata.MAGIC.toInt())
        buffer.putInt(4, version)
        buffer.putInt(8, tableOffset)
        buffer.putInt(12, literals.size)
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
    fun `rejects an implausible literal count`() {
        val bytes = buildMetadata()
        val buffer = ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN)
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
