package com.omega.arabify

import android.content.Context
import java.io.File
import java.util.zip.ZipFile
import java.util.zip.ZipOutputStream

internal enum class UnityRuntimeKind { MONO, IL2CPP, UNKNOWN }

internal object UnityMonoPackageDetector {
    fun detect(paths: Collection<String>): UnityRuntimeKind {
        val normalized = paths.map { "/" + it.replace('\\', '/').trimStart('/').lowercase() }
        val hasIl2Cpp = normalized.any {
            it.endsWith("/libil2cpp.so") ||
                it.endsWith("/global-metadata.dat") ||
                it.contains("/il2cpp_data/")
        }
        if (hasIl2Cpp) return UnityRuntimeKind.IL2CPP
        val hasManagedDirectory = normalized.any {
            it.contains("/assets/bin/data/managed/") && it.endsWith(".dll")
        }
        val hasGameAssembly = normalized.any {
            it.endsWith("/assets/bin/data/managed/assembly-csharp.dll")
        }
        return if (hasManagedDirectory && hasGameAssembly) UnityRuntimeKind.MONO else UnityRuntimeKind.UNKNOWN
    }

    fun detect(apk: File): UnityRuntimeKind {
        require(apk.isFile) { "ملف APK غير موجود." }
        return ZipFile(apk).use { zip ->
            val entries = zip.entries()
            val paths = ArrayList<String>()
            while (entries.hasMoreElements()) {
                val entry = entries.nextElement()
                if (!entry.isDirectory) paths += entry.name
            }
            detect(paths)
        }
    }
}

/**
 * Best-effort IL2CPP inventory for the honest refusal message: counts the
 * game's metadata string literals without modifying anything. Any parse
 * problem degrades to the plain refusal; the refusal itself never fails
 * because of the inventory.
 */
private const val MAX_METADATA_INVENTORY_BYTES = 256L * 1024 * 1024

internal fun il2cppRefusalMessage(inputApk: File): String {
    val base = "هذه اللعبة تستخدم Unity IL2CPP وليست Mono. لم نعدّل أي ملف؛ دعم IL2CPP مرحلة مستقلة."
    val inventory = runCatching {
        ZipFile(inputApk).use { zip ->
            val entry = zip.getEntry("assets/bin/Data/Managed/Metadata/global-metadata.dat")
                ?: return@use null
            if (entry.size > MAX_METADATA_INVENTORY_BYTES) return@use null
            zip.getInputStream(entry).use { it.readBytes() }
        }
    }.getOrNull() ?: return base
    val details = runCatching { Il2CppGlobalMetadata.inspect(inventory) }.getOrNull() ?: return base
    return base + " قرأنا بيانات اللعبة الوصفية قراءة فقط: " +
        "${details.literalCount} نصًا في جدول النصوص (إصدار البيانات ${details.metadataVersion})" +
        "، منها نحو ${details.translatableEnglishCount} نص واجهة إنجليزي مرشح للترجمة مستقبلًا."
}

/**
 * First Unity Mono adapter: localizes plain-text files shipped in StreamingAssets.
 * Managed DLLs and Unity serialized assets are preserved byte-for-byte. This adapter
 * does not rewrite CIL, resources.assets, or AssetBundles.
 */
internal object UnityMonoLocalizer {
    const val supportedScope =
        "يدعم حاليًا ملفات JSON/CSV/TXT/Properties/Strings النصية الواضحة داخل APK لألعاب Unity Mono، نصوص TextAsset داخل حزم UnityFS، نصوص واجهة MonoBehaviour داخل ملفات المشاهد levelN (UnityEngine.UI.Text ومكوّنات TextMeshProUGUI/TextMeshPro؛ نصوص TextMeshPro التي تحمل وسوم Rich Text تُتخطّى بأمان)، وتغطية الحروف العربية داخل كائنات Font المدمجة (بما فيها خط Unity الافتراضي في unity default resources والخطوط المصدر لأصول خطوط TextMeshPro الديناميكية) بدمج حروف من خط عربي مرفق بالتطبيق (مع التحقق الكامل من سلامة باقي الكائنات). أطالس TextMeshPro الثابتة غير مدعومة بعد. لا يغيّر Assembly-CSharp.dll ولا يدعم ألعاب IL2CPP."

