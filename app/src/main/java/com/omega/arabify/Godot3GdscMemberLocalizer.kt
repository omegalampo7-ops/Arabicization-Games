package com.omega.arabify

import java.io.File
import java.util.zip.ZipFile

/**
 * Tolerant stage for Godot 3 games that keep their text in tokenized GDScript (.gdc):
 * translates prose string constants in text-folder scripts, pre-shapes the Arabic
 * (Godot 3 has no shaping) and merges Arabic glyphs into bundled TTF fonts that lack them.
 * Returns null when the member holds nothing it can translate, so the caller falls back
 * to the generic text rebuild. It never claims on-device rendering: that is unverified.
 */
internal object Godot3GdscMemberLocalizer {
    private val textFolder = Regex("(^|/)(localization|localisation|locale|locales|translations?|lang|languages|conversations?|dialogs?|dialogues?|story|stories|scenarios?|strings|text)(/|$)", RegexOption.IGNORE_CASE)
    private const val MAX_FILE = 16L * 1024 * 1024
    private const val MAX_FILES = 5000

    data class Stats(val gdcFound: Int, val gdcTranslated: Int, val strings: Int, val skipped: Int, val fontsMerged: Int, val fontNotes: List<String>)

    suspend fun transform(
        inputApk: File,
        outputApk: File,
        fontBytes: ((SelectableFont) -> ByteArray)?,
        tx: suspend (String) -> String,
    ): Pair<AssetLocalizationReport, Stats>? {
        val temp = File(outputApk.absoluteFile.parentFile, ".${outputApk.name}.gdsc-tmp").also { it.mkdirs() }
        try {
            ZipFile(inputApk).use { zip ->
                val entries = zip.entries().asSequence().filter { !it.isDirectory }.toList()
                val gdc = entries.filter { it.name.endsWith(".gdc", true) && textFolder.containsMatchIn(it.name) && it.size in 24..MAX_FILE }
                    .take(MAX_FILES)
                if (gdc.isEmpty()) return null
                val replacements = HashMap<String, File>()
                var translatedFiles = 0
                var strings = 0
                var skipped = 0
                var n = 0
                for (e in gdc) {
                    val bytes = zip.getInputStream(e).use { BoundedArchiveInput.readAll(it, MAX_FILE) }
                    val r = GdscLocalizer.localize(bytes, tx) { ArabicShaper.toVisual(it) } ?: continue
                    skipped += r.skipped
                    if (r.translated == 0) continue
                    val f = File(temp, "g${n++}.gdc").also { it.writeBytes(r.bytes) }
                    replacements[e.name] = f
                    translatedFiles++
                    strings += r.translated
                }
                if (strings == 0) return null
                var fonts = 0
                val notes = ArrayList<String>()
                if (fontBytes != null) {
                    for (e in entries.filter { it.name.endsWith(".ttf", true) && it.size in 1..MAX_FILE }) {
                        try {
                            val game = zip.getInputStream(e).use { BoundedArchiveInput.readAll(it, MAX_FILE) }
                            val profile = FontAnalyzer.analyze(game)
                            if (profile.hasArabicCore) continue
                            val role = FontSelector.inferRole(profile, e.name)
                            val choice = FontSelector.selectForMerge(profile, role) { f -> FontAnalyzer.analyze(fontBytes(f)) }
                            val merged = FontMerger.mergeArabicInto(game, fontBytes(choice.font))
                            replacements[e.name] = File(temp, "f${fonts++}.ttf").also { it.writeBytes(merged.fontBytes) }
                        } catch (ex: Exception) {
                            notes += "تعذر دمج الحروف العربية في ${e.name}: ${ex.message ?: "سبب غير معروف"}"
                        }
                    }
                    entries.filter { it.name.endsWith(".otf", true) }.forEach {
                        notes += "خط OTF لم يُعدَّل (غير مدعوم): ${it.name}"
                    }
                }
                UnityTmpStaticApkLocalizer.rebuildApk(zip, inputApk, outputApk, replacements)
                val report = AssetLocalizationReport(
                    packageName = null,
                    filesDiscovered = gdc.size,
                    filesTranslated = translatedFiles,
                    stringsTranslated = strings,
                    stringsSkipped = skipped,
                    outputApk = outputApk,
                    fontFilesPatched = fonts,
                )
                return report to Stats(gdc.size, translatedFiles, strings, skipped, fonts, notes)
            }
        } finally {
            temp.deleteRecursively()
        }
    }
}
