package com.omega.arabify

import java.io.File
import java.io.RandomAccessFile

/**
 * Applies the static-atlas Arabic build to a UnityFS bundle: patches the TMP
 * font asset object and its Texture2D inside the SerializedFile member,
 * appends the taller atlas to the matching .resS member and rebuilds the
 * bundle with UnityFsBundleRewriter. Read back and checked before returning.
 */
internal object UnityTmpStaticBundlePatcher {
    data class Report(
        val addedUnicodes: List<Int>,
        val skipped: List<Int>,
        val newAtlasWidth: Int,
        val newAtlasHeight: Int,
        val materialsPatched: Int,
        val outputBytes: Long,
    )

    fun patch(
        bundle: File,
        output: File,
        serializedMemberName: String,
        tmpPathId: Long,
        fontBytes: ByteArray,
        codepoints: Collection<Int>,
        workDir: File,
    ): Report? {
        workDir.mkdirs()
        val stream = File(workDir, "bundle.stream")
        val decoded = stream.outputStream().use { UnityFsBundleDecoder.decode(bundle, it) } ?: return null
        fun nodeFor(name: String) = decoded.blockInfo.nodes.firstOrNull {
            it.size > 0 && it.path.substringAfterLast('/').equals(name, ignoreCase = true)
        }
        val serializedNode = nodeFor(serializedMemberName) ?: return null
        val serialized = File(workDir, "serialized.assets")
        UnitySceneTextApkLocalizer.extractStreamRange(stream, serializedNode.offset, serializedNode.size, serialized)
        val inspection = serialized.inputStream().use {
            UnitySerializedFileInspector.inspect(it, serialized.length())
        } ?: return null
        val typeTable = inspection.typeTable ?: return null
        val table = inspection.objectTable ?: return null
        val tmpObject = table.objects.firstOrNull { it.pathId == tmpPathId } ?: return null
        val tmpPayload = UnityMonoBehaviourSceneText.readPayload(serialized, tmpObject) ?: return null
        val modeOffset = (0..600).firstOrNull { UnityTmpStaticFontTables.parse(tmpPayload, it, true) != null }
            ?: return null
        val tables = UnityTmpStaticFontTables.parse(tmpPayload, modeOffset, true) ?: return null
        val atlasRef = tables.atlasTextures.singleOrNull()?.takeIf { it.fileId == 0 } ?: return null
        val texObject = table.objects.firstOrNull { it.pathId == atlasRef.pathId } ?: return null
        val texPayload = UnityMonoBehaviourSceneText.readPayload(serialized, texObject) ?: return null
        val texInfo = UnityTexture2DStreamed.parse(texPayload) ?: return null
        if (texInfo.width != tables.atlasWidth || texInfo.height != tables.atlasHeight) return null
        val resSNode = nodeFor(texInfo.streamPath) ?: return null
        val oldAtlas = ByteArray(texInfo.streamSize)
        if (texInfo.streamOffset < 0 || texInfo.streamOffset + texInfo.streamSize > resSNode.size) return null
        RandomAccessFile(stream, "r").use {
            it.seek(resSNode.offset + texInfo.streamOffset); it.readFully(oldAtlas)
        }

        val newHeight = tables.atlasHeight * 2
        val built = UnityTmpStaticAtlasBuilder.build(
            tmpPayload, true, oldAtlas, fontBytes, codepoints, newHeight
        ) ?: return null

        // resS: old member untouched, new atlas appended on a 16-byte boundary.
        val newResS = File(workDir, "new.resS")
        val newOffset = (resSNode.size + 15L) / 16L * 16L
        RandomAccessFile(stream, "r").use { source ->
            newResS.outputStream().buffered().use { out ->
                source.seek(resSNode.offset)
                val buf = ByteArray(1 shl 20)
                var left = resSNode.size
                while (left > 0) {
                    val n = source.read(buf, 0, minOf(buf.size.toLong(), left).toInt())
                    if (n < 0) return null
                    out.write(buf, 0, n); left -= n
                }
                out.write(ByteArray((newOffset - resSNode.size).toInt()))
                out.write(built.atlas)
            }
        }
        val newTex = UnityTexture2DStreamed.withHeight(texPayload, texInfo, newHeight, newOffset) ?: return null

        val step1 = File(workDir, "step1.assets")
        if (!UnitySerializedObjectReplacer.replacePayload(
                serialized, step1, inspection.header, typeTable, table, tmpPathId, built.tmpPayload
            )
        ) return null
        val mid = step1.inputStream().use { UnitySerializedFileInspector.inspect(it, step1.length()) } ?: return null
        val step2 = File(workDir, "step2.assets")
        if (!UnitySerializedObjectReplacer.replacePayload(
                step1, step2, mid.header, mid.typeTable ?: return null, mid.objectTable ?: return null,
                atlasRef.pathId, newTex
            )
        ) return null

        // Materials sharing the grown atlas carry _TextureHeight; keep them in step.
        var current = step2
        var materialsPatched = 0
        val afterObjects = step2.inputStream().use { UnitySerializedFileInspector.inspect(it, step2.length()) }
            ?: return null
        afterObjects.objectTable!!.objects.filter { it.byteSize < 4096 }.forEach { o ->
            val payload = UnityMonoBehaviourSceneText.readPayload(current, o) ?: return@forEach
            val patched = UnityMaterialTextureSize.growHeight(
                payload, atlasRef.pathId, texInfo.height, newHeight
            ) ?: return null
            if (patched === payload) return@forEach
            val insp = current.inputStream().use { UnitySerializedFileInspector.inspect(it, current.length()) }
                ?: return null
            val next = File(workDir, "mat-${o.pathId}.assets")
            if (!UnitySerializedObjectReplacer.replacePayload(
                    current, next, insp.header, insp.typeTable ?: return null,
                    insp.objectTable ?: return null, o.pathId, patched
                )
            ) return null
            current = next
            materialsPatched++
        }

        UnityFsBundleRewriter.rewriteNodes(
            bundle, output,
            mapOf(serializedNode.path to current, resSNode.path to newResS),
        )

        return Report(built.addedUnicodes, built.skipped, built.atlasWidth, built.atlasHeight, materialsPatched, output.length())
    }
}