    suspend fun localize(
        context: Context,
        inputApk: File,
        unsignedApk: File,
        signedApk: File,
        translator: OfflineArabicTranslator,
        onProgress: (Int, Int) -> Unit = { _, _ -> }
    ): AssetLocalizationReport {
        when (UnityMonoPackageDetector.detect(inputApk)) {
            UnityRuntimeKind.MONO -> Unit
            UnityRuntimeKind.IL2CPP ->
                error(il2cppRefusalMessage(inputApk))
            UnityRuntimeKind.UNKNOWN ->
                error("لم نعثر على Assembly-CSharp.dll داخل assets/bin/Data/Managed؛ لا يمكن تأكيد أن هذه نسخة Unity Mono.")
        }
        // Stage 1: UnityFS bundles inside the APK (TextAsset write-back).
        // Tolerant: a game with no translatable bundle TextAssets just skips
        // this stage; strict-gate failures still abort everything.
        val bundleStageApk = File(
            unsignedApk.parentFile,
            unsignedApk.nameWithoutExtension + "-bundles.apk"
        )
        val bundleWorkDir = File(
            unsignedApk.parentFile,
            unsignedApk.nameWithoutExtension + "-bundlework"
        )
        val bundleReport = try {
            UnityApkBundleLocalizer.tryLocalizeBundlesInApk(
                inputApk, bundleStageApk, bundleWorkDir,
                translator::translateEnglishToArabic
            )
        } finally {
            bundleWorkDir.deleteRecursively()
        }
        val looseInput0 = if (bundleReport != null) bundleStageApk else inputApk
        // Stage 1.5: raw SerializedFile scenes (MonoBehaviour UI text).
        // Same tolerant contract: no provable scene text just skips the stage.
        val sceneStageApk = File(
            unsignedApk.parentFile,
            unsignedApk.nameWithoutExtension + "-scenes.apk"
        )
        val sceneWorkDir = File(
            unsignedApk.parentFile,
            unsignedApk.nameWithoutExtension + "-scenework"
        )
        val sceneReport = try {
            UnitySceneTextApkLocalizer.tryLocalizeScenesInApk(
                looseInput0, sceneStageApk, sceneWorkDir,
                translator::translateEnglishToArabic
            )
        } finally {
            sceneWorkDir.deleteRecursively()
        }
        val fontInput = if (sceneReport != null) sceneStageApk else looseInput0
        // Stage 1.6: embedded Font objects (Arabic glyph coverage). Unity's
        // built-in font and game-shipped Font objects carry no Arabic glyphs;
        // without this stage translated scene text renders as empty boxes.
        // Same tolerant contract: no mergeable font just skips the stage.
        val fontStageApk = File(
            unsignedApk.parentFile,
            unsignedApk.nameWithoutExtension + "-fonts.apk"
        )
        val fontWorkDir = File(
            unsignedApk.parentFile,
            unsignedApk.nameWithoutExtension + "-fontwork"
        )
        val fontReport = try {
            val amiriPath = FontSelector.catalog.first { it.id == "amiri-regular" }.assetPath
            val catalogBytes = context.assets.open(amiriPath).use { it.readBytes() }
            UnityFontCoverageApkLocalizer.tryMergeFontsInApk(
                fontInput, fontStageApk, fontWorkDir, catalogBytes
            )
        } finally {
            fontWorkDir.deleteRecursively()
        }
        // TMP font asset detection (read-only, advisory): static TMP atlases
        // are unsupported; dynamic ones are covered by the font stage above.
        // Runs on the ORIGINAL APK since no stage ever rewrites TMP_FontAsset
        // objects. Advisory only: a scan failure hides the counts, never the
        // pipeline.
        val tmpFontScan = try {
            val tmpScanDir = File(
                unsignedApk.parentFile,
                unsignedApk.nameWithoutExtension + "-tmpfontscan"
            )
            try {
                UnityTmpFontAssetInspector.inspectApkForTmpFontAssets(inputApk, tmpScanDir)
            } finally {
                tmpScanDir.deleteRecursively()
            }
        } catch (_: Exception) {
            null
        }
        val looseInput = if (fontReport != null) fontStageApk else fontInput

        // Stage 2: loose text files (existing pipeline, signs at the end).
        val report = try {
            AndroidAssetLocalizer.localize(
                context = context,
                inputApk = looseInput,
                unsignedApk = unsignedApk,
                signedApk = signedApk,
                translator = translator,
                onProgress = onProgress,
                allowedPathPrefixes = listOf("assets/bin/Data/StreamingAssets/")
            )
        } catch (failure: IllegalArgumentException) {
            // When only the bundle stage produced translations, sign that
            // stage's APK directly instead of failing on missing loose text.
            val noLooseText = failure.message?.startsWith("لم يتم العثور على نصوص قابلة للترجمة") == true
            if ((bundleReport == null && sceneReport == null && fontReport == null) || !noLooseText) throw failure
            try {
                ApkSigningService.signAndVerify(context, looseInput, signedApk)
            } finally {
                if (bundleReport != null) bundleStageApk.delete()
                if (sceneReport != null) sceneStageApk.delete()
                if (fontReport != null) fontStageApk.delete()
            }
            return AssetLocalizationReport(
                null,
                (bundleReport?.bundlesProcessed ?: 0) + (sceneReport?.scenesProcessed ?: 0),
                (bundleReport?.textAssetsTranslated ?: 0) + (sceneReport?.entriesTranslated ?: 0),
                (bundleReport?.stringsTranslated ?: 0) + (sceneReport?.entriesTranslated ?: 0),
                (bundleReport?.stringsSkipped ?: 0) + (sceneReport?.entriesSkipped ?: 0),
                signedApk,
                bundleFilesTranslated = bundleReport?.textAssetsTranslated,
                bundleStringsTranslated = bundleReport?.stringsTranslated,
                sceneFilesTranslated = sceneReport?.scenesProcessed,
                sceneStringsTranslated = sceneReport?.entriesTranslated,
                fontFilesPatched = fontReport?.filesScanned,
                fontFontsPatched = fontReport?.fontsPatched,
                fontGlyphsAdded = fontReport?.glyphsAdded,
                tmpFontAssetsDetected = tmpFontScan?.assetsDetected,
                tmpFontAssetsStatic = tmpFontScan?.staticCount,
                tmpFontAssetsDynamic = tmpFontScan?.dynamicCount
            )
        }
        val merged = report.copy(
            filesDiscovered = report.filesDiscovered +
                (bundleReport?.bundlesProcessed ?: 0) + (sceneReport?.scenesProcessed ?: 0),
            filesTranslated = report.filesTranslated +
                (bundleReport?.textAssetsTranslated ?: 0) + (sceneReport?.entriesTranslated ?: 0),
            stringsTranslated = report.stringsTranslated +
                (bundleReport?.stringsTranslated ?: 0) + (sceneReport?.entriesTranslated ?: 0),
            stringsSkipped = report.stringsSkipped +
                (bundleReport?.stringsSkipped ?: 0) + (sceneReport?.entriesSkipped ?: 0),
            bundleFilesTranslated = bundleReport?.textAssetsTranslated,
            bundleStringsTranslated = bundleReport?.stringsTranslated,
            sceneFilesTranslated = sceneReport?.scenesProcessed,
            sceneStringsTranslated = sceneReport?.entriesTranslated,
            fontFilesPatched = fontReport?.filesScanned,
            fontFontsPatched = fontReport?.fontsPatched,
            fontGlyphsAdded = fontReport?.glyphsAdded,
            tmpFontAssetsDetected = tmpFontScan?.assetsDetected,
            tmpFontAssetsStatic = tmpFontScan?.staticCount,
            tmpFontAssetsDynamic = tmpFontScan?.dynamicCount
        )
        // Stage 2 (loose text) must leave every protected Unity binary
        // untouched; compare against the bundle stage's output when it ran,
        // since that stage legitimately rewrote the localized bundles. The
        // bundle-stage intermediate must survive until this check finishes,
        // so it is deleted only here, after verification.
        try {
            UnityAssetIntegrityVerifier.verifyUnchanged(looseInput, merged.outputApk)
        } finally {
            if (bundleReport != null) bundleStageApk.delete()
            if (sceneReport != null) sceneStageApk.delete()
            if (fontReport != null) fontStageApk.delete()
        }
        return merged
    }

