package com.omega.arabify

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test

class LatinWordGuardTest {

    @Test
    fun aMangledProperNounFails() {
        val violation = LatinWordGuard.compare(
            "block.plastanium-wall.name",
            "Plastanium Wall",
            "جدار PlastaNium"
        )
        assertNotNull(violation)
        assertEquals(listOf("PlastaNium"), violation!!.words)
    }

    @Test
    fun aPreservedNamePasses() {
        assertNull(LatinWordGuard.compare("mods.initfailed", "Mindustry failed to start", "فشل تشغيل Mindustry"))
    }

    @Test
    fun englishLeftInPlacePasses() {
        assertNull(LatinWordGuard.compare("block.ice-wall.name", "Ice Wall", "جدار ICE"))
    }

    @Test
    fun anInventedWordFails() {
        val violation = LatinWordGuard.compare("k", "Take a screenshot", "خد Screenshots")
        assertNotNull(violation)
        assertEquals(listOf("Screenshots"), violation!!.words)
    }

    @Test
    fun aTruncatedWordFails() {
        val violation = LatinWordGuard.compare("gz.mine.mobile", "copper ore", "خام ore pper")
        assertNotNull(violation)
        assertEquals(listOf("pper"), violation!!.words)
    }

    @Test
    fun everyOffendingKeyIsReported() {
        val violations = LatinWordGuard.check(
            listOf(
                Triple("ok", "Serpulo", "سيربول"),
                Triple("bad1", "Refabricators", "Refababatorcators"),
                Triple("bad2", "SENSOR", "SONESOR"),
            )
        )
        assertEquals(listOf("bad1", "bad2"), violations.map { it.key })
    }

    @Test
    fun aCaseOnlyDifferenceIsRepairedNotFailed() {
        assertEquals("جدار addon", LatinWordGuard.repair("addon wall", "جدار Addon"))
        assertEquals("صفحة itch.io", LatinWordGuard.repair("itch.io page", "صفحة ITCH.IO"))
        assertNull(LatinWordGuard.compare("k", "addon wall", LatinWordGuard.repair("addon wall", "جدار Addon")))
    }

    @Test
    fun aRealLetterChangeIsNotRepaired() {
        assertEquals("جدار PlastaNium", LatinWordGuard.repair("Plastanium Wall", "جدار PlastaNium"))
        assertNotNull(LatinWordGuard.compare("k", "Plastanium Wall", LatinWordGuard.repair("Plastanium Wall", "جدار PlastaNium")))
    }

    @Test
    fun anEscapeIsNotALatinWord() {
        assertNull(LatinWordGuard.compare("k", "Mine ore", "استخرج الخام\\nثم تابع"))
    }

    @Test
    fun anIconTokenNameIsRepairedToo() {
        assertEquals("افتح :menu: ثم :map:", LatinWordGuard.repair("Open the :menu: then :map:", "افتح :Menu: ثم :Map:"))
        assertNull(LatinWordGuard.compare("k", "Open the :menu:", LatinWordGuard.repair("Open the :menu:", "افتح :Menu:")))
    }

    @Test
    fun theRepairFollowsTheSourceCaseNotTheLowercase() {
        // The source spelling is the truth: if it capitalises, the repair keeps
        // the capital. Only the engine's own drift is corrected.
        assertEquals("افتح :Menu: هنا", LatinWordGuard.repair("Open the :Menu: here", "افتح :menu: هنا"))
        assertEquals("شغّل Mindustry", LatinWordGuard.repair("Run Mindustry", "شغّل mindustry"))
        assertEquals("اقرأ EULA", LatinWordGuard.repair("Read the EULA", "اقرأ eula"))
    }
}
