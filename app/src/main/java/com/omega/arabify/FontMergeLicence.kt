package com.omega.arabify

import java.util.zip.ZipFile

/**
 * The licence side of a font merge, shared by every merge site. Merging is a modification of two fonts: the game's
 * own font is the base of the merged copy, and the catalogue font's glyphs go into it. Both licences have to be in
 * hand before the merged font ships, and neither is inferred from the other.
 *
 * A game font's licence can sit next to it inside the game; a catalogue font's licence comes from the catalogue.
 * A sidecar proves a licence was provided and read, not that the text is the real licence for that typeface.
 */
internal object FontMergeLicence {

    /**
     * The licence file sitting next to a game font: same base name first, then the names an OFL drop usually uses.
     *
     * A licence next to the font is the tidy case. Plenty of games ship the font and keep the licence somewhere else
     * in the archive, or not at all; Mindustry ships fontello with nothing beside it, which blocked every merge into
     * its icon font. When `family` is given and no sidecar exists, the archive's own text files are searched for a
     * licence that names that family, so a licence the game does ship is found instead of assumed missing.
     */
    fun sidecar(zip: ZipFile, fontDir: String, assetName: String, family: String? = null): String? {
        val base = assetName.removeSuffix(".ttf").removeSuffix(".otf")
        val candidates = listOf(
            "$fontDir$base-OFL.txt",
            "$fontDir$base-LICENSE.txt",
            "$fontDir" + "OFL-$base.txt",
            "$fontDir" + "OFL.txt",
            "$fontDir" + "LICENSE.txt",
        )
        for (path in candidates) {
            val entry = zip.getEntry(path) ?: continue
            val text = zip.getInputStream(entry).use { stream ->
                BoundedArchiveInput.readAll(stream, 256L * 1024L)
            }.toString(Charsets.UTF_8)
            if (text.isNotBlank()) return text
        }
        return family?.let { licenceMentioning(zip, it) }
    }

    /** A licence text inside the archive that names this font family, or null. Bounded: text entries only, capped. */
    private fun licenceMentioning(zip: ZipFile, family: String): String? {
        val needle = family.trim().lowercase().substringBefore(' ')
        if (needle.length < 4) return null
        val licenceWords = Regex("(?i)open font licen|SIL open font|copyright|licen[cs]e")
        val entries = zip.entries()
        var scanned = 0
        while (entries.hasMoreElements() && scanned < 500) {
            val entry = entries.nextElement()
            if (entry.isDirectory) continue
            val name = entry.name.lowercase()
            val textLike = name.endsWith(".txt") || name.endsWith(".md") || name.endsWith(".license") ||
                name.contains("licen") || name.contains("copying")
            if (!textLike) continue
            if (entry.size <= 0L || entry.size > 512L * 1024L) continue
            scanned++
            val text = runCatching {
                zip.getInputStream(entry).use { stream -> BoundedArchiveInput.readAll(stream, 512L * 1024L) }
                    .toString(Charsets.UTF_8)
            }.getOrNull() ?: continue
            if (text.contains(needle, ignoreCase = true) && licenceWords.containsMatchIn(text)) return text
        }
        return null
    }

    /**
     * The finding that forbids a merge, or null when both licences are in hand and neither reserves a name the merged
     * font keeps. A missing licence is `license_unverified`, which blocks: the alternative is shipping a modified
     * font nobody has the right to distribute.
     */
    fun blocking(
        gameLicence: String?,
        gameFamily: String,
        sourceLicence: String?,
        sourceFamily: String,
        mergedFamily: String,
    ): ArabicFontLicenseAudit.Finding? = listOf(
        ArabicFontLicenseAudit.assess(gameLicence, gameFamily, mergedFamily),
        // The glyph source keeps its name only if the merged font is not named after it, which it is not.
        ArabicFontLicenseAudit.assess(sourceLicence, sourceFamily, mergedFamily),
    ).flatten().firstOrNull {
        it.severity == ArabicFontLicenseAudit.Severity.REJECT || it.code == "license_unverified"
    }
}
