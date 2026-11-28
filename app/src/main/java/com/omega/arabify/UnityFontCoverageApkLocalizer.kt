package com.omega.arabify

import java.io.File
import java.nio.file.Files
import java.nio.file.StandardCopyOption
import java.util.SortedMap
import java.util.zip.ZipFile
import java.util.zip.ZipOutputStream

internal data class UnityFontCoverageReport(
    val filesScanned: Int,
    val fontsFound: Int,
    val fontsPatched: Int,
    val fontsAlreadyArabic: Int,
    val fontsMergeFailed: Int,
    val glyphsAdded: Int,
    val codepointsAdded: Int,
    val outputApk: File,
    val rewrittenEntries: Set<String>,
)

/**
 * APK stage that gives Unity games Arabic glyph coverage in their own
 * embedded fonts. Unity's built-in default font ("Arial", really a Latin-only
 * Liberation Sans subset embedded in "unity default resources") and any
 * game-shipped classID-128 Font objects carry no Arabic glyphs, so translated
 * UI text renders as empty boxes even after the scene-text stage writes
 * perfect Arabic. This stage scans the serialized containers that can hold
 * Font objects (unity default resources, unity_builtin_extra,
 * sharedassets*.assets, resources.assets), merges Arabic outlines from the
 * app-bundled catalog font into every embedded font that lacks them, and
 * writes the merged font back with the same integrity contract as the scene
 * stage: every other ZIP entry and every other object payload byte-identical.
 *
 * Honest-coverage rules:
 * - A font that already covers the Arabic core and Presentation Forms-B is
 *   reported as already covered and left untouched.
 * - A payload whose font span is ambiguous (zero or several valid embedded
 *   fonts) is skipped by the scanner and never written.
 * - A merge the catalog font cannot serve is counted as failed, not faked.
 */
internal object UnityFontCoverageApkLocalizer {
    private const val DATA_PREFIX = "assets/bin/Data/"
    private val CONTAINER_BASE = Regex(
        "^(unity default resources|unity_builtin_extra|resources\\.assets|sharedassets\\d+\\.assets)$"
    )
    private val CONTAINER_PART = Regex(
        "^(unity default resources|unity_builtin_extra|resources\\.assets|sharedassets\\d+\\.assets)\\.split(\\d+)$"
    )
    private const val MAX_ARCHIVE_ENTRIES = 20_000
    private const val MAX_TOTAL_REBUILT_BYTES = 2L * 1024L * 1024L * 1024L
    private const val MAX_SINGLE_REBUILT_ENTRY_BYTES = 512L * 1024L * 1024L

    /** Presentation Forms-B floor below Amiri's 140/144: what our shaper emits. */
    private const val PRESENTATION_FORMS_B_REQUIRED = 100

    fun tryMergeFontsInApk(
        inputApk: File,
        outputApk: File,
        workingDir: File,
        catalogFont: ByteArray,
    ): UnityFontCoverageReport? {
        require(inputApk.isFile) { "ملف APK غير موجود." }
        require(inputApk.canonicalFile != outputApk.canonicalFile) {
            "لا يمكن الكتابة فوق ملف APK الأصلي نفسه، حتى عبر مسار بديل."
        }
        // The catalog font must be a real Arabic font before anything runs.
        val catalogProfile = FontAnalyzer.analyze(catalogFont)
        require(catalogProfile.hasArabicCore) { "خط الفهرس لا يغطي العربية؛ أُوقفت العملية." }
        val operationDir = File(workingDir, "fonts-${System.nanoTime()}")
        require(operationDir.mkdirs() || operationDir.isDirectory) { "تعذر تجهيز مجلد العمل." }
        var temporaryApk: File? = null
        try {
            val containerParts = java.util.TreeMap<String, SortedMap<Int, String>>()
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
                        CONTAINER_BASE.matches(relative) ->
                            containerParts.getOrPut(relative) { java.util.TreeMap() }[-1] = name
                        CONTAINER_PART.matches(relative) -> {
                            val match = CONTAINER_PART.matchEntire(relative)!!
                            containerParts.getOrPut(match.groupValues[1]) { java.util.TreeMap() }[
                                match.groupValues[2].toInt()] = name
                        }
                    }
                }
                // Same layout contract as the scene stage: whole or
                // contiguously split, never mixed or gapped.
                containerParts.forEach { (base, parts) ->
                    UnitySceneTextApkLocalizer.validateSplitLayout(parts, base)
                }
                if (containerParts.isEmpty()) return null

                data class FontPlan(
                    val base: String,
                    val partNames: List<String>,
                    val pathIds: List<Long>,
                )

                val plans = mutableListOf<FontPlan>()
                var filesScanned = 0
                var fontsFound = 0
                var alreadyArabic = 0
                var mergeFailed = 0
                var fontsPatched = 0
                var glyphsAdded = 0
                var codepointsAdded = 0

