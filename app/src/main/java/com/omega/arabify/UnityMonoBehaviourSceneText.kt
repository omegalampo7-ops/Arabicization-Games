package com.omega.arabify

import java.io.File
import java.io.RandomAccessFile
import java.nio.ByteBuffer
import java.nio.ByteOrder

/**
 * Read-side inventory of user-visible UI text inside raw SerializedFile scene
 * assets (level0, level1, ...), the format where every real Unity Mono game
 * surveyed so far keeps its UI strings (UnityEngine.UI.Text / TMP m_Text in
 * MonoBehaviour objects), which is why the TextAsset-only Mono lane honestly
 * refuses them.
 *
 * MonoBehaviour field layouts are not self-describing in release builds (no
 * embedded type trees for classId 114), so targeting resolves each object's
 * m_Script pointer through the file's externals table to its MonoScript's
 * class name (indexed from globalgamemanagers.assets, classId 115). Only
 * objects whose script class is a known UI text component are reported, and
 * only their m_Text string - neighbouring strings such as Button state
 * triggers ("Normal"), input axes ("Horizontal") or audio names are never
 * text to translate.
 *
 * Split scenes (level0.split0..N) are a single logical SerializedFile and
 * must be concatenated in order before inspection (see [assembleSplitFile]).
 */
internal object UnityMonoBehaviourSceneText {

    /** Script classes whose MonoBehaviour carries user-visible text in m_Text / m_text. */
    // Legacy UnityEngine.UI.Text (m_Text) and TextMeshPro components
    // (TextMeshProUGUI / TextMeshPro, m_text) both serialize their display
    // string as the single user-facing string after the MonoBehaviour base
    // strings, which the single-candidate scan below locates without a
    // version-specific field walk. (In the TMP 2.0.x field order the Graphic
    // and MaskableGraphic base fields carry no strings, and m_text is the
    // first TMP_Text field.) TMP markup-bearing values are still skipped
    // (see below); any extra serialized string makes the component ambiguous
    // and it is skipped by the existing single-candidate rule.
    private val UI_TEXT_SCRIPT_CLASSES = setOf("Text", "TextMeshProUGUI", "TextMeshPro")

    /** TMP classes parse rich-text markup ("<b>..</b>") at render time. */
    private val TMP_TEXT_SCRIPT_CLASSES = setOf("TextMeshProUGUI", "TextMeshPro")

    private const val MONO_BEHAVIOUR_CLASS_ID = 114
    private const val MONO_SCRIPT_CLASS_ID = 115
    private const val MAX_OBJECT_PAYLOAD_BYTES = 4L * 1024L * 1024L
    private const val MAX_CANDIDATE_STRING_BYTES = 64 * 1024

    data class SceneTextEntry(
        val pathId: Long,
        val byteStart: Long,
        val byteSize: Long,
        val absoluteDataOffset: Long,
        val scriptClass: String,
        /** Offset of the m_Text length prefix inside the object payload. */
        val textFieldOffset: Int,
        val value: String,
    )

    /**
     * Concatenates `base.split0..splitN` (in numeric order) into [target].
     * Returns false when no split parts exist for [base].
     */
    fun assembleSplitFile(parts: List<File>, target: File): Boolean {
        if (parts.isEmpty()) return false
        val indexed = parts.map { p -> p to (p.name.substringAfterLast(".split").toIntOrNull() ?: return false) }
        val ordered = indexed.sortedBy { it.second }.map { it.first }
        target.outputStream().use { out -> ordered.forEach { it.inputStream().use { p -> p.copyTo(out) } } }
        return true
    }

    /** Indexes MonoScript pathId to script class name (e.g. "Text", "AudioManager"). */
    fun indexMonoScriptClasses(
        managersAssets: File,
        inspection: UnitySerializedFileInspection,
    ): Map<Long, String> {
        val table = inspection.objectTable ?: return emptyMap()
        val types = inspection.typeTable ?: return emptyMap()
        val order = byteOrderOf(inspection.header)
        val index = mutableMapOf<Long, String>()
        table.objects.forEach { info ->
            val classId = UnityTextAssetReader.findTypeRecord(inspection.header, types, info)?.classId
                ?: info.classId ?: return@forEach
            if (classId != MONO_SCRIPT_CLASS_ID || info.byteSize !in 8..MAX_OBJECT_PAYLOAD_BYTES) return@forEach
            val payload = readPayload(managersAssets, info) ?: return@forEach
            val strings = scanLengthPrefixedStrings(payload, order, minLength = 1)
            // MonoScript layout starts with m_Name; for scripts that equals the class name.
            if (strings.isNotEmpty()) index[info.pathId] = strings.first().second
        }
        return index
    }

