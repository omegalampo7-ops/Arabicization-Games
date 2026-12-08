# Hand translation: Mindustry (Arabic)

Everything behind the Arabic Mindustry build, in one place, so the work survives the machine it
was done on. This is the hand-translated bundle itself, not the translation app.

## What is here

| File | What it is |
| --- | --- |
| `strings.tsv` | The English source extracted from the game: `key<TAB>value`, 3496 keys. The reference every claim is measured against. |
| `ar-bundle.properties` | The translation in **logical** order, one `key=value` per line, same 3496 keys. This is the file a human edits. |
| `ar-visual.properties` | The same 3496 keys, shaped and reversed for the game to draw. Generated, never hand-edited. |
| `glossary.md` | The terms that are fixed and why. The glossary is law: a value that breaks it gets rewritten, not excused. |
| `tools/shape_ar.py` | Logical Arabic -> Presentation Forms-B in visual order, Mindustry-safe. |
| `tools/gate.py` | Checks every shaped value against its logical one. Fails loudly. |

## Why shaping is needed

Mindustry draws text through libGDX with no HarfBuzz and no bidi. It cannot join Arabic letters
and cannot reorder a line. So the bundle carries the final glyphs in drawing order:

- each letter replaced by its isolated/initial/medial/final form (Presentation Forms-B);
- each line reversed, but the line order kept;
- Latin runs, digits and placeholders kept as left-to-right islands with their internal order;
- `[[` escapes, `[accent]`-style tags, `:icon:` tokens and `{0}` placeholders protected, never
  reversed, never split.

## The pipeline

1. **Extract.** English keys into `strings.tsv`.
2. **Translate.** Write `ar-bundle.properties` by hand: same keys, no new keys, no dropped keys.
   Keep every tag, icon and placeholder exactly as the English had it. No machine translation.
3. **Shape.**
   ```
   python3 tools/shape_ar.py ar-bundle.properties ar-visual.properties
   ```
   Prints `keys=... tag_mismatch=... ph_mismatch=... unshaped_left=...`. All three counts must be 0.
4. **Gate.**
   ```
   python3 tools/gate.py ar-bundle.properties ar-visual.properties
   ```
   Compares, per key: bracket balance, tag multisets, placeholder multisets and placeholder
   islands, icon tokens, `\n` counts, Arabic base-letter count against shaped-letter count, word
   count, and that no base Arabic letter is left unshaped. Must print `gate: 3496/3496 passed, 0 failed`.
   A gate that passes on empty input is a false pass, so check the `total` it prints.
5. **Inject.** Put `ar-visual.properties` into the APK as `assets/bundles/bundle_ar.properties`
   (replace that entry in the original APK, keep everything else byte-identical), then re-sign,
   because Android refuses an unsigned install. The signed APK used for testing is published at
   `https://raw.githubusercontent.com/omegalampo7-ops/Arabicization-Games/ci-screenshots/hand/mind-ar-hand.apk`.
6. **Measure.** Install on an emulator and read the screen, not the dump alone.

## Two traps worth knowing before you measure

- The game only picks `bundle_ar.properties` when the **device** locale is Arabic. Set
  `adb shell settings put system system_locales ar-EG` and reboot before capturing, otherwise
  every screenshot is English and nothing is being tested. Confirm it took: the log shows the
  config switching to `[ar_EG] ldrtl`.
- The bundle stores values in **visual** order, so grepping a logical Arabic word inside the APK
  finds nothing. Normalize NFKC and also search the reversed string before concluding a key is
  missing.

## State as of 2026-12-08

- 3496/3496 keys present, 0 missing, 0 extra. 3484 shaped. 229 placeholders, all intact, 0 reversed.
- 10 values carry no Arabic because they are symbols or placeholders; 3 read-words (`tps`,
  `trace.ip`, `server.version`) stay English on purpose.
- Verified on screen: main menu, settings, planet select with a two-line wrapped paragraph.
- **Open:** the sector screen drew English on the first visit and Arabic after leaving and coming
  back, inside one process, with the device locale Arabic the whole time. Cause not proven. The
  next measurement is to open Settings -> Language at the moment the screen is English and see
  which language the bundle believes it is on.

## No secrets

No tokens, keys or account credentials belong in this directory. If you need the CI token, it
lives in the agent vault, not here.
