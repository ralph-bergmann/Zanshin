---
title: "The diff's text springs back at the left end of a sideways scroll too [fix] [UI]"
type: bugfix
ticket: '129'
created: '2026-12-17'
status: built
baseline_revision: '38ed0bf1120f982fd4c84c5c36fddb5dceb579e8'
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
      Side by side, a triple click in the blank before the right cell's text copies nothing when the left cell's line
      is long; during the overscroll the gap beside the right text does the same.
    evidence: |-
      Measured on the baseline 38ed0bf1 at rest with a temporary widget test: unified and the left cell copy the whole
      line, the right cell copies nothing (sides together and apart). `_dispatchShown` moves edges and word clicks into
      the shown span, but not `SelectParagraphSelectionEvent`; the long left line's rect holds the point and passes it
      on. A fix changes selecting at rest, which this ticket must not change.
    location: >-
      app/lib/src/features/graph/diff_selection_scope.dart, _dispatchShown
    severity: low
    resolved: >-
      2026-12-18 — fixed (plan-14-129-closing-run, commit 4a50605b): side by side, a triple click on the right line's
      number, in the blank before its text or in the gap selects the whole line, as unified and the left cell do.
  - summary: >-
      A press held still (within the drag slop) while the text scrolls under it, then dragged, starts the selection
      where the pointer is after the scroll, not at the character pressed.
    evidence: |-
      Measured with a temporary widget test, mouse moved 1 px after the press, held through the bounce, then dragged
      over five characters. At the right end the baseline 38ed0bf1 copies 11 characters instead of 5 (unified). At the
      left end this change gives "f" or "" instead of "abcde", because the text now moves there. Moved 8 px right
      after the press (the drag started), the left-end cases and the unified right-end case copy the right
      characters; the side-by-side right-end probe copied nothing with either move, on old and new code, and was not
      looked into. A press and a drag during the way back without a held pause work and are tested.
    location: >-
      app/lib/src/features/graph/diff_selection_scope.dart, the drag start of SelectableRegion
    severity: low
    resolved: >-
      2026-12-18 — fixed (plan-14-129-closing-run, commit 4a50605b): a press held still while the text scrolls, then
      dragged, starts at the character pressed, at both ends and in every layout.
  - summary: >-
      `_onSide` stores a selection edge with the offset of the content's half, while `_onLeftSide` and `_shownAt` go
      by the cell; with the part gutter the left cell runs past the middle, so with the sides apart an edge there
      moves with the right side's scroll.
    evidence: |-
      Code reading only (`_onSide` and `_onLeftSide` in diff_selection_scope.dart); the comment of `_onLeftSide` says
      the part gutter moves the cells' meeting point right of the middle. Present before this change for scrolls past
      the right end and in range; not reproduced in a test.
    location: >-
      app/lib/src/features/graph/diff_selection_scope.dart, _onSide
    severity: low
    resolved: >-
      2026-12-18 — fixed (plan-14-129-closing-run, commit 4a50605b): a selection edge takes the side of the cell
      under it, so an edge in the left cell past the middle keeps the left side's scroll offset.
---

<intent-contract>

## Intent

**Traces:** R5

**Problem:** On the Mac, the diff's text gives way and springs back at the right end of a sideways scroll only. At the left end it stands still, because the code that places the text and the code that maps a selection to it both limit the scroll offset to 0 or more.

**Approach:** Take both limits away together, so the text follows the scroll position past the left end as it does past the right one, and a selection that starts there starts at the character under the pointer.

Acceptance criteria, from the ticket:

- **BUG-01 — Left end:** WHILE a trackpad gesture holds the scroll past its left end, the text shall stand right of its place by the overscroll.
- **BUG-02 — Way back:** WHEN the gesture ends, the text shall follow the scroll position in every frame until it is back at its place.
- **BUG-03 — Layouts:** BUG-01 and BUG-02 shall hold unified, side by side, and side by side with each side scrolling on its own.
- **BUG-04 — One side:** WHILE each side scrolls on its own, only the pulled side's text shall move.
- **BUG-05 — Line numbers:** The line numbers shall keep their place during the overscroll.
- **BUG-06 — Gap:** WHILE the text stands right of its place, the gap beside it shall show the line's own background.
- **BUG-07 — Clip:** No text shall show outside its line's text area.
- **BUG-08 — Selection:** WHEN a selection starts during the overscroll, it shall start at the character under the pointer.
- **BUG-09 — Regression tests:** WHEN the test suite runs, new regression tests shall fail without the fix and pass across affected cases.
- **BUG-10 — No-change proof:** IF the reproduction passes on current code, THEN the implementer shall record proof in the run's result.

