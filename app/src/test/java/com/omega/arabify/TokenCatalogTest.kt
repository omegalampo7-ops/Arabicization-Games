package com.omega.arabify

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class TokenCatalogTest {

    @Test
    fun everyDocumentedPatternIsRecognised() {
        val samples = mapOf(
            "printf" to "Mine %d ore and %1\$s it",
            "printf-literal" to "100%% sure",
            "dollar-brace" to "Score \${score} here",
            "dollar-name" to "Value \$score here",
            "brace" to "Obtain {0} of {itemName}",
            "angle-tag" to "A <color=#ff0000>red</color> line",
            "bracket-tag" to "[accent]Cores[] here",
            "icon-token" to "Move near the :ore-copper: ore",
            "escape" to "First line\\nsecond line",
        )
        for ((name, sample) in samples) {
            assertTrue("pattern $name does not match its own example: $sample",
                TokenCatalog.patterns.first { it.name == name }.let { Regex(it.regex).containsMatchIn(sample) })
        }
    }

    @Test
    fun iconTokenIsAWholeToken() {
        assertEquals(listOf(":ore-copper:"), TokenCatalog.tokens("احصل على :ore-copper: من الأرض"))
    }

    @Test
    fun guardPassesWhenTokensSurvive() {
        assertNull(TokenParityGuard.compare("k", "Obtain {0} :ore-copper:", "احصل على {0} :ore-copper:"))
    }

    @Test
    fun guardFailsWhenATokenIsLost() {
        val violation = TokenParityGuard.compare("k", "Obtain :ore-copper: ore", "احصل على خام النحاس")
        assertNotNull(violation)
        assertEquals(listOf(":ore-copper:"), violation!!.missing)
    }

    @Test
    fun guardFailsWhenATokenIsRewritten() {
        val violation = TokenParityGuard.compare("k", "Move near the :ore-copper: ore", "اقترب من ore pper")
        assertNotNull(violation)
        assertEquals(listOf(":ore-copper:"), violation!!.missing)
    }

    @Test
    fun guardAllowsTheLineBreakWeInsertAndClosingTags() {
        assertNull(TokenParityGuard.compare("k", "Obtain {0} ore", "احصل على {0}\\nخام النحاس[]"))
    }

    @Test
    fun guardReportsEveryOffendingKey() {
        val violations = TokenParityGuard.check(
            listOf(
                Triple("ok", "Mine {0}", "استخرج {0}"),
                Triple("lost", "Mine :ore-copper:", "استخرج الخام"),
                Triple("added", "Mine ore", "استخرج :hammer: الخام"),
            )
        )
        assertEquals(listOf("lost", "added"), violations.map { it.key })
    }
}
