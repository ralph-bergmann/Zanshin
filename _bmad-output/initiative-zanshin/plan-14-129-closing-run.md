---
title: "Story 14.129 closing run: a triple click beside the right cell's text, a held press under a moving text, and the side of an edge in the left cell past the middle"
type: bugfix
ticket: ''
created: '2026-12-17'
status: built
baseline_revision: 'be40de735c611841c87641b79bcaa355f72b68d7'
route: oneshot
route_source: auto
risk: low
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - _bmad-output/project-context.md
warnings: [multiple-goals]
deferred:
  - summary: >-
      Side by side, a double or a triple click right of a short right text's end copies nothing when the left cell's
      line is long.
    evidence: |-
      Temporary widget test on this run's code (removed): a removed line of 120 characters beside the added line
      `short`, clicks 20 px right of `short`; the copy was null for two and three clicks, the sides together and
      apart. The long left line's rect holds the point and passes the click on (`_pastLeftText`); the right text's rect
      does not hold it, and `_shownAt` leaves it alone because it lies inside the shown span. Older than this run and
      outside its three items.
    location: >-
      app/lib/src/features/graph/diff_selection_scope.dart: `dispatchSelectionEventToChild`, `_shownAt`
    severity: low
    resolved: >-
      2026-12-18 — handed on (Ralph): Bug 14.131, item 1.
  - summary: >-
      A triple click on the line number of a short line whose text is scrolled wholly out of view selects a
      neighbouring line.
    evidence: |-
      Review finding (edge-case lens), checked with a temporary widget test (removed): lines `text`, `ab`, `text`,
      scrolled 200 px right, three clicks on the middle line's number copy the long neighbour line, unified and side by
      side. The copy is the same with and without this run's line-click change: no text rect holds the point, so
      Flutter picks the nearest text, which is a neighbour. Older than this run and outside its three items.
    location: >-
      app/lib/src/features/graph/diff_selection_scope.dart: `_dispatchShown` (Flutter's
      `MultiSelectableSelectionContainerDelegate` picks the nearest text)
    severity: low
    resolved: >-
      2026-12-18 — handed on (Ralph): Bug 14.131, item 2.
---

<intent-contract>

## Intent

**Problem:** Three items Story 14.129 deferred, all in the diff's text selection (`app/lib/src/features/graph/diff_selection_scope.dart`).

1. Side by side, a triple click in the blank before the right cell's text (or on its line number) copies nothing when the left cell's line is long, at rest and in the gap during an overscroll. Unified and the left cell copy the whole line.
2. A mouse press held still (within the drag slop) while the text scrolls under it, then dragged, starts the selection at the pointer's place after the scroll, not at the character pressed.
3. `_onSide` stores a selection edge with the offset of the content's half, while `_onLeftSide` and `_shownAt` go by the cell. With the part gutter the left cell runs past the middle, so with the sides apart an edge there moves with the right side's scroll.

**Approach:**

1. `_dispatchShown` moves a triple click (`SelectParagraphSelectionEvent`) outside the span where its line's text shows into that span, as it does for a word click; the whole line is selected, as in unified and the left cell.
2. A start edge that Flutter sends again at the press's place when the drag starts lands where the pressed character shows now (its stored content point), not at the press's global place.
3. `_onSide` decides the side by the cell under the edge, as `_onLeftSide` does.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Also never: work beyond the three items; a change of Story 14.129's code beyond what an item needs; publishing to claude.ai.

</intent-contract>

## Implementation Notes

Oneshot: each item is a few lines in `diff_selection_scope.dart`; the rest is widget tests in `app/test/features/graph/inspector_diff_view_test.dart` (macOS variant, `_ZoomedDiff`, the `pull`/`drag`/`copy` helpers of the Story 10.52 group).

