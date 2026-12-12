package com.omega.arabify

/**
 * Compares the tokens of a source string with the tokens of its translation,
 * key by key, and fails the build when one went missing or changed.
 *
 * The regex in [TokenCatalog] stops the patterns we know about. This guard is
 * the safety net for the ones nobody has listed yet, and for any future
 * regression: a token that survives translation but is eaten by a later step
 * still shows up here, because the comparison happens on the final value.
 */
internal object TokenParityGuard {

    data class Violation(
        val key: String,
        val missing: List<String>,
        val added: List<String>,
        val splitAcrossLines: List<String> = emptyList(),
    )

    /**
     * Tokens a translation may legitimately add: the line break the wrapper
     * inserts, and a closing tag for a tag the source left open. Anything else
     * that appears from nowhere is a change to the game's markup.
     */
    private val allowedAdditions = setOf("\\n", "[]")

    fun compare(key: String, source: String, translated: String): Violation? {
        val sourceCounts = TokenCatalog.counts(source)
        val translatedCounts = TokenCatalog.counts(translated)
        val missing = sourceCounts.flatMap { (token, count) ->
            List((count - (translatedCounts[token] ?: 0)).coerceAtLeast(0)) { token }
        }
        val added = translatedCounts
            .filterKeys { it !in allowedAdditions }
            .flatMap { (token, count) ->
                List((count - (sourceCounts[token] ?: 0)).coerceAtLeast(0)) { token }
            }
        val split = TokenCatalog.tokens(source).filter { token ->
            !translated.contains(token) && translated.replace("\\n", "").contains(token)
        }
        if (missing.isEmpty() && added.isEmpty() && split.isEmpty()) return null
        return Violation(key, missing, added, split.distinct())
    }

    fun check(entries: List<Triple<String, String, String>>): List<Violation> =
        entries.mapNotNull { (key, source, translated) -> compare(key, source, translated) }

    fun describe(violations: List<Violation>): String = buildString {
        append("${violations.size} مفتاح فقدت أو غيّرت توكنز بعد الترجمة. البناء بيتوقف: ")
        append("ده تغيير في نص اللعبة، مش تعريب.")
        violations.take(12).forEach { violation ->
            append("\n  ").append(violation.key).append(": ")
            if (violation.missing.isNotEmpty()) append("ناقص ").append(violation.missing.joinToString(" "))
            if (violation.added.isNotEmpty()) append(" زايد ").append(violation.added.joinToString(" "))
            if (violation.splitAcrossLines.isNotEmpty()) {
                append(" مقطوع على سطرين ").append(violation.splitAcrossLines.joinToString(" "))
            }
        }
        if (violations.size > 12) append("\n  ... و${violations.size - 12} غيرهم")
    }
}
