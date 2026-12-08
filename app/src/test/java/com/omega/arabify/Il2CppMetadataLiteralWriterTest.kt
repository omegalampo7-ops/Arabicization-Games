package com.omega.arabify

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test
import java.io.ByteArrayOutputStream
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.zip.ZipFile

/**
 * Writer tests for the IL2CPP v39 literal path. The synthetic fixture mirrors
 * the measured real-file geometry (section triples, 4-byte literal offsets,
 * alignment padding); the real-game test runs on the pinned NeonDrop APK the
 * CI lane already downloads, and is skipped locally when that file is absent.
 */
class Il2CppMetadataLiteralWriterTest {

    @Test
    fun `replaces literals and leaves every other section byte identical`() {
        val literals = listOf("Start Game", "Options", "Tap to play", "Score")
        val source = buildV39(literals)
        val replaced = Il2CppMetadataLiteralWriter.replaceLiterals(source, mapOf(0 to "ابدأ اللعب"))
            ?: error("writer refused a well-formed fixture")

        assertEquals(39, replaced.metadataVersion)
        assertEquals(literals.size, replaced.literalCount)
        assertEquals(1, replaced.literalsReplaced)
        assertTrue(replaced.blobDelta > 0)

        val sections = Il2CppMetadataLiteralWriter.sections(replaced.bytes)
            ?: error("patched file lost its section table")
        assertEquals(4, sections.size)
        assertEquals(replaced.bytes.size, sections.last().let { it.offset + it.size })
        val offsets = Il2CppMetadataLiteralWriter.literalOffsets(replaced.bytes, sections)
            ?: error("patched file lost its literal table")
        assertEquals(literals.size, offsets.size)
        assertEquals("ابدأ اللعب", Il2CppMetadataLiteralWriter.literalText(replaced.bytes, sections, offsets, 0))
        assertEquals("Options", Il2CppMetadataLiteralWriter.literalText(replaced.bytes, sections, offsets, 1))
        assertEquals("Tap to play", Il2CppMetadataLiteralWriter.literalText(replaced.bytes, sections, offsets, 2))
        assertEquals("Score", Il2CppMetadataLiteralWriter.literalText(replaced.bytes, sections, offsets, 3))

        val original = Il2CppMetadataLiteralWriter.sections(source) ?: error("fixture is malformed")
        for (index in 2 until original.size) {
            val before = source.copyOfRange(original[index].offset, original[index].offset + original[index].size)
            val after = replaced.bytes.copyOfRange(sections[index].offset, sections[index].offset + sections[index].size)
            assertArrayEquals(before, after)
        }
    }

    @Test
    fun `keeps the section table aligned when the replacement is shorter`() {
        val source = buildV39(listOf("Options menu screen", "Continue"))
        val replaced = Il2CppMetadataLiteralWriter.replaceLiterals(source, mapOf(0 to "قائمة"))
            ?: error("writer refused a shorter replacement")
        assertTrue(replaced.blobDelta < 0)
        val sections = Il2CppMetadataLiteralWriter.sections(replaced.bytes) ?: error("malformed output")
        assertEquals(replaced.bytes.size, sections.last().let { it.offset + it.size })
        assertTrue(sections.all { it.offset % 4 == 0 })
    }

    @Test
    fun `refuses a bad magic`() {
        val bytes = buildV39(listOf("Start Game"))
        bytes[0] = 0
        assertNull(Il2CppMetadataLiteralWriter.sections(bytes))
        assertNull(Il2CppMetadataLiteralWriter.replaceLiterals(bytes, mapOf(0 to "ابدأ")))
    }