                containerParts.forEach { (base, parts) ->
                    val containerFile = UnitySceneTextApkLocalizer.assembleEntryBounded(
                        zip, parts.values.toList(), File(operationDir, "scan-$base"),
                        MAX_SINGLE_REBUILT_ENTRY_BYTES,
                    ) ?: return@forEach
                    val fonts = try {
                        val inspection = containerFile.inputStream().use {
                            UnitySerializedFileInspector.inspect(it, containerFile.length())
                        } ?: return@forEach
                        filesScanned++
                        UnitySerializedFontPatcher.scanEmbeddedFonts(
                            containerFile, inspection.header, inspection.typeTable!!,
                            inspection.objectTable!!,
                        )
                    } finally {
                        containerFile.delete()
                    }
                    fontsFound += fonts.size
                    val needsMerge = fonts.filter { font ->
                        val covered = font.profile.hasArabicCore &&
                            font.profile.presentationFormsB >= PRESENTATION_FORMS_B_REQUIRED
                        if (covered) alreadyArabic++
                        !covered
                    }
                    if (needsMerge.isNotEmpty()) {
                        plans += FontPlan(base, parts.values.toList(), needsMerge.map { it.pathId })
                    }
                }
                if (plans.isEmpty()) return null

                // Apply the merges font by font; each patch runs on a fresh
                // re-scan so object-table shifts from earlier patches are
                // always reflected in the span the writer verifies.
                val replacements = mutableMapOf<String, File>()
                plans.forEachIndexed { planIndex, plan ->
                    var current = UnitySceneTextApkLocalizer.assembleEntryBounded(
                        zip, plan.partNames, File(operationDir, "font-$planIndex"),
                        MAX_SINGLE_REBUILT_ENTRY_BYTES,
                    ) ?: error("تعذر تجميع ملف الخطوط من أجزائه.")
                    var step = 0
                    val patchedIds = mutableListOf<Long>()
                    plan.pathIds.forEach { pathId ->
                        val inspection = current.inputStream().use {
                            UnitySerializedFileInspector.inspect(it, current.length())
                        } ?: error("تعذر فحص ملف الخطوط أثناء الكتابة.")
                        val fresh = UnitySerializedFontPatcher.scanEmbeddedFonts(
                            current, inspection.header, inspection.typeTable!!,
                            inspection.objectTable!!,
                        ).singleOrNull { it.pathId == pathId }
                            ?: error("اختفى كائن الخط أثناء إعادة الكتابة؛ أُوقفت العملية.")
                        val merged = try {
                            FontMerger.mergeArabicInto(fresh.fontBytes, catalogFont)
                        } catch (mergeFailure: FontMerger.FontMergeException) {
                            mergeFailed++
                            return@forEach
                        }
                        val next = File(operationDir, "font-$planIndex-step-${step++}")
                        UnitySerializedFontPatcher.patchEmbeddedFont(
                            current, next, inspection.header, inspection.typeTable!!,
                            inspection.objectTable!!, fresh, merged.fontBytes,
                        )
                        glyphsAdded += merged.glyphsAdded
                        codepointsAdded += merged.codepointsAdded
                        fontsPatched++
                        patchedIds += pathId
                        current.delete()
                        current = next
                    }
                    if (step == 0) {
                        current.delete()
                        return@forEachIndexed
                    }
                    // Final verification: the patched container must re-scan and
                    // every merged font must now carry Arabic coverage.
                    val finalInspection = current.inputStream().use {
                        UnitySerializedFileInspector.inspect(it, current.length())
                    } ?: error("تعذر فحص ملف الخطوط النهائي.")
                    val finalFonts = UnitySerializedFontPatcher.scanEmbeddedFonts(
                        current, finalInspection.header, finalInspection.typeTable!!,
                        finalInspection.objectTable!!,
                    )
                    patchedIds.forEach { pathId ->
                        val patched = finalFonts.singleOrNull { it.pathId == pathId }
                            ?: error("فشل التحقق: اختفى الخط بعد الكتابة.")
                        require(patched.profile.hasArabicCore) {
                            "فشل التحقق: الخط المكتوب لا يغطي العربية."
                        }
                    }
                    val partFiles = UnitySceneTextApkLocalizer.resplit(
                        current, plan.partNames.map {
                            UnitySceneTextApkLocalizer.partEntrySize(zip, it)
                        }, operationDir, planIndex,
                    )
                    current.delete()
                    plan.partNames.forEachIndexed { index, partName ->
                        replacements[partName] = partFiles[index]
                    }
                }
                if (replacements.isEmpty()) return null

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
                                require(expectedBytes <= entryBudget) { "ملف الخطوط المعرب تجاوز حد الحجم الآمن." }
                                val copied = replacement.inputStream().buffered().use {
                                    BoundedArchiveInput.copy(it, out, entryBudget)
                                }
                                require(copied == expectedBytes) { "تغير حجم ملف الخطوط المعرب أثناء إعادة بناء APK." }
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
                return UnityFontCoverageReport(
                    filesScanned = filesScanned,
                    fontsFound = fontsFound,
                    fontsPatched = fontsPatched,
                    fontsAlreadyArabic = alreadyArabic,
                    fontsMergeFailed = mergeFailed,
                    glyphsAdded = glyphsAdded,
                    codepointsAdded = codepointsAdded,
                    outputApk = outputApk,
                    rewrittenEntries = replacements.keys.toSet(),
                )
            }
        } finally {
            temporaryApk?.delete()
            operationDir.deleteRecursively()
        }
    }

    private fun isOldSignature(path: String): Boolean {
        val upper = path.uppercase()
        return upper.startsWith("META-INF/") &&
            (upper.endsWith(".SF") || upper.endsWith(".RSA") ||
                upper.endsWith(".DSA") || upper.endsWith(".EC") || upper == "META-INF/MANIFEST.MF")
    }
}