    /**
     * Lists the UI text entries of one parsed scene file. [monoScriptClasses]
     * maps MonoScript pathIds in referenced manager/shared files to class
     * names (see [indexMonoScriptClasses]). Objects whose script cannot be
     * resolved are skipped (never guessed into scope).
     */
    fun scanSceneText(
        sceneFile: File,
        inspection: UnitySerializedFileInspection,
        monoScriptClasses: Map<Long, String>,
    ): List<SceneTextEntry> {
        val table = inspection.objectTable ?: return emptyList()
        val types = inspection.typeTable ?: return emptyList()
        val externals = inspection.trailingMetadata?.externals ?: emptyList()
        val longIds = inspection.header.formatVersion >= 14
        val order = byteOrderOf(inspection.header)
        val entries = mutableListOf<SceneTextEntry>()
        table.objects.forEach { info ->
            val classId = UnityTextAssetReader.findTypeRecord(inspection.header, types, info)?.classId
                ?: info.classId ?: return@forEach
            if (classId != MONO_BEHAVIOUR_CLASS_ID || info.byteSize !in 24..MAX_OBJECT_PAYLOAD_BYTES) return@forEach
            val payload = readPayload(sceneFile, info) ?: return@forEach
            val buffer = ByteBuffer.wrap(payload).order(order)
            // MonoBehaviour base layout: m_GameObject PPtr (12B), m_Enabled u8 (+3 align), m_Script PPtr.
            val scriptFileId = buffer.getInt(16)
            val scriptPathId = if (longIds) buffer.getLong(20) else buffer.getInt(20).toLong()
            val inScope = when {
                scriptFileId == 0 -> monoScriptClasses.containsKey(scriptPathId)
                scriptFileId - 1 in externals.indices ->
                    externals[scriptFileId - 1].path.contains("globalgamemanagers.assets") &&
                        monoScriptClasses.containsKey(scriptPathId)
                else -> false
            }
            if (!inScope) return@forEach
            val scriptClass = monoScriptClasses.getValue(scriptPathId)
            if (scriptClass !in UI_TEXT_SCRIPT_CLASSES) return@forEach
            // MonoBehaviour serializes two base strings before script fields:
            // m_Name, then m_EditorClassIdentifier (Unity 2018.3+). They are
            // object metadata, never user-facing text. Skip them by their
            // length-prefixed layout before looking for the component text.
            val unityVersion = inspection.metadataPrefix?.unityVersion ?: return@forEach
            val scriptPointerSize = if (longIds) 12 else 8
            val afterName = skipLengthPrefixedString(
                payload, 16 + scriptPointerSize, order, info.absoluteDataOffset
            ) ?: return@forEach
            val afterEditorClassIdentifier = if (hasEditorClassIdentifier(unityVersion)) {
                skipLengthPrefixedString(payload, afterName, order, info.absoluteDataOffset)
                    ?: return@forEach
            } else afterName

            val candidates = scanLengthPrefixedStrings(
                payload, order, minLength = 1, startOffset = afterEditorClassIdentifier
            ).filter { it.second.isNotEmpty() }
            // More than one candidate means the object has additional serialized
            // strings (for example event callbacks). Its m_Text field is ambiguous,
            // so preserve it rather than rewriting the wrong string.
            if (candidates.size != 1) return@forEach
            val textField = candidates.single()
            // TMP components interpret "<...>" as rich-text markup. Rewriting a
            // tagged string without tag-aware translation could mangle the
            // markup, so skip those entries honestly instead. Legacy UI.Text
            // renders "<" literally, so no gate applies there.
            if (scriptClass in TMP_TEXT_SCRIPT_CLASSES && textField.second.contains('<')) return@forEach
            entries += SceneTextEntry(
                pathId = info.pathId,
                byteStart = info.byteStart,
                byteSize = info.byteSize,
                absoluteDataOffset = info.absoluteDataOffset,
                scriptClass = scriptClass,
                textFieldOffset = textField.first,
                value = textField.second,
            )
        }
        return entries
    }

