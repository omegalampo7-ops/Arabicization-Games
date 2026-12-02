package com.omega.arabify

/**
 * Translates English prose string constants inside Godot 3 GDSC v13 scripts.
 * Rules are structural: a constant is touched only when every token use is a value
 * (never a dictionary key followed by a colon), and the text itself is multi-word
 * English prose that is not a path, identifier or already-Arabic. Godot 3 has no text
 * shaping, so the result goes through [shape] (visual-order presentation forms).
 */
internal object GdscLocalizer {
    data class Result(val bytes: ByteArray, val translated: Int, val skipped: Int)

    private fun looksLikeProse(text: String): Boolean {
        val t = text.trim()
        if (t.length < 4 || !t.any { it.isWhitespace() }) return false
        if (t.contains("res://") || t.contains("user://") || t.contains("://")) return false
        if (t.matches(Regex("[A-Za-z0-9_./:#-]+"))) return false
        return SourceLanguageGuard.isSafeToTranslate(t)
    }

    suspend fun localize(
        input: ByteArray,
        translate: suspend (String) -> String,
        shape: (String) -> String,
    ): Result? {
        val script = GdscV13.parse(input) ?: return null
        val tokens = script.tokens
        val keyUse = HashSet<Int>()
        val valueUse = HashSet<Int>()
        for (i in tokens.indices) {
            val t = tokens[i]
            if (t.id != GdscV13.TK_CONSTANT) continue
            val next = tokens.getOrNull(i + 1)?.id
            if (next == GdscV13.TK_COLON) keyUse += t.payload else valueUse += t.payload
        }
        var translated = 0
        var skipped = 0
        val out = ArrayList<GdscV13.Constant>(script.constants.size)
        for ((index, c) in script.constants.withIndex()) {
            if (c is GdscV13.Constant.Text && index in valueUse && index !in keyUse && looksLikeProse(c.value)) {
                val result = try {
                    translate(c.value)
                } catch (e: kotlinx.coroutines.CancellationException) {
                    throw e
                } catch (e: Exception) {
                    ""
                }
                if (result.isBlank() || SourceLanguageGuard.classify(result) == SourceLanguageGuard.Verdict.ENGLISH) {
                    skipped++
                    out += c
                } else {
                    translated++
                    out += GdscV13.Constant.Text(shape(result))
                }
            } else {
                if (c is GdscV13.Constant.Text) skipped++
                out += c
            }
        }
        if (translated == 0) return Result(input, 0, skipped)
        return Result(GdscV13.serialize(script, out), translated, skipped)
    }
}
