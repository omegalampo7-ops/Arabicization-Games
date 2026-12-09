package com.omega.arabify

import java.io.File
import java.util.zip.ZipEntry
import java.util.zip.ZipFile
import java.util.zip.ZipOutputStream

/**
 * Locale slot for translation-folder games whose target language is written
 * in a Latin script the game already ships (Unciv: Turkish.properties,
 * Spanish.properties).
 *
 * Differences from the Arabic tier, on purpose:
 *  - no Presentation-Forms shaping: these scripts are logical-order LTR and
 *    libGDX draws them with the game's own fonts;
 *  - no font injection or glyph merging: no coverage gap to close;
 *  - the game's own directive block for that language is copied verbatim
 *    instead of being authored here, because those values are rules the
 *    translation must satisfy (capitalisation, conditional placement).
 *
 * The slot file REPLACES the one the game ships. The report records that, so
 * nobody can mistake the result for an added language.
 */
internal object LatinSlotLocalizer {

    data class Report(
        val baseEntry: String,
        val slotEntry: String,
        val replacedShippedSlot: Boolean,
        val stringsTranslated: Int,
        val stringsSkipped: Int,
        val skipReasons: Map<String, Int>,
        val repaired: Int,
    )

    private const val BASE_ENTRY = "assets/jsons/translations/English.properties"
    private const val MAX_BUNDLE_BYTES = 8L * 1024L * 1024L
    private const val MAX_ENTRIES = 60_000
    private const val MAX_SINGLE_ENTRY_BYTES = 64L * 1024L * 1024L
    private const val MAX_TOTAL_BYTES = 1024L * 1024L * 1024L

    /** Keys the game resolves as rules, never as display text. */
    private val directiveKeys = setOf(
        "\" \"",
        "StartWithCapitalLetter",
        "EffectBeforeCause",
        "ConditionalsPlacement",
        "ConditionalsOrder",
        "diacritics_support",
        "unicode_block_start_character",
        "unicode_block_end_character",
        "left_joining_diacritics",
        "right_joining_diacritics",
        "left_and_right_joiners",
    )

    suspend fun addSlot(
        inputApk: File,
        outputApk: File,
        slotFileName: String,
        tx: suspend (String) -> String,
    ): Report {
        require(inputApk.isFile) { "source APK missing: ${inputApk.absolutePath}" }
        require(inputApk.absoluteFile != outputApk.absoluteFile) { "refusing to overwrite the source APK" }

        ZipFile(inputApk).use { zip ->
            val baseEntry = zip.getEntry(BASE_ENTRY)
                ?: error("no $BASE_ENTRY in ${inputApk.name}")
            val folder = BASE_ENTRY.substringBeforeLast('/')
            val slotEntryName = "$folder/$slotFileName"
            val shipped = zip.getEntry(slotEntryName)

            val shippedDirectives = mutableMapOf<String, String>()
            if (shipped != null) {
                val shippedText = zip.getInputStream(shipped).use {
                    BoundedArchiveInput.readAll(it, MAX_BUNDLE_BYTES)
                }.toString(Charsets.UTF_8)
                for (line in shippedText.split("\n")) {
                    val index = line.indexOf('=')
                    if (index <= 0) continue
                    val key = line.substring(0, index).trim()
                    if (key in directiveKeys) shippedDirectives[key] = line
                }
            }

            val baseText = zip.getInputStream(baseEntry).use {
                BoundedArchiveInput.readAll(it, MAX_BUNDLE_BYTES)
            }.toString(Charsets.UTF_8)

            val output = StringBuilder()
            var translated = 0
            var skipped = 0
            var repaired = 0
            val skipReasons = mutableMapOf<String, Int>()
            fun countSkip(reason: String) {
                skipReasons[reason] = (skipReasons[reason] ?: 0) + 1
            }
            for (line in baseText.split("\n")) {
                val trimmed = line.trim()
                if (trimmed.isEmpty() || trimmed.startsWith("#") || trimmed.startsWith("!")) {
                    output.append(line).append('\n')
                    continue
                }
                val separator = line.indexOf('=')
                if (separator < 0) {
                    skipped++
                    countSkip("malformed_line")
                    output.append(line).append('\n')
                    continue
                }
                val key = line.substring(0, separator).trim()
                val shippedDirective = shippedDirectives[key]
                if (key in directiveKeys) {
                    output.append(shippedDirective ?: line).append('\n')
                    continue
                }
                val value = line.substring(separator + 1).trim()
                val sourceText = if (value.isEmpty() || value == key) key else value
                val result = AssetTextTransformer.transformValue(sourceText, tx)
                if (result.translated) {
                    translated++
                    if (result.repair != null) repaired++
                    output.append(key).append(" = ").append(result.text).append('\n')
                } else {
                    skipped++
                    countSkip(result.reason ?: "unknown")
                    output.append(if (value.isEmpty()) "$key = " else line).append('\n')
                }
            }
            require(translated > 0) { "nothing translatable was found in $BASE_ENTRY" }

            outputApk.parentFile?.mkdirs()
            ZipOutputStream(outputApk.outputStream().buffered()).use { out ->
                val entries = zip.entries()
                var written = 0
                var copiedBytes = 0L
                while (entries.hasMoreElements()) {
                    val entry = entries.nextElement()
                    written++
                    require(written <= MAX_ENTRIES) { "too many APK entries to rebuild safely" }
                    if (AndroidAssetLocalizer.isOldSignature(entry.name)) continue
                    if (entry.name == slotEntryName) continue
                    out.putNextEntry(ApkZipEntryPolicy.create(entry, null, copiedBytes))
                    if (!entry.isDirectory) {
                        val remaining = MAX_TOTAL_BYTES - copiedBytes
                        require(remaining >= 0L) { "rebuilt archive exceeded the size budget" }
                        val budget = minOf(MAX_SINGLE_ENTRY_BYTES, remaining)
                        val copied = zip.getInputStream(entry).use { BoundedArchiveInput.copy(it, out, budget) }
                        require(entry.size < 0L || copied == entry.size) { "entry size mismatch: ${entry.name}" }
                        copiedBytes += copied
                    }
                    out.closeEntry()
                }
                val slotBytes = output.toString().toByteArray(Charsets.UTF_8)
                require(slotBytes.size.toLong() <= MAX_SINGLE_ENTRY_BYTES) { "slot file exceeded the size budget" }
                out.putNextEntry(ZipEntry(slotEntryName))
                out.write(slotBytes)
                out.closeEntry()
            }

            return Report(
                baseEntry = BASE_ENTRY,
                slotEntry = slotEntryName,
                replacedShippedSlot = shipped != null,
                stringsTranslated = translated,
                stringsSkipped = skipped,
                skipReasons = skipReasons,
                repaired = repaired,
            )
        }
    }
}
