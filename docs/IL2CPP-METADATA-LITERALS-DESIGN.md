# IL2CPP global-metadata.dat string literals - research and design notes

Status: research only. No writer exists and no translation of metadata
literals is claimed anywhere in the app. This document records what the
real Unity 6 file actually looks like, why naive translation is unsafe,
and the staged path if this is ever attempted.

All findings below are empirical, from the real NeonDrop v1.0.0 APK
(MIT, Unity 6000.4.2f1, IL2CPP), file
`assets/bin/Data/Managed/Metadata/global-metadata.dat`, 8,637,956 bytes,
magic 0xFAB11BAF, **metadata version 39**.

## 1. v39 layout differs from the verified v24-31 geometry

The existing read-only inspector (`Il2CppGlobalMetadata`) was verified on
a metadata v31 file (Daggerfall Unity, Unity 2022-era), where the string
literal table is 8-byte `(length, dataIndex)` entries immediately followed
by the literal data blob. On the real v39 file:

- Header pair 0: `offset=380, count=41688`. This is the string literal
  table, but entries are **4-byte blob-relative offsets**, not 8-byte
  (length, index) pairs: 41688 bytes / 4 = **10422 literals**.
- Header pair 1: `offset=10422, count=42068`. The count field carries the
  literal data **blob start** (file offset 42068); the offset field
  coincidentally equals the literal count (10422). The blob runs from
  42068 to 334873 (the next section's start), 292,805 bytes.
- Literals are **raw concatenated bytes with no terminators**. Each
  literal's span is derived from successive offsets. A single 0x0A byte
  sits between many strings (observed between every UI-format literal
  inspected, e.g. `Total Size [{0:0.00}]`, `depth: `, `eventCamera: `);
  whether it is a separator or part of each literal is unresolved, and
  offsets point at the byte *before* their string's first character
  (off-by-one boundary), so a writer must reproduce the exact byte spans,
  not just the readable text.
- Literal content is arbitrary bytes: empty strings, binary blobs
  (e.g. `00 00 01 09`), standalone Unicode (U+FFF7), and plain ASCII.

The current inspector therefore **refuses v39** with "string literal
table is misaligned" (10422-byte gap is not divisible by 8). The refusal
is honest and safe, but it means the IL2CPP inventory cannot even count
literals on Unity 6 games - exactly the games the IL2CPP scene-text
pipeline now supports.

## 2. Why naive literal translation would corrupt games

The literal table is the backing store for EVERY string constant in the
game's compiled C# code, not just UI text. On this real file, 7643 of
10422 literals pass the app's current conservative English-UI heuristic -
the heuristic is useless as a translation selector. Observed content
classes:

- UI strings the player sees: `BEST : ` (also present as a scene
  MonoBehaviour default - scene text and literals OVERLAP), Unity's own
  input/graphics debug labels.
- Error and log strings: `Bad indices/count argument (managedBufferStartIndex:{0} ...)`,
  `Modifying global state from this command buffer is not allowed. ...`,
  `Failed to create texture because of invalid parameters.`
- Type/member identifiers and namespaces (`mscorlib`, `UnityEngine`),
  shader keywords (`BEVEL_ON`, `BLIT_DECODE_HDR`), file and bundle paths,
  JSON fragments, ASN.1 OIDs, GUIDs, format strings with `{0}`
  placeholders, framework invariant strings (`DateTime.MinValue.Ticks...`).

Translating identifier-like or key-like literals (tags such as `Player`,
JSON keys, resource paths, shader keywords, reflection names) breaks game
logic at runtime. Translating error/log strings is harmless to gameplay
but pointless. Only a small, hard-to-isolate subset is player-visible UI.

Known-safe anchor: `Game Over` and `Neon Drop` do NOT appear in literals
(they exist only as scene MonoBehaviour defaults), while `BEST : ` appears
in BOTH - literals that exactly match a scene-resolved UI string are
strong UI candidates, but even exact matches can alias a logic key
elsewhere. This is an open question, not a selection rule.

## 3. Write-path feasibility (if selection is ever solved)

- References to literals from the compiled binary (`libil2cpp.so`,
  metadata usage tables) are by **literal table index**, so table order
  must be preserved, but blob offsets may be rewritten freely.
- Arabic replacements are longer than English originals, so the blob must
  be rebuilt: concatenate new spans, rewrite all 10422 offset entries,
  then shift **every later section** (30+ sections; the blob ends at
  334,873 of an 8.6 MB file) and patch every header offset pair. Same
  rebuild-the-world shape as `UnityMonoBehaviourSceneTextWriter`, but at
  whole-file scale, plus re-verifying every section's alignment
  constraints (several sections are 4/8-byte aligned).
- The file sits uncompressed at a fixed APK path, so APK-level repacking
  is the same tail the scene stage already runs.
- Nothing here is blocked on parsing; it is blocked on SELECTION SAFETY
  (section 2) and on validation across more v39 games (one file is a
  sample of one).

## 4. Staged plan

- **Slice A (near-term, honest):** teach `Il2CppGlobalMetadata.inspect`
  the v39 geometry as a second verified layout: pair 0 byte size divisible
  by 4, entries monotonically non-decreasing starting at 0, last entry
  equal to the blob size implied by the following section's start, blob
  in-bounds. Count literals and run the existing English heuristic for the
  inventory line only, labeled as an upper bound. No translation claim;
  the IL2CPP refusal/scope wording stays as-is. This fixes the real bug
  that Unity 6 games currently fail the inventory entirely.
- **Slice B (research):** selection safety. Candidates: exact-match
  against scene-resolved UI strings; exclusion lists for identifiers,
  paths, keywords, `{...}` format strings; measuring false-positive rates
  across several real games. Needs at least one more real v39 game before
  any geometry claim generalizes.
- **Slice C (far):** writer + full-file rebuild with section re-offsetting
  and integrity verification, gated on Slice B producing a selection rule
  we would ship to Omega's users. Until then, metadata literals are
  inventory-only and IL2CPP UI translation remains scene-text + fonts.

## 5. Open questions

- Exact per-literal span semantics in v39 (leading 0x0A: separator or
  content?) - must be byte-exact before any writer.
- Do v39 files from other Unity 6 minor versions share this geometry?
  (Sample of one so far; Daggerfall v31 used 8-byte entries, so geometry
  MUST be validated per file, never assumed from the version field.)
- Is the pair-1 (count=10422, offset=42068) reading a stable convention
  or a coincidence of this file? Cross-check against a second v39 game.
- Can scene-resolved UI strings serve as a safe literal allowlist
  (Slice B) without aliasing logic keys?