    internal data class FixtureReport(val stringsTranslated: Int)

    internal suspend fun transformForTest(
        inputApk: File,
        outputApk: File,
        translate: suspend (String) -> String
    ): FixtureReport {
        require(UnityMonoPackageDetector.detect(inputApk) == UnityRuntimeKind.MONO)
        var translated = 0
        ZipFile(inputApk).use { zip ->
            ZipOutputStream(outputApk.outputStream().buffered()).use { out ->
                val entries = zip.entries()
                while (entries.hasMoreElements()) {
                    val entry = entries.nextElement()
                    if (entry.isDirectory) continue
                    out.putNextEntry(java.util.zip.ZipEntry(entry.name).apply { time = entry.time })
                    val path = entry.name
                    val supported = path.startsWith("assets/bin/Data/StreamingAssets/") &&
                        path.substringAfterLast('.', "").lowercase() in setOf("json", "csv", "txt", "properties", "strings")
                    if (supported && entry.size in 1..(512L * 1024L)) {
                        val source = zip.getInputStream(entry).bufferedReader(Charsets.UTF_8).use { it.readText() }
                        val result = AssetTextTransformer.transform(path, source, translate)
                        translated += result.translated
                        out.write(result.text.toByteArray(Charsets.UTF_8))
                    } else {
                        zip.getInputStream(entry).use { it.copyTo(out) }
                    }
                    out.closeEntry()
                }
            }
        }
        return FixtureReport(translated)
    }
}
