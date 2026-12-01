package com.omega.arabify

import java.io.File
import java.io.RandomAccessFile
import java.nio.ByteOrder
import java.nio.file.Files
import java.nio.file.StandardCopyOption

/**
 * Replaces the payload of one object in a SerializedFile and fixes the
 * object table, the later objects' offsets and the file size. Reuses the
 * offset-shift routines proven by the text and font patchers. The new
 * payload size may differ from the old one only by a multiple of 16 so every
 * later object keeps its alignment. The output is re-inspected and every
 * other object must still read back byte-identical, or nothing is written.
 */
internal object UnitySerializedObjectReplacer {
    fun replacePayload(
        input: File,
        output: File,
        header: UnitySerializedHeader,
        typeTable: UnitySerializedTypeTable,
        objectTable: UnitySerializedObjectTable,
        pathId: Long,
        newPayload: ByteArray,
    ): Boolean {
        if (input.canonicalFile == output.canonicalFile) return false
        if (header.fileSize != input.length()) return false
        if (header.endian != "little" && header.endian != "big") return false
        val order = if (header.endian == "little") ByteOrder.LITTLE_ENDIAN else ByteOrder.BIG_ENDIAN
        val target = objectTable.objects.singleOrNull { it.pathId == pathId } ?: return false
        if (newPayload.isEmpty() || target.byteSize !in 1L..Int.MAX_VALUE.toLong()) return false
        val delta = newPayload.size.toLong() - target.byteSize
        if (delta % 16L != 0L || Math.abs(delta) > 16L * 1024 * 1024) return false
        val absolute = Math.addExact(header.dataOffset, target.byteStart)
        if (absolute != target.absoluteDataOffset) return false
        val metadata = ByteArray(header.metadataSize.toInt())
        RandomAccessFile(input, "r").use {
            it.seek(header.headerSize.toLong()); it.readFully(metadata)
        }
        val entries = UnityTextAssetSerializedPatcher.locateObjectEntryFields(
            header, typeTable, metadata, order
        )
        if (entries.size != objectTable.objects.size) return false
        val patchedMetadata = UnityTextAssetSerializedPatcher.patchObjectTable(
            metadata, entries, target, newPayload.size.toLong(), delta, order
        )
        val parent = output.absoluteFile.parentFile ?: return false
        if (!parent.isDirectory && !parent.mkdirs()) return false
        val temp = Files.createTempFile(parent.toPath(), ".arabify-obj-", ".tmp").toFile()
        try {
            UnityTextAssetSerializedPatcher.writePatchedFile(
                input, temp, header, header.fileSize + delta, patchedMetadata,
                absolute, target.byteSize, newPayload
            )
            // Verify: same objects, target payload replaced, all others identical.
            val inspection = temp.inputStream().use {
                UnitySerializedFileInspector.inspect(it, temp.length())
            } ?: return false
            val table = inspection.objectTable ?: return false
            if (table.objects.size != objectTable.objects.size) return false
            for (old in objectTable.objects) {
                val now = table.objects.singleOrNull { it.pathId == old.pathId } ?: return false
                val expected = if (old.pathId == pathId) newPayload
                else UnityMonoBehaviourSceneText.readPayload(input, old) ?: return false
                val actual = UnityMonoBehaviourSceneText.readPayload(temp, now) ?: return false
                if (!expected.contentEquals(actual)) return false
            }
            Files.move(temp.toPath(), output.absoluteFile.toPath(),
                StandardCopyOption.ATOMIC_MOVE, StandardCopyOption.REPLACE_EXISTING)
            return true
        } finally {
            temp.delete()
        }
    }
}
