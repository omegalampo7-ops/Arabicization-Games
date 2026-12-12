package com.omega.arabify

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.abs

class SingleLineWrapperTest {

    // About 78 width units: the kind of tutorial sentence that ran off the
    // screen in the Mindustry Arabic build.
    private val longArabic =
        "اقترب من خام النحاس على الأرض ودوس عليه بإيدك عشان تبدأ التعدين وتجمع الموارد من الحقول القريبة."

    @Test
    fun shortValueIsLeftAlone() {
        assertEquals("معلومات", SingleLineWrapper.wrap("معلومات"))
    }

    @Test
    fun longArabicValueBreaksIntoTwoLines() {
        val out = SingleLineWrapper.wrap(longArabic)
        val lines = out.split("\\n")
        assertEquals(2, lines.size)
        assertTrue(lines[0].isNotBlank())
        assertTrue(lines[1].isNotBlank())
    }

    @Test
    fun linesAreBalanced() {
        val lines = SingleLineWrapper.wrap(longArabic).split("\\n")
        val a = TextFitEstimator.widthUnits(lines[0])
        val b = TextFitEstimator.widthUnits(lines[1])
        assertTrue("lines differ too much: $a vs $b", abs(a - b) <= maxOf(a, b) * 0.35)
    }

    @Test
    fun existingBreakIsKept() {
        val value = "سطر أول.\\nسطر تاني طويل جدًا عشان نتأكد إن مفيش كسر تاني."
        assertEquals(value, SingleLineWrapper.wrap(value))
    }

    @Test
    fun neverSplitsInsideMarkup() {
        val value = "[accent]احصل على خام النحاس من الأرض القريبة ودوس عليه عشان تبدأ التعدين[]"
        val lines = SingleLineWrapper.wrap(value).split("\\n")
        for (line in lines) {
            assertEquals("unbalanced tag: $line", line.count { it == '[' }, line.count { it == ']' })
        }
    }

    @Test
    fun latinTextFollowsTheSameRule() {
        // Same rule for any script: the budget is a width, not an Arabic-only path.
        val value = "Move near the copper ore on the ground and tap it to begin mining right away."
        assertTrue(SingleLineWrapper.wrap(value, budgetUnits = 40.0).contains("\\n"))
        assertEquals(value, SingleLineWrapper.wrap(value, budgetUnits = 200.0))
    }

    @Test
    fun shapingKeepsPlaceholdersWhole() {
        val value = "احصل على {0} من {1} وحافظ على المخزون في النواة عشان تكمّل المهمة دي."
        val out = SingleLineWrapper.wrapAndShape(value)
        assertTrue(out.contains("{0}"))
        assertTrue(out.contains("{1}"))
        assertFalse(out.contains("}0{"))
    }

    @Test
    fun wrappingNeverChangesATextCharacter() {
        // The rule may add a line break and nothing else: same characters, same
        // order, including icon tokens like :ore-copper: that the engine turns
        // into sprites.
        val samples = listOf(
            "اقترب من خام النحاس على الأرض ودوس عليه بإيدك عشان تبدأ التعدين وتجمع الموارد من الحقول القريبة.",
            "Move near the :ore-copper: [accent]copper ore[] on the ground and tap it to begin mining.",
            "Additional :core-shard: [accent]Cores[] may be constructed on the :basalt: ground nearby.",
            "احصل على :core-shard: من :ore-copper: في :basalt: القريب من النواة قبل الموجة الجاية.",
        )
        for (sample in samples) {
            val wrapped = SingleLineWrapper.wrap(sample)
            assertEquals(sample, wrapped.replace(SingleLineWrapper.NEWLINE_ESCAPE, ""))
        }
    }
}
