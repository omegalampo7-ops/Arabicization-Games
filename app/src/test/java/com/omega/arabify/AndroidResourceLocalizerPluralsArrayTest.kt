package com.omega.arabify

import com.reandroid.apk.ApkModule
import com.reandroid.arsc.chunk.PackageBlock
import com.reandroid.arsc.value.Entry
import com.reandroid.arsc.value.ResConfig
import java.io.File
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Proves the resources.arsc plurals/string-array phase against a real
 * compiled APK: the fixture is built by the SDK's own aapt2 from the sources
 * in app/src/test/resources/arscfixture, transformed, then reopened with
 * ARSCLib so the assertions read the binary the way Android would.
 */
class AndroidResourceLocalizerPluralsArrayTest {

    // The translator receives the PROTECTED text (placeholders swapped for
    // markers), so plural matches keep the marker prefix for restore.
    private val fakeArabic: suspend (String) -> String = { text ->
        when {
            text == "Start Game" -> "ابدأ اللعبة"
            text == "Zorblax" -> "زوربلاكس"
            text.endsWith("coins") -> text.removeSuffix("coins") + "عملات"
            text.endsWith("coin") -> text.removeSuffix("coin") + "عملة"
            else -> error("unexpected text: $text")
        }
    }

    private fun arabicEntry(pkg: PackageBlock, type: String, name: String): Entry? {
        val entry = pkg.getEntry(ResConfig.parse("-ar"), type, name) ?: return null
        return if (entry.isNull()) null else entry
    }

    @Test
    fun pluralsAndStringArraysAreWrittenToTheArabicConfig() {
        runBlocking {
            val fixture = ArscFixtureBuilder.build()
            val output = File.createTempFile("arabify-arsc-out", ".apk")

            val report = AndroidResourceLocalizer.transformEnglishStringsToUnsigned(
                fixture, output, fakeArabic
            )

            // 1 string + 2 plural source keys + 3 array items.
            assertEquals(6, report.discoveredStrings)
            assertEquals(6, report.translatedStrings)
            assertEquals(0, report.skippedStrings)
            assertEquals(0, report.existingArabicStrings)

            ApkModule.loadApkFile(output).use { module ->
                module.setLoadDefaultFramework(false)
                val pkg = module.getTableBlock().first()

                val title = arabicEntry(pkg, "string", "title")
                assertNotNull("missing -ar string", title)
                assertEquals("ابدأ اللعبة", title!!.getValueAsString())

                val coins = arabicEntry(pkg, "plurals", "coins")
                assertNotNull("missing -ar plurals", coins)
                val plurals = coins!!.getResValueMapArray()
                assertEquals("Arabic plurals must carry all six quantity keys", 6, plurals.size())
                val byKey = (0 until plurals.size()).associate { i ->
                    plurals.get(i).getNameId() to plurals.get(i).getValueAsString()
                }
                assertEquals("%d عملة", byKey[ArabicPluralBagKeys.ONE])
                // Every non-one category reuses the plural translation: the
                // documented no-fake-inflection policy.
                for (key in listOf(
                    ArabicPluralBagKeys.ZERO, ArabicPluralBagKeys.TWO,
                    ArabicPluralBagKeys.FEW, ArabicPluralBagKeys.MANY, ArabicPluralBagKeys.OTHER
                )) {
                    assertEquals("%d عملات", byKey[key])
                }

                val menu = arabicEntry(pkg, "array", "menu")
                assertNotNull("missing -ar string-array", menu)
                val items = menu!!.getResValueMapArray()
                assertEquals(3, items.size())
                assertEquals("العب", items.get(0).getValueAsString())
                assertEquals("خيارات", items.get(1).getValueAsString())
                assertEquals("زوربلاكس", items.get(2).getValueAsString())
            }
            fixture.delete()
            output.delete()
        }
    }

