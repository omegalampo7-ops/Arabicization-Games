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
        // What is still a candidate after the 2026-12-06 pass, and why: two legitimate renderings for "more info"
        // (مزيد من المعلومات / معلومات إضافية), two accepted spellings for the game's own name, and وضع/نمط for
        // "mode" inside the two mode-editing labels.
        assertNull(ArabicUiGlossary.translateExact("More info"))
        assertNull(ArabicUiGlossary.translateExact("More information"))
        assertNull(ArabicUiGlossary.translateExact("Minesweeper"))
        assertNull(ArabicUiGlossary.translateExact("Add mode"))
        assertNull(ArabicUiGlossary.translateExact("Edit mode"))

        assertTrue(ArabicUiGlossary.candidateTerms.containsKey("minesweeper"))
        assertTrue(ArabicUiGlossary.candidateTerms.containsKey("add mode"))
        assertEquals(
            ArabicUiGlossary.entries,
            ArabicUiGlossary.reviewedTerms.size + ArabicUiGlossary.candidateTerms.size,
        )
    }

    @Test
    fun theStandardControlLabelsAnswer() {
        // Words where the standard Arabic form is the one a player expects and there is no tone to argue about.
        assertEquals("خروج", ArabicUiGlossary.translateExact("Exit"))
        assertEquals("حول", ArabicUiGlossary.translateExact("About"))
        assertEquals("استئناف", ArabicUiGlossary.translateExact("Resume"))
        assertEquals("إيقاف مؤقت", ArabicUiGlossary.translateExact("Pause"))
        assertEquals("لعبة جديدة", ArabicUiGlossary.translateExact("New Game"))
        assertEquals("الإعدادات", ArabicUiGlossary.translateExact("Settings"))
        assertEquals("متابعة", ArabicUiGlossary.translateExact("Continue"))
        assertEquals("رجوع", ArabicUiGlossary.translateExact("Back"))
        assertEquals("حفظ", ArabicUiGlossary.translateExact("Save"))
        assertEquals("إضافة", ArabicUiGlossary.translateExact("Add"))
        assertEquals("تعديل", ArabicUiGlossary.translateExact("Edit"))
        assertEquals("حذف", ArabicUiGlossary.translateExact("Delete"))
        assertEquals("إلغاء", ArabicUiGlossary.translateExact("Cancel"))
        assertEquals("إغلاق", ArabicUiGlossary.translateExact("Close"))
        assertEquals("فتح", ArabicUiGlossary.translateExact("Open"))
        assertEquals("تطبيق", ArabicUiGlossary.translateExact("Apply"))
        assertEquals("الوضع", ArabicUiGlossary.translateExact("Mode"))
        assertEquals("الاسم", ArabicUiGlossary.translateExact("Name"))
        assertEquals("العرض", ArabicUiGlossary.translateExact("Width"))
        assertEquals("الارتفاع", ArabicUiGlossary.translateExact("Height"))
        assertEquals("الألغام", ArabicUiGlossary.translateExact("Mines"))
        assertEquals("مبتدئ", ArabicUiGlossary.translateExact("Beginner"))
        assertEquals("خبير", ArabicUiGlossary.translateExact("Expert"))
        assertEquals("وضع دون تخمين", ArabicUiGlossary.translateExact("No guess mode"))
        assertEquals("وضع دون أعلام", ArabicUiGlossary.translateExact("No flag mode"))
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
