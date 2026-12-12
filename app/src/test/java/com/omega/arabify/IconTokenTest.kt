package com.omega.arabify

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Icon tokens (":ore-copper:", ":core-shard:") are engine markup: the game
 * replaces them with a sprite. Anything that touches the string — the MT
 * engine, the shaper, the line wrapper — must hand them on byte-identical, or
 * the sprite disappears from the screen and nobody notices until a player
 * reports a sentence with a missing item icon.
 */
class IconTokenTest {

    @Test
    fun protectorHandsIconTokensToTheTranslatorAsOpaqueMarkers() {
        val protected = PlaceholderProtector.protect("Move near the :ore-copper: ore and tap it")
        assertTrue(protected.tokens.contains(":ore-copper:"))
        assertEquals(
            "Move near the :ore-copper: ore and tap it",
            PlaceholderProtector.restore(protected.text, protected)
        )
    }

    @Test
    fun shaperNeverReversesAnIconToken() {
        val out = ArabicShaper.toVisual("احصل على :core-shard: من الأرض القريبة")
        assertTrue(out.contains(":core-shard:"))
    }

    @Test
    fun wrapAndShapeKeepsEveryIconToken() {
        val value = "احصل على :core-shard: و :ore-copper: من الأرض القريبة قبل الموجة الجاية جدًا."
        val out = SingleLineWrapper.wrapAndShape(value)
        assertTrue(out.contains(":core-shard:"))
        assertTrue(out.contains(":ore-copper:"))
    }
}
