---
title: 'Inspector — what is shown is what is sent'
type: bugfix
ticket: '5'
created: '2026-12-04'
status: done
baseline_revision: '9842ec99d07655e7b2b43e2fcb7604adbb5a1002'
route: full
route_source: auto
risk: medium
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - _bmad-output/project-context.md
  - _bmad-output/implementation-artifacts/design_system/components/surfaces/Callout.jsx
  - _bmad-output/implementation-artifacts/design_system/components/surfaces/Callout.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/surfaces/surfaces.card.html
warnings: [oversized]
deferred:
  - summary: 'Marionette run for Ralph (criterion 19): copy several lines from a unified and from a side-by-side diff in the running app and compare the clipboard with criteria 1 and 2. This run may start no backgrounded process (no `flutter run`).'
    evidence: 'Widget witnesses in `app/test/features/graph/inspector_diff_view_test.dart` (the Story 10.52 selection group) drive a real mouse drag and Meta+C through `SelectableRegion` and read the platform clipboard call.'
    resolved: >-
      2026-12-07 — checked in the running app (Claude, Marionette): the lines match criteria 1 and 2, blank lines
      included. The selection was read in the app, not from the system clipboard.
  - summary: 'Visual check for Ralph: the new arrowless `ZsCallout` with "Load new" in the describe form and the composer, in the running catalogue and against the updated DS Callout card (repo files only; publishing to claude.ai is Ralph''s).'
    evidence: '`_bmad-output/implementation-artifacts/design_system/components/surfaces/Callout.*`, `surfaces.card.html`.'
    resolved: >-
      2026-12-07 — checked in the running app (Claude, Marionette): it matches the DS Callout card in the describe
      form and the composer; Load new was clicked in the composer and puts the newest description in.
  - summary: 'A copied diff selection loses a blank code line inside it: the empty line registers no selectable fragment, so the copy of first / (blank) / third reads `first\nthird`. No small fix (the line would need a non-empty selectable stand-in or a delegate that infers gaps from line numbers).'
    evidence: 'A widget test dragging over first / blank / third in `inspector_diff_view_test.dart` copied `first\nthird` (removed again, not kept as a skip). Flutter `RenderParagraph` adds no `Selectable` for empty text, so `_DiffSelectionDelegate.getSelectedContent` never sees the line.'
    resolved: >-
      2026-12-04 — fixed (plan-14-5-closing-run, commit f0569bd1): an empty line shows a zero-width stand-in that the copy turns back into an empty line.
  - summary: '"a describe through the handle fires exactly one more layout request" (`app/test/features/graph/graph_actions_test.dart`, real worker and watcher, Story 10.5) failed once while Rust test suites ran in parallel, and passed alone and in a re-run of its file: it looks timing-sensitive under load.'
    evidence: 'Step-3 run of `flutter test test/features/graph/` on 2026-12-04 (one failure, no change to that test in this story); `flutter test test/features/graph/graph_actions_test.dart` afterwards: 64 passed.'
    resolved: >-
      2026-12-04 — fixed (plan-14-5-closing-run, commit 7c704cc5): the watcher ignores the removal of an old op head, so one operation makes one layout request under load.
  - summary: >-
      The composer's Commit/Split with an edited draft makes no fresh read of the description, so it can write the
      user's message over a newer description another tool wrote and the graph has not loaded yet; the describe form's
      Save reads fresh first, the composer does not (criterion 6 names Save).
    evidence: |-
      `InspectorViewModel.runComposer` builds `-m` from `composerFields` and runs at once; `composerDescribedMeanwhile`
      sees only a description that has already loaded. Pre-existing; a decision for Ralph whether the composer gets the
      same read-then-hint rule as Save.
    location: >-
      app/lib/src/features/graph/graph_inspector.dart runComposer
    severity: medium
    resolved: >-
      2026-12-04 — fixed (plan-14-5-closing-run, commit e2c36950): with an edited draft, Commit and Split read the description first and show the hint when it changed.
---

<intent-contract>

## Intent

**Traces:** R5

**Problem:** The inspector shows one thing and sends another: copied diff lines lose their breaks and mix sides; the composer re-enables before the new working copy loads; describe and composer fields keep stale text and Save can overwrite a newer description; a whole-file pick is matched as a prefix (`root:`), so `foo` also hits `foo/a.txt`; the squash form closes on its own snapshot operation and a squash whose selection moved is dropped; Viewed, opened gaps, `?`, the left side-by-side line menu, short gap reads, the describe footer id and the conflict colour each disagree with what is shown.

**Approach:** Reproduce each finding with a failing widget test (or a real-worker / oracle test for I7), then fix it at its root: one source of text for each form, an exact-file path mode in the worker for whole-file picks, a settling guard on the composer, a squash bound to its change, and small local fixes for the rest. Correct the inspector test stand-ins (T44, T45) so they follow the real worker.

## Boundaries & Constraints

