package com.omega.arabify

import android.content.ContentValues
import android.provider.MediaStore
import android.util.Log
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.android.apksig.ApkVerifier
import com.reandroid.apk.ApkModule
import com.reandroid.arsc.value.ResConfig
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

/**
 * English -> Turkish on the installed open-source Minesweeper, through the
 * Android-resource tier.
 *
 * Minesweeper ships de/es/fr/it/pl/pt-BR and NO Turkish, so a values-tr table
 * in the output can only come from this run: that is what makes the emulator
 * screenshot usable as evidence for a language the game never had.
 */
@RunWith(AndroidJUnit4::class)
class RealGameTurkishResourceInstrumentedTest {

    @Test
    fun localizesInstalledMinesweeperIntoTurkishResourcesAndSignsOutput() {
        runBlocking {
            val instrumentation = InstrumentationRegistry.getInstrumentation()
            val context = instrumentation.targetContext
            val gamePackage = "com.joeld.minesweeper"
            val gameInfo = context.packageManager.getApplicationInfo(gamePackage, 0)
            val installedGameApk = File(gameInfo.sourceDir)
            assertTrue("The real test game APK is not readable", installedGameApk.isFile && installedGameApk.canRead())

            // Guard the input: if the Arabic leg's generated APK is still the
            // installed one, this run would measure Arabic -> Turkish and every
            // number below would be meaningless.
            run {
                val guard = ApkModule.loadApkFile(installedGameApk)
                try {
                    val table = guard.getTableBlock() ?: error("installed APK has no resources.arsc")
                    val packageBlock = table.firstOrNull { it.getName() == gamePackage }
                        ?: error("installed APK package block is missing")
                    var arabicBlocks = 0
                    val guardStringType = packageBlock.getSpecTypePair("string")
                    if (guardStringType != null) {
                        for (block in guardStringType.getTypeBlocks()) {
                            if (block.getResConfig().getQualifiers().contains("ar")) arabicBlocks++
                        }
                    }
                    assertTrue(
                        "the installed Minesweeper already carries values-ar ($arabicBlocks blocks): the input is not the English original",
                        arabicBlocks == 0
                    )
                } finally {
                    guard.close()
                }
            }

            val output = File(context.cacheDir, "minesweeper-arabify-tr.apk")
            val unsigned = File(context.cacheDir, "minesweeper-arabify-tr-unsigned.apk")
            output.delete()
            unsigned.delete()

            val translator = TargetLanguageTranslator(context, "tr")
            try {
                val report = withTimeout(12 * 60 * 1000L) {
                    Log.i("MinesweeperTr", "downloading the ML Kit English-Turkish model")
                    translator.prepare(requireWifi = false)
                    Log.i("MinesweeperTr", "model ready; translating the installed game")
                    AndroidResourceLocalizer.localizeEnglishStrings(
                        inputApk = installedGameApk,
                        outputApk = output,
                        unsignedApk = unsigned,
                        translate = { text -> translator.translate(text) },
                        context = context,
                        targetLanguage = "tr"
                    )
                }
                Log.i("MinesweeperTr", "translated ${report.translatedStrings}/${report.discoveredStrings}")
                assertTrue("No Android strings were discovered", report.discoveredStrings > 0)
                assertTrue("No strings were translated into Turkish", report.translatedStrings > 0)
                assertTrue("The translated APK was not created", output.isFile && output.length() > 0L)

                var turkishResourceCount = 0
                var newGameTurkish: String? = null
                var createModeTurkish: String? = null
                val module = ApkModule.loadApkFile(output)
                try {
                    val table = module.getTableBlock() ?: error("translated APK has no resources.arsc")
                    val packageBlock = table.firstOrNull { it.getName() == report.packageName }
                        ?: error("translated APK package block is missing")
                    val stringType = packageBlock.getSpecTypePair("string")
                        ?: error("translated APK has no string resources")
                    val turkishConfig = ResConfig.parse("-tr")
                    newGameTurkish = packageBlock.getEntry(turkishConfig, "string", "new_game")?.getValueAsString()
                    createModeTurkish = packageBlock.getEntry(turkishConfig, "string", "create_mode")?.getValueAsString()
                    for (block in stringType.getTypeBlocks()) {
                        if (!block.getResConfig().getQualifiers().contains("tr")) continue
                        for (entry in block.listEntries(true)) {
                            if (!entry.getValueAsString().isNullOrBlank()) turkishResourceCount++
                        }
                    }
                } finally {
                    module.close()
                }
                assertTrue("No Turkish-qualified string resources were written", turkishResourceCount > 0)
                assertTrue("The known new_game string has no Turkish value: $newGameTurkish", !newGameTurkish.isNullOrBlank())
                Log.i("MinesweeperTr", "values-tr strings=$turkishResourceCount new_game=$newGameTurkish create_mode=$createModeTurkish")

                val signature = ApkVerifier.Builder(output).build().verify()
                assertTrue("generated game APK signature is invalid: ${signature.errors}", signature.isVerified)

                val evidenceDir = File(context.filesDir, "real-game-turkish")
                check(evidenceDir.mkdirs() || evidenceDir.isDirectory)
                val preserved = File(evidenceDir, "minesweeper-turkish.apk")
                output.copyTo(preserved, overwrite = true)
                val reportFile = File(evidenceDir, "minesweeper-tr-report.txt")
                reportFile.writeText(
                    "target=tr\n" +
                        "gamePackage=${report.packageName}\n" +
                        "discoveredStrings=${report.discoveredStrings}\n" +
                        "translatedStrings=${report.translatedStrings}\n" +
                        "skippedStrings=${report.skippedStrings}\n" +
                        "turkishStringResources=$turkishResourceCount\n" +
                        "new_game=$newGameTurkish\n" +
                        "create_mode=$createModeTurkish\n" +
                        "signatureVerified=${signature.isVerified}\n" +
                        "apkBytes=${preserved.length()}\n"
                )

                fun publish(source: File, displayName: String, mimeType: String) {
                    val values = ContentValues().apply {
                        put(MediaStore.MediaColumns.DISPLAY_NAME, displayName)
                        put(MediaStore.MediaColumns.MIME_TYPE, mimeType)
                        put(MediaStore.MediaColumns.RELATIVE_PATH, "Download/ARABIFY")
                        put(MediaStore.MediaColumns.IS_PENDING, 1)
                    }
                    val uri = context.contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                        ?: error("could not create Downloads entry: $displayName")
                    context.contentResolver.openOutputStream(uri)?.use { stream ->
                        source.inputStream().use { it.copyTo(stream) }
                    } ?: error("could not open Downloads output: $displayName")
                    val ready = ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }
                    context.contentResolver.update(uri, ready, null, null)
                }
                publish(preserved, "minesweeper-turkish.apk", "application/vnd.android.package-archive")
                publish(reportFile, "minesweeper-tr-report.txt", "text/plain")
                Log.i("MinesweeperTr", "published the Turkish build and report to Downloads/ARABIFY")
            } finally {
                translator.close()
                unsigned.delete()
            }
        }
    }
}