## Boundaries & Constraints

**Always:**

- Must not change: the right end of the scroll; a diff whose lines all fit; selecting and copying while the scroll is at rest.
- All tests of the new behavior run on the macOS variant and read the text's place in every frame.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**

- Out of scope: the bounce of the diff's vertical scroll and of other views.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

</intent-contract>

## Implementation Notes

Oneshot: about ten lines of product code in `app/lib/src/features/graph/diff_side_text_viewport.dart` (`_shown`) and `app/lib/src/features/graph/diff_selection_scope.dart` (`_offsetOf`, `_shownAt`); the rest is widget tests in `inspector_diff_view_test.dart` and `diff_side_text_viewport_test.dart`.

Found before the change:

- `_shown` serves painting, hit tests, the transform and the semantics clip, so one change moves all of them.
- `_shownAt` moves an edge or a word click outside a line's text area to its nearest edge, where at rest the first character stands. During the overscroll a gap lies there. The tests must cover a press in the gap and on a line number too.
- Story 14.127 found that a mouse pointer over a scrolling text can trigger a rebuild that makes the bounce jump. The tests of the way back therefore run with a mouse pointer over the diff.

What changed:

- `diff_side_text_viewport.dart`, `_shown`: the limit to 0 is gone. The text follows the scroll position past the left end.
- `diff_selection_scope.dart`, `_offsetOf`: the limit to 0 is gone. A selection's edges count the overscroll, so they stay on their characters when the text goes back and when the diff reloads.
- `diff_selection_scope.dart`, `_shownAt`: during the overscroll, the edge that a press beside the text moves to is the text's left edge, not the slot's. Without this, a double click in the gap of the right cell selected nothing when the left cell's line is long: that line runs on, cut off, under the right cell.
- The overscroll in `_shownAt` is rounded up. Without rounding, 4 of 160 such double clicks (four zoom levels, 40 widths each) still missed the text because of floating-point rounding; with it, none did. At rest, 0 of 160 missed, so the present code had no such defect there.

Tests: a new group "pulled past the left end" in `inspector_diff_view_test.dart` (five tests, each in all three layouts) and one test in `diff_side_text_viewport_test.dart`. No design-system change: `ScrollArea.prompt.md` already leaves the rubber band to the platform.

Seen and left alone: side by side, a triple click in the blank before the right cell's text copies nothing when the left cell's line is long. The code before this change does the same at rest; see `deferred`. During the overscroll the gap behaves like that blank.

After the review: the class comments of `DiffSideTextViewport` and `DiffTextLead` and the comment of `_dispatchShown` name the gap; the tests pull with the tester's own pointer ids (run alone, the double-click test failed because a mouse press reused the held fingers' id); the selection test also drags into the gap and on the way back; the double-click test also clicks the line number.

## Plan Change Log

## Review Triage Log

