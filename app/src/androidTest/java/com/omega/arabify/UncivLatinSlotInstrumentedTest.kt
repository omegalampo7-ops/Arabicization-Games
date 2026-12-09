package com.omega.arabify

import android.content.ContentValues
import android.provider.MediaStore
import android.util.Log
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.android.apksig.ApkVerifier
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.security.MessageDigest
import java.util.zip.ZipFile

/**
 * English -> Turkish / Spanish on the real Unciv build, through the same
 * translation-folder tier the Arabic slot uses.
 *
 * Unciv ships its own Turkish.properties and Spanish.properties, so this slot
 * REPLACES the shipped file; the report says so and the assertions compare
 * bytes, so a screenshot of the game showing Turkish can never be mistaken for
 * the game's own translation: the installed APK is built here, from ML Kit
 * output, and every other entry is byte-identical to the original.
 *
 * Pass -e target tr (or es). Both scripts are Latin/LTR, so no font work and
 * no shaping run on this path.
 */
@RunWith(AndroidJUnit4::class)
class UncivLatinSlotInstrumentedTest {

    private fun digest(zip: ZipFile, entryName: String): ByteArray {
        val entry = zip.getEntry(entryName) ?: error("ZIP entry missing: $entryName")
        val digest = MessageDigest.getInstance("SHA-256")
        zip.getInputStream(entry).use { input ->
            val buffer = ByteArray(64 * 1024)
            while (true) {
                val read = input.read(buffer)
                if (read < 0) break
                digest.update(buffer, 0, read)
            }
        }
        return digest.digest()
    }

