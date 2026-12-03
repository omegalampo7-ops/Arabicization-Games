package com.omega.arabify

/** What kind of string this is. The same English words need different Arabic in each. */
internal enum class StringContext { UI_LABEL, BUTTON_VERB, SENTENCE, LORE }

/**
 * Heuristic tagger. It only looks at the bundle key and the shape of the
 * English value; it does not understand meaning, so treat the tag as a hint
 * that picks which glossary table and which review tier applies.
 */
internal object StringContextTagger {
    private val sentenceKeySuffix = Regex("(?i)(?:^|\\.)(?:description|details|tip|tips|text|message|hint|info|desc)$")
    private val loreKey = Regex("(?i)(?:^|\\.)(?:lore|story|intro|dialogue|dialog|cutscene)(?:\\.|$)")
    private val buttonKeySuffix = Regex("(?i)(?:^|\\.)(?:button|confirm|ok|yes|no)$")
    private val verbs = setOf(
        "back", "ok", "cancel", "close", "launch", "load", "save", "delete", "continue", "resume",
        "research", "unload", "rename", "retry", "apply", "confirm", "open", "quit", "exit", "join",
        "host", "play", "pause", "restart", "select", "export", "import", "copy", "paste", "edit"
    )

    fun classify(key: String?, value: String): StringContext {
        val v = value.trim()
        val words = v.split(Regex("\\s+")).filter { it.isNotEmpty() }
        if (key != null && loreKey.containsMatchIn(key)) return StringContext.LORE
        val sentenceLike = words.size >= 6 || v.endsWith(".") || v.endsWith("!") || v.endsWith("?") || v.contains("\\n")
        if (sentenceLike || (key != null && sentenceKeySuffix.containsMatchIn(key) && words.size >= 3)) return StringContext.SENTENCE
        val plain = words.joinToString(" ").trim('.', '!', ':').lowercase()
        if (words.size in 1..2 && (words.first().lowercase().trim(':') in verbs || (key != null && buttonKeySuffix.containsMatchIn(key)))) {
            return StringContext.BUTTON_VERB
        }
        if (plain.isEmpty()) return StringContext.UI_LABEL
        return StringContext.UI_LABEL
    }
}

/** [ar] is the indefinite form, [arDef] the form after English "the". */
internal data class GlossaryTerm(val en: String, val ar: String, val arDef: String)

internal class TermProtection(val text: String, val replacements: List<Pair<String, GlossaryTerm>>, val definite: List<Boolean>, val marker: (Int) -> String)

/**
 * Per-game terminology. Terms win over machine translation: whole-word matches
 * (longest first) are swapped for markers before the MT engine sees the text
 * and swapped back for the glossary Arabic afterwards, so they hold inside
 * sentences too. Definiteness is handled only for "the X"; possessives and
 * other determiners are not, which is why the review pass checks the output.
 */
