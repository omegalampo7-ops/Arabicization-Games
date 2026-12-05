package com.omega.arabify

/**
 * Arabic needs a different form per plural category and per addressee gender, and a single translated string can
 * only carry one of them. The placeholder gate proves the token survives; this gate asks the next question: can one
 * Arabic form be right for every substitution this line will ever get.
 *
 * It flags, it never rejects. Most games will trip it, and blocking them all would make the tool useless; a flagged
 * line a human resolves is better than a confident wrong form. When the game does supply forms (a PO entry with
 * `msgid_plural`, an Android `<plurals>`), the caller says so and the gate stays silent.
 */
internal object ArabicVariantGate {

    data class Finding(val code: String, val detail: String)

    /** `{n}`, `{count}`, `{0}`, `%d`, `%1$d`: a count that will be substituted into the line. */
    private val numericPlaceholder = Regex("""\{[A-Za-z0-9_]*\}|%(\d+\$)?d""")

    /** Second-person references: English gives no gender, Arabic cannot avoid choosing one. */
    private val secondPerson = Regex("""\b(you|your|yours|yourself|yourselves)\b""", RegexOption.IGNORE_CASE)

    /**
     * [pluralFormsAvailable] and [genderFormsAvailable] are separate on purpose: a PO entry with `msgid_plural`
     * carries the plural forms and still carries no gendered form, so one flag cannot stand for both.
     */
    fun findings(
        source: String,
        pluralFormsAvailable: Boolean = false,
        genderFormsAvailable: Boolean = false,
    ): List<Finding> {
        val findings = ArrayList<Finding>()
        if (!pluralFormsAvailable && numericPlaceholder.containsMatchIn(source)) {
            findings += Finding(
                "plural_categories_uncovered",
                "السطر فيه رقم يتغيّر، والعربية تحتاج شكلاً مختلفاً لكل خانة من خانات الجمع الست " +
                    "(صفر، واحد، اثنان، ٣-١٠، ١١-٩٩، الباقي)؛ صيغة واحدة لا تغطيها كلها. " +
                    "اللعبة لازم توفّر الصيغ، وإلا السطر محتاج مراجعة بشرية.",
            )
        }
        if (!genderFormsAvailable && secondPerson.containsMatchIn(source)) {
            findings += Finding(
                "gender_unresolved",
                "السطر بيخاطب اللاعب بـ you، والمصدر الإنجليزي مش بيقول جنس المخاطَب؛ " +
                    "العربية لازم تختار مذكّر أو مؤنّث. السطر محتاج مراجعة بشرية إلا لو اللعبة بتوفّر صيغتين.",
            )
        }
        return findings
    }
}