**Always:**
- Reproduce first (epic C1). A finding that does not reproduce gets no fix and is named, with its reason, in `## Auto Run Result`. A defect or result for later goes into frontmatter `deferred:` as a map with `summary` and `evidence`.
- A stand-in a witness leans on follows the rule of the real worker, corrected in this run (T13's gap read, T44's action stand-in, T45's squash plan).
- Keep the commands the inspector shows equal to what is sent: the shown command for a whole-file pick carries `root-file:<path>` and the worker matches exactly that file.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**
- Must not change what a form saves when its description did not change underneath it, nor what a squash does when the selection stays.
- No split of `graph_inspector.dart` (Story 14.13); no work on the non-lazy diff body.
- Do not change the prefix meaning of `paths` for any caller that does not set the new exact flag (absorb, resolve, fix, file reads, the parity oracle's existing scenarios, MCP).
- Do not edit archived files (`v6-final` Stories 10.48, 10.51): criteria 7 and 17 are their dated corrections. Design-system changes go only to `_bmad-output/implementation-artifacts/design_system/`; no publishing to claude.ai.
- No `flutter run` or any backgrounded process; the Marionette check is in `deferred:`.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R5-I1u | copy unified | drag over lines 38–46, Meta+C | clipboard = the selected text of each line joined by `\n` | — |
| R5-I1s | copy side by side | drag starting in a right cell over several rows | clipboard = only right-cell text, joined by `\n` | a drag starting left copies only left text |
| R5-I7 | exact file | parent has file `foo`; `@` deletes `foo`, adds `foo/a.txt`; restore/discard picks `foo` | command shows `root-file:foo`; after the run `foo` is back and `foo/a.txt` is still in `@` (real worker) | a path that matches nothing warns as today |
| R5-T13 | short gap read | gap read returns `[]` / fewer lines than asked | `[]`: gap stays closed, count unchanged; fewer: shows those lines, count drops by exactly that many | — |
| R5-I3 | edited form, newer description unnoticed | user typed in describe form; description changed in the repo, not yet loaded | first Save writes nothing and shows the callout; second Save writes the user's text | fresh read fails → surface the error as Save errors do today |

</intent-contract>

## Code Map

All app paths under `app/lib/src/features/graph/` (lib) and `app/test/features/graph/` (test). Line numbers are from the baseline revision.

- `diff_selection_scope.dart` -- `_DiffSelectionDelegate extends StaticSelectionContainerDelegate` (:97) inherits `getSelectedContent`, which concatenates fragments with no separator in screen order (L,R,L,R side by side). I1 fix lives here. `textScroll` non-null means side by side; `DiffPinned(follows:true)` shifts cell text by the horizontal offset, so a side check must add the text offset.
- `inspector_diff_hunk.dart` -- `_LineText` (:1447-1485) one selectable fragment per line; `_SideCell` (:1264-1266) looks up `view.hunk.lines` (N3); `_rows` getter (:169) is the rows shown.
- `inspector_diff_view.dart` -- `diffNewLineOf` (:207-217) falls back to the hunk's first new line; `_DiffBodyController.opened` (:1650) / `gaps` (:1655); `follow` (:1671, reset at :1687-1688, I8); `expand` (:1746-1786, stores an opened gap for an empty read, T13); `_gapRows` (:1142-1150) shrinks by the range, not the lines got; `_reread` (:1820) already drops a gap on an empty read; `_ViewedToggle` (:1501-1522), shown when `onViewedChanged != null` (:1305).
- `inspector_flat_button.dart` -- `onPressed` non-null; `ZsControlCore` has `enabled` (I5 needs an enabled flag).
- `graph_inspector.dart` -- InspectorViewModel: `_key`/`_op` (:302-303); `composerFields` (:425) `= _composerDrafts[_key] ?? draftFrom(description)`; `composing`/`commitsAll` (:431-454); `diffLines` (:697); `draftOf` (:721-733); `describedMeanwhile` (:736-739); `updateDraft` (:756); `save` (:774-787); `runComposer` (:1014-1040, clears picks, drops composer draft); `squash()` (:1045-1050, short id via `graphShortId`); `_keepPrevious` (:1141-1149); `_composerPaths` (:1477-1488); `_planSquash` (:1616-1638, drops silently when `graph.selected != key`, I6); `_graphChanged` (:1640-1684, `if (key != _key || op != _op || stale) _squashForm = null` at :1666-1669, I4); `_showFetched` (:1745, has `layout.operationId`); `graphBlockedReason` (:1851). Widgets: `_PanelTop` (:2170-2181, describe prefill and squash command fallback); `_FlagKind.warn` (:2383/:2402); header Conflict flag icon (:2865, T37); `_DescribeForm`/`_DescribeFormState` (:3126-3182, `late final _form`, no `didUpdateWidget`); `_DescribeController` (:3187-3249); footer command (:3295-3296, full key, P1), meanwhile text (:3311-3315), footer/tooltip (:3411-3425); `_ChangesDiff.build` (:5681-5730: `previousPath` vs `focused`, Viewed acts on `focused`, I5); `_ComposerState` (:5984, controller filled once, :6023-6034); `_ComposerController.ready` (:6084-6085), `run` (:6149-6158), Cmd+Enter (:6224-6228); `_ComposerRunButton` (:6819-6850).
- `graph_view_model.dart` -- `actionsEnabled` (:323) clears when `_done` (:773-794) sets `_running = null` before the layout lands (I2 window); `reloaded()` (:543-551); `_followBorn` (:914-918).
- `graph_actions.dart` -- `GraphSquash` (:300), `GraphCommit` (:375), `GraphSplit` (:427), `GraphRestore` (:473) build `root:` display tokens; doc comments at :274, :350, :363, :382, :404, :434, :455; quoting `_filesetString` (:852-854). Calls `RepoHandle.split/commit/restore/squash/squashPlan(paths:)` (:1009, :1045, :1132-1145); `graph_source.dart:202`/`:277` for the plan.
- `graph_search_shortcuts.dart` -- :42-47 matches `event.character == '/' || logicalKey == slash` without excluding shift (I9).
- `inspector_file_row.dart:197`, `inspector_folder_row.dart:149` -- `colors.warn` on the conflict glyph (T37); doc lines :49 / :30 name `--warn`.
- `crates/zanshin-jj/src/op_support.rs` -- `build_matcher` (:916) → `PrefixMatcher` over `parse_prefixes` (:940). Exact-file pattern to copy: `resolve.rs:381` `FilesMatcher::new(...)`. Users of the path arm to extend: `commit.rs:173` (`CommitOptions` :50), `squash_split.rs:296,710` (`SquashOptions` :89, `SplitOptions` :140; `squash_plan` :506 shares SquashOptions), `mutate.rs:2068` `restore` (positional args; `Repo::restore` at `repo.rs:3749`), `mutate.rs:697` wrapper.
- `schemas/envelope.fbs` -- `RestoreRequest` (~:275-295), `SquashRequest` (~:455-483, also used by `zanshin_squash_plan`), `SplitRequest` (~:495-519), `CommitRequest` (~:737-747). FFI readers in `crates/zanshin-ffi/src/repo.rs` (`zanshin_restore` :1773 …). Dart: `packages/zanshin_core/lib/src/worker/repo_handle.dart` (restore/squash/squashPlan/split/commit), `zanshin_worker.dart` commands, the `repo_ffi_*` request writers.
- `crates/zanshin-parity/tests/oracle/scenarios.rs` -- `simple(name, zanshin, cli_args)` scenarios, e.g. `restore_from` (:1360-1374).
- Tests: `inspector_diff_view_test.dart` -- gap fake `lines(start,end)` (:870-872, T13), `gapView` (:851), `gapped()` setup (:1113), `wsView` (:2119), `reloaded` (:987-1001), selection group (:2983; `drag` :2998, `copy` :3010) with the two joined-text tests at :3053 (expect :3080-3098) and :3177 (expect :3226) (T1), line menu callback (:2753). `graph_inspector_test.dart` -- `ops` counter (:437), `source` (:443), `pump` (:465-548), `reload` (:551-555), `_Details` (`show` :263 uses `commitId.substring(1)`, `squashPlan` :355-363, `diffLines` :338-352, `holdDiff`/`heldDiffs` :173/:206/:332), `_Actions` (:7389-7437), `_layout` (:7441-7489, fixed six nodes); describe footer expectations :1744/:1747 (T36); squash short id :5062/:5065; "a new operation closes the squash form" :5079-5093 (T33); conflict glyph colour :4918/:4949 (T37); Viewed tests :2286-2427, :5583; side-by-side menu tests :6456 (`rightClick` :6081, `recordClipboard` :6063); `runIt` :2949; `born` users :2988-3002, :3668. `root:` expectations (T32): `graph_inspector_test.dart` 22 lines (3050…4299) + :4535-4536; `graph_actions_test.dart` :1755-1907; `graph_drag_test.dart` :185-1246; `graph_toasts_test.dart` :399. Real-worker harness: `graph_actions_test.dart` `setUpRepo` (:345), `filesOf` (:449), the discard test at :1190-1209. `graph_search_field_test.dart:1145-1160` sends `/`.
- `packages/zanshin_ui/lib/src/materials/zs_menu_material.dart`, `zs_surface.dart` -- the menu material the DS Callout uses; `app/lib/src/features/shell/rail_preview.dart` is the current Callout in the app (leave it as is). `graph_gap_callout.dart:198-222` shows a hint-plus-`ZsButton` row to copy.
- `app/lib/l10n/app_en.arb:700` -- `inspectorDescriptionChangedMeanwhile` (replace its text/use with the new hint string; add "Load new").

## Tasks & Acceptance

**Execution:**
- [x] `app/test/features/graph/graph_inspector_test.dart` -- correct the stand-ins first (T44, T45): one operation counter shared by layouts, actions and plans (`reload()` counts a foreign op); after `GraphCommit` or a `GraphSplit` of `@`, `_Actions` reports a new working copy (`newChangeIds`, `workingCopyChangeId`) and `_layout` adds that node; `_Details.squashPlan` can be held (Completer) and, on a dirty working copy flag, writes its snapshot op (counter++ and an `OpHeadsChangedEvent`); `show` accepts a bare change key. Keep every existing test green except those this story changes on purpose -- witnesses must lean on stand-ins that follow the worker.
- [x] `crates/zanshin-jj/src/{op_support,mutate,commit,squash_split,repo}.rs`, `schemas/envelope.fbs`, `crates/zanshin-ffi/src/repo.rs`, `packages/zanshin_core/lib/src/...` -- add an exact-file mode for the path arm of commit, split, squash, squash plan and restore: an `exact_paths: bool` (default false) on `CommitOptions`, `SplitOptions`, `SquashOptions`, restore's arguments, the four request tables, and `exactPaths` (default false) on the matching `RepoHandle` methods and worker commands. Exact = `FilesMatcher` over the same `parse_prefixes` entries; empty `paths` stays everything. Run `cargo make codegen` and commit its output. -- the worker must match what `root-file:` means in jj.
- [x] `crates/zanshin-parity/tests/oracle/scenarios.rs` -- add a scenario: `@` deletes `foo` and adds `foo/a.txt`; Zanshin restore with `exact_paths` on `foo` vs CLI `jj restore root-file:foo`. Add a `zanshin-jj` integration test in `tests/it/content_ops.rs` for the same shape (prefix restores both, exact restores only `foo`).
- [x] `app/lib/src/features/graph/graph_actions.dart` -- `root:` → `root-file:` for the four whole-file sites and their doc comments; pass `exactPaths: true` with every `paths:` these actions send (including the squash plan). Update the T32 expectations in the four test files; add a real-worker test in `graph_actions_test.dart` (delete `foo`, add `foo/a.txt`, `GraphRestore` on `foo`: `foo/a.txt` stays in `@`).
- [x] `diff_selection_scope.dart` -- override `getSelectedContent`: join the selected fragments' text with `\n`; side by side keep only fragments on the side of the fragment where the selection started. Change the two T1 tests (:3053 → `.join('\n')`, :3177 → only left text with `\n`) and add a right-side-start test. If a blank code line inside a selection registers no fragment and there is no small fix, record that in `deferred:` with evidence.
- [x] `inspector_diff_view.dart` -- I8: clear `opened` with `gaps` in `follow`. T13: `expand` keeps the gap closed on an empty read; `_gapRows` shrinks the remaining count by the lines actually shown. Correct the gap fake to clip at the file's end and add cases for `[]` and a short read. I5: `_ViewedToggle` disabled through a new `viewedEnabled` (via an `enabled` flag on `InspectorFlatButton` → `ZsControlCore.enabled`).
- [x] `inspector_diff_hunk.dart` -- N3: `_SideCell` finds its source line among `_rows` (`DiffLineRow`s), falling back as today. Witness: side by side, gap opened, secondary tap on the left half of a gap line → the line menu gets that line's number.
- [x] `graph_inspector.dart` -- I5: `_ChangesDiff` passes `viewedEnabled: previousPath == null || previousPath == focused`. I2: after a composer run that wrote (`outcome.undoable`), keep the composer not ready until `_showFetched` lands a layout whose `operationId` differs from the one current when the action finished. I3: describe form and composer follow a newer description while untouched (`didUpdateWidget` / model notification); an edited one keeps its text and shows the `ZsCallout` hint with "Load new" (puts the newest description into the fields and drops the draft); describe Save first reads the current description fresh (`details.show(key)`), and when it differs from what the form last saw and the hint is not shown yet, shows the hint and writes nothing; a second Save writes. P1: describe footer and Save tooltip build the command from the short id (`data.short` / `graphShortId`); the sent action keeps the full key. I4: when the plan needs a combined description, open the squash form only after `graph.reloaded()` so the plan's own snapshot op is the form's base op. I6: when the plan needs a combined description and the selection moved, select the squash's change again first, then open the form; with no combined description run as today. T37: header Conflict flag icon → `colors.conflict` (label/pill ink stays `warn`, as `Flag.prompt.md` says).
- [x] `inspector_file_row.dart`, `inspector_folder_row.dart` -- conflict glyph → `colors.conflict`, doc comments with it; tests :4918/:4949 expect `conflict`; add a folder-row colour assertion.
- [x] `graph_search_shortcuts.dart` -- I9: match on `event.character == '/'` only. Witness in `graph_search_field_test.dart`: Shift + slash with character `?` does not focus the field; `/` still does.
- [x] `packages/zanshin_ui/lib/src/materials/zs_callout.dart` (+ export, widget test in `packages/zanshin_ui/test/`) -- `ZsCallout`: the DS Callout on `ZsMenuMaterial`, arrow optional (default as the DS: `arrow = true`), a child body. Use it arrowless in the inspector for the hint (sentence in `ZsType.meta`/`textDim` style plus a quiet `ZsButton` "Load new").
- [x] `_bmad-output/implementation-artifacts/design_system/components/surfaces/Callout.{jsx,prompt.md}`, `surfaces.card.html` -- add the inline, arrowless use with an action ("The description changed since you opened this." + "Load new") to the card.
- [x] `app/lib/l10n/app_en.arb` (+ generated `app_localizations*.dart` via the project's l10n generation) -- "The description changed since you opened this." and "Load new"; drop the replaced meanwhile string if nothing else uses it.

**Acceptance Criteria:**
- R5-1: WHEN the user copies a multi-line selection of a unified diff, the clipboard shall hold the lines joined by line breaks.
- R5-2: WHEN the user copies a side-by-side selection, the clipboard shall hold only the lines of the side where the selection started, joined by line breaks.
- R5-3: WHILE the entry of the working copy after a finished commit or split on `@` has not loaded, the composer's button and Cmd+Enter shall be disabled.
- R5-4: WHEN the description of an open, untouched describe form or composer changes, the fields shall show the new description and Save/Commit shall send it.
- R5-5: WHEN the description of an edited form changes, the form shall keep the user's text and show the `ZsCallout` "The description changed since you opened this." with "Load new", which puts the new description into the fields.
- R5-6: WHEN the user saves an edited describe form whose description changed unnoticed, nothing shall be written and the hint shall show; a second Save shall write the user's text.
- R5-7: WHEN a whole file is picked for squash, commit, split or discard, the shown command shall carry `root-file:<path>` and the worker shall leave other paths under that name untouched (real worker).
- R5-8: WHEN the squash plan's own snapshot operation lands, the squash form shall stay open; an operation after the form opened shall still close it.
- R5-9/10: WHEN the selection moves during a squash plan read, the squash shall stay on its change: with no combined description it runs and the new selection stays; with one, its change is selected again and the form opens for it.
- R5-11: WHILE another file's diff is loading, the Viewed toggle shall be disabled.
- R5-12: WHEN the diff of a file changes, no whitespace gap shall be shown opened.
- R5-13: WHEN the user types `?`, the search shall not open; `/` shall still open it.
- R5-14: WHEN the user right-clicks the left half of a side-by-side line opened from an unchanged gap, the line menu shall carry that line's number.
- R5-15: WHEN a gap read returns fewer lines than asked, the gap shall show the lines it got; WHEN it returns none, the gap shall stay closed with its count unchanged.
- R5-16: The describe footer and Save tooltip shall name the change by its short id.
- R5-17: The conflict glyph of file and folder rows and the header's Conflict flag icon shall use `colors.conflict`.
- R5-18: The inspector test stand-ins shall report a new working copy and changed layout after commit/split, count operations with one counter, and hold their squash plan and write its snapshot operation.

## Implementation Notes

- **Exact paths (I7).** `mutate.rs` has a new `PathFilter { paths, exact }`. Its `matcher()` gives `FilesMatcher` over `parse_prefixes` when `exact` is set and `paths` is not empty, and `build_matcher` (prefixes) otherwise. Commit, split, squash, the squash plan and restore all build their matcher through it. `drop_actions.rs` and every other caller pass `exact: false`, so the prefix meaning is unchanged for them. The flag goes through `CommitOptions`/`SplitOptions`/`SquashOptions.exact_paths`, `Repo::restore(…, exact_paths, restore_descendants)`, the four request tables in `envelope.fbs` (`exact_paths`, default false), the FFI readers, and `exactPaths` (default false) on `RepoHandle` and the worker commands. `cargo make codegen` regenerated the bindings.
- **An exact restore of a file that became a directory gives a file/directory conflict, as the CLI does.** `jj restore root-file:foo` writes `foo` back as a conflict whose other side is the destination's `foo/` tree with `foo/a.txt` intact. The parity scenario `restore_exact_file_keeps_paths_below_it` pins this against the stock CLI. The real-worker app test reads the conflict through `resolveList`.
- **Copy (I1).** `_DiffSelectionDelegate.getSelectedContent` joins the selected fragments with `\n`. Side by side, a fragment's side is decided by its origin (plus the text offset) against the content's middle. The side of the copy is the side where the press came down (`_startsLeft`), not the side of the start fragment: a long left line runs on, clipped, under the right cell, so a press on the right can land on a left fragment.
- **Describe and composer (I3).** The model is the one source of text. A kept draft records the description it was based on (`base`). While the latest description equals that base, the draft is shown; an untouched form follows the latest description. `describedMeanwhile` / `composerDescribedMeanwhile` drive an arrowless `ZsCallout` hint with "Load new". Describe Save reads `details.show(key)` fresh. If that read differs from what the form last saw and the hint is not up yet, Save marks the key hinted, reloads the graph, and writes nothing. A failed fresh read is reported through a new `GraphViewModel.reportRefusal(action, error)`, so it surfaces as other Save errors do.
- **Composer guard (I2).** After a run with `outcome.undoable`, the composer keeps `composerSettling` until `_showFetched` lands a layout whose `operationId` differs from the one current when the run finished. `_ComposerController.ready` checks it, which covers the button and Cmd+Enter.
- **Squash (I4, I6).** With a combined description, `_planSquash` awaits `graph.reloaded()` (so the plan's own snapshot op becomes the form's base op), selects the squash's change again, then opens the form. With no combined description it runs as before.
- **Small fixes.** I5 adds `viewedEnabled` → `InspectorFlatButton.enabled` → `ZsControlCore.enabled`. I8 clears `opened` with `gaps` in `follow`. T13: `expand` keeps the gap closed on an empty read, and `_gapRows` counts the lines actually shown. N3: `_SideCell` finds its line among the shown `DiffLineRow`s. P1: the describe footer and tooltip use `graphShortId`. I9 matches only `event.character == '/'`. T37 moves the file and folder glyph and the header Conflict icon to `colors.conflict`.
- **Stand-ins (T44, T45).** `graph_inspector_test.dart` now has one operation counter (`details.ops`) shared by layouts, actions, `reload()` and the squash plan. A commit or a split of `@` adds a new working copy (`_newAt`) to `_layout`, `newChangeIds` and `workingCopyChangeId`. `squashPlan` can be held (`holdPlan`) and, on a dirty working copy, writes its snapshot op and emits `OpHeadsChangedEvent`. `show` accepts a bare key. Since a commit or split of `@` now moves the selection to the born `@` (as `_followBorn` does with the real worker), two Story 11.23 composer tests select `_at` again, and one snapshot test counts its op.
- **New UI component.** `packages/zanshin_ui/lib/src/materials/zs_callout.dart` (`ZsCallout`, `arrow` defaults to true, as the DS does), exported, with a widget test. The DS Callout card gained the inline, arrowless use with "Load new" (repo files only; nothing published).
- **l10n.** `inspectorDescriptionChangedMeanwhile` is replaced by `inspectorDescriptionChanged` and `inspectorLoadNewDescription`; `flutter gen-l10n` regenerated the Dart files.
- **Oracle count.** `every_scenario_has_a_test` pins the number of scenarios. It went from 532 to 533 for the new scenario.
- **Matrix audit (step 3).** The I3 row's error case (a refused fresh read) had no test. Added "a Save whose fresh read is refused writes nothing and reports the refusal as the describe" in `graph_inspector_test.dart`.

## Plan Change Log

## Review Triage Log

### 2026-12-04 — Review pass
- verdicts: 41 findings — high 0, medium 8, low 25, false 8, maybe-false 0
- findings:
  - `[medium]` `[patch]` (intent) I7: only restore is exercised Dart → FFI → jj; commit, split, squash and the squash plan are shown only in `zanshin-jj` tests — real-worker tests for the three verbs and the plan added in `graph_actions_test.dart` (group with the verification-gap row on `exactPaths`).
  - `[low]` `[reject]` (intent) the parity scenario uses `--restore-descendants`, not the GUI's form — arguments that differ from jj's defaults are what the witness rule asks for; `FilesMatcher` = `root-file:` is shown against the CLI once, each verb in `zanshin-jj` tests.
  - `[low]` `[patch]` (intent) the app discard test shows "foo/a.txt untouched" only through the conflict list — tried: after the exact restore jj's merged tree holds the directory inside the `a.txt` conflict, so `show` lists only `a.txt` and a file-list check cannot see `a.txt/x.txt`; the `resolveList` check ("2-sided conflict including a directory") is the direct reading, and the prefix run fails it (`jj.no_conflicts`). Kept as is.
  - `[low]` `[reject]` (intent) the drag-and-drop preview rows (`drop_actions.rs`, `DropSource::Selection`) still plan with prefix paths — differs only when a picked file became a directory; the fix needs a new schema field on `SelectionDropSource`.
  - `[low]` `[patch]` (intent) "a describe through the title" (P6) has no composer test — added.
  - `[medium]` `[defer]` (intent) the composer's Commit/Split with an edited draft makes no fresh read and can write over a newer, not yet loaded description — pre-existing; criterion 6 names the describe form's Save.
  - `[false]` `[reject]` (intent) a Save under a hint already shown writes without a fresh read — criterion 6 covers a change "unnoticed so far"; the hint is the notice.
  - `[false]` `[reject]` (intent) "last saw" is the draft's base at the first edit, not the opening text — an untouched form follows the description, so the base at the first edit is what the form showed.
  - `[false]` `[reject]` (intent) the I2 guard reads the layout op after `graph.run` returns and may wait for another op; commit of @ has no own witness — the action's reply reaches the main isolate before any layout reply of its op (worker port order), and the `runComposer` continuation is a microtask; commit and split share the one code path the split witness covers.
  - `[low]` `[reject]` (intent) P5's "commit then commit" is neither reproduced nor recorded — not a code defect; recorded in `## Auto Run Result`.
  - `[false]` `[reject]` (intent) I4/I6 witnesses run against the stand-in, not the real worker — they are widget-level defects; the squash plan stand-in was corrected to the worker's rule (T45), as the witness rule asks.
  - `[false]` `[reject]` (intent) T37 changes only the flag's icon — the story's Notes pin the header's Conflict flag to `graph_inspector.dart:2865`, the icon line; `Flag.prompt.md` keeps the label `kind="warn"`.
  - `[low]` `[defer]` (intent) a blank line inside a copied selection is lost — already in `deferred:` (no selectable for empty text); not added twice.
  - `[low]` `[defer]` (intent) the Marionette check is not done — already in `deferred:`; this run may start no background process.
  - `[low]` `[patch]` (intent) the P1 witness cannot tell the short id from an 8-char cut of the key (key == change id in the stand-in) — the test's node gets a unique prefix longer than 8.
  - `[false]` `[reject]` (intent) the plan has no `## Auto Run Result` — it is written at Finalize.
  - `[low]` `[reject]` (blind) drag-and-drop preview with prefix paths — as the intent row above.
  - `[low]` `[patch]` (blind) `_hinted` survives a composer run — `runComposer` clears it with the draft.
  - `[false]` `[reject]` (blind) the composer guard can stay stuck — as the intent row on the I2 guard (port order); a failed layout leaves it until the next landed layout, as Retry gives.
  - `[medium]` `[defer]` (blind) composer Commit/Split has no fresh-read guard — as the intent row above.
  - `[medium]` `[patch]` (blind) the hint is silent for VoiceOver; the DS text says "not announced" and `role="tooltip"` holds a button — `Semantics(liveRegion: true)` on the hint; `Callout.prompt.md` and `Callout.jsx` (`role="status"` when arrowless) updated.
  - `[medium]` `[patch]` (blind) no test that `exactPaths` reaches commit, split, squash or the plan through the worker — same entry as the first row.
  - `[false]` `[reject]` (blind) the exact branch with empty paths has no Rust test — the real-worker squash and commit tests in `graph_actions_test.dart` send `exactPaths: true` with empty paths through the worker and would fail if it matched nothing.
  - `[low]` `[patch]` (blind) under `exact_paths` an entry `""` matches nothing while the docs promise `['']` = everything — one sentence added where the docs promise it.
  - `[low]` `[reject]` (blind) the oracle covers `root-file:` only for restore — as the intent row on the parity scenario.
  - `[low]` `[patch]` (blind) `_SideCell` rebuilds `exactRows(hunk)` for every left cell — searches `view.rows` or `view.hunk.lines`.
  - `[low]` `[reject]` (blind) a short gap read leaves a row that never opens — gaps are bounded by the left line count of the same revision the read uses; a short read needs a stale count, and the fix adds branches.
  - `[low]` `[reject]` (blind) Select All side by side copies only the left side — the intent defines the copy of a selection started on one side; Select All has none, and a rule for it needs event tracking.
  - `[low]` `[patch]` (blind) `_planSquash` opens the form for a change the reloaded layout no longer holds — returns when the key is gone; the wait for the reload and the reselection are the I4/I6 design.
  - `[low]` `[patch]` (blind) rewritten doc lines keep `(Story 10.25)` / `(Story 10.53)` — dropped from those lines.
  - `[low]` `[patch]` (blind) `paths` field docs still say only PREFIXES; two module-doc lines run long — docs mention `exact_paths`, lines rewrapped.
  - `[low]` `[patch]` (edge) `_hinted` not cleared — as the blind row.
  - `[low]` `[reject]` (edge) another writer between the fresh read and the describe — one round trip, the CLI's `jj describe` has the same window; a fix needs a head check through the runner.
  - `[low]` `[reject]` (edge) Select All side by side — as the blind row.
  - `[low]` `[patch]` (edge) `_ComposerState.didUpdateWidget` refills cleared fields with the pre-run description while settling — skipped while `composerSettling`.
  - `[low]` `[patch]` (edge) `_planSquash` with a missing key — as the blind row.
  - `[low]` `[reject]` (edge) drag-and-drop preview with prefix paths — as the intent row.
  - `[low]` `[reject]` (edge) `_gapRows` after a short up-read — as the blind row on short reads.
  - `[medium]` `[patch]` (verification-gap) `exactPaths` for commit, split, squash and the squash plan not verified past the Dart call site — real-worker tests added.
  - `[medium]` `[patch]` (verification-gap) a touched-but-unchanged composer draft dropped on a newer description is untested — test added.
  - `[medium]` `[patch]` (verification-gap) a Save under a reload-shown hint writing at once is untested — test added.

### 2026-12-04 — Review pass (follow-up: witnesses against their tests)
- verdicts: 35 findings — high 0, medium 5, low 21, false 8, maybe-false 1
- findings:
  - `[false]` `[reject]` (edge) the watcher lands the run's own layout before `graph.run` returns, so `_settlingOp` holds the new op — carried: the action's reply reaches the main isolate before any layout reply of its op (worker port order).
  - `[false]` `[reject]` (edge) a failed reload after the run leaves the composer disabled — carried: it stays until the next landed layout, as Retry gives.
  - `[low]` `[reject]` (edge) Cancel, typing or a second Save while Save's fresh read is in flight — one round trip; `graph.run` had the same window before; the fix needs an in-flight guard per key.
  - `[medium]` `[patch]` (edge) `_hinted` outlives its draft (unchanged Save; Cancel) — grouped with the `_hinted` rows below. Cancel keeps the draft, so the hint rightly stays with it; the unchanged Save and the dropped stale draft were real: `save`'s unchanged branch and `draftOf` (when no draft is left) now drop the key from `_hinted`.
  - `[false]` `[reject]` (edge) Load new before the reload lands puts the old description in — the form is then untouched and follows the newer description once its layout lands (`_DescribeFormState.didUpdateWidget`); if the reload failed, the next Save's fresh read raises the hint again.
  - `[low]` `[reject]` (edge) Select All side by side copies only the left side — carried: the intent defines the copy of a selection started on one side.
  - `[low]` `[reject]` (edge) the squash's change missing from the reloaded layout drops the squash silently — the change must leave the graph during one plan read (abandoned by another tool); reporting it needs a new refusal kind.
  - `[low]` `[reject]` (edge) a short gap read leaves arrows that do nothing — carried: needs a stale gap count; the fix adds branches.
  - `[false]` `[reject]` (intent) the fresh read on Save is tested only against the stand-in — `save` compares `details.show(key).change.description` with `InspectorViewModel.description`, which is `_entry.change.description` from the same `details.show` (by commit id); jj resolves a change id as a revset, so the real worker cannot format the two differently.
  - `[false]` `[reject]` (intent) I4's premises (the plan's snapshot op, the reloaded layout carrying it) are shown only by the stand-in — carried: widget-level defects; the squash plan stand-in follows the worker (T45).
  - `[false]` `[reject]` (intent) R5-3's commit arm has no witness — carried: commit and split share the one code path the split witness covers.
  - `[false]` `[reject]` (intent) R5-4 "Save/Commit shall send it" has no witness for the send — the describe witness shows an untouched Save sends nothing because the shown text is the description; the composer's run already built `-m` from the model's `composerFields` (`draftFrom(description)`) before this story, so only its display changed, and that is witnessed.
  - `[medium]` `[defer]` (intent) the composer's Commit/Split makes no fresh read — carried: already in `deferred:`, a decision for Ralph.
  - `[low]` `[reject]` (intent) C2 via `resolveList`, and no test of the unmatched-path warning under `exact_paths` — carried for the `resolveList` check (jj lists only the conflicted `a.txt`); `warn_unmatched` is unchanged and the GUI sends only paths of listed files.
  - `[low]` `[reject]` (intent) the drag-and-drop preview plans with prefix paths — carried: differs only when a picked file became a directory; the fix needs a schema field on `SelectionDropSource`.
  - `[low]` `[patch]` (intent) the `_Actions` stand-in starts a new @ for any split of @, also with `-A`/`-B` — jj keeps @'s change there (`SplitResult.remaining_change_id`: the target's own otherwise); the stand-in now starts a new @ only for a plain split. No witness leaned on that path.
  - `[low]` `[reject]` (intent) the squash is still dropped when its change left the layout — grouped with the edge row above.
  - `[low]` `[reject]` (intent) a blank line inside a copy is lost; the `_startsLeft == null` fallback has no witness — carried: the blank line is in `deferred:`; a selection with no press is Select All (carried row).
  - `[low]` `[patch]` (intent) behaviour changes without a witness: the `!widget.closing` guard in `_ComposerState.didUpdateWidget`, the `graph.reloaded()` wait in `_planSquash`, the dropped `logicalKey == slash` match — the closing guard got a test (below); the reload wait is the I4 change its witness covers; dropping the logical-key match is the I9 fix its `?` witness covers.
  - `[low]` `[patch]` (verification-gap) `graph.reload()` after a Save finds a newer description has no test — added "after a Save showed the hint, Load new puts in the description that Save found"; without the reload: Expected 'theirs', Actual 'about mmmmmmmmmmmm'.
  - `[medium]` `[patch]` (verification-gap) the squash-form guard `widget.squashCommand == null` in `_DescribeFormState.didUpdateWidget` has no test — added "an edited squash form keeps its text when the inspector rebuilds"; without the guard: Expected 'mine', Actual 'A'.
  - `[medium]` `[patch]` (verification-gap) `_hinted` outlives its draft after an unchanged Save or a dropped stale draft — fix as the edge row; witnesses "a Save that changes nothing after the hint drops it …" and "a draft typed back to its prefill after the hint goes, and the hint with it", each Expected false, Actual true without the fix.
  - `[medium]` `[patch]` (blind) `_hinted` survives Cancel, an unchanged Save and `_keptDraft` dropping the draft — as the edge row.
  - `[low]` `[reject]` (blind) a description cleared to empty is lost after the hint — the empty-draft-is-untouched rule predates this story (`draftOf` at the baseline); clearing a whole description while another tool rewrites it is rare, and the fix adds a branch to that rule.
  - `[low]` `[reject]` (blind) the fresh read's `.single` throws `StateError` when the change became divergent meanwhile — another tool must make it divergent between load and Save; handling it needs a new details read or catching an Error, which the lints forbid.
  - `[low]` `[reject]` (blind) `load()` drops the caret and selection of a focused field — only when a newer description lands into an untouched, focused form; the fix adds a focus branch.
  - `[low]` `[reject]` (blind) the settling guard does not cover Discard — the run clears the picks; a Discard in the window needs a new pick and a click before one layout round trip lands; R5-3 names the composer's button and Cmd+Enter.
  - `[low]` `[reject]` (blind) the settling composer shows no disabled reason, and another change's composer is disabled in the window — the window is one layout round trip; the failed-reload part is carried false (above).
  - `[low]` `[patch]` (blind) `_ds_bundle.js` still renders `role: "tooltip"` and the DS log has no entry — the Callout block's comment, its role (`arrow ? "tooltip" : "status"`) and its source hash (`fa670bb52e29`) updated by hand; entry added to the DS readme's log.
  - `[low]` `[patch]` (blind) the DS leaves the inline callout at 290px with the slide-in, and the prompt's hover line follows the inline example — `.zs-callout.no-arrow{width:auto;animation:none}` (as the app's `ZsCallout` draws it), the hover line moved back to the hover bullets, the inline use in its own paragraph.
  - `[low]` `[patch]` (blind) `PathFilter::matcher` has no unit test for its doc promises — added `path_filter_exact_matches_only_the_named_files` (exact file, empty list = everything, `""` = nothing, malformed refused); with the exact arm taken back it panicked at its first `!foo.matches("foo/a.txt")`.
  - `[low]` `[reject]` (blind) no bridge-level or FFI-reader test for `exactPaths` on restore, squash, split — the real-worker app tests run Dart → worker → FFI → jj per verb and were seen red with the flag off; the readers' lines run in every existing request test.
  - `[maybe-false]` `[reject]` (blind) a structural live-region check does not show VoiceOver announces the inserted hint — settling it needs a VoiceOver run on macOS; if true it is low: the sentence is on screen, and the hint is in the Marionette/visual checks deferred to Ralph.
  - `[low]` `[reject]` (blind) the drop preview plans with prefix paths but shows `root-file:` — carried (intent row above).
  - `[false]` `[reject]` (blind) the composer's hint text does not fit the composer — R5-5 fixes this sentence for an edited form, the composer included (R5-4 names both).

