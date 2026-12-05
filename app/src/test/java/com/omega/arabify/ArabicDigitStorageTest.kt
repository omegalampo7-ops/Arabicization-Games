package com.omega.arabify

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * A13: digits are stored as ASCII, and the digit family is a display choice. This pins the storage side
 * so a later change cannot quietly start writing Arabic-Indic codepoints into a game's files, which would
 * have to be un-written when the policy changes.
 */
class ArabicDigitStorageTest {

    private fun arabicIndicCount(text: String): Int =
        text.count { it in '\u0660'..'\u0669' || it in '\u06F0'..'\u06F9' }

    @Test
    fun theDefaultStoresAsciiDigits() {
        val stored = ArabicStyleLint.lint("المستوى ٣ من ٥، الخصم ٥٠%", ArabicStyleLint.PRODUCT_DEFAULT).text

        assertEquals(0, arabicIndicCount(stored))
        assertTrue(stored.contains("3"))
    }

    @Test
    fun anExplicitArabicIndicPolicyIsTheOnlyWayToStoreThem() {
        val stored = ArabicStyleLint.lint("المستوى 3 من 5", ArabicStyleLint.NumeralPolicy.ARABIC_INDIC).text

        assertEquals(2, arabicIndicCount(stored))
    }

    @Test
    fun reportOnlyNeverRewritesStoredDigits() {
        val text = "المستوى ٣ من 5"
        val result = ArabicStyleLint.lint(text, ArabicStyleLint.NumeralPolicy.REPORT_ONLY)

        assertEquals(text, result.text)
        assertTrue(result.findings.any { it.code == "B2_mixed_digits" })
    }
}