    @Test
    fun addsLatinLocaleSlotToRealUncivAndSignsOutput() {
        runBlocking {
            val context = InstrumentationRegistry.getInstrumentation().targetContext
            val target = InstrumentationRegistry.getArguments().getString("target") ?: "tr"
            val slotFileName = TargetLanguageTranslator.slotFileNameFor(target)
            val gamePackage = "com.unciv.app"
            val gameInfo = context.packageManager.getApplicationInfo(gamePackage, 0)
            val installedGameApk = File(gameInfo.sourceDir)
            assertTrue("The real Unciv APK is not readable", installedGameApk.isFile && installedGameApk.canRead())

            val unsigned = File(context.cacheDir, "unciv-latin-$target-unsigned.apk")
            val signed = File(context.cacheDir, "unciv-$target.apk")
            unsigned.delete()
            signed.delete()

            val translator = TargetLanguageTranslator(context, target)
            var attempt = 0
            var lastError: Exception? = null
            while (attempt < 3) {
                attempt++
                try {
                    Log.i("UncivLatin", "downloading the ML Kit English-$target model (attempt $attempt)")
                    translator.prepare(requireWifi = false)
                    lastError = null
                    break
                } catch (error: Exception) {
                    lastError = error
                    Log.w("UncivLatin", "model download attempt $attempt failed", error)
                }
            }
            assertTrue("ML Kit $target model unavailable: ${lastError?.message}", lastError == null)

            try {
                val report = LatinSlotLocalizer.addSlot(installedGameApk, unsigned, slotFileName) { text ->
                    if (text.isBlank()) text else translator.translate(text)
                }
                Log.i(
                    "UncivLatin",
                    "slot=${report.slotEntry} replacedShipped=${report.replacedShippedSlot} " +
                        "translated=${report.stringsTranslated} skipped=${report.stringsSkipped} " +
                        "repaired=${report.repaired} reasons=${report.skipReasons}"
                )
                assertEquals("assets/jsons/translations/$slotFileName", report.slotEntry)
                assertTrue("too few strings translated: ${report.stringsTranslated}", report.stringsTranslated > 1000)
                assertTrue("unsigned localized APK missing", unsigned.isFile && unsigned.length() > 0L)

                ZipFile(installedGameApk).use { original ->
                    ZipFile(unsigned).use { localized ->
                        val slotEntry = localized.getEntry(report.slotEntry) ?: error("slot entry missing")
                        val slotText = localized.getInputStream(slotEntry).use { it.readBytes() }.toString(Charsets.UTF_8)
                        val baseText = original.getInputStream(original.getEntry(report.baseEntry)).use { it.readBytes() }
                            .toString(Charsets.UTF_8)
                        fun keysOf(text: String): Set<String> = text.split('\n')
                            .mapNotNull { line ->
                                val index = line.indexOf('=')
                                if (index <= 0) null else line.substring(0, index).trim()
                            }
                            .toSet()
                        assertEquals("template keys were not preserved in the $target slot", keysOf(baseText), keysOf(slotText))
                        assertTrue(
                            "slot carries no non-ASCII $target text",
                            slotText.any { it.code in 0x00C0..0x024F }
                        )
                        val shipped = original.getEntry(report.slotEntry)
                        if (shipped != null) {
                            assertTrue(
                                "the slot must replace the shipped translation with our own bytes",
                                !digest(original, report.slotEntry).contentEquals(digest(localized, report.slotEntry))
                            )
                        }
                        var compared = 0
                        for (entry in original.entries().asSequence()) {
                            if (entry.name == report.slotEntry) continue
                            if (AndroidAssetLocalizer.isOldSignature(entry.name)) continue
                            if (entry.isDirectory) continue
                            assertTrue(
                                "existing entry bytes changed: ${entry.name}",
                                digest(original, entry.name).contentEquals(digest(localized, entry.name))
                            )
                            compared++
                        }
                        assertTrue("too few entries compared: $compared", compared > 100)
                    }
                }

                ApkSigningService.signAndVerify(context, unsigned, signed)
                val verification = ApkVerifier.Builder(signed).build().verify()
                assertTrue("signed Unciv APK failed verification: ${verification.errors}", verification.isVerified)

                val evidenceDir = File(context.filesDir, "unciv-latin-$target")
                check(evidenceDir.mkdirs() || evidenceDir.isDirectory)
                val preservedApk = File(evidenceDir, "unciv-$target.apk")
                signed.copyTo(preservedApk, overwrite = true)
                val reportFile = File(evidenceDir, "unciv-$target-report.txt")
                reportFile.writeText(
                    "target=$target\n" +
                        "gamePackage=$gamePackage\n" +
                        "slotEntry=${report.slotEntry}\n" +
                        "replacedShippedSlot=${report.replacedShippedSlot}\n" +
                        "translatedStrings=${report.stringsTranslated}\n" +
                        "skippedStrings=${report.stringsSkipped}\n" +
                        "repairedStrings=${report.repaired}\n" +
                        "skipReasons=${report.skipReasons}\n" +
                        "signatureVerified=${verification.isVerified}\n" +
                        "apkBytes=${preservedApk.length()}\n"
                )

                fun publishToDownloads(source: File, displayName: String, mimeType: String) {
                    val values = ContentValues().apply {
                        put(MediaStore.MediaColumns.DISPLAY_NAME, displayName)
                        put(MediaStore.MediaColumns.MIME_TYPE, mimeType)
                        put(MediaStore.MediaColumns.RELATIVE_PATH, "Download/ARABIFY")
                        put(MediaStore.MediaColumns.IS_PENDING, 1)
                    }
                    val uri = context.contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                        ?: error("could not create Downloads entry: $displayName")
                    try {
                        context.contentResolver.openOutputStream(uri)?.use { stream ->
                            source.inputStream().use { input -> input.copyTo(stream) }
                        } ?: error("could not open Downloads output: $displayName")
                        val ready = ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }
                        context.contentResolver.update(uri, ready, null, null)
                    } catch (error: Throwable) {
                        context.contentResolver.delete(uri, null, null)
                        throw error
                    }
                }
                publishToDownloads(preservedApk, "unciv-$target.apk", "application/vnd.android.package-archive")
                publishToDownloads(reportFile, "unciv-$target-report.txt", "text/plain")
                Log.i("UncivLatin", "published signed $target build and report to Downloads/ARABIFY")
            } finally {
                translator.close()
                unsigned.delete()
                signed.delete()
            }
        }
    }
}
