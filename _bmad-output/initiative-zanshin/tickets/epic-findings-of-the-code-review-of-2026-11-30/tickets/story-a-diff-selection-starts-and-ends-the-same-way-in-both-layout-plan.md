---
title: 'A diff selection starts and ends the same way in both layouts'
type: bugfix
ticket: '36'
created: '2026-12-05'
status: done
baseline_revision: 'c99c7a06e693fda5b899ae433fc948d9dcc85b58'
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
deferred:
  - summary: >-
      Check for Ralph after the loop (the story is [UI]): in the running app, drag in a unified diff from the blank before a line's text, and switch the layout with a selection; the drag selects from the line's start, the switch clears the selection.
    evidence: |-
      Widget witnesses in app/test/features/graph/inspector_diff_view_test.dart drive a real mouse drag and Meta+C through SelectableRegion. This unattended run may start no backgrounded process (no flutter run, no Marionette).
    severity: low
    resolved: >-
      2026-12-07 — checked in the running app (Claude, Marionette): the drag selects from the line's start, switching
      the layout clears the selection.
  - summary: >-
      With the diff scrolled sideways, a drag that starts in the 8 px blank before the visible text starts the selection at the position under the pointer, which may be a character hidden under the pinned numbers (unified) or clipped by the cell (side by side); the copy then holds up to one character the user does not see.
    evidence: |-
      Inferred from the code, not reproduced: SelectableRegion places the start edge by global position, and the text scrolls under the pin (unified, `DiffPinned`) or is clipped in its cell (side by side, `ClipRect`). Side by side has had this since the blank selects; unified now behaves the same, as the story asks. A fix (start at the first visible character) belongs to both layouts.
    location: >-
      app/lib/src/features/graph/inspector_diff_hunk.dart (_UnifiedRow, _SideCellLine)
    severity: low (unverified)
    resolved: >-
      2026-12-05 — fixed (plan-14-36-closing-run, commit 9ccfd094): a drag from the blank before scrolled text starts at the first character shown, in both layouts.
---

<intent-contract>

## Intent

**Traces:** R5

**Problem:** In the inspector's diff, a mouse drag that starts in the 8 px blank between the number columns and the text selects side by side but not unified: unified, that blank belongs to the pinned number group, which `_NoSelect` keeps from selecting. And a selection made in one layout stays after a switch to the other, its edges taken over into the other layout's rows, so a copy can give text that is in neither file (`line five c`).

**Approach:** Reproduce both in widget tests first (C1). Unified, `_NoSelect` covers the grip, the gutter and the two number columns (the 8 px between them included) but not the 8 px before the text, while the pin still paints its whole width. A change of the text's horizontal scroll (`DiffSelectionScope.textScroll`, null unified, the body's horizontal controller side by side), which is the layout switch, clears the selection through the enclosing `SelectableRegion`, so the copy is empty.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Also never: change where a selection starts inside the text, or the copy rules (Stories 14.5 and 14.34); let the grip strip, the gutter or a line number start a selection.

</intent-contract>

## Implementation Notes

Oneshot: about 15 lines of product code in two files plus two widget tests.

- `app/lib/src/features/graph/inspector_diff_hunk.dart` -- `_UnifiedRow`: the pinned group's colored `Container` (key `inspector-line-pin`) keeps its full width and gets `padding: EdgeInsets.only(right: 8)`; `_NoSelect` moves inside it around the `Row` of grip, gutter and numbers. `_NoSelect`'s `RawGestureDetector` gets `HitTestBehavior.opaque`, so the blank between the two number columns stays in it (no visible change for its other uses: it claims only its own box).
- `app/lib/src/features/graph/diff_selection_scope.dart` -- `didUpdateWidget`: when `textScroll` changed, `context.findAncestorStateOfType<SelectableRegionState>()?.clearSelection()`.
- `app/test/features/graph/inspector_diff_view_test.dart` -- witnesses: a drag from the blank before a line's text across the next line selects in both layouts; a selection side by side, then a switch to unified, shows no selection and copies nothing.

As built:

