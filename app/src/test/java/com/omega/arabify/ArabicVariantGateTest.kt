package com.omega.arabify

import kotlinx.coroutines.runBlocking
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * Every case goes through `AssetTextTransformer.transform`, the entry point the asset localizers use, so the
 * assertion is about the pipeline's report and not about the gate's own return value.
 */
class ArabicVariantGateTest {

    private fun run(source: String, variants: Boolean = false): AssetTextTransformer.Result = runBlocking {
        AssetTextTransformer.transform(
            "assets/bundles/bundle.properties",
            source,
            Int.MAX_VALUE,
            null,
            variants,
        ) { "عربي" }
    }

    @Test
    fun aLineThatNeedsNoOtherFormIsNotFlagged() {
        val result = run("menu.quit = Quit the game\n")

        assertEquals(0, result.flagReasons.keys.count { it.startsWith("plural_") || it == "gender_unresolved" })
        assertNull(result.flagReasons["plural_categories_uncovered"])
        assertNull(result.flagReasons["gender_unresolved"])
    }

    @Test
    fun aNumericLineIsFlaggedBecauseOneFormCannotCoverTheCategories() {
        val result = run("shop.coins = You have {n} coins\n")

        assertEquals(1, result.flagReasons["plural_categories_uncovered"])
        // The same line also addresses the player, so it is flagged for both reasons.
        assertEquals(1, result.flagReasons["gender_unresolved"])
    }

    @Test
    fun aSecondPersonLineIsFlaggedBecauseTheAddresseeGenderIsUnknown() {
        val result = run("party.ready = Your party is ready\n")

        assertEquals(1, result.flagReasons["gender_unresolved"])
        assertNull(result.flagReasons["plural_categories_uncovered"])
    }

    @Test
    fun aLineWhoseGameSuppliesTheFormsIsNotFlagged() {
        val result = run("shop.coins = You have {n} coins\n", variants = true)

        assertNull(result.flagReasons["plural_categories_uncovered"])
        assertNull(result.flagReasons["gender_unresolved"])
    }

    @Test
    fun aShortStringWithNoContextInItsKeyIsFlaggedForContextualReview() {
        val result = run("ready = Ready\n")

        println("CONTEXT-FLAGS ${result.flagReasons}")
        File("build/licence-lines.txt").appendText("CONTEXT-FLAGS ${result.flagReasons}\n", Charsets.UTF_8)
        assertEquals(1, result.flagReasons["ambiguous_short_string"])
    }

    @Test
    fun aShortStringWhoseKeyCarriesContextIsNotFlagged() {
        val result = run("menu.button.ready = Ready\n")

        assertNull(result.flagReasons["ambiguous_short_string"])
        assertNull(result.flagReasons["context_unknown"])
    }

    @Test
    fun aLongSentenceIsNotFlaggedForContext() {
        val result = run("intro = The gate is closed and the old key is lost\n")

        assertNull(result.flagReasons["ambiguous_short_string"])
        assertNull(result.flagReasons["context_unknown"])
    }
}
