package com.omega.arabify

import android.os.ParcelFileDescriptor
import com.android.apksig.ApkVerifier
import android.util.Log
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import java.io.File
import java.util.zip.ZipFile
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith

/**
 * End-to-end split-set chain proof on an emulator: rebuild the synthetic
 * split set (base + config_mdpi, built by .github/scripts/build-split-fixture.sh),
 * sign every member with the app key, install the set through
 * `pm install-create/write/commit`, and verify the package manager reports
 * both members installed under one package.
 *
 * The two-step shell copy is required because the shell user cannot read the
 * app's private cache and the app cannot read /data/local/tmp; the external
 * cache directory is the shared hand-off point.
 */
@RunWith(AndroidJUnit4::class)
class SplitApkSetInstallInstrumentedTest {

    private val fixturePackage = "com.omega.arabify.splitfixture"

    private val fakeArabic: suspend (String) -> String = { text ->
        when (text) {
            "Start Game" -> "ابدأ اللعبة"
            "Options" -> "الخيارات"
            else -> text
        }
    }

    private fun runShell(command: String): String {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        // Merge stderr into stdout so cp/pm failures are visible in logcat.
        val descriptor = instrumentation.uiAutomation.executeShellCommand(command + " 2>&1")
        return ParcelFileDescriptor.AutoCloseInputStream(descriptor).use { String(it.readBytes()) }
    }

    // Raw stdout bytes; no stderr merge, which would corrupt a binary stream.
    private fun runShellBytes(command: String): ByteArray {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val descriptor = instrumentation.uiAutomation.executeShellCommand(command)
        return ParcelFileDescriptor.AutoCloseInputStream(descriptor).use { it.readBytes() }
    }

