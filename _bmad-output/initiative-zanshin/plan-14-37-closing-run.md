---
title: 'Story 14.37 closing run: a drag in the right cell selects the right text, not the left line under it'
type: bugfix
ticket: ''
created: '2026-12-05'
status: built
baseline_revision: 'ac89e6ca6cd066206e9cc3e1420f3c52db122ca4'
route: oneshot
route_source: auto
risk: low
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: true
context:
  - _bmad-output/project-context.md
warnings: []
deferred:
  - summary: >-
      Side by side, a double click on the right cell's shown text, beside a left line that runs on under the right
      cell, selects a hidden word of the left line, and the copy is empty.
    evidence: |-
      Probe in this run (not kept): a context line `abcdefgh ijklmnop qrstuvwx` plus 100 `y` on both sides, scrolled
      four characters; a double click on the right cell's `k` copied null. Flutter's word select gives the click to
      the first selectable whose rect holds the point, in `MultiSelectableSelectionContainerDelegate._handleSelectBoundary`
      (private), so the edge override of this run does not reach it. Same root cause as item 1, another gesture.
    location: >-
      app/lib/src/features/graph/diff_selection_scope.dart (_DiffSelectionDelegate._dispatchShown)
    severity: medium
    resolved: >-
      2026-12-05 — fixed in this run after review (the word select does go through `dispatchSelectionEventToChild`,
      which now answers `next` for the left text); a triple click too. See the Review Triage Log.
---

<intent-contract>

## Intent

**Problem:** Item 1 of Story 14.37's deferrals. Side by side, a left line longer than its cell runs on under the right cell (an `OverflowBox` inside the left cell's `ClipRect`; the text scrolls sideways with `DiffPinned`). Flutter's selection sweep hands an edge to the first selectable whose rect holds the point, so a drag inside the right cell's shown text selects the left line's hidden overflow, and the copy (which keeps the side of the press) is empty.

**Approach:** Reproduce it in a widget test first. Then `_DiffSelectionDelegate.dispatchSelectionEventToChild` hands a left text a selection edge that lies right of the content's middle as a point just past the text's right end, so the left text answers "past me" (as a short left line already does) and the sweep moves on to the right cell's text. A conflict header, one cell over the full width whose text shows right of the middle too, keeps the real point.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Also never: change the copy rules (Stories 14.5, 14.34), Story 14.36's or Story 14.37's edge clamping (`_dispatchShown`), or the unified layout; touch anything outside item 1.

**Acceptance:**
- WHEN side by side a row's left line runs on under the right cell and a drag runs inside the right cell's shown text, the selection shall hold the right text between press and release, and the copy shall be that text.
- WHEN a drag runs inside a conflict header's text past the content's middle, the selection and copy shall end at the pointer, as before.

</intent-contract>

## Implementation Notes

Oneshot: about 25 lines of product code in `diff_selection_scope.dart` plus widget tests.

- `app/lib/src/features/graph/diff_selection_scope.dart` -- override `dispatchSelectionEventToChild`; share the side test of `_onStartSide` (a text's origin plus the text scroll, against the content's middle).
- `app/test/features/graph/inspector_diff_view_test.dart` -- witnesses in group `scrolled sideways, the selection holds no hidden character`.

As built:

- **Reproduced.** One context line of 116 characters, scrolled four characters: a drag inside the right cell's shown text copied nothing (`Actual: <null>`).
- `_DiffSelectionDelegate.dispatchSelectionEventToChild` (override): side by side, a start or end edge right of the content's middle, off the left text's own cell (on the right cell or an empty one), reaches a left text as a point 1 px past the right end of its rect, same row, same granularity. The left text answers `next` with its edge at its end, as a short left line always did, and Flutter's sweep goes on to the right text.
- A conflict header is one full-width cell (`_SideBySideRowList.flush`): its `DiffTextLead` starts at or before its text, so it keeps the real point. Found by `_leadAt`, split out of `_shownAt` (one hit test, shared).
- `_textStart` is split out of `_onStartSide`'s side test, which keeps its result.
- ~~Side effect: a drag from a long left line into the right cell selects to the line's end.~~ Replaced after review (below).
- ~~Double click not fixed, deferred.~~ Fixed after review (below).
- Flutter's `ensureChildUpdated` sends a stored edge straight to a newly added selectable, past `dispatchSelectionEventToChild`. The edge-case lens traced that this reaches only selectables inside the selection's range, never the left text of the edge's row; the first witness now asserts that the left line holds no selection after the drag.

After review (patches, each seen red, see Witnesses):