    /**
     * Scans a MonoBehaviour payload for length-prefixed UTF-8 strings
     * (int32 byte length, bytes, 4-byte alignment). Conservative: printable
     * ASCII with at least one letter only; positions advance past accepted
     * strings, one dword otherwise.
     */
    internal fun scanLengthPrefixedStrings(
        payload: ByteArray,
        order: ByteOrder,
        minLength: Int,
        startOffset: Int = 0,
    ): List<Pair<Int, String>> {
        val out = mutableListOf<Pair<Int, String>>()
        if (startOffset !in 0..payload.size) return out
        var pos = startOffset
        while (pos + 4 <= payload.size) {
            val len = ByteBuffer.wrap(payload, pos, 4).order(order).int
            if (len in minLength..MAX_CANDIDATE_STRING_BYTES && pos + 4 + len <= payload.size) {
                val bytes = payload.copyOfRange(pos + 4, pos + 4 + len)
                if (len == 0) {
                    out.add(pos to "")
                    pos += 4
                    continue
                }
                if (bytes.all { it in 0x20.toByte()..0x7E.toByte() } &&
                    bytes.any { it in 'A'.code.toByte()..'z'.code.toByte() }
                ) {
                    out.add(pos to String(bytes, Charsets.UTF_8))
                    pos += 4 + len
                    continue
                }
            }
            pos += 4
        }
        return out
    }

    /** Skips one validated UTF-8 SerializedFile string and its absolute 4-byte alignment. */
    internal fun skipLengthPrefixedString(
        payload: ByteArray,
        offset: Int,
        order: ByteOrder,
        absoluteDataOffset: Long,
    ): Int? {
        if (offset < 0 || offset > payload.size - 4) return null
        val length = ByteBuffer.wrap(payload, offset, 4).order(order).int
        if (length !in 0..MAX_CANDIDATE_STRING_BYTES) return null
        val end = offset.toLong() + 4L + length.toLong()
        if (end > payload.size.toLong()) return null
        try {
            Charsets.UTF_8.newDecoder()
                .onMalformedInput(java.nio.charset.CodingErrorAction.REPORT)
                .onUnmappableCharacter(java.nio.charset.CodingErrorAction.REPORT)
                .decode(ByteBuffer.wrap(payload, offset + 4, length))
        } catch (_: Exception) {
            return null
        }
        val absoluteEnd = try {
            Math.addExact(absoluteDataOffset, end)
        } catch (_: ArithmeticException) {
            return null
        }
        val alignedAbsolute = try {
            (Math.addExact(absoluteEnd, 3L) / 4L) * 4L
        } catch (_: ArithmeticException) {
            return null
        }
        val nextOffset = alignedAbsolute - absoluteDataOffset
        if (nextOffset !in 0L..payload.size.toLong()) return null
        return nextOffset.toInt()
    }

    internal fun hasEditorClassIdentifier(unityVersion: String): Boolean {
        val match = Regex("^(\\d+)\\.(\\d+)").find(unityVersion) ?: return false
        val major = match.groupValues[1].toIntOrNull() ?: return false
        val minor = match.groupValues[2].toIntOrNull() ?: return false
        return major > 2018 || (major == 2018 && minor >= 3)
    }

    internal fun readPayload(file: File, info: UnitySerializedObjectInfo): ByteArray? {
        if (info.byteSize !in 1..MAX_OBJECT_PAYLOAD_BYTES) return null
        return runCatching {
            val data = ByteArray(info.byteSize.toInt())
            RandomAccessFile(file, "r").use { source ->
                source.seek(info.absoluteDataOffset)
                source.readFully(data)
            }
            data
        }.getOrNull()
    }

    internal fun byteOrderOf(header: UnitySerializedHeader): ByteOrder = when (header.endian) {
        "little" -> ByteOrder.LITTLE_ENDIAN
        else -> ByteOrder.BIG_ENDIAN
    }
}