    @Test
    fun aQualityRejectedArrayItemFallsBackToSourceTextAndCountsSkipped() {
        runBlocking {
            val fixture = ArscFixtureBuilder.build()
            val output = File.createTempFile("arabify-arsc-out", ".apk")
            // Translate everything except "Zorblax", which the translator
            // mangles (empty string): the quality gate must reject it.
            val partial: suspend (String) -> String = { text ->
                when {
                    text == "Start Game" -> "ابدأ اللعبة"
                    text.endsWith("coins") -> text.removeSuffix("coins") + "عملات"
                    text.endsWith("coin") -> text.removeSuffix("coin") + "عملة"
                    else -> ""
                }
            }

            val report = AndroidResourceLocalizer.transformEnglishStringsToUnsigned(
                fixture, output, partial
            )

            assertTrue("the rejected item must count as skipped", report.skippedStrings >= 1)
            ApkModule.loadApkFile(output).use { module ->
                module.setLoadDefaultFramework(false)
                val pkg = module.getTableBlock().first()
                val menu = arabicEntry(pkg, "array", "menu")
                assertNotNull("bag must stay complete even on rejection", menu)
                val items = menu!!.getResValueMapArray()
                assertEquals(3, items.size())
                assertEquals("العب", items.get(0).getValueAsString())
                assertEquals("خيارات", items.get(1).getValueAsString())
                // Item 2 fell back to source text; the bag is still whole.
                assertEquals("Zorblax", items.get(2).getValueAsString())
            }
            fixture.delete()
            output.delete()
        }
    }
}

/** Builds the test fixture APK with the SDK's aapt2; sources are committed,
 * the APK output never is. */
internal object ArscFixtureBuilder {

    fun build(): File {
        val buildTools = findBuildTools()
        val androidJar = File(buildTools.parentFile.parentFile, "platforms/android-36/android.jar")
        check(androidJar.isFile) { "android.jar not found under ${androidJar.parent}" }
        val outDir = createTempDir()
        val resZip = File(outDir, "res.zip")
        val fixture = File(outDir, "fixture.apk")
        run(ProcessBuilder(
            File(buildTools, "aapt2").absolutePath, "compile", "--dir",
            File(fixtureRoot(), "res").absolutePath, "-o", resZip.absolutePath
        ))
        run(ProcessBuilder(
            File(buildTools, "aapt2").absolutePath, "link", "-o", fixture.absolutePath,
            "-I", androidJar.absolutePath,
            "--manifest", File(fixtureRoot(), "AndroidManifest.xml").absolutePath,
            resZip.absolutePath
        ))
        check(fixture.isFile && fixture.length() > 0)
        return fixture
    }

    private fun fixtureRoot(): File {
        val url = ArscFixtureBuilder::class.java.classLoader.getResource("arscfixture")
        checkNotNull(url) { "arscfixture test resources not on the classpath" }
        return File(url.toURI())
    }

    private fun run(builder: ProcessBuilder) {
        builder.redirectErrorStream(true)
        val process = builder.start()
        val output = String(process.inputStream.readBytes())
        check(process.waitFor() == 0) { "aapt2 failed: $output" }
    }

    private fun findBuildTools(): File {
        val sdk = System.getenv("ANDROID_HOME")?.takeIf { it.isNotBlank() }
            ?: System.getenv("ANDROID_SDK_ROOT")?.takeIf { it.isNotBlank() }
            ?: readSdkDirFromLocalProperties()
        checkNotNull(sdk) { "no Android SDK found (ANDROID_HOME/local.properties)" }
        val dir = File(sdk, "build-tools")
        val newest = dir.listFiles()?.filter { it.isDirectory }?.maxByOrNull { it.name }
        checkNotNull(newest) { "no build-tools under $dir" }
        return newest
    }

    private fun readSdkDirFromLocalProperties(): String? {
        var dir = File(System.getProperty("user.dir"))
        while (true) {
            val props = File(dir, "local.properties")
            if (props.isFile) {
                return props.readLines().firstOrNull { it.startsWith("sdk.dir=") }
                    ?.substringAfter("sdk.dir=")
            }
            dir = dir.parentFile ?: return null
        }
    }
}
