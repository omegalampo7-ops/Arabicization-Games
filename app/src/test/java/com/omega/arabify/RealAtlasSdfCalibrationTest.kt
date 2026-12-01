package com.omega.arabify
import java.io.File
import java.util.zip.ZipFile
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test

/**
 * Calibrates SdfRasterizer against the real Unity TMP atlas of the pinned
 * NeonDrop APK (static LiberationSans SDF, padding 9, point size 86). Skipped
 * unless ARABIFY_NEONDROP_APK points at the pinned APK.
 */
class RealAtlasSdfCalibrationTest {
    private fun i32(b: ByteArray, o: Int) =
        (b[o].toInt() and 0xFF) or ((b[o + 1].toInt() and 0xFF) shl 8) or
            ((b[o + 2].toInt() and 0xFF) shl 16) or ((b[o + 3].toInt() and 0xFF) shl 24)

    @Test
    fun rasterizerMatchesRealLiberationSdfAtlasWithinFourLevels() {
        val apkPath = System.getenv("ARABIFY_NEONDROP_APK")
        assumeTrue("ARABIFY_NEONDROP_APK not set", apkPath != null)
        val apk = File(apkPath!!)
        val dir = createTempDir("sdf-calibration")
        try {
            val bundle = File(dir, "data.unity3d")
            ZipFile(apk).use { zip ->
                zip.getInputStream(zip.getEntry("assets/bin/Data/data.unity3d")).use { input ->
                    bundle.outputStream().use { input.copyTo(it) }
                }
            }
            val streamFile = File(dir, "bundle.stream")
            val decoded = streamFile.outputStream().use { UnityFsBundleDecoder.decode(bundle, it) }!!
            val members = HashMap<String, File>()
            decoded.blockInfo.nodes.forEachIndexed { index, node ->
                if (node.size <= 0) return@forEachIndexed
                val file = File(dir, "member-$index")
                UnitySceneTextApkLocalizer.extractStreamRange(streamFile, node.offset, node.size, file)
                members[node.path.substringAfterLast('/').lowercase()] = file
            }
            val assets = members.getValue("resources.assets")
            val inspection = assets.inputStream().use {
                UnitySerializedFileInspector.inspect(it, assets.length())
            }!!
            val objects = inspection.objectTable!!.objects.associateBy { it.pathId }
            // Pinned APK: pathId 1379 is the static LiberationSans SDF TMP asset.
            val payload = UnityMonoBehaviourSceneText.readPayload(assets, objects.getValue(1379L))!!
            val tables = (0..600).firstNotNullOf { UnityTmpStaticFontTables.parse(payload, it, true) }
            assertEquals(9, tables.atlasPadding)
            assertEquals(1024, tables.atlasWidth)

            val texObj = objects.getValue(tables.atlasTextures.first().pathId)
            val tex = UnityMonoBehaviourSceneText.readPayload(assets, texObj)!!
            val nameLen = i32(tex, 0)
            val p = (4 + nameLen + 3) and 3.inv()
            assertEquals(1024, i32(tex, p + 4))
            assertEquals(1024, i32(tex, p + 8))
            assertEquals(1024 * 1024, i32(tex, p + 12))
            assertEquals(1, i32(tex, p + 20)) // Alpha8 (after m_MipsStripped)
            val pathLen = 21 // "resources.assets.resS"
            val tail = tex.size - (4 + ((pathLen + 3) and 3.inv()))
            assertEquals(pathLen, i32(tex, tail))
            assertEquals("resources.assets.resS", String(tex, tail + 4, pathLen))
            val streamSize = i32(tex, tail - 4)
            val streamOffset = i32(tex, tail - 12)
            assertEquals(1024 * 1024, streamSize)
            val atlas = ByteArray(streamSize)
            java.io.RandomAccessFile(members.getValue("resources.assets.ress"), "r").use {
                it.seek(streamOffset.toLong()); it.readFully(atlas)
            }

            val liberation = members.filterKeys { Regex("^(resources|sharedassets\\d+)\\.assets$").matches(it) }
                .values.flatMap { file ->
                    val insp = file.inputStream().use {
                        UnitySerializedFileInspector.inspect(it, file.length())
                    } ?: return@flatMap emptyList()
                    if (insp.typeTable == null || insp.objectTable == null) return@flatMap emptyList()
                    UnitySerializedFontPatcher.scanEmbeddedFonts(
                        file, insp.header, insp.typeTable!!, insp.objectTable!!
                    )
                }.first { it.name.contains("Liberation", ignoreCase = true) }
            val font = TrueTypeOutlines.parse(liberation.fontBytes)!!
            val glyphsByIndex = tables.glyphs.associateBy { it.index }
            val report = StringBuilder()
            listOf('H', 'O', 'l', 'a', 'g').forEach { ch ->
                val character = tables.characters.first { it.unicode == ch.code }
                val g = glyphsByIndex.getValue(character.glyphIndex)
                val gid = font.glyphId(ch.code)
                val sdf = SdfRasterizer.render(
                    TrueTypeOutlines.flatten(font.outline(gid)!!), font.unitsPerEm,
                    86.0, tables.atlasPadding, tables.atlasPadding + 1.0, font.advance(gid),
                    g.rectWidth, g.rectHeight,
                )!!
                assertEquals("$ch width", g.rectWidth + 2 * tables.atlasPadding, sdf.width)
                assertEquals("$ch height", g.rectHeight + 2 * tables.atlasPadding, sdf.height)
                var sum = 0L
                for (row in 0 until sdf.height) for (col in 0 until sdf.width) {
                    val ax = g.rectX - tables.atlasPadding + col
                    val ay = g.rectY - tables.atlasPadding + row
                    val real = atlas[ay * 1024 + ax].toInt() and 0xFF
                    val mine = sdf.alpha[row * sdf.width + col].toInt() and 0xFF
                    sum += kotlin.math.abs(real - mine)
                }
                val mean = sum.toDouble() / (sdf.width * sdf.height)
                report.append("$ch mean=${"%.2f".format(mean)} ")
                assertTrue("$ch mean abs error $mean over 4.0 levels", mean < 4.0)
            }
            println("SDF calibration: $report")
        } finally {
            dir.deleteRecursively()
        }
    }