**Item 1**
- Real. Flutter gives a line click to the first text whose rect holds the point, else to the nearest text. Side by side, a long left line's rect reaches under the right cell; `dispatchSelectionEventToChild` passes the click on (`_pastLeftText`), and the right text's rect does not hold a point in its blank or on its number, so nothing was selected.
- `_dispatchShown` now moves a `SelectParagraphSelectionEvent` outside the shown span onto the span's edge, as it does a word click; the whole line is selected, so no edge follows. Unified and the left cell gave the whole line already and still do.
- Found while checking, not fixed (outside the item): past the end of a short right text, with a long left line, a double or a triple click copies nothing too (temporary probe, sides together and apart). The point lies inside the shown span, so `_shownAt` does not move it. Recorded under `deferred`.

**Item 2**
- Real. On the Mac, a press collapses the selection at once (start and end edge at the press), and `_DiffSelectionDelegate` stores that start in the content's coordinates. When the drag starts, Flutter sends the start edge again at the press's global place (`DragStartBehavior.down`), and that place shows another character once the text has scrolled.
- New `_pressAt`: the global place of the last start edge, reset by any event that is not an edge. A start edge at that same place again is moved to where the stored start shows now (`_shown`, taken out of `_edgesWhereShown`). Every other start edge passes as before.
- The earlier evidence's side-by-side right-end case ("copied nothing with either move") did not show up: with a frame pumped before the press and five characters shown at rest, all twelve cases (both ends, three layouts, either side) fail without the change and pass with it. Without a frame before the press, the press reaches no line yet (the lines register with the selection after the first frame), which may explain the earlier probe.
- `pull` in the test group got a `by` parameter, so a test can pull left at the right end.

**Item 3**
- Real. `_onSide` now asks `_onLeftSide`, so an edge stored in the left cell right of the middle keeps the left side's offset. With the part gutter the left cell's text shows a few px past the middle (the test checks more than 2 px).
- `_onSide` takes the global point now, as `_onLeftSide` does.

**Review patches**
- The held press's start keeps its cell: a pressed character scrolled out of view gives way to the nearest one its cell shows (`_spanAt`, taken out of `_shownAt`). Without it, side by side, the start moved into the right cell and the copy was empty.
- `pointerEnded` resets `_pressAt`, so a later press at the same pixel (a shift-click after a scroll) is not taken for the drag's resend.
- `startsLeft` takes the side `_onSide` found (one hit test, one rule); `DiffTextLead`'s doc names the line click.

## Review Triage Log

