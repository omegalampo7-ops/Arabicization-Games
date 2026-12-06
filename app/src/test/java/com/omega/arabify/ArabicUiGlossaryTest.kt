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
    fun theCompactModeBadgesAreAttested() {
        // The instrumented Minesweeper run reads no_guess_short out of the translated APK, and it stayed "NG" while
        // every other string on the screen was Arabic. Both badges are the game's own abbreviations of
        // "No guess mode" and "No flag mode" (values/strings.xml:87-88, 111-112 at 115ee86a).
        assertEquals("دون تخمين", ArabicUiGlossary.translateExact("NG"))
        assertEquals("دون أعلام", ArabicUiGlossary.translateExact("NF"))
    }

    @Test
    fun theDifficultyLabelsAreAttested() {
        // The three standard Arabic difficulty words. The instrumented run reads them out of the translated ar
        // resource block; leaving them to the engine made "Hard" land on something other than صعب.
        assertEquals("سهل", ArabicUiGlossary.translateExact("Easy"))
        assertEquals("متوسط", ArabicUiGlossary.translateExact("Medium"))
        assertEquals("صعب", ArabicUiGlossary.translateExact("Hard"))
    }

    @Test
    fun unattestedEntriesAreCandidatesAndDoNotOverrideTranslation() {
        // Same Arabic, different English label: "Exit" was never attested on its own, so it stays a candidate.
        assertNull(ArabicUiGlossary.translateExact("Exit"))
        assertNull(ArabicUiGlossary.translateExact("New Game"))
        assertNull(ArabicUiGlossary.translateExact("Cancel"))
        // The difficulty labels are attested now (see reviewedKeys), so the example moved on again.
        assertNull(ArabicUiGlossary.translateExact("Beginner"))
        // "NG"/"NF" used to be the unattested example here. They were attested on 2026-12-06 (see the
        // reviewedKeys comment in AndroidResourceLocalizer), so the example moved to another candidate.
        assertNull(ArabicUiGlossary.translateExact("Settings"))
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