## Design Notes

- **I7 is a worker defect, not a string.** The `root:` token is only shown; the worker matches `paths` as prefixes (`PrefixMatcher`), which is the CLI's bare-path meaning and stays the default. The GUI's whole-file pick means `root-file:`, so the verbs get an explicit exact flag; every existing caller keeps prefix semantics. jj-lib's `FilesMatcher` is what `root-file:` evaluates to.
- **I3 text source.** The model is the one source: an untouched field (no kept draft) always shows `draftFrom(description)` of the latest entry; a kept draft remembers the description it was based on (`base`). "Last saw" = the draft's `base`, or the shown description when there is no draft. The hint shows while the latest description differs from that base, or after a Save refused by the fresh read. Save's fresh read uses `details.show(key)` (it snapshots, as `jj describe` does).
- **I2 guard.** Keyed on the layout's `operationId` at the moment the action finished; any later landed layout releases it. Guard only when the action wrote, so a no-op cannot block forever.
- **I4.** `graphLayout` snapshots, so the layout `reloaded()` lands already includes the plan's snapshot op; `_op` then equals it and only a later op closes the form. No new FFI field.
- **ZsCallout.** The DS has no inline hint component; the decision names `ZsCallout` and points at the DS Callout card, so the hint is the Callout's menu material without its arrow, holding the sentence and a quiet button. `RailPreview` stays as is (no refactor).
- **T37.** Only the icon at the cited header line changes; the flag's label keeps `kind="warn"` as `Flag.prompt.md` specifies, and there is no `conflictBg` token.

