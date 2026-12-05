package com.omega.arabify

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class ArabicUiGlossaryTest {
    @Test
    fun onlyEntriesAVerifiedRunAttestsAreServed() {
        // Real-translation CI on the Mindustry menu produced Quit=>استقال, Credits=>الاعتمادات, Mods=>تعديل and a noun
        // for Play; those overrides were verified against that menu (agent-progress section 59). Options was
        // pixel-verified on the Unciv menu (coverage matrix).
        assertEquals("العب", ArabicUiGlossary.translateExact("Play"))
        assertEquals("خروج", ArabicUiGlossary.translateExact("Quit"))
        assertEquals("فريق العمل", ArabicUiGlossary.translateExact("Credits"))
        assertEquals("إضافات", ArabicUiGlossary.translateExact("Mods"))
        assertEquals("انضم للعبة", ArabicUiGlossary.translateExact("Join Game"))
        assertEquals("خيارات", ArabicUiGlossary.translateExact("Options"))
        assertEquals("خيارات", ArabicUiGlossary.translateExact("  OPTIONS  "))
        // The real Minesweeper create_mode run exposed the model's "خلق" as a bad UI noun.
        assertEquals("إنشاء", ArabicUiGlossary.translateExact("Create"))
    }

    @Test
    fun unattestedEntriesAreCandidatesAndDoNotOverrideTranslation() {
        // Same Arabic, different English label: "Exit" was never attested on its own, so it stays a candidate.
        assertNull(ArabicUiGlossary.translateExact("Exit"))
        assertNull(ArabicUiGlossary.translateExact("New Game"))
        assertNull(ArabicUiGlossary.translateExact("Cancel"))
        assertNull(ArabicUiGlossary.translateExact("Easy"))
        assertNull(ArabicUiGlossary.translateExact("NG"))
        assertNull(ArabicUiGlossary.translateExact("About"))

        assertTrue(ArabicUiGlossary.candidateTerms.containsKey("cancel"))
        assertTrue(ArabicUiGlossary.candidateTerms.containsKey("exit"))
        assertEquals(
            ArabicUiGlossary.entries,
            ArabicUiGlossary.reviewedTerms.size + ArabicUiGlossary.candidateTerms.size,
        )
    }

    @Test
    fun compositionUsesReviewedTermsOnly() {
        assertTrue(ArabicUiGlossary.terms.keys.all { it in ArabicUiGlossary.reviewedTerms.keys })
        assertTrue(ArabicUiGlossary.reviewedTerms.isNotEmpty())
    }

    @Test
    fun longerSentencesAreNotReplacedBySubstringMatches() {
        assertNull(ArabicUiGlossary.translateExact("Create a new profile"))
        assertNull(ArabicUiGlossary.translateExact("Continue playing where you left off"))
    }
}
