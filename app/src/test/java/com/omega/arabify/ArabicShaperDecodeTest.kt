package com.omega.arabify

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * decode() is the inverse of toVisual(). Every report and review reads a bundle
 * through it: reversing the whole line instead reorders the markup and makes
 * Latin look mirrored, which is how a correct string gets reported as broken.
 */
class ArabicShaperDecodeTest {

    @Test
    fun roundTripWithATagAnIconLatinAndArabic() {
        val logical = "انتقل إلى :ore-copper: على الأرض ودوس عليه [accent]عشان تبدأ التعدين[]."
        assertEquals(logical, ArabicShaper.decode(ArabicShaper.toVisual(logical)))
    }

    @Test
    fun roundTripWithPlaceholdersAndALineBreak() {
        val logical = "احصل على {0} من :ore-copper:\\nالحصول على {1} من {itemName}"
        assertEquals(logical, ArabicShaper.decode(ArabicShaper.toVisual(logical)))
    }

    @Test
    fun roundTripKeepsLatinWordsInOrder() {
        val logical = "شغّل Mindustry من جديد ثم اختر Custom Game"
        assertEquals(logical, ArabicShaper.decode(ArabicShaper.toVisual(logical)))
    }

    @Test
    fun decodeOfAVisualStringReadsLikeArabic() {
        val visual = ArabicShaper.toVisual("مرحبا بك في اللعبة")
        assertEquals("مرحبا بك في اللعبة", ArabicShaper.decode(visual))
    }
}