## Verification

**Commands:**
- `cargo test -p zanshin-jj --test it content_ops::` and the `mutate.rs` unit tests -- expected: pass, including the new exact-path test.
- `cargo test -p zanshin-ffi` -- expected: pass.
- `cargo test -p zanshin-parity --test oracle` -- expected: pass, with the new `root-file:` scenario.
- `cargo clippy -p zanshin-jj -p zanshin-ffi -p zanshin-parity --all-targets -- -D warnings`; `cargo fmt --all --check` -- expected: clean.
- `cargo make codegen` -- expected: generated files committed, no drift.
- `cd packages/zanshin_core && dart test` (the touched worker tests) -- expected: pass.
- `cd packages/zanshin_ui && flutter test` -- expected: pass.
- `cd app && flutter test test/features/graph/` -- expected: pass.
- `cargo make --allow-private test-dart-analyze` (app), `test-core-analyze`, `test-ui-analyze`, and `dart format --set-exit-if-changed` on each touched package -- expected: clean.

**Manual checks (if no CLI):**
- Marionette copy check and catalogue look are deferred to Ralph (frontmatter `deferred:`).

**Results (2026-12-04):**
- `cargo test -p zanshin-jj` -- pass: 471 unit, 1621 integration (1 ignored, as before).
- `cargo test -p zanshin-ffi` -- pass: 248 unit, 421 integration.
- `cargo test -p zanshin-parity --test oracle` -- pass: 612. The first full run failed `every_scenario_has_a_test` (left 533, right 532) until the pinned count was raised for the new scenario.
- `cargo clippy -p zanshin-jj -p zanshin-ffi -p zanshin-parity --all-targets -- -D warnings` -- clean, after fixing `disallowed_names` and `ref_option` in `content_ops.rs`.
- `cargo fmt --all --check` -- clean, after `cargo fmt --all`.
- `cargo make --allow-private codegen` -- ran; the working tree is the same before and after (no drift).
- `cargo make --allow-private test-core` (`packages/zanshin_core`, with the pinned environment; a bare `dart test` lacks it) -- pass: 1248.
- `cd packages/zanshin_ui && flutter test` -- pass: 531.
- `cd app && flutter test test/features/graph/` -- pass: 1437 (3 skipped). Full `cd app && flutter test` -- pass: 3157 (32 skipped).
- `cargo make --allow-private test-dart-analyze`, `test-core-analyze`, `test-ui-analyze` -- 0 findings each.
- `dart format --set-exit-if-changed` on `app`, `packages/zanshin_core`, `packages/zanshin_ui` -- clean.
- Not run, by the gate rule: `cargo make test`, `test-full`, `coverage`.

