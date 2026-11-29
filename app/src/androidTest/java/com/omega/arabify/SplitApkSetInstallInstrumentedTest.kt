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

    @Test
    fun rebuiltAndSignedSplitSetInstallsOnDevice() {
        runBlocking {
            val instrumentation = InstrumentationRegistry.getInstrumentation()
            val context = instrumentation.targetContext
            val handoff = File(context.externalCacheDir, "splitset")
            handoff.deleteRecursively()
            handoff.mkdirs()

            // The adb push that stages the fixture can race the emulator's
            // storage mount, so copy with a bounded retry and surface the
            // shell evidence when the files still do not land.
            val baseSrc = File(handoff, "base-src.apk")
            val splitSrc = File(handoff, "split-src.apk")
            var cpFixtureBase = ""
            var cpFixtureSplit = ""
            var attempt = 0
            while (attempt < 3 && (!baseSrc.isFile || baseSrc.length() == 0L || !splitSrc.isFile || splitSrc.length() == 0L)) {
                if (attempt > 0) Thread.sleep(2000)
                cpFixtureBase = runShell("cp /data/local/tmp/arabify-splitfixture/base.apk ${handoff.absolutePath}/base-src.apk")
                cpFixtureSplit = runShell("cp /data/local/tmp/arabify-splitfixture/split_config_mdpi.apk ${handoff.absolutePath}/split-src.apk")
                attempt++
            }
            val fixtureListing = runShell("ls -la /data/local/tmp/arabify-splitfixture").replace('\n', '|')
            Log.i(
                "SplitSetInstall",
                "stage=fixture-copy attempts=$attempt cpBase=${cpFixtureBase.trim()} cpSplit=${cpFixtureSplit.trim()} src=$fixtureListing"
            )
            assertTrue("fixture base APK missing after $attempt attempts: cp=$cpFixtureBase src=$fixtureListing", baseSrc.isFile && baseSrc.length() > 0)
            assertTrue("fixture split APK missing after $attempt attempts: cp=$cpFixtureSplit src=$fixtureListing", splitSrc.isFile && splitSrc.length() > 0)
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

            // The split file's install name derives the expected split id:
            // "config_mdpi.apk" matches the manifest split="config_mdpi".
            val shellDir = "/data/local/tmp/arabify-splitset-signed"
            runShell("rm -rf $shellDir && mkdir -p $shellDir")
            val shellBase = File(handoff, "install-base.apk")
            val shellSplit = File(handoff, "config_mdpi.apk")
            signedBase.copyTo(shellBase, overwrite = true)
            signedSplit.copyTo(shellSplit, overwrite = true)
            val cpBase = runShell("cp ${shellBase.absolutePath} $shellDir/base.apk")
            val cpSplit = runShell("cp ${shellSplit.absolutePath} $shellDir/config_mdpi.apk")
            val shellListing = runShell("ls -la $shellDir").replace('\n', '|')
            val handoffListing = runShell("ls -la ${handoff.absolutePath}").replace('\n', '|')
            Log.i(
                "SplitSetInstall",
                "stage=staged-for-shell shell=$shellListing handoff=$handoffListing " +
                    "cpBase=${cpBase.trim()} cpSplit=${cpSplit.trim()}"
            )
            assertTrue(
                "shell base copy failed: cp=$cpBase ls=$shellListing",
                runShell("test -s $shellDir/base.apk && echo OK").contains("OK")
            )
            assertTrue(
                "shell split copy failed: cp=$cpSplit ls=$shellListing",
                runShell("test -s $shellDir/config_mdpi.apk && echo OK").contains("OK")
            )

            runShell("pm uninstall $fixturePackage")
            val created = runShell("pm install-create")
            Log.i("SplitSetInstall", "install-create=$created")
            val sessionId = Regex("\\[(\\d+)\\]").find(created)?.groupValues?.get(1)
            assertNotNull("pm install-create failed: $created", sessionId)
            val baseSize = File(handoff, "install-base.apk").length()
            val splitSize = File(handoff, "config_mdpi.apk").length()
            val writeBase = runShell("pm install-write -S $baseSize $sessionId base.apk $shellDir/base.apk")
            val writeSplit = runShell("pm install-write -S $splitSize $sessionId config_mdpi.apk $shellDir/config_mdpi.apk")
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
            runShell("rm -rf $shellDir")

            Log.i("SplitSetInstall", "split-set-installed=true members=2")
            handoff.deleteRecursively()
            workDir.deleteRecursively()
        }
    }
}
