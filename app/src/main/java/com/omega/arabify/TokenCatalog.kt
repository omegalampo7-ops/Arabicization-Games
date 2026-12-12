package com.omega.arabify

/**
 * The one list of every placeholder and markup pattern Arabify must hand on
 * byte-identical. Written out here, with a name and an example per pattern, so
 * adding a game engine means adding a row (and a test) instead of guessing at
 * a regex buried in two files.
 *
 * A token is anything the game engine reads as markup rather than as text: a
 * format argument, a tag, an escape, or a sprite name. If a translator, the
 * shaper or the line wrapper touches one, the string stops rendering what it
 * says: `:ore-copper:` becomes the words "ore pper" and the item icon vanishes.
 *
 * [TokenParityGuard] is the second half: this list stops what we know about,
 * the guard catches what we do not.
 */
internal object TokenCatalog {

    data class Pattern(val name: String, val regex: String, val examples: String)

    val patterns: List<Pattern> = listOf(
        Pattern(
            "printf",
            "%(?:[0-9]+\\$)?[-#+0,(<]*[0-9]*(?:\\.[0-9]+)?(?:[bBhHsScCdioxXuUeEfgGaApP]|[tT][a-zA-Z])",
            "%s %1\$d %.2f %tY"
        ),
        Pattern("printf-literal", "%%|%n|%#", "%% %n %#"),
        Pattern("dollar-brace", "\\$\\{[^}]+\\}", "\${score}"),
        Pattern("dollar-name", "\\$[A-Za-z_][A-Za-z0-9_]*", "\$score (Godot, Unity)"),
        Pattern("brace", "\\{[^{}]+\\}", "{0} {playerName}"),
        Pattern("angle-tag", "<[^>]+>", "<b> <color=#ffffff> </b>"),
        Pattern("bracket-tag", "\\[[^\\]\\[\\n]{0,64}\\]", "[accent] [b] [/url]"),
        Pattern("icon-token", ":[A-Za-z][A-Za-z0-9-]*:", ":ore-copper: :core-shard: (Mindustry sprites)"),
        Pattern("escape", "\\\\[nt]", "\\n \\t")
    )

    val regex: Regex = Regex(patterns.joinToString("|") { it.regex })

    fun tokens(text: String): List<String> = regex.findAll(text).map { it.value }.toList()

    fun counts(text: String): Map<String, Int> = tokens(text).groupingBy { it }.eachCount()
}
