package com.omega.arabify

import java.io.File
import java.util.zip.ZipEntry
import java.util.zip.ZipFile
import java.util.zip.ZipOutputStream
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The font-planning step has to be reachable from a test before anything can be said about what blocks it.
 *
 * Tajawal covers only part of what the pre-shaper emits, so the merge branch runs; Vazirmatn covers all of it and
 * the step returns the original font untouched, which is what an earlier fixture of mine did without saying so.
 */
class ArabicFontMergeLicenceTest {

    private val amiri = File("src/main/assets/fonts/Amiri-Regular.ttf").readBytes()
    private val gameFont = File("src/main/assets/fonts/catalog/tajawal-regular.ttf").readBytes()

    private val languagesXml = """
        <languages>
          <FontSet id="default" defaultFontName="tajawal.ttf" defaultBoldFontName="tajawal.ttf" />
        </languages>
    """.trimIndent()

    private fun zipWith(sidecar: String? = null): ZipFile {
        val file = File.createTempFile("font-merge", ".zip")
        file.deleteOnExit()
        ZipOutputStream(file.outputStream()).use { out ->
            out.putNextEntry(ZipEntry("assets/fonts/tajawal.ttf"))
            out.write(gameFont)
            out.closeEntry()
            if (sidecar != null) {
                out.putNextEntry(ZipEntry("assets/fonts/tajawal-OFL.txt"))
                out.write(sidecar.toByteArray())
                out.closeEntry()
            }
        }
        return ZipFile(file)
    }

    private fun plan(licenseText: String? = null, sidecar: String? = null) = zipWith(sidecar).use { zip ->
        GettextPoLocalizer.planFonts(
            zip,
            languagesXml,
            GettextPoLocalizer.FontInjection(licenseText = { licenseText }, fontBytes = { amiri }),
        )
    }

    private fun report(line: String) {
        println(line)
        File("build/licence-lines.txt").appendText(line + "\n", Charsets.UTF_8)
    }

    private val amiriLicense = File("src/main/assets/fonts/licenses/OFL-amiri.txt").readText()
    private val tajawalLicense = File("src/main/assets/fonts/licenses/OFL-tajawal.txt").readText()

    @Test
    fun theMergeBranchIsReachableAtAll() {
        val plan = plan(licenseText = amiriLicense, sidecar = tajawalLicense)

        assertTrue("no merged font was produced: reason=${plan.reason}", plan.fontsMerged.contains("assets/fonts/tajawal-Ar.ttf"))
        assertTrue("the merged bytes are missing", plan.newFontEntries.containsKey("assets/fonts/tajawal-Ar.ttf"))
    }

    @Test
    fun aMergeWithNoLicenceTextIsBlockedAndTheReasonNamesBothFonts() {
        val plan = plan()
        report("BLOCKED-LINE ${plan.reason}")

        assertTrue("nothing should have been merged: ${plan.fontsMerged}", plan.fontsMerged.isEmpty())
        assertTrue("the reason does not name the game font: ${plan.reason}", plan.reason?.contains("Tajawal") == true)
        assertTrue("the reason does not name the glyph source: ${plan.reason}", plan.reason?.contains("Noto Naskh Arabic") == true)
        assertTrue("the reason does not say it was blocked: ${plan.reason}", plan.reason?.contains("منع") == true)
    }

    @Test
    fun theGameFontsLicenceIsRequiredToo() {
        // The catalogue licence for the glyph source is not enough: the merged outline is the game font's.
        val plan = plan(licenseText = amiriLicense)

        assertTrue("nothing should have been merged: ${plan.fontsMerged}", plan.fontsMerged.isEmpty())
        assertTrue("the reason does not name the game font: ${plan.reason}", plan.reason?.contains("Tajawal") == true)
    }

    @Test
    fun theGlyphSourcesLicenceIsRequiredToo() {
        val plan = plan(sidecar = tajawalLicense)

        assertTrue("nothing should have been merged: ${plan.fontsMerged}", plan.fontsMerged.isEmpty())
        assertTrue("the reason does not name the glyph source: ${plan.reason}", plan.reason?.contains("Noto Naskh Arabic") == true)
    }

    @Test
    fun aSidecarNextToTheGameFontPlusACatalogueLicenceLetsItThrough() {
        val plan = plan(licenseText = amiriLicense, sidecar = tajawalLicense)
        report("CLEARED-LINE reason=${plan.reason} merged=${plan.fontsMerged}")

        assertTrue("the sidecar licence was not read: ${plan.reason}", plan.fontsMerged.isNotEmpty())
    }
}
