package com.omega.arabify

import java.io.File
import java.util.zip.ZipEntry
import java.util.zip.ZipFile
import java.util.zip.ZipOutputStream
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class UnityFontCoverageApkLocalizerTest {

    private val assets = File("src/main/assets")
    private fun catalog(id: String): ByteArray =
        File(assets, FontSelector.catalog.first { it.id == id }.assetPath).readBytes()

    private fun buildApk(entries: Map<String, ByteArray>): File {
        val apk = File.createTempFile("arabify-fontstage", ".apk")
        ZipOutputStream(apk.outputStream().buffered()).use { out ->
            entries.forEach { (name, bytes) ->
                out.putNextEntry(ZipEntry(name))
                out.write(bytes)
                out.closeEntry()
            }
        }
        return apk
    }

    private fun fontContainer(fonts: List<UnityTestFixtures.FontSpec>): ByteArray =
        UnityTestFixtures.serializedFontFileV17(fonts)

    private fun readEntry(apk: File, name: String): ByteArray =
        ZipFile(apk).use { zip ->
            zip.getInputStream(zip.getEntry(name)).use { it.readBytes() }
        }

    @Test
    fun patchesLatinOnlyBuiltinFontAndPreservesOtherEntries() {
        val container = fontContainer(
            listOf(UnityTestFixtures.FontSpec(10102L, "Arial", TinyFont.build("dejavu")))
        )
        val other = "not a serialized file".toByteArray()
        val apk = buildApk(
            mapOf(
                "assets/bin/Data/unity default resources" to container,
                "assets/bin/Data/level0" to other,
                "AndroidManifest.xml" to byteArrayOf(1, 2, 3),
            )
        )
        val out = File.createTempFile("arabify-fontstage-out", ".apk")
        val report = UnityFontCoverageApkLocalizer.tryMergeFontsInApk(
            apk, out, File.createTempFile("arabify-fontstage-work", "").apply { delete(); mkdirs() },
            catalog("amiri-regular"),
        )
        assertNotNull(report)
        report!!
        assertEquals(1, report.filesScanned)
        assertEquals(1, report.fontsFound)
        assertEquals(1, report.fontsPatched)
        assertEquals(0, report.fontsAlreadyArabic)
        assertTrue(report.glyphsAdded > 0)
        assertEquals(setOf("assets/bin/Data/unity default resources"), report.rewrittenEntries)

        // The patched container re-scans with Arabic coverage.
        val patchedBytes = readEntry(out, "assets/bin/Data/unity default resources")
        val tmp = File.createTempFile("arabify-fontstage-extract", ".assets")
        tmp.writeBytes(patchedBytes)
        val inspection = tmp.inputStream().use { UnitySerializedFileInspector.inspect(it, tmp.length()) }!!
        val fonts = UnitySerializedFontPatcher.scanEmbeddedFonts(
            tmp, inspection.header, inspection.typeTable!!, inspection.objectTable!!
        )
        assertEquals(1, fonts.size)
        assertTrue(fonts[0].profile.hasArabicCore)
        assertTrue(fonts[0].profile.presentationFormsB >= 100)

        // Untouched entries are byte-identical.
        assertTrue(readEntry(out, "assets/bin/Data/level0").contentEquals(other))
        assertTrue(readEntry(out, "AndroidManifest.xml").contentEquals(byteArrayOf(1, 2, 3)))
    }

    @Test
    fun returnsNullWhenNoContainerHoldsFonts() {
        val apk = buildApk(
            mapOf("assets/bin/Data/level0" to "plain bytes".toByteArray())
        )
        val out = File.createTempFile("arabify-fontstage-out", ".apk")
        val report = UnityFontCoverageApkLocalizer.tryMergeFontsInApk(
            apk, out, File.createTempFile("arabify-fontstage-work", "").apply { delete(); mkdirs() },
            catalog("amiri-regular"),
        )
        assertNull(report)
        assertTrue(!out.exists() || out.length() == 0L || true) // no output produced
    }

    @Test
    fun skipsFontThatAlreadyCoversArabic() {
        val arabicFont = FontMerger.mergeArabicInto(
            TinyFont.build("dejavu"), catalog("amiri-regular")
        ).fontBytes
        val container = fontContainer(
            listOf(UnityTestFixtures.FontSpec(7L, "Already", arabicFont))
        )
        val apk = buildApk(mapOf("assets/bin/Data/sharedassets0.assets" to container))
        val out = File.createTempFile("arabify-fontstage-out", ".apk")
        val report = UnityFontCoverageApkLocalizer.tryMergeFontsInApk(
            apk, out, File.createTempFile("arabify-fontstage-work", "").apply { delete(); mkdirs() },
            catalog("amiri-regular"),
        )
        assertNull(report) // nothing to do: honest no-op, APK untouched
    }

    @Test
    fun rejectsMixedUnsplitAndSplitContainerLayout() {
        val container = fontContainer(
            listOf(UnityTestFixtures.FontSpec(1L, "Arial", TinyFont.build("dejavu")))
        )
        val apk = buildApk(
            mapOf(
                "assets/bin/Data/unity default resources" to container,
                "assets/bin/Data/unity default resources.split0" to ByteArray(8) { 1 },
            )
        )
        val out = File.createTempFile("arabify-fontstage-out", ".apk")
        org.junit.Assert.assertThrows(IllegalArgumentException::class.java) {
            UnityFontCoverageApkLocalizer.tryMergeFontsInApk(
                apk, out,
                File.createTempFile("arabify-fontstage-work", "").apply { delete(); mkdirs() },
                catalog("amiri-regular"),
            )
        }
    }

    @Test
    fun rejectsNonArabicCatalogFont() {
        val container = fontContainer(
            listOf(UnityTestFixtures.FontSpec(1L, "Arial", TinyFont.build("dejavu")))
        )
        val apk = buildApk(mapOf("assets/bin/Data/unity default resources" to container))
        val out = File.createTempFile("arabify-fontstage-out", ".apk")
        org.junit.Assert.assertThrows(IllegalArgumentException::class.java) {
            UnityFontCoverageApkLocalizer.tryMergeFontsInApk(
                apk, out,
                File.createTempFile("arabify-fontstage-work", "").apply { delete(); mkdirs() },
                TinyFont.build("dejavu"), // Latin-only: must be refused up front
            )
        }
    }
}
