package com.omega.arabify

import java.io.File
import java.util.zip.ZipFile

/**
 * APK-level stage that replaces Unity IL2CPP string literals inside
 * `assets/bin/Data/Managed/Metadata/global-metadata.dat`.
 *
 * Tolerant by contract, like the other engine stages: any refusal (no
 * metadata entry, unsupported geometry, no safe candidate, no translation,
 * rebuild limits) returns null and the caller keeps its input APK. Nothing
 * else in the archive is touched: the rebuild helper replaces exactly one
 * entry and copies every other entry as-is.
 *
 * Only literals that look like English UI text, that the translator actually
 * changed, and that carry no format placeholder or markup are written.
 */
internal object Il2CppMetadataLiteralApkLocalizer {

    private const val METADATA_ENTRY = "assets/bin/Data/Managed/Metadata/global-metadata.dat"
    private const val MAX_METADATA_BYTES = 512L * 1024L * 1024L
    private const val MAX_LITERALS_PER_RUN = 300

    data class Report(
        val literalsReplaced: Int,
        val literalCount: Int,
        val metadataVersion: Int,
        val outputApk: File,
    )

    suspend fun tryLocalizeInApk(
        inputApk: File,
        outputApk: File,
        workDir: File,
        translate: suspend (String) -> String,
        spaceProbe: (File) -> Long = { it.usableSpace },
    ): Report? {
        if (!inputApk.isFile || inputApk.canonicalFile == outputApk.canonicalFile) return null
        workDir.mkdirs()
        return try {
            ZipFile(inputApk).use { zip ->
                val entry = zip.getEntry(METADATA_ENTRY) ?: return null
                if (entry.isDirectory || entry.size <= 0L || entry.size > MAX_METADATA_BYTES) return null
                val source = zip.getInputStream(entry).use {
                    BoundedArchiveInput.readAll(it, MAX_METADATA_BYTES)
                }
                if (source.size.toLong() != entry.size) return null
                val sections = Il2CppMetadataLiteralWriter.sections(source) ?: return null
                val candidates = Il2CppMetadataLiteralWriter.translatableCandidates(
                    source, sections, MAX_LITERALS_PER_RUN,
                ) ?: return null
                if (candidates.isEmpty()) return null
                val replacements = LinkedHashMap<Int, String>()
                for ((index, english) in candidates) {
                    val arabic = runCatching { translate(english) }.getOrNull() ?: continue
                    val trimmed = arabic.trim()
                    if (trimmed.isEmpty() || trimmed == english) continue
                    if (!Il2CppMetadataLiteralWriter.isSafeReplacement(trimmed)) continue
                    replacements[index] = trimmed
                }
                if (replacements.isEmpty()) return null
                val patched = Il2CppMetadataLiteralWriter.replaceLiterals(source, replacements) ?: return null
                val patchedFile = File(workDir, "global-metadata-ar.dat")
                patchedFile.writeBytes(patched.bytes)
                UnityTmpStaticApkLocalizer.rebuildApk(
                    zip,
                    inputApk,
                    outputApk,
                    mapOf(METADATA_ENTRY to patchedFile),
                    spaceProbe = spaceProbe,
                )
                Report(patched.literalsReplaced, patched.literalCount, patched.metadataVersion, outputApk)
            }
        } catch (_: Exception) {
            null
        } finally {
            workDir.deleteRecursively()
        }
    }
}
