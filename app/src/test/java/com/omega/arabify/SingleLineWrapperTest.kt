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
        val value = "Move near the copper ore on the ground and tap it to begin mining right away."
        assertTrue(SingleLineWrapper.wrap(value).contains("\\n"))
    }

    @Test
    fun shapingKeepsPlaceholdersWhole() {
        val value = "احصل على {0} من {1} وحافظ على المخزون في النواة عشان تكمّل المهمة دي."
        val out = SingleLineWrapper.wrapAndShape(value)
        assertTrue(out.contains("{0}"))
        assertTrue(out.contains("{1}"))
        assertFalse(out.contains("}0{"))
    }
}