- **Reproduced (C1).** Unified, a drag starting 4 px left of `alpha` selected nothing (side by side it selected `alpha` and `beta`). Side by side, a selection from `line 2` to `line 4` on the left showed as `line 2` to `line 4` in the unified rows after the switch, one frame after the frame that built them: the moved lines register after a frame, and `StaticSelectionContainerDelegate.didChangeSelectables` applies the kept edges to them. A first try of the test checked right after `pumpWidget` and passed against the old code; the witness now pumps one more frame.
- **Drag start.** As planned: `_UnifiedRow`'s pin keeps its colour over its whole width; `_NoSelect` covers the grip, the gutter and the two number columns, not the 8 px before the text. `_NoSelect` is now `HitTestBehavior.opaque`, so the 8 px blank between the two number columns still starts no selection (without it, that drag selected: witnessed below). Its other uses wrap full-width gap bands or a tight number box, which were already hit over their whole box.
- **Layout switch.** `DiffSelectionScope.didUpdateWidget` clears the enclosing `SelectableRegion`'s selection when `textScroll` changes, the one input that differs between the two layouts.
- No visual change intended: the pin paints the same width and colour. The running-app check is left to Ralph (deferred), as this unattended run starts no app.
- Review patches (tests only): the drag witness runs on macOS and checks that `alpha`'s selection is the whole line (0 to 5); the switch witness runs both directions and checks that a rebuild in the same layout keeps the selection.

## Review Triage Log

### 2026-12-05 — Review pass
- verdicts: 16 findings — high 0, medium 0, low 10, false 6, maybe-false 0
- findings:
  - `[low]` `[defer]` (blind) scrolled sideways, a drag from the new blank starts on text hidden under the pin — side by side already does the same with its clipped cells (the edge-case lens says so too), and the story asks for parity; a fix to start at the first visible character belongs to both layouts. Deferred, unverified.
  - `[low]` `[patch]` (blind) the drag witness checks only that something is selected, not where it starts — now expects `alpha`'s selection `TextRange(0, 5)` in both layouts.
  - `[low]` `[reject]` (blind) the clear is keyed on `textScroll`, a proxy for the layout — `textScroll` is what the kept edges are measured against, so its change is the reason to clear; `_DiffBodyController.horizontal` lives as long as the body (verification-gap lens checked), so it changes only with the layout. A layout parameter would add surface for the same signal.
  - `[low]` `[patch]` (blind) one direction only; nothing guards against clearing on every rebuild — the switch witness now loops both directions and re-pumps the same layout before copying; the reverse direction was seen failing with a one-way clear. A drag after the clear was not added: `clearSelection` is Flutter's own reset and the region's later drags are the existing selection tests' job.
  - `[false]` `[reject]` (blind) `HitTestBehavior.opaque` changes all six `_NoSelect` sites — the other sites wrap full-width bands with a `Container`/`DecoratedBox` fill (hit over their whole box, a folded fill of alpha 0 included) or a number `Text` in a tight `SizedBox`, and none sits in a `Stack` over another target; their hit area is unchanged.
  - `[false]` `[reject]` (blind) `clearSelection()` during build would throw once an `onSelectionChanged` that sets state is added — neither `SelectionArea` sets it; the `startsLeft` listeners it notifies are descendants, which may be marked dirty during build. No bad outcome today.
  - `[false]` `[reject]` (blind) an open selection toolbar or menu stays after the switch — the layout control is outside the diff's `SelectionArea`, and a click on it closes an open menu before the switch.
  - `[low]` `[patch]` (blind) the drag witness runs on the default test platform — now `TargetPlatformVariant.only(TargetPlatform.macOS)`, as the copy tests.
  - `[low]` `[defer]` (edge) scrolled sideways, the press in the blank selects a hidden character — same root as the first row; deferred there.
  - `[low]` `[reject]` (edge) a layout switch while a selection drag is held sends end edges without a start — the switch needs a click on the layout control or a menu, which ends the drag first; not met in use, and the guard adds state.
  - `[low]` `[patch]` (verification-gap) unified → side by side is untested — same root and patch as the blind "one direction" row; seen failing against a one-way clear (`switched from DiffLayoutSetting.unified`).
  - `[false]` `[reject]` (intent) the opaque change is wider than the unified scope — same refutation as the blind `_NoSelect` row: no hit area changes outside the unified pin.
  - `[false]` `[reject]` (intent) the clear is keyed on the controller's identity — the controller is stable for the body's life; see the blind proxy row.
  - `[low]` `[reject]` (intent) the witness switches by pumping a new `layout`, not by clicking the control — the control only calls `onLayoutChanged`, and the parent's new `layout` is exactly what the test pumps; the control sits outside the diff's selection.
  - `[low]` `[patch]` (intent) only one direction is witnessed — same patch as the verification-gap row.
  - `[false]` `[reject]` (intent) grip and gutter, and a scrolled pin, are not in the new test — the gutter and number cases stay in the existing test "a mouse drag selects code only when it starts on the code, not on the gutter or a line number", the grip sits inside the same `_NoSelect`; the scrolled pin is the deferred row.

