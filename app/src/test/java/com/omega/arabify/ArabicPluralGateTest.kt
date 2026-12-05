package com.omega.arabify

import com.omega.arabify.ArabicPluralRules.Category
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ArabicPluralGateTest {
    private fun forms(
        zero: String = "لا توجد عملات",
        one: String = "عملة واحدة",
        two: String = "عملتان",
        few: String = "عملات",
        many: String = "عملة",
        other: String = "عملة",
    ) = mapOf(
        Category.ZERO to zero,
        Category.ONE to one,
        Category.TWO to two,
        Category.FEW to few,
        Category.MANY to many,
        Category.OTHER to other,
    )

    @Test
    fun `a complete set with real morphology passes`() {
        assertTrue(ArabicPluralGate.findings(forms()).isEmpty())
        assertFalse(ArabicPluralGate.needsMorphology(forms()))
    }

    @Test
    fun `a blank category is rejected and named`() {
        val findings = ArabicPluralGate.findings(forms(two = " "))

        assertEquals(listOf("plural_incomplete"), findings.map { it.check })
        assertEquals(ArabicIntegrityGate.Severity.REJECT, findings.single().severity)
        assertEquals("two", findings.single().detail)
    }

    @Test
    fun `a zero form copied from the plural is flagged`() {
        val findings = ArabicPluralGate.findings(forms(zero = "عملات"))

        assertEquals(listOf("plural_zero_copies_few"), findings.map { it.check })
        assertEquals(ArabicIntegrityGate.Severity.FLAG, findings.single().severity)
        assertTrue(ArabicPluralGate.needsMorphology(forms(zero = "عملات")))
    }

    @Test
    fun `a dual copied from the plural is flagged separately`() {
        val findings = ArabicPluralGate.findings(forms(two = "عملات"))

        assertEquals(listOf("plural_two_copies_few"), findings.map { it.check })
    }

    @Test
    fun `both copies are reported when both are wrong`() {
        val findings = ArabicPluralGate.findings(forms(zero = "عملات", two = "عملات"))

        assertEquals(listOf("plural_zero_copies_few", "plural_two_copies_few"), findings.map { it.check })
    }

    @Test
    fun `many may match few without a finding because both take the plural`() {
        assertTrue(ArabicPluralGate.findings(forms(many = "عملات")).isEmpty())
    }

    @Test
    fun aCatalogueMissingACategoryIsRejected() {
        assertEquals(listOf("two", "few"), ArabicPluralGate.missingQuantities(listOf("zero", "one", "many", "other")))
        assertTrue(ArabicPluralGate.missingQuantities(ArabicPluralGate.REQUIRED_QUANTITIES).isEmpty())
    }
}
