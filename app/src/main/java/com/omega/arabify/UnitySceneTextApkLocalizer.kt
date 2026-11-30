package com.omega.arabify

import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.file.Files
import java.nio.file.StandardCopyOption
import java.util.SortedMap
import java.util.zip.ZipFile
import java.util.zip.ZipOutputStream

internal data class UnitySceneTextReport(
    val scenesProcessed: Int,
    val entriesTranslated: Int,
    val entriesSkipped: Int,
    val outputApk: File,
    val rewrittenEntries: Set<String>,
)

/**
 * APK stage that localizes UI text stored as MonoBehaviour m_Text inside raw
 * SerializedFile scenes (assets/bin/Data/levelN, with optional .splitN parts).
 * This is the stage that reaches real Unity Mono games whose UI strings never
 * appear in TextAssets or loose text files.
 *
 * Honest scope:
 * - Only entries proven to belong to known UI text scripts (via the MonoScript
 *   class index built from globalgamemanagers.assets) are touched; everything
 *   else in the scene, and every other APK entry, stays byte-identical
 *   (verified by UnityAssetIntegrityVerifier over the rebuilt APK and by the
 *   writer's per-object byte-compare).
 * - A game with no scenes, no readable globalgamemanagers.assets, or no UI
 *   text entries returns null so the caller simply skips the stage.
 * - Replacements are shaped to visual order (ArabicShaper.toVisual) because
 *   Unity's legacy UI.Text performs no bidi reordering or contextual shaping.
 *   Whether the game's own font can render Arabic is a separate, still-open
 *   coverage question and is NOT claimed here.
 */
internal object UnitySceneTextApkLocalizer {
    private const val DATA_PREFIX = "assets/bin/Data/"
    private const val MANAGERS_ASSETS = DATA_PREFIX + "globalgamemanagers.assets"
    private val SCENE_BASE = Regex("^level\\d+$")
    private val SCENE_PART = Regex("^(level\\d+)\\.split(\\d+)$")
    private const val MAX_ARCHIVE_ENTRIES = 20_000
    private const val MAX_TOTAL_REBUILT_BYTES = 2L * 1024L * 1024L * 1024L
    private const val MAX_SINGLE_REBUILT_ENTRY_BYTES = 512L * 1024L * 1024L