    @Test
    fun rebuiltAndSignedSplitSetInstallsOnDevice() {
        runBlocking {
            val instrumentation = InstrumentationRegistry.getInstrumentation()
            val context = instrumentation.targetContext
            val handoff = File(context.externalCacheDir, "splitset")
            handoff.deleteRecursively()
            handoff.mkdirs()

            // Shell-to-app file copies through the emulated-storage FUSE view
            // are unreliable on the CI emulator (a silent cp with a verified
            // world-readable source never became visible to the app), so the
            // shell only READS the fixture and streams it over stdout; the app
            // writes its own handoff files. Bounded retry guards boot races.
            val baseSrc = File(handoff, "base-src.apk")
            val splitSrc = File(handoff, "split-src.apk")
            val fixtureDir = "/data/local/tmp/arabify-splitfixture"
            val baseSize = runShell("wc -c < $fixtureDir/base.apk").trim().toLongOrNull() ?: -1L
            val splitSize = runShell("wc -c < $fixtureDir/split_config_mdpi.apk").trim().toLongOrNull() ?: -1L
            var baseBytes = ByteArray(0)
            var splitBytes = ByteArray(0)
            var attempt = 0
            while (attempt < 3 && (baseBytes.size.toLong() != baseSize || splitBytes.size.toLong() != splitSize)) {
                if (attempt > 0) Thread.sleep(2000)
                baseBytes = runShellBytes("cat $fixtureDir/base.apk")
                splitBytes = runShellBytes("cat $fixtureDir/split_config_mdpi.apk")
                attempt++
            }
            val fixtureListing = runShell("ls -la $fixtureDir").replace('\n', '|')
            Log.i(
                "SplitSetInstall",
                "stage=fixture-copy attempts=$attempt base=$baseSize/${baseBytes.size} split=$splitSize/${splitBytes.size} src=$fixtureListing"
            )
            assertTrue(
                "fixture base APK unreadable via shell after $attempt attempts: want $baseSize got ${baseBytes.size} src=$fixtureListing",
                baseSize > 0 && baseBytes.size.toLong() == baseSize
            )
            assertTrue(
                "fixture split APK unreadable via shell after $attempt attempts: want $splitSize got ${splitBytes.size} src=$fixtureListing",
                splitSize > 0 && splitBytes.size.toLong() == splitSize
            )
            baseSrc.writeBytes(baseBytes)
            splitSrc.writeBytes(splitBytes)
            Log.i("SplitSetInstall", "stage=fixture-staged baseBytes=${baseSrc.length()} splitBytes=${splitSrc.length()}")

            val workDir = File(context.cacheDir, "splitset-work")
            workDir.deleteRecursively()
            val setReport = SplitApkSetLocalizer.localizeSet(
                listOf(baseSrc, splitSrc), File(workDir, "unsigned"), tx = fakeArabic
            )
            assertEquals(2, setReport.members.size)
            assertTrue(setReport.anyTransformed)
            assertEquals(2, setReport.stringsTranslated)

            Log.i("SplitSetInstall", "stage=localized members=${setReport.members.size} translated=${setReport.stringsTranslated}")
            val signed = SplitApkSetLocalizer.signSet(context, setReport, File(workDir, "signed"))
            assertEquals(2, signed.size)
            Log.i("SplitSetInstall", "stage=signed")
            val signedBase = signed.first { it.name == "base.apk" }
            val signedSplit = signed.first { it.name != "base.apk" }

            ZipFile(signedBase).use { zip ->
                val entry = zip.getEntry("assets/strings.json")
                assertNotNull("rebuilt base lost strings.json", entry)
                val json = zip.getInputStream(entry).use { String(it.readBytes()) }
                assertTrue("base member not translated", json.contains("ابدأ اللعبة"))
            }
            Log.i("SplitSetInstall", "stage=zip-verified")

            // PackageManager.getPackageArchiveInfo only parses monolithic (base)
            // APKs; a config split is not a full APK and parses as null on
            // API 35. Verify the base through PackageManager and both members
            // through apksig's ApkVerifier (scheme v2+ signer certificates).
            val pm = context.packageManager
            val baseInfo = pm.getPackageArchiveInfo(
                signedBase.absolutePath, android.content.pm.PackageManager.GET_SIGNING_CERTIFICATES
            )
            Log.i(
                "SplitSetInstall",
                "stage=archive-info base=${baseInfo != null} baseSigning=${baseInfo?.signingInfo != null}"
            )
            assertNotNull("base archive info null for " + signedBase.absolutePath, baseInfo)
            assertNotNull("base signingInfo null (v2+ block missing?)", baseInfo!!.signingInfo)
            assertTrue("base signers empty", baseInfo.signingInfo!!.apkContentsSigners.isNotEmpty())

            val baseVerify = ApkVerifier.Builder(signedBase).build().verify()
            val splitVerify = ApkVerifier.Builder(signedSplit).build().verify()
            assertTrue(
                "base apksig verification failed: " + baseVerify.errors.joinToString("; "),
                baseVerify.isVerified
            )
            assertTrue(
                "split apksig verification failed: " + splitVerify.errors.joinToString("; "),
                splitVerify.isVerified
            )
            val baseSigners = baseVerify.signerCertificates
            val splitSigners = splitVerify.signerCertificates
            Log.i(
                "SplitSetInstall",
                "stage=signers base=${baseSigners.size} split=${splitSigners.size}"
            )
            assertTrue("base signers empty", baseSigners.isNotEmpty())
            assertTrue("split signers empty", splitSigners.isNotEmpty())
            assertTrue(
                "split members must share one signer",
                baseSigners.first().encoded.contentEquals(splitSigners.first().encoded)
            )

            // The split's session name derives the expected split id:
            // "config_mdpi.apk" matches the manifest split="config_mdpi".
            // pm runs as the shell user, which shares the app's emulated
            // storage FUSE view, so the session streams the APKs from the
            // handoff directory in place - no second copy through
            // /data/local/tmp (that hop proved unreliable on the emulator).
            val shellBase = File(handoff, "install-base.apk")
            val shellSplit = File(handoff, "config_mdpi.apk")
            signedBase.copyTo(shellBase, overwrite = true)
            signedSplit.copyTo(shellSplit, overwrite = true)
            val handoffListing = runShell("ls -la ${handoff.absolutePath}").replace('\n', '|')
            Log.i("SplitSetInstall", "stage=staged-for-shell handoff=$handoffListing")
            assertTrue(
                "shell cannot see staged base: $handoffListing",
                runShell("test -s ${shellBase.absolutePath} && echo OK").contains("OK")
            )
            assertTrue(
                "shell cannot see staged split: $handoffListing",
                runShell("test -s ${shellSplit.absolutePath} && echo OK").contains("OK")
            )

            runShell("pm uninstall $fixturePackage")
            val created = runShell("pm install-create")
            Log.i("SplitSetInstall", "install-create=$created")
            val sessionId = Regex("\\[(\\d+)\\]").find(created)?.groupValues?.get(1)
            assertNotNull("pm install-create failed: $created", sessionId)
            val writeBase = runShell(
                "pm install-write -S ${shellBase.length()} $sessionId base.apk ${shellBase.absolutePath}"
            )
            assertTrue("pm install-write base failed: $writeBase", writeBase.contains("Success"))
            val writeSplit = runShell(
                "pm install-write -S ${shellSplit.length()} $sessionId config_mdpi.apk ${shellSplit.absolutePath}"
            )
            assertTrue("pm install-write split failed: $writeSplit", writeSplit.contains("Success"))
            Log.i("SplitSetInstall", "install-write base=$writeBase split=$writeSplit")
            val committed = runShell("pm install-commit $sessionId")
            Log.i("SplitSetInstall", "install-commit=$committed")
            assertTrue("pm install-commit failed: $committed", committed.contains("Success"))

            val paths = runShell("pm path $fixturePackage")
            Log.i("SplitSetInstall", "pm-path=$paths")
            assertTrue("base member missing after install: $paths", paths.contains("base.apk"))
            assertTrue(
                "config_mdpi split missing after install: $paths",
                paths.contains("config_mdpi.apk")
            )
            runShell("pm uninstall $fixturePackage")

            Log.i("SplitSetInstall", "split-set-installed=true members=2")
            handoff.deleteRecursively()
            workDir.deleteRecursively()
        }
    }
}
