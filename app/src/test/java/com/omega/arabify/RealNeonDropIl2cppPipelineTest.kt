package com.omega.arabify

import java.io.File
import java.util.zip.ZipFile
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test

/**
 * End-to-end regression for the IL2CPP pipeline on the real NeonDrop APK
 * (MIT, Unity 6000.4.2f1, scenes and font containers packed in
 * data.unity3d). The APK is downloaded and pinned by SHA-256 in the
 * dedicated CI workflow; ordinary JVM runs skip this class when it is
 * absent. Nothing from the game is committed to the repository.
 */
class RealNeonDropIl2cppPipelineTest {

    private fun neonDropApk(): File {
        val path = System.getenv("ARABIFY_NEONDROP_APK")
            ?: "../build/unity6-game-inputs/NeonDrop.apk"
        val file = File(path)
        if (!file.isFile) {
            if (System.getenv("ARABIFY_REQUIRE_NEONDROP_FIXTURE") == "true") {
                throw AssertionError("Required NeonDrop fixture APK is missing: $path")
            }
            assumeTrue("NeonDrop fixture APK is available only in its dedicated CI workflow", false)
        }
        return file
    }

    private fun catalog(id: String): ByteArray =
        File("src/main/assets", FontSelector.catalog.first { it.id == id }.assetPath).readBytes()

    // The real NeonDrop scenes carry six resolvable uGUI texts:
    // "Neon Drop", "Game Over", "BEST : " and three one-letter fragments.
    private val translate: suspend (String) -> String = { value ->
        when (value) {
            "Neon Drop" -> "نيون دروب"
            else -> "نص: $value"
        }
    }

    @Test
    fun metadataInspectorReadsTheRealV39LiteralTable() {
        val apk = neonDropApk()
        val metadataBytes = ZipFile(apk).use { zip ->
            zip.getInputStream(
                zip.getEntry("assets/bin/Data/Managed/Metadata/global-metadata.dat")
            ).use { it.readBytes() }
        }
        val inventory = Il2CppGlobalMetadata.inspect(metadataBytes)
        assertEquals(39, inventory.metadataVersion)
        assertEquals(10422, inventory.literalCount)
        // The heuristic is an upper bound over a table dominated by error
        // strings, identifiers and paths (see the metadata design doc); only
        // assert a wide sanity band so the regression signal is the geometry.
        assertTrue(
            "English-UI candidate count out of sane band: ${inventory.translatableEnglishCount}",
            inventory.translatableEnglishCount in 1000..9000
        )
    }

    @Test
    fun sceneAndFontStagesLocalizeTheRealIl2cppGame() {
        val apk = neonDropApk()
        val dir = createTempDir("neondrop-pipeline")
        try {
            // Scene stage: packed scenes in data.unity3d, translated in place.
            val sceneOut = File(dir, "scenes.apk")
            val sceneReport = runBlocking {
                UnitySceneTextApkLocalizer.tryLocalizeScenesInApk(
                    apk, sceneOut, File(dir, "scene-work"), translate
                )
            }
            assertNotNull(sceneReport)
            sceneReport!!
            assertEquals(2, sceneReport.scenesProcessed)
            assertEquals(6, sceneReport.entriesTranslated)
            assertEquals(setOf("assets/bin/Data/data.unity3d"), sceneReport.rewrittenEntries)

            // The patched bundle decodes and a patched scene carries the
            // shaped Arabic for "Neon Drop" as raw UTF-8 bytes. (scanSceneText
            // intentionally returns only Latin-containing values, so a byte
            // search is the honest readback for an Arabic replacement.)
            val shaped = ArabicShaper.toVisual("نيون دروب").toByteArray(Charsets.UTF_8)
            var foundShaped = false
            forEachBundleMember(sceneOut, "data.unity3d") { name, bytes ->
                if (!name.matches(Regex("(^|/)level[0-9]+$"))) return@forEachBundleMember
                if (containsSubsequence(bytes, shaped)) foundShaped = true
            }
            assertTrue("patched scenes must carry the shaped Arabic translation", foundShaped)

            // Font stage on the scene stage's output: the packed fonts gain
            // Arabic coverage.
            val fontOut = File(dir, "fonts.apk")
            val fontReport = UnityFontCoverageApkLocalizer.tryMergeFontsInApk(
                sceneOut, fontOut, File(dir, "font-work"), catalog("amiri-regular")
            )
            assertNotNull(fontReport)
            fontReport!!
            assertEquals(2, fontReport.fontsFound)
            assertEquals(2, fontReport.fontsPatched)
            assertTrue(fontReport.glyphsAdded > 0)
        } finally {
            dir.deleteRecursively()
        }
    }

    private fun containsSubsequence(haystack: ByteArray, needle: ByteArray): Boolean {
        if (needle.isEmpty() || haystack.size < needle.size) return false
        outer@ for (i in 0..haystack.size - needle.size) {
            for (j in needle.indices) {
                if (haystack[i + j] != needle[j]) continue@outer
            }
            return true
        }
        return false
    }

    private fun forEachBundleMember(
        apk: File,
        bundleEntryName: String,
        visit: (String, ByteArray) -> Unit,
    ) {
        val dir = createTempDir("neondrop-bundle")
        try {
            val bundle = File(dir, bundleEntryName)
            ZipFile(apk).use { zip ->
                val entry = zip.getEntry("assets/bin/Data/$bundleEntryName") ?: return
                zip.getInputStream(entry).use { input ->
                    bundle.outputStream().use { input.copyTo(it) }
                }
            }
            val stream = java.io.ByteArrayOutputStream()
            val decoded = UnityFsBundleDecoder.decode(bundle, stream) ?: return
            val blob = stream.toByteArray()
            decoded.blockInfo.nodes.forEach { node ->
                if (node.size <= 0 || node.offset < 0 ||
                    node.offset + node.size > blob.size
                ) return@forEach
                visit(node.path, blob.copyOfRange(node.offset.toInt(), (node.offset + node.size).toInt()))
            }
        } finally {
            dir.deleteRecursively()
        }
    }
}
