package com.omega.arabify

import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder

/**
 * Read-only detection of TextMeshPro font assets (TMP_FontAsset) inside
 * SerializedFile containers and, when the layout is recognized, their atlas
 * population mode. The mode decides whether Arabic rendering is even
 * reachable for a game's TMP text:
 *
 * - STATIC atlases bake glyph tables and SDF textures at build time. Adding
 *   Arabic would require regenerating the atlas, which this pipeline does
 *   not do: static TMP rendering stays honestly unsupported.
 * - DYNAMIC assets rasterize glyphs at runtime from their source Font
 *   object, which ships as an ordinary classID-128 Font and is therefore
 *   already covered by the font-coverage stage's Arabic merge.
 *
 * Layout contract (verified against the TMP 2.0.x sources that ship with
 * Unity 2019.3-2020.x): every classID-114 object serializes the MonoBehaviour
 * base (m_GameObject PPtr, m_Enabled, m_Script PPtr, m_Name,
 * m_EditorClassIdentifier for Unity 2018.3+), then the TMP_Asset base
 * (hashCode int32, material PPtr, materialHashCode int32), then
 * TMP_FontAsset fields in declaration order: m_Version string,
 * m_SourceFontFileGUID string, m_SourceFontFile PPtr, m_AtlasPopulationMode
 * int32 (0 = Static, 1 = Dynamic). The m_Version string ("1.1.0" in TMP
 * 2.0.x) gates the walk: any other version, a structurally different
 * payload, or an unrecognized enum value yields UNKNOWN_LAYOUT rather than a
 * guessed answer.
 */
internal object UnityTmpFontAssetInspector {

    enum class AtlasPopulation { STATIC, DYNAMIC, UNKNOWN_LAYOUT }

    data class TmpFontAssetInfo(
        val pathId: Long,
        val name: String,
        val population: AtlasPopulation,
        /** m_SourceFontFile target pathId (0 = no source font reference). */
        val sourceFontPathId: Long,
    )

    private const val MONO_BEHAVIOUR_CLASS_ID = 114
    private const val MAX_OBJECT_PAYLOAD_BYTES = 4L * 1024L * 1024L
    private const val TMP_FONT_ASSET_CLASS = "TMP_FontAsset"
    private const val SUPPORTED_TMP_VERSION = "1.1.0"

    fun inspectTmpFontAssets(
        assetFile: File,
        inspection: UnitySerializedFileInspection,
        monoScriptClasses: Map<Long, String>,
    ): List<TmpFontAssetInfo> {
        val table = inspection.objectTable ?: return emptyList()
        val types = inspection.typeTable ?: return emptyList()
        val externals = inspection.trailingMetadata?.externals ?: emptyList()
        val longIds = inspection.header.formatVersion >= 14
        val order = UnityMonoBehaviourSceneText.byteOrderOf(inspection.header)
        val unityVersion = inspection.metadataPrefix?.unityVersion ?: ""
        val out = mutableListOf<TmpFontAssetInfo>()
        table.objects.forEach { info ->
            val classId = UnityTextAssetReader.findTypeRecord(inspection.header, types, info)?.classId
                ?: info.classId ?: return@forEach
            if (classId != MONO_BEHAVIOUR_CLASS_ID || info.byteSize !in 24..MAX_OBJECT_PAYLOAD_BYTES) return@forEach
            val payload = UnityMonoBehaviourSceneText.readPayload(assetFile, info) ?: return@forEach
            val buffer = ByteBuffer.wrap(payload).order(order)
            val scriptPointerSize = if (longIds) 12 else 8
            val scriptFileId = buffer.getInt(16)
            val scriptPathId = if (longIds) buffer.getLong(20) else buffer.getInt(20).toLong()
            val inScope = when {
                scriptFileId == 0 -> monoScriptClasses.containsKey(scriptPathId)
                scriptFileId - 1 in externals.indices ->
                    externals[scriptFileId - 1].path.contains("globalgamemanagers.assets") &&
                        monoScriptClasses.containsKey(scriptPathId)
                else -> false
            }
            if (!inScope || monoScriptClasses.getValue(scriptPathId) != TMP_FONT_ASSET_CLASS) return@forEach
            out += inspectObject(
                payload, info, unityVersion, longIds, order, scriptPointerSize
            )
        }
        return out
    }

    /** Walks one TMP_FontAsset payload; every structural doubt is UNKNOWN_LAYOUT. */
    private fun inspectObject(
        payload: ByteArray,
        info: UnitySerializedObjectInfo,
        unityVersion: String,
        longIds: Boolean,
        order: ByteOrder,
        scriptPointerSize: Int,
    ): TmpFontAssetInfo {
        fun unknown(name: String = "", sourceFontPathId: Long = 0L) =
            TmpFontAssetInfo(info.pathId, name, AtlasPopulation.UNKNOWN_LAYOUT, sourceFontPathId)

        val buffer = ByteBuffer.wrap(payload).order(order)
        if (unityVersion.isEmpty()) return unknown()
        val afterName = UnityMonoBehaviourSceneText.skipLengthPrefixedString(
            payload, 16 + scriptPointerSize, order, info.absoluteDataOffset
        ) ?: return unknown()
        val nameLength = buffer.getInt(16 + scriptPointerSize)
        val name = runCatching {
            String(payload, 16 + scriptPointerSize + 4, nameLength, Charsets.UTF_8)
        }.getOrDefault("")
        val afterEditorClassIdentifier = if (UnityMonoBehaviourSceneText.hasEditorClassIdentifier(unityVersion)) {
            UnityMonoBehaviourSceneText.skipLengthPrefixedString(
                payload, afterName, order, info.absoluteDataOffset
            ) ?: return unknown(name)
        } else afterName

        // TMP_Asset base: hashCode int32, material PPtr, materialHashCode int32.
        val versionOffset = afterEditorClassIdentifier + 4 + scriptPointerSize + 4
        val afterVersion = UnityMonoBehaviourSceneText.skipLengthPrefixedString(
            payload, versionOffset, order, info.absoluteDataOffset
        ) ?: return unknown(name)
        val versionLength = buffer.getInt(versionOffset)
        val version = runCatching {
            String(payload, versionOffset + 4, versionLength, Charsets.UTF_8)
        }.getOrDefault("")
        // m_Version gates the rest of the walk: only the TMP 2.0.x layout is known.
        if (version != SUPPORTED_TMP_VERSION) return unknown(name)

        val sourceFontOffset = UnityMonoBehaviourSceneText.skipLengthPrefixedString(
            payload, afterVersion, order, info.absoluteDataOffset
        ) ?: return unknown(name)
        if (sourceFontOffset + scriptPointerSize + 4 > payload.size) return unknown(name)
        val sourceFontPathId =
            if (longIds) buffer.getLong(sourceFontOffset + 4)
            else buffer.getInt(sourceFontOffset + 4).toLong()
        return when (buffer.getInt(sourceFontOffset + scriptPointerSize)) {
            0 -> TmpFontAssetInfo(info.pathId, name, AtlasPopulation.STATIC, sourceFontPathId)
            1 -> TmpFontAssetInfo(info.pathId, name, AtlasPopulation.DYNAMIC, sourceFontPathId)
            else -> unknown(name, sourceFontPathId)
        }
    }
}
