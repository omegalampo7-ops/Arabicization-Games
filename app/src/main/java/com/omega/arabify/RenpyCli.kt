package com.omega.arabify

import java.io.File
import kotlin.system.exitProcess

/**
 * Fills a Ren'Py project's generated translation files with Arabic.
 *
 * The developer's own pipeline produces the skeleton (`renpy.sh <project> translate <language>`);
 * this reads the files it wrote and rewrites only the literals, so the result drops straight into
 * the project's `game/tl/<language>/` directory.
 *
 * Usage: `renpyFill <projectDir> <language> <translations.tsv>`
 *
 * The TSV holds one `original<TAB>arabic` pair per line. Escapes `\n`, `\t` and `\\` are read, so a
 * long string with a line break can be written on one line. Blank lines and lines starting with `#`
 * are ignored. An original that matches no unit in the project is reported as unused rather than
 * silently dropped, because that is usually a stale glossary entry.
 */
internal object RenpyCli {
    const val USAGE = "renpyFill <projectDir> <language> <translations.tsv>"

    data class Translation(val original: String, val arabic: String)

    /** Runs the fill and returns the report lines; throws [IllegalArgumentException] on bad input. */
    fun run(args: List<String>): List<String> {
        require(args.size == 3) { USAGE }
        val project = File(args[0])
        val language = args[1]
        val translationsFile = File(args[2])
        require(project.isDirectory) { "not a project directory: ${project.path}" }
        require(translationsFile.isFile) { "no translations file: ${translationsFile.path}" }
        require(language.matches(Regex("[a-z][a-z0-9_]*"))) { "not a language name: $language" }

        val translations = readTranslations(translationsFile)
        val tlDir = File(project, "game/tl/$language")
        require(tlDir.isDirectory) {
            "no $tlDir: run `renpy.sh ${project.name} translate $language` first, then fill what it wrote"
        }
        val files = tlDir.listFiles { file -> file.isFile && file.name.endsWith(".rpy") }
            ?.sortedBy { it.name }
            .orEmpty()
        require(files.isNotEmpty()) { "no .rpy files in $tlDir" }

        val texts = files.associateWith { it.readText() }
        val present = texts.values.flatMap { RenpyTranslation.parse(it) }.map { it.original }.toSet()

        val report = ArrayList<String>()
        val reasons = LinkedHashMap<String, Int>()
        var units = 0
        var filled = 0
        for ((file, text) in texts) {
            val result = RenpyTranslation.fill(text) { translations[it] }
            if (result.entries == 0) continue
            file.writeText(result.text)
            units += result.entries
            filled += result.filled
            result.skipped.forEach { reasons.merge(it.reason.substringBefore(':'), 1, Int::plus) }
            report += "${file.name}: ${result.entries} units, ${result.filled} filled, ${result.skipped.size} left"
        }
        report += "total: $units units, $filled filled, ${units - filled} left"
        reasons.forEach { (reason, count) -> report += "  left because $reason: $count" }
        val unused = translations.keys.count { it !in present }
        if (unused > 0) report += "unused translations (no unit matched): $unused"
        report += "wrote $tlDir"
        return report
    }

    /** `original<TAB>arabic` pairs, escapes read, later duplicates winning. */
    fun readTranslations(file: File): Map<String, String> {
        val map = LinkedHashMap<String, String>()
        file.forEachLine { line ->
            if (line.isBlank() || line.startsWith("#")) return@forEachLine
            val tab = line.indexOf('\t')
            require(tab > 0) { "line without a tab between original and Arabic: $line" }
            val original = unescape(line.substring(0, tab))
            map[original] = unescape(line.substring(tab + 1))
        }
        return map
    }

    private fun unescape(value: String): String {
        val out = StringBuilder(value.length)
        var index = 0
        while (index < value.length) {
            val c = value[index]
            if (c != '\\' || index + 1 >= value.length) {
                out.append(c)
                index++
                continue
            }
            when (val next = value[index + 1]) {
                'n' -> out.append('\n')
                't' -> out.append('\t')
                '\\' -> out.append('\\')
                else -> out.append('\\').append(next)
            }
            index += 2
        }
        return out.toString()
    }
}

fun main(args: Array<String>) {
    // The report is Arabic, and a JVM launched from a build tool often defaults its stdout to
    // ASCII, which turns every reason into question marks. Print UTF-8 explicitly.
    val out = java.io.PrintStream(java.io.FileOutputStream(java.io.FileDescriptor.out), true, "UTF-8")
    val lines = try {
        RenpyCli.run(args.toList())
    } catch (error: IllegalArgumentException) {
        out.println("error: ${error.message}")
        exitProcess(2)
    }
    lines.forEach(out::println)
}