### 2026-12-17 — Review pass
- verdicts: 22 findings — high 0, medium 4, low 12, false 6, maybe-false 0
- findings:
  - `[medium]` `[patch]` (blind) The held press's remapped start can land in the other cell: side by side, a press on the left cell's last character shown while the text moves right puts the start in the right cell — confirmed by the new test "side by side, a press held still on the left cell's last character shown …" (copy null). Fixed: the remapped point is clamped into the span of the cell at the press's x (`_spanAt`).
  - `[low]` `[patch]` (blind) `_pressAt` survives the pointer going up, so a shift-press at the same pixel after a scroll is taken for a drag's resend — confirmed by the new test "a shift-drag from where the last click was …" (copied `hijklmno` for `klmno`). Fixed: `pointerEnded` resets `_pressAt`.
  - `[low]` `[patch]` (blind) `updateLastSelectionEdgeLocation` runs `_onLeftSide` twice (once in `_onSide`, once for `startsLeft`); two rules that can drift apart. Fixed: `startsLeft` takes `!local.right`; both are null only without a box, so the value is the same.
  - `[low]` `[patch]` (blind) The item-3 test only checked a non-empty copy. Fixed: it asserts the exact characters (`text.substring(10, end)`, `end` from the paragraph at the press).
  - `[false]` `[reject]` (blind) The line-click path may miss the text by rounding at other widths or zoom levels — the triple-click test now runs 20 widths at 110 % zoom, every layout, either side, at rest and pulled: all pass.
  - `[false]` `[reject]` (blind) The new tests repeat local helpers (`edgeOf`, the click loop) — the file defines such helpers per test throughout; no caller diverges.
  - `[low]` `[patch]` (blind) The comment on the line-click branch was hard to read and named only side by side. Fixed: rewritten (the line's own text takes the click on its first or last character shown; why side by side needs it).
  - `[low]` `[patch]` (blind) The held-press test says every case runs, yet `expect(moved…)` stops it. Fixed: the comment names that check as a precondition that stops the test.
  - `[medium]` `[patch]` (edge) The start edge clamps into the other side's text and `startsLeft` flips, so the copy takes the wrong side — same root cause as the first blind finding; same fix.
  - `[low]` `[defer]` (edge) Zero-width or hidden text misses the moved point: a short line scrolled wholly out of view selects a neighbour line on a triple click on its number — temporary probe: unified and side by side copy the neighbour, with and without this run's change. Older than this run; recorded in `deferred`.
  - `[low]` `[reject]` (edge) An empty added line beside a long removed line copies nothing on a triple click on its number — temporary probe: unified and the left cell copy an empty string there, the right cell nothing; no character reaches the clipboard either way, and it was so before this run. Rare and not worth a branch.
  - `[medium]` `[patch]` (edge) A pressed character scrolled out of view makes the selection start on another character or side — same root cause as the first blind finding; the clamp keeps the side, and the nearest character shown is the intended start.
  - `[medium]` `[patch]` (verification-gap) No test covers the remapped start leaving its cell — same root cause as the first blind finding; the new test covers it, the sides together and apart.
  - `[false]` `[reject]` (verification-gap) The plan lists no witnesses — written at finalize, under Verification notes.
  - `[false]` `[reject]` (intent) Item 1's fix changes selecting at rest, which Story 14.129's ticket must not change — that constraint belonged to Story 14.129's own run; this run's intent asks to fix item 1, which is at rest.
  - `[low]` `[patch]` (intent) The trailing gap and the right end are not tested for the line click, and `DiffTextLead`'s doc names only edges and word clicks. Fixed the doc; the trailing side runs through the same `_spanAt` clamp as edges and word clicks, which their tests cover.
  - `[low]` `[defer]` (intent) The blank after a short right text's end still copies nothing — the intent names only the blank before the text and the gap; already recorded in `deferred` during implementation.
  - `[false]` `[reject]` (intent) No red run of the item-1 test is recorded — recorded under Witnesses at finalize (10 failing cases).
  - `[low]` `[patch]` (intent) The held-press test does not cover a drag that started (8 px) before the text moved. Fixed: the test runs both moves, 1 px and 8 px, at both ends; a drag after the bounce, in range or vertically runs the same `_atPressed` path, so no case was added for those.
  - `[low]` `[patch]` (intent) Item 3's fix also changes a conflict header, whose one cell spans the middle. Fixed: the item-3 test has a header case, red with the old half rule (`klmno` for `klmnopqr`).
  - `[low]` `[reject]` (intent) The item-3 test scrolls in range only — the side rule in `_onSide` is the same for every scroll offset; another offset runs no other line.
  - `[false]` `[reject]` (intent) The run's records (Auto Run Result, checks) are missing — written at finalize.

## Verification

**Commands:**
- `cargo make test-app test/features/graph` -- expected: all pass, the new tests among them
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `dart format --set-exit-if-changed` on the touched Dart files -- expected: no change

**Verification notes**

Checks run (the gate rule: targeted checks only, no `cargo make test`, `test-full` or `coverage`):
- `cargo make test-app test/features/graph` before review: 2007 tests passed. After the review patches: 2009 tests passed.
- `cargo make test-app test/features/graph/inspector_diff_view_test.dart test/features/graph/diff_side_text_viewport_test.dart` after the last analyzer fix: 202 tests passed.
- `cargo make --allow-private test-dart-analyze`: 2 findings, then 1 after the review patches (`omit_obvious_local_variable_types`), each fixed; last run 0 findings.
- `dart format --set-exit-if-changed` on `diff_selection_scope.dart`, `diff_text_lead.dart`, `inspector_diff_view_test.dart`: 0 changed.
- Temporary probe tests (removed): the blank after a short right text's end; the number of an empty line; a short line scrolled out of view.

Witnesses:
- "a triple click in the blank before the text or on the line number selects the whole line, at rest and in the gap …" — before the fix, 10 cases failed, every side-by-side right-cell case (sides together and apart, at rest and pulled, before the text, on the number, in the gap): copied `"null"` for the whole added line.
- "a press held still while the text moves under it, then dragged, selects from the character pressed, at either end …" — with `_atPressed` taken out for one run, all 12 cases with the 1 px move failed: left end copied `oldabcde` / `newabcde` for `abcde`, right end `78` for `23456`.
- "side by side with the sides apart, a selection from left text right of the middle keeps its characters after the right side scrolled …" — with the old half rule in `_onSide`: `Expected: 'klmn'  Actual: ''` (part gutter), and with the header case first `Expected: 'klmnopqr'  Actual: 'klmno'` (conflict header).
- "side by side, a press held still on the left cell's last character shown while the text moves it out of view, then dragged, selects on the left side …" — before the clamp: `Expected: non-empty  Actual: <null>` (together: true). It passes with `_atPressed` taken out too: it guards the review patch, not item 2.
- "a shift-drag from where the last click was, after the text scrolled, starts at the character there now" — before `pointerEnded` reset `_pressAt`: `Expected: 'klmno'  Actual: 'hijklmno'`.

## Auto Run Result

Status: built

**Items**
1. Fixed (4a50605b): a triple click in the blank before the right cell's text, on its number or in the overscroll gap selects the whole line, as unified and the left cell do.
2. Fixed (4a50605b): a press held still while the text scrolls under it, then dragged, starts at the character pressed, at either end, in every layout. The earlier probe's side-by-side right-end case ("copied nothing with either move") did not show up once a frame was pumped before the press; with the 1 px and the 8 px move all cases pass.
3. Fixed (4a50605b): a selection edge takes the side of the cell under it, so with the sides apart an edge in the left cell past the middle (beside the part gutter, or in a conflict header) keeps the left side's offset.

**Summary:** `_dispatchShown` moves a line click outside the shown span onto its first or last character shown. `_atPressed` moves the start edge Flutter sends again at drag start to where the pressed character shows now, clamped into its own cell, and `pointerEnded` ends that press. `_onSide` asks `_onLeftSide`, the cell rule.

**Files changed**
- `app/lib/src/features/graph/diff_selection_scope.dart` — line clicks in `_dispatchShown`; `_pressAt` and `_atPressed`; `_spanAt` and `_shown` taken out; `_onSide` by cell.
- `app/lib/src/features/graph/diff_text_lead.dart` — the doc names the line click.
- `app/test/features/graph/inspector_diff_view_test.dart` — five new or extended widget tests (Witnesses), `pull` with a `by` distance.

**Review:** 22 findings (thorough: blind, edge, verification-gap, intent). Patched: 1 entry at medium (the held press's start leaving its cell, 4 findings), 8 at low (`_pressAt` after pointer up, one hit test for `startsLeft`, exact characters in the item-3 test, the line-click comment, the precondition comment, `DiffTextLead`'s doc, the 8 px move, the conflict header case). Deferred: 2 (a scrolled-out short line's number selects a neighbour; the blank after a short right text, already recorded). Rejected: the rounding of the line click (false: 20 widths at 110 % pass), repeated local test helpers (false: the file's pattern), the at-rest constraint (false: Story 14.129's own), the plan's missing records (false, three findings: written at finalize), the empty line's number (low: no character reaches the clipboard either way, older than this run), item 3 in range only (low: one rule for every offset).

**Follow-up review:** false — one medium entry patched, no high.

**Verification:** see Verification notes; all targeted checks green at the end.

**Residual risks:** `_atPressed` recognises Flutter's resend by an equal global position; a selection event that is not an edge in between, or the pointer going up, ends it. If Flutter changes how a drag start resends the press, a held press falls back to the old behaviour (start at the pointer), not to a wrong side. The full gate runs at the end of the story loop.
