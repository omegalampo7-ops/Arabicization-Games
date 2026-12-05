package com.omega.arabify

import com.omega.arabify.ArabicPluralRules.Category

/**
 * The plural gate: Arabic has six CLDR categories and a writer that fills them with two strings
 * produces text that is wrong for most numbers.
 *
 * Two different problems, two different severities:
 *
 * - **A blank category is rejected.** A file that declares six forms and leaves one empty either
 *   falls back to the singular at runtime or shows nothing, and neither is a translation.
 * - **A category that is a copy of one needing different morphology is flagged, not rejected.**
 *   Zero reads as negation in Arabic (لا توجد عملات), two takes the dual (عملتان), and 3..10 take
 *   the plural. A writer without a morphological engine can only copy, and copying is a real defect
 *   for those counts, but refusing to write the entry would leave the game with no string at all.
 *   So the report counts them and says what is wrong; the app's honest coverage matrix already says
 *   noun inflection is out of scope, and this makes the cost of that visible per game.
 */
internal object ArabicPluralGate {
    data class Finding(
        val check: String,
        val severity: ArabicIntegrityGate.Severity,
        val detail: String,
    )

    /** Categories whose Arabic wording has to differ from [Category.FEW]'s plural wording. */
    private val mustDifferFromFew = listOf(Category.ZERO, Category.TWO)

    fun findings(forms: Map<Category, String>): List<Finding> {
        val findings = ArrayList<Finding>()
        val blank = Category.entries.filter { forms[it].isNullOrBlank() }
        if (blank.isNotEmpty()) {
            findings += Finding(
                "plural_incomplete",
                ArabicIntegrityGate.Severity.REJECT,
                blank.joinToString(" ") { it.name.lowercase() },
            )
        }
        val few = forms[Category.FEW]?.trim()
        if (!few.isNullOrEmpty()) {
            for (category in mustDifferFromFew) {
                val text = forms[category]?.trim()
                if (!text.isNullOrEmpty() && text == few) {
                    findings += Finding(
                        "plural_${category.name.lowercase()}_copies_few",
                        ArabicIntegrityGate.Severity.FLAG,
                        text,
                    )
                }
            }
        }
        return findings
    }

    /** True when the entry needs a morphological pass before it reads correctly at every count. */
    /** The six CLDR categories Arabic needs. A catalogue missing any of them falls back silently to other. */
    val REQUIRED_QUANTITIES = listOf("zero", "one", "two", "few", "many", "other")

    /**
     * Android Lint's MissingQuantity, generalised: an ICU or strings.xml plural set that lacks one of the six
     * Arabic categories is rejected, because the missing arm silently renders as `other`.
     */
    fun missingQuantities(present: Collection<String>): List<String> =
        REQUIRED_QUANTITIES.filter { present.none { given -> given.equals(it, ignoreCase = true) } }

    /**
     * Obra Dinn's fix for the morphology gap: instead of waiting for a full inflection pass, reword the line so
     * the number stops governing a noun. The report carries this as the suggested action, not as a rewrite.
     */
    const val MORPHOLOGY_SUGGESTION =
        "rephrase so the number does not govern a counted noun (\"العدد: 3\" instead of \"3 مركبات\")"

    fun needsMorphology(forms: Map<Category, String>): Boolean =
        findings(forms).any { it.severity == ArabicIntegrityGate.Severity.FLAG }
}