internal class GameGlossary(
    val name: String,
    /** False until a native Arabic speaker has reviewed every entry. Reported in the quality summary. */
    val nativeReviewed: Boolean = false,
    val terms: List<GlossaryTerm>,
    val verbs: Map<String, String>,
    val keepEnglish: Set<String> = emptySet()
) {
    private val ordered = terms.sortedByDescending { it.en.length }
    private val pattern: Regex? = if (ordered.isEmpty()) null else Regex(
        "(?i)(?<![A-Za-z])((?:the\\s+)?)(" + ordered.joinToString("|") { Regex.escape(it.en).replace("\\ ", "\\s+") } + ")(?![A-Za-z])"
    )
    private val byEn = ordered.associateBy { it.en.lowercase() }

    /** Terms present in [source], for the review pass. */
    fun termsIn(source: String): List<GlossaryTerm> =
        pattern?.findAll(source)?.mapNotNull { byEn[it.groupValues[2].lowercase().replace(Regex("\\s+"), " ")] }?.toList().orEmpty()

    fun exact(value: String, context: StringContext): String? {
        val k = value.trim().trim('.', ':').lowercase().replace(Regex("\\s+"), " ")
        if (context == StringContext.BUTTON_VERB) verbs[k]?.let { return it }
        byEn[k]?.let { return it.ar }
        return verbs[k]
    }

    /** Map used for full-coverage phrase composition (nouns and verbs). */
    fun phraseMap(): Map<String, String> = terms.associate { it.en to it.ar } + verbs

    fun protectTerms(text: String, markerPrefix: String = "__ARABIFY_TERM_"): TermProtection? {
        val p = pattern ?: return null
        val replacements = mutableListOf<Pair<String, GlossaryTerm>>()
        val definite = mutableListOf<Boolean>()
        val out = p.replace(text) { m ->
            val term = byEn[m.groupValues[2].lowercase().replace(Regex("\\s+"), " ")] ?: return@replace m.value
            val index = replacements.size
            val marker = "$markerPrefix${index}__"
            replacements += marker to term
            definite += m.groupValues[1].isNotEmpty()
            marker
        }
        if (replacements.isEmpty()) return null
        return TermProtection(out, replacements, definite) { "$markerPrefix${it}__" }
    }

    private fun markerRegex(marker: String, index: Int): Regex {
        // Real MT lowercases the marker and sometimes pads it with spaces or drops an underscore.
        val stem = marker.removeSuffix("${index}__").trim('_').split('_').filter { it.isNotEmpty() }
        return Regex("(?i)_+\\s*" + stem.joinToString("\\s*_?\\s*") { Regex.escape(it) } + "\\s*_?\\s*" + index + "\\s*_+")
    }

    /** Returns the restored text and how many markers came back (case and spacing tolerant). */
    fun restoreTerms(translated: String, protection: TermProtection): Pair<String, Int> {
        var result = translated
        var restored = 0
        protection.replacements.forEachIndexed { i, (marker, term) ->
            val ar = if (protection.definite[i]) term.arDef else term.ar
            val re = markerRegex(marker, i)
            if (re.containsMatchIn(result)) { result = re.replace(result) { ar }; restored++ }
        }
        return result to restored
    }


    /** Each glossary term in [source] with whether it followed "the" (so the definite Arabic applies). */
    fun termOccurrences(source: String): List<Pair<GlossaryTerm, Boolean>> {
        val p = pattern ?: return emptyList()
        return p.findAll(source).mapNotNull { m ->
            val t = byEn[m.groupValues[2].lowercase().replace(Regex("\\s+"), " ")] ?: return@mapNotNull null
            t to m.groupValues[1].isNotEmpty()
        }.toList()
    }

    /**
     * Second pass for when the engine destroyed a term marker: [translated] is the engine's output for the
     * text WITHOUT markers. For each term, [engineForm] gives the engine's own Arabic for that term translated
     * alone; if that form stands as a word in the sentence it is swapped for the glossary Arabic. A term whose
     * glossary form is already there counts as done. Returns the edited text and how many terms are now right.
     */
    fun postEdit(translated: String, occurrences: List<Pair<GlossaryTerm, Boolean>>, engineForm: (GlossaryTerm) -> String?): Pair<String, Int> {
        var result = translated
        var done = 0
        val ar = "\\u0600-\\u06FF\\u0750-\\u077F"
        for ((term, definite) in occurrences) {
            if (result.contains(term.ar) || result.contains(term.arDef)) { done++; continue }
            val form = engineForm(term)?.trim()?.trim('.', ':', '،', ' ')?.takeIf { it.length >= 2 && it.split(Regex("\\s+")).size <= term.en.split(' ').size + 1 } ?: continue
            val re = Regex("(?<![$ar])(ال)?" + Regex.escape(form.removePrefix("ال")) + "(?![$ar])")
            val m = re.find(result) ?: continue
            val useDef = definite || m.groupValues[1].isNotEmpty()
            result = result.replaceRange(m.range, if (useDef) term.arDef else term.ar)
            done++
        }
        return result to done
    }

    /** True when marker junk is still present after a tolerant restore (the engine really destroyed it). */
    fun hasMarkerResidue(translated: String, protection: TermProtection): Boolean {
        val after = restoreTerms(translated, protection).first
        return Regex("(?i)arabify\\s*_?\\s*term").containsMatchIn(after)
    }
}

/**
 * DRAFT Mindustry terminology (nativeReviewed=false). Chosen from common Arabic game/engineering
 * usage; NOT yet reviewed by a native Arabic speaker, and not taken from an
 * official Mindustry Arabic bundle. Treat as a starting list for review.
 */
internal object MindustryGlossary {
    private fun t(en: String, ar: String, def: String) = GlossaryTerm(en, ar, def)
    val instance = GameGlossary(
        name = "mindustry",
        terms = listOf(
            t("core", "نواة", "النواة"), t("cores", "نوى", "النوى"),
            t("drill", "مثقاب", "المثقاب"), t("drills", "مثاقب", "المثاقب"),
            t("conveyor", "ناقل", "الناقل"), t("conveyors", "نواقل", "النواقل"),
            t("turret", "برج", "البرج"), t("turrets", "أبراج", "الأبراج"),
            t("wall", "جدار", "الجدار"), t("walls", "جدران", "الجدران"),
            t("power", "طاقة", "الطاقة"),
            t("launch pad", "منصة إطلاق", "منصة الإطلاق"), t("launch pads", "منصات إطلاق", "منصات الإطلاق"),
            t("sector", "قطاع", "القطاع"), t("sectors", "قطاعات", "القطاعات"),
            t("wave", "موجة", "الموجة"), t("waves", "موجات", "الموجات"),
            t("unit", "وحدة", "الوحدة"), t("units", "وحدات", "الوحدات"),
            t("resource", "مورد", "المورد"), t("resources", "موارد", "الموارد"),
            t("enemy", "عدو", "العدو"), t("enemies", "أعداء", "الأعداء"),
            t("schematic", "مخطط", "المخطط"), t("schematics", "مخططات", "المخططات"),
            // The engine turned "mod" into "وزارة الدفاع" (ministry of defense). Draft, matches the menu's "إضافات".
            t("mod", "إضافة", "الإضافة"), t("mods", "إضافات", "الإضافات")
        ),
        verbs = mapOf(
            "launch" to "إطلاق", "research" to "بحث", "load" to "تحميل", "unload" to "تفريغ",
            "rename" to "إعادة تسمية", "resume" to "استئناف", "continue" to "متابعة"
        ),
        keepEnglish = setOf("serpulo", "erekir", "mindustry", "discord", "github", "anuke", "steam", "android", "ios")
    )
}