**Witnesses** (each seen failing without its change; where the test came after the change, the change was taken back for one run):
- I7, `content_ops::restore_of_an_exact_path_leaves_the_paths_below_it_alone` -- panicked "foo/a.txt stays in B" (then "foo/ with foo/a.txt stays in B"). `restore_of_a_prefix_path_also_restores_the_paths_below_it` is its prefix-default companion (green on both sides).
- I7, `commit::commit_of_an_exact_path_leaves_the_paths_below_it_in_the_new_at` -- "only the file b.txt is committed", left `["a.txt", "b.txt/x.txt"]`, right `["a.txt"]`.
- I7, `squash_split::squash_of_an_exact_path_leaves_the_paths_below_it_in_the_source` -- "only the deletion of the file d moves into C", left had `d/x.txt`.
- I7, `squash_split::split_of_an_exact_path_leaves_the_paths_below_it_in_the_remaining_part` -- "only the deletion of the file d is selected", left had `d/x.txt`.
- I7 parity, `restore_exact_file_keeps_paths_below_it` (with `exact` false on the Zanshin side) -- UNEXPECTED conflicts: zanshin `<none>`, cli `D`; UNEXPECTED trees for D.
- I7 app, `RepoGraphActions … discarding the whole file a.txt, now a directory in @, keeps a.txt/x.txt (root-file:)` -- Expected `'jj restore root-file:a.txt'`, Actual `'jj restore root:a.txt'`; with `exactPaths` false: `ZanshinFfiException(jj.no_conflicts …)`.
- T32, `Story 10.25: commit and split, an empty summary as -m '', paths as root-file: filesets`, `Story 10.53: discard is jj restore — root-file: paths …` and the `root:` expectations in `graph_inspector_test.dart`, `graph_drag_test.dart`, `graph_toasts_test.dart` -- expected `root-file:`, got `root:`.
- I1, the 110 % unified copy test -- lines joined with no `\n`. The held-drag side-by-side test -- right text mixed in. "side by side, a drag starting in a right cell over several rows copies only the right lines, one per line" -- got `'.\nold 3…'` with a fragment-only side check, interleaved sides before the fix.
- I8, "a whitespace gap opened before the diff changes shows closed in the new diff" -- found 0 "21 more lines…".
- T13, the empty gap read -- 0 "31 unchanged lines"; the short read -- 0 "21 unchanged lines".
- I5, "while another file's diff loads, Viewed is disabled: a click marks nothing" -- Expected false, Actual true.
- N3, "side by side, a right-click on either half of a line a gap opened gives the menu its number" -- Expected `[5, 5]`, Actual `[33, 5]`.
- I3, "an open, untouched describe form shows a newer description; Save sends nothing for it" -- Expected 'newer', Actual 'about mmmmmmmmmmmm'. "an edited describe form keeps its text under the callout; Load new puts the newest in" -- callout `arrow` Expected false, Actual true. "a Save over a description changed unnoticed writes nothing and shows the hint; a second Save writes" -- Expected empty, Actual `[GraphDescribe]`; the fresh read: `shows` lacked the bare key. "an untouched composer shows a newer description; an edited one keeps its text under the hint" -- Expected 'wip', Actual ''.
- I2, "after a split of @ the composer stays disabled until the layout with the new working copy lands" -- `onPressed` Expected null, Actual Closure.
- I4, "the plan's own snapshot operation leaves the squash form open; a later operation closes it" -- the summary finder found 0 widgets (line 5336).
- I6, "the selection moving during the plan: the squash's change is selected again and its form opens" -- Expected 'mmmmmmmmmmmm', Actual 'wwwwwwwwwwww'.
- P1, the describe footer and tooltip test -- footer text `jj describe mmmmmmmm -m S -m D` not found.
- I9, "? (Shift + slash) does not focus the field" -- Expected false, Actual true.
- T37, "a conflicted change shows the Conflict flag in the warn colours, its icon in the conflict colour" and the Story 10.51 file/folder glyph test -- Expected the conflict colour, Actual the warn colour (lines 2193, 4924, 4963).
- T44/T45 (stand-ins) -- no witness of their own; they are what the I2, I4 and I6 witnesses lean on, and those were seen red against them.
- `ZsCallout` -- a new component; `zs_callout_test.dart` cannot run without it.
- "a Save whose description did not change writes at once" -- guards the Never rule (no behaviour change), green before and after.