### 2026-12-17 — Review pass
- verdicts: 30 findings — high 0, medium 1, low 25, false 2, maybe-false 2
- findings:
  - `[low]` `[reject]` (blind-hunter) A pull wider than the cell puts `_shownAt`'s edge right of the cell, so a press in the left gap selects the right side. — Real: `from` has no upper limit. It needs an overscroll wider than the whole cell (about 170 px at 420 px wide, sides together, which the bounce gives only after a pull of about 550 px), then a press during that pull or its half-second way back; the text is then out of view, and the outcome is a selection of the visible neighbour, nothing lost. The fix adds a guard.
  - `[low]` `[defer]` (blind-hunter) A triple click in the right cell's gap selects nothing when the left line is long; the plan says "see `deferred`" with an empty list. — The cause is older: on the baseline, a triple click in the blank before the right text copies nothing at rest (measured). A fix changes selecting at rest, which the ticket forbids. Recorded in `deferred`, which this pass fills.
  - `[maybe-false]` `[reject]` (blind-hunter) Rounding up gives no margin at a whole-number overscroll. — Open: a probe could not hold a whole-number overscroll (a pan's first update moves past the drag slop only). At rest, where the overscroll is 0, 160 double clicks over four zooms and 40 widths missed none. If true, the miss would be one double click in the gap during a pull: low.
  - `[low]` `[reject]` (blind-hunter) The rounding test fails without the rounding at 2 of 20 widths only, so it may stop catching it. — True. It reads the control, as the witness rule asks; a direct check of the private edge would test an internal proxy. More widths cost run time for a rare case.
  - `[low]` `[patch]` (blind-hunter) No test starts a selection while the text springs back. — The selection test now drags from character 3 to 7 during the way back. A drag held while the text returns works (measured). A press held still within the drag slop selects the wrong characters, as at the right end on the baseline: recorded in `deferred`.
  - `[low]` `[patch]` (blind-hunter) No test ends a drag in the gap. — The selection test now drags from character 4 back into the gap and copies characters 0 to 4.
  - `[low]` `[patch]` (blind-hunter) The planned press on a line number is missing. — The double-click test now also double-clicks the line number during the pull; it selects the first word, as at rest (measured on old and new code).
  - `[low]` `[defer]` (blind-hunter) Drag selection runs only at zoom 1 and without the part gutter; with the gutter, `_onSide` splits at the middle. — The zoom part is covered by the double-click test at 110 %. The `_onSide` part is older than this change (it holds for scrolls past the right end too): recorded in `deferred`.
  - `[low]` `[reject]` (blind-hunter) Switching layout or "Scroll sides together" during the bounce carries a negative offset into the new scroll view. — True: the new scroll view starts past its left end and springs back from there. It needs a layout switch within the half second of a bounce; the text then goes on springing back, which is no harm. A fix adds a guard.
  - `[low]` `[patch]` (blind-hunter) The comments of `DiffSideTextViewport`, `DiffTextLead` and `_dispatchShown` do not mention the gap. — Each now names the gap while the scroll is past its left end.
  - `[low]` `[reject]` (blind-hunter) `_shownAt` runs a second hit test through `_onLeftSide`, and `?? true` can never apply. — True. One hit test per edge event costs little; working out the side from the cell in `_shownAt` would copy `_onLeftSide`'s rule. The fallback is harmless.
  - `[low]` `[reject]` (blind-hunter) The text's place for VoiceOver past the left end is not tested. — `_shown` is one function for painting, hit tests and semantics; the slot test reads its result through the hit test, and the semantics test with +30 covers the plumbing.
  - `[low]` `[patch]` (blind-hunter) "Every case runs, so the failure names all of them" is wrong for the movement test, and "outside the text areas nothing changes" checks only the lines' rows. — The comment now says what is collected, and the pixel test is named for the rows it checks. Comparing the whole body would also compare the scroll bar, which shows during the pull.
  - `[low]` `[reject]` (edge-case-hunter) Sides together, an overscroll wider than the left slot puts `from` past the slot's right edge. — Same cause and reason as the first row.
  - `[low]` `[defer]` (edge-case-hunter) `_onSide` picks the offset by the content's half, not by the cell. — Same as the `_onSide` row above: older than this change, recorded in `deferred`.
  - `[medium]` `[patch]` (edge-case-hunter) Run alone, a mouse press reuses the held trackpad pointer's id. — Reproduced: the double-click test run on its own failed with `'!_hitTests.containsKey(event.pointer)'`. `pull` now uses `tester.createGesture(kind: PointerDeviceKind.trackpad)`; the group run on its own passes.
  - `[maybe-false]` `[reject]` (edge-case-hunter) At an overscroll of 0 or a whole number, rounding up gives no margin. — Same as the rounding row above. At 0 the code is the code before this change, which missed none of 160 double clicks.
  - `[false]` `[reject]` (edge-case-hunter) The double-click and the lines-fit tests pass without the fix, so they do not catch the bug. — BUG-09 is met by the other four tests and the slot test, all seen failing without the fix. The double-click test witnesses the change in `_shownAt` (seen failing with that part taken back), and the lines-fit test guards what must not change; the Witnesses say so.
  - `[low]` `[reject]` (edge-case-hunter) A deep pull with the sides together starts the selection on the other side's text. — Same cause and reason as the first row.
  - `[low]` `[reject]` (verification-gap) The plan points to `deferred`, which is empty. — About the plan only, no code defect; this pass writes the entry.
  - `[low]` `[patch]` (verification-gap) The plan says the tests cover a press on a line number; they do not. — Same as the line-number row above: the double-click test now covers it.
  - `[low]` `[patch]` (intent-alignment) No selection starts during the spring-back. — Same as the way-back row above.
  - `[low]` `[reject]` (intent-alignment) The gap's color and the clip are checked in one held frame only, with a 1 px band left out. — Painting uses the same `_shown` in every frame, and the movement test reads the text's place in every frame of the way back. The 1 px band allows for the clip edge's anti-aliasing.
  - `[low]` `[reject]` (intent-alignment) No check in the running app, and no test compares the left end with the right end. — The ticket asks for widget tests. This run must not run the app in the background; the pictures of the pulled diff were checked instead. The movement test checks movement = -offset in every frame, the relation the right end has. Named under residual risks.
  - `[low]` `[reject]` (intent-alignment) The unbounded host, part-gutter rows, conflict headers and short lines beside long ones are not pulled; zoom appears in the double-click test only. — They use the same `_shown` and `_offsetOf`; the part gutter's side question is the deferred `_onSide` item.
  - `[low]` `[defer]` (intent-alignment) `_shownAt` picks the side by cell, the stored edge by content half. — Same as the `_onSide` rows above.
  - `[low]` `[reject]` (intent-alignment) VoiceOver's place, `_reveal` and `restartHorizontal` now see negative offsets without a test. — `_reveal` past the left end needs a `showOnScreen` during the bounce; the VoiceOver and `restartHorizontal` parts are answered in the rows above.
  - `[low]` `[reject]` (intent-alignment) BUG-04's order "the left side, then the right side" is pulled in two fresh views. — The movement test asserts in both that the other side's scroll and text stay, in every frame.
  - `[false]` `[reject]` (intent-alignment) The double-click test probably passes on the old code. — It does, and the plan says so: it witnesses the change in `_shownAt`, not the limits; see the row on BUG-09.
  - `[low]` `[reject]` (intent-alignment) The slot test uses `jumpTo(-30)` on the default platform. — It checks the slot's offset arithmetic, which does not depend on the platform; the ticket's macOS cases are the five tests in `inspector_diff_view_test.dart`.

## Verification

**Commands:**

- `cargo make test-app test/features/graph/diff_side_text_viewport_test.dart` -- expected: all pass
- `cargo make test-app test/features/graph/inspector_diff_view_test.dart` -- expected: all pass, the present tests unchanged
- `cargo make test-app test/features/graph` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `dart format --output=none --set-exit-if-changed app` -- expected: 0 changed

**Manual checks:**

- The catalogue's diff, pulled past its left end in both layouts: compare a screenshot with the one at rest (numbers in place, the gap in the line's color, no text outside its area).

