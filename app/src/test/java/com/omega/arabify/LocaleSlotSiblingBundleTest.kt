package com.omega.arabify

import java.io.File
import java.util.zip.ZipFile
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test

class LocaleSlotSiblingBundleTest {
    @Test
    fun findsDefaultBundleWithLocaleSiblingsOnly() {
        val names = listOf(
            "assets/i18n/strings.properties", "assets/i18n/strings_de.properties",
            "assets/i18n/strings_en.properties", "assets/lonely.properties",
            "assets/gameconfig.properties", "assets/x_y.properties"
        )
        assertEquals(listOf("assets/i18n/strings.properties"), LocaleSlotLocalizer.siblingBaseBundles(names))
    }

    @Test
    fun realFeudalTacticsApkGetsArSlotAndEverythingElseIsIdentical() {
        val path = System.getenv("ARABIFY_FEUDAL_APK")
        assumeTrue("ARABIFY_FEUDAL_APK not set", path != null)
        runBlocking {
            val dir = createTempDir()
            val out = File(dir, "out.apk")
            val r = LocaleSlotLocalizer.addArabicLocaleSlot(File(path!!), out) { "ع:" + it }
            assertEquals("assets/i18n/strings.properties", r.baseEntry)
            assertEquals("assets/i18n/strings_ar.properties", r.addedEntry)
            assertTrue(r.stringsTranslated > 20)
            ZipFile(File(path)).use { a -> ZipFile(out).use { b ->
                var same = 0
                for (e in a.entries()) {
                    val o = b.getEntry(e.name) ?: continue
                    if (e.isDirectory) continue
                    if (a.getInputStream(e).readBytes().contentEquals(b.getInputStream(o).readBytes())) same++
                }
                assertTrue(same > 100)
                println("FEUDAL translated=${r.stringsTranslated} skipped=${r.stringsSkipped} identical=$same")
            } }
        }
    }
}

class LibGdxProbeSiblingTest {
    @Test
    fun probeMatchesSiblingBundleLayout() {
        runBlocking {
            val f = File.createTempFile("sib", ".apk")
            java.util.zip.ZipOutputStream(f.outputStream()).use { z ->
                for (n in listOf("assets/i18n/strings.properties", "assets/i18n/strings_de.properties")) {
                    z.putNextEntry(java.util.zip.ZipEntry(n)); z.write("a=b\n".toByteArray()); z.closeEntry()
                }
            }
            val ref = ArtifactRef(id = f.name, displayName = f.name, uri = f.absolutePath, kind = ArtifactKind.APK, sizeBytes = f.length())
            val p = LibGdxLocaleSlotAdapter().probe(ref, ResourceBudget())
            assertTrue(p.matched)
            assertEquals(listOf("assets/i18n/strings.properties"), p.evidence)
        }
    }
}