    suspend fun tryLocalizeScenesInApk(
        inputApk: File,
        outputApk: File,
        workingDir: File,
        translate: suspend (String) -> String,
    ): UnitySceneTextReport? {
        require(inputApk.isFile) { "ملف APK غير موجود." }
        require(inputApk.canonicalFile != outputApk.canonicalFile) {
            "لا يمكن الكتابة فوق ملف APK الأصلي نفسه، حتى عبر مسار بديل."
        }
        val operationDir = File(workingDir, "scenes-${System.nanoTime()}")
        require(operationDir.mkdirs() || operationDir.isDirectory) { "تعذر تجهيز مجلد العمل." }
        var temporaryApk: File? = null
        try {
            val sceneParts = sortedMapOf<String, SortedMap<Int, String>>()
            var managersParts: SortedMap<Int, String>? = null
            var entryCount = 0
            val seenEntryNames = HashSet<String>()
            ZipFile(inputApk).use { zip ->
                val all = zip.entries()
                while (all.hasMoreElements()) {
                    val entry = all.nextElement()
                    if (entry.isDirectory) continue
                    require(++entryCount <= MAX_ARCHIVE_ENTRIES) { "عدد عناصر APK يتجاوز الحد الآمن." }
                    val name = entry.name
                    require(seenEntryNames.add(name)) { "عنصر ZIP مكرر داخل APK: " + name }
                    if (!name.startsWith(DATA_PREFIX)) continue
                    val relative = name.removePrefix(DATA_PREFIX)
                    when {
                        SCENE_BASE.matches(relative) ->
                            sceneParts.getOrPut(relative) { sortedMapOf() }[-1] = name
                        SCENE_PART.matches(relative) -> {
                            val match = SCENE_PART.matchEntire(relative)!!
                            sceneParts.getOrPut(match.groupValues[1]) { sortedMapOf() }[
                                match.groupValues[2].toInt()] = name
                        }
                        relative == "globalgamemanagers.assets" ->
                            managersParts = (managersParts ?: sortedMapOf()).also { it[-1] = name }
                        relative.startsWith("globalgamemanagers.assets.split") -> {
                            val index = relative.substringAfterLast(".split").toIntOrNull() ?: continue
                            managersParts = (managersParts ?: sortedMapOf()).also { it[index] = name }
                        }
                    }
                }
                // Reject ambiguous layouts before any entry is mapped or
                // rewritten: a container must be either whole or split into
                // contiguous .split0..N parts, never mixed or gapped.
                sceneParts.forEach { (base, parts) -> validateSplitLayout(parts, base) }
                managersParts?.let { validateSplitLayout(it, "globalgamemanagers.assets") }
                if (sceneParts.isEmpty()) return null
                val managers = managersParts ?: return null

                val managersFile = assembleEntryBounded(
                    zip, managers.values.toList(), File(operationDir, "gga"), MAX_SINGLE_REBUILT_ENTRY_BYTES
                ) ?: return null
                val scriptIndex = try {
                    val managersInspection = managersFile.inputStream().use {
                        UnitySerializedFileInspector.inspect(it, managersFile.length())
                    } ?: return null
                    UnityMonoBehaviourSceneText.indexMonoScriptClasses(managersFile, managersInspection)
                } finally {
                    managersFile.delete()
                }
                if (scriptIndex.isEmpty()) return null

                // Translate every scanned entry once, keyed by pathId per scene.
                data class ScenePlan(
                    val base: String,
                    val partNames: List<String>,
                    val replacements: Map<Long, String>,
                    /** pathId to payload-relative m_Text offset from the original scan. */
                    val fieldOffsets: Map<Long, Int>,
                )

                val plans = mutableListOf<ScenePlan>()
                var translated = 0
                var skipped = 0
                sceneParts.forEach { (base, parts) ->
                    val sceneFile = assembleEntryBounded(
                        zip, parts.values.toList(), File(operationDir, base), MAX_SINGLE_REBUILT_ENTRY_BYTES
                    ) ?: return@forEach
                    val entries = try {
                        val inspection = sceneFile.inputStream().use {
                            UnitySerializedFileInspector.inspect(it, sceneFile.length())
                        } ?: return@forEach
                        val resolvedScriptIndex = UnityMonoScriptReferenceResolver.resolveForScene(
                            sceneFile, inspection, scriptIndex
                        ) ?: return@forEach
                        UnityMonoBehaviourSceneText.scanSceneText(
                            sceneFile, inspection, resolvedScriptIndex
                        )
                    } finally {
                        sceneFile.delete()
                    }
                    if (entries.isEmpty()) return@forEach
                    val replacements = linkedMapOf<Long, String>()
                    entries.forEach { entry ->
                        if (entry.value.none { it in 'A'..'Z' || it in 'a'..'z' }) {
                            skipped++
                            return@forEach
                        }
                        val translatedText = translate(entry.value)
                        if (translatedText.isBlank() || translatedText == entry.value ||
                            !isWritableText(translatedText)
                        ) {
                            skipped++
                            return@forEach
                        }
                        replacements[entry.pathId] = ArabicShaper.toVisual(translatedText)
                        translated++
                    }
                    if (replacements.isNotEmpty()) {
                        plans += ScenePlan(
                            base, parts.values.toList(), replacements,
                            entries.associate { it.pathId to it.textFieldOffset },
                        )
                    }
                }
                if (plans.isEmpty()) return null

                // Apply the patches scene by scene; each entry is patched with a
                // fresh re-scan so object-table shifts from earlier patches are
                // always reflected in the entry the writer verifies.
                val replacements = mutableMapOf<String, File>()
                plans.forEachIndexed { planIndex, plan ->
                    var current = assembleEntryBounded(
                        zip, plan.partNames, File(operationDir, "scene-$planIndex"), MAX_SINGLE_REBUILT_ENTRY_BYTES
                    ) ?: error("تعذر تجميع ملف المشهد من أجزائه.")
                    var step = 0
                    plan.replacements.forEach { (pathId, shaped) ->
                        val inspection = current.inputStream().use {
                            UnitySerializedFileInspector.inspect(it, current.length())
                        } ?: error("تعذر فحص ملف المشهد أثناء الكتابة.")
                        val freshScriptIndex = UnityMonoScriptReferenceResolver.resolveForScene(
                            current, inspection, scriptIndex
                        ) ?: error("تعذر التحقق من مراجع MonoScript أثناء إعادة الكتابة.")
                        val fresh = UnityMonoBehaviourSceneText.scanSceneText(
                            current, inspection, freshScriptIndex
                        ).singleOrNull { it.pathId == pathId }
                            ?: error("اختفى كائن النص أثناء إعادة الكتابة؛ أُوقفت العملية.")
                        val next = File(operationDir, "scene-$planIndex-step-${step++}")
                        UnityMonoBehaviourSceneTextWriter.patchText(
                            current, next, inspection.header, inspection.typeTable!!,
                            inspection.objectTable!!, fresh, shaped,
                        )
                        current.delete()
                        current = next
                    }
                    // Final verification: every planned replacement must read back
                    // from the patched scene at its recorded payload offset.
                    val finalInspection = current.inputStream().use {
                        UnitySerializedFileInspector.inspect(it, current.length())
                    } ?: error("تعذر فحص ملف المشهد النهائي.")
                    plan.replacements.forEach { (pathId, shaped) ->
                        val info = finalInspection.objectTable!!.objects.single { it.pathId == pathId }
                        val offset = plan.fieldOffsets.getValue(pathId)
                        val readBack = readStringAt(
                            current, info.absoluteDataOffset + offset,
                            if (finalInspection.header.endian == "little") ByteOrder.LITTLE_ENDIAN else ByteOrder.BIG_ENDIAN,
                        )
                        require(readBack == shaped) { "فشل التحقق: النص المكتوب في المشهد لا يطابق الترجمة." }
                    }
                    // Re-split: every part but the last keeps its original size;
                    // the last part absorbs the growth.
                    val partFiles = resplit(current, plan.partNames.map { partEntrySize(zip, it) }, operationDir, planIndex)
                    current.delete()
                    plan.partNames.forEachIndexed { index, partName ->
                        replacements[partName] = partFiles[index]
                    }
                }

                val outputParent = outputApk.absoluteFile.parentFile
                    ?: error("مجلد APK الناتج غير صالح.")
                require(outputParent.isDirectory || outputParent.mkdirs()) { "تعذر إنشاء مجلد APK الناتج." }
                val stagedApk = Files.createTempFile(outputParent.toPath(), ".arabify-apk-", ".tmp").toFile()
                temporaryApk = stagedApk

                val countingOutput = CountingOutputStream(stagedApk.outputStream().buffered())
                ZipOutputStream(countingOutput).use { out ->
                    val all = zip.entries()
                    var writtenEntries = 0
                    var copiedArchiveBytes = 0L
                    while (all.hasMoreElements()) {
                        val entry = all.nextElement()
                        writtenEntries++
                        require(writtenEntries <= MAX_ARCHIVE_ENTRIES) { "عدد عناصر APK تغير أثناء إعادة البناء." }
                        if (isOldSignature(entry.name)) continue
                        val replacement = replacements[entry.name]
                        val target = ApkZipEntryPolicy.createWithFileReplacement(
                            entry, replacement, countingOutput.bytesWritten
                        )
                        out.putNextEntry(target)
                        if (!entry.isDirectory) {
                            val remaining = MAX_TOTAL_REBUILT_BYTES - copiedArchiveBytes
                            require(remaining >= 0L) { "الحجم المفكوك للأرشيف تجاوز حد إعادة البناء الآمن." }
                            val entryBudget = minOf(MAX_SINGLE_REBUILT_ENTRY_BYTES, remaining)
                            if (replacement != null) {
                                val expectedBytes = replacement.length()
                                require(expectedBytes <= entryBudget) { "المشهد المعرب تجاوز حد الحجم الآمن." }
                                val copied = replacement.inputStream().buffered().use {
                                    BoundedArchiveInput.copy(it, out, entryBudget)
                                }
                                require(copied == expectedBytes) { "تغير حجم المشهد المعرب أثناء إعادة بناء APK." }
                                copiedArchiveBytes = Math.addExact(copiedArchiveBytes, copied)
                            } else {
                                val copied = zip.getInputStream(entry).use {
                                    BoundedArchiveInput.copy(it, out, entryBudget)
                                }
                                require(entry.size < 0L || copied == entry.size) {
                                    "حجم عنصر ZIP الفعلي لا يطابق بياناته: ${entry.name}"
                                }
                                copiedArchiveBytes = Math.addExact(copiedArchiveBytes, copied)
                            }
                        }
                        out.closeEntry()
                    }
                }

                UnityAssetIntegrityVerifier.verifyUnchanged(inputApk, stagedApk, replacements.keys)
                Files.move(
                    stagedApk.toPath(),
                    outputApk.absoluteFile.toPath(),
                    StandardCopyOption.ATOMIC_MOVE,
                    StandardCopyOption.REPLACE_EXISTING,
                )
                temporaryApk = null
                return UnitySceneTextReport(
                    scenesProcessed = plans.size,
                    entriesTranslated = translated,
                    entriesSkipped = skipped,
                    outputApk = outputApk,
                    rewrittenEntries = replacements.keys.toSet(),
                )
            }
        } finally {
            temporaryApk?.delete()
            operationDir.deleteRecursively()
        }
    }