- **Started on the left, an edge in the right cell stops at the left cell's last character shown** (`_leftShownEnd`): the end edge reaches the left text at the right edge of its cell's shown span (the same span Story 14.37 clamps to), found by a hit test at the left text's unscrolled start, at the edge's height. Otherwise (the selection keeps the right side, or no left cell is there) the edge goes past the left text's end as above. The first version sent it past the end in both cases, which selected the left line's whole clipped tail, against Story 14.37's rule.
- **A word or line click past the left text's cell goes on to the right text:** the override answers `SelectionResult.next` for a `SelectWordSelectionEvent` or `SelectParagraphSelectionEvent`, without dispatching (Flutter's `_handleSelectBoundary` calls `dispatchSelectionEventToChild` and moves on at `next`). A point past the text's end would not do: a paragraph selects its last word there and answers `end`.
- **A word or line click decides the side by the click** (`dispatchSelectionEvent`): after a word or line select, Flutter moves the start edge to the selection's first character (`_updateLastSelectionEdgeLocationsFromGeometries`). A right-cell word whose first character is scrolled out of view left of the content's middle set `startsLeft` to true, and the copy was empty, also beside a short left line. `_leftOfMiddle` is split out of `updateLastSelectionEdgeLocation`.
- `_onStartSide`'s doc no longer names the overlap as the reason the press decides the side.

## Review Triage Log