    @Test
    fun streamedTexture2DParsesAndResizesOnRealNeonDropAtlas() {
        val apkPath = System.getenv("ARABIFY_NEONDROP_APK")
        assumeTrue("ARABIFY_NEONDROP_APK not set", apkPath != null)
        val dir = createTempDir("tex-resize")
        try {
            val bundle = File(dir, "data.unity3d")
            ZipFile(File(apkPath!!)).use { zip ->
                zip.getInputStream(zip.getEntry("assets/bin/Data/data.unity3d")).use { input ->
                    bundle.outputStream().use { input.copyTo(it) }
                }
            }
            val streamFile = File(dir, "bundle.stream")
            val decoded = streamFile.outputStream().use { UnityFsBundleDecoder.decode(bundle, it) }!!
            var assets: File? = null
            decoded.blockInfo.nodes.forEachIndexed { index, node ->
                if (node.size <= 0 || node.path.substringAfterLast('/').lowercase() != "resources.assets") return@forEachIndexed
                assets = File(dir, "m$index").also {
                    UnitySceneTextApkLocalizer.extractStreamRange(streamFile, node.offset, node.size, it)
                }
            }
            val file = assets!!
            val inspection = file.inputStream().use { UnitySerializedFileInspector.inspect(it, file.length()) }!!
            val obj = inspection.objectTable!!.objects.first { it.pathId == 13L }
            val payload = UnityMonoBehaviourSceneText.readPayload(file, obj)!!
            val info = UnityTexture2DStreamed.parse(payload)!!
            assertEquals(1024, info.width)
            assertEquals(1024, info.height)
            assertEquals("resources.assets.resS", info.streamPath)
            assertEquals(7232L, info.streamOffset)
            val grown = UnityTexture2DStreamed.withHeight(payload, info, 2048, 1_048_576L * 3)!!
            assertEquals(payload.size, grown.size)
            val after = UnityTexture2DStreamed.parse(grown)!!
            assertEquals(2048, after.height)
            assertEquals(2048 * 1024, after.streamSize)
            assertEquals(1_048_576L * 3, after.streamOffset)
            // only the four patched fields differ
            val diff = payload.indices.count { payload[it] != grown[it] }
            assertTrue("changed bytes $diff", diff in 1..16)
            assertNull(UnityTexture2DStreamed.withHeight(payload, info, 1024, 0))
        } finally {
            dir.deleteRecursively()
        }
    }

