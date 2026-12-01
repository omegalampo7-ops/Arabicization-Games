package com.omega.arabify

import java.io.File
import java.util.zip.ZipFile
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test

class UnityTmpStaticApkLocalizerTest {
    private val amiri get() = File("src/main/assets/fonts/catalog/amiri-regular.ttf").readBytes()

    private fun runOn(env: String, expectedAssets: Int) {
        val path = System.getenv(env)
        assumeTrue("$env not set", path != null)
        val input = File(path!!)
        val dir = createTempDir("tmpstaticapk")
        try {
            val out = File(dir, "out.apk")
            val report = UnityTmpStaticApkLocalizer.tryPatchApk(input, out, File(dir, "work"), amiri)
            assertNotNull("$env: stage must patch", report)
            assertEquals(expectedAssets, report!!.assetsPatched)
            assertEquals(0, report.assetsRefused)
            assertEquals(125, report.glyphsAddedPerAsset)
            // every entry but data.unity3d (and old signatures) is byte-identical
            ZipFile(input).use { a -> ZipFile(out).use { b ->
                val bNames = b.entries().asSequence().map { it.name }.toSet()
                var compared = 0
                a.entries().asSequence().forEach { e ->
                    val upper = e.name.uppercase()
                    if (upper.startsWith("META-INF/") || e.name == "assets/bin/Data/data.unity3d") return@forEach
                    assertTrue("missing ${e.name}", e.name in bNames)
                    if (e.isDirectory) return@forEach
                    assertTrue(
                        "changed ${e.name}",
                        a.getInputStream(e).use { it.readBytes() }.contentEquals(b.getInputStream(b.getEntry(e.name)).use { it.readBytes() }),
                    )
                    compared++
                }
                assertTrue(compared > 0)
                assertTrue(b.getEntry("assets/bin/Data/data.unity3d").size > a.getEntry("assets/bin/Data/data.unity3d").size)
            } }
            println("APKSTAGE $env patched=${report.assetsPatched} size ${input.length()} -> ${out.length()}")
        } finally {
            dir.deleteRecursively()
        }
    }

    @Test fun neonDropApkGetsAllFiveStaticAssetsPatched() = runOn("ARABIFY_NEONDROP_APK", 5)

    @Test fun flappyBappyApkGetsItsStaticAssetPatched() = runOn("ARABIFY_FLAPPYBAPPY_APK", 1)

    @Test
    fun nonUnityOrMissingInputReturnsNullWithoutTouchingOutput() {
        val dir = createTempDir("tmpstaticnull")
        try {
            val out = File(dir, "out.apk")
            assertNull(UnityTmpStaticApkLocalizer.tryPatchApk(File(dir, "nope.apk"), out, File(dir, "w"), amiri))
            assertTrue(!out.exists())
        } finally {
            dir.deleteRecursively()
        }
    }
}