### 2026-12-05 — Review pass
- verdicts: 17 findings — high 0, medium 6, low 8, false 1, maybe-false 2
- findings:
  - `medium` `patch` (blind) A double or triple click on the right text beside a long left line still copies nothing; the deferral misread Flutter: `_handleSelectBoundary` does call `dispatchSelectionEventToChild` and moves on at `next` — confirmed in `selectable_region.dart`; the override now answers `next` for word and line clicks past the left text's cell (a point past the end would not do: the paragraph selects its last word there and answers `end`). The fix then showed a second cause, a word whose first character is scrolled out of view sets `startsLeft` from that character; the click now decides the side. Both seen red.
  - `medium` `patch` (blind) A drag from a long left line into the right cell selects the line's whole clipped tail, against Story 14.37's rule, and a test pinned it — while the selection keeps the left side, the end edge now stops at the left cell's last character shown; the test now expects the same copy as a drag to the left cell's right padding. Seen red without the clamp.
  - `low` `patch` (blind) The first witness reads the copy, not the selection — it now asserts the left line holds no selection after the drag.
  - `maybe-false` `reject` (blind) The `ensureChildUpdated` gap is written up but not tracked — the edge-case lens traced that Flutter's raw dispatch reaches only selectables inside the range, never the edge row's left text, and the new assertion shows the left line clean after the drag; what would settle it: a drag held past an edge while new rows build. If true it would be low (a scroll during a drag on a long left line).
  - `low` `reject` (blind) One hit test per left selectable the sweep visits — only for left texts while the edge lies right of the middle, after the cheap checks; a sweep visits the rows built (in view). Caching per position adds state for a cost not measured. The event-type check now runs first.
  - `low` `reject` (blind) Story 14.37's plan still lists the overflow as open — the intent says Story 14.37's finished plan is not to be resumed; this run's `## Auto Run Result` records the outcome for the loop.
  - `low` `patch` (blind) The new tests are fragile: the right-cell point at the content's center + 60; `firstWhere` without `orElse`; `scrolledFour` copied inline — the point is now the left clip's right edge + 60. `firstWhere` failing with a `StateError` still fails the test plainly, and the second test needs a removed line `scrolledFour` does not build: both kept.
  - `medium` `patch` (edge) Double or triple click on the right text beside a long left line selects a hidden left word, copy empty — the same entry as the first row.
  - `low` `patch` (verification-gap) The `textScroll != null` guard has no unified witness — the header test now loops over a unified long line too; red with the guard dropped (copy to the line's end).
  - `medium` `patch` (verification-gap) Double and triple click share the defect — the same entry as the first row.
  - `low` `patch` (verification-gap) `_onStartSide`'s doc names the overlap as the reason the press decides the side, which no longer holds — the sentence is cut to "The press decides the side."
  - `low` `patch` (intent) No test reads either paragraph's selection — the same as the third row.
  - `medium` `patch` (intent) The double click was deferred for a technical reason, not a product decision — the same entry as the first row.
  - `maybe-false` `reject` (intent) The `ensureChildUpdated` residue is neither deferred nor an outcome — the same as the fourth row.
  - `low` `reject` (intent) Triple click and keyboard extension are not mentioned — triple click is now fixed and tested; Shift+arrow extension was rejected in Story 14.37's review for the same reason (a deliberate step-by-step edge, rarely used to copy from a diff).
  - `medium` `patch` (intent) The drag from the left into the right cell changed beyond the reported scenario and decided an open question — the same entry as the second row.
  - `false` `reject` (intent) `## Auto Run Result` is empty, item 1 has no outcome — the section is written at Finalize, after the review.

## Verification

**Checks run (final tree, after the review patches):**
- `flutter test test/features/graph/inspector_diff_view_test.dart --plain-name "scrolled sideways, the selection holds no hidden character"` (in `app/`) -- 7 passed.
- `flutter test test/features/graph test/features/undo_timeline test/widgetbook` (in `app/`) -- 2084 passed, 3 skipped (pre-existing).
- `cargo make --allow-private test-dart-analyze` -- 0 findings (after fixing 7 in the new code: repeated expressions, obvious local types, member order).
- `dart format --set-exit-if-changed lib test` (in `app/`) -- 0 changed.
- No Rust, FFI or schema change: no cargo checks, codegen or parity oracle. Full gate not run (gate rule).

**Witnesses** (group `scrolled sideways, the selection holds no hidden character` in `app/test/features/graph/inspector_diff_view_test.dart`):
- `side by side, a drag in the right cell's text selects it, not the long left line that runs on under it`:
  - the drag, written first: red before the change (`app/lib` stashed), `Expected: 'fghijk' Actual: <null>`;
  - the double click: red with word and line clicks left out of the override, `Expected: 'abcdefghijklmnopqrstuvwxyz0123456789' Actual: <null>`; red again with the click-decides-side rule taken back (`??=`), the same;
  - the triple click: red with word and line clicks left out of the override (the double-click check skipped for one run), `Expected: 'abcdefghijklmnopqrstuvwxyz0123456789....' Actual: <null>`.
- `side by side, a drag from a long left line into the right cell stops at the left cell's last character shown (text or empty cell)`: red with the clamp taken back (edge past the text's end), context line `Expected: 'fghijklmnopqrst' Actual: 'fghijklmnopqrstuvwxyz0123456789....'`; the removed line beside an empty cell, run alone, the same. Its first version (`… selects to the line's end …`) was red with `app/lib` stashed: `Actual: 'fghijklmnopqrstuvwxyz'`, the hidden character under the pointer.
- `a drag past the middle in a side-by-side conflict header or a unified line ends at the pointer`: guards unchanged behaviour; green before the change. Red with the cell check dropped (header) `Expected: 'fghijklmnopqrst' Actual: 'fghijklmnopqrstuvwxyz0123456789.'`, and with the `textScroll != null` check dropped (unified) `Expected: 'fghijklmnopqrstuvwxyz0123456789......................' Actual: 'fghijklmnopqrstuvwxyz0123456789....'` (to the line's end).

**Commands:**
- `flutter test test/features/graph/inspector_diff_view_test.dart` (in `app/`) -- expected: all pass.
- `flutter test test/features/graph test/features/undo_timeline test/widgetbook` (in `app/`) -- expected: all pass.
- `cargo make --allow-private test-dart-analyze` -- expected: no finding.
- `dart format --set-exit-if-changed lib test` (in `app/`) -- expected: no change.

## Auto Run Result

Status: built

**Items:**
1. Right-cell drag over a long left line: **fixed** (`ab77bf82088ec8b302600b0850c904e329d4236e`). Reproduced first: one context line of 116 characters, scrolled four characters, a drag inside the right cell's shown text copied nothing. It now selects and copies the right text, and the left line holds no selection. The same root cause also broke a double and a triple click there; both are fixed in the same commit.

**Summary:** `_DiffSelectionDelegate.dispatchSelectionEventToChild` (side by side only) gives a left text no edge or click that lies right of the middle and off its own cell:
- A word or line click answers `next`, so it goes on to the right text.
- An edge lies past the left text's end. While the selection keeps the left side, it lies at the left cell's last character shown instead.
- A conflict header spans the middle and keeps the real point.
- A word or line click decides the copied side by the click.

**Files changed:**
- `app/lib/src/features/graph/diff_selection_scope.dart` -- the override; `_pastLeftText`, `_leftShownEnd`, `_pastEnd`, `_leftOfMiddle`, `_textStart`; `_leadAt` split out of `_shownAt`; the side rule for word and line clicks in `dispatchSelectionEvent`; `_onStartSide` doc.
- `app/test/features/graph/inspector_diff_view_test.dart` -- three witness tests in group `scrolled sideways, the selection holds no hidden character`.

**Review:** 17 findings: 0 high, 6 medium, 8 low, 1 false, 2 maybe-false.
- Patched:
  - medium: word and line clicks, plus the side a word click decides;
  - medium: the clamp for a drag that started on the left;
  - low: the left-selection assertion, the unified witness, the `_onStartSide` doc, the test's right-cell point.
- Deferred: none open. The double-click entry in `deferred` was written before review and is resolved.
- Rejected:
  - the `ensureChildUpdated` gap (maybe-false: traced as not reached; low if true);
  - hit-test caching (low, adds state);
  - updating Story 14.37's plan (the intent forbids resuming it);
  - `firstWhere` without `orElse` and the inline setup (kept on purpose);
  - keyboard extension (rejected in Story 14.37 too);
  - the empty `## Auto Run Result` (false: written at Finalize).

**Follow-up review recommended:** true. Two medium entries were patched, 0 high. The unverified risk: the click-decides-side rule now runs for every side-by-side word or line click, and the clamp for every end edge right of the middle. The tests cover the right cell and one row only. A word click in the left cell right of the content's middle (the gutter shifts the cells right of the box's middle) and a multi-row drag from the left into the right cell are not witnessed.

**Verification:** see Checks run and Witnesses above. Full gate not run (gate rule).

**Residual risks:**
- Not checked in the running app.
- `startsLeft` compares against the content box's middle, not the cell boundary, which the gutter shifts right. This was already so, and this run reuses it for word clicks.
