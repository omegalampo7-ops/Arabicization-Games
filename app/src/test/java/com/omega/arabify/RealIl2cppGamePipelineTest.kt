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
 * End-to-end regression for the IL2CPP pipeline on real MIT-licensed Unity 6
 * games, downloaded and pinned by SHA-256 in the dedicated CI workflow.
 * Ordinary JVM runs skip these tests when an APK is absent. Nothing from
 * the games is committed to the repository.
 *
 * Coverage is deliberately spread across layouts:
 * - NeonDrop (Unity 6000.4.2f1, metadata v39, packed data.unity3d).
 * - Flappy Bappy (Unity 6, metadata v31 classic geometry, packed
 *   data.unity3d plus loose sharedassets .resource files).
 */
class RealIl2cppGamePipelineTest {

    private fun fixtureApk(envVar: String, defaultPath: String): File {
        val path = System.getenv(envVar) ?: defaultPath
        val file = File(path)
        if (!file.isFile) {
            if (System.getenv("ARABIFY_REQUIRE_IL2CPP_FIXTURES") == "true") {
                throw AssertionError("Required IL2CPP fixture APK is missing: $path")
            }
            assumeTrue("Real-game fixture APK is available only in its dedicated CI workflow", false)
        }
        return file
    }

    private fun catalog(id: String): ByteArray =
        File("src/main/assets", FontSelector.catalog.first { it.id == id }.assetPath).readBytes()

    private fun metadataInventory(apk: File): Il2CppGlobalMetadata.Inventory =
        ZipFile(apk).use { zip ->
            zip.getInputStream(
                zip.getEntry("assets/bin/Data/Managed/Metadata/global-metadata.dat")
            ).use { Il2CppGlobalMetadata.inspect(it.readBytes()) }
        }

    /**
     * Runs the scene stage with the given translator, then the font stage on
     * the scene stage's output, and asserts both reports plus the shaped
     * Arabic readback in the patched bundle's level members.
     */
    private fun assertSceneAndFontPipeline(
        apk: File,
        workName: String,
        expectedScenes: Int,
        expectedEntries: Int,
        originalText: String,
        arabicText: String,
        expectedFonts: Int,
    ) {
        val dir = createTempDir(workName)
        try {
            val sceneOut = File(dir, "scenes.apk")
            val sceneReport = runBlocking {
                UnitySceneTextApkLocalizer.tryLocalizeScenesInApk(
                    apk, sceneOut, File(dir, "scene-work")
                ) { value -> if (value == originalText) arabicText else "نص: $value" }
            }
            assertNotNull(sceneReport)
            sceneReport!!
            assertEquals(expectedScenes, sceneReport.scenesProcessed)
            assertEquals(expectedEntries, sceneReport.entriesTranslated)
            assertEquals(setOf("assets/bin/Data/data.unity3d"), sceneReport.rewrittenEntries)

            // The patched bundle decodes and a patched scene carries the
            // shaped Arabic as raw UTF-8 bytes. (scanSceneText intentionally
            // returns only Latin-containing values, so a byte search is the
            // honest readback for an Arabic replacement.)
            val shaped = ArabicShaper.toVisual(arabicText).toByteArray(Charsets.UTF_8)
            var foundShaped = false
            forEachBundleMember(sceneOut) { name, bytes ->
                if (name.matches(Regex("(^|/)level[0-9]+$")) && containsSubsequence(bytes, shaped)) {
                    foundShaped = true
                }
            }
            assertTrue("patched scenes must carry the shaped Arabic translation", foundShaped)

            val fontOut = File(dir, "fonts.apk")
            val fontReport = UnityFontCoverageApkLocalizer.tryMergeFontsInApk(
                sceneOut, fontOut, File(dir, "font-work"), catalog("amiri-regular")
            )
            assertNotNull(fontReport)
            fontReport!!
            assertEquals(expectedFonts, fontReport.fontsFound)
            assertEquals(expectedFonts, fontReport.fontsPatched)
            assertTrue(fontReport.glyphsAdded > 0)
        } finally {
            dir.deleteRecursively()
        }
    }

    @Test
    fun neonDropSceneAndFontPipeline() {
        assertSceneAndFontPipeline(
            apk = fixtureApk("ARABIFY_NEONDROP_APK", "../build/unity6-game-inputs/NeonDrop.apk"),
            workName = "neondrop-pipeline",
            expectedScenes = 2,
            expectedEntries = 6,
            originalText = "Neon Drop",
            arabicText = "نيون دروب",
            expectedFonts = 2,
        )
    }

