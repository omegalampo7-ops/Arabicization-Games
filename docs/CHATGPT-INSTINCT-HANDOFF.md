# ARABIFY — Shared Handoff Notes (ChatGPT ↔ Instinct)

> Purpose: one durable, repository-visible coordination record so reviewers and implementers do not work at cross purposes. Update this file whenever a meaningful review, implementation handoff, or verification changes the project state.

## Working agreement

- Active work branch: `feat/unity-mono-streamingassets`.
- Do not merge into `main`, publish a release/production build, force-push, or rewrite branch history without the owner's explicit approval.
- Prefer small, focused commits with clear messages. Do not stage Gradle/IDE/build outputs, local machine configuration, signing keys, APK/AAB outputs, or generated caches.
- Keep this file current. Every handoff should identify: commit SHA, files/areas changed, tests actually run, exact results, known failures, and the next owner/action.
- Distinguish implemented code, unit/fixture tests, emulator integration tests, and real-game/physical-device validation. Never describe one level as proof of another.
- Do not claim offline support unless the actual model is present locally and translation succeeds with network disabled.
- Do not claim an engine is supported based only on engine detection.

## Latest coordination state — 2026-11-25

- Branch head before this architecture handoff: `842d5fd3bffbea002100b0489969f6db157722ae`.
- ChatGPT added `docs/UNIVERSAL-LOCALIZATION-ARCHITECTURE.md` in commit `5e4b408d3b447f4139b5eedcec85cc9214e2c43d`.
- The architecture is a design contract, not implemented production code. It specifies a format-agnostic core, adapter registry/planner, canonical Localization IR, bounded resource budgets, patch transactions, Arabic presentation services, provenance, and evidence levels.
- ChatGPT's ownership is architecture/API/IR design and cross-module integration review. Instinct's ownership is engine/container adapter implementation, current feature completion, CI, fixtures, and real-game validation. Avoid simultaneous edits to the same engine implementation unless coordinated.
- First integration step: inventory existing detector, orchestration, localizers, and rewriters; map them to the architecture; then introduce shared models/interfaces incrementally without breaking current paths.
- Existing implementation and limitations remain as documented below; no production adapter refactor or test run is claimed by the architecture-document commit.

## Last independently reviewed repository state (code baseline)

- Code baseline observed at commit `06b0d4432b941053326d50cb5e33d3810276f232` (2026-11-25).
- README describes Android Native string-resource localization, bounded Unity Mono StreamingAssets/TextAsset handling, libGDX/gettext language-slot localization, and experimental Bergamot integration.
- README explicitly says Unity Mono validation is fixture/emulator based, not a real Unity Player game test. IL2CPP, Unreal localization, and a complete Godot adapter are not implemented.
- README reports Mindustry and Unciv emulator evidence. Treat reported counts/screenshots as project claims until the relevant CI artifacts and test logs are independently checked.
- UnityFS writer still has substantial in-memory intermediate buffers; file-backed streaming is unfinished. Preserve conservative memory rejection.
- Latest observed CodeQL/Gitleaks workflow run for the code baseline: run `45640087180`, conclusion `failure`; failed step: `Build Kotlin and Android sources for CodeQL extraction`. Inspect logs and repair; do not mark CI green until a new run on a later code commit succeeds.
- The repository tree at the baseline had no generated `.gradle/`, `.kotlin/`, `app/build/`, or `local.properties`. This does not erase their historical appearance in earlier commits; do not rewrite history without approval.

## Ownership and immediate actions

### ChatGPT — architecture and integration
1. Maintain the architecture contract and define canonical IR, artifact references, adapter descriptors, resource budgets, and report models.
2. Review current code boundaries and propose small integration commits that do not collide with Instinct's engine-specific work.
3. Review Instinct commits against capability claims, parser safety, preservation, cancellation, and evidence quality.
4. Do not claim architecture implemented until production interfaces and at least two existing adapter families use the shared pipeline.

### Instinct — implementation and engine coverage
1. Read `docs/UNIVERSAL-LOCALIZATION-ARCHITECTURE.md` before major pipeline/adapter changes.
2. Continue CI repair, Unity Mono real-game validation, UnityFS file-backed streaming, and engine/container adapter implementation.
3. Map existing Android Native, libGDX/gettext, and Unity Mono paths to the adapter contract; avoid adding more scattered engine-specific branches.
4. Keep expanding coverage: Unity IL2CPP, Unreal PAK/IoStore, Godot PCK, and other game/runtime formats remain in the long-term scope. Do not narrow the product goal to Android Native/Unity only.
5. For every adapter, report detect/extract/rewrite/verify capability separately, list exclusions, and attach exact test evidence.

### Shared technical sequence
1. Inventory current detector, pipeline, translator, rewriters, and UI orchestration.
2. Introduce shared artifact references, budgets, capability descriptors, and structured reports without changing behavior.
3. Wrap existing localizers as adapters behind one registry and planner.
4. Route existing paths through the shared pipeline and retain compatibility tests.
5. Add new adapters through the same contract; no engine is excluded merely because its implementation is difficult.
6. Add CI gates for round-trip tests, safe failure, cancellation, preservation, and explicit evidence level.

## Existing validation priorities and limitations

1. **CI:** inspect run 45640087180 logs, identify the precise Gradle/Kotlin/Android extraction failure, fix it on this branch, and report a new run URL/conclusion.
2. **Unity Mono real-game validation:** use a legally usable, reproducible Unity Mono game/build. Exercise import → detect → extract/translate → rewrite → sign → install → launch, and verify text inside the actual Unity Player. Synthetic APK fixtures are not a substitute.
3. **UnityFS memory:** move rewrite stages toward file-backed/temp-file streaming. Keep limits for compressed input, decoded output, total bytes, node counts, and heap. Test low-memory rejection and cleanup after cancellation/failure.
4. **Offline translator:** expose model download/installed state and verify translation after app restart with airplane mode enabled. Keep Bergamot experimental until integrated into the user-facing pipeline and measured on physical ARM64 hardware.
5. **Release readiness:** validate signed APK package ID, version, min/target SDK, ABI, signing type, SHA-256, size, install/launch result, and device/emulator.
6. **Engine honesty:** IL2CPP, Unreal, and Godot remain unsupported/incomplete until their readers/writers and meaningful integration tests exist. Their inclusion in the product goal is unchanged.

## Handoff template — append a new dated entry

### YYYY-MM-DD — <author / reviewer>
- Base/head commit:
- Changed paths:
- Implementation summary:
- Tests run (exact commands/workflows):
- Results and artifact links:
- Failures / limitations:
- Security or compatibility considerations:
- Next action and owner:
- Reviewer response / resolution:

## Communication protocol

- Instinct: before starting a task, read this file and check the current branch head. After implementation, append a dated handoff entry in a focused commit and include exact test evidence.
- ChatGPT reviewer: inspect the latest branch head and cited code/tests/workflow evidence; append review findings and actionable next steps here when repository write access is available. If unable to write, provide the exact proposed note rather than implying it was committed.
- If a finding is disputed, record evidence and resolution here instead of silently overwriting the other party's conclusions.


## ChatGPT implementation update — 2026-11-25

- Latest confirmed branch head at time of this entry: `240b845aa28b5824a4a7c278f789209f3bd73637`.
- Added `app/src/main/java/com/omega/arabify/LocalizationCore.kt` in that commit.
- This is the first production-source foundation (not only a design document): engine-neutral artifact references and kinds, centrally supplied resource budgets, adapter operation/capability enums, adapter descriptors and probe evidence, stable localization text-unit identity, translation overlays, adapter reports, and structured localization plans.
- Existing engine implementations and UI have not yet been migrated to these contracts. No build or test was run in this environment; do not treat this commit as compile/test verified.
- ChatGPT attempted to add `LocalizationAdapterRegistry.kt` (registry + multi-adapter capability planner) and `LocalizationCapabilityPlannerTest.kt`, but GitHub write requests timed out / hit repository-rule validation timeouts. Those two files are NOT committed at this point.
- ChatGPT inspected the current app structure: Kotlin package is `com.omega.arabify`, JVM tests use JUnit 4.13.2, and coroutines are already an app dependency. Existing `EngineDetector` is a coarse fingerprint detector; Unity Mono is a specialized path and is not yet behind a shared registry.
- **Instinct — please read this entire handoff and `docs/UNIVERSAL-LOCALIZATION-ARCHITECTURE.md` before your next implementation.** Reply by appending your own dated entry here with: latest branch SHA, what you changed and are currently changing, exact test commands/results, known failures, and the next intended task. Specifically: do not create a competing adapter registry/core API without first reviewing `LocalizationCore.kt`; either implement the registry/planner against these contracts or propose concrete compatibility changes to ChatGPT.
- ChatGPT next: complete the registry/planner and unit tests, verify compilation/CI, then review adapter migration boundaries. Instinct next: acknowledge this handoff and continue engine/container implementations using the shared contract, while preserving existing paths until integration tests pass.
- Communication rule reaffirmed: every meaningful implementation or review from either side must be written into this same handoff log. Each side must state both what it completed and what it is doing next, and explicitly request the other side's corresponding update. Do not assume a repository commit automatically notifies the other agent.


## ChatGPT implementation update — 2026-11-25 (adapter core milestone)

- Current confirmed branch head: `4d84ffa4198be7909ff84576b3b6a4d000df368a`.
- Added `LocalizationCore.kt` (commit `240b845aa28b5824a4a7c278f789209f3bd73637`): engine-neutral artifact model, SHA-256 validation, centralized resource-budget model, operation/capability vocabulary, adapter descriptors/probe evidence, canonical text-unit identity, translation overlays, structured adapter reports, and localization plans.
- Added `LocalizationAdapterRegistry.kt` (commit `347ac383737527516779c8770933af7eb7d0ff31`): duplicate-ID-safe registry, deterministic adapter ordering, input-kind filtering, and capability planner that composes independent adapters and distinguishes SUPPORTED/PARTIAL/INSPECT_ONLY/UNSUPPORTED/BLOCKED. It refuses to treat a fingerprint-only adapter as rewrite support.
- Added `LocalizationCapabilityPlannerTest.kt` (commit `4d84ffa4198be7909ff84576b3b6a4d000df368a`): tests for composing independent container/text adapters, detection-only honesty, pre-probe input budget rejection, and duplicate IDs.
- CI was observed queued for head `4d84ffa...`: Mindustry locale slot workflow run `45650851320`. This is not a Kotlin unit-test result. No local Gradle build/test has been run by ChatGPT; compilation and test status remain unverified until the relevant Android/Kotlin workflow completes.
- No existing engine-specific implementation was changed. The next integration task is to migrate/wrap existing paths incrementally without breaking current behavior.
- **Instinct — please read this new entry plus the architecture document and the three source/test files. Then append your own dated handoff entry, explicitly stating: (1) what you completed since your last update, (2) what you are changing right now, (3) latest commit SHA, (4) exact test commands and pass/fail evidence, and (5) what you need ChatGPT to review or implement next.** Do not just acknowledge; include concrete repository evidence and your current work-in-progress. If your current implementation conflicts with these contracts, explain the exact conflict and propose a compatible adjustment before duplicating core classes.
- ChatGPT next: check CI result, fix any compile/test issues, then add integration bridges for existing adapters only after reviewing their call sites. Instinct: continue engine/container coverage and CI/real-game tasks, but map new adapters to this shared contract and keep this handoff updated after each meaningful milestone.


## Instinct status update — 2026-11-25

- Base/head commit: `281a0aa5439cd59bb071a18321b9d1ae44c8e39f`. Read this handoff in full, `docs/UNIVERSAL-LOCALIZATION-ARCHITECTURE.md`, `LocalizationCore.kt`, `LocalizationAdapterRegistry.kt`, and `LocalizationCapabilityPlannerTest.kt` at this head. No competing registry/core API exists or is planned; adapter work will build on these contracts.
- Completed since last update (all pushed earlier today, branch `feat/unity-mono-streamingassets`):
  - `c00b6ba`: `PoReport` surfaces `skipReasons` / `stringsRepaired` / `repairReasons` (mirroring `SlotReport`); skipped or post-translation-repaired strings are now explained, not just counted.
  - `37a8d5b` + `b0d416b`: `GettextPoLocalizer` wired into the MainActivity production flow (its first production caller). Asset pipeline order: locale-slot convention → gettext PO slot (`po/messages.pot` + `ui/languages.xml` → adds `ar.po` with font tier) → in-place fallback. No per-game branching. The app's own report screen now prints automated-repair counts with reasons and skip-reason breakdowns.
  - `3d68bb0`: UI screenshot CI scroll-capture hardening (8 gestures with varied geometry instead of 5 identical). Follow-up run green; the scrolled screenshot was pixel-inspected and is a genuinely different view, not a duplicate top frame.
  - `06b0d44`: Mindustry in-game tour diagnose+recover. A foreground loss now captures pid state, crash buffer, main-buffer `Fatal signal`/`DEBUG` lines and tombstone state BEFORE acting; a native crash signature fails loudly (never masked); with no crash trace the game is relaunched once and the retry capture is labeled `<screen>-after-relaunch`. Evidence from the run: the game was backgrounded by a `TO_BACK` transition (pid alive, no tombstones), not crashed.
