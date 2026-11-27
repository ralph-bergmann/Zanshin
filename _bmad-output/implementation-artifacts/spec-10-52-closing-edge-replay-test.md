---
title: 'Story 10.52 closing run — a test for the side-by-side edge replay after a sideways scroll'
type: 'chore'
created: '2026-11-27'
status: 'done'
baseline_revision: 'cac03e5b304e8204449a886fee6a70f43f7876a1'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/project-context.md'
warnings: []
deferred: []
---

<intent-contract>

## Intent

**Problem:** Story 10.52 deferred item 1: no test reaches the path the `DiffSelectionScope.textScroll` shift protects. Side by side, a sideways scroll moves each cell's text but not the row; Flutter's `StaticSelectionContainerDelegate.ensureChildUpdated` then replays the stored start edge to a cell that has not had it yet, at a global point. Without the shift that point names a different character, but every existing test passes with `textScroll: null`, because their drags reach the next cell before any sideways scroll.

**Approach:** Verified real: the replay to a not-yet-updated cell runs on the first end-edge dispatch to that cell, and after a sideways scroll by d the right cell's paragraph box reaches d points further left, over the press point. Add one widget test that presses in row 2's left text, starts the drag inside that cell, scrolls sideways far enough that row 2's right text lies under the press point, then drags down to row 4 and copies; row 2's right text must be copied whole. The test must fail with `textScroll: null`. No production change.

## Boundaries & Constraints

**Always:** the test runs side by side under `TargetPlatformVariant.only(TargetPlatform.macOS)` (⌘C copy, as the group's other copy tests); it asserts its own precondition (after the scroll, row 2's right text starts left of the press point), so it cannot silently stop discriminating; it lives in the existing Story 10.52 group and reuses its helpers (`horizontalOf`, `copy`, `_ZoomedDiff`).

**Never:** change `diff_selection_scope.dart` or any other Story 10.52 code; add a test hook to the production code; touch `design/` or `design_system/`.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Replay after a sideways scroll | side by side, 5 changed rows of long old/new text, press on row 2 left at index 15, drag starts inside that cell, horizontal offset jumps by d so row 2's right text starts left of the press point, drag ends on row 4 left | copy starts with `left(2)[15:]` + `right(2)` + `left(3)` + `right(3)`, the right text of row 2 whole | — |
| Same, `textScroll: null` (mutation check only) | as above | row 2's right text loses its start; the test fails | reverted after the check |

</intent-contract>

## Code Map

- `app/lib/src/features/graph/diff_selection_scope.dart:143-152,161-165,197-216` -- `updateLastSelectionEdgeLocation` stores the edge in content coordinates plus the text offset; `ensureChildUpdated` / `didChangeSelectables` call `_edgesWhereShown`, which maps the stored edges back with the current offset before Flutter replays them. Read-only.
- `app/lib/src/features/graph/inspector_diff_view.dart:1730-1732` -- `DiffSelectionScope(..., textScroll: unified ? null : horizontal)`; the mutation point for the check.
- `/Users/ralph.bergmann/development/sdks/flutter/packages/flutter/lib/src/widgets/selectable_region.dart:2300-2352` -- `dispatchSelectionEventToChild` calls `ensureChildUpdated` before an edge reaches a child; a child not in `_hasReceivedStartEvent` gets the stored start edge at its global point. `:2354-2374` `didChangeSelectables` re-handles both edges (not reached by a plain drag). `:818-829` mouse drag start sets the start edge, so the drag must start before the scroll. Read-only evidence.
- `app/test/features/graph/inspector_diff_view_test.dart:2892-3230` -- the Story 10.52 group: `horizontalOf`, `copy`, the glyph-position pattern (`:2974-2987`), the side-by-side changed-row format (`:3093-3094`, `'-${n.padLeft(4)}     |…'` / `'+     ${n.padLeft(4)}|…'`); `_ZoomedDiff` `:3235`.

## Tasks & Acceptance

**Execution:**
- `app/test/features/graph/inspector_diff_view_test.dart` -- add to the Story 10.52 group: "side by side, a sideways scroll during a held drag: a cell the drag reaches later is selected from its start" (5 changed rows, `left(n)` = `old n` + 90 dots, `right(n)` = `new n` + 90 dots; zoom 1.1; press on row 2 left index 15, move 20 left to start the drag, `horizontalOf(tester).jumpTo(d)` with d chosen so the precondition holds, assert row 2's right paragraph starts left of the press, drag to row 4's left text in steps, release, copy, assert the prefix) -- closes deferred item 1.
- Mutation check (temporary, reverted): set `textScroll: null` in `inspector_diff_view.dart:1732`, run the test, confirm it fails, revert.

**Acceptance Criteria:**
- Given the new test and the current code, when it runs, then it passes.
- Given `textScroll: null` in the view, when the test runs, then it fails on the copied text of row 2's right side.

## Review Triage Log

