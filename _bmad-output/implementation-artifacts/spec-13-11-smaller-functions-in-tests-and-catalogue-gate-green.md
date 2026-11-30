---
title: 'Story 13.11 — Smaller functions in the app''s tests and the catalogue; the gate green [lint]'
type: 'refactor'
created: '2026-11-30'
status: 'done'
baseline_revision: '99faa4c5650a6e547b23df5504bcbfd61d7fc442'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-13-context.md'
  - '{project-root}/_bmad-output/project-context.md'
warnings: ['oversized']
deferred:
  - summary: >-
      The process-spawn guard's scanner throws a RangeError on an unclosed, non-raw string literal whose last
      character is a backslash.
    evidence: |-
      `_stringLiteral` steps `j += 2` past `source.length`, and `_blank` then reads `source[source.length]`. The same
      code stood inline in `_blankCommentsAndStrings` at `99faa4c5`; 13.11 moved it verbatim (no behaviour change
      allowed). It needs a Dart source file ending inside an unclosed string, which the analyzer refuses first.
      Follow-up: clamp `end` with `math.min(j, source.length)`.
    location: >-
      app/test/process_spawn_guard_test.dart (_stringLiteral)
    severity: low
    resolved: >-
      2026-11-30 — fixed (spec-13-11-closing-string-literal-end-clamp, commit 334923ec): `_stringLiteral` clamps
      `end` to `source.length`; a test covers `"a\` and `"""a\`.
---

<intent-contract>

## Intent

**Problem:** At `99faa4c5` the seven packages' analyze steps report 66 findings: 48 in `app` — all size-rule findings (`avoid_long_functions` max 50 lines, `avoid_high_cognitive_complexity` max 15, `avoid_high_cyclomatic_complexity` max 20) on 35 functions in `app/test` (17) and `app/widgetbook` (18) — and 18 in `zanshin_ui` on its 13 token-table functions (deferred item I1). `zanshin_core`, `zanshin_settings`, `zanshin_shell`, `zanshin_shell_platform_interface` and `zanshin_shell_macos` have none. `app/integration_test` has none.

**Approach:** Shrink each of the 35 functions under all three limits, as the epic's house rule says: in a widget extract private widgets, not methods; elsewhere (test rigs, test helpers, layout generators, fakes) extract private functions or methods named for what they do. Item I1 is deferred untouched: Ralph has not decided, so its 18 `zanshin_ui` findings stay, with no ignore added.

## Boundaries & Constraints

**Always:**
- No change of behaviour: every test asserts the same things, in the same order, with the same setup; the `app` test count stays at the baseline 2971. Every catalogue use case renders the same pixels and behaves the same (keys, labels, semantics, interactions, demo data). Helpers that produce data (`syntheticLayout`, `handLayout`, `hugeStackLayout`, `paintedWordMarks`, `oracleCuts`, `_violations`, `layerViolations`, `_blankCommentsAndStrings`, `demoProjectsSettings`, `_diffOf`, `_cases`, `matrixFor`, the fake `push`, …) return equal values for every input — in particular `syntheticLayout` draws its random numbers in the same order, so its output is bit-identical.
- Public and test-visible signatures stay: every public top-level function, class, field and method keeps its name and parameters (rig methods such as `setUp`/`pump` keep theirs).
- A closure or local function counts toward the function around it, so an extracted piece is a private top-level function, a private (static) method, a private class or a private widget — never a nested closure. A local function that captures mutable locals (e.g. `place` in `syntheticLayout`) becomes a private class or record holding that state, or its state is passed explicitly.
- In widget code (catalogue `build`s and use-case builders): extracted pieces are private `StatelessWidget`s (`prefer_single_widget_per_file`); a helper that returns a widget is a widget (`avoid_returning_widgets` applies in `app/widgetbook`, not in `app/test`). Never move a `State`'s controllers, focus nodes, tickers or listeners into a new `State`.
- Place new members where `member_ordering` wants them; function types follow project-context.md's typedef convention. New `///` doc comments on new private helpers; no story or epic references in written or rewritten lines. Swappable same-typed parameters on a new helper are named. `dart format` the touched files.
- The change adds no finding of any rule anywhere (every analyze step counts them all).

**Never:** Add an `// ignore:`, `ignore_for_file`, `exclude` or `ignored-names` entry. Touch `app/lib`, a package under `packages/`, a file outside the 25 named in the Code Map, or a function without a finding (beyond what an extraction from a reported function needs). Change, add or delete a test case, an `expect`, a golden or demo data. Lower a finding by deleting a check, an assert or a branch. Touch the 13 token-table functions of I1.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Synthetic layout | `syntheticLayout(n, free:, seed:, lanes:, longGapEvery:)` for n = 0, 1, 1000, 10000; free on/off; `longGapEvery` 0/100 | every field of the returned `RecordedGraphLayout` equal to the baseline's | `longGapEvery % 25 != 0` still asserts |
| Test helpers | the suite's own inputs | same results; same failures on a broken invariant (same messages) | unchanged |

</intent-contract>

## Code Map

Findings list: `cargo make --allow-private test-dart-analyze` (prints `file:line:col - '<name>' has … - <rule>`, then `dart analyze: N findings.`). Baseline copy: `/private/tmp/claude-502/-Users-ralph-bergmann-development-projects-privat-Zanshin/067e42ba-d84c-401d-8ad6-4644336869bc/scratchpad/s1311/app-base.txt`. Rule definitions: `../lints/README.md`. Paths are under `app/`; `L` = line at `99faa4c5`; parentheses = lines / cognitive / cyclomatic where over. Each file is its own library, so each can be done alone. Specs 13.9 and 13.10 (`spec-13-9-smaller-functions-in-the-graph-part-2.md`, `spec-13-10-smaller-functions-in-the-other-app-features.md`) show the shapes that passed review.

**Group A — the catalogue (18 functions, 9 files, 25 findings).**
- `widgetbook/graph/synthetic_layout.dart` `syntheticLayout` L26 (178/107/58) — three phases: grow the topology row by row (branch / merge / trunk commit per slot, then update heads), assign `y` and skipped days, emit nodes, edges, buckets and cuts. One shape: a private generator class holding the arrays, `rng`, `head`, `active`, `made`, with one method per phase and per slot kind; the random draws keep their order and count. The existing `// ignore: extra_lints/prefer_moving_to_variable` lines move with their statements (13.3's accepted reason).
- `widgetbook/demo_projects_window.dart` `demoProjectsSettings` L24 (80) — data builder; split into private builders per part.
- `widgetbook/folders/controls.dart`: `build` L134 (75/16), `_textFieldMatrix` L905 (53), `_splitButtonMatrix` L1268 (54).
- `widgetbook/folders/graph.dart`: `follow` L996 (–/16), `_diffOf` L1335 (84), `_cases` L1778 (110, local `c(...)` closure counts — make it a private function), `matrixFor` L1973 (–/19), `_toastSample` L2068 (69), `build` L2843 (61), `build` L3053 (63).
- `widgetbook/folders/icons.dart` `build` L28 (52); `widgetbook/folders/materials.dart` `build` L83 (59), `build` L213 (52).
- `widgetbook/folders/projects.dart` `_holdDrag` L128 (57); `widgetbook/folders/sync.dart` fake `push` L328 (105/22, override: keep the signature, move the canned results and branches into private methods); `widgetbook/folders/windows.dart` `build` L351 (88).

**Group B — the graph tests (10 functions, 9 files, 14 findings).** Under `test/features/graph/`:
- `backend_graph_layout_test.dart` `_expectMirrors` L261 (69/29); `graph_edge_painter_test.dart` `oracleCuts` L45 (–/28); `graph_gaps_test.dart` `_violations` L809 (90/89/36 — one private check per invariant, results appended in the old order with the old messages).
- `graph_harness.dart`: `hugeStackLayout` L37 (–/24), `handLayout` L81 (74/25/21).
- `graph_inspector_test.dart` `diff` L309 (–/17); `graph_minimap_test.dart` `_history` L755 (–/16); `graph_search_field_test.dart` `_layout` L1269 (–/22); `inspector_diff_view_test.dart` `_line` L3067 (–/20); `revset_configs/revset_configs_window_test.dart` rig `setUp` L90 (52).

**Group C — the other tests (7 functions, 7 files, 9 findings).**
- `test/app/app_window_coordinator_test.dart` rig `setUp` L89 (58); `test/app/menu/app_menu_model_test.dart` rig `setUp` L1205 (54).
- `test/architecture/layers_test.dart` `layerViolations` L92 (–/35); `test/features/sync/push_sheet_model_test.dart` `_plans` L733 (58/21).
- `test/helpers/settings_rig.dart` `pump` L94 (51); `test/helpers/word_marks.dart` `paintedWordMarks` L14 (60/34); `test/process_spawn_guard_test.dart` `_blankCommentsAndStrings` L172 (52/54/25 — a scanner; split per token kind: line comment, block comment, string literal, interpolation).

**Left as they are (I1, deferred):** `packages/zanshin_ui/lib/src/design/{zs_colors,zs_metrics,graph_theme}.dart` — 18 findings on 13 token-table functions.

**Behaviour oracles.**
- Tests: the whole app suite, 2971 at baseline (`/private/tmp/claude-502/-Users-ralph-bergmann-development-projects-privat-Zanshin/067e42ba-d84c-401d-8ad6-4644336869bc/scratchpad/s1311/test-base.txt`).
- Pixel oracle (scratchpad, not committed): `/private/tmp/claude-502/-Users-ralph-bergmann-development-projects-privat-Zanshin/067e42ba-d84c-401d-8ad6-4644336869bc/scratchpad/s137/zz_identity_oracle_test.dart` renders every catalogue use case in paper, night and all-flags and compares with `s137/goldens/` (471 cases, green at 13.10's end). To run: copy it to `app/test/widgetbook/`, run `cargo make --allow-private test-flutter test/widgetbook/zz_identity_oracle_test.dart` from the repo root, then delete the copy (never commit it; never pass `--update-goldens`).
- Synthetic-layout oracle (scratchpad, not committed): before any edit, write a test in the scratchpad that serializes every field of `syntheticLayout` for the I/O matrix's inputs to a file; record its output at baseline, run it again after the change and compare byte for byte; the same test also expects `syntheticLayout(10, free: true, longGapEvery: 10)` to throw an `AssertionError`. Same copy-run-delete procedure (copy into `app/test/widgetbook/`, never commit).

## Tasks & Acceptance

**Execution:**
- Group A files -- shrink the 18 functions (private generator class for `syntheticLayout`; private widgets for the `build`s and matrices; private builders for the data functions; private methods for the fake `push`) -- 25 findings.
- Group B files -- shrink the 10 functions (one private check per invariant; private part functions; private rig steps for `setUp`) -- 14 findings.
- Group C files -- shrink the 7 functions (private rig steps; scanner split per token kind; private part functions) -- 9 findings.
- `dart format` the touched files.

**Acceptance Criteria:**
- Given `app` after the change, when `cargo make --allow-private test-dart-analyze` runs, then it reports `dart analyze: 0 findings.` and passes.
- Given each of `core`, `settings`, `shell`, `shell-pi`, `shell-macos`, when `cargo make --allow-private test-<pkg>-analyze` runs, then it reports 0 findings; given `ui`, it reports exactly the 18 token-table findings of I1 and no other.
- Given the app, when `cargo make --allow-private test-flutter` runs, then all tests pass and the count is 2971.
- Given the pixel oracle and the synthetic-layout oracle, when they run against the changed tree, then all 471 catalogue cases match and every synthetic layout is identical to its baseline.
- Given the running catalogue, when Marionette opens every catalogue folder (`zanshinCatalogue.open`), then each opens, and the demos touched here (controls, graph cards and toasts, icons, materials, projects drag, sync push, windows) look and behave as before.
- Given the diff, when read, then it touches only the 25 files named in the Code Map (plus the spec and sprint status), adds no `// ignore`, `ignore_for_file`, `exclude` or `ignored-names`, changes no test case or `expect`, and keeps every public signature.
- Given `dart format --set-exit-if-changed app/test app/widgetbook`, then nothing changes.

## Spec Change Log

## Review Triage Log

### 2026-11-30 — Review pass
- verdicts: 21 findings — high 0, medium 0, low 14, false 7, maybe-false 0
- findings:
  - `[low]` `[reject]` (blind) `_HandArgs` repeats `handLayout`'s 22 parameters and adds `!` on record fields — the compiler keeps the three lists in step (a missing field fails the record literal or the forwarding call), the `!` follow a null check, and keeping the body in `handLayout` cannot fit 50 lines (24-line signature plus a 37-line constructor call).
  - `[false]` `[reject]` (blind) `_SyntheticLayout.layout()` breaks when called twice — the class is private and its only caller, `syntheticLayout`, calls it once on a new instance.
  - `[low]` `[reject]` (blind) `_SyntheticTopology` exposes mutable fields and `rowCount` means both count and current row — a private class in a one-function file; its doc states both meanings; no caller can misuse it outside the file.
  - `[low]` `[reject]` (blind) no committed fingerprint test guards the seeded generator — new tests are a non-goal; the scratch synthetic-layout oracle proved the output byte-identical before and after the patch round.
  - `[low]` `[patch]` (blind) the local `row` in `layout()` / `_emitBuckets` holds the row count, and `_skippedDays`' doc names an `r` — renamed `rowCount`; doc now "up to and including each row".
  - `[low]` `[defer]` (blind) `_stringLiteral` can return an end past the source and `_blank` then throws `RangeError` — real, pre-existing (same code inline at `99faa4c5`); frontmatter `deferred`, mirrored. The `_blank` return-value part: rejected, the returned index is what the caller assigns to `i`.
  - `[false]` `[reject]` (blind) `_TextFieldStateCell.build` calls `cell.own(...)` on every build — the builder closure it replaced ran in the same build of `_MatrixCell` and called `own` the same number of times (verification-gap layer confirmed); no new behaviour.
  - `[low]` `[reject]` (blind) the faint text style is built twice in the two matrix cells — negligible; sharing it needs a new parameter on both widgets.
  - `[low]` `[reject]` (blind) `_cases` / `demoProjectsSettings` split data lists at arbitrary points and declare `imm` twice — each part is documented; a duplicated local const has no harm; exempting data literals is a rule change outside this story.
  - `[false]` `[reject]` (blind) `_MinimapDemoModel._start` reads `_layoutOf` instead of its `layoutOf` parameter — the closure must read the field at call time, as the old inline code did, since a later `setLayoutOf` changes it.
  - `[low]` `[patch]` (blind) `_start`'s doc omits the clock with a reply — doc now says the clock stands at the last synthetic layout's "now", or the wall clock before the first layout.
  - `[low]` `[reject]` (blind) `_GapCheck` re-reads `gaps[_i].point`, indexes the segment twice and appends to an injected list — no harm; same values; the old code appended to the same `out`.
  - `[low]` `[reject]` (blind) `_history` calls `_historyRow` twice per bucket — the old local closure was also called twice.
  - `[low]` `[patch]` (blind) `_historyDay` / `_historyRow` docs ("as there") are not plain language — rewritten to state the dates and spacing each returns.
  - `[low]` `[reject]` (blind) the word-mark helpers recompute `text` — negligible; passing it adds a parameter to both.
  - `[false]` `[reject]` (blind) `_PinnedNumbers._diff()` rebuilds the diff on every build — the old `build` built it on every build too; unchanged.
  - `[low]` `[defer]` (edge) `_stringLiteral` overshoots on a trailing backslash — same root as the blind row; same route.
  - `[false]` `[reject]` (intent) the witnesses (analyze, tests, Marionette) are not recorded in the diff — recorded under Auto Run Result at Finalize; the spec is committed with the run.
  - `[false]` `[reject]` (intent) no Auto Run Result lists I1's outcome — written at Finalize.
  - `[low]` `[reject]` (intent) the catalogue refactors are checked by scratch oracles that do not ship — the intent's non-goals exclude new tests; the committed suite, the oracles and Marionette all ran (Auto Run Result).
  - `[false]` `[reject]` (intent) the epic says 34 functions and names `app/integration_test`, the diff covers 35 and leaves `integration_test` alone — the analyze output at `99faa4c5` lists 35 functions and no finding under `app/integration_test`; the epic's count was an estimate. The epic witness "no issues in seven packages" is left unmet by the run's own I1 rule (`ui` keeps 18 findings).

## Design Notes

**Size of the work.** 35 functions in 25 files. The implementer may hand each group to its own sub-implementer (each reads this spec); two sub-implementers never edit the same file, and none runs `flutter test` in the shared tree while another edits — they check with `cargo make --allow-private test-dart-analyze` filtered to their files; the parent runs the suite and the oracles once all are done.

**`syntheticLayout`.** The public function stays and delegates, for example:

```dart
RecordedGraphLayout syntheticLayout(int nodeCount, {bool free = false, int seed = 101, int lanes = 120, int longGapEvery = 0}) {
  assert(longGapEvery % 25 == 0, 'a long gap starts a day bucket');
  final topology = _SyntheticTopology.grow(nodeCount, seed: seed, lanes: lanes);
  return _SyntheticEmitter(topology, free: free, seed: seed, longGapEvery: longGapEvery).layout();
}
```

The row loop's `continue`s (a slot skipped, an empty row retried) keep their meaning: a slot method returns whether it placed a node.

## Verification

**Commands** (from the repo root; the story loop's gate rule: no `cargo make test` / `test-full` / `coverage`):
- `cargo make --allow-private test-dart-analyze` -- expected: `dart analyze: 0 findings.`
- `cargo make --allow-private test-{core,ui,settings,shell,shell-pi,shell-macos}-analyze` -- expected: 0 findings each, except `ui` with the 18 I1 findings.
- `cargo make --allow-private test-flutter` -- expected: 2971 passed.
- Pixel oracle and synthetic-layout oracle (Code Map) -- expected: 471 passed; synthetic layouts identical.
- `dart format --set-exit-if-changed app/test app/widgetbook` -- expected: 0 changed.

**Manual checks:**
- Marionette in the running catalogue (`flutter run -d macos -t widgetbook/main.dart` from `app/`, connect, then `zanshinCatalogue.open` with the `path=` of use cases in every folder): each folder opens; the touched demos look and behave as before. Marionette cannot hover; record what was checked.

## Auto Run Result

Status: done (2026-11-30, one review pass, one patch round). Code commit: `308a53628775b071f13c45157374c652869af7e8`.

**Summary.** The 35 functions in `app/test` (17) and `app/widgetbook` (18) with size-rule findings are under all three limits; `app` went from 48 findings to 0, with no new finding of any rule and no `// ignore`, `ignore_for_file`, `exclude` or `ignored-names` added (the six existing `prefer_moving_to_variable` ignores in `synthetic_layout.dart` moved with their statements). Catalogue `build`s and matrices got private `StatelessWidget`s; data builders, test rigs and test oracles got private functions and methods; `syntheticLayout` delegates to a private `_SyntheticTopology` (grows the rows, one method per slot kind) and `_SyntheticLayout` (emits nodes, edges, buckets, cuts), drawing its random numbers in the same order. No test case, `expect`, golden or demo data changed; public and rig signatures are unchanged.

**Deferred items.**
- I1 (the 13 token-table functions in `zanshin_ui`, 18 findings): not done — Ralph has not decided between the two options, so per this run's rule no ignore was added and no split made; the 18 findings stay, unchanged (the `ui` analyze list matches the baseline line for line). The item stays open in `deferred-work.md`.

**Files changed** (25 files, all named in the Code Map).
- Catalogue: `widgetbook/graph/synthetic_layout.dart` (generator classes), `widgetbook/demo_projects_window.dart` (project-list builders), `widgetbook/folders/controls.dart` (matrix cell widgets), `widgetbook/folders/graph.dart` (`_start`, diff hunks, card-case builders, `_controllerFor`, toast spans, `_PinnedNumbers._diff`, `_CardMenuOpen._tags`), `widgetbook/folders/icons.dart` (`_GlyphTile`), `widgetbook/folders/materials.dart` (`_diffGhosts`, `_IslandBar`), `widgetbook/folders/projects.dart` (hold-drag steps), `widgetbook/folders/sync.dart` (fake `push` parts), `widgetbook/folders/windows.dart` (`_NoteBody`, `_RowsBody`).
- Graph tests: `backend_graph_layout_test.dart`, `graph_edge_painter_test.dart`, `graph_gaps_test.dart` (`_GapCheck`), `graph_harness.dart` (`_handLayout` over a `_HandArgs` record), `graph_inspector_test.dart`, `graph_minimap_test.dart`, `graph_search_field_test.dart`, `inspector_diff_view_test.dart`, `revset_configs/revset_configs_window_test.dart`.
- Other tests: `app/app_window_coordinator_test.dart`, `app/menu/app_menu_model_test.dart`, `architecture/layers_test.dart`, `features/sync/push_sheet_model_test.dart`, `helpers/settings_rig.dart`, `helpers/word_marks.dart`, `process_spawn_guard_test.dart`.
- `_bmad-output/implementation-artifacts/{deferred-work.md,sprint-status.yaml}`: one deferred item mirrored under "Surfaced in Story 13.11"; 13.11 set to done.

**Review breakdown.** 21 findings: low 14, false 7.
- Patched (low, 3 entries): `rowCount` local name and `_skippedDays` doc in `synthetic_layout.dart`; `_start`'s doc covers the clock with a reply; `_historyDay` / `_historyRow` docs in plain language.
- Deferred (frontmatter `deferred`, mirrored): `_stringLiteral`'s pre-existing `RangeError` on a trailing backslash (2 rows, low).
- Rejected (reasons in the triage log): low — `_HandArgs` repetition (compiler-checked), `_SyntheticTopology`'s fields, no committed fingerprint test (new tests are a non-goal), faint style built twice, data-list split points, `_GapCheck` re-reads, `_history`'s double call, word-mark `text` recompute, scratch-only oracles; false — `layout()` called twice, `cell.own` per build (unchanged), `_start` reading the field, `_PinnedNumbers._diff` per build (unchanged), witnesses and Auto Run Result missing from the diff (written here), the epic's 34 functions and `integration_test`.
- Patched counts by verdict: high 0, medium 0, low 3 entries. Follow-up review recommendation: false (no high or medium entry patched).

**Verification** (targeted, per the loop's gate rule; no `cargo make test`, `test-full` or `coverage`):
- `cargo make --allow-private test-dart-analyze`: `dart analyze: 48 findings.` at baseline; `0 findings.` after the change and after the patch round.
- `cargo make --allow-private test-{core,settings,shell,shell-pi,shell-macos}-analyze`: 0 findings each, before and after. `test-ui-analyze`: 18 findings, the I1 list, identical to the baseline.
- `cargo make --allow-private test-flutter`: 2971 passed at baseline, after the change and after the patch round.
- Pixel oracle: 471 of 471 catalogue renders match after the change and after the patch round. Synthetic-layout oracle: baseline recorded before any edit (n = 0, 1, 1000, 10000; Free on and off; `longGapEvery` 0 and 100; plus seed 7, 5 lanes, `longGapEvery` 25), output byte-identical after the change and after the patch round, and `syntheticLayout(10, free: true, longGapEvery: 10)` throws an `AssertionError`. Copies were removed each time.
- `dart format --set-exit-if-changed app/test app/widgetbook`: 0 changed.
- Marionette in the running catalogue (by the orchestrator, before the patch round, which changed only names and comments): every folder opened by `zanshinCatalogue.open` (controls, graph, icons, materials, projects, sync, windows, bookmarks, shell, undo timeline); checked by screenshot — TextField state matrix (paper), graph card states (night, 26 cases in order), graph viewport scale (10k Free synthetic layout), projects window "Moving" (hold-drag ghost over PERSONAL, project list order), push sheet "Refused with hints" (refusal and hints), push sheet "Two remotes" (default plan per remote; Tracked adds `--tracked`), window scaffold "Content-sized" (the switch shows eight rows). No exception in the run's output. Not checked: hover.

**Residual risks.**
- The epic's witness "no issues in any of the seven packages" stays unmet until Ralph decides I1: `zanshin_ui` keeps 18 findings, so `cargo make test-full` stays red on `test-ui-analyze`.
- Several extractions add one widget element (matrix cells, glyph tiles, scaffold bodies); the oracle and the suite show no change.
