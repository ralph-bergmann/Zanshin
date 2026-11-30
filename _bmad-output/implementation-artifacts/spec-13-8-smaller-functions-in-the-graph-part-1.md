---
title: 'Story 13.8 — Smaller functions in the graph, part 1 — inspector, search, jj log Configurations, card menu, sheets [UI]'
type: 'refactor'
created: '2026-11-30'
status: 'done'
baseline_revision: '658af697cd292c4c231538f396bd1bcc0e899c88'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-13-context.md'
  - '{project-root}/_bmad-output/project-context.md'
warnings: ['oversized']
deferred:
  - summary: >-
      Question for Ralph: the graph's toast text lost its compile-time check that every GraphAction has a case,
      because one exhaustive switch over 29 subtypes cannot get under cyclomatic 20 without an ignore.
    evidence: |-
      `_text` was one exhaustive `switch (outcome.action)` over the sealed `GraphAction` (cyclomatic 53). 13.8 split it
      into five family switches on `_OutcomeText`, each ending in `default: return null`, so a new verb compiles and
      shows an empty success toast. Each `case` and each pattern `||` adds 1 to cyclomatic complexity, so any
      exhaustive dispatch over the 29 subtypes is near 28. The epic routes an ignore outside the accepted reasons to
      Ralph with a proposal. Proposal: one exhaustive `switch (outcome.action)` in `_text` that sends each type to its
      family method, with `// ignore: extra_lints/avoid_high_cyclomatic_complexity` and the reason "exhaustive switch
      over a sealed type: one case per subtype keeps the compile-time check". Alternative: keep the split and add a
      toast-text test per verb whenever a verb lands.
    location: >-
      app/lib/src/features/graph/graph_toasts.dart (_text, _OutcomeText)
    severity: medium
    resolved: >-
      2026-11-30 — fixed (Ralph decided the proposal, commit 1aa50371): `_text` switches over every GraphAction
      subtype to its family method, with an ignore of avoid_high_cyclomatic_complexity and the reason.
---

<intent-contract>

## Intent

**Problem:** `cargo make --allow-private test-dart-analyze` (2026-11-30, at `658af697`) reports 374 findings in `app`; 121 of them are size-rule findings (`avoid_long_functions` max 50 lines, `avoid_high_cognitive_complexity` max 15, `avoid_high_cyclomatic_complexity` max 20) on 59 functions in the 14 `app/lib/src/features/graph/` files this story names. Among them `_ComposerBody.build` (348 lines, cyclomatic 56), `_ChangesBody.build` (335 lines), `GraphSearchIndex._suggest` (cognitive 123) and `diffBlocks` (cognitive 79).

**Approach:** Shrink every one of the 59 functions under all three limits, as the epic's house rule says: in a widget extract private widgets, not methods; elsewhere (view models, controllers, pure functions, menu-entry builders) extract private functions or methods named for what they do. Nothing a user sees or a test asserts changes.

## Boundaries & Constraints

**Always:**
- No change of behaviour: same pixels, keys, semantics identifiers and labels, cursors, focus order, keyboard handling (order of key checks and every returned `KeyEventResult`), menu entries and their order, toast text, animation durations and curves, async ordering (`await` points, `notifyListeners` calls, serial/stale checks) and the same public API (every public class, constructor, field, typedef, enum and top-level function — `pairSideBySide`, `diffBlocks`, `diffUnchangedRows`, `diffBlockRows`, `inspectorPathMenu`, `graphCardMenuEntries`, `graphBookmarkMenuEntries`, `graphTagMenuEntries`, `graphBookmarkMoveCheck`, `graphOutcomeEntry`, `GraphSearchIndex.build`, `InspectorViewModel`'s public members, `RevsetConfigsWindowController`'s public members — keeps its signature).
- Test files stay unchanged and the `app` test count stays at the baseline 2960. Test-file findings (`graph_inspector_test.dart`, `graph_search_field_test.dart`, `inspector_diff_view_test.dart`, `revset_configs/revset_configs_window_test.dart`) belong to Story 13.11 — do not touch them.
- A closure or local function counts toward the function around it (lints README), so an extracted piece is a private widget class, a private top-level function or a private (static) method — never a nested closure. A `builder:` closure body that is too long becomes a private widget the closure returns.
- Extracted widgets are private `StatelessWidget`s (`prefer_single_widget_per_file`); never move a `State`'s controllers, focus nodes or listeners into a new `State`. A helper returning a widget is a widget (`avoid_returning_widgets`); a non-lifecycle instance method on a `State` trips `avoid_widget_methods` (use the controller or a private static). A controller or view model never holds a widget, a `State` or a `BuildContext`.
- Place new members where `member_ordering` wants them; function types follow project-context.md's typedef convention (a one-site callback keeps Flutter's generic typedef). `dart format` the touched files.
- The change adds no finding of any rule anywhere in `app` (the gate counts them all).