### 2026-11-27 — Review pass
- verdicts: 13 findings — high 0, medium 0, low 10, false 3, maybe-false 0
- findings:
  - `[low]` `[patch]` (blind) the test name "… still starts where the press was" reads as if row 2's right cell starts mid-text — renamed to "… a cell the drag reaches later is selected from its start".
  - `[low]` `[reject]` (blind) the mutation check's result is not recorded — a spec edit; recorded under Verification › Checks run.
  - `[false]` `[reject]` (blind) no `horizontal.offset == d` check after `jumpTo` — the precondition right after it asserts the resulting geometry (row 2's right text left of the press), which is what the discrimination needs.
  - `[low]` `[reject]` (blind) the `didChangeSelectables` replay and the end-edge replay stay untested — both run through the same `_edgesWhereShown` mapping the new test covers; reaching `didChangeSelectables` needs a selectable added or removed during a held, sideways-scrolled drag (a diff reload mid-drag), rare, and the item's ledger follow-up names the drag-into-an-unselected-cell test only.
  - `[low]` `[reject]` (blind) Code Map test-file line numbers are stale after the insertion — a spec edit.
  - `[low]` `[reject]` (blind) the Flutter SDK references name no SDK revision — a spec edit.
  - `[low]` `[patch]` (blind) index 15 and the `+ 30` margin are unexplained — one comment each added.
  - `[low]` `[reject]` (blind) the local `paragraph(...)` helper repeats an inline lookup — matches the neighbouring tests' local helpers (`glyph`); refactoring them is outside the item.
  - `[low]` `[reject]` (edge) the precondition does not assert that row 2's right cell had no replay before the scroll — no public API shows it (a replayed start with the end left of the cell leaves an empty selection, as no replay does); the mutation check confirms the test discriminates today.
  - `[low]` `[reject]` (intent) `didChangeSelectables` is unreached and not recorded as rejected — same as the blind `didChangeSelectables` row; recorded here and in Auto Run Result.
  - `[false]` `[reject]` (intent) the sideways scroll comes from `jumpTo`, not edge auto-scroll — the ledger asks for a sideways scroll while a drag is held; the auto-scroll trigger has its own test (`a selection drag held past the right edge …`), and the replay path is the same either way.
  - `[false]` `[reject]` (intent) the test's failure with `textScroll: null` is not evidenced — run in this review: the test fails with "Expected: a string starting with …", the copy starting with dots instead of `new 2` (see Verification).
  - `[low]` `[reject]` (intent) no `## Auto Run Result` and no recorded check results yet — a spec edit; written at finalize.

## Design Notes

Why a plain drag never reached the replay: the start edge is replayed once per cell, on the first end edge that reaches it. In the earlier tests that happens before the sideways scroll (offset 0), where shifted and unshifted points agree. The new test makes the first contact with row 2's right cell happen after the scroll, and the press point then lies over that cell's moved text, so the unshifted replay starts the selection mid-text.

## Verification

**Commands (gate rule for this run, Ralph 2026-10-20: targeted checks only — no `cargo make test`, `test-full` or `coverage`):**
- `flutter test test/features/graph/inspector_diff_view_test.dart` (in `app`) -- expected: all pass.
- Same with `textScroll: null` (temporary) -- expected: the new test fails.
- `cargo make --allow-private test-dart-analyze` -- expected: 0 findings in changed code.
- `dart format --set-exit-if-changed app/test/features/graph/inspector_diff_view_test.dart` -- expected: 0 changed.

**Checks run (2026-11-27) and outcomes:**
- `flutter test test/features/graph/inspector_diff_view_test.dart` (in `app`) -- 106 passed, before and after the review patches.
- Mutation check: `textScroll: null` at `inspector_diff_view.dart:1732`, `--plain-name "a sideways scroll during a held drag"` -- fails ("Expected: a string starting with …", the copy begins with dots: row 2's right text lost its start); reverted, the file is unchanged.
- `cargo make --allow-private test-dart-analyze` -- "0 findings in code changed after b07be97b", after the review patches.
- `dart format --set-exit-if-changed app/test/features/graph/inspector_diff_view_test.dart` -- "0 changed", after the review patches.
- Not run, per the run's gate rule: `cargo make test` / `test-full` / `coverage`. No Rust, FFI, schema, jj verb or production Dart changed, so no cargo test, clippy, codegen, parity oracle or other package's checks apply.

## Auto Run Result

Status: done

**Items.**
1. No test triggered the side-by-side edge replay after a sideways scroll — **fixed** (`999b596925f0228326bf8a0ed8a84722d658180c`). Verified real: Flutter replays the stored start edge to a cell on the first end edge that reaches it; the earlier tests reach row 2's right cell before any sideways scroll. The new widget test starts the drag inside row 2's left cell, scrolls sideways until row 2's right text lies under the press point, drags to row 4 and copies; row 2's right text must be copied whole. It fails with `textScroll: null`. No production change. The `didChangeSelectables` replay (reached only when a selectable is added or removed mid-drag) uses the same `_edgesWhereShown` mapping and stays without its own test (rejected in the triage log: rare, same mapping covered).

**Files changed.**
- `app/test/features/graph/inspector_diff_view_test.dart` -- the new test "side by side, a sideways scroll during a held drag: a cell the drag reaches later is selected from its start".

**Review.** 13 findings (high 0, medium 0, low 10, false 3). Patched 2 (low): the test name, two comments. Deferred: none. Rejected 11, each with its reason in the triage log (3 false: offset check, `jumpTo` trigger, unevidenced mutation; 5 spec edits; 3 low with no public observable or a rare path on the same mapping).

**Follow-up review recommendation:** false. Patched by entry verdict: low 2; no high, no medium.

**Verification.** See Verification › Checks run.

**Residual risks.**
- The `didChangeSelectables` replay after a sideways scroll has no test of its own.
- The test discriminates through its geometry precondition; a future change that lets an earlier end edge reach row 2's right cell before the scroll would make it pass without exercising the shift (not observable through a public API; the mutation check is the witness).