**Review fixes (2026-12-04, second pass):**
- `runComposer` also drops the key from `_hinted`. Witness: "a composer run drops the describe hint with the draft: the form opens again without it" -- `describedMeanwhile` Expected false, Actual true.
- `_ComposerState.didUpdateWidget` loads nothing while `composerSettling`. Witness: "after a split of @ the composer fields stay as the run left them until the new layout lands" -- Expected empty, Actual 'wip'.
- `_planSquash` stops when the reloaded layout lacks the change. Witness: "the change leaving the layout during the plan: no form, the selection is not moved to it" -- Expected null, Actual 'mmmmmmmmmmmm'.
- `_DescriptionChangedHint` is a `Semantics(liveRegion: true)`. Witness: the live-region assertion added to "a Save over a description changed unnoticed …" -- found 0 ancestors (line 2007). DS: `Callout.jsx` uses `role="status"` when `arrow` is false; `Callout.prompt.md` gives the inline use's keyboard and VoiceOver line.
- `_SideCell` searches `view.rows` or `view.hunk.lines` instead of rebuilding `exactRows(hunk)` per cell: no behaviour change, no witness.
- Real-worker exact-path tests in `graph_actions_test.dart` (a.txt turned into a.txt/x.txt), each seen failing with `exactPaths: false` at its call site: commit -- Expected `['a.txt/x.txt']`, Actual `[]`; split -- `jj.revset_resolution_error` (the rest is gone: everything was selected); squash -- the working copy is a new change (the source was emptied); squashPlan -- Expected null, Actual 'parent text\n'. The asked-for direct check that a.txt/x.txt is among @'s files after the discard is not added: jj's merged tree shows only the conflicted `a.txt` (its directory side is inside the conflict), so `show` lists `['a.txt']`; the `resolveList` check ("2-sided conflict including a directory") already pins it.
- I3 tests with no behaviour change (green on the code as it was): "a composer draft typed back to its prefill is dropped when the description changes", "an edited describe form whose hint already shows writes at the first Save", "describing @ through its title: the open, untouched composer shows the new description".
- P1: `_layout` takes `mutablePrefix`; the footer test gives m a 10-character prefix and expects `jj describe mmmmmmmmmm -m S -m D`. Witness: with an 8-character cut of the key as `shortId` -- footer text not found (line 1775).
- Docs: story references dropped from the three rewritten `graph_actions.dart` doc lines; `CommitOptions`/`SquashOptions`/`SplitOptions.paths` name `exact_paths`; the two module docs rewrapped; `Repo::restore`, `RepoHandle.restore` and both module docs say that under `exact_paths` `""` names no file and matches nothing. `envelope.fbs` already had an `exact_paths` line under each `paths` line and is unchanged, so no codegen.
- Checks: `flutter test` on `graph_inspector_test.dart`, `graph_actions_test.dart`, `inspector_diff_view_test.dart` -- 449 passed (2 skipped); `test-dart-analyze` and `test-core-analyze` -- 0 findings; `dart format --set-exit-if-changed` (app lib and graph tests) -- clean; `cargo fmt --all --check` -- clean; `cargo clippy -p zanshin-jj --all-targets -- -D warnings` -- clean.
- I3 error case, "a Save whose fresh read is refused writes nothing and reports the refusal as the describe" -- with `graph.reportRefusal` taken back: Expected `<Instance of 'GraphDescribe'>`, Actual `<null>`.

