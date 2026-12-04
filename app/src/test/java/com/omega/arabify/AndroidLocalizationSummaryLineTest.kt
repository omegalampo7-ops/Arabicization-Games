package com.omega.arabify

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

class AndroidLocalizationSummaryLineTest {
    private fun report(translated: Int, discovered: Int, existingArabic: Int, skipped: Int) =
        AndroidLocalizationReport("com.example.game", discovered, translated, existingArabic, skipped, File("x.apk"))

    @Test
    fun namesTheSkippedRemainderInsteadOfOnlyTheTotal() {
        val line = report(translated = 200, discovered = 322, existingArabic = 0, skipped = 122).summaryLine()
        assertTrue(line, line.contains("200 نصًا من 322"))
        assertTrue(line, line.contains("122 بقيت بلغتها الأصلية"))
    }

    @Test
    fun separatesAlreadyArabicFromUntranslated() {
        val line = report(translated = 200, discovered = 322, existingArabic = 20, skipped = 102).summaryLine()
        assertTrue(line, line.contains("20 عربي أصلًا"))
        assertTrue(line, line.contains("102 بقيت بلغتها الأصلية"))
    }

    @Test
    fun fullRunKeepsTheShortForm() {
        assertEquals(
            "اكتمل إنشاء الموارد العربية: 322 نصًا من 322",
            report(translated = 322, discovered = 322, existingArabic = 0, skipped = 0).summaryLine(),
        )
    }
}
