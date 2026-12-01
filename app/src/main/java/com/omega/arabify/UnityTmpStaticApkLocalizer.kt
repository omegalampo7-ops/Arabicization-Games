package com.omega.arabify

import java.io.File
import java.nio.file.Files
import java.nio.file.StandardCopyOption
import java.util.zip.ZipFile
import java.util.zip.ZipOutputStream

/**
 * Tolerant APK stage: grows the SDF atlas of every static TMP font asset in
 * the packed data.unity3d and adds Arabic presentation-form glyphs from the
 * catalog font. Any refusal or surprise returns null and the caller keeps its
 * current output, so this stage can never make a result worse than the
 * pipeline without it.
 *
 * Evidence level: patched-file assertions (re-read bundle, TMP tables,
 * Texture2D and materials). It does not prove Arabic renders on a device.
 */
internal object UnityTmpStaticApkLocalizer {
    private const val DATA_PREFIX = "assets/bin/Data/"
    private const val BUNDLE_ENTRY = DATA_PREFIX + "data.unity3d"
    private const val MAX_BUNDLE_BYTES = 512L * 1024L * 1024L
    private const val MAX_ENTRIES = 20_000
    private val CONTAINER = Regex("^(resources\\.assets|sharedassets\\d+\\.assets)$")

    data class Report(
        val assetsPatched: Int,
        val assetsRefused: Int,
        val glyphsAddedPerAsset: Int,
        val outputApk: File,
    )

    fun tryPatchApk(inputApk: File, outputApk: File, workDir: File, fontBytes: ByteArray): Report? {
        if (!inputApk.isFile || inputApk.canonicalFile == outputApk.canonicalFile) return null
        workDir.mkdirs()
        return try {
            ZipFile(inputApk).use { zip -> patch(zip, inputApk, outputApk, workDir, fontBytes) }
        } catch (_: Exception) {
            null
        } finally {
            workDir.deleteRecursively()
        }
    }

    private fun patch(zip: ZipFile, inputApk: File, outputApk: File, workDir: File, fontBytes: ByteArray): Report? {
        val bundleEntry = zip.getEntry(BUNDLE_ENTRY) ?: return null
        if (bundleEntry.isDirectory || bundleEntry.size <= 0 || bundleEntry.size > MAX_BUNDLE_BYTES) return null
        val bundle = UnitySceneTextApkLocalizer.assembleEntryBounded(
            zip, listOf(BUNDLE_ENTRY), File(workDir, "bundle"), MAX_BUNDLE_BYTES
        ) ?: return null
        val stream = File(workDir, "discover.stream")
        val decoded = stream.outputStream().buffered().use { UnityFsBundleDecoder.decode(bundle, it) } ?: return null

        val members = decoded.blockInfo.nodes.filter { it.size > 0 }
        val managers = members.firstOrNull {
            it.path.substringAfterLast('/').equals("globalgamemanagers.assets", true)
        } ?: return null
        val managersFile = File(workDir, "ggm")
        UnitySceneTextApkLocalizer.extractStreamRange(stream, managers.offset, managers.size, managersFile)
        val managersInspection = managersFile.inputStream().use {
            UnitySerializedFileInspector.inspect(it, managersFile.length())
        } ?: return null
        val scripts = UnityMonoBehaviourSceneText.indexMonoScriptClasses(managersFile, managersInspection)
        if (scripts.isEmpty()) return null

        val targets = ArrayList<UnityTmpStaticBundlePatcher.Target>()
        members.forEachIndexed { index, node ->
            val name = node.path.substringAfterLast('/').lowercase()
            if (!CONTAINER.matches(name)) return@forEachIndexed
            val file = File(workDir, "scan-$index")
            UnitySceneTextApkLocalizer.extractStreamRange(stream, node.offset, node.size, file)
            val inspection = file.inputStream().use { UnitySerializedFileInspector.inspect(it, file.length()) }
            if (inspection?.typeTable != null && inspection.objectTable != null) {
                UnityTmpFontAssetInspector.inspectTmpFontAssets(file, inspection, scripts)
                    .filter { it.population == UnityTmpFontAssetInspector.AtlasPopulation.STATIC }
                    .forEach { targets += UnityTmpStaticBundlePatcher.Target(name, it.pathId) }
            }
            file.delete()
        }
        stream.delete()
        if (targets.isEmpty()) return null

        val patchedBundle = File(workDir, "bundle-ar")
        val report = UnityTmpStaticBundlePatcher.patchAll(
            bundle, patchedBundle, targets, fontBytes, ArabicShaper.emittedCodepoints, File(workDir, "patch")
        ) ?: return null
        if (report.patched.isEmpty()) return null

        rebuildApk(zip, inputApk, outputApk, mapOf(BUNDLE_ENTRY to patchedBundle))
        return Report(
            report.patched.size, report.refused.size,
            report.patched.maxOf { it.addedUnicodes.size }, outputApk
        )
    }

    private fun rebuildApk(zip: ZipFile, inputApk: File, outputApk: File, replacements: Map<String, File>) {
        val parent = outputApk.absoluteFile.parentFile ?: error("output directory invalid")
        require(parent.isDirectory || parent.mkdirs())
        val staged = Files.createTempFile(parent.toPath(), ".arabify-tmpstatic-", ".tmp").toFile()
        try {
            val counting = CountingOutputStream(staged.outputStream().buffered())
            ZipOutputStream(counting).use { out ->
                var written = 0
                val all = zip.entries()
                while (all.hasMoreElements()) {
                    val entry = all.nextElement()
                    require(++written <= MAX_ENTRIES)
                    val upper = entry.name.uppercase()
                    if (upper.startsWith("META-INF/") && (upper.endsWith(".SF") || upper.endsWith(".RSA") ||
                            upper.endsWith(".DSA") || upper.endsWith(".EC") || upper == "META-INF/MANIFEST.MF")
                    ) continue
                    val replacement = replacements[entry.name]
                    out.putNextEntry(ApkZipEntryPolicy.createWithFileReplacement(entry, replacement, counting.bytesWritten))
                    if (!entry.isDirectory) {
                        if (replacement != null) {
                            replacement.inputStream().buffered().use { it.copyTo(out) }
                        } else {
                            zip.getInputStream(entry).use { it.copyTo(out) }
                        }
                    }
                    out.closeEntry()
                }
            }
            UnityAssetIntegrityVerifier.verifyUnchanged(inputApk, staged, replacements.keys)
            Files.move(staged.toPath(), outputApk.absoluteFile.toPath(),
                StandardCopyOption.ATOMIC_MOVE, StandardCopyOption.REPLACE_EXISTING)
        } finally {
            staged.delete()
        }
    }
}