    @Test
    fun neonDropMetadataV39Inventory() {
        val inventory = metadataInventory(
            fixtureApk("ARABIFY_NEONDROP_APK", "../build/unity6-game-inputs/NeonDrop.apk")
        )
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
    fun flappyBappySceneAndFontPipeline() {
        assertSceneAndFontPipeline(
            apk = fixtureApk(
                "ARABIFY_FLAPPYBAPPY_APK",
                "../build/unity6-game-inputs/Flappy.Bappy.arm64-v8a.apk"
            ),
            workName = "flappybappy-pipeline",
            expectedScenes = 1,
            expectedEntries = 3,
            originalText = "Play Again",
            arabicText = "العب مجددا",
            expectedFonts = 2,
        )
    }

    @Test
    fun tmpFontAssetScanReadsPackedContainersOnBothGames() {
        // Read-only advisory scan, measured on the pinned APKs. Both games
        // carry TMP_FontAsset objects in the ugui 2.0 (Unity 6) layout, which
        // the inspector classifies: NeonDrop ships 5 static atlases plus one
        // dynamic fallback, Flappy Bappy one static plus one dynamic fallback.
        // Static atlases stay honestly unsupported (no atlas regeneration);
        // the dynamic fallbacks are reachable through the font merge.
        val neonDrop = tmpScan(
            fixtureApk("ARABIFY_NEONDROP_APK", "../build/unity6-game-inputs/NeonDrop.apk"),
            "neondrop-tmpscan"
        )
        assertEquals(5, neonDrop.filesScanned)
        assertEquals(6, neonDrop.assetsDetected)
        assertEquals(0, neonDrop.unknownLayoutCount)
        assertEquals(5, neonDrop.staticCount)
        assertEquals(1, neonDrop.dynamicCount)
        val flappyBappy = tmpScan(
            fixtureApk(
                "ARABIFY_FLAPPYBAPPY_APK",
                "../build/unity6-game-inputs/Flappy.Bappy.arm64-v8a.apk"
            ),
            "flappybappy-tmpscan"
        )
        assertEquals(5, flappyBappy.filesScanned)
        assertEquals(2, flappyBappy.assetsDetected)
        assertEquals(0, flappyBappy.unknownLayoutCount)
        assertEquals(1, flappyBappy.staticCount)
        assertEquals(1, flappyBappy.dynamicCount)
    }

    @Test
    fun dynamicTmpFallbackSourceFontsCoverShapedFormsAfterMergeOnBothGames() {
        // Dynamic TMP font assets rasterize glyphs from their
        // m_SourceFontFile at runtime, so the Arabic font merge can serve
        // them only if the merged source font carries the pre-shaped
        // codepoints ArabicShaper emits (U+FE80-FEFC). This is the
        // end-to-end check for the dynamic path on the pinned games: run
        // the real merge, then resolve every dynamic asset's source font in
        // the rewritten bundle and require full shaped-forms coverage.
        // Static atlases stay honestly unsupported (no atlas regeneration).
        assertDynamicTmpFontsCoverShapedForms(
            fixtureApk("ARABIFY_NEONDROP_APK", "../build/unity6-game-inputs/NeonDrop.apk"),
            "neondrop-tmpdynamic"
        )
        assertDynamicTmpFontsCoverShapedForms(
            fixtureApk(
                "ARABIFY_FLAPPYBAPPY_APK",
                "../build/unity6-game-inputs/Flappy.Bappy.arm64-v8a.apk"
            ),
            "flappybappy-tmpdynamic"
        )
    }

    private fun assertDynamicTmpFontsCoverShapedForms(apk: File, workName: String) {
        val dir = createTempDir(workName)
        try {
            val fontOut = File(dir, "fonts.apk")
            val report = UnityFontCoverageApkLocalizer.tryMergeFontsInApk(
                apk, fontOut, File(dir, "font-work"), catalog("amiri-regular")
            )
            assertNotNull("font merge must run on ${apk.name}", report)
            report!!
            assertTrue("expected at least one patched font", report.fontsPatched > 0)

            val bundle = File(dir, "data.unity3d")
            ZipFile(fontOut).use { zip ->
                val entry = zip.getEntry("assets/bin/Data/data.unity3d")
                    ?: error("merged APK lost data.unity3d")
                zip.getInputStream(entry).use { input ->
                    bundle.outputStream().use { input.copyTo(it) }
                }
            }
            val streamFile = File(dir, "bundle.stream")
            val decoded = streamFile.outputStream().use { out ->
                UnityFsBundleDecoder.decode(bundle, out)
            } ?: error("merged data.unity3d no longer decodes")
            val membersDir = File(dir, "members").apply { mkdirs() }
            val members = decoded.blockInfo.nodes.mapIndexedNotNull { index, node ->
                if (node.size <= 0) return@mapIndexedNotNull null
                val file = File(membersDir, "member-$index")
                UnitySceneTextApkLocalizer.extractStreamRange(
                    streamFile, node.offset, node.size, file
                )
                node.path.substringAfterLast('/').lowercase() to file
            }
            val managers = members.firstOrNull { it.first == "globalgamemanagers.assets" }
                ?: error("merged bundle lost globalgamemanagers.assets")
            val managersInspection = managers.second.inputStream().use {
                UnitySerializedFileInspector.inspect(it, managers.second.length())
            } ?: error("globalgamemanagers.assets no longer inspectable after merge")
            val monoScriptClasses = UnityMonoBehaviourSceneText.indexMonoScriptClasses(
                managers.second, managersInspection
            )

            val containerName = Regex(
                "^(resources\\.assets|sharedassets\\d+\\.assets|level\\d+)(\\.split\\d+)?$"
            )
            val dynamicAssets = mutableListOf<Triple<String, String, Long>>()
            val fontsByContainer = LinkedHashMap<String, Map<Long, UnityEmbeddedFont>>()
            members.filter { containerName.matches(it.first) }.forEach { (name, file) ->
                val inspection = file.inputStream().use {
                    UnitySerializedFileInspector.inspect(it, file.length())
                } ?: return@forEach
                if (inspection.typeTable == null || inspection.objectTable == null) {
                    return@forEach
                }
                UnityTmpFontAssetInspector.inspectTmpFontAssets(
                    file, inspection, monoScriptClasses
                ).filter {
                    it.population == UnityTmpFontAssetInspector.AtlasPopulation.DYNAMIC
                }.forEach { dynamicAssets += Triple(name, it.name, it.sourceFontPathId) }
                fontsByContainer[name] = UnitySerializedFontPatcher.scanEmbeddedFonts(
                    file, inspection.header, inspection.typeTable, inspection.objectTable
                ).associateBy { it.pathId }
            }

            assertTrue(
                "${apk.name}: expected at least one dynamic TMP asset after merge",
                dynamicAssets.isNotEmpty()
            )
            dynamicAssets.forEach { (container, name, sourcePathId) ->
                assertTrue(
                    "dynamic TMP asset $name in $container has no source font reference",
                    sourcePathId != 0L
                )
                val candidates = fontsByContainer.entries.mapNotNull { (where, fonts) ->
                    fonts[sourcePathId]?.let { where to it }
                }
                assertEquals(
                    "source font resolution for $name must be unambiguous",
                    1, candidates.size
                )
                val (where, font) = candidates.single()
                val missing = ArabicShaper.emittedCodepoints.count { cp ->
                    !font.profile.supports(cp)
                }
                assertEquals(
                    "dynamic TMP source font ${font.name} ($where) for $name must " +
                        "cover every pre-shaped codepoint after the merge",
                    0, missing
                )
            }
        } finally {
            dir.deleteRecursively()
        }
    }

    private fun tmpScan(
        apk: File,
        workName: String
    ): UnityTmpFontAssetInspector.TmpFontAssetApkScan {
        val dir = createTempDir(workName)
        try {
            return UnityTmpFontAssetInspector.inspectApkForTmpFontAssets(apk, dir)
                ?: error("TMP font asset scan returned no data for ${apk.name}")
        } finally {
            dir.deleteRecursively()
        }
    }

    @Test
    fun flappyBappyMetadataV31Inventory() {
        val inventory = metadataInventory(
            fixtureApk(
                "ARABIFY_FLAPPYBAPPY_APK",
                "../build/unity6-game-inputs/Flappy.Bappy.arm64-v8a.apk"
            )
        )
        assertEquals(31, inventory.metadataVersion)
        assertEquals(9808, inventory.literalCount)
        assertTrue(
            "English-UI candidate count out of sane band: ${inventory.translatableEnglishCount}",
            inventory.translatableEnglishCount in 1000..9000
        )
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

    private fun forEachBundleMember(apk: File, visit: (String, ByteArray) -> Unit) {
        val dir = createTempDir("il2cpp-bundle")
        try {
            val bundle = File(dir, "data.unity3d")
            ZipFile(apk).use { zip ->
                val entry = zip.getEntry("assets/bin/Data/data.unity3d") ?: return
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
