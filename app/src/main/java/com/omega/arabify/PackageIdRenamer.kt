package com.omega.arabify

import com.reandroid.apk.ApkModule
import java.io.File

/**
 * Installs the Arabic copy next to the original instead of replacing it.
 *
 * The original game keeps its package id, its data and its progress. The Arabic copy gets a
 * different package id, so Android treats it as a separate app: nothing has to be uninstalled, and
 * the system installer never deletes anything. The copy starts with its own empty data, which is
 * why the app says so before it starts.
 */
internal object PackageIdRenamer {
    /** The package id the Arabic copy is installed under, next to the untouched original. */
    fun alongsidePackageName(packageName: String): String = "$packageName.arabify"

    /**
     * Rewrites the manifest package and every resources table package of [inputApk] into
     * [outputApk]. The result is unsigned; the caller signs it like any other output.
     */
    fun rewritePackageName(inputApk: File, outputApk: File, newPackageName: String) {
        require(newPackageName.isNotBlank()) { "اسم الحزمة الجديد فاضي." }
        ApkModule.loadApkFile(inputApk).use { module ->
            module.setLoadDefaultFramework(false)
            val manifest = module.androidManifestBlock
                ?: error("لم يتم العثور على AndroidManifest داخل النسخة المعربة.")
            manifest.setPackageName(newPackageName)
            module.getTableBlock()?.listPackages()?.forEach { it.setName(newPackageName) }
            module.refreshTable()
            // A renamed APK is signed again, so the old v1 signature files must go with the old
            // signature block; leaving them in place gives the installer a broken archive.
            module.getInputSources().map { it.alias }.filter { path ->
                path.startsWith("META-INF/", ignoreCase = true) &&
                    listOf(".RSA", ".DSA", ".EC", ".SF", ".MF").any { path.endsWith(it, ignoreCase = true) }
            }.forEach { module.removeInputSource(it) }
            module.setApkSignatureBlock(null)
            outputApk.parentFile?.mkdirs()
            module.writeApk(outputApk)
        }
    }
}