    /**
     * Concatenates split ZIP entries without allowing an archive to expand
     * beyond the per-file working-set budget. Central-directory sizes are
     * preflighted, then actual decompressed bytes are bounded independently.
     * A failed or cancelled assembly never leaves a partial file behind.
     */
    internal fun assembleEntryBounded(
        zip: ZipFile,
        entryNames: List<String>,
        target: File,
        maxBytes: Long,
    ): File? {
        if (entryNames.isEmpty()) return null
        require(maxBytes >= 0L) { "حد حجم التجميع غير صالح." }

        val entries = entryNames.map { name ->
            zip.getEntry(name) ?: error("عنصر مفقود: " + name)
        }
        var declaredTotal = 0L
        entries.forEach { entry ->
            require(!entry.isDirectory) { "لا يمكن تجميع مجلد ZIP كجزء من ملف." }
            require(entry.size >= 0L) { "حجم عنصر ZIP غير معروف؛ أُوقفت العملية حفاظًا على المساحة." }
            declaredTotal = Math.addExact(declaredTotal, entry.size)
            require(declaredTotal <= maxBytes) {
                "حجم ملف Unity المجمع يتجاوز الحد الآمن (" + maxBytes + " بايت)."
            }
        }

        var complete = false
        try {
            target.outputStream().buffered().use { out ->
                var copiedTotal = 0L
                entries.forEach { entry ->
                    val remaining = maxBytes - copiedTotal
                    val copied = zip.getInputStream(entry).use { input ->
                        BoundedArchiveInput.copy(input, out, remaining)
                    }
                    require(copied == entry.size) {
                        "حجم عنصر ZIP الفعلي لا يطابق بياناته: " + entry.name
                    }
                    copiedTotal = Math.addExact(copiedTotal, copied)
                }
                require(copiedTotal == declaredTotal) {
                    "حجم ملف Unity المجمع لا يطابق مجموع أجزائه."
                }
            }
            complete = true
            return target
        } finally {
            if (!complete) target.delete()
        }
    }