    @Test
    fun objectReplacerGrowsTmpAssetAndPatchesTextureInRealResourcesAssets() {
        val apkPath = System.getenv("ARABIFY_NEONDROP_APK")
        assumeTrue("ARABIFY_NEONDROP_APK not set", apkPath != null)
        val dir = createTempDir("obj-replace")
        try {
            val bundle = File(dir, "data.unity3d")
            ZipFile(File(apkPath!!)).use { zip ->
                zip.getInputStream(zip.getEntry("assets/bin/Data/data.unity3d")).use { input ->
                    bundle.outputStream().use { input.copyTo(it) }
                }
            }
            val streamFile = File(dir, "bundle.stream")
            val decoded = streamFile.outputStream().use { UnityFsBundleDecoder.decode(bundle, it) }!!
            var assets: File? = null
            decoded.blockInfo.nodes.forEachIndexed { index, node ->
                if (node.size <= 0 || node.path.substringAfterLast('/').lowercase() != "resources.assets") return@forEachIndexed
                assets = File(dir, "m$index").also {
                    UnitySceneTextApkLocalizer.extractStreamRange(streamFile, node.offset, node.size, it)
                }
            }
            val file = assets!!
            fun inspect(f: File) = f.inputStream().use { UnitySerializedFileInspector.inspect(it, f.length()) }!!
            val before = inspect(file)
            val tmpObj = before.objectTable!!.objects.first { it.pathId == 1379L }
            val tmpPayload = UnityMonoBehaviourSceneText.readPayload(file, tmpObj)!!
            val modeOffset = (0..600).first { UnityTmpStaticFontTables.parse(tmpPayload, it, true) != null }
            val tables = UnityTmpStaticFontTables.parse(tmpPayload, modeOffset, true)!!
            val grownTmp = UnityTmpAtlasGrowth.growHeight(tmpPayload, tables, true, 2048)!!

            val step1 = File(dir, "step1.assets")
            assertTrue(UnitySerializedObjectReplacer.replacePayload(
                file, step1, before.header, before.typeTable!!, before.objectTable!!, 1379L, grownTmp
            ))
            assertEquals(0L, (step1.length() - file.length()) % 8L)
            assertEquals(file.length() + 16, step1.length())

            val mid = inspect(step1)
            val texObj = mid.objectTable!!.objects.first { it.pathId == 13L }
            val texPayload = UnityMonoBehaviourSceneText.readPayload(step1, texObj)!!
            val texInfo = UnityTexture2DStreamed.parse(texPayload)!!
            val grownTex = UnityTexture2DStreamed.withHeight(texPayload, texInfo, 2048, 1_048_576L * 3)!!
            val step2 = File(dir, "step2.assets")
            assertTrue(UnitySerializedObjectReplacer.replacePayload(
                step1, step2, mid.header, mid.typeTable!!, mid.objectTable!!, 13L, grownTex
            ))
            assertEquals(step1.length(), step2.length())

            val after = inspect(step2)
            val reread = UnityMonoBehaviourSceneText.readPayload(
                step2, after.objectTable!!.objects.first { it.pathId == 1379L }
            )!!
            val t2 = UnityTmpStaticFontTables.parse(reread, modeOffset, true)!!
            assertEquals(2048, t2.atlasHeight)
            assertEquals(tables.glyphs, t2.glyphs)
            assertEquals(2048, UnityTexture2DStreamed.parse(
                UnityMonoBehaviourSceneText.readPayload(
                    step2, after.objectTable!!.objects.first { it.pathId == 13L }
                )!!
            )!!.height)
            // an odd-sized payload (not a multiple of 8) is padded and still reads back exactly
            val odd = grownTmp + ByteArray(5)
            val oddFile = File(dir, "odd.assets")
            assertTrue(UnitySerializedObjectReplacer.replacePayload(
                file, oddFile, before.header, before.typeTable!!, before.objectTable!!, 1379L, odd,
            ))
            assertEquals(0L, (oddFile.length() - file.length()) % 8L)
            val oddInspect = inspect(oddFile)
            assertEquals(
                odd.size.toLong(),
                oddInspect.objectTable!!.objects.first { it.pathId == 1379L }.byteSize,
            )
            // unknown object is refused
            assertTrue(!UnitySerializedObjectReplacer.replacePayload(
                file, File(dir, "bad.assets"), before.header, before.typeTable!!, before.objectTable!!,
                -5L, tmpPayload,
            ))
        } finally {
            dir.deleteRecursively()
        }
    }
}
