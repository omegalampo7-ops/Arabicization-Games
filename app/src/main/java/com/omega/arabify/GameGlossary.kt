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
internal data class GlossaryTerm(
    val en: String,
    val ar: String,
    val arDef: String,
    val surrogate: String? = null,
    /**
     * True only when this exact entry has been reviewed against the approval bar: a definition, context or an
     * attested use, a documented source, and a review. A draft entry is a candidate, and a candidate never
     * rewrites machine translation - it is reported for review instead.
     */
    val reviewed: Boolean = false,
    /** What the term means, in one line. Required before an entry can be reviewed. */
    val definition: String? = null,
    /** Where the term is used or how it was seen in use - an attested example, not a restatement of the definition. */
    val context: String? = null,
    /** Where the Arabic came from, as a citation a reviewer can open. */
    val source: String? = null,
)

internal class TermProtection(
    val text: String,
    val replacements: List<Pair<String, GlossaryTerm>>,
    val definite: List<Boolean>,
    val marker: (Int) -> String,
    /** Terms swapped for a surrogate English word the engine translates stably; fixed up after MT. */
    val surrogateUses: List<Pair<GlossaryTerm, Boolean>> = emptyList()
) { val expected: Int get() = replacements.size + surrogateUses.size }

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
    val keepEnglish: Set<String> = emptySet(),
    /** key -> (exact English the override was written for, Arabic). DRAFT, per game, applies only when the English still matches. */
    val overrides: Map<String, Pair<String, String>> = emptyMap()
) {
    fun override(key: String?, value: String): String? {
        if (!nativeReviewed) return null // an override is unreviewed text by definition until the glossary is
        val o = overrides[key ?: return null] ?: return null
        return if (o.first == value.trim()) o.second else null
    }

    /** Only reviewed entries may override translation. Draft entries are candidates and are reported, not applied. */
    private val substitutionTerms = terms.filter { it.reviewed }

    private val ordered = substitutionTerms.sortedByDescending { it.en.length }
    private val pattern: Regex? = if (ordered.isEmpty()) null else Regex(
        "(?i)(?<![A-Za-z])((?:the\\s+)?)(" + ordered.joinToString("|") { Regex.escape(it.en).replace("\\ ", "\\s+") } + ")(?![A-Za-z])"
    )
    private val byEn = ordered.associateBy { it.en.lowercase() }

    /** Terms present in [source], for the review pass. */
    fun termsIn(source: String): List<GlossaryTerm> =
        pattern?.findAll(source)?.mapNotNull { byEn[it.groupValues[2].lowercase().replace(Regex("\\s+"), " ")] }?.toList().orEmpty()

    fun exact(value: String, context: StringContext): String? {
        val k = value.trim().trim('.', ':').lowercase().replace(Regex("\\s+"), " ")
        // The verb table carries no per-entry review state, so it applies only when the whole glossary has been
        // reviewed; otherwise it would be an unreviewed entry rewriting text through the back door.
        if (nativeReviewed) {
            if (context == StringContext.BUTTON_VERB) verbs[k]?.let { return it }
            byEn[k]?.let { return it.ar }
            return verbs[k]
        }
        return byEn[k]?.let { it.ar }
    }

    /** Map used for full-coverage phrase composition (nouns and verbs), reviewed entries only. */
    fun phraseMap(): Map<String, String> =
        substitutionTerms.associate { it.en to it.ar } + if (nativeReviewed) verbs else emptyMap()

    fun protectTerms(text: String, markerPrefix: String = "__ARABIFY_TERM_"): TermProtection? {
        val p = pattern ?: return null
        val replacements = mutableListOf<Pair<String, GlossaryTerm>>()
        val definite = mutableListOf<Boolean>()
        val surrogateUses = mutableListOf<Pair<GlossaryTerm, Boolean>>()
        val out = p.replace(text) { m ->
            val term = byEn[m.groupValues[2].lowercase().replace(Regex("\\s+"), " ")] ?: return@replace m.value
            val isDef = m.groupValues[1].isNotEmpty()
            val sur = term.surrogate
            if (sur != null) {
                // A word the engine translates the same way in any sentence, instead of a marker it may destroy.
                surrogateUses += term to isDef
                val word = if (m.groupValues[2].firstOrNull()?.isUpperCase() == true) sur.replaceFirstChar { it.uppercase() } else sur
                return@replace m.groupValues[1] + word
            }
            val index = replacements.size
            val marker = "$markerPrefix${index}__"
            replacements += marker to term
            definite += isDef
            marker
        }
        if (replacements.isEmpty() && surrogateUses.isEmpty()) return null
        return TermProtection(out, replacements, definite, { "$markerPrefix${it}__" }, surrogateUses)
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
        /**
     * What stops an entry from being reviewed. The approval bar is a definition, context or an attested use, a
     * documented source, and a review; this reports the first three so a review cannot be recorded without them.
     */
    fun reviewProblems(): List<String> = terms.filter { it.reviewed }.mapNotNull { term ->
        val missing = buildList {
            if (term.definition.isNullOrBlank()) add("definition")
            if (term.context.isNullOrBlank()) add("context")
            if (term.source.isNullOrBlank()) add("source")
        }
        if (missing.isEmpty()) null else "${term.en}: reviewed without ${missing.joinToString(", ")}"
    }

/** Draft entries that appear in [source]: candidates for review, never applied. */
    fun unreviewedCandidatesIn(source: String): List<GlossaryTerm> {
        val drafts = terms.filter { !it.reviewed }
        if (drafts.isEmpty()) return emptyList()
        val draftPattern = Regex(
            "(?i)(?<![A-Za-z])(?:the\\s+)?(" +
                drafts.sortedByDescending { it.en.length }.joinToString("|") { Regex.escape(it.en).replace("\\ ", "\\s+") } +
                ")(?![A-Za-z])"
        )
        val byLower = drafts.associateBy { it.en.lowercase() }
        return draftPattern.findAll(source)
            .mapNotNull { byLower[it.groupValues[1].lowercase().replace(Regex("\\s+"), " ")] }
            .distinctBy { it.en }
            .toList()
    }

    /**
     * The same glossary with every entry marked reviewed. This exists for two callers: a test that is proving the
     * substitution mechanism rather than the review state, and an explicit adoption step when a reviewer has signed
     * the list off. It is deliberately not a default and not reachable from the pipeline.
     */
    fun reviewedCopy(): GameGlossary = GameGlossary(
        name = name,
        nativeReviewed = true,
        terms = terms.map { it.copy(reviewed = true) },
        verbs = verbs,
        keepEnglish = keepEnglish,
        overrides = overrides,
    )

}

/**
 * DRAFT Mindustry terminology (nativeReviewed=false). Chosen from common Arabic game/engineering
 * usage; NOT yet reviewed by a native Arabic speaker, and not taken from an
 * official Mindustry Arabic bundle. Treat as a starting list for review.
 */
internal object MindustryGlossary {
    private fun t(en: String, ar: String, def: String, surrogate: String? = null) = GlossaryTerm(en, ar, def, surrogate)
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
            // The engine turned "mod" into "وزارة الدفاع", "الدش", "مدير الجلسة" in sentences. Real-engine probe: "addon" (mod) and "plugins" (mods) came back stable in 4 of 4 test sentences. Draft, matches the menu's "إضافات".
            t("mod", "إضافة", "الإضافة", surrogate = "addon"), t("mods", "إضافات", "الإضافات", surrogate = "plugins")
        ),
        verbs = mapOf(
            "launch" to "إطلاق", "research" to "بحث", "load" to "تحميل", "unload" to "تفريغ",
            "rename" to "إعادة تسمية", "resume" to "استئناف", "continue" to "متابعة"
        ),
        overrides = mapOf(
            "mods.browser" to ("Mod Browser" to "متصفح الإضافات"),
            "mods.browser.selected" to ("Selected mod" to "الإضافة المحددة"),
            "mods.browser.noreleases" to ("[scarlet]No Releases Found\\n[accent]Couldn't find any releases for this mod. Check if the mod's repository has any releases published." to
                "[scarlet]لم يتم العثور على إصدارات\\n[accent]تعذر العثور على أي إصدار لهذه الإضافة. تحقق من نشر إصدارات في مستودع الإضافة."),
            "mods.initfailed" to ("[red]\\u26A0[] The previous Mindustry instance failed to initialize. This was likely caused by misbehaving mods.\\n\\nTo prevent a crash loop, [red]all mods have been disabled.[]" to
                "[red]\\u26A0[] فشلت النسخة السابقة من Mindustry في البدء. غالبا بسبب إضافات تعمل بشكل خاطئ.\\n\\nلمنع تكرار الانهيار، [red]تم تعطيل جميع الإضافات.[]"),
            "mods.name" to ("Mod:" to "الإضافة:"),
            "mods.none" to ("[lightgray]No mods found!" to "[lightgray]لم يتم العثور على إضافات!"),
            "mods.reloadexit" to ("To reload mods, the game will now exit." to "لإعادة تحميل الإضافات، ستُغلق اللعبة الآن."),
            "mods.update.all" to ("Update All Mods" to "تحديث جميع الإضافات"),
            "mods.downloading" to ("[accent]Downloading Mod: {0}" to "[accent]جارٍ تنزيل الإضافة: {0}"),
            "mod.warning" to ("\\u26a0 Mods can execute arbitrary code.\\n\\nNever download mods from sources you don't trust - they could steal data or compromise your computer." to
                "\\u26a0 يمكن للإضافات تنفيذ أي شيفرة برمجية.\\n\\nلا تنزّل إضافات من مصادر لا تثق بها، فقد تسرق بياناتك أو تخترق جهازك.")
        ),
        keepEnglish = setOf("serpulo", "erekir", "mindustry", "discord", "github", "anuke", "steam", "android", "ios")
    )
}