---
title: 'Story 14.19 closing run: the delete sheet keeps the flyout, Redo reads its target beyond the page'
type: bugfix
ticket: ''
created: '2026-12-06'
status: built
baseline_revision: 'd3e892e633d81315625740eb274ed0a631258da6'
route: oneshot
route_source: auto
risk: low
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context: []
warnings: []
deferred: []
---

<intent-contract>

## Intent

**Problem:** Story 14.19 deferred two items. (1) The delete sheet (Delete… of a bookmark or tag with a tracked remote) is shown by `RefDeleteHost` through an `OverlayPortal` from the graph slot (`app/lib/src/features/home/project_graph_host.dart:92`), outside `_Flyout`'s `ZsOverlayTapGroup` (`app/lib/src/features/shell/shell_panels.dart`). Opened from the Bookmarks flyout, a tap in the sheet is outside the rail's tap group, so `closeFlyout` runs behind the sheet. (2) `UndoTimelineModel._readBeyondPage` reads only an undo head's target and its parent by id; `redoTarget` falls back to the head when a redo head's target (an undo-operation), that target's parent, or the operation a redo parent restored lies beyond the 50 loaded rows, so Redo names the wrong operation or stays disabled.

**Approach:** (1) The shell gives the graph slot the rail group as its `ZsOverlayTapGroup` (`_GraphLayer` in `floating_shell.dart`), and `RefDeleteHost` puts its sheet inside a `ZsOverlayTapRegion`. The graph itself gets no `TapRegion`, so a tap on the graph still closes the flyout; the sheet is modal (it covers the window), so a tap in it never means "outside the flyout". (2) `_readBeyondPage` also walks jj redo's chain (`cli/src/commands/redo.rs` @ v0.47.1): the redo head's target, that target's parent, and the operation a redo parent restored, reading each one the page lacks by id; `redoTarget` then finds them through `_byId` as `undoTarget` does.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Change Story 14.19's code only as far as an item needs. No new widget, no new parameter on `RefDeleteHost` or `ProjectGraphHost`.

</intent-contract>

## Implementation Notes

Oneshot: two small fixes (about 25 production lines in three files) plus one widget test each.

- Item 1 files: `app/lib/src/features/shell/floating_shell.dart` (`_GraphLayer`: wrap `graph` in `ZsOverlayTapGroup(groupId: view.railGroup)`), `app/lib/src/features/bookmarks/ref_delete_flow.dart` (`_RefDeleteHostState.build`: the sheet inside `ZsOverlayTapRegion`). Witness: extend the flyout test in `app/test/features/bookmarks/list_rail_item_test.dart` ("in the flyout (1000 px, inspector open) …") with the graph slot as `RefDeleteHost(flow: rig.deletes, …)`, open Delete… of a tracked bookmark from the row menu, tap in the sheet, expect `shell.flyoutOpen` true.
- Item 2 file: `app/lib/src/features/undo_timeline/undo_timeline_model.dart` (`_readBeyondPage`, `redoTarget` doc). Witness: a widget test in `app/test/features/undo_timeline/undo_timeline_rail_item_test.dart` beside "a CLI undo whose target lies beyond the 50 loaded rows": a CLI redo head whose target undo, its parent and (second log) that parent's restored operation lie beyond row 50; Redo is enabled and `redoOperation` gets the right operation.

### Implementation log