    /**
     * One logical container must be either a single unsplit entry (key -1 in
     * the grouping maps) or split parts with contiguous indices 0..N. A mixed
     * unsplit-plus-split layout or a gap in the indices makes assembly order
     * unprovable, so it is rejected loudly instead of concatenating garbage.
     */
    internal fun validateSplitLayout(parts: SortedMap<Int, String>, label: String) {
        val hasUnsplit = parts.containsKey(-1)
        val splitIndices = parts.keys.filter { it >= 0 }.sorted()
        require(!(hasUnsplit && splitIndices.isNotEmpty())) {
            "ملف " + label + " موجود بصيغة كاملة ومقسمة معًا؛ أُوقفت العملية."
        }
        if (splitIndices.isNotEmpty()) {
            val expected = (0..splitIndices.last()).toList()
            require(splitIndices == expected) {
                "فهارس أجزاء " + label + " غير متجاورة؛ أُوقفت العملية."
            }
        }
    }

    internal fun partEntrySize(zip: ZipFile, name: String): Long =
        zip.getEntry(name)?.size ?: error("عنصر مفقود: $name")

    // Note: after patching, an entry whose replacement is Arabic no longer
    // appears in the Latin-only scan, so final verification reads the payload
    // offset recorded by the original scan (offsets are payload-relative and do
    // not move when other objects are patched).