## Verification

**Commands:**
- `flutter test test/features/graph/inspector_diff_view_test.dart` (in `app/`) -- expected: all pass
- `flutter test test/features/graph` (in `app/`) -- expected: all pass
- `cargo make --allow-private test-dart-analyze` -- expected: no findings
- `dart format --set-exit-if-changed lib test` (in `app/`) -- expected: no changes

**Checks run (final tree):**
- `flutter test test/features/graph/inspector_diff_view_test.dart` -- 139 passed (after the review patches too).
- `flutter test test/features/graph` -- 1484 passed, 3 skipped (pre-existing skips); after the review patches too.
- `flutter test test/features/undo_timeline test/widgetbook` -- 592 passed (the other users of the diff view; before the review patches, which changed tests only).
- `cargo make --allow-private test-dart-analyze` -- 0 findings.
- `dart format --set-exit-if-changed lib test` (in `app/`) -- 0 changed.
- No Rust, FFI or schema change: no cargo checks, codegen or parity oracle. Full gate not run (gate rule).

**Witnesses** (in `app/test/features/graph/inspector_diff_view_test.dart`, each seen failing without its change):
- "a mouse drag from the blank before a line's text across the next line selects, in both layouts" -- before the pin change: `expect(selects('alpha'), isTrue, reason: '$layout: the line the drag started before')` failed, Expected true, Actual false, `DiffLayoutSetting.unified`. With the pin change but `_NoSelect` not opaque: `expect(selects('alpha') || selects('beta'), isFalse, reason: 'from between the number columns')` failed, Expected false, Actual true.
- "a selection made side by side is gone after a switch to unified, and a copy then gives nothing; the other way too" -- before the clear (one direction then): `expect(paragraphs.where(...).map(...), isEmpty)` failed, Actual `['line 2', 'line 3', 'line 4']`. With the clear limited to a switch to unified: the same expectation failed with reason `switched from DiffLayoutSetting.unified`.

## Auto Run Result

Status: built

**Summary.** Both findings reproduced (C1). Unified, a drag from the 8 px blank before a line's text now selects from the line's start, as side by side does; the grip, the gutter, the two number columns and the blank between them still start no selection. A switch between unified and side by side, either way, clears the diff's selection, so nothing stays shown in the other layout's rows and a copy gives nothing.

**Files changed.**
- `app/lib/src/features/graph/inspector_diff_hunk.dart` -- `_UnifiedRow`: `_NoSelect` moved inside the pin's colour, which keeps 8 px of padding before the text; `_NoSelect` is hit-opaque over its own box.
- `app/lib/src/features/graph/diff_selection_scope.dart` -- `didUpdateWidget` clears the enclosing `SelectableRegion` when `textScroll` (the layout) changes.
- `app/test/features/graph/inspector_diff_view_test.dart` -- the two witnesses.

**Review.** 16 findings (thorough: blind, edge case, verification gap, intent alignment): 0 high, 0 medium, 10 low, 6 false. Patched (low, tests only): the start of the selection is checked, the drag witness runs on macOS, the switch witness runs both ways and keeps a selection over a same-layout rebuild. Deferred: the running-app check for Ralph; a drag from the blank while scrolled sideways may start on a hidden character (both layouts, unverified). Rejected, with reasons in the triage log: the `textScroll` proxy (twice), a held drag during a switch, switching by the control, the 6 false findings.

**Follow-up review recommended:** false (patched: 0 high, 0 medium, 3 low entries).

**Verification.** See `## Verification`: diff view tests 139 passed; graph tests 1484 passed; undo timeline and widgetbook 592 passed; analyze 0 findings; format clean. Full gate not run (gate rule for this run).

**Residual risks.** Not checked in the running app (deferred to Ralph). The sideways-scrolled drag start is inferred, not reproduced.