**Never:** Add an `// ignore:`, `ignore_for_file`, `exclude` or `ignored-names` entry. Touch a file outside the 14 named below, a test, the catalogue, a function without a finding (beyond what an extraction from a reported function needs), or the generated `revset_configs_window.factory.dart`. Lower a finding by deleting a check, an assert or a branch. Change an l10n string or a `// l10n-ignore` marker's line content.

</intent-contract>

## Code Map

Findings list: `cargo make --allow-private test-dart-analyze` (prints `file:line:col - '<name>' has … - <rule>`, then `dart analyze: N findings.`; filter with `grep features/graph/`). Rule definitions: `../lints/README.md` (`switch` adds 1 per `case`; `&&`, `||`, `??`, `?.`, `?:`, `if` elements add 1 each; nesting raises cognitive complexity). All paths below are under `app/lib/src/features/graph/`; `L` = line at `658af697`. The files are separate libraries (no `part` sharing except the generated factory), so each file can be done on its own.

**`graph_inspector.dart` (5900 lines, 15 functions)** — `InspectorViewModel` (ChangeNotifier, L161): `_loadFocus` L1235, `_composer` L1361 (cyclomatic 30: split per `ComposerVerb`/part decision into private methods), `_fetch` L1606 (async: keep every `await`, serial check and `notifyListeners` in order); `_Panel.build` L1836; top-level `inspectorPathMenu` L1970 (menu entries: split into private entry-group functions, same order); `_CopyIdState.build` L2173; `_Header.build` L2412; `_Title.build` L2517; `_DescribeBody.build` L2879; `_Meta.build` L2986; `_Chips.build` L3873; `_Actions.build` L4015; `_ChangesController.onKey` L4380 (109 lines, cyclomatic 46: split per key group into private methods, keep the order of checks — the 13.7 `_handleKey` pattern with a `??` chain and a comment that the order is load-bearing); `_ChangesBody.build` L4586 (335 lines); `_ComposerBody.build` L5418 (348 lines).

**`graph_search_field.dart` (7)** — `_SearchFieldController._refresh` L420, `_onKey` L751 (key groups as above); `_SearchWell.build` L824; `_Pill.build` L994; `_SuggestionList.build` L1405; `_SuggestionRow.build` L1496 (197 lines); `_SuggestionFooter.build` L1762.

**`graph_search_index.dart` (3)** — `factory GraphSearchIndex.build` L32 (private static collectors per row kind); `_suggest` L474 (156 lines, cognitive 123: one private function per scope/source, merged in the same order); `_compose` L633.

**`graph_search_controller.dart` (1)** — `_lookupBatch` L516 (async; keep order).

**`inspector_diff_view.dart` (7)** — `_DiffPathLabel.build` L333; `pairSideBySide` L395, `diffBlocks` L565, `diffUnchangedRows` L735, `diffBlockRows` L848 (pure algorithms with direct tests in `test/features/graph/inspector_diff_view_test.dart`: extract private helpers, same output for every input); `_DiffViewFrame.build` L1083; `_DiffBodyLines.build` L1638.

**`inspector_diff_hunk.dart` (3)** — `_UnifiedHunk.build` L775; `_SideBySideHunk.build` L1039; `_LineText.build` L1371.

**`revset_configs/revset_configs_window.dart` (7)** — `_Window.build` L445; `_List.build` L583; `_Editor.build` L749; `_Filters.build` L923; `_Rule.build` L1034; `_PreviewBlock.build` L1206; `_ListItem.build` L1443.

**`graph_card_menu.dart` (6)** — `graphBookmarkMoveCheck` L177; `graphCardMenuEntries` L229; `graphBookmarkMenuEntries` L409; `graphTagMenuEntries` L581 (entry builders: private entry-group functions, same entries, same order, same enabled/disabled logic); `_MenuHost.build` L804; `_PopoverController._placeMenu` L1172.

