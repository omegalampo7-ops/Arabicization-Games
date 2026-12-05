package com.omega.arabify

/**
 * The numbers that govern Arabic text layout, in one place so a check never invents its own.
 *
 * Line height: Arabic needs 1.75x the font size to keep descenders and marks clear, and 1.9x when a
 * string carries heavy tashkeel; 1.4x clips marks, so it is the floor below which a layout is wrong.
 *
 * Subtitle line length: the module that checks subtitles used 42 characters, Game Accessibility
 * Guidelines says 40. Both are real published numbers, so this file holds both and the checks read the
 * stricter one, which satisfies either rule.
 */
object ArabicTypographyLimits {

    const val LINE_HEIGHT_ARABIC = 1.75
    const val LINE_HEIGHT_HEAVY_TASHKEEL = 1.9
    const val LINE_HEIGHT_FLOOR = 1.4

    /** Netflix's Arabic timed-text guide: 42 characters per line. */
    const val SUBTITLE_CHARS_NETFLIX = 42

    /** Game Accessibility Guidelines: 40 characters per line. */
    const val SUBTITLE_CHARS_GAG = 40

    /** What the checks use: the stricter of the two published numbers. */
    const val SUBTITLE_CHARS_PER_LINE = SUBTITLE_CHARS_GAG

    const val SUBTITLE_LINES_PER_CUE = 2

    fun requiredLineHeight(heavyTashkeel: Boolean): Double =
        if (heavyTashkeel) LINE_HEIGHT_HEAVY_TASHKEEL else LINE_HEIGHT_ARABIC

    /** A layout at or below the floor clips marks; anything under the requirement is reported. */
    fun lineHeightVerdict(lineHeight: Double, heavyTashkeel: Boolean): String? = when {
        lineHeight <= LINE_HEIGHT_FLOOR -> "line_height_clips_marks"
        lineHeight < requiredLineHeight(heavyTashkeel) -> "line_height_below_arabic_requirement"
        else -> null
    }
}