**Re-run after the review patches (step 4, 2026-12-04):**
- `cargo fmt --all --check`, `cargo clippy -p zanshin-jj -p zanshin-ffi -p zanshin-parity --all-targets -- -D warnings` -- clean. `cargo test -p zanshin-jj --doc` -- ok. (Rust changed in doc comments only after the step-3 run of the suites and the oracle.)
- `cd app && flutter test test/features/graph/` -- 1448 passed (3 skipped).
- `test-dart-analyze`, `test-core-analyze` -- 0 findings. `dart format --set-exit-if-changed` on app, zanshin_core, zanshin_ui -- 0 changed. `zanshin_ui` unchanged since its 531-pass run.

**Re-run by the orchestrating run (step 3, 2026-12-04):**
- `cargo fmt --all --check`, `cargo clippy -p zanshin-jj -p zanshin-ffi -p zanshin-parity --all-targets -- -D warnings` -- clean.
- `cargo test -p zanshin-jj --test it` -- 1621 passed (1 ignored). `cargo test -p zanshin-ffi` -- 248 + 421 passed.
- `cargo test -p zanshin-parity --test oracle` -- 612 passed.
- `cd app && flutter test test/features/graph/` -- one failure, "a describe through the handle fires exactly one more layout request" (`graph_actions_test.dart`, real watcher, untouched by this story, from Story 10.5); it ran while the Rust suites loaded the machine. Passed alone and in a re-run of the whole `graph_actions_test.dart` (64 passed). `graph_inspector_test.dart` after the added test -- 252 passed.
- `cd packages/zanshin_ui && flutter test` -- 531 passed.
- `cargo make --allow-private test-core` -- 1248 passed.
- `test-dart-analyze`, `test-core-analyze`, `test-ui-analyze` -- 0 findings. `dart format --set-exit-if-changed` on app, zanshin_core, zanshin_ui -- 0 changed.

**Follow-up review pass (2026-12-04): witnesses read against their tests.** Every listed witness can fail on its change (the verification-gap lens read each one). Changes of behaviour that had no witness, and the fixes of this pass, each with the failure seen when its change was taken back:
- `save`'s unchanged branch and `draftOf` drop the key from `_hinted`. Witnesses: "a Save that changes nothing after the hint drops it: the form opens again without it" -- `describedMeanwhile` Expected false, Actual true (line 2062); "a draft typed back to its prefill after the hint goes, and the hint with it" -- Expected false, Actual true (line 2082).
- `graph.reload()` after a Save finds a newer description (story change, no witness before). Witness: "after a Save showed the hint, Load new puts in the description that Save found" -- Expected 'theirs', Actual 'about mmmmmmmmmmmm'.
- `widget.squashCommand == null` in `_DescribeFormState.didUpdateWidget` (story change, no witness before). Witness: "an edited squash form keeps its text when the inspector rebuilds" -- Expected 'mine', Actual 'A'.
- `!widget.closing` in `_ComposerState.didUpdateWidget` (story change, no witness before). Witness: "an untouched composer that fades out keeps its fields when the description changes" -- Expected 'about mmmmmmmmmmmm', Actual 'newer'.
- `PathFilter::matcher` (story change, witnessed only through the verbs). Unit test `mutate::tests::path_filter_exact_matches_only_the_named_files` -- with the exact arm taken back it panicked at `!foo.matches("foo/a.txt")`.
- The `_Actions` stand-in starts a new @ only for a plain split of @, not with `-A`/`-B`: a stand-in correction, no test uses that path, no witness.
- DS: `_ds_bundle.js` Callout block (comment, role, source hash), `surfaces.css` `.zs-callout.no-arrow`, `Callout.prompt.md`, readme log entry: documents only, no witness.
- Checks: `cargo fmt --all --check` -- clean (after `cargo fmt --all`); `cargo clippy -p zanshin-jj --all-targets -- -D warnings` -- clean (after `expect_err`); `cargo test -p zanshin-jj --lib` -- 472 passed; `cd app && flutter test test/features/graph/` -- 1453 passed (3 skipped); `cargo make --allow-private test-dart-analyze` -- 0 findings; `dart format --set-exit-if-changed` on the two touched app files -- 0 changed. Not run, by the gate rule: `cargo make test`, `test-full`, `coverage`.