**`graph_move_sheet.dart` (3)** — `_GraphMoveSheetState.build` L153; `_ListWell.build` L562; `_MoveRow.build` L632.

**`graph_toasts.dart` (2)** — `graphOutcomeEntry` L145; `_text` L275 (one `switch` over `outcome.action`, cyclomatic 53: dispatch by action family — change verbs, bookmark verbs, tag verbs, op verbs — into private functions returning the `(message, parts)` pair; the local closures `id`/`ids`/`names`/`target` become a small private helper class or private functions taking `colors`/`layout`/`strings`. Case order is load-bearing: `GraphSquash` and `GraphSplit` each appear twice with different patterns, and `GraphNew` has a `when` guard plus a fallthrough case — keep each type's cases together in their original order).

**`file_masks_anchor.dart` (2)** — `_FileMasksPopoverState.build` L261; `_MaskRow.build` L385. **`file_masks_hint.dart` (1)** — `build` L51. **`inspector_file_row.dart` (1)** — `build` L92. **`inspector_folder_row.dart` (1)** — `build` L52.

**Behaviour oracles.**
- Tests: `test/features/graph/` (`graph_inspector_test`, `graph_search_field_test`, `graph_search_index_test`, `graph_search_controller_test`, `inspector_diff_view_test`, `graph_card_menu_test`, `graph_move_sheet_test`, `graph_toasts_test`, `revset_configs/revset_configs_window_test`, …) — run the whole app suite.
- Pixel oracle (scratchpad, not committed): `/private/tmp/claude-502/-Users-ralph-bergmann-development-projects-privat-Zanshin/067e42ba-d84c-401d-8ad6-4644336869bc/scratchpad/s137/zz_identity_oracle_test.dart` renders every catalogue use case in paper, night and all-flags and compares with `s137/goldens/` (471 images; still green at `658af697`, run 2026-11-30). To run: copy it to `app/test/widgetbook/`, run `cargo make --allow-private test-flutter test/widgetbook/zz_identity_oracle_test.dart` from the repo root, then delete the copy (never commit it; never pass `--update-goldens`).

## Tasks & Acceptance

**Execution:**
- `app/lib/src/features/graph/graph_inspector.dart` -- shrink the 15 functions (private widgets for builds; private methods for the view model and `_ChangesController.onKey`; private entry-group functions for `inspectorPathMenu`) -- 30 findings.
- `app/lib/src/features/graph/{graph_search_field,graph_search_index,graph_search_controller}.dart` -- shrink the 11 functions -- 26 findings.
- `app/lib/src/features/graph/{inspector_diff_view,inspector_diff_hunk,inspector_file_row,inspector_folder_row}.dart` -- shrink the 12 functions -- 29 findings.
- `app/lib/src/features/graph/revset_configs/revset_configs_window.dart` -- shrink the 7 builds -- 12 findings.
- `app/lib/src/features/graph/{graph_card_menu,graph_move_sheet,graph_toasts,file_masks_anchor,file_masks_hint}.dart` -- shrink the 14 functions -- 24 findings.
- `dart format` the touched files.

**Acceptance Criteria:**
- Given `app` after the change, when `cargo make --allow-private test-dart-analyze` runs, then none of the 14 named files has a finding and the total is `dart analyze: 253 findings.` (374 − 121), with no finding of any rule that was not present at `658af697`.
- Given the app, when `cargo make --allow-private test-flutter` runs, then all tests pass and the count is 2960.
- Given the pixel oracle, when it runs against the changed tree, then all 471 cases match the baseline images.
- Given the running catalogue, when Marionette opens the inspector (files, diff, split layout), the graph search with its menu, the jj log Configurations window, the card menu, the move sheet and the file masks, then they look and behave as before.
- Given the diff, when read, then it touches only the 14 named files (plus the spec and sprint status), adds no `// ignore`, `ignore_for_file`, `exclude` or `ignored-names`, and every public signature is unchanged.
- Given `dart format --set-exit-if-changed app/lib/src/features/graph`, then nothing changes.

## Spec Change Log

## Review Triage Log

### 2026-11-30 — Review pass
- verdicts: 23 findings — high 0, medium 3, low 11, false 9, maybe-false 0
- findings:
  - `[medium]` `[defer]` (verification-gap) toast `_text` lost the exhaustive switch over the sealed `GraphAction`; a new verb would compile with an empty toast — pre-verified. Restoring it lint-clean is impossible (each `case` and pattern `||` adds 1; 29 subtypes), so the fix needs an ignore outside the accepted reasons, which the epic routes to Ralph with a proposal; frontmatter `deferred`, mirrored in `deferred-work.md`.
  - `[medium]` `[defer]` (blind) same root as the row above — same route.
  - `[low]` `[patch]` (blind) `squashSplitNewVerb` has a dead `case GraphNew() || GraphEdit() || GraphDescribe() || GraphLoggedOperation(): return null;` before `default`, its note misplaced — arm deleted, note moved to `_text`'s empty-span fallback.
  - `[low]` `[patch]` (blind) 9 rewritten lines in `graph_card_menu.dart` / `graph_toasts.dart` keep story references (project-context.md rule for written lines) — references removed, rest of each comment kept. The other half of the row ("(Story 10.47)" dropped from an untouched line) is false: that line moved into `_enterKey`, so it is a rewritten line.
  - `[false]` `[reject]` (blind) child widgets receive the whole parent (`host: this`, `config: widget`, static `_verbRow(this, …)`) — no named harm; the children read the same immutable configuration the parent's `build` read, in the same frame.
  - `[low]` `[reject]` (blind) `_SearchInput` re-reads `field._currentVariant` with `!` where the parent passed `showView` — both reads are of one getter on `_view` in the same build frame, so the `!` cannot fail; reshaping the two widgets' parameters is more than a direct correction.
  - `[false]` `[reject]` (blind) inherited data read two ways (field vs `.of(context)`) — no override sits between the read sites (oracle identical); no named harm (13.7 precedent).
  - `[false]` `[reject]` (blind) nested closures remain (`create`, `fileOf`, two `start`) — each enclosing function is under all three limits (analyze clean); the spec's rule forbids extracting into a closure to dodge a limit, not one-line local delegations; the two `start`s each call `composer.run` once.
  - `[low]` `[patch]` (blind) `_CardMenu.copy()` (menu item) beside top-level `_copy(String)` (clipboard) — method renamed `copyMenu()`.
  - `[low]` `[patch]` (blind) new `_valueSpan(int start, int end, int at, int index, String value)` takes four swappable positional ints — parameters made named and required. The record-typedef half is rejected: the record types are used as before and the typedef convention covers function types.
  - `[low]` `[patch]` (blind) `//` declaration comments on six new private helpers in `graph_inspector.dart` beside `///` on the rest — made `///`.
  - `[low]` `[reject]` (blind) newly separated pure helpers have no unit tests — moved verbatim; new tests would change the pinned test count (13.7 precedent).
  - `[low]` `[reject]` (blind) the "Discard keeps its element" claim is unguarded by a test — true before and after (Flutter's bottom-up child matching kept the old last `Row` too); a test would change the pinned count.
  - `[low]` `[reject]` (blind) `RegExp`s built per call in `_addChangeRows` / `_addFileRows` — the old inline `_suggest` built them per call too; not caused by this change, no measured cost.
  - `[low]` `[patch]` (blind) `_mergeFound` / `_lookupOne` add into a caller's collection, which the helper name hides — doc comments now say so.
  - `[medium]` `[defer]` (edge) same root as the first row — same route.
  - `[false]` `[reject]` (edge) unkeyed `_ComposerCommandRow` remounts when split-all and the error line flip in one rebuild — the old tree remounted its last `Row` in exactly that case too (bottom scan stops at Text vs Row), and keeps it in every other case, as the new one does.
  - `[false]` `[reject]` (edge) Discard's element now survives a split-all flip it used to lose — it survived before too: the old split-all and normal trees both ended in a `Row` with Discard at index 1, matched by the bottom scan.
  - `[false]` `[reject]` (intent) 62 functions in the story vs 59 in the diff — at `658af697` the 14 files held 59 (two `inspector_diff_hunk.dart` builds and one `graph_search_field.dart` function were already under the limits); none remains.
  - `[low]` `[reject]` (intent) private helper classes (`_CardMenu`, `_BookmarkMenu`, `_TagMenu`, `_RowList`, `_BlockRowWalk`) go beyond "private functions or methods" — their members are private methods; no named harm (13.7 precedent).
  - `[false]` `[reject]` (intent) runtime behaviour rests on unrun checks — the 2960 app tests, the 471-case oracle and a Marionette pass ran before review; recorded at Finalize.
  - `[false]` `[reject]` (intent) the spec has no recorded outcomes — written at Finalize; spec edit.
  - `[false]` `[reject]` (intent) the spec adds witnesses beyond the story — descriptive; no named harm.

## Design Notes

**Size of the work.** 59 functions in ~17,900 lines. The files are independent libraries, so the implementer may split the work by the five Execution groups and hand each group to its own sub-implementer (each one reads this spec), then run the verification once on the whole tree. Two sub-implementers must never edit the same file.

**Widget extraction shape** (illustrative): pass the values the old subtree read as constructor fields; read inherited data (`ZsColors.of`, `zsStrings`, `AppLocalizations.of`) in the new widget only where the old code read it from the same context level, and keep reads above any override where they were.

```dart
// before: one 340-line build with the header, the list and the footer inline
@override
Widget build(BuildContext context) => Column(children: <Widget>[
  _ComposerHeader(controller: controller, verb: verb),
  _ComposerParts(controller: controller, parts: parts),
  _ComposerFooter(controller: controller, enabled: enabled),
]);
```

**Key handlers.** Split as in Story 13.7's `zs_menu_panel.dart` `_handleKey`: each private method returns `KeyEventResult?` (null = not mine), chained with `??` in the original order, with a one-line comment that the order matters.

## Verification

**Commands** (from the repo root; the story loop's gate rule: no `cargo make test` / `test-full` / `coverage`):
- `cargo make --allow-private test-dart-analyze` -- expected: `dart analyze: 253 findings.`, none in the 14 named files.
- `cargo make --allow-private test-flutter` -- expected: 2960 passed.
- Pixel oracle (Code Map) -- expected: 471 passed.
- `dart format --set-exit-if-changed app/lib/src/features/graph` -- expected: 0 changed.

**Manual checks:**
- Marionette in the running catalogue (`flutter run -d macos -t widgetbook/main.dart` from `app/`, connect, then `zanshinCatalogue.open` with `path=` one of `graph/inspector/wide`, `graph/inspector/narrow`, `graph/inspector/tree`, `graph/inspector/file-masks`, `graph/inspector-diff/three-parts`, `graph/card/card-menu`, the "Move picker, bookmark" use case under `graph/ref-sheets/` (the move sheet), `graph/floating-shell/controls` (the graph search field and its menu), `windows/configurations-window/configurations-window` (the jj log Configurations window), and `theme` paper / night): render, tap, type and key as before. Marionette cannot hover; record what was checked.

## Auto Run Result

Status: done (2026-11-30, one review pass, one patch round).

**Summary.** The 14 named files in `app/lib/src/features/graph/` went from 121 size-rule findings on 59 functions to none. The app's total went from 374 to 253 findings, with no new finding of any rule. In widgets, long builds became about 95 private `StatelessWidget`s; no new `State` was added. Elsewhere the code moved into private functions and methods: `InspectorViewModel`'s `_loadFocus` / `_composer` / `_fetch` steps, key handlers split into `KeyEventResult?` groups chained with `??` in the old order (`_ChangesController.onKey`, the search field's `_onKey`), one function per source in `GraphSearchIndex._suggest`, private helpers for the diff algorithms, and private helper classes holding the menu-entry groups (`_CardMenu`, `_BookmarkMenu`, `_TagMenu`) and the toast text families (`_OutcomeText`). No `// ignore`, `ignore_for_file`, `exclude` or `ignored-names` was added. Public signatures, keys, semantics identifiers and test files are unchanged. The epic counted 62 functions; at `658af697` three of them were already under the limits.

**Files changed** (under `app/lib/src/features/graph/`).
- `graph_inspector.dart`: view-model steps, the changes list's key groups, `inspectorPathMenu` item functions, private widgets for the panel, header, title, describe form, meta, chips, actions, changes body and composer.
- `graph_search_field.dart`, `graph_search_index.dart`, `graph_search_controller.dart`: `_refresh` and `_onKey` split, private widgets for the well, pill, list and row kinds, per-source suggestion functions, `_lookupOne`.
- `inspector_diff_view.dart`, `inspector_diff_hunk.dart`, `inspector_file_row.dart`, `inspector_folder_row.dart`: private helpers for `pairSideBySide`, `diffBlocks`, `diffUnchangedRows`, `diffBlockRows`; private row-list helpers and widgets.
- `revset_configs/revset_configs_window.dart`: the 7 builds became private widgets; error marking became private functions.
- `graph_card_menu.dart`, `graph_move_sheet.dart`, `graph_toasts.dart`, `file_masks_anchor.dart`, `file_masks_hint.dart`: menu helper classes, `_moveCheckOf`, `_placeMenuAgain`, `_OutcomeText`, private widgets for the move sheet and file masks.
- `_bmad-output/implementation-artifacts/{deferred-work.md,sprint-status.yaml}`: the deferred question for Ralph, and 13.8 set to done.

**Review breakdown.** 23 findings: 3 medium, 11 low, 9 false.
- Patched: 6 low rows. They covered the dead `GraphNew…` arm in `squashSplitNewVerb` (its note moved to `_text`'s fallback), story references removed from 9 rewritten lines, `_CardMenu.copy()` renamed `copyMenu()`, `_valueSpan` given named parameters, six `//` declaration comments made `///`, and the in-place effect of `_mergeFound` / `_lookupOne` named in their docs.
- Deferred: 1 entry (3 medium rows, one root). The toast text lost its compile-time exhaustiveness over the sealed `GraphAction`; restoring it needs an ignore outside the accepted reasons, so it goes to Ralph with a proposal (frontmatter `deferred`, mirrored in `deferred-work.md`).
- Rejected with reasons in the triage log: 5 low (the `_SearchInput` `!` re-read, no tests for verbatim-moved helpers, the unguarded Discard element claim, per-call `RegExp`s that predate the change, private helper classes) and 9 false (whole-parent fields, two inherited-read styles, local closures, both edge rows on the composer row's element identity, and four intent rows about counts, checks and spec contents).
- Patched counts by verdict: high 0, medium 0, low 6 rows.
- Follow-up review recommendation: false. No high and no medium entry was patched.

**Verification** (targeted, per the loop's gate rule; no full gate):
- `cargo make --allow-private test-dart-analyze`: `dart analyze: 253 findings.` (374 at baseline), none in the 14 files, before and after the patch round. The 4 graph findings left are in test files (Story 13.11).
- `cargo make --allow-private test-flutter`: 2960 passed (baseline 2960), before and after the patch round. One run after the patch round showed 7 failures out of 2877; it overlapped with the implementer's own test run in the same tree, and the rerun on the settled tree passed all 2960.
- Pixel oracle (Code Map): 471 of 471 catalogue renders match the `fc428bc9` images at `658af697` before the change, after the change, and after the patch round.
- `dart format --set-exit-if-changed app/lib/src/features/graph`: 0 changed.
- The diff adds no `// ignore` or `ignore_for_file`, and no file under `app/test` changed.
- Marionette in the running catalogue (by the implementer, before the patch round):
  - Inspector (wide, paper): ↓ and Space in the file list; Squash opens the composer, Cancel closes it.
  - Configurations window (night): the list, a custom entry, the editor with its rules and preview.
  - Graph search in the floating shell (paper): typing "auth" shows suggestions, ↓ selects, Esc closes.
  - Card menu (night): all entries render.
  - Move picker, bookmark: ↓ to the backwards bookmark updates the command and shows the warning.
  - File masks: the popover opens; two toggles apply (3 masks, 9 hidden).
  - Hover was not checked, because Marionette cannot hover.

**Residual risks.**
- Until Ralph answers the deferred question, a new `GraphAction` compiles with an empty success toast.
- `dart format` joined one `// l10n-ignore` line in `_FunctionSelect` (`revset_configs_window.dart`) onto a single line at a shallower indent. The literal and its marker are unchanged and share the line (the hard-coded-strings test passes), but the line's text differs from the spec's "marker line content unchanged".
- Hover-only states (diff grip and hot strips, row hover) rest on widget tests and still-frame oracle renders.
- The Marionette pass ran before the patch round. The patch round changed comments, two private names, one parameter list and a dead switch arm, all covered by analyze, the suite and the oracle.
