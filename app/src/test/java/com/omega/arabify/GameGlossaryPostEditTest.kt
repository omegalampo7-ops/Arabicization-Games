package com.omega.arabify

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The post-edit repair is the last line of defence for a term whose marker the engine destroyed:
 * the sentence is re-translated without protection, then the engine's own Arabic for the term is
 * swapped for the glossary Arabic. On 2026-12-07 the shipped build still read "هذا الدش" for
 * "This mod is incompatible...", and the first explanation (the repair searches for the bare word
 * while the text carries the definite article) was wrong: the repair already allows an optional
 * "ال". These tests pin what the function itself does, so the next investigation starts from a
 * known state instead of a guess.
 */
class GameGlossaryPostEditTest {

    private val mod = GlossaryTerm("mod", "إضافة", "الإضافة", surrogate = "addon")
    private val glossary = GameGlossary(
        name = "test",
        nativeReviewed = true,
        terms = listOf(mod),
        verbs = emptyMap(),
    )

    private fun engineForm(): (GlossaryTerm) -> String? = { "الدش" }

    @Test
    fun `engine form carrying the definite article is replaced`() {
        val (out, done) = glossary.postEdit(
            "هذا الدش غير متوافق مع أحدث إصدار من اللعبة.",
            listOf(mod to true),
            engineForm(),
        )
        assertEquals("one occurrence repaired", 1, done)
        assertTrue("the glossary Arabic is in the sentence: $out", out.contains("الإضافة"))
        assertFalse("the engine word is gone: $out", out.contains("الدش"))
    }

    @Test
    fun `engine form without the article is replaced too`() {
        val (out, done) = glossary.postEdit(
            "قبل نشر دش في الورشة.",
            listOf(mod to false),
            engineForm(),
        )
        assertEquals("one occurrence repaired", 1, done)
        assertTrue("the glossary Arabic is in the sentence: $out", out.contains("إضافة"))
        assertFalse("the engine word is gone: $out", out.contains("دش"))
    }

    @Test
    fun `a sentence that already carries the glossary form counts as done and is left alone`() {
        val (out, done) = glossary.postEdit(
            "هذه الإضافة غير متوافقة.",
            listOf(mod to true),
            engineForm(),
        )
        assertEquals("already correct", 1, done)
        assertEquals("nothing rewritten", "هذه الإضافة غير متوافقة.", out)
    }
}