## Auto Run Result

Status: built

**Summary.** Every finding of Story 14.5 reproduced and is fixed, each with a test seen failing without its fix (the Witnesses list above). Whole-file picks now show `root-file:<path>` and the worker matches exactly that file: a new `exact_paths` option on commit, split, squash, the squash plan and restore (`zanshin-jj` → `envelope.fbs` → FFI → `RepoHandle.exactPaths`), off by default so every other caller keeps the prefix meaning, with a parity scenario against `jj restore root-file:`. In the inspector: copied diff lines keep their line breaks and side by side copy only the side the drag started on; the composer stays disabled until the layout after its run lands; the describe form and the composer follow a newer description while untouched, keep an edited text under an arrowless `ZsCallout` "The description changed since you opened this." with "Load new", and Save reads the description fresh first and writes nothing (showing the hint) when it changed unnoticed; the squash form opens after the plan's own snapshot operation and on the change the squash was started on; Viewed is off while another file's diff stands in; opened whitespace gaps reset with the diff; `?` no longer opens the search; the left side-by-side line menu of a gap line carries its number; an empty gap read keeps the gap closed and a short one counts only the lines shown; the describe footer names the short id; conflict glyphs and the header flag's icon use `colors.conflict`. The inspector test stand-ins share one operation counter, report a new working copy after commit/split, and hold the squash plan and write its snapshot operation.

**Findings that did not reproduce as stated.** P5's "commit, then commit" (I2): in the real app a commit of `@` moves the selection to the new `@`, which the old layout does not hold, so the inspector shows its frozen panel until the layout lands; the reachable case is the split of `@` P5 names, which reproduced and is the I2 witness. The guard covers both.

**Files changed.**
- `crates/zanshin-jj/src/{mutate,commit,squash_split,repo,drop_actions}.rs` -- `PathFilter` (prefix or `FilesMatcher`), `exact_paths` on the options and `Repo::restore`.
- `schemas/envelope.fbs`, `crates/zanshin-ffi/src/{commit,repo,squash_split,envelope_generated}.rs`, `packages/zanshin_core/lib/src/{ffi,worker}/…` -- the `exact_paths` field through the wire, the readers and `RepoHandle`/worker commands (codegen output included).
- `crates/zanshin-jj/tests/it/*`, `crates/zanshin-ffi/tests/it/*`, `crates/zanshin-parity/tests/oracle/{scenarios,main}.rs` -- exact-path tests per verb, call sites of the new `restore` argument, the `root-file:` parity scenario (count 533).
- `app/lib/src/features/graph/graph_actions.dart`, `graph_source.dart` -- `root-file:` commands and `exactPaths: true`.
- `app/lib/src/features/graph/graph_inspector.dart`, `graph_view_model.dart` -- I2, I3, I4, I5, I6, P1, T37 (header icon), `reportRefusal`.
- `app/lib/src/features/graph/diff_selection_scope.dart`, `inspector_diff_view.dart`, `inspector_diff_hunk.dart`, `inspector_flat_button.dart`, `inspector_file_row.dart`, `inspector_folder_row.dart`, `graph_search_shortcuts.dart` -- I1, I8, T13, I5, N3, T37, I9.
- `packages/zanshin_ui/lib/src/materials/zs_callout.dart` (+ export, test) -- `ZsCallout`.
- `app/lib/l10n/*` -- the hint and "Load new" strings.
- `_bmad-output/implementation-artifacts/design_system/components/surfaces/{Callout.jsx,Callout.prompt.md,surfaces.card.html}` -- the inline, arrowless callout with an action (repo only, not published).
- `app/test/features/graph/{graph_inspector,graph_actions,graph_drag,graph_toasts,graph_search_field,inspector_diff_view}_test.dart` -- witnesses, corrected stand-ins, `root-file:` expectations.

**Review.** 41 findings (thorough: blind, edge case, verification gap, intent alignment): 0 high, 8 medium, 25 low, 8 false. Patched: 4 medium entries (exact-path verbs and squash plan through the real worker; VoiceOver live region and the DS Callout role/text; a touched-but-unchanged composer draft; a Save under a shown hint) and 8 low (hint cleared by a composer run, no refill while settling, squash form for a vanished change, `_SideCell` lookup cost, the P1 witness's prefix, a P6 composer test, story references in rewritten doc lines, `paths`/`""` docs). Deferred: the composer's Commit/Split without a fresh read (medium, pre-existing; question for Ralph); the blank-line copy limit and the Marionette check were already deferred. Rejected, with reasons in the triage log: drag-and-drop preview rows with prefix paths, parity scenarios for commit/split/squash, Select All side by side, short up-reads, the read/write window of Save, the P5 record (above), and the 8 false findings. The direct `a.txt/x.txt` file-list check could not be added (jj lists only the conflicted `a.txt`); the `resolveList` check stays.

**Follow-up review recommended:** true after the first pass (patched: 4 medium, 8 low). Unverified risk then: the review patches themselves — the `composerSettling` skip in `_ComposerState.didUpdateWidget`, the early return in `_planSquash`, and the hint's live region — were checked by their own tests only, not by a review lens.

**Follow-up review pass (2026-12-04).** Focus: the Witnesses against the tests they name. All four lenses ran; 35 findings: 0 high, 5 medium, 21 low, 8 false, 1 maybe-false. No listed witness was found that cannot fail on its change. Patched: 2 medium entries (`_hinted` outliving its draft after an unchanged Save or a dropped stale draft, now cleared in `save` and `draftOf`; a witness for the squash form's `squashCommand` guard) and 6 low (witnesses for Save's `graph.reload()` and the composer's `closing` guard, a `PathFilter::matcher` unit test, the `_Actions` stand-in no longer starting a new @ for a split with `-A`/`-B`, the DS bundle's Callout block and log entry, the inline callout's width and slide-in in the DS). Deferred: nothing new; the composer's missing fresh read stays deferred (carried). Rejected with reasons in the triage log: an in-flight Save, Load new before the reload lands, a squash whose change left the layout, a cleared description after the hint, `StateError` on a divergent fresh read, the caret after `load()`, Discard while settling, the missing disabled reason while settling, bridge-level `exactPaths` tests, the VoiceOver live-region check (maybe-false), the composer hint's wording, and the carried rows. Follow-up review recommended: false (no high patched).
- Files changed in this pass: `app/lib/src/features/graph/graph_inspector.dart` (`_hinted` cleanup); `app/test/features/graph/graph_inspector_test.dart` (five tests, the `_Actions` split rule); `crates/zanshin-jj/src/mutate.rs` (unit test); `_bmad-output/implementation-artifacts/design_system/{_ds_bundle.js,readme.md,components/surfaces/surfaces.css,components/surfaces/Callout.prompt.md}`.
- Verification of this pass: see "Follow-up review pass" under Verification (clippy/fmt clean, `zanshin-jj` lib 472, app graph folder 1453, analyze 0 findings, format clean).

**Verification.** Targeted checks only, by the gate rule (see Verification above): `zanshin-jj` 1621 integration + unit, `zanshin-ffi` 248 + 421, the parity oracle 612, `zanshin_core` 1248, `zanshin_ui` 531, the app graph folder 1448 (3 skipped), clippy/fmt clean, analyze 0 findings for app, core and ui, `dart format` clean. Not run: `cargo make test`, `test-full`, `coverage` (the loop's final gate).

**Residual risks.** Coverage of the new Rust lines is checked only by the loop's final gate. One pre-existing real-watcher test ("a describe through the handle fires exactly one more layout request") failed once under parallel load and passed on re-run (deferred). The Marionette copy check and the catalogue look of the callout are Ralph's (deferred).
