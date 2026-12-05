package com.omega.arabify

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ArabicStyleLintTest {

    private fun codes(text: String, policy: ArabicStyleLint.NumeralPolicy = ArabicStyleLint.NumeralPolicy.REPORT_ONLY) =
        ArabicStyleLint.lint(text, policy).findings.map { it.code }

    @Test
    fun replacesAsciiCommaBetweenArabicWords() {
        val result = ArabicStyleLint.lint("اللاعب جاهز, الفريق مستعد")

        assertEquals("اللاعب جاهز، الفريق مستعد", result.text)
        assertTrue(result.findings.any { it.code == "B1_arabic_punctuation" })
    }

    @Test
    fun replacesQuestionMarkAndSemicolon() {
        assertEquals("هل تريد الخروج؟", ArabicStyleLint.lint("هل تريد الخروج?").text)
        assertEquals("جاهز؛ ابدأ", ArabicStyleLint.lint("جاهز; ابدأ").text)
    }

    @Test
    fun leavesAsciiCommaAloneBetweenDigits() {
        val result = ArabicStyleLint.lint("المجموع 10,000 نقطة")

        assertEquals("المجموع 10,000 نقطة", result.text)
        assertFalse(result.findings.any { it.code == "B1_arabic_punctuation" })
    }

    @Test
    fun treatsACommaAfterAPlaceholderAsProse() {
        // The comma follows a token but sits between Arabic words, so it is a prose comma.
        assertEquals("الاسم: %1\$s، الرصيد: %2\$d", ArabicStyleLint.lint("الاسم: %1\$s, الرصيد: %2\$d").text)
    }

    @Test
    fun leavesACommaBetweenTwoPlaceholdersAlone() {
        val result = ArabicStyleLint.lint("%1\$s,%2\$d")

        assertEquals("%1\$s,%2\$d", result.text)
    }

    @Test
    fun removesSpaceBeforePercent() {
        assertEquals("الخصم 50%", ArabicStyleLint.lint("الخصم 50 %").text)
    }

    @Test
    fun removesSoftHyphens() {
        val result = ArabicStyleLint.lint("اللاع\u00ADب")

        assertEquals("اللاعب", result.text)
        assertTrue(result.findings.any { it.code == "B5_soft_hyphen_removed" })
    }

    @Test
    fun reportsButKeepsHyphenBetweenArabicWords() {
        val result = ArabicStyleLint.lint("بيروت-دمشق")

        assertEquals("بيروت-دمشق", result.text)
        assertTrue(result.findings.any { it.code == "B5_hyphen_inside_word" })
    }

    @Test
    fun reportsMixedDigitFamilies() {
        assertTrue(codes("المستوى 3 من ٥").contains("B2_mixed_digits"))
        assertFalse(codes("المستوى 3 من 5").contains("B2_mixed_digits"))
    }

    @Test
    fun convertsDigitsWhenAPolicyIsChosen() {
        assertEquals("المستوى 3", ArabicStyleLint.lint("المستوى ٣", ArabicStyleLint.NumeralPolicy.WESTERN).text)
        assertEquals("المستوى ٣", ArabicStyleLint.lint("المستوى 3", ArabicStyleLint.NumeralPolicy.ARABIC_INDIC).text)
    }

    @Test
    fun reportsTatweelPadding() {
        assertTrue(codes("مـرحـبـا").contains("B4_kashida_padding"))
        assertFalse(codes("مرحبا").contains("B4_kashida_padding"))
    }

    @Test
    fun reportsDialectRegisterButNotAsASubstring() {
        assertTrue(codes("مش جاهز").contains("B8_dialect_register"))
        assertFalse(codes("الموقع مشمول بالدعم").contains("B8_dialect_register"))
    }

    @Test
    fun trimsTrailingWhitespace() {
        assertEquals("جاهز", ArabicStyleLint.lint("جاهز   ").text)
    }

    @Test
    fun leavesCleanMsaTextAlone() {
        val clean = "اللاعب جاهز، ابدأ اللعبة الآن."
        val result = ArabicStyleLint.lint(clean)

        assertEquals(clean, result.text)
        assertTrue(result.findings.isEmpty())
    }
}