    private fun readStringAt(file: File, absoluteOffset: Long, order: ByteOrder): String {
        java.io.RandomAccessFile(file, "r").use { source ->
            source.seek(absoluteOffset)
            val lengthBytes = ByteArray(4)
            source.readFully(lengthBytes)
            val length = ByteBuffer.wrap(lengthBytes).order(order).int
            require(length in 1..(64 * 1024)) { "طول نص غير صالح أثناء التحقق." }
            val bytes = ByteArray(length)
            source.readFully(bytes)
            return String(bytes, Charsets.UTF_8)
        }
    }

    internal fun resplit(
        assembled: File,
        originalPartSizes: List<Long>,
        operationDir: File,
        planIndex: Int,
    ): List<File> {
        val total = assembled.length()
        val fixedHead = originalPartSizes.dropLast(1).sum()
        require(total >= fixedHead) { "المشهد المعرب أصغر من أجزائه الأصلية." }
        val files = mutableListOf<File>()
        java.io.RandomAccessFile(assembled, "r").use { source ->
            originalPartSizes.forEachIndexed { index, size ->
                val partSize = if (index == originalPartSizes.lastIndex) total - fixedHead else size
                val part = File(operationDir, "scene-$planIndex-part-$index")
                part.outputStream().use { out ->
                    var remaining = partSize
                    val buffer = ByteArray(256 * 1024)
                    while (remaining > 0L) {
                        val chunk = minOf(remaining, buffer.size.toLong()).toInt()
                        source.readFully(buffer, 0, chunk)
                        out.write(buffer, 0, chunk)
                        remaining -= chunk
                    }
                }
                files += part
            }
        }
        return files
    }

    private fun isWritableText(value: String): Boolean = value.none { character ->
        character == '\u0000' ||
            (character.isISOControl() && character !in setOf('\n', '\r', '\t'))
    }

    private fun isOldSignature(path: String): Boolean {
        if (!path.startsWith("META-INF/", true)) return false
        val name = path.substringAfterLast('/').uppercase()
        return name.endsWith(".RSA") || name.endsWith(".DSA") || name.endsWith(".EC") ||
            name.endsWith(".SF") || name == "MANIFEST.MF"
    }
}
