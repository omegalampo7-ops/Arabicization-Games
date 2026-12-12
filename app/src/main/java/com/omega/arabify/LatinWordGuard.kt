package com.omega.arabify

/**
 * One rule for the Latin words that end up inside an Arabic string: every one
 * of them must appear, character for character, in the English source.
 *
 * The engine mangles proper nouns it does not know — Plastanium comes back as
 * "PlastaNium", Refabricators as "Refababatorcators", SENSOR as "SONESOR" — and
 * a reader sees a game term that no longer exists. A term base stops the ones
 * we listed; this guard catches the rest, and any new one, because it needs no
 * list at all: it compares the two strings.
 *
 * English left untranslated ("ICE wall") passes here on purpose. That is a
 * translation gap, not corruption, and it is handled by the term base.
 */
internal object LatinWordGuard {

    private val latinWord = Regex("[A-Za-z][A-Za-z0-9'’_-]*")

    data class Violation(val key: String, val words: List<String>)

    /**
     * Puts a Latin word back to the source's exact spelling when the only
     * difference is letter case ("Addon" -> "addon", "ITCH.IO" -> "itch.io").
     * Case alone is not corruption, and a build should not stop on it; a word
     * that differs by any other letter is left for [compare] to reject.
     */
    fun repair(source: String, translated: String): String {
        // The source keeps its tokens here on purpose: an icon token like
        // ":menu:" is Latin too, and the engine capitalises it (":Menu:"), so
        // its name has to be in the map for the repair to find it.
        val byLower = latinWord.findAll(source).map { it.value }.groupBy { it.lowercase() }
        return latinWord.replace(translated) { match ->
            val word = match.value
            val candidates = byLower[word.lowercase()] ?: return@replace word
            when {
                word in candidates -> word
                else -> candidates.first()
            }
        }
    }

    fun compare(key: String, source: String, translated: String): Violation? {
        // Tokens first: an escape like \n would otherwise be read as the Latin
        // word "n" and every value that gained a line break would fail.
        val sourceText = TokenCatalog.regex.replace(source, " ")
        val translatedText = TokenCatalog.regex.replace(translated, " ")
        val allowed = latinWord.findAll(sourceText).map { it.value }.toSet()
        val bad = latinWord.findAll(translatedText)
            .map { it.value }
            .filter { it !in allowed }
            .distinct()
            .toList()
        return if (bad.isEmpty()) null else Violation(key, bad)
    }

    fun check(entries: List<Triple<String, String, String>>): List<Violation> =
        entries.mapNotNull { (key, source, translated) -> compare(key, source, translated) }

    fun describe(violations: List<Violation>): String = buildString {
        append("${violations.size} مفتاح فيه كلمة لاتينية مش موجودة في النص الإنجليزي الأصلي. ")
        append("ده اسم اتشوّه في الترجمة، مش تعريب.")
        violations.take(12).forEach { violation ->
            append("\n  ").append(violation.key).append(": ").append(violation.words.joinToString(" "))
        }
        if (violations.size > 12) append("\n  ... و${violations.size - 12} غيرهم")
    }
}