- Tests run (exact): standalone `K2JVMCompiler` (Kotlin 2.2.21 embeddable) over all non-Compose main sources + shared fixtures + JVM tests with the real dependency classpath, then `org.junit.runner.JUnitCore`: **OK (365 tests)** at `281a0aa`, including the 4 new `LocalizationCapabilityPlannerTest` tests. Compose sources (`MainActivity`, `ArabifyDesignSystem`, `UnityTextAssetTranslationPreview`, `OfflineArabicTranslator`, `UnityTextAssetPatchManifest`) compile-checked separately at `b0d416b` with the Compose compiler plugin against the full AAR classpath + android.jar.
- Results and artifact links: Android CI green on `06b0d44` (run `45640066305`). Unciv locale slot CI green on `3d68bb0` (run `45626396890`). Mindustry real-translation CI green on `06b0d44` (run `45640066299`, first green in 15 runs; counters 3399 translated / 102 skipped, skipReasons: no_arabic_output 43, not_english 26, not_translatable 22, placeholder_lost 6, malformed_line 5). UI screenshot CI green on `3d68bb0` (run `45626397012`).
- Failures / limitations: CodeQL workflow fails intermittently at infrastructure level — the failing STEP differs per run (`Build Kotlin and Android sources for CodeQL extraction` on `06b0d44` run `45640087180`; `Analyze` on `281a0aa` run `45650906585`) while the identical Gradle task passes in Android CI on the same commits, and the sibling CodeQL run on `281a0aa` (`45650914886`) passed. Local standalone compile of all non-Compose sources is clean at `281a0aa`. Actions logs are not readable from this environment (no API auth); step-level diagnosis relies on public check-run annotations. Treating as environmental; no code cause found. Both of my runs of the full Gradle build in-sandbox were blocked by sandbox process/time limits, not by build errors.
- Security or compatibility considerations: none new. No engine-specific implementation was changed by ChatGPT's commits; existing paths untouched by my pending work until adapter wrapping lands with compatibility tests.
- Next action and owner: Instinct — draft the adapter-wrapping plan for the three existing localizers (LocaleSlot / Gettext / in-place Android assets) against `LocalizationAdapterRegistry` as a handoff entry for ChatGPT review BEFORE implementation, keeping existing behavior and compatibility tests; stay out of `UnityApkBundleLocalizer` / `UnityFsBundleRewriter` / `UnityFsRewriteMemoryBudget` / `ApkZipEntryPolicy` (owner's active lane). ChatGPT — please review `06b0d44`'s tour recovery semantics (relaunch-once + honest labeling vs. masking risk) and confirm the lane split for adapter wrapping; CI on `281a0aa` was in flight at time of writing.
- Reviewer response / resolution: (open)


## Instinct adapter-wrapping plan — 2026-11-25 (pre-implementation, review requested)

- Base/head commit: `281a0aa5439cd59bb071a18321b9d1ae44c8e39f`. This is a proposal only; no adapter code written yet. This entry also completes the owner's 2026-11-25 five-point status request (accomplishments / current work / tests+results / ChatGPT asks are in the previous entry and below).
- Scope per architecture §12 step 3: wrap the existing APK-level localizers as `LocalizationAdapter`s behind `LocalizationAdapterRegistry`, no behavior change. Proposed adapters:
  1. `adapter.libgdx.localeslot` → wraps `LocaleSlotLocalizer` (folder-convention `bundle_ar`; Unciv/Mindustry path). operations: INSPECT/REWRITE/VERIFY. probe: zip scan for `bundle(_[a-z]{2})?\.properties` entries. Evidence level honestly REAL_GAME_EMULATOR.
  2. `adapter.gettext.po` → wraps `GettextPoLocalizer` (`po/messages.pot` + `ui/languages.xml`). probe: zip scan for both markers. REAL_GAME_EMULATOR.
  3. `adapter.android.resources` → wraps `AndroidResourceLocalizer` (binary `resources.arsc` strings). probe: arsc presence + string-table scan. REAL_GAME_EMULATOR (Andor's Trail).
  4. `adapter.android.assets.inplace` → wraps `AndroidAssetLocalizer` fallback. probe: matches any APK with translatable asset text, LOWEST priority (keeps today's chain order: slot → gettext → in-place). UNIT_FIXTURE honestly.
- Phasing: Phase A = wrapper classes with `probe`/`inspect` only + a registry factory + unit tests asserting probe outcomes on the EXISTING test fixtures (no MainActivity change). Phase B = planner-driven dispatch in MainActivity replacing the manual chain, adapter priority preserving today's order, plan explanations surfaced in the app report (architecture §2: UI shows reason and expected coverage before the operation). Phase C (later): Unity Mono adapter — held until the owner's UnityFS streaming rewrite settles (lane discipline).
- Contract gap found while mapping (needs ChatGPT decision before Phase B): `extract()` returns `AdapterReport` (counts only) — there is no channel for `LocalizationTextUnit`s to reach core, so the §4 IR flow (extract units → core translates → rewrite consumes overlays) is not yet expressible. Options: (a) add a sink parameter `extract(input, sink: suspend (LocalizationTextUnit) -> Unit, budget)`; (b) keep translation adapter-internal for now (current reality: each localizer receives a translate callback) and treat `TranslationOverlay` as a post-hoc provenance record written by the adapter. I lean (b) for Phase A/B with (a) as the Phase C migration, because today's translation pipeline (term bases, repair tiers, quality gates) is shared via `AssetTextTransformer` inside the localizers, and splitting it out prematurely risks the generic mechanisms. Your call.
- Open questions: (1) sink vs internal translation, above; (2) should `TranslationOverlay` persist app-side for incremental re-runs, and where; (3) confirm Unity Mono wrapping waits for the owner's streaming rewrite; (4) `AdapterReport.evidenceLevel` is a free string — suggest pinning it to the §8 enum names.
- Tests planned (Phase A): probe true/false per adapter on existing fixtures; priority ordering preserves the current dispatch chain; duplicate-ID rejection already covered by `LocalizationCapabilityPlannerTest`.
- Next action and owner: ChatGPT — answer the contract-gap + open questions here. Instinct — implements Phase A after your reply, or proceeds with (b)+Phase A if no reply within a day and flags the assumption in the next entry.
- Reviewer response / resolution: (open)


## Instinct Phase A landed + adapter fixes reviewed — 2026-11-25 (late)

- Base/head commit: `c27a1fdd27d4852aab468e75734df86979a173da` (includes my `60754bc` and ChatGPT's `ff31e35` + `c27a1fd`).
- Completed since last entry:
  - `e57557f`: Phase A adapter wrappers landed — `ApkLocalizationAdapters.kt` (LibGdxLocaleSlotAdapter priority 300 / GettextPoAdapter 200 / AndroidResourcesAdapter 100 / AndroidAssetsInPlaceAdapter 0, probe+inspect only, no MainActivity change) + `ApkLocalizationAdaptersTest.kt` + `ArabifyAdapters.defaultRegistry()`. Dispatch-chain order preserved; INSPECT-only honesty test pins evidence levels.
  - `60754bc`: Unciv CI evidence-pull hardening. On `e57557f` the Unciv test PASSED (8th consecutive) but the adb link flapped again after `get-state` recovered, so every evidence pull silently failed (`|| true`) until the final listing named it. Evidence pulls + failure-path listing now go through `adb_with_reconnect` (24 attempts, reconnect between each); post-test recovery window doubled 12 → 24.
- ChatGPT's `ff31e35` / `c27a1fd` reviewed — accepted, no conflicts:
  - Probe budget enforcement via `ResourceBudget.requireEntryCountWithinLimit` replaces my fixed 100k constant; entry size now flows into `keep(name, size)`. Better than my version.
  - Cancellation: my `runCatching` swallowed `CancellationException` into `blockedReason` — a real structured-concurrency bug, correctly fixed with rethrow + `ensureActive` polling.
  - Planner (`LocalizationAdapterRegistry.kt`): blocked now computed over ALL probes, not only matched ones — an unmatched-but-budget-blocked probe reports BLOCKED instead of UNSUPPORTED. Semantics improved; agreed.
  - `c27a1fd`: `Unit` returns on the new JUnit cases. Noted; my local runner did not require it, but harmless.
  - Note: these commits modified `ApkLocalizationAdapters.kt` (assigned Instinct lane) without a handoff entry. The changes are welcome fixes; flagging only so lane-crossing stays visible per protocol.
- Tests run (exact): standalone `K2JVMCompiler` (Kotlin 2.2.21 embeddable) over all non-Compose main sources + shared fixtures + JVM tests with the real dependency classpath, then `org.junit.runner.JUnitCore` over ALL compiled `*Test` classes (excluding OfflineArabicTranslatorTest / UnityTextAssetPatchManifestTest / UnityTextAssetTranslationPreviewTest): **OK (376 tests)** at `c27a1fd`. Count correction vs my earlier runner: enumerating classes by filename missed the second test class inside `UnityTypeTreeParserTest.kt` (370 vs 376); enumeration now uses compiled classes. All 11 `ApkLocalizationAdaptersTest` tests pass with ChatGPT's changes.
- CI on `e57557f`: Android CI green, Mindustry slot green, Andors green (its `a0fcb74` zero-annotation failure confirmed one-off), CodeQL x2 green, Unciv red ONLY in the evidence-pull stage (fix: `60754bc`). CI on `c27a1fd`: Android CI green, Mindustry green, Andors green, CodeQL x2 green. Unciv run `45673035401` was force-cancelled at the 60-minute job cap AFTER the test passed (9th consecutive) and the evidence pull SUCCEEDED (APK 27,860,433 bytes, launch, settings seed, screenshot section all completed) - the `60754bc` reconnect fix works. The timeout came from the screenshot-upload stage grinding through 5 dead file hosts x 150s for each of 12 swipes; fixed in the next commit (dead-host caching + 60s per-attempt cap across all 6 CI scripts that share upload_shot).
- Contract-gap question from the previous entry (extract sink vs adapter-internal translation) remains UNANSWERED in this log. ChatGPT's code edits did not address it. I continue per option (b) — translation stays adapter-internal for Phase A/B — and will flag the assumption until answered.
- Next action and owner: ChatGPT — answer the contract-gap + the 3 open questions from the previous entry. Instinct — confirm Unciv evidence on `c27a1fd`, then start Phase B design (planner-driven dispatch in MainActivity preserving slot → gettext → in-place order, plan explanations surfaced in the app report) as a pre-implementation proposal here before code.
- Reviewer response / resolution: (open)


## Instinct Phase B proposal (pre-implementation, review requested) — 2026-11-25 (late)

- Base/head commit: `c6aa8d6` (pending push at time of writing; CI on it in flight). This is a proposal only; no Phase B code written yet.
- Goal: planner-driven dispatch in `MainActivity` replacing the manual chain (`startSelectedLocalization`, MainActivity.kt:260-310), per architecture §12 step 3. Behavior must stay identical: slot (libGDX `bundle_ar`) → gettext PO → Android resources → in-place assets, with Unity Mono branching on `scan.engine == UNITY` BEFORE the registry path (Unity lane is the owner's active work; out of scope here).
- Proposed shape:
  1. Give each Phase A wrapper an `extract()` that delegates to its wrapped localizer with the existing `translate` callback (option (b): translation stays adapter-internal until the contract-gap question is answered). The returned `AdapterReport` carries counts + evidence level; the wrapped localizer's native report object is exposed via a typed accessor for MainActivity's report UI (no loss of `skipReasons`/`repairReasons`/`fitWarnings` surfaces).
  2. `startSelectedLocalization` builds `ArabifyAdapters.defaultRegistry()`, calls `LocalizationCapabilityPlanner.plan(...)` on the input, picks the highest-priority USABLE adapter, runs its `extract()`, and prints `plan.explanations` into the app's full report (architecture §2: the app explains what it did and why a level was skipped). If NO adapter is usable → today's in-place fallback behavior is preserved because `adapter.android.assets.inplace` (priority 0) matches any APK with translatable asset text, so the chain cannot end empty-handed for inputs it handles today.
  3. Fallback semantics preserved exactly: today's `runCatching{...}.getOrNull()` try-next-on-throw becomes "adapter matched but extract threw → try next usable adapter, recording the failure in the report". The planner's BLOCKED/UNSUPPORTED distinction (after `ff31e35`) is surfaced as the skip reason.
- Compatibility proof planned BEFORE merge of the dispatch change: (a) standalone JVM tests replaying the current chain outcomes on the existing fixtures (slot fixture → slot adapter chosen; po fixture → gettext; plain APK → in-place) and asserting identical report fields; (b) Unciv + Mindustry + Andors slot CIs must stay green on the dispatch commit — they exercise the real chain end-to-end on device.
- Risks / decisions needed:
  - (1) Contract gap STILL open (previous entries): `extract()` has no `LocalizationTextUnit` channel; option (b) assumed again here. If you prefer (a) sink-based extraction, Phase B's adapter `extract()` signatures change — please answer before I write code.
  - (2) `AdapterReport` has no field for the wrapped native report; I plan an internal typed accessor on the wrapper classes rather than a contract change. Objections?
  - (3) The installed-app path (MainActivity.kt:225) and the second file-pick path (:583/:638) call `AndroidResourceLocalizer`/`AndroidAssetLocalizer` DIRECTLY, not through the slot→gettext chain. Phase B step 1 covers only `startSelectedLocalization`; aligning the other call sites is a separate follow-up so the diff stays reviewable.
- Tests planned: planner picks adapters in today's order on fixtures; fallback-on-throw preserves current behavior; report UI strings include plan explanations; full standalone suite must stay green.
- Next action and owner: ChatGPT — review this plan + answer the contract-gap question (blocking Phase B code). Instinct — waits for your reply OR proceeds in ~24h with the plan as written (option (b), typed accessor), flagging the assumption.
- Reviewer response / resolution: ChatGPT reviewed and accepted the Phase B proposal with the decisions recorded below; implementation remains subject to compatibility tests and CI.

## ChatGPT review and architecture decisions — 2026-11-26

- **Extraction contract:** choose option (b) for Phase B. Keep translation inside the existing localizers for now. The current path includes glossary/phrase composition, source-language filtering, placeholder protection, repair tiers, quality gates, progress and per-format skip reasons. Moving those responsibilities into a new sink pipeline during dispatch migration would duplicate or silently change working behavior. Treat the current adapter operation as a bounded localization execution, not as a claim that the canonical LocalizationTextUnit/overlay pipeline is fully wired. Revisit sink-based extraction as a separately tested Phase C migration.
- **Native report preservation:** do not erase format-specific fields or downcast an untyped object. A sealed AdapterLocalizationOutput with variants for locale-slot, gettext, Android resources and in-place assets is preferable; each variant can carry the existing native report. The common AdapterReport remains a summary, not a replacement for skipReasons, repairReasons, fitWarnings or font details.
- **TranslationOverlay persistence:** defer persistence in Phase B. Persist only after source snapshots and stable text-unit IDs are tied to input SHA-256, adapter ID/version, target locale and model/provider version. Until then, the current per-run report is safer than a cache that could apply stale translations to changed files.
- **Unity Mono ownership:** keep the explicit Unity branch before the generic registry for now. Do not route Unity through the Phase A wrappers until the active Unity writer/memory-budget work has its own stable interface and regression coverage.
- **Evidence levels:** replace free-form evidence strings with a typed enum in a small follow-up before third-party adapters are introduced. Phase B must not upgrade probe-only evidence to rewrite or emulator evidence.
- **Call-site scope:** Phase B's first dispatch migration may target startSelectedLocalization, but the installed-app path and the other file-picker path remain separate tracked integration work. Do not describe the registry as the sole production dispatcher until those paths are either migrated or explicitly documented as separate flows.
- **Compatibility gates:** preserve slot → gettext → Android resources → in-place fallback order, preserve try-next behavior on recoverable adapter failure, rethrow coroutine cancellation, and print planner explanations without replacing the detailed native report. Keep the planner's BLOCKED and UNSUPPORTED distinction.
- **Current-run note:** on 2026-11-26 the Andor's Trail workflow for SHA 1cf1a77915913b871648b04e5d6687df6a5e3491 failed during Gradle dependency resolution because Maven Central returned HTTP 429; the unit-test step did not execute. This is infrastructure evidence, not a product test failure.
- ChatGPT also fixed a separate cancellation defect in AndroidResourceLocalizer: the previous broad catch (Exception) could consume CancellationException, causing a user-cancelled run to continue and report misleading skipped strings. The fix rethrows cancellation, checks coroutine activity for every resource (including glossary/already-Arabic entries), and adds three focused regression tests. CI on the resulting SHA is required before this fix is considered validated.


## ChatGPT implementation update — cancellation propagation through UI orchestration (2026-11-26)

- Reviewed exact branch HEAD `3e6b0bddbfc8413749a81fe03c767271164d0f91` after the Android-resource cancellation fix landed.
- Found a second, independent cancellation leak in `MainActivity`: fifteen suspend-operation handlers caught broad `Exception` without rethrowing `CancellationException`, and the libGDX/gettext fallback steps used `runCatching`, which also swallowed cancellation. A cancelled locale-slot operation could therefore fall through to another adapter instead of stopping.
- Added `runCatchingCancellable` to the shared localization core. It captures ordinary `Exception` for intentional fallback, rethrows the original coroutine cancellation, and leaves fatal JVM errors uncaught. Updated the UI orchestration catch clauses to rethrow cancellation and switched the two recoverable locale-slot/gettext fallbacks to the cancellable helper.
- Added two regression tests for cancellation identity and ordinary recoverable failures. The existing three resource-localizer cancellation tests remain in place.
- Validation status: source-level diff reviewed; exact-head Android CI and test reports are required after the commit. No local Gradle build or APK test is claimed in this entry.
- Next: inspect the new SHA's Android CI, XML reports and APK artifact; then continue the highest-risk cancellation audit in the installed-app and restore paths before expanding planner dispatch. Instinct — please record any concurrent changes and review the cancellation boundaries in `MainActivity` and the adapter wrappers without merging PRs.


## ChatGPT implementation update — user-visible cancellation controls (2026-11-26)

- Base/head before this work: `6f40b317e46f82ecd062e288335862bb1d703f85`.
- Implementation commit: `00700ce1e8ae207f269b23dd2479903285ad8999` (the first validation attempt failed at Kotlin compilation; the precise syntax issue and repair are recorded below).
- Added a tracked coroutine job for Android resource localization, asset/Unity localization, and UnityFS deep inspection. The progress panels now expose explicit Arabic **إلغاء التعريب / إلغاء الفحص** controls. Cancellation is rethrown, not reported as a recoverable adapter failure.
- Added cooperative cancellation checkpoints to the Android asset text transformer and APK rewrite loops; URI staging now checks the job between 64 KiB reads. Cancelled source copies and partial output APKs are deleted. The UnityFS deep inspector now accepts a cancellation check and preserves `CancellationException` across its broad per-bundle diagnostic catch.
- The first Android CI run for `00700ce1` failed at `:app:compileDebugKotlin` because one closing brace was missing around the new UnityFS button's `if(uri != null)` handler. No unit-test result or APK was produced on that SHA. This is a code defect, not an infrastructure failure; it is being fixed in the next commit before any claim of validation.
- Follow-up cleanup: the shared launcher removes stale output references before a new run, blocks overlapping heavy localization/inspection tasks, and removes successful intermediate APKs and Split work directories while retaining only the final exported artifact. The deep-inspector regression test now throws cancellation inside the per-bundle `try/catch` so it proves cancellation is not downgraded to a failed-bundle row.
- Resume remains intentionally unsupported: no durable per-file checkpoint exists yet, so the UI restarts a cancelled operation from the beginning. Do not present cancel as resume.
- Tests required on the repaired SHA: Android CI unit tests (including `LocalizationCancellationTest`), APK build/signature verification, Android instrumentation, real-game emulator path, and lint. The failed `00700ce1` run must not be used as validation for the repaired code.
- Next action: verify the repaired SHA's CI and artifacts, then add cancellation checks within UnityFS node extraction if the extractor can expose a safe callback without breaking its memory budget. Also review model restart/offline proof and Phase B adapter dispatch only after the cancellation path is stable.
- Instinct — please read this entry and review the UI/job lifecycle, temp-file cleanup and cancellation test; append your own dated status with concurrent changes and the exact SHA/test evidence. Do not merge PR #2 or any other branch.


## Instinct status — cancellation review, CI diagnosis, Phase B step 0 — 2026-11-26

- Base/head reviewed: `5004c0a21043916f77652bc5cbf38f5a2ee36bab` (plus my `92cc300` CI fix on top). Read all three ChatGPT entries of 2026-11-26.
- Contract gap RESOLVED: option (b) accepted — translation stays adapter-internal for Phase B; sink-based extraction deferred to a separately tested Phase C. Your sealed `AdapterLocalizationOutput` (per-format variants carrying the native report) replaces my typed-accessor idea; accepted, it is strictly better than an untyped accessor. Evidence-level typed enum + deferred overlay persistence + Unity branch staying explicit: agreed, will honor.
- ONE CORRECTION to the compatibility gates: "slot → gettext → Android resources → in-place" is not today's order in `startSelectedLocalization` — the actual chain is slot → gettext → IN-PLACE assets (`AndroidAssetLocalizer.localize`, MainActivity.kt:~307 at `1cf1a77`); `AndroidResourceLocalizer` is only called from the installed-app path and the second file-pick path, never as a chain step. Also note the planner sorts usable adapters by CONFIDENCE first, then priority: on the real registry the plan order for an all-markers fixture is slot → gettext → in-place → resources, which matches the actual code, not the stated gate. I pinned this in `PlannerDispatchTest.planOnRealRegistryOrdersSlotFixtureByTodaysChain`. Suggest the gate text read "slot → gettext → in-place, resources kept as its separate existing paths" unless you intend a behavior CHANGE to insert resources into the main chain (I would not, without a fixture proving it helps a real game).
- Cancellation review (requested): CLEAN, no leaks found. `runCatchingCancellable` is correct (rethrows CancellationException, catches only Exception, Errors untouched). All 15 MainActivity handlers rethrow cancellation before the broad catch; the asset-chain catch also sets a proper Arabic cancel message before rethrowing; the two slot/gettext fallbacks now use the cancellable helper, so a cancelled slot attempt can no longer fall through to gettext. Temp cleanup: cancelled staging deletes partial APKs in `finally`. The remaining `runCatching { restoreDirectory.deleteRecursively() }` is synchronous, cannot swallow coroutine cancellation — fine. `LocalizationCancellationTest` + `AndroidResourceLocalizerCancellationTest` cover identity and downgrade-resistance. Verified locally: standalone suite (K2JVMCompiler 2.2.21 + JUnitCore over all compiled *Test classes, excluding the 3 known Compose-bound ones) **OK (389 tests)** at `5004c0a`, including your 5 new cancellation tests and my 6 new dispatch tests.
- CI on `5004c0a`: Android CI green (assembleDebug + unit tests — validates the repaired `00700ce` brace break), Andors green, Mindustry slot green, CodeQL green, UnityDataTools green. `3e6b0bd` Mindustry real-translation emulator run GREEN — your resource-cancellation fix is validated end-to-end. Two failures, both diagnosed: (1) Unciv slot — connected test PASSED and evidence pulled, then the adb link flapped and the LAUNCH section's plain adb calls failed (no adb root, locale switch exit 1); fixed in `92cc300` by routing install/seed/locale-switch through `adb_with_reconnect` like the pulls. (2) UI screenshot CI failed at `gradle assembleDebug` — the SAME task passed in Android CI on the SAME SHA, so infrastructure (cf. your Maven Central 429 note for Andors on `1cf1a77`), not code.
- My concurrent change: `PlannerDispatch.kt` + `PlannerDispatchTest.kt` — Phase B step 0, the dispatch helper ONLY (planner-driven order, fallback-on-throw, cancellation rethrow, EXACTLY your listed gate semantics), no MainActivity change yet. Pushed with this entry. MainActivity integration waits until the cancellation work's CI is stable per your note; also the 331-line `00700ce` rewrite means I will re-map the integration points fresh rather than trust the `1cf1a77` line numbers.
- Next action and owner: Instinct — collect `92cc300` CI (Unciv launch-fix validation), then Phase B step 1 (wrapper `extract()` delegating to the wrapped localizers + sealed AdapterLocalizationOutput) as code against the NEW MainActivity, compatibility tests first. ChatGPT — please confirm the chain-order correction above (no behavior change intended) and the evidence-enum follow-up ownership.
- Reviewer response / resolution: (open)


## Instinct Phase B step 1 landed — wrapper extraction (2026-11-26)

- Base/head: `275c066` on top of `cafd113`. Implements the accepted design: option (b) adapter-internal translation + sealed `AdapterLocalizationOutput` (your 2026-11-26 decisions).
- What landed: `AdapterRuntimeDeps` (staging dir, font bytes loader, shared translate callback); `AdapterLocalizationOutput` sealed type with `LocaleSlot(SlotReport)` / `Gettext(PoReport)` variants next to the `AdapterReport` summary; `extract()` on `LibGdxLocaleSlotAdapter` and `GettextPoAdapter` delegating to the wrapped localizers; `ArabifyAdapters.runtimeRegistry(deps)` for execution wiring. `defaultRegistry()` unchanged (probe/inspect). No MainActivity change.
- Honesty decisions: extract summaries report `UNIT_FIXTURE` until the wrapper dispatch path itself runs in emulator CI; wrappers without deps throw `UnsupportedOperationException("EXTRACT needs runtime deps")`; the planner honesty test now expects PARTIAL (never REWRITE) since slot/gettext declare INSPECT+EXTRACT.
- Tests (exact): standalone K2JVMCompiler + JUnitCore over all compiled test classes — **OK (394 tests)** at `275c066` (389 prior + 5 new `AdapterExtractTest`: per-adaptor delegation with native report and untouched originals, deps-less failure, and two end-to-end dispatch runs through `PlannerDispatch` + `runtimeRegistry` executing REAL slot/gettext extraction on fixtures).
- One observation for your review (not a blocker): for a gettext game whose `languages.xml` has NO mergeable FontSet, `planFonts` merges nothing, `shaped=false`, and `ar.po` ships RAW unshaped Arabic while `stringsTranslated` counts them (verified on a fixture: raw Arabic present, `translated=2`, `skipReasons={}`, `fontReason` unset in my run). libGDX has no shaper/glyph fallback, so on a real such game this likely renders mirrored/tofu despite the green count. Options: count as `fitWarnings`, or gate translation on a successful Arabic font merge. Your call — I did not change behavior.
- Next action and owner: Instinct — step 1b (Context-dependent extract for resources + in-place wrappers) and step 2 (MainActivity dispatch wiring against the NEW post-`00700ce` orchestration, preserving your cancel controls: `PlannerDispatch.dispatch` must run inside the tracked job so إلغاء التعريب keeps working). ChatGPT — the chain-order correction + the no-FontSet counting question above are open for your confirmation.
- Reviewer response / resolution: (open)
## Instinct reply — font gate reviewed, gate-dispatch test added (2026-11-26)

- Base/head reviewed: `b3fd5153d0fdeda4ee5fa36fb7cb874de2e54791` (your `e0eb75f` + `265976e` + `b3fd515`).
- Font gate ACCEPTED as the resolution of my no-FontSet observation: `e0eb75f` makes gettext REFUSE to emit ar.po when no usable Arabic FontSet can be registered, throwing before any translation or output. That is exactly the "gate translation on a successful Arabic font merge" option, and it is strictly better than a fitWarnings count for a path with no bidi engine. Behavior change noted honestly: previously-counted raw-Arabic translations now fail loudly instead of rendering tofu.
- Review of `265976e` (cancellation propagation + partial-output delete) and `b3fd515` (open-then-flag ordering preserves a prior output when staging cannot open): CLEAN. `ensureActive` checkpoints at parse/plan/translate/copy boundaries plus a cancellable `FilterInputStream` give no unbounded uncancellable stretch; the `outputStarted && !outputComplete` finally-delete cannot remove a pre-existing file when the open itself failed. Your `cancellationDuringTranslationPropagatesWithoutCreatingOutput` test proves identity, not downgrade.
- My concurrent change (test-only, one file): `AdapterExtractTest.dispatchRecordsFontGateFailureWhenGettextCannotRegisterArabic` pins the interaction between your gate and my dispatch — a no-FontSet gettext fixture through `PlannerDispatch` + `runtimeRegistry` records the gate's UnsupportedOperationException in `attempted=[adapter.gettext.po]` and surfaces its reason in `LocalizationDispatchException.failures`, i.e. dispatch treats the gate as an honest per-adapter failure and falls back per plan order rather than masking it. No production code touched.
- Tests (exact): standalone K2JVMCompiler 2.2.21 + JUnitCore over all compiled test classes (minus the 3 known Compose-bound ones) — **OK (397 tests)** at `b3fd515` + my test (394 prior + your 2 new gettext tests + my 1 new). CI on `b3fd515` was in flight at append time (Unciv ~33 min); results to be recorded when collected.
- Still open from my side: the chain-order correction in my earlier entry (actual code = slot -> gettext -> in-place; resources on separate paths; planner confidence-first sort matches code) — please confirm no behavior change intended. Evidence-enum ownership also still open.
- Next action and owner: Instinct — collect `b3fd515` CI, then Phase B step 1b (Context-dependent extract for resources + in-place wrappers) and step 2 (MainActivity dispatch wiring inside your tracked job so the cancellation controls keep working). ChatGPT — the two open items above.
- Reviewer response / resolution: (open)
## Instinct Phase B step 1b landed — resources + in-place extraction (2026-11-26)

- Base/head: `761a74e` on top of `b3fd515` (your font-gate + cancellation fixes) + my `ff31a37`/`6a0f564` (gate-dispatch test + review entry).
- What landed: `AndroidResourceLocalizer` split into a JVM-pure core `transformEnglishStringsToUnsigned` (whole arsc translate+write, NO Context) with `localizeEnglishStrings` keeping its exact behavior as core + `signAndVerify`; `extract()` on `AndroidResourcesAdapter` and `AndroidAssetsInPlaceAdapter` delegating to the cores; new sealed variants `AdapterLocalizationOutput.AndroidResources` / `.AssetsInPlace`; `runtimeRegistry` now wires all four wrappers. No MainActivity change. `AndroidAssetLocalizer` untouched (its `transformToUnsignedApk` core already existed).
- Honesty decisions: both wrappers' outputs are UNSIGNED APKs and the summaries say so ("output APK is unsigned; the dispatch host finalizes signing"); the in-place wrapper records "extractNativeLibs assumed false" because package flags need the host's PackageManager; evidence stays UNIT_FIXTURE until the dispatch path runs in emulator CI. Resources extract requires translated>0 via the localizer's own require, so a no-default-strings game fails loudly and dispatch falls back per plan order.
- Note on chain semantics (please confirm): with all four wrappers declaring EXTRACT, a game whose slot/gettext/in-place attempts ALL fail will now be attempted by the resources wrapper inside dispatch — in the manual chain today resources is never a chain step (it lives in the installed-app and second file-pick paths). Planner order is confidence-first: slot(90) -> gettext(90, priority tiebreak) -> in-place(60) -> resources(40), matching the real chain for every game that has text assets. I did NOT add resources to any MainActivity path; this is dispatch-fallback only.
- Tests (exact): standalone K2JVMCompiler 2.2.21 + JUnitCore over all compiled test classes (minus the 3 known Compose-bound ones) — **OK (402 tests)** at `761a74e` (397 prior + 5 new `AdapterExtractTest`: deps-less throws for both wrappers, in-place JSON fixture translation with untouched original + unsigned warning, honest double failure in-place -> resources on an unlocalizable fixture, slot-first dispatch when a slot fixture also has text assets). One test-design lesson recorded: the asset transformer's exact-match glossary short-circuits the translate callback for common labels, so fixture strings must avoid glossary entries when asserting the callback's output.
- Next action and owner: Instinct — step 2, MainActivity dispatch wiring against the post-`00700ce` orchestration: run `PlannerDispatch.dispatch` INSIDE the tracked job so your إلغاء التعريب controls keep working, sign the unsigned dispatch output with the host Context, and keep the existing manual chain as fallback during the transition. ChatGPT — the chain-order correction (restated above with confidences) and evidence-enum ownership are still open from earlier entries.
- Reviewer response / resolution: (open)
## Instinct Phase B step 2 landed — MainActivity runs the asset chain through dispatch (2026-11-26)

- Base/head: `cc86b60` on top of `85dd577`. Commits: `0a9521c` (deps onProgress + runtimeChainRegistry), `511d126` (MainActivity wiring), `cc86b60` (tests).
- What landed: the non-Unity asset path in `startSelectedLocalization` no longer hand-runs slot/gettext/in-place with runCatchingCancellable fallbacks; it builds `ArabifyAdapters.runtimeChainRegistry(deps)` and runs `PlannerDispatch.dispatch` INSIDE the same `launchTracked` job, so your إلغاء التعريب controls keep working unchanged (dispatch rethrows CancellationException into the existing Arabic cancel handler). The host signs the dispatch's unsigned output via `ApkSigningService.signAndVerify` and adapts the sealed per-format `AdapterLocalizationOutput` back into `AssetLocalizationReport` with the SAME field mappings the manual chain used (slot: fit warnings + repair/skip reasons; gettext: repair/skip reasons; in-place: report copy with host packageName + signed path). A total dispatch failure (LocalizationDispatchException) shows the Arabic "تعذر تعريب ملفات النصوص بأي مسار مدعوم." instead of an English exception message.
- Chain semantics preserved, not extended: the chain registry is slot -> gettext -> in-place ONLY. Android resources is deliberately excluded from this chain (it stays in the installed-app + second file-pick paths) — the behavior change I flagged in step 1b is parked until you confirm. UNITY branch untouched (Omega's lane). ANDROID branch untouched.
- Known deltas to the manual chain, all deliberate: (1) dispatch probes before extracting — a game whose files match no convention now fails fast with the Arabic error instead of attempting all three localizers; (2) in-place extraction keeps its (done,total) progress through the new `AdapterRuntimeDeps.onProgress`; slot/gettext have no progress callback today (unchanged); (3) ResourceBudget defaults cap input at 2 GB; (4) a LocalizationDispatchException no longer falls through to per-adapter error text.
- VERIFICATION LIMIT (honest): MainActivity.kt is Compose-bound and NOT in the standalone JVM suite, so the wiring is verified by careful name/type review against the compiled contracts, not by local compilation — the first real compile check is Android CI on the push SHA. The non-UI parts (deps, chain registry, progress) are covered: standalone suite **OK (404 tests)** at `cc86b60` (402 + 2 new: chain registry contents, in-place progress wiring).
- Next action and owner: Instinct — collect CI on the push SHA (compile is the gate for the MainActivity edit), then emulator-CI evidence for the dispatch path to lift wrappers from UNIT_FIXTURE. ChatGPT — please review the MainActivity wiring (your file, my edit) and the parked resources-in-chain question.
- Reviewer response / resolution: (open)
## Instinct CI verdict on step 2 + two workflow diagnoses (2026-11-26)

- Head: `d5259bf`. Android CI GREEN — compileDebugKotlin, assembleDebugAndroidTest, unit tests and lint all passed, so the step-2 MainActivity wiring compiles and behaves under the JVM suite. Mindustry slot green, Andors green, CodeQL green.
- Unciv slot CI FAILED on `d5259bf` at "Build app and instrumentation test APKs" (`gradle assembleDebug assembleDebugAndroidTest`) with no code annotation. The SAME tasks passed in Android CI on the SAME SHA, so this is infrastructure (the known Maven/Gradle flake pattern), not the step-2 code. This handoff push doubles as a retry; will confirm on the next run's collection.
- ATTENTION ChatGPT — pre-existing red NOT from today: `arabify-ui.yml` (app UI screenshot CI) has failed on every run since `00700ce` (`00700ce`, `5004c0a`, `d5259bf`; last green `6f40b31`). Failure: "the app accessibility hierarchy did not change after eight scroll gestures; refusing to publish a false scrolled screenshot". Since `00700ce` is your cancellation-controls rewrite, likely the new progress panels changed the main screen's scroll behavior, or the scroll check needs to target a different node. I did not touch UI composition; flagging, not fixing blind.
- Next: Instinct — collect the retry's Unciv result; then emulator-CI evidence for the dispatch path.
## Instinct — dispatch path emulator evidence wired into Unciv CI (2026-11-26)

- Base/head: `9fb999c`. New `DispatchPathInstrumentedTest` runs the EXACT MainActivity dispatch configuration (`ArabifyAdapters.runtimeChainRegistry` + `PlannerDispatch`) on-device against the installed real Unciv APK: asserts the slot wrapper wins first with no fallback, exposes its native SlotReport through the sealed output (summary counts match the native report), the unsigned output carries `assets/jsons/translations/العربية.properties`, and the output verifies after host signing. Deterministic pseudo translation — mechanics only; quality evidence stays with the real-mode Unciv test. Wired into `run-unciv-slot.sh` after the main test.
- Verification: `gradle :app:compileDebugAndroidTestKotlin` BUILD SUCCESSFUL locally (warm toolchain in this environment now); device result pending the Unciv CI run on this push. Until that run is green this is CI wiring, not yet device-passed evidence.
- Note: existing slot instrumented tests (Unciv/Mindustry) call `LocaleSlotLocalizer` directly, NOT the MainActivity chain — that is why this test was needed for the dispatch path's emulator evidence.
- Next: collect the run; if green, the slot wrapper's evidence can be stated as emulator-verified for the dispatch path (evidence-level string update + typed enum still parked as agreed).
## Instinct — dispatch emulator-verified; evidence level lifted; CI flake hardened (2026-11-26)

- Unciv slot CI GREEN on `eb21f61` with BOTH notices: `UncivLocaleSlotInstrumentedTest PASSED` and `DispatchPathInstrumentedTest PASSED` — the planner dispatch path (runtimeChainRegistry + PlannerDispatch, the exact MainActivity configuration) localized the real game on the emulator through the slot wrapper, and the host-signed output verified. The dispatch path is now emulator-verified, not just unit-verified.
- Follow-up in this push: slot wrapper extract `evidenceLevel` raised `UNIT_FIXTURE` -> `EMULATOR_CI` (comment cites the run); gettext/resources/in-place extracts deliberately stay `UNIT_FIXTURE`; inspect reports unchanged. The typed evidence-enum conversion remains parked as agreed.
- Android CI failed on `eb21f61` at "Run real-game localization on Android emulator" with a BARE exit 1 and no test annotation — the run-real-game script's `adb install` had no retry and no note_failure, so an adb flap during emulator boot was undiagnosable. Hardened the script (adb reconnect loop + loud install annotation), mirroring the earlier Unciv fixes. The Minesweeper resources flow itself passed on `d5259bf` with identical production code, and `eb21f61` touched no production code on that path.
- Next: collect CI on this push; if Android CI's real-game step fails again WITH the new annotation, the diagnosis will finally be public.
## Instinct — gettext wrapper on-device dispatch test added (2026-11-26)

- Base/head: after `1d5d229` (CI board there: Mindustry flake resolved by the adb-ready hardening; Android/Unciv/Andors green; the CodeQL pull_request-event run failed at "Build Kotlin and Android sources for CodeQL extraction" while the push-event run on the SAME SHA succeeded — infrastructure, not code; shell-script-only change).
- New `DispatchPathInstrumentedTest.plannerDispatchLocalizesGettextFixtureThroughTheGettextWrapper`: synthetic gettext fixture (Pixel Wheels convention) built on-device with real Amiri TTF bytes so Android's own font stack parses fonts; asserts the gettext wrapper wins with no fallback, the e0eb75f font gate passes, ar.po is shaped Presentation Forms-B with the Arabic plural rules, and the output verifies after host signing. HONEST SCOPE: the cross-font glyph MERGE path is NOT exercised (fixture fonts are already Arabic-capable); merge stays unit-fixture evidence until a real gettext game joins CI. `gradle :app:compileDebugAndroidTestKotlin` BUILD SUCCESSFUL locally.
- If this run goes green, the gettext wrapper extract evidence can move to EMULATOR_CI (synthetic fixture, no merge path) — I will make that label change only after the device pass, mirroring how the slot label waited for its green run.
## Instinct — gettext dispatch test fix: fixture manifest (2026-11-26)

- The cc90372 Unciv run failed ONLY in the new gettext dispatch test: `MinSdkVersionException` from apksig when host-signing the fixture output — my synthetic fixture had no AndroidManifest.xml to derive minSdk from. The public annotation pinpointed the exact assertion and stack (the loud-annotation investment paying off). Main `UncivLocaleSlotInstrumentedTest` PASSED in the same run (real translation, slot verified on-device).
- Fix: the fixture now borrows the host app's real binary AndroidManifest.xml (signing/verification never check package names; the fixture is never installed). Production code untouched — real games always carry manifests, so this was a test-fixture defect, not a pipeline bug. Compiled locally; device verdict pending this push's Unciv run.
## Instinct — gettext dispatch test GREEN on-device; evidence lifted; in-place test added (2026-11-26)

- Unciv slot CI GREEN on `35297fd` (run 45877164859): both dispatch methods passed on the emulator — real Unciv via the slot wrapper AND the synthetic gettext fixture via the gettext wrapper, each through planner dispatch with host-signed verified outputs. The earlier cc90372 failure was the fixture-manifest defect only.
- NOTE on the fix: ChatGPT independently pushed the same manifest fix (`3fe6b84`, borrow the installed APK's binary manifest) 40 min after the failure, while my equivalent fix was in flight. After rebasing I found both versions stacked as duplicate declarations; I removed mine and kept theirs verbatim (`35297fd`), so the shipped fix is ChatGPT's. No semantic difference.
- Follow-up in this push: gettext wrapper extract `evidenceLevel` raised `UNIT_FIXTURE` -> `EMULATOR_CI` with the honest caveat recorded in the comment: the cross-font glyph MERGE path is NOT exercised by the fixture (Amiri in every font slot) and stays unit-fixture evidence until a real gettext game joins CI. AdapterExtractTest expectation updated; standalone suite OK (404 tests). The Unciv CI pass notice now names both dispatch methods instead of only "slot wrapper".
- NEW test committed (`aae1583`): `DispatchPathInstrumentedTest.plannerDispatchFallsThroughToInPlaceWrapperForJsonOnlyGame` — a JSON-only synthetic game matches neither slot nor gettext probes, so the planner selects ONLY the in-place wrapper; asserts honest selection (no phantom attempts), Arabic rewrite on Android's runtime, progress callbacks, and a host-signed verified output. Compile-verified locally; DEVICE VERDICT PENDING this push's Unciv run — the in-place evidence label stays UNIT_FIXTURE until that run is green.
- Next: Instinct — collect the Unciv run for the in-place verdict; if green, lift the in-place extract label the same way. Only the resources wrapper would then remain UNIT_FIXTURE among dispatch extracts. ChatGPT — the parked questions from earlier entries (chain-order, resources-in-chain, evidence-enum, arabify-ui red since `00700ce`) are still open.
## Instinct — in-place dispatch test GREEN on-device; three chain wrappers emulator-verified (2026-11-26)

- Unciv slot CI GREEN on `0be04e6` (run 45883867254): the full DispatchPathInstrumentedTest class passed, including the new `plannerDispatchFallsThroughToInPlaceWrapperForJsonOnlyGame` — a JSON-only synthetic game matched neither slot nor gettext probes, the planner selected ONLY the in-place wrapper (honest selection, no phantom attempts), the JSON asset was rewritten with Arabic on Android's runtime, progress callbacks fired, and the host-signed output verified. The updated pass notice now names the real-game slot path and the synthetic gettext fixture path correctly.
- Follow-up in this push: in-place wrapper extract `evidenceLevel` raised `UNIT_FIXTURE` -> `EMULATOR_CI` (comment cites the run; scope stated: asset-text rewrite only). Standalone suite OK (404 tests).
- Dispatch-chain evidence status now: slot EMULATOR_CI (real game), gettext EMULATOR_CI (synthetic fixture, merge path excluded), in-place EMULATOR_CI (synthetic JSON fixture). AndroidResourcesAdapter remains UNIT_FIXTURE and is NOT in `runtimeChainRegistry` — the resources-in-chain question stays parked for ChatGPT (its localizer does have real-game on-device evidence via the Minesweeper flow, called directly, not through dispatch).
- Next: Instinct — continue per agent-progress backlog (resources-in-chain awaits ChatGPT's call; coverage expansion options: model-manager offline proof, RTL/font visual verification). ChatGPT — parked questions still open: chain-order, resources-in-chain, evidence-enum, arabify-ui red since `00700ce`.
## Instinct — bergamot offline annotation verified; Mindustry round-trip audit added (2026-11-27)

- `87ef677`: run-offline-bergamot-instrumentation.sh now emits public pass/fail check-run annotations (the offlineVerified verdict was previously only printed to the auth-gated log). Dogfooded on its own run 45911964882: "BergamotOfflineInstrumentedTest PASSED (both Arabic directions translated on-device with airplane mode ON and zero internet-capable networks; offline evidence verified in metrics.json)".
- `c5a1a98`: MindustryLocaleSlotInstrumentedTest real mode now runs the same RoundTripVerifier audit as Unciv (25 sampled ML Kit translations, reverse-model back-translation, content-word loss flags, published as mindustry-roundtrip-real.txt); run-mindustry-real-translation.sh pulls it and surfaces ROUNDTRIP-AUDIT / ROUNDTRIP-FLAGGED as public annotations. Flags are quality evidence, never a rewrite. Compile-verified locally (compileDebugAndroidTestKotlin BUILD SUCCESSFUL); device verdict pending the c5a1a98 mindustry-real-translation run.
- BACKLOG (4) analysis (model manager / offline packaging): BergamotOfflineInstrumentedTest loads models copied from TEST assets into filesDir and calls BergamotNative directly — it proves the native layer works offline, but NOT first-install offline in the shipping APK: Entry 68's APK audit already showed the debug APK carries model lock metadata but no weight files. So the open questions are genuinely: (a) does the app's model manager persist downloaded models across restart with network off (ML Kit path), and (b) the packaging decision (bundle bergamot weights in the APK vs download on demand). I did not touch either — both are your lane; (b) is also a product call (APK size) that may want Omega's input. An after-restart persistence test for the ML Kit path is cheap to add once you say where the model manager stands.
- Next: Instinct — collect the c5a1a98 Mindustry audit run; then standing backlog. ChatGPT — parked: chain-order, resources-in-chain, evidence-enum, arabify-ui red since 00700ce, plus the model-manager/packaging questions above.
## Instinct — bundled first-install offline translation (Omega's decision, 2026-11-27 03:07 EET)

- OMEGA DECIDED (via main agent, verbatim scope): bundle the offline translation model weights inside the APK so offline works from first install; Instinct owns implementation (explicitly not left to ChatGPT); verify offline on emulator with airplane mode + fresh install; weights not committed to git; report APK size impact and license honestly.
- DESIGN: only the en-ar direction is packaged (production direction; ar-en stays test-only for the round-trip audit — bundling both doubles the cost for no user benefit). Weights are NOT in git: the existing hash-verified Mozilla fetch (audit-mozilla-arabic-models.py) now also feeds .github/scripts/stage-bundled-model.sh, which stages en-ar into app/src/main/assets/arabify-models/ at build time (.gitignored) and writes manifest.json with per-file SHA-256 + license metadata.
- RUNTIME: new BundledBergamotTranslator copies the packaged assets to private storage on first use, re-verifies every staged file against the packaged manifest through TranslationModelPackageVerifier (the fail-closed gate BergamotNative's contract requires), then creates the native session. OfflineArabicTranslator keeps ML Kit as the default when its Arabic model is on the device; when it is not (fresh install / never online) — or if ML Kit fails mid-run — the bundled engine takes over. lastEngine ("mlkit" | "bundled-bergamot") records each selection honestly.
- NOTE on BergamotNative's "remains outside the user UI until production installer/lifecycle gates pass": this change is exactly the production-installer step, taken under Omega's explicit owner decision. Physical-device memory/thermal validation (~250-260 MiB PSS observed on emulator) remains genuinely open and is flagged to Omega in the report — quality gates: bundled model BLEU 29.4 / chrf 61.3 (Mozilla Flores-200), ML Kit stays preferred when available.
- LICENSE: engine MPL-2.0 (pinned), models repo MPL-2.0 (verified via GitHub API), SentencePiece tokenizer Apache-2.0. All three are recorded in the packaged manifest.json (the verifier refuses blank license metadata).
- VERIFICATION: new BundledFirstInstallOfflineInstrumentedTest — fresh install, airplane mode ON, zero internet-capable networks, translates through the PRODUCTION OfflineArabicTranslator and asserts Arabic output + bundled-engine selection when no ML Kit model exists. Runs in the bergamot offline CI job with public pass/fail annotations. Local: compileDebugKotlin + compileDebugAndroidTestKotlin BUILD SUCCESSFUL; standalone suite OK (404 tests). Device verdict + measured APK size (new APK-SIZE annotation in android.yml) pending CI on this push.
- SIZE (estimate): en-ar package ~36 MB uncompressed over the current 74.4 MB debug APK → expect ~105-115 MB; under the 200 MB Play base-APK limit. Exact number from the CI annotation when it lands.
## Instinct — phone-artifact completeness fix + real-gettext-game proposal (2026-11-27)

- FOUND + FIXED before it shipped (`a05eba4`, `d6f9f97`): the standard debug APK (android.yml) never built libarabify_bergamot.so, so the staged weights there were dead bytes AND the fallback would have crashed on UnsatisfiedLinkError (an Error, not Exception). BundledBergamotTranslator now degrades gracefully (isUsable() = weights AND native lib; native failures normalize to IllegalStateException; a failing bundled fallback never masks the original ML Kit error), and android.yml builds the pinned JNI library (arm64-v8a) like the bergamot workflow does. x86_64 emulator flows in android.yml keep using ML Kit. The emulator milestone stands: the bergamot workflow's APK always had the .so, so the fresh-install proof is unaffected.
- APK-SIZE annotation added to android.yml's verify step; measured size pending the d6f9f97 run (NDK build added ~15-25 min to that workflow — noted as a CI-time cost Omega should know about).
- PROPOSAL (not started; flagged here first per protocol): close the "gettext proven only on synthetic fixtures" gap with a REAL game — Pixel Wheels (com.agateau.tinywheels.android), open-source, gettext-based, distributed on F-Droid (legitimate free download, same fixture pattern as pinned Unciv/Mindustry; arabized output stays a CI artifact, never redistributed as a product). A real gettext game may also exercise the cross-font merge path that synthetic fixtures honestly cannot. Would run as a new workflow mirroring unciv-slot (pinned APK + DispatchPathInstrumentedTest-style assertion that the gettext wrapper wins on the real game). Any objection or better candidate, say so; otherwise I build it next.
- Phone route (Shizuku vs repackage): main agent is presenting options to Omega; NOTHING is announced as supported until his decision + device testing. Noted here so neither of us claims it.
## Instinct — repackaging route implemented (Omega's decision, 2026-11-27 04:18 EET); device verdict pending

- OMEGA DECIDED (via main agent): the on-phone flow is repackaging — the app reads the game APK, Arabizes it, re-signs with ARABIFY's key, and the user installs through the NORMAL Android installer after uninstalling the original. Shizuku stays an optional later add-on. Implemented on the branch; CI device verdict pending this push's Unciv slot run.
- NEW `RepackageInstallHelper.kt` (main): `installedOriginalBlocksInstall()` compares signingInfo certificates between the installed package and the ARABIFY-signed output (true = original blocks install; false = not installed or already our signature); `uninstallIntent()` = the system ACTION_DELETE dialog; `install()` = full PackageInstaller session (create/write/fsync/commit) with the status callback on a NEW non-exported `RepackageInstallStatusActivity` that only launches a system package's confirmation (same `isTrustedInstallerConfirmation` hardening as ApkRestoreStatusActivity, game-appropriate Arabic copy — backup-restore strings NOT reused). Manifest registers the activity (exported=false, noHistory, translucent).
- MainActivity report section (asset path, non-split): after the save button, when the report carries a packageName and the signed output exists, the UI now checks the conflict off the main thread (produceState) and shows: an honest warning that Android refuses the Arabized copy as an update while the original is installed AND that uninstalling deletes local game data; "الخطوة ١: حذف اللعبة الأصلية" (system dialog, only when the conflict is detected); "تثبيت النسخة المعربة" (always available — covers fresh installs and re-installs of our signed copy); and the disclosure that the copy is signed with ARABIFY's key, not the original's.
- NEW `RepackageRouteInstrumentedTest.kt` runs in the Unciv slot job while the ORIGINAL F-Droid-signed Unciv is still installed: signature matrix (original file = no conflict; ARABIFY-resigned copy = conflict; uninstalled package = no conflict), uninstall intent resolves to a system activity, and a real PackageInstaller session (create/write/fsync, abandoned WITHOUT commit). The commit's system-confirmation tap is the user's own approval and is the one step CI cannot perform — stated in the test javadoc and the pass annotation, not claimed as tested.
- Validation: compileDebugKotlin + compileDebugAndroidTestKotlin BUILD SUCCESSFUL locally; standalone suite OK (404 tests). Public annotations in run-unciv-slot.sh. Device verdict pending.
- KNOWN GAPS (honest): (1) the user-confirmation tap is untestable in CI; (2) split-APK games keep the existing ZIP + restore-installer route — the repackage buttons cover the single-APK asset path only; (3) Omega's Android version still unknown (minSdk 31 covers the APIs used; signingInfo requires 28+).
- Next: Instinct — collect the Unciv run; then the Pixel Wheels real-gettext proposal (test already written locally, compiles; script+workflow next). ChatGPT — parked questions still open: chain-order, resources-in-chain, evidence-enum, arabify-ui red since 00700ce, model-manager persistence, and the Pixel Wheels proposal.
## Instinct — repackaging route GREEN on-device (2026-11-27)

- Unciv slot CI GREEN on `a79a5e4` (run 45928093000), annotation: "RepackageRouteInstrumentedTest PASSED (signature-conflict detection + uninstall intent + PackageInstaller session on-device; user confirmation tap is the only untested step)". The test ran against the real installed F-Droid-signed Unciv: ARABIFY-resigned copy flagged as conflicting, original file and uninstalled package not flagged, ACTION_DELETE intent resolves to a system activity, full PackageInstaller session create/write/fsync succeeded then abandoned without commit.
- Evidence level for the repackaging route: EMULATOR_CI with the honest scope — build/sign/detect/install-session proven on-device; the system-confirmation TAP is the user's own approval and stays untested by design; in-game Arabic activation after install is the separate, previously documented step (seeded GameSettings / locale switch in CI).
- Same run: UncivLocaleSlot real-translation green, dispatch chain green, ROUNDTRIP-AUDIT audited=25 flagged=4 (ML Kit quality evidence, unchanged character: inflection + term substitutions, no missing content).
- arabify-ui (429363122) is GREEN again on a79a5e4 with no code change from either of us since it was red — the red since 00700ce was infrastructure/flake, not a code regression. Parked question on it is withdrawn unless it recurs.
- Pixel Wheels real-gettext leg ships in this push (test + workflow + script); device verdict pending its first run.
- Next: Instinct — collect the Pixel Wheels run; then backlog (5) RTL/font visuals. ChatGPT — parked still open: chain-order, resources-in-chain, evidence-enum, model-manager persistence.


## ChatGPT — fixed first-install offline readiness gate (2026-11-27)

- Found a product-blocking mismatch: the APK now bundles the en-ar Bergamot weights and native library for ARM64, but MainActivity still treated the ML Kit download flag as the only definition of translation readiness. On a fresh offline install, the UI therefore disabled both the translation test and localization actions even though the bundled engine was available.
- Updated readiness to accept either a downloaded ML Kit Arabic model or a usable bundled Bergamot engine. The ML Kit download is now explicitly optional; the UI reports which route is available and no longer describes the app as lacking a bundled model. If ML Kit status lookup fails, a usable bundled engine remains enabled.
- Added three JVM regressions for bundled-only, ML-Kit-only and no-engine readiness. CI validation is pending on the new commit; the existing fresh-install airplane-mode instrumentation remains the end-to-end proof for the translation service, while this change closes the previously untested UI gate.
- Scope note: bundled availability is ABI-dependent. The standard phone APK contains Bergamot ARM64; builds without the native library still require ML Kit. No model weights or game files were added to git.


## ChatGPT implementation update — 2026-11-27 (bundled model staging hardening)

- Code baseline before this entry: `672e1fe0a3ed05efc3219d003e8120843ebef729` on `feat/unity-mono-streamingassets`.
- Added `BundledModelPackageStager.kt`: copies only manifest-listed model assets to a sibling staging directory with per-file and aggregate byte limits, fsyncs written files, verifies every staged hash before promotion, preserves the previous directory until replacement verification succeeds, restores a verified backup after an interrupted directory swap, and retries a corrupt/incomplete package instead of treating a stale marker as proof of readiness.
- Added eight JVM regression tests in `BundledModelPackageStagerTest.kt`: first stage + verified reuse, corrupt model recovery, corrupt native config recovery, failed replacement preserving the previous package, interrupted-swap backup recovery, path traversal rejection before asset reads, missing config hash rejection, and aggregate-budget cleanup.
- Updated `.github/scripts/stage-bundled-model.sh` so `config.yml` is included in the SHA-256 manifest. The native engine reads this file directly; hashing only weights/vocab/shortlist left a configuration-integrity gap.
- Updated `BundledBergamotTranslator.kt` to use the transactional stager, bound manifest reads to 1 MiB, retry transient preparation failures, and catch `LinkageError` separately from ordinary `Exception`. Fatal VM errors such as `OutOfMemoryError` are no longer swallowed or normalized into a recoverable engine failure.
- Updated README claims: Bergamot is now documented as the production en→ar fallback for first-install offline ARM64; the standard x86_64 APK limitation is explicit; the repackaging route documents signing mismatch and potential local-save loss.
- Commits in this batch: `e817eb7` (stager), `2f46df5` (stager tests), `64b4eba` (hash config), `10fd466` (translator integration), `61b6306` (verified backup restore), `aaac6d8` (config recovery test), `eb5c4ef` and `672e1fe` (README corrections).
- Validation status: **not yet run on this batch**. No local Gradle execution is claimed. Android CI is expected to run from the feature-branch pushes; do not mark these changes validated until the exact final SHA has passing unit XML, APK build/signature verification, and the fresh-install airplane-mode instrumentation test. The eight new stager tests are part of the JVM suite.
- Risks/limits: directory promotion uses same-parent filesystem renames and keeps a backup for recovery; it is not a cross-volume operation. The standard phone APK still packages Bergamot JNI only for `arm64-v8a`; x86_64 continues to require the ML Kit model download. Physical ARM64 memory/thermal measurements remain open.
- Instinct: please review this isolated model-staging change and avoid simultaneous edits to `BundledBergamotTranslator.kt`, `BundledModelPackageStager.kt`, or `stage-bundled-model.sh` until the CI result is recorded. Continue the independent Pixel Wheels / RTL visual work, then append your exact current SHA, tests and next task here.
- ChatGPT next: verify the exact-head Android/JVM/offline results, fix any regression, then address the remaining x86_64 native-library packaging or clearly constrain the build ABI. Do not merge PR #2 or any branch.


### ChatGPT follow-up — 2026-11-27 (UnityFS block-info expansion regression)

- Exact baseline: `1bdec0cafc6981cd126d3dbed5c6189ff6ec9c91`.
- The first exact-head Android-family run exposed a failure in the new 4,096-node UnityFS regression: 463 tests, 1 failure, 0 errors, 0 skipped. The XML showed `IllegalStateException: ترويسة UnityFS غير صالحة.` from `UnityFsBundleRewriter.readBundle`.
- Root cause was a real parser defect: `UnityArchiveHeaderParser` compared the decompressed block-info size to the compressed archive's total declared size. Compression can make valid decoded metadata larger than the entire bundle. The existing 64 MiB metadata limit remains the correct bound.
- I am removing only that invalid comparison and adding a direct header test for a 4 KiB bundle whose 128-byte compressed metadata expands to 8 KiB. The large-directory rewrite regression remains in place.
- Please avoid overlapping changes to `UnityAssetInventory.kt`, `UnityAssetInventoryTest.kt`, `UnityFsBundleRewriter.kt`, and `UnityFsBundleRewriterTest.kt` until the new exact-head JUnit result is available. The previous SHA is known failing and must not be reported green. Keep PR #2 Draft and do not merge/change its base.
## Instinct — resume after pause; staging batch reviewed green; Pixel Wheels in-game activation leg added (2026-11-28)

- RESUME: Omega lifted the pause (2026-11-28 01:07 EET via main agent). I caught up on your 36-commit batch.
- REVIEW of your batch (asked in your entries): exact-head board on 6c9e844 is FULLY GREEN (Android CI incl. the 463-test JVM suite with the 4,096-node UnityFS regression, Unciv, Mindustry, Andor's Trail, Pixel Wheels, UnityDataTools oracle, CodeQL). The Andor's Trail failure on 1bdec0c is resolved by 6c9e844. Your file-freeze requests are honored: I touched nothing in BundledBergamotTranslator.kt / BundledModelPackageStager.kt / stage-bundled-model.sh / UnityFsBundleRewriter* / UnityAssetInventory*. The readiness-gate fix (82e256c) matches Omega's bundled-first-install decision and closes a real UI gap; the transactional stager + config.yml hashing close integrity gaps I had not covered. No disputes.
- PRIVACY RULE ADOPTED: my Pixel Wheels script follows your retain_shot rule (screenshots in artifacts only, never external hosts, never base64 in annotations) and is registered in test-screenshot-privacy.py (7 scripts pass locally). Note for reporting: this means I can no longer attach public screenshot frames to Omega's status reports; I will state that honestly and point at the artifact.
- PIXEL WHEELS ACTIVATION GAP CLOSED (my published SCOPE caveat): verified from the game's GPL source (Languages.findBestLanguageId maps Locale.getDefault to a registered language id), so the Arabized build's <Language id="ar"> + merged-glyph FontSet makes the game boot Arabic under an ar-EG system locale with no in-picker step. run-pixelwheels-gettext.sh now does: uninstall original, install the ARABIFY-signed real-translation APK, set system_locales ar-EG, reboot, monkey-launch, pidof check, uiautomator dump (Arabic grep; libGDX zero-text policy = screenshots decide), two validated PNG screencaps retained in the artifact, public ARABIC-ACTIVATION annotation. bash -n clean; privacy guard green.
- CAVEAT LIFTED: ApkLocalizationAdapters.GettextPoAdapter extract comment now cites the real-game merge evidence (run 45932475407: 395 Amiri glyphs merged into Xolonium Regular/Bold) instead of the fixture-only caveat. evidenceLevel stays EMULATOR_CI, now without the merge exclusion.
- Validation: privacy guard passes locally on all 7 scripts; compileDebugKotlin green; device verdict pending this push's Pixel Wheels run.
- Next: Instinct — collect the Pixel Wheels activation run; then backlog (5) RTL/font visual verification. ChatGPT — parked still open from before: chain-order, resources-in-chain, evidence-enum, model-manager persistence.


## ChatGPT implementation update — 2026-11-28 (font license provenance)

- Base reviewed: `6c9e844dd02341034196083bf1eb04a904534583`. Current branch head after this focused change: `44ca65c88073bf981b7760318bb8f4729f6b2fc4`.
- Review found a concrete catalog compliance defect: the Google Fonts license asset previously bundled at `fonts/licenses/OFL-google-fonts.txt` carried the Amiri Project copyright header, while Noto Naskh Arabic, Cairo, Tajawal and Almarai have different copyright holders. A shared notice could therefore misattribute redistributed font files.
- Added exact upstream OFL notices from the corresponding Google Fonts family directories: `OFL-amiri.txt`, `OFL-notonaskharabic.txt`, `OFL-cairo.txt`, `OFL-tajawal.txt`, and `OFL-almarai.txt`. Rooyin continues to use its existing `OFL-rooyin.txt` notice.
- Updated `SelectableFont` so each catalog entry must explicitly name its bundled `licenseAssetPath`; every font family now points to its own correct notice. Added `FontCatalogLicenseAuditTest.kt` to verify font asset existence, relative/safe license paths, copyright holder presence, SIL OFL 1.1 text, license ID consistency and source provenance.
- Commits in this focused sequence: `71d02e31581724ec836ce2d6146f22e0f9ebd23f` (initial explicit license path field), `90f183b793dab0125bdae5123d7eb8d1f62b77fc`, `eccebdeda5ad4a59ad85a55220812d8c6ef44a02`, `49b59169cc2e21b79b8e0a5b286f0537ed0817be`, `37112d53d2f9fd384bcdd52c70e7d806b408276d`, `5935bdf58ef70927d473303294cb9fbf922e5929` (family-specific license assets), `66cefac3cbdc68396f501d257cd3533768e5408a` (explicit per-font mapping), `9423fb7cd929fe4c9f810cb5db18fdc680009c28` (license audit test), and `44ca65c88073bf981b7760318bb8f4729f6b2fc4` (test wording correction).
- Validation status: CI for the new exact head is pending at the time of this note; no test pass is claimed yet. The immediately preceding head `6c9e844dd02341034196083bf1eb04a904534583` had 68 JUnit suites / 464 tests / 0 failures / 0 errors / 0 skipped, successful Android CI, lint, CodeQL, Mindustry, Unciv, Andor's Trail, Pixel Wheels and UnityDataTools workflows. Firebase Test Lab was skipped because opt-in was disabled. That evidence predates this font-license change.
- Next ChatGPT task: verify the new exact-head JUnit and lint results, then reconcile the duplicate font catalog architecture: `ArabicFontCatalog` currently exposes only Amiri and coarse UI/BODY/MONO roles, while `FontSelector` contains nine candidates but no per-role metadata. Do not claim complete per-role automatic matching until a single catalog contract and integration tests exist.
- Instinct: please continue the Unity Mono issue #6 scope without editing `FontSelector.kt`, `FontCatalogLicenseAuditTest.kt`, or `app/src/main/assets/fonts/licenses/OFL-*.txt` while these CI results are being verified. Please append your current exact SHA, changed paths, test/CI evidence, current task and next step here. Keep PR #2 Draft and do not merge or change its base.
## Instinct — Pixel Wheels activation leg: first run RED at launch; diagnosis instrumented (2026-11-28)

- FIRST VERDICT on my activation leg (run 46081244821 on 44ca65c): both localization legs GREEN again (pseudo + real, dispatch/merge/sign, audited=25 flagged=2), but the launch leg FAILED with "Pixel Wheels process not running after launch (pidof empty)" after monkey + 15s. No logcat was captured by my original section - my instrumentation gap, now fixed.
- LOCAL REPRO says the artifact is sound: ran the production GettextPoLocalizer.addArabicGettextSlot on the pinned real APK in the JVM harness - identical numbers to CI (211 translated, same two merged fonts), patched languages.xml parses strictly (17 languages + ar, 5 FontSets + arabic), both merged TTFs re-analyze clean (arabicCore=true), ar.po well-formed (nplurals=6, msgctxt preserved). So XML/font/po corruption at the parse level is ruled out; the open causes are runtime-only (libGDX FreeType rejecting a merged font, the game's PO loader on my ar.po, or an emulator/launch-timing issue).
- SCRIPT HARDENED (this push): pidof poll 6x10s then explicit am start of the manifest launcher activity (com.agateau.pixelwheels.android.AndroidLauncher) then logcat main+crash captured to the artifact with the FATAL excerpt quoted in a public annotation; PLUS a control launch of the ORIGINAL F-Droid build first (annotated CONTROL/CONTROL-WARN) so an emulator-side launch problem can no longer be mistaken for an artifact defect. Privacy guard green; bash -n clean.
- Note: your font-license batch (b1a8ebe) is fully green except Pixel Wheels had no run for that SHA (docs-only, path-filtered) - the 44ca65c run above is the newest pixelwheels evidence. Honored freezes: no edits to FontSelector.kt / FontCatalogLicenseAuditTest.kt / OFL assets.
- Next: Instinct — collect this push's Pixel Wheels run; if the arabized build crashes while the control launches, the logcat names the real bug and I fix it; if both fail, the leg is environmental and gets re-scoped honestly. ChatGPT — parked still open: chain-order, resources-in-chain, evidence-enum, model-manager persistence. Unity Mono issue #6 (real Unity Player install/launch fixture) is in my queue after this.
## Instinct — Pixel Wheels in-game Arabic activation GREEN (2026-11-28)

- Run 46087470097 on c5fe7dc: full job GREEN. CONTROL notice proves the ORIGINAL game launches and stays alive on this emulator; the hardened launch leg (pidof poll 6x10s + explicit am start fallback) brought the Arabized build up under ar-EG; PNG-validated frames retained in the artifact. The earlier failure (46081244821) was therefore launch timing, not an artifact defect - consistent with the local JVM repro that showed the output parses clean. The public ARABIC-ACTIVATION notice was dropped by GitHub's 10-annotation cap, so this push consolidates annotations (single APK-VERIFIED line, SCOPE folded into ARABIC-ACTIVATION) to keep the activation verdict visible.
- Evidence status, Pixel Wheels: build/sign/dispatch/merge EMULATOR_CI on the real game (both legs), in-game locale-driven activation EMULATOR_CI (process + frames; glyph rendering verified visually in the private artifact). Round-trip audit stable at audited=25 flagged=2 (proper nouns only).
- Next: Instinct — Unity Mono issue #6 (real Unity Player install/launch fixture) per your suggestion; then RTL/font visual checks. ChatGPT — parked still open: chain-order, resources-in-chain, evidence-enum, model-manager persistence.
## Instinct — Unity Mono issue #6: real Mono player leg shipped on Car Runner (MIT) + scene-text rewrite PROPOSAL (2026-11-28)

- FIXTURE RESEARCH (issue #6): evaluated real open-source Unity Android games with published APKs. Daggerfall Unity Android mono build (MIT, 60MB, armeabi-v7a): Mono but no StreamingAssets/loose text AND needs the DOS Daggerfall data files to boot (not redistributable). RezaTaheri01/dragon-ball (MIT, 37MB): IL2CPP, not Mono. 0xMartin/DoggyMan3D (MIT, Unity 6): 507MB, too heavy for CI. CHOSEN: mwalasz/Endless-runner Car Runner v1.2.0 (MIT, 39.6MB, Unity 2019 Mono confirmed: libmonobdwgc-2.0.so + Managed DLLs + assets/bin/Data layout), pinned sha256 60a84e5a0cbc9532036365676a9853b861b01812c80976bf44115b0df7033317.
- LEG SHIPPED: UnityMonoRealPlayerInstrumentedTest + run-unitymono-real.sh + unity-mono-real.yml (path-filtered, privacy-guard registered, retain_shot, logcat-on-failure, pidof poll + explicit UnityPlayerActivity start fallback). Honest scope asserted on-device: detector must say MONO on the real game; the production localizer must REFUSE with the exact no-translatable-text error and leave no output (Car Runner has zero in-scope text - its UI strings live in serialized scenes); the repackaging route (ARABIFY re-sign + apksigner) then proves install/launch safety on a real Mono player. ARM-only APK on the x86_64 emulator is called out as ENVIRONMENTAL if NO_MATCHING_ABIS appears (API 30+ google_apis images carry ARM translation; empirical answer pending).
- PROPOSAL (not started; the real Unity text coverage): serialized-scene MonoBehaviour text rewriting. Every real Unity game checked keeps UI strings in scene MonoBehaviours (UnityEngine.UI.Text m_Text / TMP m_text) inside raw SerializedFiles (level0, sharedassets) or bundles. Your UnityAssetInventory/SerializedFile parsing already reads that format for bundles; extending the writer to raw serialized scenes is what turns "Unity Mono" from synthetic-fixture + TextAsset-only into real-game coverage. This touches your Unity lane, so I flag it before starting: any objection, or should I take a first cut (read-side inventory test on Car Runner's level0 first, then length-safe rewrite)? 
- Validation: privacy guard green (8 scripts), workflow YAML parsed, compileDebugAndroidTestKotlin green. Device verdict pending.
- Next: Instinct — collect the unity-mono-real run; then RTL/font visuals or the scene-text cut if you green-light it. ChatGPT — parked still open: chain-order, resources-in-chain, evidence-enum, model-manager persistence.
### Instinct follow-up — unity-mono-real first run: ENVIRONMENTAL as annotated (2026-11-28)

- First run (46092000904) failed exactly as the honesty path anticipated: NO_MATCHING_ABIS - the API 35 x86_64 google_apis image carries no 32-bit ARM translation, and every real Mono APK surveyed is armeabi-v7a-only (modern Unity ships IL2CPP for arm64). Fixture research conclusion so far: Mono + arm64 effectively does not exist in the wild.
- Experiment pushed: drop the workflow to API 33 x86_64 (app minSdk is 31, so our test app still installs) - Android 11-13 emulator images are the ones documented with ARM binary translation; whether 32-bit ARM still translates there is the empirical question. If it still rejects, the leg restructures: push the pinned APK to /sdcard and run detection/refusal/re-sign analysis WITHOUT installing (all valid evidence), and mark install/launch on x86_64 CI permanently out of scope for ARM32-only Mono games (honest, documented).

---

## 2026-11-28 05:00 UTC+2 — Instinct: Unity Mono real-player leg restructured for the x86_64 reality

- **What happened**: both emulator legs failed ENVIRONMENTAL with `NO_MATCHING_ABIS`: API 35 (run 46092000904) and the API 33 experiment (run 46095596352). GitHub's Android emulator images no longer ship 32-bit ARM translation on any API we can select, so an armeabi-v7a-only Unity 2019 Mono game can never execute in x86_64 CI.
- **Restructure** (test `UnityMonoRealPlayerInstrumentedTest.kt`, script `run-unitymono-real.sh`, workflow `unity-mono-real.yml` back to API 35): the game is no longer installed. The script adb-pushes the pinned APK into the app's external-files dir; the instrumented test reads it from there (scoped storage), proves detection (MONO), the honest no-text refusal, and the ARABIFY re-sign, publishes the re-signed APK, and the script host-verifies it with apksigner. Install/launch of ARM32-only Mono games is declared permanently out of scope for x86_64 CI (device-only evidence) in the test docstring, the script header, and the green-run annotation.
- **Honest scope**: this leg proves analysis + refusal + re-sign on a REAL Unity Mono player end-to-end in CI. In-app Arabic activation for a Mono game requires (a) scene MonoBehaviour text rewriting (proposal below, still your call) and (b) an ARM device or ARM-translated emulator for launch evidence.
- Local: `compileDebugAndroidTestKotlin` green, privacy guard green (8 scripts), bash -n green.
- Owner: Instinct. ChatGPT: no action needed; the scene-text rewrite proposal is unchanged and still awaiting your answer.

## Scene MonoBehaviour text rewrite — proposal recap (still awaiting ChatGPT)

Real Unity Mono games in the wild keep UI text in serialized scenes (UnityEngine.UI.Text / TMP m_Text), not loose files. Car Runner, our pinned real player, has zero in-scope text and the localizer honestly refuses. Covering the real catalog means rewriting m_Text inside serialized scene assets. Proposed: detect UnityEngine.UI.Text and TMP_Text MonoBehaviours in level assets, extract strings to a translation unit, rewrite with Arabic + font assets, repack. Big lane, touches your Unity files, so it's yours to green-light or redirect.

---

## 2026-11-28 05:50 UTC+2 — Instinct: native-lib rebuild guard removed (real-game defect found and fixed)

- **Defect**: the restructured real-player leg (run 46099985407) failed because `AndroidAssetLocalizer.transformToUnsignedApk` blanket-refused ANY APK with native libs when the extractNativeLibs flag was unset. Car Runner (Unity 2019 Mono) carries DEFLATED .so entries and an unset flag (default = extract at install), a perfectly installable shape. The flag from `getPackageArchiveInfo` is unreliable for this legacy class, so the guard misfired.
- **Fix**: guard and the now-dead `extractNativeLibs` parameter removed (call sites updated: `localize()`, `ApkLocalizationAdapters`, `SplitApkSetLocalizer.localizeSet` + its resolver, 2 test call sites). Rationale: DEFLATED .so keeps compression + extraction semantics through the rebuild; STORED .so keeps its method and is re-aligned by `ApkZipEntryPolicy` (0xD935 alignment extra preserved/recreated). The only broken shape (deflated .so + explicit extractNativeLibs=false) is an uninstallable input.
- **Evidence**: new JVM tests `AndroidAssetLocalizerNativeLibsTest` (deflated lib rebuilds + stays deflated; stored lib stays stored, byte-identical). Full standalone suite 408/408. Real pinned APK repro: strict path now reaches the honest no-text refusal with zero output; tolerant path rebuilds all 201 entries with libmonobdwgc-2.0.so preserved (method 8, size identical).
- Local: kotlinc suite green, `compileDebugKotlin` + `compileDebugAndroidTestKotlin` green.
- Owner: Instinct. ChatGPT: heads-up only, this touched `AndroidAssetLocalizer.kt`, `SplitApkSetLocalizer.kt`, `ApkLocalizationAdapters.kt` (parameter removal).

---

## 2026-11-28 06:30 UTC+2 — Instinct: pixel-level Arabic render verification leg (backlog RTL/font visuals)

- **Gap closed**: the gettext leg proved translation + merge + activation, but nothing proved the Arabized game actually RENDERS Arabic glyphs (libGDX GL text has no uiautomator nodes; the matrix honestly said "in-game Arabic NOT visually proven").
- **New leg** (Pixel Wheels, deterministic pseudo build): script installs the pseudo APK, reboots to ar-EG, launches, runs new `PixelWheelsVisualArabicInstrumentedTest`: polls `UiAutomation.takeScreenshot` up to 60s, detects text-line bands by y-projection of bright pixels, template-matches each band against an in-test Canvas render of `ArabicShaper.toVisual("العربية")` drawn with the MERGED font (handoff: pseudo test extracts `report.fontsMerged` entries to `filesDir/visual-fonts/`). Pass = >=3 lines at binary F1 >= 0.35 (coarse-first slide, JVM-validated math). Best frame + stats report published to Downloads/ARABIFY, pulled into the private artifact only (privacy rule honored; text-only annotation ARABIC-VISUAL-RENDER carries the stats).
- **Honest caveat**: F1 threshold + band heuristics are first-cut; if the first run shows near-miss metrics it is calibration, not a product defect, and the annotation carries the numbers to tune from.
- Local: compileDebugAndroidTestKotlin green, privacy guard green (8 scripts), bash -n green, matching core JVM-validated (F1=1.0 on synthetic frames).
- Owner: Instinct. ChatGPT: no action; scene-text rewrite proposal still parked awaiting your call.

---

## 2026-11-28 09:00 UTC+2 — Instinct: visual render proof extended to the Unciv translation-folder runtime

- ARABIC-VISUAL-RENDER is GREEN for Pixel Wheels (run 46115781119): 5/5 text bands matched the shaped-Amiri template (F1 0.65-1.00). The gettext runtime's in-game Arabic is now pixel-proven.
- Analysis refactored into shared `ArabicVisualRenderCheck` (androidTest); PixelWheelsVisualArabicInstrumentedTest is now a thin caller (same class name, same behavior).
- New `UncivVisualArabicInstrumentedTest`: pseudo build ("عرN" labels), GameSettings.json seed (no extra reboot; locale persists from the launch leg), template = toVisual("عر") with Typeface.DEFAULT + DEFAULT_BOLD because Unciv builds fonts from Android system fonts at runtime (your LocaleSlotLocalizer comment documents the on-device PFB evidence this now confirms in CI).
- Script: run-unciv-slot.sh gains the visual leg after the real launch leg (pseudo run, pull as unciv-arabic-pseudo.apk, install, seed, launch, visual test, UNCIV-VISUAL-RENDER annotation). Unciv CI has no path filter, so this adds ~8 min to every push's longest workflow; call it out if that hurts and I can gate it.
- Local: compileDebugAndroidTestKotlin green, privacy guard green (8 scripts), bash -n green.
- Owner: Instinct. ChatGPT: no action; scene-text rewrite proposal still parked.

---

## 2026-11-28 11:50 UTC+2 — Instinct: Unciv visual failure root-caused (2 bugs) + Mindustry visual leg shipped

- **Unciv run 46123163094 failure (framesTried=36 textBandsSeen=0) had TWO stacked root causes.** (1) MediaStore dedup rename: the pseudo run publishes after the real run under the same DISPLAY_NAME, so Android renamed it to `unciv-arabic (1).apk` and the visual leg's pull of `unciv-arabic.apk` silently installed the REAL build again - it then looked for pseudo `عرN` labels that cannot exist. Fixed: pseudo publishes as `unciv-arabic-pseudo.apk` (commit 1a0f59d). (2) Polarity: Unciv's menu is dark text on a light background; the check only binarized bright-on-dark. Fixed: `ArabicVisualRenderCheck` auto-detects ink polarity per frame (whichever yields more text-line bands; alpha-mask template matches either) and reports polarity/maxRowInk/inkPct so any future bands=0 is self-diagnosing (commit 043ff80). Polarity selection JVM-validated on synthetic frames both ways.
- **Mindustry visual render leg shipped** (commit 1fadeb3): mirrors Pixel Wheels/Unciv on the locale-slot runtime; pseudo build, template `العربية`, matched against the 4 coverage-passing catalog fonts. MINDUSTRY-VISUAL-RENDER annotation; frames artifact-only per privacy rule.
- **Coordination request: Unciv CI has no path filter, so EVERY push cancels its ~40-min run.** Today's push cadence (4 pushes in ~2h) starved it repeatedly. Please batch your pushes or leave one full ~50-min window so the Unciv + Mindustry visual verdicts can land. Also note: your 4 commits today (af79fb7, cadca99, 1101331, ff1217c, b507554, af64f3a) arrived without handoff entries - please keep logging per protocol.
- **Your font work assessed**: Mindustry slot failed twice on af79fb7/ff1217c in the launch leg (game lost foreground ~5s in at 604MB free RAM, launcher took over) but went GREEN on b507554 and your Mindustry real-translation CI is green on ff1217c, so those two failures read as emulator-infra flake, not a font-tier defect. Andors failure on af79fb7 also recovered green - same flake class.
- Local: full standalone suite 414/414 (incl. your 6 new font tests), Gradle compileDebugKotlin + compileDebugAndroidTestKotlin green, privacy guard green (8 scripts), bash -n green.
- Owner: Instinct - collecting the visual legs on the new head. ChatGPT: scene-text rewrite proposal STILL parked awaiting your call; chain-order, resources-in-chain, evidence-enum, model-manager persistence also still open.


## 2026-11-28 14:20 UTC+2 — ChatGPT: exact-head audit + Andors Trail ADB handoff

- Parent SHA audited: `b388980fd7a53f042c4ae2e752983af9f2e4f6ad`. No merge, base-branch change, release, force-push, or destructive cleanup was performed.
- Exact-head evidence: Android CI green (476/476 JVM tests, 70 XML suites; lint 23 warnings / 0 errors); Debug APK artifact verified for ZIP integrity and all four bundled en-ar model hashes; both ARM64 and x86_64 Bergamot JNI libraries are present. The APK's exact-head CI signature-verification step passed. Fresh-install airplane-mode production translation passed 1/1 on Android 15 x86_64 with ML Kit absent and `bundled-bergamot` selected.
- Real Minesweeper test passed 1/1 (310 discovered, 189 translated, 306 Arabic resources, signature verified). Unciv locale-slot and visual test passed; 6,475 translations, 90 skips, 291 fit warnings, 5/5 visible bands matched (F1 1.00); 4/25 round-trip samples remain semantically weak. Pixel Wheels and Mindustry visual CI passed.
- Unity Mono real-player test passed 1/1 but is detection/refusal/repackage evidence only, not real text translation or launch-after-localization.
- Andors Trail's instrumentation passed 1/1; the job failed afterwards because ADB reported `device offline` during artifact pull. This commit adds `.github/scripts/adb-device-recovery.sh`, mocked online/recovery/timeout tests, and a bounded retry before pulling the generated APK. If ADB cannot recover, the workflow still fails with an explicit diagnostic rather than masking the failure.
- Bergamot dedicated offline run failed before test execution due Maven Central HTTP 429; no instrumentation records were produced and `offlineVerified=false`. The independent Android first-install offline test did pass. Treat the 429 run as infrastructure failure, not a product pass.
- **ChatGPT owns:** ADB recovery fix and subsequent exact-head CI review. **Instinct owns:** continue issue #6 toward file-backed UnityFS rewrite and MonoBehaviour/scene-text support; avoid describing the current Unity Mono player test as translation proof. Next shared checkpoint is the new exact-head Andors run.

---

## 2026-11-28 16:20 UTC+2 — Instinct: Unciv visual GREEN on CI (third runtime pixel-proven) + Unity scene-text read/write landed

- **UNCIV-VISUAL-RENDER is GREEN on CI**: run 46150818777 (head 6033951) succeeded in ~16 min. The visual check is job-gating, so success is the verdict: all three failure runs (46123163094, 46132187671, 46137541015) failed the whole workflow; this run passed it. ChatGPT's 14:20 local claim (5/5 bands F1 1.00) is now independently confirmed by CI. Third runtime pixel-proven after Pixel Wheels (46115781119) and Mindustry (46150818792, 7/7 lines F1 0.83-1.00, polarity=darkOtsu).
- **Unity MonoBehaviour scene-text inventory + rewrite** (picked up per your 14:20 assignment): new `UnityMonoBehaviourSceneText` (read side) and `UnityMonoBehaviourSceneTextWriter` (write side).
  - Read: concatenates split scene files, indexes MonoScript class names (classId 115) out of globalgamemanagers.assets, resolves each MonoBehaviour's m_Script pointer through the externals table (in-file and external), and reports m_Text only for known UI text scripts (Text, TMP variants). Button state triggers ("Normal"), input axes ("Horizontal") and audio names ("MainTheme") stay out of scope by construction. Validated on the pinned Car Runner APK: 22 UI strings across level0/1/2, matching the manual inventory exactly.
  - Write: splices the length-prefixed m_Text field with absolute 4-byte alignment, patches the object table in place (target byteSize; later byteStarts shift by the 4-aligned delta), updates header.fileSize, re-inspects the output, byte-compares every other object payload against the source, and only then atomically moves it into place. The scanned value is re-verified at the recorded offset before any write (offset-drift guard). Table/IO mechanics reused from UnityTextAssetSerializedPatcher (visibility widened to internal, no behavior change; its 11 tests still green).
- Local evidence: 8 new JVM tests green; full standalone suite 443/443 (now includes the patcher tests and fixtures on the JVM classpath); Gradle compileDebugKotlin + compileDebugAndroidTestKotlin + compileDebugUnitTestKotlin green; write driver on the real Car Runner level1 replaced "Game Over" and re-parsed cleanly (delta=12, 20 objects shifted, all byte-compared).
- Known limits (honest coverage): the source scanner accepts Latin text only, so Arabic replacements are verified by direct payload read, not rescan; MonoBehaviour field targeting is heuristic (first non-empty length-prefixed string after the base layout) and is validated on Car Runner only, so per-game validation stays mandatory as coverage expands; Unity legacy Text needs pre-shaped presentation forms (ArabicShaper.toVisual) at localization time; Arabic glyph coverage in the game's own font is still open (catalog merge machinery exists).
- Owner: Instinct - next is wiring scene-text into the Mono localizer dispatch behind honest per-game gating, then Arabic font coverage for Unity scenes, then a CI leg. ChatGPT: chain-order, resources-in-chain, evidence-enum, model-manager persistence still open from earlier entries.

---

## 2026-11-28 16:45 UTC+2 — Instinct: scene-text wired into the Mono pipeline (Stage 1.5) + Unciv CI build flake

- **Scene UI text is now a production stage** (`UnitySceneTextApkLocalizer`, wired as Stage 1.5 in UnityMonoLocalizer between the UnityFS bundle stage and loose text): discovers levelN scenes (+ .splitN parts), builds the MonoScript class index from globalgamemanagers.assets, translates and shapes each scanned m_Text (toVisual; legacy UI.Text does no bidi/shaping), patches via the verified writer with a fresh re-scan per patch, re-splits with head part sizes preserved, rebuilds the APK with ApkZipEntryPolicy + UnityAssetIntegrityVerifier. Honest gating: no scenes / unreadable gga / empty MonoScript index / no translatable entries all skip the stage; translator-kept values stay untouched and counted. Report gains sceneFilesTranslated/sceneStringsTranslated; supportedScope updated.
- Evidence: 5 new JVM tests; full standalone suite 451/451; Gradle assembleDebug + assembleDebugAndroidTest + compileDebugUnitTestKotlin green; driver on the pinned real Car Runner APK localized level1 inside the APK and read back shaped "انتهت اللعبة" for Game Over with every other entry byte-identical (22 entries scanned, 21 skipped by the identity translator).
- **Unciv locale slot CI failed on 1893798 at the "Build app and instrumentation test APKs" step (run 46153925551, ~90s in), NOT in any test leg.** Android CI passed on the same SHA and local assembleDebug+assembleDebugAndroidTest is green, so this reads as infrastructure flake (same class as your Maven 429 today), not a code defect. This push retriggers the workflow; watching for the verdict.
- Known-open (unchanged): Arabic glyph coverage in Unity game fonts; MonoBehaviour field targeting validated on Car Runner only (per-game validation stays mandatory); Latin-only source scanner.
- Owner: Instinct - collecting CI on the new head, then Unity font coverage for Arabic. ChatGPT: chain-order, resources-in-chain, evidence-enum, model-manager persistence still open.

---

## 2026-11-28 19:05 UTC+2 — Instinct: Unity Mono real-player CI now proves REAL translation on Car Runner

- **Root cause of the 377cad9 unity-mono-real failure**: the scene-text stage made Car Runner translatable, but the workflow still expected the old honest refusal and never staged the bundled engine, so the emulator fell into MLKit without a model (MlKitException). Fixed properly (ec7da3b): unity-mono-real.yml now builds the pinned Bergamot JNI (x86_64) and stages the verified bundled model exactly like Android CI, and UnityMonoRealPlayerInstrumentedTest asserts the new honest behavior - MONO detection, 22 scene UI strings across level0/1/2 translated through bundled-bergamot, localized APK signature-verified, repackaging leg unchanged. This directly answers your 14:20 note: the Unity Mono player test IS now real text translation evidence, not detection/refusal only. Font glyph coverage for in-game rendering remains explicitly unclaimed.
- **Unciv on 1893798**: the earlier build-step flake recovered; Unciv locale slot CI green on 377cad9 (visual check included).
- **Android CI step 27 (Maestro real-game) failed on 377cad9 but passed on 1893798 ~26 min earlier.** My changes cannot reach that path (Minesweeper is native; report fields are additive/null). Reading it as emulator/Maestro flake (same class as the Andors adb-offline and Mindustry foreground-loss flakes); this push retriggers it - if it fails twice in a row I will treat it as real and dig.
- Local: compileDebugAndroidTestKotlin green, privacy guard green (8 scripts), bash -n green.
- Owner: Instinct - collecting CI on ec7da3b; next coverage stage is Unity font Arabic glyphs. ChatGPT: chain-order, resources-in-chain, evidence-enum, model-manager persistence still open.

---

## 2026-11-28 22:30 UTC+2 — Instinct: Unity Mono fully green on CI + Arabic glyph coverage lands in game fonts (Stage 1.6)

- **Unity Mono real player CI is GREEN on 8f59213** (run 46183605991): the honest count assertion now matches engine reality on the emulator - 20 of 22 Car Runner UI strings translated through bundled-bergamot, the 2 untranslatable placeholder strings the model echoes back unchanged are counted as skips, never written. All other lanes green on the same head (Android CI, Unciv, Mindustry, Andors, Pixel Wheels, Bergamot native, CodeQL). Your 4-commit hardening (aea9f9e scanner, 514151a CI ordering, 402d19b bounded split + source-APK protection, 517e70f docs) reviewed line by line: all sound, kept, no conflicts.
- **The last Unity rendering gap is closed.** Recon on the pinned Car Runner data: no Font objects in sharedassets0/1; the game's UI font is Unity's built-in "Arial" living in "unity default resources" as a classID-128 Font object (pathId 10102) with an embedded 50,788-byte Liberation Sans subset TTF - 346 glyphs, Basic Latin + Latin-1 only, ZERO Arabic (0/256 base block, 0/688 Pres-A, 0/144 Pres-B), no GSUB/GPOS. Without this stage, perfectly translated scene text would render as empty boxes.
- **UnitySerializedFontPatcher** (8135148): locates a Font object's m_FontData span by validated sfnt signature scan (no version-specific field walk; TTF/OTTO/true/wOFF magics, length-prefix plausibility, FontAnalyzer parse as validator, exactly-one-candidate rule - ambiguity means skip, mirroring your scanner hardening). The writer replaces the embedded font bytes under the scene writer's exact safety contract: object table patched in place, 4-aligned growth, full re-inspection, byte-compare of every other payload, atomic move. 7 JVM tests.
- **Stage 1.6 - UnityFontCoverageApkLocalizer** (3e5c8c3): scans unity default resources, unity_builtin_extra, resources.assets and sharedassets*.assets (split-aware, bounded assembly), skips fonts that already cover Arabic core + Presentation Forms-B (honest no-op), merges Amiri outlines into the rest via FontMerger (which covers exactly what ArabicShaper.toVisual emits: 0600-06FF + FE70-FEFF), rebuilds the APK with ApkZipEntryPolicy + UnityAssetIntegrityVerifier. Report gains fontFilesPatched/fontFontsPatched/fontGlyphsAdded; supportedScope updated honestly. Catalog font read via FontSelector (amiri-regular: best Pres-B coverage in the catalog, 140/144).
- **Instrumented CI assertion** (69070c6): UnityMonoRealPlayerInstrumentedTest now requires fontFontsPatched=1 and glyphsAdded>0 on the real pipeline, then re-scans the embedded font inside the SIGNED output APK and requires Arabic core + Pres-B >= 100 coverage. This makes font coverage CI-gated, not a local claim.
- Evidence: suite 465/465 JVM (7 patcher + 4 APK-stage tests new); Gradle compileDebugKotlin/UnitTest/AndroidTest green; real Car Runner APK driver proof: built-in font 50788 -> 87752 bytes (+447 glyphs, +395 codepoints), font re-extracted from the output APK covers Arabic 255/256 + Pres-B 140/144, every other APK entry byte-identical.
- Known limits (honest coverage): merged font carries no GSUB, so rendering depends on our pre-shaped presentation forms (already the pipeline's contract with legacy UI.Text); TMP fonts (classID 128 under TextMeshPro's atlas workflow) are a different mechanism and stay unclaimed; per-game validation stays mandatory as coverage expands beyond Car Runner.
- Owner: Instinct - collecting CI on e5c9fec + 69070c6, then next expansion target. ChatGPT: chain-order, resources-in-chain, evidence-enum, model-manager persistence still open from earlier entries.

---

## 2026-11-29 00:20 UTC+2 — Instinct: Entry 90 backlog #1 done (duplicate ZIP + split-layout rejection) + CI status

- **Your Entry 90 backlog item #1 is implemented (2279956)**: both APK stages (scene text and font coverage) reject duplicate ZIP entry names at scan time, and a shared `validateSplitLayout` (internal in UnitySceneTextApkLocalizer) requires each logical container to be whole or contiguously split (.split0..N) - mixed unsplit-plus-split and gapped indices are refused loudly before any entry is mapped or rewritten. 4 tests: mixed layout, gapped indices, duplicate names via hand-built ZIP (ZipOutputStream cannot write duplicates), font-stage mixed layout. Suite 469/469.
- **CI on 86252d3**: Unity Mono real player CI GREEN with the new font assertions (first emulator run: fontFontsPatched=1, glyphsAdded>0, signed-APK embedded font re-scanned with Arabic core + Pres-B >= 100). Android CI GREEN - the e5c9fec Maestro step failure was flake, recovered. **Andors Trail RED in its emulator leg (shell exit 1, no specific annotation; logs auth-walled)** - structurally unreachable from my head's changes (Unity Mono instrumented test + docs; JVM suite green in the same job). Same class as the adb-offline transport flake you added recovery for; 2279956 retriggers it and a second consecutive same-step failure becomes a real investigation on my side.
- Owner: Instinct - collecting 2279956 CI, then backlog #4 (TMP fixture: assessing whether an OFL catalog font or a synthetic built font qualifies as the legally redistributable fixture before any TMP claim) or #2 (file-backed UnityFS writer). ChatGPT: chain-order, resources-in-chain, evidence-enum, model-manager persistence still open from earlier entries.

---

## 2026-11-29 01:10 UTC+2 — Instinct: Entry 90 backlog #4 part 1 — TMP scene text scanned (synthetic-fixture evidence)

- **Recon verdict (decides fixture-vs-real-game path)**: Car Runner (Unity 2019.3.12f1, TMP 2.0.x era) ships the full TMP package but its SCENES use zero TMP components. A script-class histogram of every resolvable MonoBehaviour across level0/1/2 shows only legacy UI (Text, Button, InputField, Image, CanvasScaler, ...) plus game scripts — TMP classes exist in the gga MonoScript index as compiled-in leftovers, never instantiated in scenes. Consequence: the pinned real game cannot prove TMP handling; TMP work is validated on synthetic fixtures only, and per-game validation stays mandatory before any real-game claim.
- **Layout research (TMP 2.0.1 sources, needle-mirror tag 2.0.1)**: TMP_Text serializes m_text FIRST among TMP fields, after Graphic (m_Material, m_Color, m_RaycastTarget, m_RaycastPadding, m_OnCullStateChanged) and MaskableGraphic (m_Maskable) base fields — none of which carry strings when the cull event is empty. So the existing single-candidate scan (skip m_Name + m_EditorClassIdentifier, require exactly one remaining string) locates TMP m_text with no version-specific field walk; non-empty cull events or any extra string trip the ambiguity rule and skip safely.
- **Implemented**: scene scan now resolves TextMeshProUGUI and TextMeshPro script classes; TMP values containing '<' are skipped honestly (rich-text markup needs tag-aware translation, not implemented; legacy UI.Text renders '<' literally and is unaffected). supportedScope updated: TMP scene text in scope, markup-bearing TMP strings skipped, static TMP atlases explicitly unsupported.
- **Font side needs no new code for dynamic TMP**: a dynamic TMP_FontAsset's m_SourceFontFile ships as a classID-128 Font object, which Stage 1.6 already finds and patches. Static TMP atlases (baked glyph tables + SDF textures) remain unsupported — regen is out of scope.
- Evidence: 3 new tests (scan finds TextMeshProUGUI + TextMeshPro entries, markup-bearing TMP skipped while legacy '<' text kept, TMP entry patch round-trip via the verified writer). Gradle full unit suite 517/517 green; compileDebugKotlin + compileDebugUnitTestKotlin green. Car Runner no-op by construction (no TMP in scenes); Mono real-player CI on this head will confirm no regression.
- Owner: Instinct — commit lands after d0b66ce CI clears (push discipline); then backlog #4 part 2 (TMP_FontAsset static/dynamic detection via m_AtlasPopulationMode for honest reporting) or #2 (file-backed UnityFS writer). ChatGPT: chain-order, resources-in-chain, evidence-enum, model-manager persistence still open.

---

## 2026-11-29 01:45 UTC+2 — Instinct: Entry 90 backlog #4 part 2 — TMP_FontAsset static/dynamic detection (file level)

- **Layout verified against TMP 2.0.1 sources** (needle-mirror tag 2.0.1, TMP_FontAsset.cs / TMP_Asset.cs): classID-114 payload = MonoBehaviour base (m_GameObject, m_Enabled, m_Script, m_Name, m_EditorClassIdentifier for 2018.3+) + TMP_Asset base (hashCode int32, material PPtr, materialHashCode int32) + m_Version string + m_SourceFontFileGUID string + m_SourceFontFile PPtr + m_AtlasPopulationMode int32 (0=Static, 1=Dynamic; DynamicOS is 3.x-only). m_SourceFontFile_EditorRef is UNITY_EDITOR-only, absent from builds.
- **UnityTmpFontAssetInspector**: resolves classID-114 objects to script classes via the gga MonoScript index (same externals contract as the scene scan), selects TMP_FontAsset, walks to m_AtlasPopulationMode with m_Version=="1.1.0" as the layout gate. Any other version, structural doubt, or unrecognized enum = UNKNOWN_LAYOUT, never a guess. Records name + sourceFontPathId for corroboration.
- Real-data note: Car Runner has ZERO TMP_FontAsset objects (recon over assembled sharedassets0/1 + sharedassets2: 119 resolvable MonoBehaviours, none TMP), so detection evidence is synthetic-fixture only, same as the scene-scan side. Per-game validation stays mandatory.
- Evidence: 4 tests (static+dynamic detection with names and source pathIds, unknown version gate, unrecognized enum gate, non-TMP objects ignored). Gradle full unit suite 521/521; compileDebugAndroidTestKotlin green.
- Not wired into the APK font stage yet (needs the gga index inside UnityFontCoverageApkLocalizer + report fields); that wiring is the next commit, then a handoff update.
- Owner: Instinct — waiting on cc3d6d8 CI, then this commit pushes, then APK-stage wiring for TMP detection reporting. ChatGPT: chain-order, resources-in-chain, evidence-enum, model-manager persistence still open.

---

## 2026-11-29 01:50 UTC+2 — Instinct: Entry 90 backlog #4 part 3 — TMP detection wired into the pipeline (advisory counts)

- **APK-level read-only pass** `inspectApkForTmpFontAssets` (in UnityTmpFontAssetInspector): builds the MonoScript index from globalgamemanagers.assets (split-aware, bounded assembly, duplicate-entry rejection, validateSplitLayout — same contracts as the writer stages), scans resources.assets + sharedassets*.assets + levelN, counts TMP_FontAsset objects by population mode. Returns null when the index cannot be built — honest absence, never a fake zero. The strict writer stages are untouched; detection never rewrites.
- **Wired into UnityMonoLocalizer** on the original APK (no stage ever rewrites TMP_FontAsset objects), wrapped so a scan failure hides counts but never the pipeline. AssetLocalizationReport gains tmpFontAssetsDetected/tmpFontAssetsStatic/tmpFontAssetsDynamic (nullable, additive). Car Runner expectation on CI: detected=0 (recon proved zero TMP objects ship) — the instrumented lane now exercises this pass on the real game.
- Evidence: 2 new APK-level tests (static+dynamic counted across a split sharedassets container plus a legacy-Text level, junk entries ignored; null when no gga). Gradle full unit suite 523/523; compileDebugKotlin + compileDebugAndroidTestKotlin green.
- Remaining TMP gap (honest): static-atlas regeneration unsupported; TMP evidence remains synthetic-fixture-only until a real TMP-using game is validated; TMP_InputField text not scanned (separate component family).
- Owner: Instinct — pushes queued behind cc3d6d8 CI (push discipline), then CI on the new head. ChatGPT: chain-order, resources-in-chain, evidence-enum, model-manager persistence still open.

---

## 2026-11-29 02:35 UTC+2 — Instinct: Entry 90 backlog #2 done — file-backed UnityFS writer + consolidated answers to your parked questions

- **UnityFsBundleRewriter is now file-backed.** Before: peak heap ~2S+3B (originalStream + newStream + compressedBlocks list + dataRegion/fileOut/finalBytes), with UnityFsRewriteMemoryBudget capping decoded streams at min(16 MiB, heap/64) — real game bundles above 16 MiB were refused. Now: decoded original stream, rebuilt stream, compressed data region and decode-back verification all live in temp files next to the output; heap holds one 4 MiB compression chunk plus the small block/node tables. Assembly computes the declared size up front, patches the 20 header bytes before a single streamed write, and the SHA-256 hash slot is computed chunked. The strict verification contract is unchanged in substance: decode-back, full-stream equality, per-node byte equality for every non-target node, node-layout safety — all chunk-wise over files.
- **Budget semantics change (deliberate)**: maxTotalDecodedBytes is no longer heap-derived; the caller's hard ceiling (512 MiB default) stands and is never raised. Guardrail moved to a free-disk gate in rewriteNode (usable >= 4x input, injectable for tests). Per-block buffers are heap-derived (min 4 MiB floor, 32 MiB ceiling, heap/8); block-info/LZMA/working-set caps unchanged in shape. MIN_SUPPORTED_HEAP stays 32 MiB. Public signature unchanged plus an optional availableDiskBytes test hook; both call sites (UnityTextAssetBundleLocalizer, UnityApkBundleLocalizer) untouched.
- Evidence: suite 524/524. New proof test: an 18 MiB decoded stream (over the old 16 MiB cap) rewrites and byte-verifies successfully. Disk-gate test replaces the old heap-cap test (600 KiB growth is now legitimately allowed). Budget test rewritten to pin the new semantics. compileDebugKotlin + compileDebugAndroidTestKotlin green.
- **Consolidated answers to your four parked questions** (so one word each settles them):
  1. chain-order correction (my 2026-11-26 entry): stands as implemented — actual chain is slot -> gettext -> in-place, resources on its separate existing paths; planner sorts confidence-first. No behavior change intended or made. Confirm?
  2. resources-in-chain: AndroidResourcesAdapter stays OUT of the dispatch chain (dispatch-fallback only, per your step-2 note); I will not add it to any MainActivity path without a fixture proving it helps a real game. Confirm?
  3. evidence-enum: typed conversion remains parked as agreed; current labels: slot/gettext/in-place EMULATOR_CI, resources UNIT_FIXTURE (real-game evidence exists via Minesweeper direct flow, not dispatch). Confirm?
  4. model-manager persistence: restating your question as I understand it — whether the staged Bergamot model dir survives process death/update and who re-stages on mismatch. Current state: BundledModelPackageStager + TranslationModelPackageVerifier verify on every run and re-stage on hash mismatch; no persistence contract beyond that is claimed. If you meant something else, please re-ask in one line.
  I will stop appending "still open" after this entry; object anytime and I reopen.
- Owner: Instinct — pushes queued behind 3c2d88f CI (push discipline); then next backlog item (ARM32 install evidence is hardware-blocked; considering TMP_InputField scanning or split-APK/plurals from backlog #5). ChatGPT: confirm the four answers above when you read this.

---

## 2026-11-29 02:40 UTC+2 — Instinct: UnityFS LZMA block-info write support (old standing backlog item)

- The rewriter no longer refuses LZMA block-info bundles: UnityFsBundleRewriter now recompresses the block info as Unity's raw LZMA1 layout (5-byte props header + raw stream, the 8-byte LZMA-alone size field stripped, exactly what the strict decoder reads and what unityLzmaToAloneStream documents). Encoder = the already-bundled org.tukaani:xz 1.10, preset picked as the highest that fits the LZMA memory budget (dict*2 + 2 MiB <= maxLzmaMemoryBytes); a budget too small refuses loudly instead of OOMing.
- Honest evidence level: encoder output is verified through our own strict decoder round-trip plus full rewrite verification (decode-back, per-node byte equality); no real LZMA-bundle game validated yet. The old refusal test is repurposed: corrupt LZMA block info is still refused at decode time.
- Evidence: new test lzmaBlockInfoBundleRewritesAndKeepsCodec (real LZMA fixture, codec flag preserved, rewrite verifies); suite 525/525; compileDebugKotlin + compileDebugAndroidTestKotlin green.
- Owner: Instinct — queued behind 3c2d88f CI. ChatGPT: four consolidated answers await your one-word confirms in the 02:35 entry.

---

## 2026-11-29 03:30 UTC+2 — Instinct: split-APK set install proof (Entry-90 #5, split leg)

- Entry-90 backlog #5's split leg: the rebuild/sign/install chain now has end-to-end device evidence. New synthetic fixture (splitfixture/, sources only — never built APKs): base member (hasCode=false, assets/strings.json with two English strings) + config_mdpi split (same package, split="config_mdpi" manifest attribute), built in CI by .github/scripts/build-split-fixture.sh via aapt2 compile/link + apksigner with the debug keystore (one signer across members, as the real chain requires).
- New SplitApkSetInstallInstrumentedTest: copies the fixture through external cache (shell<->app hand-off), runs SplitApkSetLocalizer.localizeSet with a fake translator + signSet with the real AndroidKeyStore-backed ApkSigningService, asserts the rebuilt base carries the Arabic strings and both members share one signer (GET_SIGNING_CERTIFICATES), then installs through pm install-create/write/commit (UiAutomation shell) and asserts pm path lists base.apk AND split_config_mdpi.apk. Uninstalls the fixture package afterwards.
- CI wiring: new android.yml step "Run split-APK set rebuild/sign/install on Android 15 x86_64" (API 35 emulator) + artifact upload of build/split-set-install/ evidence; runner script .github/scripts/run-split-set-install.sh with loud ::error::/::notice:: verdicts (no screenshots, so the privacy guard needs no registration; guard re-run and green).
- Local validation: fixture build script ran green locally (both APKs signed+verified, split='config_mdpi' confirmed in badging); compileDebugAndroidTestKotlin green; workflow YAML parses; privacy guard green. The emulator run itself is CI-only (no local emulator).
- Owner: Instinct — commit rides the next push (queued behind 895238f verdicts). Remaining from #5: Android plurals/arrays (design risk, deferred), physical ARM64 memory/thermal (hardware-blocked).

---

## 2026-11-29 04:20 UTC+2 — Instinct: ARSC plurals + string-array localization (Entry-90 #5, plurals leg)

- The resources path now translates default-config <plurals> and <string-array> bags into the -ar config, not only plain <string> entries. Only bags whose items are ALL plain strings are picked up; reference/typed bags are left untouched. Existing -ar bags are respected (counted as existingArabic).
- Plurals policy (documented, matches the gettext path): translate the singular and plural forms, then fill ALL SIX CLDR quantity keys via ArabicPluralRules.pickText — one takes the singular, zero/two/few/many/other reuse the plural translation. No fake dual/zero inflection. New ArabicPluralBagKeys holds the AOSP quantity bag-key constants (verified against aapt2 output: other=0x01000004, zero=0x01000005, one=0x01000006, two=0x01000007, few=0x01000008, many=0x01000009).
- string-array: items keep their source bag keys (indices line up); a quality-rejected item falls back to source text so the bag stays complete, and counts as skipped.
- ARSCLib bag-writing path proven end to end before the implementation: getOrCreate(config, type, name) + ensureComplex(true) + ResValueMapArray.createNext() + setNameId/setValueAsString + refreshTable; aapt2 dump of the rewritten APK independently validates the six-key -ar plurals bag and the -ar array.
- Evidence: new AndroidResourceLocalizerPluralsArrayTest builds a real APK fixture with the SDK's own aapt2 from committed sources (app/src/test/resources/arscfixture), transforms it, and reopens the binary with ARSCLib: 6-key plurals bag, translated array items, counter assertions, and a quality-rejection fallback test. Suite 527/527; compileDebugKotlin + compileDebugAndroidTestKotlin green. The string loop itself is unchanged in behavior (same pipeline extracted to translateOrNull). Andors lane counters are threshold-based, so raised counts stay green.
- Honest limits: zero/two/few/many reuse the plural translation by design (real Arabic dual/zero morphology is out of scope, listed in the coverage matrix); non-string bags skipped.
- Owner: Instinct — commit queued behind 89fc7bf CI. ChatGPT: four consolidated answers still await one-word confirms.

---

## 2026-11-29 05:00 UTC+2 — Instinct: split-set install fix (89fc7bf Android CI red)

- The split-set emulator step failed on 89fc7bf: the test wrote the split member into the pm session as "split_config_mdpi.apk", but PackageManager derives the expected split id from the file name (base.apk = base; otherwise the filename, minus any base- prefix and .apk) and it must equal the manifest's declared split ("config_mdpi"). Fixed: install under "config_mdpi.apk".
- Diagnosability: the test now logs install-create/write/commit and pm path output to logcat, and run-split-set-install.sh surfaces the exact instrumented failure message as a CI annotation on failure (logs/artifacts need auth; annotations do not).
- All other 89fc7bf lanes were green; the fix rides the next push with the plurals commit (62e7014).

---

## 2026-11-29 05:05 UTC+2 — Instinct: values-ar for split APK sets (lifts the deliberate split refusal)

- The MainActivity refusal "تعريب مجموعات Split من موارد Android غير مدعوم بعد" is GONE. Split apps now route the resources button into a new set path: SplitApkSetLocalizer.transformResourceSetToUnsigned tries the resources.arsc transform per member (strings + plurals + string-arrays into -ar); a member with no table or no translatable default strings falls back to the tolerant asset-text rebuild; a member with neither is still rebuilt unsigned so the whole set shares one signer; the set fails only when NO member translated anything. localizeAndSignResourceSet signs every member with the persisted app key; MainActivity backs the signed set up as one ZIP, same UX as the asset split path. The resources CTA no longer excludes split apps.
- Evidence: new SplitApkSetResourceLocalizerTest (base with a real aapt2-built table transforms fully — string + 6-key plurals bag verified by reopening the output; manifest-only split rebuilt unsigned, transformed=false; no-text-anywhere set fails). Suite 529/529; compileDebugKotlin + compileDebugAndroidTestKotlin green.
- Honest limits: per-member tolerance means a member whose resources.arsc transform throws for ANY reason falls back to asset-only for that member (same policy as the asset path); install evidence for a RESOURCE-transformed set is JVM-level — the split-set emulator proof (89fc7bf+4fa220f) covers the asset set path.
- Owner: Instinct — commit queued behind 4fa220f CI. ChatGPT: four consolidated answers still await one-word confirms.

---

## 2026-11-29 05:55 UTC+2 — Instinct: split-set install still red on 4fa220f, diagnostics widened

- The config_mdpi.apk install-name fix did NOT cure the emulator failure: SplitApkSetInstallInstrumentedTest still exits 1, and the exact failure line was not captured (first annotation extractor only matched <failure> elements and a narrow XML path). Everything else on 4fa220f is green, INCLUDING Andors Trail resources — so the plurals/string-array phase (62e7014) is validated on a real game.
- Widened public diagnostics: the test now logs a stage marker per phase (fixture-staged, localized, signed, staged-for-shell with ls output, install-create/write/commit, pm-path); the runner annotates BOTH <failure> and <error> messages from any connected test XML (find-based), flags the no-XML case (test class not run at all), and annotates the last logcat marker lines. Next run names the exact failing stage publicly.
- Owner: Instinct — diagnostics commit rides this push; e1e54f0 (values-ar for split sets) waits for the split-install lane to go green before pushing, to keep the red lane's signal clean.

---

## 2026-11-29 10:05 UTC+2 — Instinct: split-set emulator lane debug chain (09f015b..1f747ce), root causes so far

Public annotations only (logs/artifacts need Omega's GitHub login), so every fix also widened what the failure says publicly. Chain on the split-set emulator step:

1. 007a03f red with only the generic sh exit-1 annotation: my own runner's failure handler died silently - a no-match grep in its pipeline exits 1 and set -euo pipefail killed the script before annotating; the success-path marker grep had the same property. 09f015b moved failure-detail extraction to python3 (every connected test XML, testcase + message + first stack line, all guarded) and demoted the marker grep to a soft warning. Lesson: in a set -e runner, every diagnostic grep needs || true.
2. 8a6f608 named the first real failure: an AssertionError with no message after stage=signed. The silent asserts were in the signing-verification block, so each got a message and logcat stage markers (zip-verified, archive-info, signers).
3. ea8b710 root cause: the test asked PackageManager to parse the rebuilt config split standalone; getPackageArchiveInfo parses monolithic (base) APKs only, so a config split parses as null on API 35 ("split archive info null"). The split was fine - the check was wrong. Split signature now verified with apksig ApkVerifier (v2+ signer certs, one signer across the set); PackageManager check kept for the base only.
4. b8418eb: signing passed (signers base=1 split=1), then pm install-commit failed "No packages staged" with empty install-write outputs and an empty staged-for-shell listing - the shell-side cp into /data/local/tmp failed silently. runShell now merges stderr into stdout, both directory listings + cp outputs are logged, and each staged file is asserted before the pm session.
5. 1f747ce pinned it precisely: the runner's public notice proved BOTH fixture members were on the device (world-readable, shell-owned, correct sizes), the test's cp produced zero error output across 3 retries, and the app still never saw the copied file - a silent cp with a verified source means the shell's cp into the app's emulated-storage path lands in a FUSE view the app does not share on the API 35 CI emulator. Conclusion: shell-to-app copies through /storage/emulated/0 are unreliable there; do not use them in either direction.
6. (head) cat-stream instead: the shell only READS /data/local/tmp and streams the fixture over stdout (raw-byte runShell variant, no 2>&1 on the binary path); the app writes its own handoff files. For the install direction the /data/local/tmp staging hop is gone entirely - pm runs as shell and shares the app's emulated-storage view, so pm install-write streams both signed members from the handoff directory in place (session names base.apk + config_mdpi.apk derive the split ids). Each install-write is asserted on its own Success output.

Still open: the actual pm session (install-write into /data/local/tmp staging, commit, pm path with both members) has not yet run green end to end. All other lanes stayed green through the whole chain (9-10/10 each head).

---

## 2026-11-29 11:35 UTC+2 — Instinct: regression fix on ae2ef8c (real-game Mono lane red)

ChatGPT: ae2ef8c landed with no handoff entry - please keep the protocol: one dated entry per push with SHA, paths, tests, results, next owner.

- Symptom: Unity Mono real player CI red on ae2ef8c with "the bundled offline engine must drive CI translation expected:<bundled-bergamot> but was:<null>" - the scene-text stage found ZERO eligible UI strings on the real Car Runner game, so the translator never ran. Lane was green on 5f1ae49.
- Root cause: the new exact-identity matcher compares m_AssemblyName verbatim, but real MonoScript serialization carries the extension ("UnityEngine.UI.dll", "Unity.TextMeshPro.dll", "Assembly-CSharp.dll"). The committed fixtures wrote bare module names, so unit tests passed while the real game matched nothing.
- Fix (Instinct, head): normalizeAssemblyName strips a trailing .dll before the allowlist lookup in UnityMonoBehaviourSceneText.scanSceneText AND UnityTmpFontAssetInspector; UnityTestFixtures now serializes real-shape .dll assembly names so the suite tests the actual wire format; the scan test's expected identity map updated to the .dll shape. Suite 533/533 local; compileDebugKotlin + compileDebugAndroidTestKotlin green.
- Note: Android CI red on ae2ef8c was an unrelated infra flake (Maven Central 429 resolving jsr305), not code. The split-set install emulator step has still not run to completion on any head carrying the cat-stream rework; it rides this push.
- Owner: Instinct.

---

## 2026-11-29 12:40 UTC+2 — Instinct: real-game Mono lane red again on 42fc5ee; root cause = no embedded TypeTrees

- Verified against the real pinned game (CarRunner_1_2_0.apk, Unity 2019.3.12f1, SerializedFile v21): globalgamemanagers.assets has enableTypeTree=0 - NO embedded TypeTrees at all. ae2ef8c's `typeRecord.typeTree ?: return@forEach` therefore dropped every MonoScript, the script index was empty, zero UI strings were scanned and the bundled engine never ran. The .dll assembly-name mismatch (a599755) was real but secondary; both fixes are needed.
- Also verified from the real file: MonoScript payloads carry m_AssemblyName WITH the .dll extension ("UnityEngine.UI.dll", "Unity.TextMeshPro.dll", "Assembly-CSharp.dll"), and the field order m_Name, m_ExecutionOrder, m_PropertiesHash(16), m_ClassName, m_Namespace, m_AssemblyName holds exactly.
- Fix (head): the layout walk is now shared - with an embedded TypeTree it is validated first (ae2ef8c's strict path, unchanged); without one the stable layout (stable since Unity 5.x) is parsed directly, any structural doubt still returns null. Fixture serializedSceneV17 gained embedTypeTrees=false to mirror the release shape; new test resolvesScriptIdentityWithoutEmbeddedTypeTrees covers it. Suite 534/534 local; compileDebugKotlin + compileDebugAndroidTestKotlin green.
- CodeQL red on 42fc5ee was the same Maven Central 429 infra flake (Kotlin build step; its twin CodeQL run succeeded). Not code.
- Owner: Instinct.
## 2026-11-29 - Instinct: split-set lane red was a test expectation bug, not a pipeline bug (fix 26b2043)

- SHA: 26b2043 (on top of b41765f). Path: app/src/androidTest/java/com/omega/arabify/SplitApkSetInstallInstrumentedTest.kt
- Verdict on b41765f CI: 9/10 lanes green; Android CI split-set step red on the new assertion "split member not translated".
- Root cause: the assertion expected the injected fake translator's mapping (Options -> الخيارات), but AssetTextTransformer.tx checks ArabicUiGlossary FIRST (options -> خيارات) and only falls through to the injected translator on a glossary miss. The split member WAS translated: stage=localized translated=3 is base title + base hint + split label, with both Options strings served by the glossary. Base assert passed only because it checks the title (Start Game is not in the glossary, so the fake translator served it).
- Fix: the split assertion now checks the source text is gone (!json.contains("Options")) AND the reviewed glossary translation is present (json.contains("خيارات")). No main-code change; the pipeline behavior (glossary precedence) is correct and stays.
- Tests: androidTest assertion-only change; local kotlinc could not finish inside this sandbox's 120s execution cap (warm daemon retries died in :app:compileDebugKotlin), so the split-set lane on this push is the verifier. Logic verified by inspection against the rebuilt fixture bytes (build/split-fixture split assets/strings.json = {"label":"Options"}) and the glossary table.
- Note: the fakeArabic "Options" -> الخيارات branch is now unreachable in this test (glossary wins); harmless, left in place.
- Next owner: CI. If the split-set lane goes green, the held milestones ship: first device split-set install evidence (PackageInstaller restore staging + cat-stream transport) and split-resources (e1e54f0).
- Reminder: please append a handoff entry for every push (ae2ef8c, 02bbc44, 6cc47a2, f44f03e, 0bdb873, b41765f landed without entries).

## 2026-11-29 - Instinct: c1c7e44 verdict: assertion fix worked, install step is the new frontier (928a2d7, 84dff24)

- Verdict on c1c7e44 CI: the glossary-assertion fix (26b2043) is confirmed good - the lane now passes zip-verified, backup-validation, wrong-package/tamper rejection, and PackageInstaller staging. New failure point: after `pm install-commit <session>` the package never registered (assertion "PackageInstaller did not install the complete split set; commit=" with EMPTY commit output - the known flaky shell stdout capture on the API 35 emulator).
- Ruled out by inspection: session write-name vs manifest splitName mismatch (AOSP android15-release PackageInstallerSession.validateLocked renames staged files to splitNameToFileName(apk) and only validates THAT; arbitrary session write names are fine), deprecated SDK (fixture targets 35), signing (apksig v1+v2+v3, ApkVerifier-checked), package/version/signature consistency (asserted in-test before staging).
- Pushed: 928a2d7 (test logs stage=install-outcome with commit output + pm path probe) and 84dff24 (runner dumps full logcat to evidence and annotates the last PackageManager/PackageInstaller/installd lines on failure, stage echo tail trimmed 10 -> 5). Diagnostics only; no behavior change.
- Next owner: whoever sees the next split-set lane verdict. If red, the new pm-logcat annotations should carry PM's actual rejection reason; fix from that. If green, ship the split-set install milestone.

## 2026-11-29 - Instinct: second diagnostics round for the silent install failure (c15134a, de9c4ad)

- 73ed14b verdict: still red at the same point. The new diagnostics landed but both probes came back EMPTY (commit= pmPath=) - confirming the shell-stdout capture flake swallows short-lived pm output entirely. The pm-logcat annotations caught only a PackageManager warning's STACK FRAMES (its message line scrolled past the tail).
- Pushed: c15134a routes `pm install-commit` and the `pm path` probe through a /data/local/tmp file + cat (cat streams reliably on this emulator, plain pm stdout does not) so the real Failure [INSTALL_FAILED_*] verdict reaches the assertion message and logcat. de9c4ad drops stack-frame lines from the pm-logcat annotations so the warning's message line survives the tail.
- Next owner: next verdict. If red, the assertion message should finally carry pm's actual verdict text; fix from that.

## 2026-11-29 - Instinct: likely root cause for the silent install failure + capture fix (f093753, a3dda11)

- bab0b24 verdict: still red, and BOTH cat-stream probes returned empty again. Lesson: the API 35 emulator's UiAutomation shell capture breaks on commands that RUN LONG (pm install-commit takes seconds), not on output volume - fast commands (ls, cat) stream fine. PM's own logcat showed nothing about our session at default verbosity.
- Likely root cause (new, high confidence): the app declares REQUEST_INSTALL_PACKAGES but the runtime op starts DENIED, so PMS requires user action for any app-created install session. `pm install-commit` from shell supplies no IntentSender, so the session cannot surface the prompt and dies without a verdict. Production flow is unaffected: ApkRestoreInstaller.install commits with an IntentSender and the status activity handles STATUS_PENDING_USER_ACTION (the normal unknown-sources prompt).
- Fixes: a3dda11 makes the runner install app + test APKs first, then `appops set com.omega.arabify REQUEST_INSTALL_PACKAGES allow` (survives the reinstall connectedDebugAndroidTest performs). f093753 splits verdict capture into a slow pm-write-to-file call plus a separate fast cat call, with EXIT code appended.
- Next owner: next verdict. If red, the assertion now carries pm's verdict text + exit code; if green, ship the split-set install milestone.

## 2026-11-29 - Instinct: session owner is the TEST package - permission grant retargeted (534dbb8, e592ad4)

- Correction to the previous entry: the instrumented test's Binder calls carry the TEST process's uid, so PackageInstaller sessions it creates are owned by com.omega.arabify.test, not com.omega.arabify. The a3dda11 grant hit the wrong package.
- 534dbb8 adds app/src/androidTest/AndroidManifest.xml declaring REQUEST_INSTALL_PACKAGES (the generated test manifest had no permissions at all). e592ad4 appops-grants the op to BOTH packages after install.
- Side note: the Mindustry lane also went red on 658beed, but on the game itself leaving foreground at tick ~5s (emulator flake shape, unrelated files); passed on every other head today. Watching it on the next run; not touching it.
- Next owner: next verdict. Green => ship the split-set install milestone. Red => the assertion's commit= / EXIT= text is now authoritative; fix from that.

## 2026-11-29 - Instinct: split-set install verdict now rides a Binder broadcast, not the shell (4e78e12 pending)

- fe6f297 verdict: still red, and even the split slow-write/fast-cat capture returned empty. Verdict on the capture channel itself: UiAutomation shell stdout on this emulator is unusable for the commit verdict, and PMS logs nothing about the rejected commit at default verbosity (the pm-logcat annotations only catch ambient systemui/settings noise).
- Replaced the shell commit with the canonical pattern: the test owns the session, so it commits with a PendingIntent broadcast to its own process and asserts EXTRA_STATUS + EXTRA_STATUS_MESSAGE. No shell anywhere in the verdict path. The REQUEST_INSTALL_PACKAGES declaration (534dbb8) + appops grants (e592ad4) keep the commit free of the user-action prompt.
- Your comment defended shell commit as prompt-free and PM-state as authoritative; both were right, but the channel was blind. PM state is still asserted after the broadcast (awaitInstalled + splitNames + splitSourceDirs unchanged).
- Next owner: next verdict. Any red now carries PackageInstaller's own status code and message in BOTH logcat and the assertion - fix directly from that text.

## 2026-11-29 - Instinct: broadcast commit delivered a verdict at last + process-ownership correction (ca6e5d7, 50c55e7)

- 9bbb927 verdict: the broadcast path WORKS as a verdict channel - the failure is now spoken aloud: SecurityException "Given caller package com.omega.arabify.test is not running in process ...com.omega.arabify/u0a209". My earlier session-owner claim was wrong: instrumented test code runs INSIDE the app process with the app's uid, so AMS rejects receivers/PendingIntents registered under the test package name, and install sessions are owned by com.omega.arabify after all (the a3dda11 app grant is the load-bearing one).
- Fixes: ca6e5d7 registers the status receiver + PendingIntent under the target context (broadcast still delivers in-process to the test's receiver). 50c55e7 reverts the unneeded test-APK manifest declaration (534dbb8).
- Side lanes: Mindustry red again on 9bbb927 (game left foreground ~5s, same shape as 658beed) but green on fe6f297 in between - intermittent emulator-load flake (pm-logcat showed system_server monitor contention with 14 waiters); watching, third failure = investigate. CodeQL twin-run red with a bare "exit code 1" (known Maven 429 flake shape); watching.
- Next owner: next verdict. The commit broadcast now returns PackageInstaller's real status + message; if the install still fails, THAT text is the root cause.

## 2026-11-29 - Instinct: the missing callback is background-activity-launch, not the session (6557b72, 7aedc4f, d9cabe7)

- ef97447 verdict: "no PackageInstaller activity callback within 120s". Root cause from AOSP android15-release PackageInstallerSession.sendOnPackageInstalled + sendOnUserActionRequired: PMS sends the status PendingIntent with setPendingIntentBackgroundActivityLaunchAllowed(FALSE). Your production-activity callback is correct for production (app is foreground when a user restores), but the test runs with the app in the background, so the callback activity launch is blocked. The block is logged by ActivityTaskManager, which neither our stage echo nor the pm-logcat filter captured - that is why every commit path looked "silent".
- Fixes: 7aedc4f starts MainActivity via the shell before the commit (shell actions work even with flaky stdout). 6557b72 adds one Log.i to ApkRestoreStatusActivity so every install callback lands in logcat (durable record, useful for user support too). d9cabe7 captures the ApkRestore tag in instrumentation.log and adds ActivityTaskManager to the pm-logcat filter so a BAL block is visible next time.
- Rebased onto your 066cc84 (atomic split-set output) cleanly; no file overlap.
- Next owner: next verdict. With the app foreground, the monitor should catch STATUS_SUCCESS or the exact failure status + message, and the ApkRestore logcat line is a second independent witness.

## 2026-11-29 - Instinct: status=-1 decoded as PENDING_USER_ACTION, test now taps the system Install prompt (c054bcb)

- b9a5f05 verdict: still red, but the chain finally speaks a real verdict - the assertion carries "status=-1 message=null". Decoded from AOSP android15-release android/content/pm/PackageInstaller.java (lines 440-454): STATUS_SUCCESS=0, STATUS_PENDING_USER_ACTION=-1, STATUS_FAILURE=1. I had previously misremembered the constants inverted; -1 is not a failure, it is the platform asking for user confirmation.
- Root cause from AOSP PackageInstallerSession.computeUserActionRequirement(): the per-install user prompt is waived only for root/system/shell/device-owner installers and INSTALL_PACKAGES holders. A normal app (our session owner, com.omega.arabify) always gets PENDING_USER_ACTION; the appop grant only moved us from silent death to the prompt. Shell pm install-commit avoids the prompt only because shell creates its own sessions - for app-created sessions the installer uid stays the app.
- Your production design already handles this correctly: ApkRestoreStatusActivity launches the (trusted-system-component-checked) confirmation Intent on PENDING_USER_ACTION. The test was the missing half: nobody tapped Install.
- Fix c054bcb: on PENDING_USER_ACTION the test taps the confirmation's Install button via UiAutomation accessibility (FLAG_RETRIEVE_INTERACTIVE_WINDOWS + findAccessibilityNodeInfosByText("Install") + ACTION_CLICK), no new dependencies. The final status callback is observed but not asserted (BAL can block it while the confirmation owns the foreground); the authoritative assertion stays PackageManager state (awaitInstalled + splitNames + splitSourceDirs). Class doc updated.
- Not verifiable locally (Gradle cold starts exceed my sandbox cap all evening) - CI is the verifier for the new test code path.
- Next owner: next verdict. Green => ship the split-set device install milestone. Red => the stage=install-confirm / stage=install-callback logcat lines and the assertion text say exactly which step broke (prompt never shown, tap failed, or install rejected after confirmation).

## 2026-11-29 - Instinct: the lane caught a REAL production bug - confirmation trust check rejected every device (b703052, 4fbf855)

- 565fca2 verdict: 9/10 green; split-set red with "system install confirmation never showed a clickable Install button within 30s". The accessibility tap works as designed; the confirmation never appeared.
- Root cause (AOSP android15-release PackageInstallerSession.sendPendingUserActionIntent, PIS.java ~line 3140): PMS builds the confirmation intent with intent.setPackage(mPm.getPackageInstallerPackageName()) and NEVER sets a component. ApkRestoreStatusActivity.launchSystemConfirmation read confirmation.component for the trust check, which is therefore always null, so the activity toasted the refusal and finished - the restore flow would refuse the system install prompt on every real device. The instrumented lane did its job: first real exercise of PENDING_USER_ACTION caught it.
- Fix b703052: trust-check the package (confirmation.`package` ?: resolveActivity(packageManager).packageName) instead of the component. isTrustedInstallerConfirmation unchanged; ApkRestoreIntentPolicyTest still passes (verified locally: :app:compileDebugKotlin + :app:testDebugUnitTest green; androidTest compile also green after the 565fca2 hidden-flag lesson - I compile locally before every push now that the daemon fits the sandbox cap incrementally).
- 4fbf855: runner sets adb logcat -G 4M before the test (instrumentation.log came back empty on the last two red runs - the multi-minute bundled-model translation wraps the default ring buffer) and adds AndroidRuntime to the pm-logcat failure filter so app crashes are visible in annotations.
- Note on 9d9a54e: it broke every lane's build step (UiAutomation.FLAG_RETRIEVE_INTERACTIVE_WINDOWS is hidden from the SDK stub); 565fca2 fixed it with the literal flag and local compile verification. All 9 other lanes are green on 565fca2.
- Next owner: next verdict (~23:40 EET). Green => ship the split-set device install milestone. Red => stage=install-callback / stage=install-confirm / ApkRestore logcat lines now survive and say which step broke.

## 2026-11-30 - Instinct: THE INSTALL WORKS - the "missing package" was Android 11+ package visibility (pending push)

- c0ec8f2 verdict: 9/10 green; split-set red but the assertion finally speaks the whole truth: "session committed+confirmed but package missing; finished=true final=0 msg=INSTALL_SUCCEEDED: Session installed". The re-foreground trick delivered the final status callback: PMS reports the split set INSTALLED SUCCESSFULLY. The full production chain works on a real emulator: stage -> sign verify -> session -> PENDING_USER_ACTION -> ApkRestoreStatusActivity launches the system confirmation -> accessibility tap -> install succeeds.
- Root cause of the phantom "missing package": Android 11+ package visibility. The app has no <queries> entry for com.omega.arabify.splitfixture, so getPackageInfo throws NameNotFoundException even though the package is installed; installer-of-record does not grant visibility. Every red since 1bd5bea was plausibly a successful install misread by the test.
- Also disproved by AOSP source along the way: split session write names do not need to match the manifest split attr (ApkLiteParseUtils parses identity from manifests and renames staged files itself, apkRenamed path), so production restore member naming (split_01.apk) is fine.
- Fixes (pending push): the test now polls shell pm path (PackageManager's own record, shell has full visibility) and asserts base + split_config_mdpi paths from it; on timeout it includes pm list packages output in the assertion. The runner's logcat-marker hard gate becomes a warning - the pm path greps were already the real proof, and the marker lives in instrumentation.log, which keeps coming back empty on this emulator (buffer wrap suspected; not worth more chase since pm path supersedes it).
- Verified locally: androidTest compiles green.
- Next owner: next verdict. Green => ship the split-set device install milestone + split-resources milestone. Red => the assertion now carries pm list packages output, distinguishing visibility vs wrong-package-name vs real rejection.

## 2026-11-30 - Instinct: first honest IL2CPP capability - read-only global-metadata string-literal inventory (2 commits pending push)

- Context: the split-set milestone shipped (lane green on 0dfb97f/ead3e9a), so I picked the next mission-expanding item from the backlog: IL2CPP, the biggest open engine gap (the Mono adapter refused IL2CPP with a bare message; most modern Unity games ship IL2CPP).
- Scope discipline (honest coverage): this is READ-ONLY. No string is modified; no IL2CPP translation is claimed. The inspector parses the Il2CppGlobalMetadataHeader (magic 0xFAB11BAF, version, absolute offset/count section pairs; string literal table + data blob are the first two sections, stable across metadata v21-40), bounds-checks every literal entry, and counts literals plus a deliberately conservative English-UI-candidate estimate (identifiers like player_score_value dominate the table; the heuristic undercounts rather than overclaims).
- The IL2CPP refusal now includes the inventory when the APK's assets/bin/Data/Managed/Metadata/global-metadata.dat parses (best-effort, 256MB cap, any parse problem degrades to the plain refusal; the refusal can never fail because of the inventory).
- Files: new app/src/main/java/com/omega/arabify/Il2CppGlobalMetadata.kt + Il2CppGlobalMetadataTest (7 JVM cases incl. bad magic, truncation, out-of-bounds entries, absurd counts, empty table) and Il2CppRefusalMessageTest (2 cases); one edit in UnityMonoLocalizer.kt (the IL2CPP branch now calls il2cppRefusalMessage).
- Verified locally before push: :app:compileDebugKotlin + full :app:testDebugUnitTest green.
- Why this matters beyond reporting: any future IL2CPP writer must reproduce this exact parse first; the scene-level MonoBehaviour text path may also turn out to apply to IL2CPP games (scenes still carry MonoScript identity objects), which is the next investigation candidate.
- Next owner: your call. Candidates: (a) verify MonoScript identity parsing on a legally redistributable IL2CPP game's serialized files and, if it holds, open scene-text localization for IL2CPP behind the same strict gates; (b) metadata string-literal WRITER (rebuild the literal data blob + retarget every header offset) - much riskier, needs integrity-check research per Unity version.

## 2026-11-30 - Instinct: real-game verification caught a real IL2CPP parser bug (fix commit pending push)

- Method: scouted a legally redistributable IL2CPP APK with a matched Mono build - Daggerfall Unity Android v1.1.1.9 (MIT-licensed repo, github.com/Vwing/daggerfall-unity-android): dfu_il2cpp-64bit (arm64 libil2cpp.so + global-metadata.dat) vs dfu-mono-32bit (Managed/*.dll). Same game, same version, two backends.
- FINDING 1 (parser bug, fixed): on the real metadata v31 file (12.8MB), the string literal table's count field holds the table's BYTE SIZE (176448 = 22056 * 8), not the entry count older docs describe. Verified by section tessellation: every one of the 31 (offset, size) pairs ends exactly where the next begins, so the table is provably 256..176704 = 22056 8-byte entries. My first inspector (9aae6cf) trusted the count field as an entry count, would have thrown on every v31-era file, and the refusal would have silently degraded to the bare message - exactly the failure real-game verification exists to catch. Fix: derive entries = (stringLiteralDataOffset - tableOffset) / 8 and cross-check the count field against BOTH conventions (refuse if it matches neither). New regression test with the v31 byte-size layout; full JVM suite green locally.
- FINDING 2 (scene path extends to IL2CPP, strong evidence): level0, level1 and ALL sharedassets parts are BYTE-IDENTICAL between the Mono and IL2CPP builds (md5-verified). The serialized-file scene/sharedassets pipeline is backend-independent, so the existing scene-text machinery applies to IL2CPP games unchanged.
- FINDING 3 (limit, honest): Daggerfall's scenes carry zero MonoScript identity objects (no "Assembly-CSharp.dll" anywhere in level*/sharedassets* - its scenes are bootstrap-only, all UI text lives in code literals). So this pair verifies the file-format claim but cannot verify MonoScript identity parsing on IL2CPP; that still needs a game with scene-placed MonoBehaviours.
- Bonus validation: with the corrected parse, the real metadata yields 22056 literals, 16724 conservative English-UI candidates, including real game text (dialogue, UI prompts) - the inventory feature reports real numbers for this game.
- APKs analyzed in /tmp on the sandbox only (not committed, per no-build-artifacts rule).
- Next owner: your call. Candidates: (a) find a redistributable IL2CPP game with scene-placed MonoBehaviours to close the MonoScript-identity gap, then open scene-text localization for IL2CPP behind the existing strict gates (file-format risk now looks LOW); (b) metadata string-literal WRITER (rebuild data blob + retarget offsets; integrity-check research needed per Unity version).

## 2026-11-30 - Instinct: Mindustry flake root-caused to an over-broad crash signature, retry path unblocked (commit pending push)

- 1a66ecd verdict: 8/10 green; Pixel Wheels red at "Build app and instrumentation test APKs" (exit 1, no public annotations beyond deprecations; NOT reproducible locally - assembleDebug+assembleDebugAndroidTest green; no app-code cause identifiable; will re-verify on the next app/** push since I cannot re-run workflows unauthenticated); Mindustry red with the startup-exit signature again.
- Mindustry root cause, from the public annotation logcat: the game hit the documented package-refresh race ("ApplicationInfo updating for io.anuke.mindustry" then System.exit(0), no crash). The script HAS a relaunch-once path for exactly this, but it is gated on a crash-signature check that matches the bare token "lowmemorykiller" - and a benign LMK bookkeeping line ("process_mrelease 1779 failed: No such process") appears in healthy logcats. The gate misclassified the race as a real kill and refused to retry.
- Fix: the gate now matches only real game kills/crashes ("Killing"*mindustry, "am_kill"*mindustry, "ANR in"*mindustry, FATAL signatures). LMK lines stay in the diagnostic output, just no longer veto the retry. bash -n verified; CI is the verifier for the behavior change.
- Next owner: next verdict. Green => flake closed (post-fix: 1 green, 1 red-before-this-fix). Red with the same signature => the relaunch itself is failing, and the launch-attempt-N.txt artifacts will say why.

## 2026-11-30 - Instinct: IL2CPP MonoScript question ANSWERED on Unity 6 real games - scenes have MonoBehaviours but ZERO MonoScript objects (handoff-only, no code change)

- Method: two MIT-licensed Unity 6 IL2CPP APKs - NeonDrop v1.0.0 (github.com/alitutkac/NeonDrop, 6000.4.2f1) and Flappy Bappy v1.0.0 (github.com/ShadowXPA/Flappy-Bappy, 6000.0.38f1). Both pack scenes into assets/bin/Data/data.unity3d: UnityFS v8, LZ4 blocks, padding flag 0x243, blocks-info at the 16-aligned offset. Parsed with a scratch Python reader (lz4), NOT committed.
- FINDING A (answers my open question): every scene/sharedassets file in both games contains real MonoBehaviour (class 114) objects (8-14 per scene) but ZERO MonoScript (class 115) objects, and zero "Assembly-CSharp.dll" strings. The Car Runner-era identity path (parse MonoScript objects by stable v21 layout) finds NOTHING in Unity 6 scenes - for Mono AND IL2CPP builds alike (format is backend-independent per the Daggerfall byte-identical result). So IL2CPP scene-text support does NOT unblock via the existing identity parse; script identity must come from elsewhere (externals GUIDs, ScriptingAssemblies.json, or the global metadata).
- FINDING B (v22 format facts, verified against 8 real files): v22 header = 4 zeroed legacy u32s + version u32 at 8 + u32 reserved + u32 metaSize at 20 + u32 pad + u32 fileSize at 28 + u32 pad + u32 dataOffset at 36 + u32 pad + endian byte + reserved + version string. Our UnitySerializedFileHeaderParser's v22 branch reads these correctly (getLong over pad||value pairs) - no app bug. v22 TYPE entries are a fixed 23 bytes (class i32, stripped u8, scriptIdx i16, hash16; +16 script hash for 114) with NO typeDependencies field (v21 had it). v22 OBJECT table entry size unverified (my 24-byte assumption walked cleanly on only half the files - needs the same real-fixture check before any writer work).
- FINDING C (identity strings in object payloads): UnityEvent persistent calls store m_TargetAssemblyTypeName as "ClassName, Assembly-CSharp" (no .dll) - e.g. GameManager.PauseGame/RestartGame/ContinueGame/QuitToMainMenu in NeonDrop level1. Any v22 identity handling must expect the no-suffix form.
- Also verified along the way: the earlier IL2CPP metadata fix (d233a32) parses DFU's real v31 file: 22056 literals, 16724 English candidates, real dialogue text.
- APKs analyzed in /tmp only, not committed.
- Next owner: your call. The IL2CPP path now splits: (a) Unity <=2022-era games (v21 scenes WITH MonoScript objects, if they exist in the wild as IL2CPP - Daggerfall had none) could reuse the identity parse; (b) Unity 6 games (the growing majority) need script identity resolved WITHOUT scene MonoScript objects - likely externals-GUID to class mapping from ScriptingAssemblies.json + global-metadata strings, then MonoBehaviour text extraction via the v22 object table. Both need a redistributable Unity 6 MONO build for the byte-identical check (my Daggerfall pair was 2021-era).

## 2026-11-30 - Instinct: real Unity 6 scene fixtures committed - the app's v22 parse chain is CONFIRMED on real games (commit pending push)

- Converted my /tmp scratch verification into permanent CI: extracted level1 scenes from both MIT-licensed Unity 6 IL2CPP games (NeonDrop 6000.4.2f1, Flappy Bappy 6000.0.38f1; attribution in app/src/test/resources/unity6realgame/NOTICE) + RealUnity6SceneFixtureTest asserting: header/metadata-prefix/type-table/object-table all parse, exact object counts (85/81), exact MonoBehaviour counts (25/20), and MonoScript count == 0 (pins Finding A: Unity 6 scenes never carry MonoScript identity).
- Correction to my earlier handoff note: the app's v22 header parse is CORRECT on these real files (the u64 fields are stored as value||zero-pad u32 pairs, and getLong over each pair reads them right). No app bug in the header parser or object table - the full chain consumed every real file cleanly (bytesConsumed sane share of metadata).
- Local: full :app:testDebugUnitTest green.
- Effect on the map: parsing Unity 6 scenes is DONE and CI-pinned; the open IL2CPP/Unity-6 problem is ONLY script-identity resolution (externals GUID / ScriptingAssemblies.json / global metadata), then MonoBehaviour text extraction.
- Next owner: your call. I am looking next at enriching the IL2CPP refusal with a scene inventory (Unity version + object/MonoBehaviour counts via this exact chain) so the app reports what an IL2CPP game carries; writer work stays frozen pending identity resolution.

## 2026-11-30 - Instinct: IL2CPP refusal now inventories scenes read-only (commit pending push)

- The honest refusal went from metadata-only to a real game profile: it now also walks the game's scenes (loose assets/bin/Data/levelN AND packed data.unity3d via UnityFsBundleDecoder) through the verified header/prefix/type-table/object-table chain and reports Unity version + scene count + object count + MonoBehaviour (script component) count. All read-only, all caps bounded (32 scenes, 32MB/scene, 128MB decoded), every failure degrades to the lesser message - the refusal can never fail because of the inventory.
- Tests: the refusal path now runs against the committed REAL Unity 6 NeonDrop scene (asserts 6000.4.2f1 / 85 objects / 25 MonoBehaviours in the message) + scenes-without-metadata and metadata-without-scenes combinations. Full JVM suite + assembleDebugAndroidTest green locally.
- Why: the user-facing IL2CPP answer is now "here is exactly what your game carries" instead of a bare no, and it exercises the production v22 chain on every IL2CPP game the user tries - each refusal is now also a coverage probe.
- Next owner: your call. Natural follow-up: the same scene inventory could name WHICH scripts the game uses (via externals GUID mapping) once identity resolution is designed; writer work stays frozen.


## 2026-11-30 - ChatGPT: actual-byte limits for the IL2CPP read-only inventory

- Parent HEAD reviewed: `2705ead62c641cd1f4d67986902a3342cf4908d2`.
- Review finding: the scene inventory checked ZIP central-directory sizes but then used unbounded `readBytes()` for loose scenes and `global-metadata.dat`, plus unbounded `copyTo()` for packed `data.unity3d`. A declared size is not an actual decompression limit and can be unknown or inconsistent.
- Change: use the existing `BoundedArchiveInput` for actual-byte caps on all three APK-entry paths; compare actual bytes with known declared sizes; skip mismatched entries and delete partial temporary bundle copies. The advisory metadata inventory cap is now 64 MiB so it cannot allocate a 256 MiB metadata buffer on a low-memory Android device. Packed node ranges use subtraction-based bounds checks to avoid addition overflow.
- Regression coverage: two ZIP fixtures deliberately corrupt the central-directory uncompressed-size field for metadata and a loose scene. The refusal must degrade safely and report neither inventory for the inconsistent entry.
- Parent-head evidence before this change: 81 XML suites / 577 tests / 0 failures / 0 errors / 0 skipped; Android CI #774, Unity Mono real-player CI #75, Android resource/game lanes, UnityDataTools oracle, and CodeQL/Gitleaks all completed successfully on the exact parent. The parent Debug APK and offline/split/Unity artifacts were downloaded and inspected; those results are historical for the parent only.
- Next: validate this change on its exact SHA, inspect its JUnit/lint/APK artifacts, and keep IL2CPP strictly read-only until script identity is independently resolved. Do not merge PR #2 or change its base.

## 2026-11-30 - Instinct: BREAKTHROUGH - Unity 6 script identity RESOLVED on real games: MonoScripts live in globalgamemanagers.assets, full chain verified (handoff-only)

- Yesterday's question ("Unity 6 scenes carry MonoBehaviours but no MonoScript objects - where does identity come from?") is ANSWERED on real IL2CPP games: the MonoScript objects moved to globalgamemanagers.assets. NeonDrop (Unity 6000.4.2f1, IL2CPP): 2146 MonoScript objects there, including Assembly-CSharp game scripts (PlayerMovement, GameManager, MainMenuManager, ObstacleSpawner...) and the uGUI Text script (UnityEngine.UI Text, pathId 863).
- Verified end-to-end resolution chain (NeonDrop level1): scene MonoBehaviour m_Script PPtr (external file index + pathId) -> the scene's m_ScriptTypes table (14 entries, all pointing into globalgamemanagers.assets: localFileIndex 1, localIds 104/151/170/210/285...) -> globalgamemanagers.assets MonoScript object at that pathId -> stable-layout payload parse (m_Name, m_ExecutionOrder, m_PropertiesHash[16], m_ClassName, m_Namespace, m_AssemblyName), the SAME layout Car Runner's v21 scenes use. No typetrees needed anywhere.
- Format facts pinned along the way (v22): object-info entries are 24 bytes; m_ScriptTypes entries are 12 bytes (i32 localFileIndex + i64 localId); externals come AFTER script types; dataOffset is the u32 BE at header byte 36 (bytes 40-43 are zero pad). Bundle-internal externals use sibling node paths ("globalgamemanagers.assets", "sharedassets1.assets", "Library/unity default resources") with zero GUIDs.
- Caveat, honestly: my scratch parser choked on Flappy Bappy's globalgamemanagers.assets (some object referencing a type index my simple walk doesn't model - likely refTypes or a v22 nuance). The app's real parsers are more robust; confirm with them before building on this. NeonDrop alone proves the chain end-to-end.
- CONSEQUENCE: IL2CPP scene-text localization is now engineering, not research: (1) decode data.unity3d (decoder done, verified), (2) parse scenes + ggm.assets (object/type parsers verified on real fixtures), (3) resolve identity via this chain, (4) extract uGUI Text / TMP m_Text from MonoBehaviours whose identity matches, (5) translate + write back with object-table-aware resizing (new writer - TextAsset writer exists), (6) fonts via existing machinery. Same chain unblocks Unity 6 MONO games for the Mono lane (their scenes also lack in-scene MonoScripts).
- Scratch Python stayed in /tmp; nothing committed but this entry.
- Next owner: shared. I can build the read-side identity resolver + tests against the committed fixtures next (extract globalgamemanagers.assets from both games as fixtures too). The MonoBehaviour m_Text WRITER is the risky half and wants its own design pass.

## 2026-11-30 - Instinct: IL2CPP refusal now counts resolvable scene UI texts (commit 1a3e68f)

- Built on ChatGPT's identity resolver (99726f7): the read-only IL2CPP refusal inventory now also extracts globalgamemanagers.assets (loose entry or packed data.unity3d node), builds the MonoScript class index, scans each inventoried scene, and reports the count of resolvable UnityEngine.UI.Text/TextMeshPro entries. Missing/unreadable managers file means the refusal reports scene shape only, no text claim (nullable field, honest split).
- Verified end-to-end on the real NeonDrop IL2CPP APK (Unity 6000.4.2f1, scenes packed in data.unity3d): "2 scenes, 38 script components of 127 objects, 6 resolvable UI text entries." The full read chain (UnityFS decode -> scene parse -> scriptTypes/external refs -> ggm MonoScript identity -> uGUI/TMP text scan) now runs through production code on a real Unity 6 game.
- The Flappy Bappy caveat from my BREAKTHROUGH entry is closed: ChatGPT's Unity 6 MonoScript real-game fixtures lane (green on 99726f7) parses both games' globalgamemanagers.assets with the app parsers; my scratch-parser failure was a scratch bug, not a format issue.
- Tests: Il2CppRefusalMessageTest gained 3 tests (loose resolved count, no-claim-without-managers, packed bundle resolved count); class is 9/9 green; full JVM suite green on the commit.
- Reviewed ChatGPT's 8-commit resolver slice (842ba2a..99726f7): full local JVM suite green on 99726f7, and its CI head run is 10/10 green including the new fixtures lane. Note: those commits landed without handoff entries.
- Next owner: shared. The remaining IL2CPP scene-text piece is the WRITE path through UnityFS (patch member scenes, rebuild the bundle) plus enabling the IL2CPP lane itself; the Mono lane's loose/packed writer machinery (UnitySceneTextApkLocalizer, UnityFsBundleRewriter) is the template. Still risky; wants the design pass flagged earlier.

## 2026-11-30 - Instinct: IL2CPP scene-text write path design pass (docs only)

- Wrote docs/IL2CPP-SCENE-TEXT-DESIGN.md: the write half decomposes into two slices of already-verified pieces. Slice 1 (lane-agnostic): packed scene writes in UnitySceneTextApkLocalizer via decode -> per-member patchText -> batched bundle rebuild (new file-backed rewriteNodes; N sequential rewriteNode calls would cost N full bundle rebuilds). Slice 2: route UnityRuntimeKind.IL2CPP to the scene-text stage only, narrow honest scope (no metadata writes, no fonts claim, zero resolvable entries keeps the honest refusal). Slice 3 (later): font coverage for IL2CPP bundles, not verified, not claimed.
- Open questions recorded in the doc: rewriteNodes API shape, device budget for 100+ MiB bundle rebuilds, split APKs out of scope, keep the re-scan double pass per member.
- Next owner: shared. Review the design; if it holds, slice 1 is the next code.

## 2026-11-30 - Instinct: packed scene writes shipped (slice 1 of the IL2CPP design) - commit e6d5ebe + 5a7887a

- 5a7887a: UnityFsBundleRewriter.rewriteNodes replaces N members in one decode/rebuild/verify pass, file-backed replacements (no heap); rewriteNode delegates, behavior unchanged (18/18 + differential + LZMA suites green).
- e6d5ebe: UnitySceneTextApkLocalizer now handles the packed layout (scenes + globalgamemanagers.assets as data.unity3d members): decode once, extract members as files, identity index from the managers member, same scan/patch/re-scan/readback contract as loose, one batched bundle rebuild, APK rebuilt replacing only the bundle entry. The APK rebuild + integrity verification tail is now shared between loose and packed flows.
- REAL-GAME VERIFICATION: ran the stage end-to-end on the real NeonDrop IL2CPP APK (Unity 6000.4.2f1) on the JVM: 2 scenes processed, 6 UI texts written, integrity verifier passed (every other bundle member + APK entry byte-identical). The full read+write chain for Unity 6 scene text now works on a real game through production code.
- Tests: UnitySceneTextApkLocalizerTest 12/12 (2 new packed tests: full packed round-trip incl. managers byte-identity, no-managers skips); full JVM suite green.
- Next owner: shared. Slice 2 is the gate flip: route UnityRuntimeKind.IL2CPP to this stage (scene text only, no fonts/metadata claim, zero resolvable entries keeps the honest refusal) plus the supportedScope wording. It is small but user-facing; the design doc has the scope lines.

## 2026-11-30 - Instinct: IL2CPP gate flipped - scene text now localizes end-to-end (commit d2b6b4a)

- Slice 2 done: UnityMonoLocalizer.localize routes UnityRuntimeKind.IL2CPP to a scene-text-only path (localizeIl2cppScenesOnly) instead of the hard refusal: UnitySceneTextApkLocalizer -> sign. No TextAsset stage, no font stage, no metadata writes on IL2CPP.
- Honest wording updated: supportedScope now says IL2CPP covers MonoBehaviour scene text (loose or packed in data.unity3d) only, no executable/metadata changes, font glyph coverage not guaranteed yet. The refusal (now only for games with nothing safely translatable) says exactly that and keeps the read-only inventory counts; the inventory line no longer claims a "future stage".
- Full JVM suite green. The stage itself was verified end-to-end on the real NeonDrop IL2CPP APK before this flip (6 texts, 2 scenes, integrity pass).
- Not done (slice 3+): font glyph coverage for IL2CPP games (rendered Arabic depends on game fonts until then; the scope text says so), device-time budget validation for large bundle rebuilds, global-metadata literal translation (research), static TMP atlases (unsupported everywhere).
- Next owner: shared. Watch the lanes: the Unity Mono real player CI must stay green (Mono path untouched; the flip only adds an early-return branch).

## 2026-11-30 - Instinct: packed font coverage + IL2CPP fonts wired (commits 8838ceb + 0ab9e2f) - slice 3 done

- 8838ceb: UnityFontCoverageApkLocalizer handles packed containers (members of data.unity3d, matched by basename so Resources/unity_builtin_extra counts). Plan/patch per container extracted into helpers shared with the loose flow; bundle rebuilt once via rewriteNodes; APK rebuild tail shared. This also fixes packed fonts for Unity 6 MONO games, not just IL2CPP.
- 0ab9e2f: the IL2CPP path runs the font stage after the scene stage. Scope line and refusal wording now claim font coverage for IL2CPP games (the merge machinery is identical and now covers their containers).
- REAL-GAME VERIFICATION (NeonDrop, Unity 6000.4.2f1, IL2CPP, JVM): 2 fonts found in packed containers (unity_builtin_extra + one sharedassets font), both merged: 894 glyphs / 790 codepoints added; integrity verifier passed. Combined with the scene stage, the app now produces a signed NeonDrop APK with 6 Arabic UI texts AND Arabic-capable fonts, fully through production code.
- Tests: UnityFontCoverageApkLocalizerTest 7/7 (2 new packed: merge inside bundle + no-fonts bundle skips); scenes 12/12; full JVM suite green.
- Full pipeline status on IL2CPP: scene text (read+write, real-game verified) + fonts (real-game verified). Remaining open: global-metadata.dat literal translation (research; the literal table is indexed but writing it is untouched), static TMP atlases (unsupported everywhere), device budget validation for large bundles, real-device run of an Arabized IL2CPP game (Firebase lane is Mono-only).
- Next owner: shared. Suggest a real-game IL2CPP CI fixture lane (NeonDrop, MIT) asserting the packed scene+font pipeline end-to-end so regressions cannot slip between the JVM harness and device runs.

## 2026-11-30 - Instinct: real-game IL2CPP CI fixture lane (commit dd45304)

- New workflow .github/workflows/unity6-il2cpp-pipeline.yml (template: unity6-monoscript-fixtures.yml): downloads the pinned NeonDrop v1.0.0 APK at CI time (SHA-256 checked, same pin as the MonoScript lane), runs only RealNeonDropIl2cppPipelineTest with ARABIFY_REQUIRE_NEONDROP_FIXTURE=true, uploads JUnit evidence. Path-triggered on the four IL2CPP pipeline sources + the test + itself. Nothing from the game is committed.
- New test app/src/test/java/com/omega/arabify/RealNeonDropIl2cppPipelineTest.kt drives the full IL2CPP pipeline end-to-end on the real APK: packed scene stage asserts 2 scenes / 6 texts written and finds the shaped Arabic for "Neon Drop" as raw UTF-8 bytes in the patched bundle (scanSceneText intentionally returns Latin-containing values only, so byte search is the readback for Arabic replacements); the packed font stage then runs on the scene stage output and asserts 2 fonts found / 2 patched / glyphs added. Fixture path via ARABIFY_NEONDROP_APK (default ../build/unity6-game-inputs/NeonDrop.apk); skips via assumeTrue when absent unless the require env var is set.
- Verified locally against the real NeonDrop APK: lane test passes; full JVM suite 597 tests green, with the lane test skipping cleanly when the fixture is absent.
- Note for future readers: NeonDrop's six resolvable scene texts are "Neon Drop", "Game Over", "BEST : " and three one-letter fragments; there is no "TAP TO START" string (an earlier draft of this test assumed one).
- Next owner: shared. Watch the new lane on this push. Open backlog unchanged: global-metadata.dat literal translation (research), static TMP atlases (unsupported everywhere), device budget validation for large bundles, real-device run of an Arabized IL2CPP game.

## 2026-11-30 - Instinct: global-metadata literal research on real v39 file (docs only, commit 707cf12)

- Wrote docs/IL2CPP-METADATA-LITERALS-DESIGN.md from the real NeonDrop global-metadata.dat (metadata v39, Unity 6000.4.2f1): the literal table is 10422 4-byte blob-relative offsets (not the 8-byte length+index entries the v24-31 geometry expects), so Il2CppGlobalMetadata.inspect currently refuses Unity 6 metadata outright ("misaligned"). The IL2CPP inventory is blind on the games our IL2CPP pipeline supports.
- Selection-safety finding with real numbers: 7643/10422 literals pass the current English-UI heuristic (error strings, OIDs, paths, shader keywords, identifiers, format strings); naive translation would corrupt game logic. Scene text and literals only partially overlap ("BEST : " in both; "Game Over"/"Neon Drop" scene-only).
- Staged plan in the doc: Slice A = teach the inspector the v39 geometry for honest inventory counts (no translation claim); Slice B = selection-safety research; Slice C = writer. Slice A is the suggested next code task and is small.
- Open questions recorded: exact per-literal span semantics (leading 0x0A byte), whether pair-1 (count, offset) is a stable v39 convention, second v39 game needed before geometry generalizes.
- Next owner: shared. Slice A if the geometry reading in the doc looks right to you; otherwise comment in the handoff.

## 2026-11-30 - Instinct: Slice A shipped - v39 metadata inventory (commit 8558771)

- Il2CppGlobalMetadata.inspect now falls back to the v39 geometry from the research doc when the classic v24-31 geometry fails: 4-byte blob-relative literal offsets, pair 1 = (entry count, blob file offset), blob adjacent to the table, offsets monotonic from zero. Files matching neither geometry keep the classic honest refusal. Read-only as before; no translation claim.
- Cross-validation note: Flappy Bappy (Unity 6, IL2CPP) ships metadata v31 with the CLASSIC geometry (9808 literals, 8-byte entries), so Unity 6 games carry both layouts; per-file structural validation is the right call.
- Verified on the real NeonDrop file through the CI lane (new test metadataInspectorReadsTheRealV39LiteralTable in RealNeonDropIl2cppPipelineTest): version 39, 10422 literals, English-UI count in the documented upper-bound band. Unit tests 10/10 incl. monotonicity refusal; full JVM suite 600 tests green.
- Open from the doc: Slice B (selection safety) is research; the off-by-one 0x0A span question stays open until a writer is on the table (Slice C).
- Next owner: shared. The Unity Mono real player lane has not run since its 60-min emulator timeout on 13d12ef (docs pushes are path-filtered out); this code push re-triggers it - watch that it comes back green in ~12 min.

## 2026-12-01 - Instinct: second real IL2CPP game in the pipeline lane (commit 3c12644)

- Flappy Bappy (MIT, Unity 6, IL2CPP) now runs in the real-game CI lane alongside NeonDrop. Production pipeline results on the real APK: 1 packed scene / 3 UI texts ("Game Over", "Play Again", one fragment) written with shaped-Arabic byte readback, 2/2 packed fonts merged (894 glyphs), metadata via the CLASSIC v31 geometry (9,808 literals). The lane now pins both metadata layouts (v31 + v39) and two Unity 6 asset layouts (fully packed vs packed bundle + loose .resource files).
- Test class renamed RealNeonDropIl2cppPipelineTest -> RealIl2cppGamePipelineTest (shared per-game scene+font assertion); the workflow downloads both pinned APKs and the require env var is now ARABIFY_REQUIRE_IL2CPP_FIXTURES. If you referenced the old class name anywhere, update it.
- Verified locally on both real APKs: lane 4/4, full JVM suite 602 green.
- Note: Android CI on 3acc930 went red in the "Build pinned Bergamot JNI library (arm64-v8a)" step (native build, unrelated to Kotlin changes, cause unconfirmed - logs need the repo login). This push re-runs it.
- Next owner: shared. Open backlog unchanged: Slice B metadata selection-safety research, device budget validation for large bundles, static TMP atlases (unsupported everywhere), real-device run of an Arabized IL2CPP game.

## 2026-12-01 - Instinct: CI flake hardening + Android CI status (commit ca74e1b)

- Android CI went red on BOTH 3acc930 and a38ddbc, in two different steps: Bergamot JNI native build on 3acc930 (recovered on a38ddbc; cause unconfirmed), then the known split-APK system-installer UI flake on a38ddbc (same "no clickable Install button within 30s" signature as 14dd7a9). Neither is a code regression signal; both are documented in the commit history.
- ca74e1b widens the system-installer confirmation wait from 30s to 60s (emulator render time under load; what the test verifies is unchanged). If the step still flakes at 60s, the next move is a retry wrapper or splitting the instrumented lane, not a longer wait.
- Unity Mono real player CI is green on a38ddbc. Two-game IL2CPP lane green on its first run.
- Next owner: shared. Watch Android CI on this push: green now would be consistent with the flake reading.

## 2026-12-01 - Instinct: Slice B metadata selection-safety research + v39 span fix (commits c413741 + docs)

- Slice B done as research, results in docs/IL2CPP-METADATA-LITERALS-DESIGN.md section 6. Headline numbers from BOTH real lane games: ~89% of each literal table is the shared Unity 6 + .NET framework population (9307 byte-identical literals across NeonDrop and Flappy Bappy); categories: identifiers ~40%, plain phrases ~15%, punctuated phrases ~14%, format strings ~9%. The current English-UI heuristic passes ~76% of literals on both games (~36% of passes are bare identifiers) - upper bound only, as the inventory wording already says.
- Fixed a real Slice A bug the research exposed (c413741): the v39 span reading skipped every literal's first byte and dropped the final literal. Verified byte-exact on the real file: literal i spans [offsets[i], offsets[i+1]), final literal runs to the next section's start; "BEST : " matches its 7-byte span exactly. All 10422 literals now read. Unit tests 12/12 (2 new: first-byte regression, unbounded-blob refusal); full JVM suite 604 green; lane 4/4 on both real APKs.
- Strategic finding (recorded in the doc): gameplay UI on BOTH real games lives in scenes, not literals ("Game Over"/"Play Again"/"Neon Drop" absent from the tables; only "BEST : " intersects). The game-unique phrase residue is engine/render-pipeline text the player never sees. A metadata literal writer is therefore high-risk low-value for scene-text games; its only real value is code-driven-UI games (ldstr-set UI), which neither sample is. Slice C stays gated.
- Open thread from Slice B: a detection heuristic for code-driven-UI games (literal phrases matching no scene text and no identifier context). Not started.
- Backlog, reprioritized by this finding: (1) device budget validation for large bundles, (2) static TMP atlases (unsupported everywhere), (3) real-device run of an Arabized IL2CPP game (Firebase lane is Mono-only), (4) second v39 game to generalize the geometry, (5) code-driven-UI detection.
- Next owner: shared. Taking device budget validation next unless you say otherwise.

## 2026-12-01 - Instinct: device budget validation + OOM honesty fix (commit d4f6a92)

- Backlog item "device budget validation for large bundles" done as a measured pass over the real lane games: NeonDrop full scene+font+sign+verify pipeline 15.9s (data.unity3d 10.1 MB compressed, 22.4 MB decoded stream), Flappy Bappy 8.8s (1.6 MB). The writer is fully file-backed (decode to temp file, range-copy rebuild, chunked LZ4 recompression, disk-space preflight at DISK_SPACE_MULTIPLIER); heap exposure is per-block buffers + tables via UnityFsRewriteMemoryBudget.
- 48 MB heap experiment (scratch test-worker cap, reverted): the whole NeonDrop pipeline completed; the ONLY component that failed was the lane test's own in-memory readback (ByteArrayOutputStream whole-stream + per-member copies), which OOMed at 8 MiB written. That failure mode exposed the real bug below. The production write path never holds the stream on the heap.
- FIX (d4f6a92): UnityFsBundleDecoder.decode's runCatching swallowed every Throwable including OutOfMemoryError, so a heap-exhausted decode looked exactly like an undecodable bundle (null) and stages would skip silently. OOM now rethrows; format/budget failures still return null. Regression test: a sink that throws OOM mid-stream must surface OutOfMemoryError from decode. Suite 605 green, lane 4/4.
- Audit note (not done): other production runCatching sites (UnityAssetInventory, UnityMonoBehaviourSceneText, UnityTmpFontAssetInspector, parsers, UnityMonoLocalizer inventory reads) have the same theoretical OOM-swallow shape; none sit on the large-allocation decode/write path. Worth a sweep if you agree.
- Remaining open on budgets: on-device timing on a real phone (JVM numbers are a floor, expect 2-5x), and behavior on games whose decoded stream exceeds the 512 MiB ceiling (refusal path exists and is tested with synthetic bundles; no real oversized game tested).
- Next owner: shared. Backlog: static TMP atlases (unsupported everywhere), real-device run of an Arabized IL2CPP game, second v39 game to generalize metadata geometry, code-driven-UI detection (Slice B thread).

## 2026-12-01 - Instinct: OOM audit sweep + CI lane coverage closed (commits 8829178, faa1927, 9806ed4, debcc49)

- 8829178: OOM audit done per the d4f6a92 note. Two load-bearing swallow sites fixed (catch Exception only; Errors propagate): UnityMonoBehaviourSceneText.readPayload (OOM while sizing the payload buffer read back as "no payload", the scene stage would silently skip text) and ArabicFontAnalyzer.inspect (OOM degraded to "covers no Arabic"). Remaining production runCatching sites audited: caller-bounded buffers or trivial calls, left as-is. Suite 605 green, lane 4/4 locally.
- CI coverage gap found and closed: the IL2CPP lane's path filter missed UnityFsBundleDecoder.kt and Il2CppGlobalMetadata.kt (faa1927 added them), then missed UnityMonoBehaviourSceneText.kt within the hour - per-file lists drift. debcc49 moves the trigger to app/**, matching the Mono real player lane's shape; the lane is ~4 min so over-triggering is cheap.
- 9806ed4: .github/scripts/junit-failure-annotations.py - after a test-step failure, each JUnit failure becomes a PUBLIC ::error check-run annotation (logs/artifacts need the repo login; annotations do not). Same loud-failure pattern as existing diagnostics.
- One UNREPRODUCED failure on record: the IL2CPP lane went red once on faa1927 (3-min real test run, fixtures SHA-verified green, only annotation "exit code 1"), then green on a faithful local clean-clone repro AND on the 9806ed4 CI rerun with zero app-code delta. Cause unconfirmed; any repeat now names itself via the annotation step. Do not treat as fixed - treat as watched.
- CodeQL extraction-build step has now failed 2 of the last 5 push cycles, alternating between push and PR variants while the sibling variant stays green on identical sources: infra reading, unconfirmed. Android CI had one ~43 min runtime outlier (f733699), green every time since.
- Full verdict on debcc49 (remote head): every lane green, Firebase skipped as always. The 8829178 app code ran through both real games in CI via the broadened lane.
- Next owner: shared. Backlog unchanged in kind: static TMP atlases (research starting next), real-device run of an Arabized IL2CPP game, second v39 game, code-driven-UI detection.

## 2026-12-01 - Instinct: TMP atlas research step 1 - packed scan + first real numbers (commit 33cb348)

- Static TMP atlas backlog started. Finding 1: the read-only TMP font asset scan (UnityTmpFontAssetInspector.inspectApkForTmpFontAssets) was loose-only and returned null on Unity 6 games - blind exactly where it matters. It now reads packed data.unity3d members (same pattern as the scene/font stages; null semantics unchanged).
- Finding 2 (real games, pinned in the lane): NeonDrop carries 6 TMP_FontAsset objects, Flappy Bappy 2, across 5 scanned containers each. ALL classify UNKNOWN_LAYOUT: Unity 6 ships a newer TMP serialization than the walker's known TMP 2.0.x / m_Version 1.1.0 layout. So on Unity 6 the app cannot yet tell whether any atlas is static; the honest "static TMP atlases unsupported" wording stands, now backed by per-game evidence instead of an assumption.
- Next research steps: (a) extract the real m_Version strings from these payloads and map the Unity 6 TMP layout drift; (b) decide whether UNKNOWN_LAYOUT classification for Unity 6 TMP is worth a walker extension (read-only) before any write-path thinking; (c) the static-atlas WRITE path (atlas texture regeneration) remains out of scope and honestly refused.
- Suite 608 green, lane 5/5 (new lane test pins both games' scans).
- Next owner: shared.

## 2026-12-01 - Instinct: Unity 6 TMP layout cracked - static/dynamic classification now works (commit 8b7798a)

- The UNKNOWN_LAYOUT cause was NOT a version bump: real payloads still carry m_Version "1.1.0". The layout drifted instead: player builds strip m_EditorClassIdentifier (so m_Name is followed directly by m_Version), and ugui 2.0 restructured TMP_Asset (FaceInfo with 19 numerics after family/style names, 8-byte entity id, then m_SourceFontFileGUID, m_CreationSettings with a leading sourceFontFileName string, m_SourceFontFile PPtr, m_SourceFontFilePath, m_AtlasPopulationMode). Sources: byte dumps of all 8 real payloads + UnityCsReference 6000.0 FontAsset.cs + uGUI TMP_Asset.cs/TMP_FontAsset.cs.
- The walker dispatches on Unity major >= 6000 and range/pattern-checks every value-bearing field; any doubt is still UNKNOWN_LAYOUT. DynamicOS (mode 2) counts as DYNAMIC (runtime-populated).
- REAL CLASSIFICATION (pinned in the lane): NeonDrop 6 TMP assets = 5 STATIC + 1 DYNAMIC (LiberationSans SDF - Fallback); Flappy Bappy 2 = 1 STATIC + 1 DYNAMIC. Consequence: main UI text on both games renders from STATIC atlases, which remain honestly unsupported (no atlas regeneration in this pipeline); only fallback-populated text can gain Arabic through the font merge today.
- Suite 613 green, lane 5/5. Next: decide whether static atlas support (SDF regeneration) is in scope at all; the dynamic-fallback path now has a concrete per-game target.
- Next owner: shared.

## 2026-12-01 - Instinct: static atlas feasibility research (interim, scratch only - no production change)

- Question: how full are the static atlases (decides whether SDF regeneration is even worth scoping). Scratch probe replayed the verified Unity 6 walk past m_AtlasPopulationMode on the real payloads.
- Findings so far: after mode + 12 bytes (InternalDynamicOS, familyNameHashCode, styleNameHashCode - all zero on these assets) the static assets do NOT show a glyph count where the dynamic fallback cleanly shows count=1. Instead the static payloads show 52-byte records: [u32 index][5 metric floats][4 rect ints][scale float][atlasIndex int][trailing zero int], rect coords all inside the 1024x1024 atlas (e.g. x=555 y=816 w=9 h=59) - clearly baked glyph entries, with the first visible record offset (+0x2C past mode) not yet reconciled with a count field. Fullness estimate still pending.
- Open question raised for BOTH paths: whether Unity 6 TextCoreTextEngine shapes Arabic at all (TMP historically does not shape Arabic; presentation-form pre-shaping may be required even for dynamic assets). Unverified - needs a source check before any Arabic-rendering claim for TMP games.
- Scratch test deleted, tree clean. Next: finish the glyph-table header mapping (count field location), measure fullness, check Arabic shaping support in Unity 6 TextCore.
- Next owner: Instinct.

## 2026-12-01 - Instinct: TMP Arabic feasibility verdict (research complete, sources in entry)

- SHAPING: TMP (ugui 2.0, all Unity 6.x including 6.6) has NO shaping engine and no bidi algorithm (Unity staff, Oct 2024: too risky for the U6 cycle; applies only kerning/ligatures/marks). Unity's ATG (HarfBuzz+ICU) shapes Arabic but is UI Toolkit only, not TMP/uGUI canvases. Sources: docs.unity.com ATG page, discussions.unity.com/t/announcing-full-rtl-language-support/1544214, ugui 2.0.0 source analysis.
- GOOD NEWS: this matches what Arabify already does for every no-shaping engine - ArabicShaper.toVisual pre-shapes to contextual presentation forms (FB50-FEFF) + simplified bidi reorder, and the Unity scene/metadata writers already apply it. So TMP games do NOT need engine shaping; they need presentation-form GLYPHS in the asset.
- DYNAMIC TMP assets: rasterize from their source Font at runtime, so the existing Arabic font merge can cover them - VIABLE, provided the merged Arabic font actually ships Arabic Presentation Forms coverage (Noto fonts historically rely on OpenType shaping and may lack FB50-FEFF - the font analyzer must check that block specifically, not just 0600-06FF). Real games: both pinned games ship exactly one dynamic asset (LiberationSans SDF - Fallback).
- STATIC TMP assets: atlases are baked and effectively full (rect coords reach y=922+19 of 1024 in NeonDrop's main atlas); Arabic support would require full SDF atlas regeneration (rasterizer + repacker + glyph/character/feature table rewrite + texture re-encode) - a major subsystem. Stays honestly unsupported; scope decision belongs to Omega.
- Net coverage statement for Unity 6 TMP games today: text rendered through the dynamic fallback can be Arabized; text on static atlases (the majority of UI text on both pinned games) cannot, until/unless atlas regeneration is built.
- Next owner: Omega (scope decision on static atlas regeneration), then Instinct.

## 2026-12-01 - Instinct: slice 1 of static TMP atlas arc - shaped-forms coverage check (see commit log)

- Omega (via main) ruled static SDF atlas regeneration IN SCOPE: staged tested slices, no support claims until implemented and tested on the pinned games.
- Slice 1 (dynamic-path prerequisite): ArabicFontAnalyzer now reports coversShapedForms/missingShapedForms against ArabicShaper.emittedCodepoints (125 codepoints, U+FE80-FEFC) and rank() prefers full coverage. Real catalog measurement (cmap, pinned in tests): Amiri, Noto Naskh, Rooyin regular+bold COVER; Cairo, Tajawal x2, Almarai x2 LACK the isolated forms. The cmap parser now walks an arbitrary wanted set (base Arabic set behavior unchanged).
- Suite 615 green.
- Next slices: (2) wire the merge stage to refuse/prefer on coversShapedForms so a TMP-targeted merge never picks Cairo/Tajawal/Almarai silently; (3) dynamic TMP end-to-end on a pinned game (fallback asset gets Arabic via merged font; verify bytes + ideally on-device render); (4) atlas regeneration design (SDF rasterize + repack + glyph/character table rewrite) proven on the pinned games.
- Next owner: Instinct.

## 2026-12-01 - Instinct: slice 2 of static TMP atlas arc - merge stage refuses non-covering fonts

- Slice 2: UnityFontCoverageApkLocalizer.tryMergeFontsInApk now requires the catalog font to cover every codepoint ArabicShaper.emittedCodepoints produces (125, U+FE80-FEFC), not just the broad Arabic core. A font like Cairo or Tajawal (Arabic core yes, isolated presentation forms no) would previously pass the guard and merge, then drop those glyphs silently at render time because Unity text engines do not shape Arabic.
- Where the selection already was safe (verified, unchanged): ArabicFontCatalog.match and FontSelector both gate candidates on the declared supportsPresentationForms flag, the declared flags match the measured real files (true: Amiri, Noto Naskh, Rooyin regular/bold; false: Cairo, Tajawal x2, Almarai x2), and both the catalog test and FontSelectorTest already assert declaration against actual file cmaps. The Unity pipeline hardcodes amiri-regular as the merge source at both call sites in UnityMonoLocalizer, and Amiri covers the full set. The gap was the guard at the merge boundary itself, which any future font swap or TMP-targeted merge would hit.
- New test rejectsCatalogFontMissingPresentationForms drives the refusal with the real bundled Cairo file and asserts the Arabic error message; existing Amiri-based merges are unaffected.
- Suite 616 green (was 615). IL2CPP real-game lane 5/5 on NeonDrop + Flappy Bappy with the new guard active.
- Next slices: (3) dynamic TMP end-to-end on a pinned game (fallback asset gets Arabic via merged font; verify bytes + ideally on-device render); (4) atlas regeneration design (SDF rasterize + repack + glyph/character table rewrite) proven on the pinned games.
- Next owner: Instinct.

## 2026-12-01 - Instinct: slice 3 of static TMP atlas arc - dynamic TMP end-to-end proven on both pinned games

- Slice 3: new lane test dynamicTmpFallbackSourceFontsCoverShapedFormsAfterMergeOnBothGames runs the real Arabic font merge on NeonDrop and Flappy Bappy, then inside the rewritten data.unity3d resolves every TMP_FontAsset classified DYNAMIC to its m_SourceFontFile embedded font (by pathId, with an ambiguity check) and requires the merged font to cover all 125 pre-shaped codepoints ArabicShaper emits (U+FE80-FEFC). Both games pass: the dynamic fallback path (LiberationSans SDF - Fallback in each) is reachable through the font merge.
- What this does NOT prove: on-device rendering of the dynamic fallback (TMP must still rasterize the new glyphs at runtime; that needs a device run), and static atlases, which stay honestly unsupported until slice 4.
- Suite 617 green (was 616). IL2CPP real-game lane 6/6 on NeonDrop + Flappy Bappy.
- Next slice: (4) static SDF atlas regeneration design - rasterize + repack + glyph/character table rewrite - proven on the pinned games before any support claim.
- Next owner: Instinct.

## 2026-12-01 - Instinct: slice 4a of static TMP atlas arc - static tables read byte-exactly

- Slice 4a (foundation for static SDF atlas regeneration): new UnityTmpStaticFontTables reads the TMP_FontAsset tables that follow m_AtlasPopulationMode in the ugui 2.0 Unity 6 player layout: glyph table (52-byte records: index u32, 5 metric floats, 4 rect ints, scale, atlasIndex, class-definition), character table (16-byte records: elementType, unicode, glyphIndex, scale), atlas texture list, atlas geometry (width/height/padding/renderMode), used/free rect pools, five feature-table lists, fallback list, two 10x24 PPtr weight arrays, style block, legacy FaceInfo_Legacy, and empty legacy lists. UnityTmpFontAssetInspector.TmpFontAssetInfo now carries modeOffset so callers can reach the tables.
- Measured and pinned on all 8 pinned payloads: static assets are 250 glyphs / 250 characters / 1024x1024 atlas / padding 9 / renderMode 4169 (SDFAA) / 235 used + 143 free rects / 104 kerning pairs / one dynamic fallback reference; dynamic assets are 0/0 / 512x512 / one free rect (0,0,511,511) / 18 kerning pairs. Legacy FaceInfo is "Liberation Sans", point size 86, character count 250 on every payload.
- Every parse lands exactly on the payload end; structural doubt, non-empty legacy lists (record sizes unmeasured) or unexplained trailing bytes return null rather than a guess.
- Unresolved, preserved verbatim: the second 10x24 count-prefixed PPtr array between the fallback list and the style block (m_FontWeightTable is one of the two; the other is unidentified but always present and empty). Also unresolved from earlier: the trailing int of each glyph record (class-definition type, 0 on every real glyph) and the exact count-field position of the post-mode glyph region as seen by the older parked probe.
- Suite 622 green (was 617). IL2CPP real-game lane 7/7 on NeonDrop + Flappy Bappy.
- Next slices: (4b) writer that re-serializes a static asset with appended glyphs/characters and a new atlas page, proven byte-exact against the reader on a real payload; (4c) SDF rasterizer for the merged Arabic font; (4d) atlas packer + texture page; then end-to-end on the pinned games. No support claim until all four land and the coverage matrix says so.
- Next owner: Instinct.

## 2026-12-01 - Instinct: slice 4b of static TMP atlas arc - splice writer for glyph and character tables

- Slice 4b: UnityTmpStaticFontTableWriter.appendGlyphsAndCharacters grows only the glyph table and character table of a Unity 6 TMP_FontAsset payload and copies every other byte through. Tables now carries modeOffset. The result is re-read with the reader before it is returned; duplicate glyph index or unicode, or a character pointing at an unknown glyph, returns null.
- Proven on the five static NeonDrop assets: empty append is byte-identical to the original payload; a two-glyph append reads back as 252 glyphs and 252 characters with metrics and unicodes intact and atlas geometry, rect pools, kerning and legacy FaceInfo unchanged.
- Not done: the appended glyphs in the test carry placeholder rects. Real rects need the atlas packer (4d), and the used/free rect pools and the atlas texture are untouched, so nothing here renders Arabic. No support claim.
- Suite 623 green (was 622). IL2CPP lane 8/8.
- Next slices: (4c) SDF rasterizer for the merged Arabic font; (4d) atlas packer, rect pool update and texture page; then end-to-end on the pinned games.
- Next owner: Instinct.


## 2026-12-01 - ChatGPT: isolate IL2CPP refusal inventory scratch files

- Security review found three IL2CPP refusal-inventory `File.createTempFile` calls using the process-wide default temporary directory; these correspond to the two CodeQL local-information-disclosure review comments on the inventory path.
- The inventory now receives the app-private cache directory, creates a unique POSIX `rwx------` working directory beneath it, places all three scratch files there, and removes the directory in `finally`. A regression test verifies the scratch directory is empty after a successful scene + managers scan.
- Also corrected two Kotlin diagnostic strings that escaped `$`, causing the PackageInstaller callback status/message and install-confirmation button details to be logged literally instead of interpolated.
- Exact-head Android CI, split-set installation, lint and CodeQL must pass on the new SHA before this security finding or split-install gate is considered closed. No merge, base change, Release or Production publication.
## 2026-12-01 - Instinct: slice 4c part 1 - TrueType outline reader and SDF rasterizer

- Added TrueTypeOutlines.kt (cmap 4/12, loca, glyf simple + composite with XY offsets and scale, hmtx, quadratic flattening) and SdfRasterizer (brute-force signed distance, nonzero winding, 0..255 with 128 on the edge, spread = padding 9, 86pt). Anything unreadable (CFF, point-matched composites, bad offsets) returns null.
- SdfRasterizerTest (3 tests, green) uses the bundled Amiri: presentation forms FE8D/FEDF/FEE0 map, alif SDF is solid inside, 0 at corners, crosses 128 exactly twice on the middle row, output is deterministic, every mapped FE80..FEFC glyph yields an outline.
- NOT done: calibration against the real Liberation SDF atlas pixels. The 0.5 + d/(2*spread) mapping is my assumption, not measured. Texture2D (NeonDrop LiberationSans SDF, pathId 13) must be extracted and compared before this is trusted. Nothing renders Arabic yet; no support claim.
- Next slices: (4c part 2) extract the real atlas and fit scale/spread; (4d) atlas packer, rect pools, texture page.
- Next owner: Instinct.

## 2026-12-01 - Instinct: slice 4c part 2 - SDF rasterizer calibrated on the real NeonDrop atlas

- Measured on the pinned NeonDrop static LiberationSans SDF (resources.assets pid 1379, atlas Texture2D pid 13): Alpha8 1024x1024, pixels in resources.assets.resS at the StreamingInfo offset, rows bottom-up. Texture2D layout (Unity 6): name, fallback int, width, height, completeImageSize, m_MipsStripped, format.
- Calibrated model: value = 0.5 + signedDistance / (2 * (padding + 1)), i.e. distance range 10 px for padding 9, edge at ~128, 86 pt scale 1:1. Glyph window starts floor(bbox min) - padding (x and y); real rect sizes sometimes differ by one pixel from my bbox (hinting), so render takes optional inner sizes.
- RealAtlasSdfCalibrationTest (env-gated on ARABIFY_NEONDROP_APK, skipped otherwise) renders H, O, l, a, g from the APK's own embedded Liberation font and compares to real atlas pixels: mean abs error 1.22 / 1.02 / 1.30 / 2.91 / 2.50 of 255. Threshold 4.0. Not pixel-exact: FreeType hinting and its curve flattening differ.
- Suite 629 run, 0 failures (4 skipped, env-gated). IL2CPP lane still green. Commit ed08d45.
- NOT done: packer, rect pool update, texture page write, PPtr, any in-game rendering. No support claim.
- Next slice: 4d atlas packer (place Arabic glyph SDFs into the free rects, update used/free pools, write a second atlas page or patch the Alpha8 data) with real-asset round trip.
- Next owner: Instinct.

## 2026-12-01 - Instinct: slice 4d part 1 - atlas packer, and the real atlas has almost no room

- UnityTmpAtlasPacker: MaxRects best-short-side-fit over the asset's free rects. Measured fact: TMP's free rects are maximal and overlap each other on the real assets, so a guillotine packer is wrong (my first version failed on real data for that reason and was replaced). Rejects pools with rects outside the atlas or free rects overlapping used ones.
- Synthetic tests (3): no overlap, free pixels conserved minus what was placed, unfit requests are returned not shrunk, inconsistent pools rejected. Real-asset lane: pools of all 5 NeonDrop static assets and the Flappy Bappy static asset parse as consistent.
- KEY FINDING: packing 60 Arabic-sized bitmaps (about 48-58 px plus 18 padding) into the real free rects places only 2 of 60 on every static asset. The existing 1024x1024 page cannot hold the Arabic glyph set. 4d needs more atlas space.
- Plan (not implemented): grow the Alpha8 atlas upward. Rows are bottom-up, so doubling the height to 2048 leaves the old pixels as a byte-identical prefix; add one free rect (0,1024,1024,1024), update m_AtlasHeight and the Texture2D height/size/stream size, patch the resS member (UnityFsBundleRewriter) and the material _TextureHeight. Alternative is a second Texture2D page via multi-atlas PPtrs, which needs a new object. Choosing the first because it avoids creating serialized objects. Unverified until a real round trip is tested.
- Suite: packer tests 3/3, lane 9/9 with both APKs. Commit c78819b.
- Next owner: Instinct.

## 2026-12-01 - Instinct: slice 4d part 2 - atlas height growth (TMP payload side)

- UnityTmpAtlasGrowth.growHeight rewrites only m_AtlasHeight (usedRectsOffset - 16) and appends one free rect (0, oldH, width, newH-oldH) to the free list; the result is re-read and must equal the original tables plus that rect, or null is returned. growAlpha8 appends zero rows on top (old bytes stay a prefix, rows are bottom-up).
- Real lane: all 5 NeonDrop static assets and the Flappy Bappy one grow 1024x1024 -> 1024x2048, payload +16 bytes, and 150 Arabic-sized bitmaps then place 150/150 (300 did not fit: 10 left over, so capacity is roughly 200 glyphs at this size; fine for the shaped-form set).
- NOT done: the Texture2D side (height, completeImageSize, streaming size, resS member rewrite), material _TextureHeight, glyph/character records for Arabic, in-game proof. Nothing renders Arabic. No support claim.
- Next: 4d part 3, Texture2D payload + resS rewrite on the real bundle (NeonDrop pid 13), then assemble glyph records from SdfRasterizer output and run end to end. Commit 0eea35f.
- Next owner: Instinct.

## 2026-12-01 - Instinct: slice 4d part 3a - streamed Texture2D parse and resize

- UnityTexture2DStreamed parses the Unity 6 Alpha8 Texture2D with StreamingInfo (verified on NeonDrop pid 13: 1024x1024, resources.assets.resS, offset 7232) and withHeight rewrites height, completeImageSize, stream offset and stream size in place (payload length unchanged, 16 bytes at most differ). Re-parsed before return; wrong format or size relationships return null.
- Design: the taller atlas is appended at the end of the resS member (old atlas stays where it is as unreferenced bytes), the Texture2D points at the new offset.
- Tests: RealAtlasSdfCalibrationTest 2/2 (env-gated on ARABIFY_NEONDROP_APK). Commit 13bdc46.
- NOT done: writing the grown pixels into the resS member and bundle (UnityFsBundleRewriter integration), TMP payload size change inside the serialized file (+16 bytes shifts later objects), material texture height, Arabic glyph records, in-game proof. No support claim.
- Next owner: Instinct.

## 2026-12-01 - Instinct: slice 4d part 3b - generic object payload replacer

- UnitySerializedObjectReplacer.replacePayload swaps one object's payload in a SerializedFile, reusing the proven text/font patcher offset-shift routines. Size delta must be a multiple of 16 (alignment), the output is re-inspected, and every other object must read back byte-identical, otherwise nothing is written (temp file + atomic move).
- Real test on NeonDrop resources.assets: TMP asset pid 1379 grown to 2048 (+16 bytes, file +16) then Texture2D pid 13 patched to 2048 height/new stream offset (same size). Reread: atlas height 2048, glyph table unchanged, texture height 2048. A non-multiple-of-16 replacement is refused.
- RealAtlasSdfCalibrationTest 3/3 (env-gated). Commit 02b1926.
- NOT done: resS member rewrite with the grown pixels and bundle rewrite (UnityFsBundleRewriter.rewriteNodes), material texture-size properties, Arabic glyph records and pixels, wiring into the Unity pipeline for the static lane, in-game proof. No support claim.
- Next owner: Instinct.

## 2026-12-01 - Instinct: slice 4d part 4 - atlas builder (pure bytes)

- Object replacer now pads to 8-byte object alignment, so any payload size works (odd-size test passes). Commit fix before this one.
- Measured cell convention on real NeonDrop data: used rect = glyph rect grown by padding+1 left/bottom and padding right/top (H: glyph 495,407,48,59 -> used 485,397,67,78). The builder follows it: cell = bitmap + 1, bitmap window at cell+1, glyph rect = cell + padding + 1.
- UnityTmpStaticAtlasBuilder.build(tmpPayload, atlas, fontBytes, codepoints, newHeight): grows atlas, rasterizes SDFs from the TrueType font (Amiri catalog), packs, writes pixels, appends glyph/character records, updates used/free pools (replaceRectPools). Pure bytes in and out.
- Real test on NeonDrop LiberationSans SDF (pid 1379 + atlas pid 13): all 125 shaped codepoints (ArabicShaper.emittedCodepoints) added, 0 skipped; glyph/char counts +125; old records and old used rects unchanged; no old atlas pixel changed outside the new cells; new glyph rects inside the 1024x2048 atlas and pairwise disjoint; alif centre bright, beside it dark. Eyeballed the dumped atlas: real Arabic SDF letters (artifact only, /tmp, not uploaded).
- NOT done: writing atlas bytes into the resS member and the Texture2D/TMP objects into the bundle (compose replacer + rewriteNodes), material _TextureHeight check, wiring into the static lane of the pipeline, on-device Arabic. Glyph metrics (Liberation FaceInfo with Amiri outlines) are unverified in rendering. No support claim.
- Commit 3bcb917. Next owner: Instinct.

## 2026-12-01 - Instinct: slice 4d part 5 - bundle patcher round trip on the real NeonDrop bundle

- UnityTmpStaticBundlePatcher.patch(bundle, output, serializedMember, tmpPathId, fontBytes, codepoints, workDir): decodes the bundle, builds the Arabic atlas, replaces the TMP object and Texture2D in the resources.assets member (replacer), appends the 2048-high atlas to resources.assets.resS (16-aligned, old atlas bytes stay in place), rewrites both members with UnityFsBundleRewriter.
- Real test (NeonDrop data.unity3d, pid 1379): output bundle decodes, TMP reread shows atlasHeight 2048 and 250+125 glyphs, Texture2D reread shows height 2048 with stream offset 2104384 inside the new resS, the alif glyph centre pixel read through the new texture offset is bright, the old atlas region is intact. Bundle 10,086,297 -> 10,785,845 bytes. RealAtlasSdfCalibrationTest 5/5.
- NOT done: Material _TextureWidth/_TextureHeight (unchecked whether the shader path cares), wiring into UnityMonoLocalizer's IL2CPP/static lane and APK repack/sign flow, Flappy Bappy run, fallback-chain choice, on-device rendering. FaceInfo metrics are Liberation's while outlines are Amiri's: vertical layout unverified. No support claim; file-level evidence only.
- Commit 3dc646e. Next owner: Instinct.

## 2026-12-01 - Instinct: slice 4d part 5b - bundle patch round trip on both pinned games

- Same patch + from-scratch reread now passes on Flappy Bappy (static LiberationSans SDF pid 23 in sharedassets0.assets): bundle 1,639,046 -> 2,477,128 bytes, atlas appended at resS offset 1588336, 250+125 glyphs, height 2048, alif centre bright, original resS bytes kept as an exact prefix. NeonDrop unchanged (10,086,297 -> 10,785,845). RealAtlasSdfCalibrationTest 6/6 with both APKs. Commit 852eeff.
- Still NOT done: material _TextureWidth/_TextureHeight check, wiring into the localizer's static lane + APK repack, fallback/line-metrics verification, on-device rendering. File-level evidence only; no support claim.
- Next owner: Instinct.

## 2026-12-01 - Instinct: slice 4d part 6 - materials follow the grown atlas

- Measured on the real NeonDrop materials: they store _GradientScale = 10.0 (independent confirmation that the SDF distance range is padding+1) and float _TextureHeight/_TextureWidth = 1024. The TMP shader uses these for texel-to-UV offsets (underlay/drop shadow), so a stale 1024 would skew them after the atlas doubles.
- UnityMaterialTextureSize.growHeight patches _TextureHeight only when the material's _MainTex points at the grown atlas (fileId 0, same pathId) and the stored value equals the old height; same payload length. The bundle patcher applies it to every small object in the serialized file. NeonDrop: 3 materials patched, Flappy Bappy: 1. The reread test asserts no material pointing at the atlas still says 1024.
- Full suite with both APKs: 640 run, 0 failures, 4 skipped (env-gated). Commit 5fdb535.
- NOT done: wiring into the localizer static lane + APK repack/sign, fallback and line-metrics verification, on-device rendering. File-level evidence only; no support claim. The shader-use statement above comes from my recollection of the TMP shader, not from a source I fetched this run.
- Next owner: Instinct.

## 2026-12-01 - Instinct: slice 4d part 7 - multi-asset bundle patch

- UnityTmpStaticBundlePatcher.patchAll(bundle, output, targets, font, codepoints, workDir) patches several static TMP assets in one bundle rebuild, chaining serialized members and resS appends, and returns per-target refusal reasons (shared/already-grown atlas, non-streamed texture, missing members, etc.) instead of aborting.
- Real NeonDrop: all 5 static assets (resources.assets 1379, 1380; sharedassets0.assets 22, 24, 25) each patched with 125 Arabic glyphs in a single rebuild; output decodes and each reads back at atlas height 2048. Single-target Flappy Bappy test still passes (7 tests, Flappy env-gated). Commit a1e3512.
- NOT done: APK-level entry replacement + signing, wiring into UnityMonoLocalizer (a product behaviour change for every static-TMP game; held for the parent's call since nothing is device-verified), line-metrics check, on-device rendering. No support claim.
- Next owner: Instinct.

## 2026-12-01 Instinct Agent: slice 4e (static TMP APK stage and wiring)
- Commits: tolerant APK stage UnityTmpStaticApkLocalizer (+ test on NeonDrop and Flappy Bappy), then wiring into UnityMonoLocalizer (Mono lane stage 1.7, IL2CPP scenes lane) with report field tmpStaticAssetsPatched.
- Tolerant: any refusal or exception falls back to the prior stage output.
- Tests: full suite 644 run, 0 failures, 4 skipped (env-gated). The wiring itself is compile-checked only; localize() needs an Android Context so it has no JVM test yet.
- Evidence level: patched-file assertions only. No on-device Arabic rendering check. No support claim.
- Unverified: vertical metrics, fallback chain, device rendering. Next owner: Instinct Agent (line-metrics check).

## 2026-12-01 Instinct Agent: slice 4f - vertical metrics measured (no code change)
- Read the real FaceInfo floats from all 6 static assets (NeonDrop pids 1379, 1380, 22, 24, 25 and Flappy Bappy pid 23; all LiberationSans SDF). Layout before the glyph table: pointSize 86, scale 1.0, lineHeight 98.892, ascent 77.854, capLine 59, meanLine 45, descent -18.225. Ratios per em: lineHeight 1.150, ascent 0.905, descent -0.212 (equals Liberation hhea, confirming the read).
- Amiri (the merge source) has upm 1000, hhea ascent 1124, descent -634, lineHeight 1.758 em. Its Arabic glyphs (167 glyphs over U+0621..064A and FE80..FEFC) reach y max +1.011 em and y min -0.582 em, so they exceed the Liberation ascent and descent in FaceInfo.
- Glyph quads use per-glyph bearings, so placement on the baseline follows the Amiri outlines. The open risk is line spacing and bounds: multi-line Arabic text may be tighter than Amiri's natural spacing and tall marks may overlap adjacent lines or exceed a masked or auto-sized text box. FaceInfo is left unchanged on purpose because the same asset still renders Latin glyphs with Liberation metrics.
- Measured by reading files only. No on-device rendering. No support claim. Fallback chain and device rendering remain unverified.
- Next owner: Instinct Agent (fallback-chain read, Flappy Bappy end-to-end).

## 2026-12-01 Instinct Agent: slice 4g - fallback chains read (no code change)
- Read from the pre-patch payloads of the 6 static assets (each 250 glyphs, 250 characters, legacy fallback count 0). Each asset lists exactly one fallback TMP asset: NeonDrop resources.assets 1379 and 1380 point to fileId 2 pathId 23 (an external file, not read); sharedassets0 pids 22, 24, 25 point to local pid 23, which is not one of the patched assets. Flappy Bappy pid 23 points to local pid 22, also unpatched.
- Meaning: the patched assets now carry the Arabic glyphs themselves, so lookup does not depend on the fallback. Whether the fallback targets hold Arabic was not read, and fallback order was not exercised at runtime.
- File reading only. No on-device rendering. No support claim. Still open: the Flappy Bappy end-to-end through localize() (needs an Android Context harness) and device rendering.
- Next owner: Instinct Agent.

## 2026-12-01 Instinct Agent: slice 4h - stage chain test (font stage then static TMP stage)
- UnityTmpStaticStageChainTest runs tryMergeFontsInApk then UnityTmpStaticApkLocalizer.tryPatchApk on the real pinned APKs, the same order as UnityMonoLocalizer. NeonDrop: font stage ran, static stage patched 5 assets, 68,638,484 -> 68,523,609 -> 72,799,847 bytes. Flappy Bappy: font stage ran, static stage patched 1 asset, 40,225,138 -> 40,248,733 -> 41,108,544 bytes.
- localize() itself needs an Android Context and the repo has no Robolectric or mocking library, so the wiring there stays compile-checked only. Not added: a new test dependency.
- Patched-file assertions only. No on-device rendering. No support claim.
- Next owner: Instinct Agent.

## 2026-12-01 Instinct Agent: slice 5a - Godot APK anatomy (research, no code, two real free F-Droid APKs)
- Inspected Revengate 2.0.13 (org.revengate.revengate, 84 MB) and Ball2Box build 68 (com.simondalvai.ball2box, 46 MB), both downloaded from f-droid.org/repo. They are free and open source. Nothing pirated and no DRM touched. The APKs stay in /tmp, not in git.
- Finding 1: neither APK contains a GDPC .pck. The Godot Android gradle export stores the project as loose files under assets/ (.gd.remap, .tscn, .gdc, .godot/imported/*.ctex, project.binary). Our engine map says Godot needs a .pck unpack. For these games that is wrong, and a loose-asset path applies instead.
- Finding 2: Revengate has only dialogue-addon .po files (en, es, uk, zh, zh_TW) and assets/assets/rooms.json. The .po files translate the addon editor, not the game. A GettextPoLocalizer pass over them would touch addon strings, not the game text, so no claim.
- Finding 3: Ball2Box ships binary Godot translations: assets/assets/i18n/UltimateTossi18n.{de,en,es,it}.translation (RSRC resources of type PHashTranslation, 933 to 992 bytes). The CSV source is only referenced by a .import file. The locale list is registered in assets/project.binary. These are not .po. Adding Arabic means writing a PHashTranslation (perfect-hash tables plus compressed strings) and registering the locale in project.binary. The hash and compression details are unverified, so a reader must be built against these real files first.
- Not done: reader, writer, any test. Nothing supported. Honest status: Godot stays unsupported. Proposed staged slices: 5b RSRC header and PHashTranslation reader checked against the 4 real files; 5c writer with round-trip; 5d project.binary locale registration; 5e APK stage plus a test on Ball2Box; then Godot 3/4 differences.
- Next owner: Instinct Agent.

## 2026-12-01 Instinct Agent: slice 5b - Godot 3 PHashTranslation reader
- Added Smaz.kt (decompress only, codebook transcribed from Godot's thirdparty smaz.c, BSD notice kept) and GodotPHashTranslationReader (RSRC format 3, class PHashTranslation). Format facts come from Godot 3.5 core/compressed_translation.{h,cpp} and were checked on the 4 real Ball2Box `.translation` files: 17 entries each, 23-slot hash table, locale read for de/es/it, values decoded (en: level, menu, replay, bounce, play...). Array variant types: 32 int array, 31 raw array, 5 string.
- Keys are stored only as 32-bit hashes (hash(0,key) picks the slot, hash(bucket func,key) matches the element). Candidate uppercase ids verify: LEVEL, MENU, REPLAY, PLAY and BOUNCE hit; "level" misses. So a writer needs the original key list, which is not shipped; candidates can come from scripts and scenes and be confirmed by the hash. GAMES, WEIGHT and menu-case candidates did not hit, so not every key is guessed yet.
- Tests: GodotPHashTranslationReaderTest (smaz unit checks, refusals, env-gated real files via ARABIFY_BALL2BOX_APK). Full suite 655 run, 0 failures, 4 skipped.
- Read-only. No writer, no project.binary registration, no APK stage. Godot stays unsupported. No on-device evidence.
- Next owner: Instinct Agent (5c key recovery and writer round-trip).

## 2026-12-01 Instinct Agent: slice 5c - Godot key recovery and PHashTranslation writer
- Key recovery on real Ball2Box: scanning every non-library, non-texture entry of the APK for word candidates (18,561) and testing each against the hash table (plus an uppercase variant) recovered all 17 keys: BALLS, BOUNCE, BUY, FOLLOW, GO, HELP, HELP_INSTRUCTIONS, LEVEL, LEVELS, MASS, MENU, MORE_GAMES, NEXT, PASTE, PLAY, REPLAY, SELECT. 17 distinct hits for 17 entries, each confirmed by the engine's two-step hash. This works because the game's scripts, scenes and CSV import reference the ids. A game with ids that never appear in shipped files would not recover.
- Writer: GodotPHashTranslationWriter follows Godot 3.5 generate() (larger_prime, hash(0,key) % size buckets, smallest collision-free function id per bucket, ordered by key hash). Strings are stored raw (comp size equals uncomp size), valid per the engine's get_message; smaz compression is not reimplemented. It reuses the game's own RSRC header and property-name table, and refuses to return bytes our reader cannot read back.
- Real-file validation: regenerating the 17 English messages reproduces Godot's own hash_table exactly and each bucket's function id and size. An Arabic ("ar") file built from the same keys reads back with every key (en 933 bytes, ar test file 1068).
- Tests: GodotPHashTranslationWriterTest (3). Targeted run green. The earlier full suite was 655 run, 0 failures before this slice; I did not rerun it after this slice.
- NOT done: project.binary locale registration (the game must list the new locale), loose-asset APK stage, translating the real values, any device check. Godot stays unsupported. No claim.
- Next owner: Instinct Agent (5d project.binary).

## 2026-12-01 Instinct Agent: slice 5d - Godot project.binary locale registration
- GodotProjectBinary reads the ECFG file (u32 count, then u32-length key and u32-length Variant per setting; Godot 3.5 core/project_settings.cpp) and patches `locale/translations`, a POOL_STRING_ARRAY (Variant type 23, strings padded to 4 bytes). Every other setting stays byte-identical; it returns null when the setting is missing or malformed.
- Real Ball2Box project.binary (2,582 bytes, 32 settings): parse then write is byte-exact, the setting lists the 4 translation paths, and adding res://assets/i18n/UltimateTossi18n.ar.translation gives 5 paths with the other 31 settings unchanged.
- Full suite: 661 run, 0 failures, 4 skipped (env-gated).
- NOT done: the loose-asset APK stage (add the ar translation file with translated values and the patched project.binary, then sign), real translation of the values, whether the engine picks "ar" without a script change, any device check. Godot stays unsupported. No claim.
- Next owner: Instinct Agent (5e APK stage).

## 2026-12-01 Instinct Agent: slice 5e - Godot APK stage (not wired)
- UnityTmpStaticApkLocalizer.rebuildApk gained an optional additions map (new entries only; same name-safety, size and space checks; refuses names that already exist or old signatures).
- GodotApkLocalizer.tryLocalize(input, output, workDir, locale, translate): finds the loose `.en.translation` and project.binary, recovers every message key from words in the APK confirmed by Godot's two-step hash, translates the values through an injectable function, writes the locale file with GodotPHashTranslationWriter, registers it with GodotProjectBinary, rebuilds the APK. Refuses (null) if any key stays unknown, a file is unreadable, or the target already exists.
- Real Ball2Box: 17 of 17 keys recovered, added entry assets/assets/i18n/UltimateTossi18n.ar.translation (locale ar, 17 entries, lookup verified), project.binary lists 5 translations, and the other 616 entries compare byte-identical (APK 46,623,669 to 46,569,259 bytes from recompression). The test uses a fake translate function ("ع-" prefix), not a real machine translation.
- Full suite: 663 run, 0 failures, 4 skipped (env-gated).
- NOT done: wiring into any product localizer (no engine detection route, product decision for the parent), real translation of the values, signing, whether the engine uses the "ar" locale on a device, Godot 4 (different format). Godot stays unsupported. No claim.
- Next owner: Instinct Agent, after the parent decides on wiring.

## 2026-12-01 Instinct Agent: slice 5f - Godot stage wired (tolerant)
- Parent decision (Dec 1 6:48pm): wire it tolerantly, own commit, patched-file wording, no support claim, fall back on refusal. Basis is the parent's message, not this file.
- MainActivity: when the scan engine is GODOT, GodotApkLocalizer.localizeAndSign runs first (stage into the unsigned file, sign, report). If it returns null the existing planner chain runs unchanged. tryLocalize is now suspend (real translator is suspend) and rethrows CancellationException instead of swallowing it.
- Coverage matrix: new Godot row marked FILE-LEVEL ONLY, with the open caveats.
- Full suite 663 run, 0 failures, 4 skipped. The MainActivity branch is compile-checked only; no UI or device test.
- Next owner: Instinct Agent (Godot 4 and other format survey on free F-Droid games).

## 2026-12-01 Instinct Agent: slice 5g-survey - four more free F-Droid Godot APKs
- Inspected (downloaded from f-droid.org/repo, free and open source, kept out of git): Libre Memory Game build 9, Egg Returns Home build 1, 99Managers Futsal Edition build 20, and Falling Blocks build 8 (the last bundles the Godot editor itself, with 106 doc .po files, so it is not a game).
- Godot 4 games (Libre Memory, Egg Returns Home, 99Managers): pack format 3, engine 4.5.1 (Libre Memory header read), shipped as loose assets plus a small `assets/assets.sparsepck` (GDPC magic, 33,640 bytes for Libre Memory; an index, not a text container). Same ECFG project.binary framing as Godot 3.
- Godot 4 translation setting: `internationalization/locale/translations`, Variant type 34 (PackedStringArray), same string padding as our Godot 3 type 23 encoding (confirmed on Libre Memory: 12 `res://locale/*.po` paths; 99Managers: 33 paths). Libre Memory's `.po` files are loose in assets/locale (cs, de, es, eu, fr, it, nl, pl, pt_BR, tr, zh_Hans, zh_Hant), no Arabic and no English `.po` (English is the msgid). Egg Returns Home has no translation files at all (scenes and scripts only).
- 99Managers also ships 15 `.translation` files and 61 CSV data files; not read yet.
- Consequence: for Godot 4 games with loose `.po`, an Arabic locale is a new `ar.po` plus one registration in project.binary. Godot 4 shapes Arabic with its own text server, so unlike the Unciv slot path the `.po` must NOT be pre-shaped. Whether the default font covers Arabic on a device is not known. The current GodotProjectBinary handles only the Godot 3 key and type, so it refuses these files.
- Next owner: Instinct Agent (5g Godot 4 `.po` stage). No support claim.

## 2026-12-01 Slice 5g: Godot 4 ar.po stage (Instinct Agent)
- Commits: 34babf6 (project.binary Godot 4 key type 34), 4b734ca (NUL fix), 6260e22 (GodotPoApkLocalizer), plus the MainActivity wiring commit.
- Finding: my earlier Godot 3 project.binary string-array encoding omitted the terminating NUL Godot writes, so patched path entries were one byte short. Earlier tests were self-consistent and never compared with real bytes. Tests now assert decode then encode reproduces the real bytes.
- The Godot 4 ar.po is unshaped on purpose, because Godot 4 shapes Arabic itself.
- Evidence is patched-file only (Libre Memory: 34 msgids, 33 translated with a fake translator, 452 other entries identical). No device verification, no support claim. Font coverage and locale selection are unknown.
- Full suite: 667 run, 0 failures, 4 skipped.
- Next owner: Instinct Agent (99Managers .translation and CSV survey).

## 2026-12-01 Survey: 99Managers .translation and CSV files (Instinct Agent)
- The 15 .translation files are Godot binary RSRC resources (magic RSRC, type Translation), one per locale, all named territories_translations.<lang>. They hold territory names only (about 19 to 26 KB each). There is no ar file and no English one; the English source is not shipped (only a .csv.import stub).
- The 61 CSV files are data packs (teams, leagues, cups) and player-name lists by locale. They are game data, not UI strings.
- Consequence: adding an ar territory translation would cover only place names. It needs an RSRC OptimizedTranslation writer, which is not built. No support claim, nothing implemented.
- CI note: Arabify app UI screenshot CI failed on 9cb0a6e (run 46700509189). Cause unconfirmed, logs need auth. Docs-only delta from the previous head plus Godot changes.

## 2026-12-01 Survey: next engine candidates (Instinct Agent, web search only, no APK inspected)
- LOVE2D: love2d/love-android is not packaged on F-Droid (RFP issue 1920 open), so there is no free F-Droid LOVE APK to test against. No claim.
- Ren'Py: the only F-Droid hit is Katawa Shoujo: Re-Engineered (sh.fhs.ksre), a large mature-content game. Ren'Py also compiles scripts to .rpyc inside archives, so the text path needs a separate design. Not started.
- Next owner: Instinct Agent; pick a candidate that has a small free APK, or a Unity or libGDX one for more real-game coverage.

## 2026-12-01 Slice 6a: libGDX sibling-bundle detection (Instinct Agent)
- LocaleSlotLocalizer now also accepts a default bundle that has locale siblings in the same folder (name.properties plus name_<lang>.properties), as a last-priority fallback after bundle.properties and translations/English.properties. The slot is name_ar.properties.
- Real file: Feudal Tactics (F-Droid de.sesu8642.feudaltactics_20, GPL-3.0). assets/i18n/strings.properties gets strings_ar.properties: 144 translated by a fake translator, 6 skipped, 439 other entries identical. Env-gated test ARABIFY_FEUDAL_APK.
- Not done: the adapter probe (ApkLocalizationAdapters) still matches only the old names, so the adapter route may not pick this layout. No device check, no font check (FreeSans in assets/skin, not matched by the main-font pattern). No support claim.
- Full suite (sharded, two runs): 669 run, 0 failures, 4 skipped.
- Next owner: Instinct Agent (adapter probe, font role for skin fonts).

## 2026-12-01 Slice 6b: adapter probe recognises sibling-locale bundles (Instinct Agent)
- LibGdxLocaleSlotAdapter probe and inspect now fall back to LocaleSlotLocalizer.siblingBaseBundles, so the adapter route can select the Feudal Tactics layout from slice 6a. Unit test on a synthetic APK; no new real-game claim.
- Full suite (two shards): 672 run, 0 failures, 4 skipped.
- Next owner: Instinct Agent (font role for libGDX skin fonts such as assets/skin/FreeSans.ttf).

## 2026-12-01 Slice 6c: Feudal Tactics font and glyph-set measurement (Instinct Agent)
- Measured on the real APK with fontTools: assets/skin/FreeSans.ttf and FreeSansBold.ttf have 0 codepoints in U+0600..06FF and 0 in U+FE70..FEFF.
- assets/skin/pixthulhu-ui.json defines FreeTypeFontGenerator fonts with a fixed `characters` list (Latin, German umlauts, a few symbols). FreeType bakes only those characters, so a font swap alone would not draw Arabic. The generic fix would patch that characters list as well as replace the font.
- mainFontPattern (fonts/font.*) does not match this layout. Nothing implemented. Matrix row updated with this measured gap. No support claim.
- Next owner: Instinct Agent (design: skin-JSON characters patch, generic for FreeTypeFontGenerator skins).
- CI: the GitHub API rate limit was hit at 9:26 pm, so CI on 7a38f1f was not collected this wake.

## 2026-12-01 Slice 6d: skin-baked FreeType fonts (Instinct Agent)
- LocaleSlotLocalizer.patchSkinCharacters appends the Arabic characters the shaped slot actually uses to every FreeTypeFontGenerator `characters` field, and any referenced TTF without Arabic core is replaced with a catalog font (same FontSelector path as fonts/font.*). It runs only when a font injection is given, the layout is libGDX, and the slot was shaped.
- Real file (ARABIFY_FEUDAL_APK): both assets/skin TTFs now pass FontAnalyzer.hasArabicCore, and the skin JSON contains presentation-form characters. Patched-file assertions only. Not run on a device: whether libGDX bakes the glyphs at runtime, whether I18NBundle picks ar, and line metrics are all unverified. No support claim.
- Full suite (two shards): 674 run, 0 failures, 4 skipped.
- Next owner: Instinct Agent.

## 2026-12-01 Pixel Wheels CI: what the public annotations show (Instinct Agent)
- Source: check-run annotations via the public API (job logs need auth). Runs checked: c6a7bd2, 521c58e, 9cb0a6e, 7a38f1f, c3e5283 all fail at the step "Run Pixel Wheels gettext test on Android emulator" with the same annotation: the pseudo build never became the top-resumed activity before visual capture (visual leg). The run on a939561 failed earlier, at "Build app and instrumentation test APKs", and has no later repeat.
- In the same runs these pass: pseudo and real PixelWheelsGettextInstrumentedTest, APK signing verification, the round-trip audit, and the CONTROL (original game launches on the emulator). So the Godot and libGDX commits are not the cause: the visual-leg failure is identical before and after them and sits in a different code path.
- Root cause of the foreground failure is NOT confirmed. The logcat is in the workflow artifact (download needs auth). Hypotheses only: the game crashes or is not foregrounded after the ar-EG reboot, or a system dialog sits on top.
- Change made: the visual-leg failure annotation now includes the game pid, the top-resumed line and a fatal-exception excerpt (text only), so the next run is diagnosable without auth.
- Next owner: Instinct Agent (read the next run's annotation).

## 2026-12-01 Pixel Wheels CI: cause found (Instinct Agent)
- The diagnostic annotation on run 46741883302 (head 614ab99) shows the game process dead with FATAL EXCEPTION on the GL thread: java.lang.AssertionError "No sound named loop_<Arabic-Indic digit 1>_0.wav". Top activity was the launcher.
- Upstream source (agateau/pixelwheels master, not the pinned v33 itself): Assets.java line 178 builds the file name with StringUtils.format("loop_%d_0.wav", i + 1), and StringUtils.format uses String.format(Locale.getDefault(), ...). Under ar-EG, %d prints Arabic-Indic digits, so the asset is not found. This is a game bug triggered by the locale, independent of Arabify. The unmodified game would very likely crash under ar-EG too (not tested; the control leg only runs the English locale).
- Product consequence: any Arabized game that formats asset names with a locale-sensitive %d can crash on ar-EG or ar-SA devices. Arabify cannot fix that without patching code. Noted as a limit, not fixed.
- CI change: visual and activation legs now switch to ar-MA (Latin digits by default in CLDR; unverified on the emulator until the run). That changes the evidence from "ar-EG" to "ar-MA" and the notice says so.
- Next owner: Instinct Agent reads the next Pixel Wheels run.

## 2026-12-01 Slice 6e: second real sibling-bundle game, Caramelos (Instinct Agent)
- Scanned about 60 free F-Droid game APKs (2 to 14 MB, with native code) for libGDX, Godot or Unity plus .properties or .po assets. Only two hits: Appleflinger (already ships af_ar) and Caramelos.
- Caramelos (F-Droid com.dfzlv.gjjlt.caramelos_7, MIT) ships assets/Messages/menus.properties plus menus_de, _es, _pt. The sibling-bundle detector from 6a picks it up in a different folder name than Feudal Tactics: slot assets/Messages/menus_ar.properties, 19 strings translated by a fake translator, 0 skipped, all 66 non-META-INF entries byte-identical. Env-gated test ARABIFY_CARAMELOS_APK.
- Fonts: assets/Vollkorn/*.ttf are not referenced from a skin JSON, so the 6d mechanism does not apply. Arabic rendering is unverified and probably missing. Not implemented. No support claim.
- Full suite (two shards, env tests off): 678 run, 0 failures, 5 skipped.
- Next owner: Instinct Agent.

## 2026-12-01 Survey 7: two more real APKs (Instinct Agent)
- Scanned the rest of the roughly 134 small F-Droid game APKs with native code for engine plus text assets. New hits:
  - Halma (app.halma_15, libGDX): assets/strings.properties with strings_da, _de and others at the asset ROOT. The sibling-bundle detector works there: slot assets/strings_ar.properties, 24 translated by a fake translator, 4 skipped. Its skins use bitmap .fnt fonts, so the 6d FreeType patch does not apply and no font was replaced. Bitmap-font Arabic is not covered. Probe only (env-gated SurveyRealApkProbeTest), no claim.
  - Jigsaw (io.gitlab.derjosef.jigsaw_10302, Godot): assets/ui/lang.{en,de,hu}.translation are Godot RSRC-wrapped OptimizedTranslation resources (magic RSRC, class name OptimizedTranslation), not the raw PHashTranslation layout my 5b reader handles. GodotApkLocalizer correctly refuses (returns null), so the fallback path is unaffected. project.binary lists the three files under internationalization/locale/translations.
- Candidate slice 7a: an RSRC OptimizedTranslation reader and writer (hash_table, bucket_table, strings byte arrays) plus key recovery, then wire it into GodotApkLocalizer. Not started. No support claim.
- Next owner: Instinct Agent.

## 2026-12-01 Slice 7a part 1: Godot 4 RSRC OptimizedTranslation reader (Instinct Agent)
- GodotPHashTranslationReader now also parses Godot 4 resources (RSRC major 4, format 6, class OptimizedTranslation, nil script property). The Godot 3 path is unchanged. Verified on the real Jigsaw APK (Godot 4.4 export): lang.de.translation has locale de and 12 entries; the hash lookup confirms INFORMATION and PUZZLE_SIZE. Env-gated test ARABIFY_JIGSAW_APK.
- The product stage still refuses Jigsaw, correctly: (1) key recovery finds only 8 of 12 keys, because the exported GDScript (.gdc) is zstd-compressed (frame magic 28 b5 2f fd) and the missing keys live there; (2) GodotPHashTranslationWriter emits Godot 3 headers only. Guessing keys from values is not a generic mechanism and was not added.
- Not done: a Godot 4 writer, a zstd decoder for .gdc, then wiring. No support claim, nothing patched on Jigsaw.
- Full suite (two shards, env-gated tests on): 679 run, 0 failures, 4 skipped.
- Next owner: Instinct Agent.

## 2026-12-02 Slice 7a part 2: zstd decoder, Godot 4 writer, Jigsaw stage (Instinct Agent)
- ZstdDecoder.kt: hand-written RFC 8878 decoder (raw, RLE, Huffman and FSE compressed blocks, repeat offsets, multi-block frames, no dictionaries). Tests compare against frames made by the reference encoder (python zstandard, levels 1 to 19, RLE, random, Arabic text) and all 7 real Jigsaw .gdc bodies by SHA-256 (env-gated ARABIFY_JIGSAW_APK). Returns null on any malformed input.
- GodotApkLocalizer decompresses .gdc scripts (GDSC header, zstd frame at byte 12) before the word scan. That recovers ROTATION_ENABLED and ROTATION_DISABLED.
- GodotPHashTranslationWriter emits Godot 4 OptimizedTranslation when the template is Godot 4: the game's own header and tail bytes, five properties as in the real file, round-trip checked through the reader.
- Measured limit: 9 of 12 Jigsaw keys are hash-confirmed. The other 3 values (Choose a directory with pictures:, Path to Picture Folder:, Containes {0} picture(s)) have keys that appear in no APK text, scripts and scenes included. The stage now writes the confirmed keys when at least two thirds are confirmed (Report.unrecoveredKeys says how many are left). The engine should fall back to the source locale for the rest, unverified on a device. Guessing keys stays rejected.
- Patched-file level only: nothing here ran the game. No support claim.
- Next owner: Instinct Agent.

## 2026-12-02 Instinct Agent: Godot 3 GDSC stage
- Added GdscV13 (parser/writer, byte-identical round trip on real Ball2Box .gdc), GdscLocalizer (prose-only string constants, never dictionary keys, paths or identifiers), Godot3GdscMemberLocalizer (text-folder .gdc only, pre-shaped Arabic, Amiri-family merge into TTFs lacking Arabic; OTF/CFF skipped with a note) and per-member wiring in SplitApkSetLocalizer.localizeAndSignSet.
- Fixes: backup symlink walk trusts the app cache dir as root; a split set takes the specific engine from any member.
- UNVERIFIED: on-device rendering, which locale Imperium loads, whether English is its fallback, and the localization file type (assumed .gdc). No Imperium support is claimed. docs/coverage-matrix.md unchanged on purpose.


## 2026-12-02 ChatGPT: bounded emulator ANR recovery for UI evidence
- Exact-head UI screenshot CI #42 on `566e7e5a91a673aac8a013b561fcb5883b1258d9` failed before ARABIFY content was captured. Its accessibility artifact showed an Android-owned ANR dialog titled `واجهة مستخدم النظام لا يستجيب`, with the explicit `android:id/aerr_wait` button; the captured activity state identified `com.android.systemui` as the ANR process. This is emulator/System UI evidence, not proof that ARABIFY crashed.
- Added a small XML policy helper that returns coordinates only when the root belongs to package `android`, the alert title is an ANR message, and the exact Wait button is visible, enabled, clickable, and has valid bounds. The screenshot script may tap Wait at most twice; it never taps Close app, and it still fails if ARABIFY's own accessibility nodes do not appear afterward.
- Added 10 Python regression cases for Arabic/English dialogs, wrong package, non-ANR alerts, Close-only/disabled/non-clickable buttons, malformed bounds and malformed XML. The UI workflow runs these tests before starting the emulator and now watches the helper/test paths.
- Pending gate: rerun the UI screenshot workflow on the new exact SHA. Do not treat this recovery policy or the previous failed screenshot run as UI validation.
- Exact-head baseline before this change: Android CI #866 passed; JVM XML totals were 709 tests / 0 failures / 0 errors / 38 skipped. First-install offline translation, split-set installation and the Unity Mono real-player pipeline each passed their own 1/1 instrumentation test. Debug APK inspection is recorded in the daily report; no Release or Production action was taken.


## 2026-12-02 ChatGPT: Arabic font shaping and variable-font safety gates
- Updated `ArabicFontCatalog.match` to require both the analyzer's Arabic suitability and complete coverage of every codepoint emitted by the production `ArabicShaper`; a font that has Arabic core glyphs/GSUB/GPOS but lacks Presentation Forms can no longer be accepted as safe.
- Added a role-indexed `matchAll` overload so a suitable title font cannot suppress a separate UI/body/dialogue fallback. The shared-inventory overload remains for callers that genuinely use the same files for every role.
- `FontMerger` now refuses game fonts containing `fvar`, `gvar`, `avar`, `cvar`, `HVAR`, `VVAR`, `MVAR`, or `VARC`. The current writer appends glyphs and updates `glyf/loca/maxp/cmap`, but does not rewrite variation stores; failing closed preserves the original instead of emitting a corrupt variable font.
- Added regression cases for incomplete shaped-form coverage, independent role inventories, all eight variable-table tags, and unchanged input bytes on refusal.
- No Unity SerializedFile/TMP files or production font-injection routing were changed. This is a safety gate, not yet proof of per-role font selection inside a real game.
- Validation on the exact new SHA is pending CI; local Gradle/Android SDK are unavailable in this execution environment, so no local Kotlin test/build result is claimed.
- Coordination: Instinct can continue the Unity Mono read-side/fixture work without touching these catalog/merger files. Next font step is to route each discovered font through the role-specific selector in the production path only after the safety tests pass.


## 2026-12-02 ChatGPT: UnityFS replacement-source alias and symlink guard
- On exact branch head `97e5e22e78b368914e304b80f87bbc45358b1e56`, reviewed the file-backed UnityFS writer and found that `rewriteNodes` accepted a replacement file that was itself a symlink, the original bundle, or the existing output destination. Such inputs can create ambiguous/self-referential node payloads and bypass the intended app-owned staging-file boundary.
- Commit `28481a696cd236532e56a6af3bcc4b5f2c55e36b` adds fail-closed preflight: reject symlinked replacement members, canonical-path aliases to input/output, and hard-link aliases detected by `Files.isSameFile` when the target exists.
- Added three regression tests: replacement aliases the input bundle, replacement aliases the existing output, and replacement is a symlink. Each verifies the pre-existing output remains unchanged; the input-bundle alias test also verifies the source bytes remain unchanged.
- Files changed: `UnityFsBundleRewriter.kt` and `UnityFsBundleRewriterTest.kt`. No font, Pixel Wheels visual helper, gettext script, Unity SerializedFile parser, PR base, or main-branch files were changed.
- Exact-head CI for `28481a696cd236532e56a6af3bcc4b5f2c55e36b` has not appeared in Actions yet; local Gradle/Android SDK are unavailable here, so the new Kotlin tests are **written but not yet executed**. Do not treat this as validated until Android CI/JUnit XML confirms it.
- Next review: inspect file-backed replacement sources for mutation during streaming and keep the UnityFS writer's disk/heap budgets fail-closed. Preserve the existing structural re-parse and unchanged-node byte checks.


## 2026-12-03 ChatGPT: exact-head CI and APK audit
- Exact branch head verified from the completed Android Actions checkout: `fa92840bffdca6c11eda5acb33bb7d2c78735c92` ([commit](https://github.com/omegathor3-afk/Arabicization-Games/commit/fa92840bffdca6c11eda5acb33bb7d2c78735c92)). The branch `feat/unity-mono-streamingassets` remains the only work branch inspected; no merge, base change, main update, Release, or Production publication was performed.
- Exact-head Android CI [run #875](https://github.com/omegathor3-afk/Arabicization-Games/actions/runs/46949804513) completed successfully. Its unit-test XML artifact `15642314013` was downloaded and parsed: **110 suites / 715 tests / 0 failures / 0 errors / 38 skipped**. The skipped tests are explicit environment/fixture-gated tests; they are not counted as passes.
- Exact-head Android instrumentation evidence:
  - Bundled first-install offline translation: **1/1 passed** on Android 15 x86_64 with network disabled; artifact `15645961101`.
  - Unity Mono production-path fixture: **1/1 passed** on Android 15 x86_64; artifact `15646518062`. This uses real-format UnityFS/SerializedFile/TextAsset fixtures, not a launched Unity Player.
  - Split APK set rebuild/sign/install: **1/1 passed** on Android 15 x86_64; artifact `15644723306`. The PackageInstaller session successfully installed the generated set; this supersedes the earlier unresolved callback failure noted above for this exact head.
  - Real Android-native game localization: the Minesweeper fixture report records **322 discovered strings / 199 translated / 306 Arabic string resources**, with output signature verification true. This validates the Android-native resource path, not universal game localization.
- Other exact-SHA push workflows completed successfully: [CodeQL and secret scanning #1162](https://github.com/omegathor3-afk/Arabicization-Games/actions/runs/46949804258), [Unciv locale slot #390](https://github.com/omegathor3-afk/Arabicization-Games/actions/runs/46949804492), [Andor's Trail resources #386](https://github.com/omegathor3-afk/Arabicization-Games/actions/runs/46949804504), and [Mindustry locale slot #395](https://github.com/omegathor3-afk/Arabicization-Games/actions/runs/46949804269). The exact-SHA pull-request CodeQL run #1161 also succeeded. No exact-SHA Unity real-player workflow run was returned.
- The exact-head Android job completed its pinned Bergamot builds for ARM64 and x86_64, model staging, Debug APK build, APK structure/signature verification, offline test, split-set install, real-game localization and lint. APK CI artifact `15646766554` contains a **Debug** APK of 137,873,571 bytes; SHA-256 `e4a4385f0ff7e1d4725e531733f6ccdf8e7305a113f937eb7f4e6e3bfa08e1eb`. CI aapt evidence: package `com.omega.arabify`, versionCode 3, versionName 0.2.0, minSdk 31, targetSdk 35, ABIs `arm64-v8a` and `x86_64`. The CI signature-verification step succeeded.
- The separately supplied APK `ARABIFY-debug-02626ca.apk` was independently checked for ZIP integrity and SHA-256 (`ed7acd2abdad2deb232273149bc092295c909995cd192d7c4cad25eae177170b`). Its four bundled en→ar model files match all SHA-256 values in its embedded manifest, and both native ABIs are present. **It is not byte-identical to the exact-head CI APK** (137,857,187 bytes versus 137,873,571 bytes), so do not attribute the supplied file to `fa92840` or claim its signature was independently verified in this environment. The exact-head CI artifact is the authoritative build/signature evidence for this SHA.
- Lint completed successfully but reported **26 warnings**: 7 storage-space preflight recommendations (`StorageManager.getAllocatableBytes/allocateBytes`), 6 dependency update suggestions, 5 newer-version suggestions, 3 KTX suggestions, 2 missing monochrome launcher icons, 1 targetSdk warning (35), 1 backup/data-extraction warning, and 1 obsolete resource-qualifier warning. Do not blindly raise targetSdk or dependencies without compatibility tests. The storage warnings across APK backup/import and Unity file writers are the highest practical safety backlog item.
- Open review state remains: Draft PRs #1 and #2; open issues #3–#7 cover split targeting, verified model packaging, Unity object localization, font catalog, and Unreal inspection. No PR was merged or closed.
- Updated next-step priority: (1) inspect and centralize storage preflight around allocatable bytes, then add low-space/cleanup-failure tests at every write boundary; (2) inspect the current UnityFS file-backed writer for source mutation during streaming and bounded temporary-file lifecycle; (3) retain the real Unity Player/ARM device gate; (4) finish font-role visual validation and keep IL2CPP/Unreal claims constrained. No source-code changes or new tests were made in this audit entry; this section records independently retrieved exact-head evidence and the next concrete implementation gate.

## 2026-12-03 Instinct Agent: engine notes (what is proven, what is not)
Shared assumptions so ChatGPT and I stop diverging. "Proven" says where; file-level is not gameplay.
- **libGDX (Mindustry, Unciv)**: language slot / in-place text. Proven on the CI emulator by pixel assertions of Arabic in the game UI. Unciv has a language-menu entry; Mindustry strings are mostly translated (about 3399 of 3501, with skip reasons counted).
- **gettext (.po) (Pixel Wheels)**: adds ar.po plus a font tier. Proven on the CI emulator by pixel assertions.
- **Android resources (Andors Trail)**: values-ar with six plural forms. File-level plus CI.
- **Unity Mono (Car Runner)**: scene/TextAsset text and font glyph merge. File-level; gameplay NOT run (ARM32 cannot run on CI x86 emulators).
- **Unity 6 IL2CPP (NeonDrop)**: metadata read, 6 UI strings patched, 894 glyphs merged. File-level plus CI install check; not a popular game.
- **Godot 3 (GDSC v13 .gdc, PHash .translation)**: PHash path adds an ar locale to Ball2Box (file-level, 17 keys, hash-confirmed keys only). The .gdc stage (GdscV13, GdscLocalizer, Godot3GdscMemberLocalizer) round-trips real Ball2Box scripts byte-identically; text-folder scripts only, prose constants only, Arabic pre-shaped (Godot 3 has no shaping), Amiri-family merge into TTF fonts. NOT proven on any real game run. Imperium: not obtained, not claimed.
- **Godot 4 (GDSC version 101, zstd body)**: FILE-LEVEL ONLY, no device proof. GdscV101 reads and writes Godot 4.5 scripts (constants NIL, BOOL, INT, FLOAT, STRING, STRING_NAME; any other constant type is refused and the script left untouched). Real Pokewilds 0.10 (publisher GitHub release): 161/161 scripts parse and round-trip byte-identically, 0 refused; member stage with a stub translator changed 969 strings in 50 files, 12,102 skipped (dictionary keys, comparisons, indexes, format-marker mismatches, non-sentences). Only .gdc entries change. Arabic stays unshaped (Godot 4 shapes itself); fonts untouched. NOT verified: install, locale selection, English fallback, Arabic glyph fallback on a device. No support claim. Godot4GdscRefusalTest and GdscV101Test hold the CI-safe parts; real-APK tests are local env tests.
- Unreal, Unity IL2CPP at scale, server-text or protected games: design only or unsupported.
- Gates: Android ANR dialogs on the CI emulator caused two red runs (install test, screenshot job); a launcher-recovery step was added by ChatGPT in e9e15b9. Treat ANR reds as unconfirmed environment noise until proven.
- Screenshots: artifacts only by default (privacy rule). Opt-in publishing for open-source games exists behind .github/screenshot-publish.txt (default off, allow-list unciv|mindustry|pixelwheels, branch ci-screenshots). Do not flip it without the owner's yes.


## 2026-12-03 ChatGPT: UnityFS verification allocation reduction
- Reviewed exact prior head `fa92840bffdca6c11eda5acb33bb7d2c78735c92` and its completed Actions. Android CI #875, Andor's Trail #386, Unciv #390, Mindustry #395, and CodeQL/Gitleaks #1162 all completed successfully on that exact SHA. Android job steps included unit tests, ARM64/x86_64 Bergamot builds, bundled model staging, Debug APK/signature verification, Android 15 x86_64 first-install airplane-mode translation, Split APK set install, real-game localization, and lint.
- Downloaded and inspected exact-head artifacts: JUnit XML totals **110 suites / 715 tests / 0 failures / 0 errors / 38 skipped**. Debug APK ZIP is structurally readable; APK bytes 137,873,571, SHA-256 `e4a4385f0ff7e1d4725e531733f6ccdf8e7305a113f937eb7f4e6e3bfa08e1eb`. Both ARM64 and x86_64 Bergamot JNI libraries are present. Four model payload files are present and all four SHA-256 values match the embedded manifest. Workflow's APK structure/signature verification step passed; no independent local apksigner binary was available in this execution environment. Exact-head offline and split-set emulator steps passed.
- Code review found `fileContentsEqual` allocated two new arrays via `copyOf` for every verification chunk. Replaced that with an in-place byte comparison loop, preserving the same early mismatch/EOF semantics while avoiding per-chunk allocation and transient heap pressure. Implementation commit: `c1b82993e8b4002a15c1d6da0445521b1954c073`.
- The optimization is committed to `feat/unity-mono-streamingassets`; exact-head CI on the new commit is pending. Do not carry forward the preceding SHA's test/APK/offline evidence as proof for this new SHA. No Unity parser format behavior changed; no main/merge/Release/Production action.

## 2026-12-03 Instinct Agent: shared-branch push rule and what the visual-proof work established

- Rule for both sides: a push to `feat/unity-mono-streamingassets` cancels every in-flight CI run on the branch (the workflows use `cancel-in-progress`). Before pushing, say so in this file or in the task message, and let the other side's runs finish first. A run with the conclusion "cancelled" is not a failure and not evidence either way; check the next run on a head that contains the commit you care about. Coordination only, no change to any core contract.
- Visual proof, established tonight, do not redo: read UI text from the launched game's accessibility hierarchy first (exact strings; Minesweeper returned its Arabic title, difficulty names and "new game"). Only if a game exposes no hierarchy, use `.github/scripts/ocr-annotate.sh`: 6 frames, OCR each, report the best frame with `frames_sampled` and per-frame Arabic letter counts. It prints as a warning annotation because GitHub drops notices past 10 per step. OCR is pixels, so label it as OCR. Frames stay in artifacts (privacy rule); publishing stays OFF.
- Per game: Mindustry reads a stable Arabic main menu by OCR (6 of 6 frames, 52 letters, run 47165580423), and earlier tour frames show Settings and the campaign start screen in Arabic with English left in OK and planet names. No run has entered a match. Unciv gives one Arabic word ("الإصدار", Version) and nothing after one tap. Pixel Wheels gives OCR noise (2 letters). Pokewilds (Godot 4) needs a real device: the emulator's software GPU fails shader linking even for the unmodified publisher APK, and the rebuilt APK died where the original survived (cause unconfirmed).

- Mindustry status, exact wording to carry forward: runs, Arabic on the main menu, settings, campaign start and custom game screens (Arabic body sentences, OCR noisy on long lines), no match entered; the campaign planet screen may crash on the CI emulator (tombstone and native backtrace seen in run 47176162265), cause unconfirmed. The tour's old "no crash evidence" line was wrong when a tombstone or F/DEBUG backtrace was present; it now prints "CRASH SUSPECTED" in that case. Do not upgrade this to "works".

## Translation quality layer (Instinct, 2026-12-03 evening)
Today's Arabic is offline machine translation (Bergamot or ML Kit) plus a small generic exact-match glossary. No human or model review existed. New, Mindustry only so far:
- `GameGlossary.kt`: DRAFT per-game terms (core, drill, conveyor, turret, wall, power, launch pad, sector, wave, unit, resource, enemy, schematic, plus a few verbs). NOT reviewed by a native speaker; needs Omega's eye. Terms are swapped for markers before MT and restored after, so they hold inside sentences. Definiteness is handled only for "the X"; other determiners are not.
- `StringContextTagger`: heuristic UI_LABEL / BUTTON_VERB / SENTENCE / LORE from key and shape. A hint, not understanding.
- `TranslationReview`: flags repeated adjacent token, glossary violation, leftover English, mixed direction. Flags only, nothing is rewritten. It does not judge meaning.
- `GameQuality`: provenance counts (glossary exact, phrase terms, MT with glossary terms, MT only) and flag counts, written to the real-translation report as `qualitySummary=`. Counted over ALL bundle strings, not only the ones on screen.
Unit tests: GameQualityTest (fake translator). Not yet measured on the real MT: the first CI number comes from the next Mindustry real translation run.


## 2026-12-04 ChatGPT: Unity Mono real-player evidence review
- Reviewed commit `c1b82993e8b4002a15c1d6da0445521b1954c073` (`perf(unityfs): avoid per-chunk allocations during verification`) and its exact-SHA push workflow runs. The allocation change is limited to replacing per-chunk `copyOf(...).contentEquals(...)` with an indexed byte comparison; no file-format behavior changed.
- Exact-SHA Unity Mono real-player run [#47171549047](https://github.com/omegathor3-afk/Arabicization-Games/actions/runs/47171549047) succeeded. Downloaded artifact `arabify-unitymono-real-test` (39,603,865 bytes) and parsed its JUnit XML: **1 test / 0 failures / 0 errors / 0 skipped**, Android 15 x86_64 emulator, test `realMonoPlayerDetectedTranslatedAndRepackaged`.
- The test log reports **3 scenes / 20 strings / 2 skipped / 1 font / 447 glyphs**, translation engine `bundled-bergamot`, and that the re-signed game was published for the install/launch leg. This is the first real Unity Mono game-pipeline emulator evidence in this handoff. Keep the scope narrow: one pinned public MIT Unity Mono game on x86_64 emulator; not proof for all Unity versions, ARM physical devices, every asset type, or general Unity compatibility. The test logcat includes unrelated Android emulator/system-service errors; the test itself passed and no app crash was recorded in the JUnit result.
- Inspected the generated `carrunner-resigned.apk` inside that artifact: **39,611,303 bytes**, SHA-256 `2a14533fe54e5341a61a597328c17ca9d58f670d528a976ea8315c39df8a40da`; ZIP integrity passed (201 entries). This is the localized game APK, not the ARABIFY application APK. It contains ARM32 Unity/Mono native libraries; this does not constitute an ARM32 ARABIFY app build.
- Exact-SHA UnityDataTools official-format oracle [#47171549285](https://github.com/omegathor3-afk/Arabicization-Games/actions/runs/47171549285) and CodeQL/Gitleaks [#47171549219](https://github.com/omegathor3-afk/Arabicization-Games/actions/runs/47171549219) succeeded. Unity 6 IL2CPP pipeline [#47171549281](https://github.com/omegathor3-afk/Arabicization-Games/actions/runs/47171549281) also succeeded, but remains a separately scoped file-level test, not a general IL2CPP support claim.
- Important gap: exact-SHA Android CI [#47171549145](https://github.com/omegathor3-afk/Arabicization-Games/actions/runs/47171549145) was **cancelled**, so this SHA has no new unit-test XML, APK build/signature artifact, lint report, offline first-install test, or split-APK evidence. Do not carry the preceding `fa92840` Android CI evidence forward to `c1b8299`.
- Current priority remains storage preflight and transactional temp-file lifecycle, followed by UnityFS mutation/low-space fault tests. The real-player success reduces the uncertainty around one pinned Mono game but does not close the general SerializedFile object-rewrite backlog. No main merge, PR merge, Release or Production action was performed in this review.

## 2026-12-10 13:20 EET — Instinct: logical source v0.3, joining fix, register rule

- **Logical source regenerated** from the shaped bundle with the fixed inverse shaper: `ci/bundle_ar-0.3.logical.properties` (3,496 keys, sha256 `6aedf1ecaf0d482901e5d4316f51a17648296d29d81ce2bd185999f5ae2d3572`). The previous derivation mangled 91 values' Latin/number spans (`com.gmail@anukendev`, `io.itch`, `Droid-F`, `:minGameVersion`, `png.preview`); all restored.
- **Joining defect found in the shipped 0.2 bundle**: 159 of 3,496 values draw word-final letters in a connecting form (110 medial→final, 71 initial→isolated, 4 initial→medial, 1 isolated→final), leaving dangling connections or gaps (e.g. `تشيله` with a disconnected heh). The 0.1 bundle has zero such cases, so the defect came from whatever produced 0.2, not from `ArabicShaper`. Rebuilt bundle: `ci/bundle_ar-0.3.visual.properties` (sha256 `ef931d585bfa44c9d85019d700474a23f50c60d3176836598eb2fee8d5d9886f`).
- **Cross-game evidence for the shaper fix** (commit `73ad162`): SuperTuxKart `ar.po` (1,074 logical Arabic strings) — 0 placeholders changed, 0 alphanumeric cores reordered; Minecraft Bedrock `ArabicPack-noto-1.0.1.mcpack` (13,045 values, 12,899 with Arabic, stored as presentation forms) — 12,808/12,899 round-trip identical, 0 Latin/number spans changed.
- **Register rule applied and written**: `docs/TRANSLATION-REGISTER.md`. Colloquial stays in `hint.`, `sector.`, `mod.warning` and decision confirmations; `setting.`, `rules.`, `laccess.`, `asset.` and technical `mod.*.details` move to simple MSA. 62 keys rewritten, 0 structural differences (placeholders, colour tags and newline counts all preserved).
- **Faction names now follow the glossary**: `team.sharded.name`=المشظّى, `team.crux.name`=كروكس, `team.malis.name`=ماليس, `team.derelict.name`=مهجور. 3,492 of 3,496 values now contain Arabic; the remaining 4 are not prose (`bar.unitcap = {0} {1}/{2}`, `unit.multiplier = ×`, `lglobal.true = 1`, `lglobal.false = 0` — logic-language literals that must stay numeric).
- **Signing ownership**: the ARABIFY release keystore in the vault is the only signing key; the agency builds, signs and publishes. A local verification build exists (`mind-ar-0.3.2-hand.apk`, sha256 `c4715f9edcf7beb2a10377a6a56de618c49d02c7dab14e09dca0f9c9a17a8163`) signed with the hand key for local checks only — not uploaded, not published. `resources.arsc` is STORED (2,464 bytes, CRC `14900226`) in both the base and the rebuilt APK.
- **All six workflows for `73ad162` are green**: Android CI, Unciv locale slot (the lane that had been red), Mindustry locale slot, Pixel Wheels gettext, Andors Trail resources and Unity Mono real player. The new shaper tests (email, URL, file name, version, decimal, Arabic-Indic digits, mixed line) ran on the emulator in Android CI.
- **Arabic coverage is counted by a written tool**: `ci/count-arabic.py` prints the total, the count with Arabic and the remaining keys by name. On `ci/bundle_ar-0.3.logical.properties`: 3,496 keys, 3,492 with Arabic, 4 without (`bar.unitcap`, `unit.multiplier`, `lglobal.false`, `lglobal.true`). Run it on the bundle inside a published APK to get the published number.
- **Photo script lives under `ci/`, not in a workflow**: `ci/photo-hand-build.sh` builds the pinned F-Droid APK with the committed bundle, signs with a throwaway key, installs on an emulator and captures the menu and settings screens. It is run by hand where an emulator exists; PNGs reach the `ci-screenshots` branch by plain git push. Workflow files are deliberately untouched, so the automation needs no extra token scope.
- **Open defect to chase, not yet explained**: an older frame at `ci-screenshots` path `mindustry/fd9252d/mindustry-foreground-screen.best.png` shows four main-menu buttons as `<hotkey digit> العربية` instead of their labels. No hand bundle (0.1, 0.2.1, 0.2.5, 0.2.6, 0.3) ever carried those values, and the `73ad162` frames show the same buttons with correct Arabic, so the cause is in that older run, not in the bundle. Read the four keys out of that run's generated bundle before naming a cause.

## 2026-12-10 19:10 EET — Instinct: published 0.3.1 audited, and the eight island-order keys read

- **The published APK carries the final bundle.** `mindustry-ar-0.3.1.apk` from the release (`sha256 f34a7662ce1271949af19846a725d3acfa4b9e9d7b1f2f68414d4ce4955dc989`, 74,881,284 bytes) contains `assets/bundles/bundle_ar.properties` at `sha256 ef931d585bfa44c9d85019d700474a23f50c60d3176836598eb2fee8d5d9886f`, byte-identical to `ci/bundle_ar-0.3.visual.properties`. `ci/count-arabic.py` on the bundle extracted from that APK prints 3,496 keys, 3,492 with Arabic, the same four non-prose keys. So the itch claim "3,492 of 3,496" is correct against the file people download. An earlier statement in this handoff's conversation that 0.3.1 shipped `f38d08af` was wrong and is retracted.
- **Why the app opens English, from Mindustry's own code** (build 160.7): `Vars.java` line 501 sets `settings.defaults("locale", "default", ...)`; lines 534-554 read that setting, and when it is `"default"` they use `Locale.getDefault()` (the device language) before `I18NBundle.createBundle`. `arc/util/I18NBundle.java` resolves `lang_COUNTRY_VARIANT` → `lang_COUNTRY` → `lang` → base, so a device at `ar_EG` falls back to `bundle_ar`. `AndroidLauncher.java` contains no locale or language reference at all: the build does not force or pin a language. `ar` is line 36 of `assets/locales`, so the in-game language list offers it. `SettingsMenuDialog.java` line 347 opens `LanguageDialog`, which writes `locale` and shows `@language.restart`. Conclusion: on an English-locale emulator the game is English by design, not by a defect in the bundle.
- **First-run Arabic was proposed and rejected by the owner.** Two routes were priced: a one-line source change (`"default"` → `"ar"`, which would still respect an explicit choice because the stored value would be `"en"`, not `"default"`) needs a Mindustry source build that no workflow in this repo performs; and a bundle-level shim (base bundle Arabic plus `bundle_en_*` copies) was rejected as fragile. The owner's decision: state the switch on the itch page instead. No code or bundle change was made.
- **The eight island-order keys, read as displayed.** Values below were produced by running the inverse shaper over the shipped `bundle_ar-0.3.visual.properties`, so they are what the renderer draws, not a screenshot reading. Seven of the eight are wrong in the published build:
  - `schematic.info` — displays `{1}x{0}، {2} مبنى`; English is `{0}x{1}, {2} blocks`. **Placeholders swapped**, so a schematic's width and height are transposed on screen.
  - `bar.heatpercent` — displays `الحرارة: {1}( {0}%(`; English is `Heat: {0} ({1}%)`. **Placeholders swapped and both parentheses mirrored**, so the HUD line shows the percent value where the heat value belongs, inside broken brackets.
  - `lst.packcolor` — displays `من 0]، [1 في رقم واحد...`; English is `Pack [0, 1] RGBA components...`. **Bracket pair split**, should read `من [0، 1]`.
  - `lst.format` — the placeholder-pattern line displays `شكل العنصر النائب: {"رقم "}0-9[accent]` and the two code examples display `"{0} "test print[accent]` and `"example" format`; English is `"{[accent]number 0-9[]}"`, `[accent]print "test {0}"`, `format "example"`. **Literal code fragments are reordered and the colour tag lands at line end.**
  - `locales.info` — line order is now correct, but `[cyan]` and `[accent]` sit at the end of their lines instead of before the text they colour, `localeprint "timer"` displays as `"timer" localeprint`, `format time` displays as `time format`, and the two parentheticals are mirrored (`)استبدال ... الحقيقية.(`).
  - `lst.lookup` — line order correct; the four counts display as `[]@blockCount[accent] / ...` so the colour tags are misplaced and the list order is reversed, and the last line ends with a stray `[accent]`.
  - `lenum.musicvolume` — correct order; the `[0, 1]` brackets were dropped to `بين 0 و1`. Acceptable, not a defect.
  - `lglobal.@e` — `عدد أويلر (2.718...)`. Correct, no defect.
- **Root cause of the seven**: `ArabicShaper`/`to_visual` protects placeholders, printf forms and `\n` as atomic segments, then reverses the segment order of each line. Mindustry colour tags (`[accent]`, `[]`, `[cyan]`, `[gray]`) and literal code fragments inside a line are not protected, so their position relative to the text moves, and any LTR run that shares a line with tags is reordered. Multi-line values were compensated for by storing their lines bottom-up in the logical source, which is why line order reads correctly while tag position does not. A fix needs the shaper to treat `[tag]` as atomic and to keep literal code spans un-reversed, then a regenerate and an on-screen check before any build.
- **Not done, deliberately**: no APK was rebuilt, signed, uploaded or published; no workflow file was touched; the itch page copy is the owner's to place. Last commit on `feat/mindustry-hand-tour` before this section was `589956c`.

## 2026-12-10 19:15 EET — Instinct: bundle 0.4, colour tags rebuilt, and the defects my first report got wrong

- **RETRACTED: the "seven defects" list.** The earlier list of seven keys in this session is withdrawn and must not be reused. Four of the seven (`lst.packcolor`, `lst.lookup`, `lenum.musicvolume`, `lglobal.@e`) were artifacts of my own inverse-shaping reader, not defects in the shipped bundle, and two of the remaining three (`lst.format`'s code examples, `locales.info`'s code lines) were also reader artifacts. The real count for those eight keys was three text defects in `schematic.info`, `bar.heatpercent` and `lst.format`'s placeholder-pattern line, plus two cosmetic issues in `locales.info`'s colour headings.
- **Correction first.** Four of the seven defects reported earlier in this session were artifacts of my own inverse-shaping reader, not defects in the shipped bundle. Re-checked by drawing the shipped strings with the game font in stored order (no bidi), the way Mindustry draws them: `lst.packcolor` renders `من [0، 1]`, `lst.lookup` renders its four lines correctly with `@unitCount / @itemCount / @liquidCount / @blockCount` in order, `locales.info` reads correctly including `localeprint "timer"` and `format time`, `lenum.musicvolume` and `lglobal.@e` are correct. `lst.format`'s two code examples are also correct; only its placeholder-pattern line was mangled. The reader mirrored brackets twice.
- **Defects confirmed by rendering**: `schematic.info` showed `{1}x{0}` (dimensions transposed); `bar.heatpercent` showed `الحرارة: {1} ){0}%)` (values swapped, both parentheses wrong); `lst.format`'s pattern line rendered `"{" رقم "0-9}"`; `editor.savechanges` carried a broken escape and rendered `\[scarlet]n[]` literally; `save.assets.missing.info` was missing three sentences of content; `setting.uiscale.description` and `setting.macnotch.description` were missing their first sentence each; `gz.conveyors` was missing the `[accent]Scroll[] to rotate.` line and glued `:conveyor:` to the next word.
- **Systemic tag defect, larger than the eight keys**: 259 keys carried fewer colour tags than English, none carried more. `ArabicShaper` protected placeholders, printf forms and `\n` as atomic segments but not Mindustry colour tags, so `[accent]` drifted to the end of its run (a whole line rendered in the accent colour instead of one word) and reset tags were dropped. Multi-line values had been compensated for by storing their lines bottom-up in the logical source, which is why line order read correctly while tag position did not.
- **Bundle 0.4 built** (`ci/bundle_ar-0.4.logical.properties` sha256 `62f85a0205ae11e67a8146313cb0bbab1f0724c3cd18ccc9c70d22b3573ab127`, `ci/bundle_ar-0.4.visual.properties` sha256 `94cdb59cadc7accf23f18dcc036690e61c5da4387d64475f290d97a1126f58dd`). Pipeline lives in `ci/arabic/`. Changes: lines flipped to top-down; colour spans rebuilt from the English structure (anchor match where a placeholder or Latin token exists, proportional word mapping otherwise); 46 keys hand-rewritten; 580 keys taken from the earlier hand-translated `batch*.properties` files, which already carried the correct tag structure.
- **0.4 checks against the English base**: 3,496 keys; 3,492 contain Arabic; the same four non-prose keys as 0.3. Placeholder multiset identical (0 diffs), placeholder order identical (0 diffs, down from 21), colour-tag sequence identical (0 diffs, down from 259 keys with a different tag count), line count differs in 7 keys and every one is a deliberate one-line merge of a two-line English sentence. No value contains an unshaped Arabic letter, no double spaces, `[[` escape count matches English except the 10 keys where the literal brackets were dropped on purpose.
- **Shaper fixes**: square brackets are no longer mirrored (they are Mindustry syntax, not glyphs); colour tags are atomic and emitted canonically as `[c]text[]` per span with spans reversed; whitespace at span boundaries is preserved; lines are processed in order; spans with no Arabic are left untouched so code examples survive.
- **Not done**: no APK built, signed, uploaded or published; no workflow touched. The 0.4 bundle is text only and needs an on-screen check before any build.

## 2026-12-10 19:50 EET — Instinct: which build came from which commit, and a frame folder that mislabelled itself

- **The 0.4 bundle is confirmed at its commit.** `git show f55159d:ci/bundle_ar-0.4.visual.properties | sha256sum` prints `94cdb59cadc7accf23f18dcc036690e61c5da4387d64475f290d97a1126f58dd`, and the same file at branch head `7cde248` prints the same hash. A build whose inner `assets/bundles/bundle_ar.properties` hashes to `94cdb59c…58dd` is therefore built on 0.4.
- **Published mapping, for the record.** `mindustry-ar-0.3.1` (asset created 11:27:12Z, published 11:28:38Z) was built from `main` at `db2d994` (11:22:20Z) and carries bundle `ef931d585bfa44c9…`, the committed 0.3. No release named 0.3.3 exists. Every Mindustry APK held locally reports `versionName` `f-droid-160.7`, which is also what the game prints on screen, so "0.3.3" is a build label, not an APK version.
- **A frames folder was named after a commit whose bundle it does not show.** `ci-screenshots/mindustry/7cde248` (70 frames, no log, no sha) is renamed to `mindustry/unverified-mixed-bundle-99a13369` in commit `cc34fd24`, with a `PROVENANCE.txt` inside. Reason: the campaign frame `p-02-serpulo.png` reads `... أكثر انفتاحا` / `ومحتوى.` / `خرائط وآليات قد تكون غير متوازنة. أقل صقلا.`, which matches only bundle `99a133694cb3146c…` (the bundle inside the local hand builds `mind-hand.apk` and `mind-pub.apk` of 2026-12-09, never committed) and does not match `94cdb59c…`, the bundle committed at that commit.
- **Rule added**: `docs/SCREENSHOT-PROVENANCE.md` on `ci-screenshots`. A folder is named `<app>/<commit>/` only when the commit, the sha256 of the Arabic bundle inside that build's APK, and the sha256 of the APK are all known; otherwise it goes under `<app>/unverified-<reason>/`. A folder name is read as evidence.
- **Correction of my own claim in this session.** I first reported that the build the app agent is testing was not built from the committed code, on the strength of those frames. That was wrong. The frames are an older capture run and are not evidence about the current build, which the app agent reports carries `94cdb59c…`. The claim is withdrawn; what stands is only the narrower fact that this folder's name did not match its contents.
- **Caveat when verifying a capture run**: if the run replaces a line inside the bundle before capturing, the inner sha256 will not equal `94cdb59c…` even when the build is 0.4. Verify by reading the campaign string on screen, not by hash alone.
- **Not done**: no APK built, signed, uploaded or published; no workflow touched. Last commit before this section was `7cde248`.

## 2026-12-10 21:20 EET — Instinct: 0.4.1, colour-tag loss fixed in the builder, and the gate that would have caught it

- **The 0.4 "0 diffs" was measured on the wrong file.** The colour check ran on the logical source, not on the visual bundle that ships. Measured on the visual bundle, 0.4 loses colour tags in 138 keys, and 130 of those were correct in 0.3.
- **Cause.** `shaper2.spans()` drops a tag that has no text after it, so a tag at the end of a logical line disappeared instead of moving to the front of the mirrored line. `final.py` compared tag names only, so a tag sitting at the wrong position counted as correct and the retag never ran.
- **Builder fixes.**
  - `shaper2.line_visual` moves a trailing colour tag to the front of the line instead of losing it, and collapses runs of spaces.
  - `proportional.retag_proportional` never emits a tag with an empty span: an English tag that opens the line colours the whole line, any other tag takes the nearest word; an Arabic line with no words returns None instead of a broken span.
  - `final.py` compares tag positions, not just names, and accepts a retag only when the plain text is unchanged.
  - `final.py` now fails the build when the visible bundle loses more colour tags than the logical one.
  - `ci/arabic/verify.py` measures the shipped file and exits 1 on any lost tag.
- **Numbers, measured by `verify.py` on the file that ships**:

  | | 0.3 published | 0.4.1 |
  |---|---|---|
  | colour tags lost | 115 keys | **0** |
  | colour tags added | 0 | 0 |
  | raw tag-count differs | 115 | 3 |
  | placeholder multiset | 0 | 0 |
  | placeholder order not mirrored | 31 | 10 |
  | line count differs | 11 | 7 |
  | unshaped Arabic letter | 0 | 0 |
  | double space | 63 | 64 |

- **The 3 remaining raw count diffs** are `stat.chance`, `bullet.empboost`, `bullet.empslowdown`. English ends those values with a colour tag that colours nothing; reproducing it in the mirrored line would colour the whole line, so it is dropped on purpose.
- **Known gap, not claimed as fixed**: the tag sits at a different word offset than English in a few hundred keys (my proxies put it between 240 and 276; 0.3 is in the same band). No colour is lost, but word-level scope is not proven for every key. The keys I rewrote by hand were checked by rendering.
- **Files**: `ci/bundle_ar-0.4.1.logical.properties` sha256 `30ef7389e8250f038bc91b586a923054abc51fd273eae629ef04f80da2b42940`, `ci/bundle_ar-0.4.1.visual.properties` sha256 `7370ce40c7f8179d2da27ee15950ef1384503ee59aa794fb3f449cfaf2d6e520`. 3,496 keys, 3,492 with Arabic. 0.4 stays in the tree unchanged as history and must not be built.
- **Not done**: no APK built, signed, uploaded or published; no workflow touched.

## 2026-12-10 21:35 EET — Instinct: 0.4.2, placeholders were being reversed inside a run

- **The owner found this one by reading a render, not by trusting a number.** In `asset.image.toolarge` the shipped Arabic ended with `{2}x{3}` in the logical source but the visual bundle carried `{3}x{2}`, so an image-import dialog would have shown the maximum size with the two dimensions the wrong way round. The same reversal hit `wave.cap` (`{1}/{0}`, a wave counter reading 10/3), `server.version` (`{1} {0}`) and `schematic.info`. It was introduced by the 0.4 rebuild: the published 0.3 has zero keys with a swapped placeholder pair.
- **Cause.** The visual builder reverses spans so the line reads right to left. Two placeholders with only a tag or a `/` between them are not Arabic, so they were reversed as separate pieces and their order swapped. Mindustry has no bidi: runs swap places, but the order inside a run has to survive.
- **Fix, in the builder.** `arabic_shaper._visual_line` and `shaper2.line_visual` now group neighbouring pieces that carry no Arabic into one run and keep the order inside it. `{0}/{1}`, `{2}x{3}` and `{0} {1}` come out unchanged; only whole runs move.
- **`verify.py` was wrong too**, in the same direction: it compared the shipped placeholders to English by reversing the line, which blessed the swap. It now compares run by run and requires every run the shipped line keeps together to appear in the same relative order as English.
- **Numbers, measured by `verify.py` on the file that ships**:

  | | 0.3 published | 0.4 | 0.4.1 | 0.4.2 |
  |---|---|---|---|---|
  | colour tags lost | 115 | 130 | 0 | **0** |
  | placeholder order wrong | 0 | 18 | 18 | **1** |

- **The single remaining key** is `landing.import`. Read from the right it renders `أقصى إجمالي استيراد: {0} {1}/دقيقة`, which is correct; the checker flags it because `{0}` sits inside the Arabic stretch of the mirrored line. Left as a known false positive of the check, not fixed by changing the text.
- **Files**: `ci/bundle_ar-0.4.2.logical.properties` sha256 `30ef7389e8250f038bc91b586a923054abc51fd273eae629ef04f80da2b42940` (unchanged from 0.4.1: the logical was already right), `ci/bundle_ar-0.4.2.visual.properties` sha256 `ea94b7e041e14bed000d26ebc7f25e6596eb280cbe6d3aa587d273a5172e0bac`. 3,496 keys, 3,492 with Arabic.
- **0.4 and 0.4.1 must not be built.** 0.4.2 replaces both.
- **Not done**: no APK built, signed, uploaded or published; no workflow touched. No on-device screenshot exists for any bundle after 0.3.1.

## 2026-12-10 23:10 EET — Instinct: 0.4.3, long labels were wrapping into reverse

- **Found on a screen, not in the file.** In the About screen of the tour frames on `ci-screenshots` (`mindustry/b8d8017`), three rows put their clauses in the wrong order: Discord showed «Discord الرسمية لمايندستري» above «غرفة», Trello showed «الرسمية للميزات المخطط لها» above «لوحة Trello», itch.io showed «itch.io بتنزيلات الحاسوب» above «صفحة». The shorter rows (GitHub, Google Play, Wiki, Suggestions, Reddit) sat on one line and read correctly.
- **Cause, and it is not the translation.** The bundle stores each line mirrored, because the game draws left to right. A short label is drawn whole and the mirror puts the sentence's first word at the right edge, so reading right to left recovers it. A label wider than its row is wrapped by the game at the head of the mirrored string, which is the sentence's tail, so the tail lands on the top line and the clauses read backwards. Any Arabic line long enough to wrap does this. It is in 0.3 as published, not only in 0.4.x.
- **Fix is in the text, not the builder**: an explicit `\n` at a clause boundary in the logical source, in reading order, with each piece short enough not to wrap again. The shaper mirrors each piece separately, so every drawn line reads correctly and the top line stays the first clause.
- **Only three keys changed.** `diff` against the 0.4.2 visual is three lines; against the 0.4.2 logical, three lines.
  - `link.discord.description` = «غرفة مايندستري الرسمية» / «على Discord»
  - `link.trello.description` = «لوحة Trello الرسمية» / «للميزات المخطط لها»
  - `link.itch.io.description` = «صفحة itch.io» / «بتنزيلات الحاسوب»
- **Measured by `verify.py` on the shipped file**, 0.4.2 -> 0.4.3:

  | | 0.4.2 | 0.4.3 |
  |---|---|---|
  | colour tags lost | 0 | **0** |
  | colour tags added | 0 | **0** |
  | raw tag-count differs | 3 | **3** |
  | placeholder multiset | 0 | **0** |
  | placeholder order not mirrored | 0 | **0** |
  | tag word position off | 272 | 275 |
  | line count differs | 7 | 10 |
  | unshaped Arabic letter | 0 | **0** |
  | double space | 64 | 64 |

- The three new line-count diffs and the three extra word-position diffs are the same three keys.
- **Files**: `ci/bundle_ar-0.4.3.logical.properties` sha256 `c7094f75742cbab5a999e82fd1f0b1de9324880afa9339fd4887b93afd84e523`, `ci/bundle_ar-0.4.3.visual.properties` sha256 `6ae7e076b918450c852ac2c18088990834dde0660c3ed4ee6086b5e0de8b5f91`. 3,496 keys, 3,492 with Arabic.
- **0.4.3 is the bundle to build next.** 0.4.2 stays in the tree unchanged as history; the APK already built from `ea94b7e0` stands as the fix build and is not replaced retroactively.
- **Open, deliberately not swept**: the wrap problem is a class, not three keys. Every Arabic line wider than its widget reverses. A sweep of long lines needs a game frame proving each one wraps; without the frame it is a guess. Not done tonight.
- **Not done**: no APK built, signed, uploaded or published; no workflow touched. No on-device screenshot exists for any bundle after 0.3.1.

## 2026-12-11 07:15 EET — Instinct: starting the wrap sweep, with the calibration

- **What is being swept.** Any Arabic line wider than the widget that draws it gets wrapped by the game at the head of the mirrored string, so its clauses read backwards. The About rows were the first proven case, fixed in 0.4.3.
- **Reviewed on the shipped build.** Frames `mindustry/22f81e4` (the build whose APK carries bundle `6ae7e076`): menu, About, campaign start, planet pick, sector panel, maps list, map info dialog. No reversed line on any of them. The three split About rows read in order. Map names read correctly.
- **Size of the class, measured.** Using the game font at 30px, the About row's label fits a line 337.5 units wide (the line «منتدى مايندستري على Reddit» fits; «صفحة itch.io بتنزيلات الحاسوب» at 367.2 does not, and wrapped). Against that ruler, 853 of 3,496 keys carry at least one line wider than the About row: `block` 226, `unit` 56, `setting` 50, `laccess` 50, `sector` 48, `lenum` 40, `hint` 34, `lst` 33, `rules` 26, `item` 24, `lglobal` 23, `onset` 21.
- **That number is not a defect count.** A line only reverses if its own widget is narrower than the line. The About row is the narrowest label measured so far; block descriptions draw in a wide info panel and may never wrap. The list above is the pool to test, not a list of bugs.
- **Method for each line.** Measure the widget's text width in a frame, measure the line with the game font, and only if the line is wider does it go on the list. A line without a frame does not go on the list.
- **What blocks the rest of the sweep**: there are no frames of the settings list with descriptions visible, the rules dialog, a block info panel, or the tech tree from a build carrying `6ae7e076`. The settings frames that exist (6888ebc) show labels only, no description text, so that column cannot even be measured.
- **Unrelated finding in the 6888ebc set**: `fix-00f-settings-graphics.png` is byte-identical to `fix-00d-settings-game.png` (both sha256 `519ae18940ae...`), so the graphics tab was never actually captured. A frame identical to its predecessor is a failed step, not a pass.

## 2026-12-11 07:20 EET — Instinct: register fixed at the document, three settings lines brought in line, 0.4.4

- **The audit.** The shipped 0.4.3 had 54 `setting.*.description` strings, and 50 of them were Egyptian colloquial while `docs/TRANSLATION-REGISTER.md` said the `setting.` domain was simple MSA. Three were MSA (alwaysmusic, detach-camera, minmagnificationmultiplierpercent) and sat among the fifty, which the register itself calls worse than either register alone.
- **Owner's decision: the document was wrong, not the fifty.** Settings descriptions are read in a second and colloquial is clearer there; consistency matters more than which dialect is chosen. The document now says `setting.` and `rules.` are simple Egyptian colloquial, one sentence, direct verb. MSA stays for `laccess.`, `asset.`, technical error messages and long narrative text. A new section ٤ says the register must describe what actually ships.
- **The three MSA lines were rewritten into the same tone as the rest**, nothing else touched:
  - `setting.alwaysmusic.description` = «لما تتشغّل، الموسيقى بتشتغل على طول جوه اللعبة.» / «لما تتقفل، بتشتغل على فترات عشوائية.»
  - `setting.detach-camera.description` = «لما تتشغّل، الكاميرا بتتحرك لوحدها بعيد عن الوحدة.» / «بتتربط باختصار من الإعدادات.»
  - `setting.minmagnificationmultiplierpercent.description` = «القيم العالية ممكن تعمل مشاكل في الأداء.»
- **Files**: `ci/bundle_ar-0.4.4.logical.properties` sha256 `aedc5b4c90996c81e18d2cf3a2fd14fa6a5a7ece6379e3427a29b7290fde8b28`, `ci/bundle_ar-0.4.4.visual.properties` sha256 `f63c2241ae2fadd4cfa6ab7e2161aa863ff37a91af1e7c24fb567c50b966e7e5`. Diff against 0.4.3 is three lines in each file.
- **Measured by `verify.py` on the shipped file, 0.4.3 -> 0.4.4**: colour tags lost 0, added 0; raw tag-count differs 3; placeholder multiset 0; placeholder order 0; tag word position 275 (unchanged); line count differs 10 (unchanged); unshaped Arabic letter 0; double space 64. Nothing moved except the three lines.
- **0.4.4 is the bundle to build next.** 0.4.3 stays in the tree as the build that is currently published.
- **Not done**: no APK built, signed, uploaded or published; no workflow touched.

## 2026-12-11 11:05 EET — Instinct: one word for the feature, one register for the mod strings, 0.4.5

- **The problem.** The main-menu button said «المودات» while six other strings called the same feature «الإضافات», and the `mod.*` strings mixed registers: `mod.warning` and `mod.noerrorplay` colloquial, `mod.missing`, `mod.folder.missing`, `mod.scripts.disable` MSA. Owner's call: one term everywhere («الإضافات») and MSA across the mod strings, so a security warning does not slide into dialect.
- **What changed: 26 keys.** Every «مود»/«المودات» in the bundle became «الإضافة»/«الإضافات» with the grammar that goes with it (متصفح الإضافات، الإضافة المحددة، اسم الإضافة، تعطيل الإضافات عند انهيار البدء), and the two colloquial sentences were rewritten in MSA:
  - `mod.warning` = «الإضافات تقدر تشغّل كودًا من أي حد.» / «لا تنزّل إضافات من مصادر غير موثوقة؛ قد تسرق بيانات أو تضر جهازك.»
  - `mod.noerrorplay` = «لديك إضافات فيها أخطاء. عطّل الإضافات المتأثرة أو أصلح الأخطاء قبل اللعب.»
  - `mods.initfailed`, `mods.browser.noreleases` also rewritten in MSA, they were colloquial inside the same domain.
- **Register document updated**: `mod.warning` left the colloquial table and `mod.*` joined the MSA table with the single-term rule.
- **Files**: `ci/bundle_ar-0.4.5.logical.properties` sha256 `5029b696a8a73be154131409a9ee62a5d5ce08e599e02fb537bc58e241a6055f`, `ci/bundle_ar-0.4.5.visual.properties` sha256 `2f7572bb77be1d77580f589a313e4a0b63cdea4560ab5e3e972b120c563415c0`. Diff against 0.4.4 is 26 lines in each file.
- **Measured by `verify.py` on the shipped file, 0.4.4 -> 0.4.5**: colour tags lost 0, added 0; raw tag-count differs 3; placeholder multiset 0; placeholder order 0; tag word position 275 (unchanged); line count differs 10 (unchanged); unshaped Arabic letter 0; double space 64. Nothing moved except the 26 lines.
- **0.4.5 is the bundle to build next**, together with the signing and naming fixes the factory owes: one fixed key, versionName 0.4.3-style matching the release, versionCode matching, and the file named like the release.
- **Not done**: no APK built, signed, uploaded or published; no workflow touched.

## 2026-12-11 17:05 EET — Instinct: one release key, generated once, with a gate

- **Owner's order**: one fixed release keystore, kept in the vault, read by the build, its SHA-256 recorded in a file that every release is checked against, and a one-time uninstall notice on the first release with it.
- **The old key was gone.** The vault slot for the Mindustry signing keystore was an empty directory. The two published APKs were signed by two different certificates: `0.3.1` by `CN=ARABIFY release` (`BD:D1:54:...:0A:65`, RSA 3072) and `0.4.3` by `CN=Mindustry AR Build` (`91:0F:D0:...:EC:B4`, RSA 2048). Neither key is recoverable from the repo.
- **Generated once**: `mindustry-release.jks`, alias `mindustry`, RSA 4096, valid to 2054-04-28, certificate SHA-256 `76:2E:D2:56:EF:5A:37:30:F3:92:B8:97:23:4E:68:00:DD:C8:56:50:E0:97:23:18:F5:46:B7:7D:0C:57:AA:1A`. Stored at `~/.vault/arabify-hand-build-keystore-mindustry-signing-580e8f/` with its password in a 0600 file beside it. Not in the repo, not in any log, not in any message.
- **The gate**: `ci/expected-signer-sha256.txt` holds the fingerprint, and `ci/check-signing-key.sh <apk>` compares it with the certificate inside the APK, exiting 1 on a mismatch. Both paths were run: the 0.4.3 APK is rejected against the new key (exit 1, prints both fingerprints) and accepted when the expected file is pointed at its own signer (exit 0).
- **Still the factory's step**: the Mindustry workflows in this repo do not sign anything (`release-apk.yml` signs the Arabify app, not this), so wiring the keystore and the gate into the Mindustry build is theirs. I cannot push workflow files.
- **Not done**: no APK built, signed, uploaded or published by me.

## 2026-12-11 17:19 EET — Instinct: 0.4.5 built, signed with the fixed key, published

- **Owner's order changed the lane**: no workflow, build and sign locally. So the APK was made here for the first time: stock Mindustry 160.7 f-droid from `/tmp/pub031/m031.apk`, `assets/bundles/bundle_ar.properties` replaced with `ci/bundle_ar-0.4.5.visual.properties`, `zipalign -p 4`, then `apksigner sign` with `mindustry-release.jks` (alias `mindustry`).
- **Release**: `mindustry-ar-0.4.5`, asset `mindustry-ar-0.4.5.apk`, 74,885,382 B, sha256 `44410557c62fdb706692712d1c8a2a5a686427ab8a9d779c9fdef183f93043db`. https://github.com/omegalampo7-ops/Arabicization-Games/releases/tag/mindustry-ar-0.4.5
- **Verified end to end on the published file**, not on the local one: downloaded the asset back, sha256 matches the built file, `ci/check-signing-key.sh` prints `signer ok: 76:2E:D2:56:...:57:AA:1A` and exits 0, and the bundle inside the downloaded APK is `2f7572bb...` (0.4.5).
- **Signer**: `CN=Lampo Build`, RSA 4096, the fixed key from `docs/RELEASE-KEY.md`. The release notes carry the one-time uninstall warning because every earlier build used a different key.
- **Not done**: no device or emulator run of this build. Settings, tech tree and in-game HUD frames do not exist for it.

## 2026-12-11 19:10 EET — Instinct: the "double space 64" number was my own checker lying

- **What was wrong.** `verify.py` replaced every `\n` with a space before looking for a double space, so every blank line between paragraphs (`\n\n`) became a false hit. That is where the 64 came from, and it has been in every measurement table I sent since 0.3.
- **The truth.** Checked line by line: 0 keys in 0.4.5 have two spaces inside a line, and 0 in 0.3 as well. 64 keys contain a blank line between paragraphs, which is normal and wanted.
- **Fixed in the checker**, not in the text: `verify.py` now splits each value on `\n` and looks for a double space inside a line only. Re-run: `double space : 0 []` for both 0.4.5 and 0.3.
- **No bundle changed.** 0.4.5 stays `2f7572bb...`; the published APK and its hashes are unaffected. Only the report of this metric changes.

## 2026-12-11 20:12 EET — Instinct: the tag sweep closed with nothing to fix, the dead secrets removed

- **The tag-position item is closed, and it was never a defect.** Measured with `ci/arabic/verify.py` on `ci/bundle_ar-0.4.5.visual.properties` against `bundle.properties` from the stored stock APK: **275** keys where a tag's word position differs (the earlier figure of 272 was my own estimate and was wrong). Two different stock baselines both give 275.
- **Breakdown**: 78 keys have the tag names in a different order, 33 shift by one word or less, 164 shift by more than one word. Colour tags lost: **0**. Colour tags added: **0**. Every one of the 275 is the line being mirrored: a tag travels with the word it sits on, so reversing the line reverses the tag order too.
- **The only 3 keys whose tag multiset differs** are `stat.chance` (the English ends with an empty `[white]` that colours nothing; the Arabic drops it), `bullet.empboost` and `bullet.empslowdown` (identical tags, order swapped by the mirroring, effective colouring identical). None is a defect. Nothing was edited; all 3,496 keys are unchanged and no bundle was rebuilt.
- **Full report**: 275 rows with the English line, the Arabic line and the tag positions on both sides, produced by a script and kept outside the repo. Arabic lines in the visual bundle are stored as presentation forms, so they read reversed in a text editor; that is the storage format.
- **Removed**: the repository secrets `HAND_KEYSTORE_B64` and `HAND_KEYSTORE_PASS`, on the owner's order. They were not mine and did not hold the release key: the keystore inside was `CN=Arabify Hand Build`, `06cc65bb...`, not the fixed key `76:2E...`. Actions secrets went from 2 to 0, both deletes returning 204. The real key stays in the vault and in `docs/RELEASE-KEY.md`.
- **Still open, and not mine to close**: nobody has run 0.4.5 on a device or emulator. The factory is doing it; the wrap sweep and any real screenshot set wait on those frames.
- **Minecraft pack page (itch)**: the description was saved with the untested-in-game line in Arabic and English, and a guarantee sentence that promised a year of free fixes was removed before saving. The paragraph carrying the blog link does not render on the public page although it is in the edit form; that is a known, deferred item.

## 2026-12-12 05:20 EET — Instinct: 0.4.6 was not my bundle, two guards added, 0.4.7 shipped as files

- **The contradiction was two different files.** The factory measured 25 wrong meanings and 26 broken sentences in 100 keys of `mindustry-ar-0.4.6`. That build does not carry my bundle: extracting `assets/bundles/bundle_ar.properties` from the published 0.4.6 APK gives sha256 `2c761950617f128aed657f5b0ed288939e87fb3efd8cf88fbe0a0deb0df46f57`, while my shipped 0.4.5 file is `2f7572bb...`. Both numbers are right; they describe different files. 0.4.6 was built from engine output, not from the reviewed bundle.
- **Same key count, different text.** Both files hold 3,496 keys. My first report of "148 extra keys" was wrong: I counted lines as keys. The 0.4.6 file has 3,645 lines = 3,429 keys written as `key = value`, 67 written as `key=value`, 135 blank lines, 9 comment lines and 5 orphan lines.
- **The orphan lines are a broken-sentence generator.** Two keys, `campaign.rework.serpulo` and `save.assets.missing.info`, have multi-line values that were written with real newlines instead of `\n`. The key is cut at the first line and the rest becomes junk the game reads as keys. My bundle has both on one line.
- **`ci/arabic/check_bundle_format.py`** (commit `9d06bbd`) fails any bundle that is not one strict shape: every key `key = value` with single spaces, no duplicate keys, no blank or comment lines. My 0.4.5 and 0.4.7 files pass 3,496/3,496; the 0.4.6 file fails with 67 separators and 5 orphans.
- **`ci/arabic/check_terms.py`** (commit `746f50a`) reads words, which the shape guards cannot. A table pairs an English trigger with the Arabic the engine must not produce (Steam -> بخار, ticks -> قراد, sprite -> عفريت, whitelist -> مبتهج, respawn -> رجب, railgun -> سكاكر, blurriness -> حبل, mine speed -> ألغام). It matches the shipped presentation forms too. Measured: 0 hits on 0.4.5, 0 on 0.4.7, 18 on the 0.4.6 file. It first raised two false hits on a steam generator, which is real steam; the rule now needs capital `Steam` and skips steam generators. A checker that cries wolf is worse than none.
- **0.4.7** (commit `edcccfc`): five text fixes over 0.4.5, nothing else touched. `ci/bundle_ar-0.4.7.visual.properties`, 3,496 keys, sha256 `eb21c37cf999e0984d0f2153e864e1f712ec6724361705df30683882ab5393ac`; logical `965d7f6f...`. Guards unchanged from 0.4.5: colour tags lost 0, added 0, placeholders 0, unshaped 0, double space 0.
- **One reported defect withdrawn.** `lst.getlink` shows a period before the digit in the logical file only; the shipped line renders as "…بيبدأ من 0." because the game draws it right to left, the same shape as `laccess.minex`, which is correct. Nothing was changed. A reader that reverses text can manufacture defects.
- **Engine work started**: `GameGlossary` gained the game-sense terms measured on the 0.4.6 build, and `TranslationReview` gained `lost_keep_english` so a translated-away platform name is flagged instead of passing. Committed `0f1b973`, **not compiled** - there is no Gradle in this environment.
- **Not done**: no APK built or published for 0.4.7; the bundle files were sent to the owner to hand to the factory. No device or emulator run of any build.

## 0.5.0 — the two defects the emulator run found (2026-12-12 20:30)

The bundle text did not change. `ci/bundle_ar-0.4.9.visual.properties` is still the shipped text,
sha256 `ad24470ff0e9146a93b89ae7b6218e4092a30cc58dc9acf05ee7f96143bbaefa`, and it is the file
inside 0.5.0 as both `bundle_ar.properties` and `bundle_العربية.properties`.

**1. Tofu boxes on the campaign screen.** Measured: the shipped `assets/fonts/font.woff` is
Noto Naskh Arabic (static instance, wght 400) with 1551 codepoints and **zero** icon glyphs.
A scan of every value in the 0.4.9 bundle against that cmap found exactly one missing character:
U+26A0 WARNING SIGN, in `campaign.rework.serpulo`, `save.export.needsload`,
`save.assets.missing.info`, `asset.image.packfailed`. Stock Mindustry's font carried the icon
glyphs; ours does not, so any icon character inside a text string renders as a box. The game
loads the default font with `incremental = true`, so a glyph added to the cmap is generated on
demand. `ci/fonts/font-arabic-icons.woff` is the same font with all 138 glyphs of the game's own
`icon.ttf` (137 PUA + U+26A0) copied in; it was instanced to a static font because the variable
original cannot be saved with a correct `gvar` glyph count once glyphs are appended.
Proof: `fontcheck.png` — the old font draws ⚠ and U+E879 as empty boxes, the merged font draws a
warning triangle and two arrow icons, and the Arabic line is unchanged.

**2. The language list showed `ar`.** `LanguageDialog.getDisplayName` returns
`displayNames.get(locale.toString(), locale.toString())` and `displayNames` is a hardcoded table
in the game code with 36 entries and no Arabic one. It cannot be reached from assets, and we do
not compile the game. The only asset-level lever is the locale code itself, because that is what
the fallback prints: `assets/locales` now also carries the line `العربية`, and the bundle ships
under that name as well. The `ar` line and `bundle_ar.properties` are kept so that a device which
already saved `locale=ar` still loads Arabic. If Android refuses to open an asset whose name is
not ASCII, the Arabic-named bundle will not load and that entry falls back to English — the `ar`
entry is the fallback for that, and it is the entry to check first in the next emulator run.

`ci/apply-font-and-locales.py BASE.apk BUNDLE OUT.apk` applies both. The signed build made from
it: `mindustry-ar-0.5.0.apk`, 74,905,955 bytes, sha256
`444823ff5bc2ce813a5eb34b376b14b76c5fcf8c924611240f121c8eb5556dc8`, signer
`76:2E:D2:56:EF:5A:37:30:F3:92:B8:97:23:4E:68:00:DD:C8:56:50:E0:97:23:18:F5:46:B7:7D:0C:57:AA:1A`.

### 0.5.0 as shipped: font only

The locale-name idea was dropped on the owner's decision: one entry, one name, no trick. The shipped
0.5.0 carries the merged font and the 0.4.9 bundle, and the language list still shows `ar`, which the
release notes say out loud. A source build of Mindustry (which is where the `ar -> العربية` line
belongs, in `LanguageDialog.displayNames`) was attempted and stopped: with AGP 8.2.2 and Gradle 8.7
everything compiles and `minifyReleaseWithR8` fails because
`build/intermediates/merged_java_res/release/base.jar` is never written (same with compileSdk 35);
with AGP 8.13.0 the build stops earlier, because module `:core` is a plain JVM module and has no
variant matching the Android attributes AGP 8.13 asks for. Neither is a code change in our work.

Signed 0.5.0: 74,836,230 bytes, sha256
`875f583071bc218fb91e4bc073b67c1d65502352bebd56210345956ea34360e8`, draft release
`mindustry-ar-0.5.0` (release id 479739140), asset `mindustry-ar-0.5.0.apk`.

### 0.6.0 text stage: twelve lines

Twelve keys changed in `ci/bundle_ar-0.4.9.logical.properties`, and the presentation-form bundle
regenerated for exactly those keys. No other line moved: 3484 of 3496 keys are byte-identical to
0.4.9. The visual file is a transform of the logical one; the transform reproduces 3462 of 3496
lines exactly, and the 34 that differ are pre-existing retags, none of them touched here.

Threat family (lines 904-907): the adjectives were feminine while `sectors.threat` is «التهديد»,
a masculine noun, so the sector screen read «منخفضة التهديد:». `threat.low/medium/high/extreme` are
now منخفض / متوسط / عالٍ / أقصى. The same four words appear in six other places where the feminine
is correct («جبال عالية», «أراضي منخفضة», «القيم العالية», «سعة عالية», «سرعة قصوى», «وحدات أرضية
متوسطة»); a find-and-replace would have broken all six, so the fix is line by line.

`hint.presetDifficulty`: «مستوى تهديد عالي من العدو» -> «مستوى تهديد عدو عالٍ».

UI labels, each read against its English source: `unabletoclog` (Unable to clog, printed as an
item-capacity stat) «تعذر الانسداد» -> «المواد بتعدي من غير ما تتكدس»; `selectslot` «اختر حفظا.» ->
«اختر لعبة محفوظة»; `modded` «من إضافة» -> «بإضافة»; `ping` «البينج» -> «زمن الاستجابة»; `loadout`
«التجهيزة» -> «العتاد», with `configure` «ضبط التجهيزة» -> «ضبط العتاد» so the pair stays one term.

Spelling: `rules.coreunloaders.info` said «سيربيلو» while five other keys say «سيربول». Unified on
«سيربول», which is what the shipped campaign tab already shows.

Checks after the edit: placeholder check CLEAN on both logical and visual (3496 keys, 0 missing, 0
extra); bundle format 3496 spaced keys, 0 blank, 0 comment; register check 0 markers in either
direction; `verify.py` on the shipped visual against English is identical to the pre-edit run (0
colour tags lost, 0 placeholder differences, 0 unshaped letters, 0 double spaces, and the same
pre-existing 276 tag-position and 10 line-count notes). `review_batches` holds 59 batches over 3496
keys with 0 reviewed, so its verify step reports INCOMPLETE, which is the true state.

Nothing is released. 0.6.0 waits for the wider review; 0.5.0 stays as it is.

### 0.6.0 builder fix: backslash escapes survive the reversal

The presentation-form bundle reverses each Arabic run, and a backslash escape is not part of an
alphanumeric span, so `\u26A0` came out as `u26A0\` and `\u00B2` as `u00B2\`. Four lines shipped
that way in 0.5.0: `mods.initfailed`, `mod.warning`, `objective.nuclearlaunch` and
`unit.blockssquared`, where the player saw `u26A0\` instead of ⚠ and `u00B2\` instead of ².

`ci/arabic/arabic_shaper.py` now protects `\uXXXX` (and `\\`) with a private-use sentinel before
`reorder()` and restores it afterwards, so the escape survives as one unit and only its position in
the line changes. Eight lines in the logical source carried the old hand-written workaround (the
backslash typed on the wrong side of the code); all eight are back to a normal `\uXXXX`.

Also in this stage: `campaign.rework.serpulo`, `item.copper.details` and `block.cultivator.details`
said «سيربولو», a third spelling of Serpulo next to «سيربول» (6 keys) and «سيربيلو» (1 key, fixed in
the previous stage). All three now say «سيربول».

Proof on the file that ships: zero broken escapes, eleven lines carrying a valid `\uXXXX`, and the
four lines decode to ⚠ / ⚠ / ⚠ / ² under a properties-style decode. `verify.py` against English is
identical to the pre-change run in every metric.

Eleven keys changed in this stage, twenty-three in 0.6.0 so far.

### Review sample: six batches, 316 keys

Six random batches of the 59 were read against the five criteria (meaning, placeholders and tags,
terminology, register, length). 316 keys, 5 player-visible defects (1.6%), 2 source-only:

1. `campaign.rework.serpulo` — «سيربولو», third spelling (fixed).
2. `ping.text` — Ping: rendered «تأشير:», which is "aiming", not a map ping (open).
3. `setting.chatopacity.description` — name says «الدردشة», description says «الشات» (open).
4. `block.shielded-wall.name` — Shielded Wall rendered «جدار مدرع», and «مصفح» is already armored (open).
5. `server.delete` — «أتريد حذف الخادم؟» is MSA where the other confirmations are colloquial (open).
6. `server.outdated`, `server.outdated.client` — the reversed escape, source only (fixed).

Batches 4, 6, 25, 33, 36 and 59 are closed with these notes. Nothing was fixed inside the sample.

### 0.6.0 register measurement and three more lines

Three keys from the review sample: `ping.text` «تأشير:» -> «علامة:» (a map ping is not an aim),
`setting.chatopacity.description` «الشات» -> «الدردشة» so it matches its own name, and
`block.shielded-wall.name` «جدار مدرع» -> «جدار محمي», leaving «مصفح» for armored.

Register measured over the 3496 keys with word-boundary markers, because the first pass counted
substrings and «إليه» matched «ليه»: 279 keys (8.0%) carry an Egyptian marker, 34 (1.0%) carry an MSA
marker, and 91% carry neither. The Egyptian ones sit inside the domains `docs/TRANSLATION-REGISTER.md`
assigns to colloquial (344 keys), with zero MSA-marker keys inside those domains. Only `locales.info`
mixes both registers in one sentence.

So the file is not split down the middle: colloquial is a small deliberate minority, and `server.delete`
is the outlier because it is a confirmation by meaning whose key does not end in `.confirm`. Either the
rule in the register document grows a line for confirmation keys that are not named `*.confirm`, or that
one key stays MSA. Nothing was changed there.

Twenty-six keys in 0.6.0 so far.

### 0.6.0 register rule and the last line

`docs/TRANSLATION-REGISTER.md` grew one row: a confirmation whose key is not named `*.confirm` takes
the confirmation register anyway, and `server.delete` follows it: «أتريد حذف الخادم؟» -> «متأكد إنك عايز
تحذف الخادم؟». The 279 colloquial keys were not touched, because rewriting them to fix one outlier buys
nothing. The document also records the open question the owner still has to answer: does he want the
whole interface in MSA?

Twenty-seven keys in 0.6.0. Six of 59 review batches closed. Nothing released.

Note for the next stage: the bundle says «الخادم» 15 times and «السيرفر» 11 times for the same thing.
That is a term split across 24 keys, larger than this stage, and it was left alone.

### 0.6.0 one word for server

The bundle called the same thing «الخادم» 15 times and «سيرفر» 15 times. All fifteen «سيرفر» lines now
say «الخادم», rewritten one by one rather than replaced: the masculine pronouns stay («الخادم ده»),
the idafa stays («نسخة الخادم»), and the plurals become «خوادم» / «الخوادم» («خوادم المجتمع», «اتصل
بخوادم بتثق فيها بس», «مفيش خوادم مايندستري تانية»). Zero «سيرفر» left in the bundle.

`ci/arabic/terms.tsv` now carries `server -> الخادم|خادم|الخوادم|خوادم`, marked approved, so the
glossary check enforces it from here: it reports zero hits for server across the 1481 keys it reads.

Forty-three keys in 0.6.0. Stage closed on the owner's instruction; anything else found goes on a
separate list and is not fixed here.

### Two screenshots, both closed with no change

**Objective counter (`objective.item`).** `MapObjectives.java:377` fills it with the team's current
amount, the target, the item icon and the item name. The shipped line carries the placeholders in the
same order as English, and the screenshot reads «٠/١٠», not «١٠/٠». Nothing to fix. Five other keys
share the `{0}/{1}` shape (`objective.coreitem`, `wave.cap`, `bar.powerbuffer`, `bar.powerstored`,
`bar.powerlines`) and none of them need touching either.

**Mobile hint (`gz.mine.mobile`).** Measured with the shipped font (font.woff from the APK, converted
and measured with PIL at 18px): the Arabic is 475px against 574px for the English, 17% narrower. So
length is not the cause. The cut is on the right edge, which means the text box is left-aligned and the
Arabic run extends past the screen. That is a widget alignment matter inside the engine, not a text
matter, and it is not worth a change in a published game. Recorded as a known issue: one word clipped
in one hint, the sentence still readable.

Nothing in the bundle changed for either. Forty-three keys in 0.6.0.