- Item 1 verified real: without the fix the witness fails at "a tap in the delete sheet is inside the flyout". Fixed in 44cc423b10f11ceeac4d73f86b9df0866c60a316 (`floating_shell.dart` `_GraphLayer`, `ref_delete_flow.dart`). The group reaches every `ZsOverlayTapRegion` hosted from the graph slot (graph menus and popovers too); those open only after a tap on the graph has closed the flyout, or from the keyboard, where keeping the flyout is harmless.
- Surprise while writing the witness: the row menu's Delete… runs after the menu's exit, and a menu still in its exit consumes outside taps, so the test waits for the exit before it taps in the sheet. Not changed (outside the items).
- Item 2 verified real: the witness fails at "jj has something to redo" (Redo disabled). Fixed in e33ca3e1263a9b4363054aa20bb1705eb8f885c7: `_readBeyondPage` walks both chains through a new top-level `_followTargets` (split out for the analyzer's cognitive-complexity limit), `_restoredId` moved top-level.
- Stand-in corrected: `undo_timeline_model_test.dart` "an undo head whose target lies beyond the page…" built `undoAgain` with parent op 101, an id in no log; a real head's parent is the operation below it, so it now names `opId(1)`. With the old fixture the new redo walk's lookup of that parent failed and dropped the whole read.

## Review Triage Log

### 2026-12-06 — Review pass
- verdicts: 24 findings — high 0, medium 0, low 14, false 10, maybe-false 0
- findings:
  - `[low]` `[patch]` (blind) The rail group covers every overlay opened from the graph slot, not only the delete sheet; the comment claims otherwise — real but reached only when a graph overlay opens without a graph tap (keyboard) while the flyout is open; then a tap in it keeps the flyout, which is harmless. The narrow alternative needs a new parameter path into `RefDeleteHost`. Patched the comment in `floating_shell.dart` to state the real scope; scope kept.
  - `[low]` `[reject]` (blind) A failed redo-chain read discards the undo-chain reads — real only when a read by id of an existing operation fails (abandoned op, I/O); rare, and keeping the two reads apart adds a second try and partial-clear logic. The fixture change was a stand-in correction (op 101 existed in no log).
  - `[low]` `[patch]` (blind) `redoTarget`'s doc says Redo falls back to the head while a redo parent's restored operation is missing; the code takes the redo parent — doc corrected to name each stand-in.
  - `[low]` `[patch]` (blind) The warning still says "reading the undo target failed" — now "reading the undo or redo target failed".
  - `[false]` `[reject]` (blind) No model-level tests for the redo chain, the in-flight fallback or a failed read — the redo walk and the undo walk share `_readBeyondPage`'s once-per-head guard, failure path and dispose path, which the model tests cover; the three widget tests read the control for each chain shape.
  - `[low]` `[patch]` (blind) Two scenarios in one `testWidgets` — split into one named test per chain shape.
  - `[low]` `[patch]` (blind) The `RefDeleteHost` comment assumes the flyout opened the sheet — reworded to the group above the host.
  - `[false]` `[reject]` (blind) Fixed-timing pumps are fragile; the "Only here" tap is never shown to land — the pumps follow the file's style, and the test asserts the menu is gone and the sheet shown before tapping, so a timing change fails at a named assertion; any tap in the sheet is the defect's trigger, whatever it selects.
  - `[low]` `[reject]` (blind) The jj citations near the edited lines say v0.46.0, the pin is v0.47.1 — `cli/src/commands/redo.rs` at v0.47.1 was read for this run and has the same chain; the citation lines were not edited (pre-existing, surgical-change rule).
  - `[low]` `[reject]` (edge) Redo-chain failure drops undo reads — same as the blind row above.
  - `[low]` `[patch]` (edge) Graph-slot overlays join the rail group — same group as the first row; comment patched, scope kept.
  - `[low]` `[patch]` (edge) Redo names the redo parent, not the head the doc says — same as the doc row; doc corrected.
  - `[low]` `[patch]` (verification-gap) The graph-tap check cannot see a graph inside the rail group: the stand-in graph took no hits and the tap at x 600 hit the inspector column — stand-in now a transparent `ColoredBox`, tap beside the flyout; seen red with a `TapRegion(railGroup)` around the graph.
  - `[low]` `[patch]` (verification-gap) No test for an undo head whose parent redid an operation beyond the page — added "a CLI undo over a redo of 65 …", red against the baseline model.
  - `[low]` `[patch]` (verification-gap, other) Stale warning text — same as the blind row; patched.
  - `[low]` `[patch]` (verification-gap, other) Graph overlays join the rail group — same group as the first row; comment patched.
  - `[false]` `[reject]` (intent-alignment) The fix's scope is wider than the defect — the intent allows any scope that keeps a graph tap closing the flyout; that is now proven by the patched graph tap.
  - `[false]` `[reject]` (intent-alignment) The test does not cover the wider scope — the overlays' behaviour inside a group is `ZsOverlayTapRegion`'s, covered by `zs_overlay_tap_group_test.dart`; this run adds no new behaviour to them.
  - `[false]` `[reject]` (intent-alignment) The test reads `shell.flyoutOpen`, not the rendered flyout — `flyoutOpen` is what `ShellPanels` renders from, and the Story 14.19 tests read it the same way.
  - `[false]` `[reject]` (intent-alignment) Item 2 reads more hops than "the redo target and its parent" — the extra hop is jj redo's own chain (`redo.rs` @ v0.47.1); matching the CLI is in the intent.
  - `[false]` `[reject]` (intent-alignment) The fixture change couples the chains — the fixture named a parent in no log, which a jj log cannot hold; the coupling itself is the rejected low row above.
  - `[false]` `[reject]` (intent-alignment) Doc and code disagree — duplicate of the doc row; patched there.
  - `[false]` `[reject]` (intent-alignment) The test reads the fake's recorded call, not what the control shows — the control's tooltip is always `jj redo`; the operation Redo names exists only in the call it makes, which is the control's output.
  - `[false]` `[reject]` (intent-alignment) No `## Auto Run Result` yet — written at finalize.

## Verification

**Witnesses:**
- `list_rail_item_test.dart` "in the flyout (1000 px, inspector open) the row menu, the delete and rename sheets keep it open; the graph closes it": without the fix, `expect(shell.flyoutOpen, isTrue, reason: 'a tap in the delete sheet is inside the flyout')` failed (Expected: true, Actual: false).
- The same flyout test, its graph tap (review patch V1): with the graph slot temporarily wrapped in `TapRegion(groupId: view.railGroup)`, `expect(shell.flyoutOpen, isFalse, reason: 'a tap on the graph still closes it')` failed (Expected: false, Actual: true); the stand-in graph is now hit-testable (a transparent `ColoredBox`, as `GraphView` takes hits) and the tap lands in the graph's own column.
- `undo_timeline_rail_item_test.dart`, three tests, each run against the baseline `undo_timeline_model.dart` (the fix taken back for one run):
  - "a CLI redo of the undo 60, beyond the 50 loaded rows: Redo restores 60's parent, read by id": `expect(_buttonOf(tester, 'undo-timeline-redo').onPressed, isNotNull, reason: 'jj has something to redo')` failed (Actual: null). (Seen red test-first, too, before the fix was written.)
  - "a CLI redo of the undo 60 whose parent redid 65, all beyond the 50 loaded rows: Redo restores 65": the same assertion failed (Actual: null).
  - "a CLI undo over a redo of 65, beyond the 50 loaded rows: Redo restores 65, read by id" (review patch V2): `expect(actions.redone.single.$2.command, expected)` failed (Expected: 'jj describe -m farther', Actual: 'redo: restore to operation …').

**Checks run:**
- `flutter test test/features/bookmarks/ test/features/undo_timeline/ test/features/home/ test/features/shell/ test/features/graph/` (app): 1927 passed, 3 skipped (after the review patches); `flutter test test/features/undo_timeline/ test/features/bookmarks/list_rail_item_test.dart`: 117 passed after the last edit.
- `cargo make --allow-private test-dart-analyze`: 0 findings (after fixing analyzer findings in `undo_timeline_model.dart` and one quote style in the test).
- `dart format --set-exit-if-changed lib test` (app): exit 0.
- No Rust, FFI or schema change: no cargo, codegen or oracle runs needed. `packages/zanshin_ui` got a temporary debug print while diagnosing the test, removed before any commit (no diff there).

**Commands:**
- `cd app && flutter test test/features/bookmarks/list_rail_item_test.dart test/features/undo_timeline/ test/features/home/ test/features/shell/` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` -- expected: no findings
- `cd app && dart format --set-exit-if-changed lib test` -- expected: exit 0

## Auto Run Result

Status: built

**Items:**
1. Fixed — 44cc423b10f11ceeac4d73f86b9df0866c60a316 (review fixes in b8c4793c5dcbaf2f126e3bee829863674bdf64a0). A tap in the delete sheet opened from the Bookmarks flyout no longer closes the flyout: the shell gives the graph slot the rail group as its `ZsOverlayTapGroup`, and `RefDeleteHost` puts the sheet in a `ZsOverlayTapRegion`. A tap on the graph still closes the flyout.
2. Fixed — e33ca3e1263a9b4363054aa20bb1705eb8f885c7 (review fixes in b8c4793c5dcbaf2f126e3bee829863674bdf64a0). `_readBeyondPage` now follows jj redo's chain as well as jj undo's: the redo target, its parent, and the operation a redo parent restored, each read by id when beyond the 50 loaded rows. Redo is enabled and names the operation jj redo restores.

**Files changed:**
- `app/lib/src/features/shell/floating_shell.dart` — the graph slot gets the rail group as its overlay tap group.
- `app/lib/src/features/bookmarks/ref_delete_flow.dart` — the delete sheet joins that group.
- `app/lib/src/features/undo_timeline/undo_timeline_model.dart` — the read by id follows the redo chain (`_followTargets`, `_restoredId`); doc and warning text.
- `app/test/features/bookmarks/list_rail_item_test.dart` — the flyout test opens Delete… from the row menu and taps in the sheet; hit-testable graph stand-in, graph tap in the graph's column.
- `app/test/features/undo_timeline/undo_timeline_rail_item_test.dart` — three redo-beyond-page tests.
- `app/test/features/undo_timeline/undo_timeline_model_test.dart` — fixture correction (a head's parent is the operation below it).

**Review:** 24 findings (low 14, false 10). Patched: the graph-slot and `RefDeleteHost` comments, `redoTarget`'s doc, the warning text, the split redo tests, a hit-testable graph stand-in, and a test for an undo head over a redo. Rejected (reasons in the triage log): the wider rail-group scope kept (keyboard-only reach, harmless; the narrow fix needs a new parameter path); a failed redo-chain read dropping the undo reads (rare, needs extra branches); more model-level tests; fixed-timing pumps; stale v0.46.0 citations on unedited lines (v0.47.1 checked, same logic); the intent-alignment divergences. Nothing deferred.

**Follow-up review recommended:** false (patched: 0 high, 0 medium, 7 low entries).

**Verification:** see `## Verification` — the targeted `flutter test` runs, the analyze step (0 findings) and `dart format` (exit 0) all pass; each witness was seen red without its change.

**Residual risks:** While the flyout is open, an overlay opened from the graph by keyboard counts as inside the flyout. An operation that a redo restored and that was later abandoned makes the read by id fail; the head then stands in for Undo too, until the next read of the log.