    @Test
    fun `refuses a literal table that does not start at zero`() {
        val bytes = buildV39(listOf("Start Game", "Options"))
        val sections = Il2CppMetadataLiteralWriter.sections(bytes) ?: error("fixture is malformed")
        ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN).putInt(sections[0].offset, 2)
        assertNull(Il2CppMetadataLiteralWriter.literalOffsets(bytes, sections))
        assertNull(Il2CppMetadataLiteralWriter.replaceLiterals(bytes, mapOf(0 to "ابدأ")))
    }

    @Test
    fun `refuses a replacement that would break a format placeholder`() {
        assertNull(
            Il2CppMetadataLiteralWriter.replaceLiterals(
                buildV39(listOf("Total Size")), mapOf(0 to "الحجم {0}"),
            )
        )
    }

    @Test
    fun `replaces real literals in the pinned NeonDrop metadata`() {
        val apk = fixtureApk("ARABIFY_NEONDROP_APK", "../build/unity6-game-inputs/NeonDrop.apk")
        if (apk == null) {
            if (System.getenv("ARABIFY_REQUIRE_IL2CPP_FIXTURES") == "true") {
                error("missing IL2CPP fixture APK for the literal writer test")
            }
            assumeTrue("NeonDrop.apk not present; skipping the real-metadata writer test", false)
            return
        }
        val entryName = "assets/bin/Data/Managed/Metadata/global-metadata.dat"
        val source = ZipFile(apk).use { zip ->
            val entry = zip.getEntry(entryName)
            assertNotNull("fixture APK has no $entryName", entry)
            zip.getInputStream(entry).use { it.readBytes() }
        }
        val sections = Il2CppMetadataLiteralWriter.sections(source)
            ?: error("real metadata does not match the v39 section geometry")
        assertTrue("expected a plausible section count", sections.size in 3..64)
        assertEquals(
            "section chain must end at the file size",
            source.size,
            sections.last().let { it.offset + it.size },
        )
        val candidates = Il2CppMetadataLiteralWriter.translatableCandidates(source, sections, 20)
            ?: error("real metadata literal table is unusable")
        assertTrue("expected English UI literals in a real game", candidates.isNotEmpty())

        val picks = candidates.take(3).associate { (index, _) -> index to "نص عربي للاختبار" }
        val replaced = Il2CppMetadataLiteralWriter.replaceLiterals(source, picks)
            ?: error("writer refused a real v39 file")
        assertEquals(picks.size, replaced.literalsReplaced)

        val after = Il2CppMetadataLiteralWriter.sections(replaced.bytes) ?: error("patched file is malformed")
        assertEquals(sections.size, after.size)
        assertEquals(replaced.bytes.size, after.last().let { it.offset + it.size })
        val offsets = Il2CppMetadataLiteralWriter.literalOffsets(replaced.bytes, after)
            ?: error("patched literal table is unusable")
        assertEquals(replaced.literalCount, offsets.size)
        for (index in picks.keys) {
            assertEquals(
                "نص عربي للاختبار",
                Il2CppMetadataLiteralWriter.literalText(replaced.bytes, after, offsets, index),
            )
        }
        val originalOffsets = Il2CppMetadataLiteralWriter.literalOffsets(source, sections)
            ?: error("original literal table is unusable")
        for (index in 0 until replaced.literalCount) {
            if (index in picks.keys) continue
            assertEquals(
                Il2CppMetadataLiteralWriter.literalText(source, sections, originalOffsets, index),
                Il2CppMetadataLiteralWriter.literalText(replaced.bytes, after, offsets, index),
            )
        }
    }

    private fun fixtureApk(envVar: String, defaultPath: String): File? {
        val file = File(System.getenv(envVar) ?: defaultPath)
        return if (file.isFile) file else null
    }

    /**
     * Minimal v39-shaped file: magic, version, four section triples
     * (literal offsets, literal blob, two filler sections), 4-byte aligned
     * with the chain ending at the file size.
     */
    private fun buildV39(literals: List<String>, fillerSize: Int = 16): ByteArray {
        val sectionCount = 4
        val tableOffset = 8 + 12 * sectionCount
        val tableBytes = literals.size * 4
        val blobOffset = tableOffset + tableBytes
        val blob = ByteArrayOutputStream().also { out ->
            literals.forEach { out.write(it.toByteArray(Charsets.UTF_8)) }
        }.toByteArray()
        val firstFillerOffset = align(blobOffset + blob.size)
        val secondFillerOffset = firstFillerOffset + fillerSize
        val size = secondFillerOffset + 8
        val bytes = ByteArray(size)
        val buffer = ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN)
        buffer.putInt(0, Il2CppMetadataLiteralWriter.MAGIC.toInt())
        buffer.putInt(4, Il2CppMetadataLiteralWriter.SUPPORTED_VERSION)
        var position = 8
        fun section(offset: Int, length: Int, count: Int) {
            buffer.putInt(position, offset)
            buffer.putInt(position + 4, length)
            buffer.putInt(position + 8, count)
            position += 12
        }
        section(tableOffset, tableBytes, literals.size)
        section(blobOffset, blob.size, literals.size - 1)
        section(firstFillerOffset, fillerSize, 2)
        section(secondFillerOffset, 8, 1)
        var running = 0
        for (index in literals.indices) {
            buffer.putInt(tableOffset + index * 4, running)
            running += literals[index].toByteArray(Charsets.UTF_8).size
        }
        System.arraycopy(blob, 0, bytes, blobOffset, blob.size)
        return bytes
    }

    private fun align(value: Int): Int = (value + 3) / 4 * 4
}