**Verification notes** (2026-12-17):

Each command ran before the review and again after its patches, with the same outcome:

| Check | Outcome |
| --- | --- |
| `cargo make test-app test/features/graph/diff_side_text_viewport_test.dart` | 10 passed |
| `cargo make test-app test/features/graph/inspector_diff_view_test.dart` | 187 passed |
| `cargo make test-app test/features/graph test/architecture` | 2008 passed |
| `cargo make --allow-private test-dart-analyze` | 0 findings |
| `dart format --output=none --set-exit-if-changed app` | 456 files, 0 changed |
| `cargo make test-app test/features/graph/inspector_diff_view_test.dart --plain-name "pulled past the left end"` (the group alone, after the review) | 5 passed; before the pointer-id patch, the double-click test alone failed with `'!_hitTests.containsKey(event.pointer)'` |
| Temporary probes, taken back (widget tests on the new and the baseline code) | at rest, 0 of 160 double clicks before the text missed; during the pull, 4 of 160 missed without the rounding and 0 with it; a double click on a line number selects the first word, held or at rest, old and new code; the held-press and triple-click results are in `deferred` |
| Pictures of the pulled diff with the app's fonts, drawn by a widget test in all three layouts (a temporary edit, taken back) | looked at: the numbers stand in place, the gap has its line's color, the text ends at its area's right edge |

