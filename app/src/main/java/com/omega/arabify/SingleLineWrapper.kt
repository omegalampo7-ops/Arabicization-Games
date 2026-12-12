package com.omega.arabify

/**
 * Splits one over-wide display string into at most two balanced lines.
 *
 * Games draw a lot of text on a single line with no wrapping of their own: a
 * tutorial hint, a map marker, an objective banner. Arabic runs wider than
 * English at the same size, so a value that fits in the source language can
 * run off the screen once translated, and the player never sees the start or
 * the end of the sentence. This is the one rule applied to every emitted
 * value: if a single-line value is estimated wider than a typical screen line
 * at UI size, break it at the space nearest the middle and join the halves
 * with the properties newline escape.
 *
 * Width comes from [TextFitEstimator]'s per-script advance model, not from a
 * character count: Arabic letters count wider than Latin ones, digits and
 * spaces narrower. It is an estimate, and the report must call it that.
 */
internal object SingleLineWrapper {

    /**
     * Measured, not estimated. The Mindustry marker font ships in the APK
     * (`assets/fonts/font.woff`, 1000 units/em); summing real advances for the
     * 0.4.6 hint gives 30.26 em, and the screenshot's leftmost word measures
     * 176 px for 2.832 em, so the draw size is 62.15 px/em: the hint needs
     * 1,881 px on a 1,080 px screen, 801 px of it off-screen.
     *
     * One estimator unit is about 0.54 em, so a 1,080 px line holds about 32
     * units at that draw size. The budget uses that smallest measured capacity,
     * because one value can be drawn in more than one place and the tool cannot
     * know which: a value that fits a label may still overflow a marker.
     */
    const val DEFAULT_BUDGET_UNITS = 32.0

    /** The properties-file newline escape the games decode into a real break. */
    const val NEWLINE_ESCAPE = "\\n"

    /**
     * Returns [value] unchanged when it already has a break, is short enough,
     * or has no space safe to break at; otherwise two lines joined by
     * [NEWLINE_ESCAPE].
     */
    fun wrap(value: String, budgetUnits: Double = DEFAULT_BUDGET_UNITS): String {
        if (value.isEmpty()) return value
        if (value.contains('\n') || value.contains(NEWLINE_ESCAPE)) return value
        if (TextFitEstimator.widthUnits(value) <= budgetUnits) return value
        val split = balancedSpace(value) ?: return value
        // The break goes in after the space and nothing is trimmed: removing
        // the space (or anything else) would edit the game's text, and the
        // rule is allowed to add a line break and nothing else.
        val left = value.substring(0, split + 1)
        val right = value.substring(split + 1)
        if (right.isBlank()) return value
        return left + NEWLINE_ESCAPE + right
    }

    /** Shaped per line, so no segment crosses the break. */
    fun wrapAndShape(value: String, budgetUnits: Double = DEFAULT_BUDGET_UNITS): String =
        wrap(value, budgetUnits)
            .split(NEWLINE_ESCAPE)
            .joinToString(NEWLINE_ESCAPE) { ArabicShaper.toVisual(it) }

    /**
     * Index of the space whose left half is closest to half the total width.
     * Spaces inside markup ([accent], {0}) or next to a token separator (":")
     * are never chosen: a tag or a placeholder left alone on a line renders as
     * nothing at best.
     */
    private fun balancedSpace(value: String): Int? {
        val total = TextFitEstimator.widthUnits(value)
        // A token is one word even when it is long or contains a space: a break
        // inside ":ore-copper:" or "<color=#fff>" leaves two halves the engine
        // does not recognise, and the sprite or the tag disappears.
        val tokenSpans = TokenCatalog.regex.findAll(value).map { it.range }.toList()
        var depth = 0
        var best: Int? = null
        var bestDelta = Double.MAX_VALUE
        for (i in value.indices) {
            when (value[i]) {
                '[', '{' -> depth++
                ']', '}' -> if (depth > 0) depth--
                ' ' -> {
                    if (depth != 0) continue
                    if (tokenSpans.any { i in it }) continue
                    val left = value.substring(0, i)
                    val right = value.substring(i + 1)
                    if (left.isBlank() || right.isBlank()) continue
                    if (left.trimEnd().endsWith(':') || right.trimStart().startsWith(':')) continue
                    val delta = kotlin.math.abs(TextFitEstimator.widthUnits(left) - total / 2)
                    if (delta < bestDelta) {
                        bestDelta = delta
                        best = i
                    }
                }
            }
        }
        return best
    }
}
