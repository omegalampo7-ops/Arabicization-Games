package com.omega.arabify

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class UnityTmpFontAssetInspectorTest {

    private fun inspect(
        scripts: List<UnityTestFixtures.MonoScriptSpec>,
        assets: List<UnityTestFixtures.TmpFontAssetSpec>,
    ): List<UnityTmpFontAssetInspector.TmpFontAssetInfo> {
        val bytes = UnityTestFixtures.serializedSceneV17(scripts, emptyList(), assets)
        val file = File.createTempFile("arabify-tmp-font-asset", ".assets")
        file.writeBytes(bytes)
        val inspection = file.inputStream().use { UnitySerializedFileInspector.inspect(it, file.length()) }!!
        val index = UnityMonoBehaviourSceneText.indexMonoScriptClasses(file, inspection)
        val result = UnityTmpFontAssetInspector.inspectTmpFontAssets(file, inspection, index)
        file.delete()
        return result
    }

    private val scripts = listOf(
        UnityTestFixtures.MonoScriptSpec(200L, "TMP_FontAsset"),
        UnityTestFixtures.MonoScriptSpec(100L, "Text"),
    )

    @Test fun detectsStaticAndDynamicFontAssets() {
        val result = inspect(
            scripts,
            listOf(
                UnityTestFixtures.TmpFontAssetSpec(
                    10L, 200L, "LiberationSans SDF",
                    sourceFontPathId = 0L, atlasPopulationMode = 0,
                ),
                UnityTestFixtures.TmpFontAssetSpec(
                    11L, 200L, "Dynamic SDF",
                    sourceFontPathId = 9001L, atlasPopulationMode = 1,
                ),
            ),
        )
        assertEquals(2, result.size)
        val static = result.single { it.pathId == 10L }
        assertEquals("LiberationSans SDF", static.name)
        assertEquals(UnityTmpFontAssetInspector.AtlasPopulation.STATIC, static.population)
        assertEquals(0L, static.sourceFontPathId)
        val dynamic = result.single { it.pathId == 11L }
        assertEquals("Dynamic SDF", dynamic.name)
        assertEquals(UnityTmpFontAssetInspector.AtlasPopulation.DYNAMIC, dynamic.population)
        assertEquals(9001L, dynamic.sourceFontPathId)
    }

    @Test fun unknownTmpVersionYieldsHonestUnknownLayout() {
        val result = inspect(
            scripts,
            listOf(
                UnityTestFixtures.TmpFontAssetSpec(
                    10L, 200L, "Old SDF", version = "0.9.9", atlasPopulationMode = 1,
                ),
            ),
        )
        assertEquals(1, result.size)
        assertEquals(UnityTmpFontAssetInspector.AtlasPopulation.UNKNOWN_LAYOUT, result[0].population)
        assertEquals("Old SDF", result[0].name)
    }

    @Test fun unrecognizedEnumValueYieldsHonestUnknownLayout() {
        val result = inspect(
            scripts,
            listOf(
                UnityTestFixtures.TmpFontAssetSpec(10L, 200L, "Future SDF", atlasPopulationMode = 7),
            ),
        )
        assertEquals(1, result.size)
        assertEquals(UnityTmpFontAssetInspector.AtlasPopulation.UNKNOWN_LAYOUT, result[0].population)
    }

    @Test fun ignoresNonTmpFontAssetObjects() {
        val result = inspect(
            scripts,
            listOf(
                UnityTestFixtures.TmpFontAssetSpec(10L, 100L, "Not A Font Asset"),
            ),
        )
        assertTrue(result.isEmpty())
    }
}
