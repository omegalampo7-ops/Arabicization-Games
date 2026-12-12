# Token catalog: what Arabify must never touch

A token is markup, not text. If a translator, the shaper or the line wrapper
changes one, the string stops saying what it says: `:ore-copper:` turns into
the words "ore pper" and the item icon disappears from the sentence.

`TokenCatalog.kt` is the single list; `PlaceholderProtector` and `ArabicShaper`
both read it, so there is one regex in the codebase, not three copies.

| Pattern | Example | Where it comes from |
| --- | --- | --- |
| `printf` | `%s`, `%1$d`, `%.2f`, `%tY` | Java, C, Kotlin, Unity |
| `printf-literal` | `%%`, `%n`, `%#` | literal percent and newline escapes |
| `dollar-brace` | `${score}` | shell, Godot, Unity string interpolation |
| `dollar-name` | `$score` | Godot node paths, Unity |
| `brace` | `{0}`, `{playerName}` | .NET and Python format strings |
| `angle-tag` | `<b>`, `<color=#ffffff>`, `</b>` | Unity rich text, HTML |
| `bracket-tag` | `[accent]`, `[b]`, `[/url]` | Mindustry colour tags, BBCode |
| `icon-token` | `:ore-copper:`, `:core-shard:` | Mindustry sprites |
| `escape` | `\n`, `\t` | properties-file escapes |

## Rules

1. **A new pattern ships with a test.** No regex without a test in
   `TokenCatalogTest`.
2. **The regex prevents, the guard detects.** `TokenParityGuard` compares the
   tokens of every source string with the tokens of its translation and fails
   the build when one is missing or changed. It catches patterns that are not
   in this table yet, and regressions in the pipeline after translation.
3. **Allowed additions only.** A translation may add a line break (`\n`, the
   wrapper's own output) and a closing tag (`[]`). Anything else that appears
   from nowhere is a change to the game's markup and fails the build.
4. **The wrapper may add a break and nothing else.** `SingleLineWrapper` never
   trims, never reorders and never rewrites a character; a test asserts
   `wrap(value)` minus its breaks equals `value` exactly.

## Why it exists

Measured on the Mindustry bundle, English against the Arabic build:

| Build | Keys checked | Keys with tokens | Keys that lost or changed a token |
| --- | --- | --- | --- |
| 0.4.5 (shipped) | 3,496 | 628 | 55 |
| 0.4.6 (wrapper only, before icon protection) | 3,429 | 620 | 62 |

The 0.4.6 sample is dominated by icon tokens (`:warning:`, `:hammer:`,
`:tree:`, `:menu:`) — exactly the class the icon-token pattern now protects.