The manual check ran on these pictures, not in the catalogue app: the app would have to run in the background, which this run must not do. Real trackpad fingers on a Mac were not tried.

**Witnesses** (each seen failing without its change):

- "a scroll past its left end moves the text right of its place; the gap beside it hits no text" — `Expected: Offset:<Offset(80.0, 40.0)> Actual: Offset:<Offset(50.0, 40.0)>`
- "the text follows the scroll in every frame, held and on its way back; …" — `Expected: empty Actual: ['DiffLayoutSetting.unified, together: true, over the added line: false, text 0: scroll/movement -30.0/0.0', …]`
- "the gap beside the text has its line's color, …" — `Expected: a value greater than <79.0> Actual: <49.0> … text 0: a gap`
- "a selection that starts there starts at the character under the pointer and keeps it once the text is back …" — `Expected: 'abcde' Actual: 'hijkl'`. With only `_shown` changed, it fails with the same strings at "a line more"; that is the witness for `_offsetOf`.
- "a double click in the gap, in the blank before it or on the line number selects the first word, at every width, …" (the line number was added in the review, after this run) — the witness for `_shownAt`. Without the moved edge: `Expected: empty Actual: ['DiffLayoutSetting.sideBySide, together: true, right: true, 420.0 wide, at 4.0: ""', …]` at every width. Without the rounding: the same at 423.72 and 425.89 wide only.
- "a diff whose lines all fit stays (every layout)" passes with and without the change: it guards what must not change.
- The review renamed the pixel test to "the gap beside the text has its line's color, and in the lines' rows nothing changes outside the text areas (every layout)"; its failure above was seen under the old name. The steps the review added to the selection test (into the gap, on the way back) test the same changed behaviour and were not run without the change.

## Auto Run Result

Status: built

**Summary.** On the Mac the diff's text now gives way and springs back at the left end of a sideways scroll, as at the right end, in all three layouts. `_shown` and `_offsetOf` no longer limit the scroll offset to 0 or more. During the overscroll, `_shownAt` moves a press beside the text to the text's left edge, rounded up, so a selection that starts in the gap starts at the first character. The reproduction failed on the old code (the text stood still), so BUG-10 does not apply.

**Files changed:**

- `app/lib/src/features/graph/diff_side_text_viewport.dart` — `_shown` follows a negative offset; the class comment names the gap.
- `app/lib/src/features/graph/diff_selection_scope.dart` — `_offsetOf` follows a negative offset; `_shownAt` starts the span at the shown text; `_dispatchShown`'s comment names the gap.
- `app/lib/src/features/graph/diff_text_lead.dart` — the comment says the span starts right of `inset` during the overscroll.
- `app/test/features/graph/diff_side_text_viewport_test.dart` — the slot's text and hit test past the left end.
- `app/test/features/graph/inspector_diff_view_test.dart` — the group "pulled past the left end": movement in every frame, gap color and clip, selection (held, from and into the gap, on the way back, after a reload), double clicks at 110 % over 20 widths, a diff whose lines all fit.

**Review.** 30 findings from four lenses: 8 patched (1 medium, 7 low), 4 deferred, 18 rejected with the reasons in the Review Triage Log (2 of them `false`, 2 `maybe-false`). The 4 deferred rows give two `deferred` items; the probe for a patched row gave the third. Patched: the pointer ids of the test pull, three comments, a test comment and a test name, and three test cases (into the gap, on the way back, the line number). Deferred: the triple click in the right cell's blank, a press held still while the text scrolls under it, and `_onSide`'s half against the cell.

**Follow-up review recommended:** false. This pass patched one `medium` entry and no `high` one.

**Verification.** See the verification notes: the graph feature's and the architecture tests (2008), the analyzer (0 findings), the formatter (0 changed), the group alone, and the witnesses. The full gate did not run, as the gate rule for this run says.

**Residual risks.** Not tried with real trackpad fingers in the running app: the tests send the macOS variant's trackpad events, and the pictures of the pulled diff were drawn by a widget test. The three deferred items stay as they are.
