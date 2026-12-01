package com.omega.arabify

import java.io.File
import java.util.zip.ZipFile

/**
 * Tolerant APK stage for loose-asset Godot 3 games that ship binary
 * PHashTranslation files (verified shape: Ball2Box build 68). It adds one
 * translated locale file and registers it in project.binary; every other APK
 * entry stays byte-identical. Returns null on any refusal. Patched-file
 * evidence only: not device-verified, not wired into the product localizer.
 *
 * Message keys are stored only as hashes, so keys are recovered from words in
 * the APK's own files and confirmed by Godot's two-step hash. If any key of
 * the source translation stays unknown the stage refuses rather than ship a
 * partial locale.
 */
internal object GodotApkLocalizer {
    data class Report(val sourceEntry: String, val addedEntry: String, val keys: Int, val outputApk: File)

    private const val PROJECT_BINARY = "assets/project.binary"
    private const val MAX_SCAN_ENTRY_BYTES = 3L * 1024 * 1024
    private const val MAX_SCAN_TOTAL_BYTES = 96L * 1024 * 1024
    private val word = Regex("[A-Za-z][A-Za-z0-9_]{0,60}")
    private val skippedSuffixes = listOf(".ctex", ".png", ".webp", ".jpg", ".ogg", ".wav", ".dex", ".so", ".mp3")

    fun tryLocalize(
        inputApk: File,
        outputApk: File,
        workDir: File,
        locale: String = "ar",
        translate: (String) -> String?,
    ): Report? {
        if (!inputApk.isFile || inputApk.canonicalFile == outputApk.canonicalFile) return null
        workDir.mkdirs()
        return try {
            ZipFile(inputApk).use { zip -> run(zip, inputApk, outputApk, workDir, locale, translate) }
        } catch (_: Exception) {
            null
        } finally {
            workDir.deleteRecursively()
        }
    }

    private fun run(
        zip: ZipFile, inputApk: File, outputApk: File, workDir: File, locale: String,
        translate: (String) -> String?,
    ): Report? {
        val projectEntry = zip.getEntry(PROJECT_BINARY) ?: return null
        val projectBytes = zip.getInputStream(projectEntry).use { it.readBytes() }
        if (GodotProjectBinary.translations(projectBytes) == null) return null

        val names = zip.entries().asSequence().map { it.name }.toList()
        val sourceName = names.firstOrNull { it.startsWith("assets/") && it.endsWith(".en.translation") } ?: return null
        val addedName = sourceName.removeSuffix(".en.translation") + ".$locale.translation"
        if (addedName in names) return null
        val sourceBytes = zip.getInputStream(zip.getEntry(sourceName)).use { it.readBytes() }
        val source = GodotPHashTranslationReader.parse(sourceBytes) ?: return null

        // Recover keys from words in the APK, confirmed by the engine's hash.
        val recovered = LinkedHashMap<String, String>()
        var scanned = 0L
        for (name in names) {
            if (recovered.size == source.entries.size) break
            if (name.startsWith("lib/") || skippedSuffixes.any { name.endsWith(it) }) continue
            val entry = zip.getEntry(name)
            if (entry.isDirectory || entry.size > MAX_SCAN_ENTRY_BYTES) continue
            scanned += entry.size
            if (scanned > MAX_SCAN_TOTAL_BYTES) break
            val text = String(zip.getInputStream(entry).use { it.readBytes() }, Charsets.ISO_8859_1)
            for (m in word.findAll(text)) {
                for (candidate in listOf(m.value, m.value.uppercase())) {
                    if (candidate in recovered) continue
                    val value = source.lookup(candidate) ?: continue
                    recovered[candidate] = value
                }
            }
        }
        if (recovered.size != source.entries.size) return null

        val translated = LinkedHashMap<String, String>()
        for ((key, value) in recovered) translated[key] = translate(value) ?: return null
        val localeBytes = GodotPHashTranslationWriter.generate(translated, locale, sourceBytes) ?: return null
        val resPath = "res://" + addedName.removePrefix("assets/")
        val patchedProject = GodotProjectBinary.withTranslation(projectBytes, resPath) ?: return null

        val projectFile = File(workDir, "project.binary").apply { writeBytes(patchedProject) }
        val localeFile = File(workDir, "locale.translation").apply { writeBytes(localeBytes) }
        UnityTmpStaticApkLocalizer.rebuildApk(
            zip, inputApk, outputApk,
            replacements = mapOf(PROJECT_BINARY to projectFile),
            additions = mapOf(addedName to localeFile),
        )
        return Report(sourceName, addedName, recovered.size, outputApk)
    }
}
