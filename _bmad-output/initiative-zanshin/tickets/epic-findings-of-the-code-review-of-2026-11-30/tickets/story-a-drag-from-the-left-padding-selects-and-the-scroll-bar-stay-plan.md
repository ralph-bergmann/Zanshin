---
title: 'A drag from the left padding selects, and the scroll bar stays on a sync switch'
type: bugfix
ticket: '38'
created: '2026-12-05'
status: done
baseline_revision: 'cc5bc0beca833e04c0cf4c2dfee2c52427ef20fd'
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
warnings: [oversized]
deferred:
  - summary: >-
      With the part gutter and the sides apart, a selection edge in the left cell's last 16 px is stored as a right-side
      point (`_onSide` splits at the content's middle), while `startsLeft` now takes the cell's side; the stored start
      edge could be replayed with the right side's offset while the left side auto-scrolls.
    evidence: |-
      Unverified (all three code lenses raised it). `_edgesWhereShown` replays stored edges only when selectables are
      added or changed during a drag; a selectable that already holds the start keeps it in its own text positions.
      What would settle it: a held drag from the left padding, gutter on, sides apart, auto-scrolling while new rows
      build. Story 14.35 lists the same 16 px band for the wheel routing (`DiffSideScrolls`) as a residual risk.
    location: >-
      app/lib/src/features/graph/diff_selection_scope.dart (_DiffSelectionDelegate._onSide)
    severity: medium (unverified)
    resolved: >-
      2026-12-05 — rejected (plan-14-38-closing-run): the stored edge is replayed only to texts that have not had the
      start yet; the rows are built at once, so a held drag with the left side auto-scrolling keeps its start (guard
      test, commit c914c85d).
  - summary: >-
      A scroll area's bar reads its position when it paints, but it repaints only on a rebuild or a scroll: content
      that becomes scrollable without either leaves the bar stale until the next scroll.
    evidence: |-
      Pre-existing (the build-time read had the same gap). The sync switch rebuilds the bar, so this story's case is
      fixed. Found by inspection in review; not run.
    location: >-
      packages/zanshin_ui/lib/src/controls/zs_scroll_area.dart (_Bar, _ScrollAreaView.metricsChanged)
    severity: low
    resolved: >-
      2026-12-05 — fixed (plan-14-38-closing-run, commit 2708ed0d): a metrics change rebuilds the area's bars, so
      content that grows without a scroll shows its thumb at once.
  - summary: >-
      Check for Ralph after the loop (the story is [UI]): in the running app, on a mutable change whose hunks show the
      part boxes, scroll a long line on both sides sideways and drag from the left cell's right padding to the left;
      then switch "Scroll sides together" both ways (options menu and Settings) with "Show scroll bars: Always" and see
      the bottom bar stay.
    evidence: |-
      The ticket asks for Marionette or Computer Use. This unattended run starts no app. Defect 1 reproduced in a
      widget test only with the part gutter; without it the drag already worked. If Ralph's row had no part boxes, the
      cause is something else.
    severity: low
    resolved: >-
      2026-12-07 — checked in the running app (Claude, Marionette): the drag works with the part boxes, and the bottom
      bar stays through both switches. The macOS setting "Show scroll bars" was left as it is, not set to Always.
---

<intent-contract>

## Intent

**Traces:** R5

**Problem:** Two defects in the side-by-side diff, seen in the running app. (1) A drag that starts in the left cell's right padding (past its last shown character) and moves left selects nothing and copies nothing, while the right cell has text on that row. (2) After "Scroll sides together" is switched, either way, the horizontal scroll bar is gone until the first scroll.

**Approach:** Reproduce each in a widget test first. (1) The likely cause holds for the part gutter: it moves the cells' meeting point 16 px right of the content's middle, so the left cell's padding and last shown characters lie right of the middle, and the start edge sets `startsLeft` to false: the left text's selection is hidden and the copy keeps the right side. The start edge's side then comes from the cell under it (a cell that starts left of the middle is left), and from the middle only off every cell. (2) The bar reads its scroll position at build; a switch swaps the scroll controllers, the new scroll views get their dimensions in the layout after that build, and nothing rebuilds the bar. The bar's painter reads the position at paint time instead.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Also never: change the copy rules (Stories 14.5, 14.34) or what the scroll bar looks like (ticket non-goals); change the wheel routing of the apart mode (`DiffSideScrolls`) or the edge storage (`_onSide`), which the gutter shifts the same way but which the ticket does not name; publish to claude.ai.

**Acceptance:**
- WHEN side by side a drag starts in a cell's right padding, past its last shown character, and moves left within that cell's text, while the other cell of the row has text, the copy shall be that cell's shown characters from the drag's end to its last shown character, with and without the part gutter, with the sides together or apart.
- WHILE scroll bars always show, WHEN "Scroll sides together" is switched either way, the bottom bar shall show without a scroll: one bar together, the split bar apart.

</intent-contract>

## Implementation Notes

Oneshot: about 20 lines of product code in two files plus two widget tests.

- `app/lib/src/features/graph/diff_selection_scope.dart` -- `_leftOfMiddle` decides by the cell under the point (`_leadAt`), else by the middle.
- `packages/zanshin_ui/lib/src/controls/zs_scroll_area.dart` -- `_BarPainter` holds the controller and calls `_barPosition` in `paint`.
- `app/test/features/graph/inspector_diff_view_test.dart` -- `_ZoomedDiff` gains `partPicked` (the part gutter); a witness per defect.

As built:

- **Item 1 reproduced only with the part gutter.** Without it (together or apart, left or right cell) the drag from the padding already copied the shown characters: the cells meet at the content's middle, so the padding lies left of it. With the gutter (a hunk with a part, `partPicked` set) the left cell runs to the middle + 16, its shown end and padding lie right of the middle, the start edge set `startsLeft` to false, the left text's selection was painted transparent, and the copy (right side kept) was empty. In the app the working-copy change is mutable, so its hunks show parts: that is Ralph's case. The right cell's padding works in every variant.
- `_leftOfMiddle` became `_onLeftSide`: the cell under the point (`_leadAt`) decides, by whether it starts left of the middle (a conflict header's one cell does); off every text cell (the gutter strip, a gap row, an empty side cell, which carries no `DiffTextLead`) the middle decides, as before.
- Side effect, now witnessed: a side-by-side drag that starts on a conflict header right of the middle keeps the header (its one cell starts left of the middle); before, it copied nothing. It feeds only `startsLeft` for a start edge; word and line clicks keep their side rule.
- **Item 2 reproduced both ways** under "Show scroll bars: Always" (`ScrollerStyle.legacy`): after a switch no horizontal thumb was painted. `_BarPainter` took `_barPosition(controller)` at build; the swapped-in scroll views attach at build but get their dimensions in layout, so the position was null and nothing rebuilt the bar until a scroll notified the controller. The painter now holds the controller and reads the position in `paint`, after layout. In overlay style the bar is hidden at rest before and after a switch, unchanged.
- Not changed (out of the ticket): `_onSide` (edge storage per side) and `DiffSideScrolls` (wheel routing apart) still split at the middle; with the gutter the left cell's last 16 px count as right there. Story 14.35 lists this as a residual risk.

## Verification

**Commands:**
- `flutter test test/features/graph/inspector_diff_view_test.dart` (in `app/`) -- expected: all pass.
- `flutter test test/features/graph test/features/undo_timeline test/features/settings test/widgetbook` (in `app/`) -- expected: all pass.
- `flutter test` (in `packages/zanshin_ui/`) -- expected: all pass.
- `cargo make --allow-private test-dart-analyze`, `cargo make --allow-private test-ui-analyze` -- expected: no finding.
- `dart format --set-exit-if-changed lib test` in `app/` and `packages/zanshin_ui/` -- expected: no change.

**Manual checks (if no CLI):**
- This unattended run starts no app; the running-app check goes to `deferred` for Ralph.

## Auto Run Result

Status: built

**Items:**
1. Left padding drag: **reproduced and fixed, with the part gutter only.** With part boxes shown (a mutable change), the cells meet 16 px right of the content's middle, so the left cell's padding and last shown characters lie right of it. A start edge there set the copied side to right: the left text's selection was invisible and the copy empty. Without the gutter the same drag already worked, together or apart, in both cells, so that case is not a defect. The right cell's padding works in every case.
2. Scroll bar on a sync switch: **reproduced and fixed, both ways**, with "Show scroll bars: Always". The bar now shows in the switch's own frame: one bar together, the split bar apart.

**Summary:**
- `_DiffSelectionDelegate._onLeftSide` (was `_leftOfMiddle`) takes a start edge's side from the text cell under it, by whether the cell starts left of the middle. Off every text cell the middle decides, as before.
- This also fixes a drag that starts on a side-by-side conflict header right of the middle (it copied nothing).
- `ZsScrollArea`'s bar painter reads the scroll position at paint time, after layout. Before, it read the position at build, before the swapped-in scroll views had their dimensions.

**Files changed:**
- `app/lib/src/features/graph/diff_selection_scope.dart` -- `_onLeftSide`; the `startsLeft` doc.
- `packages/zanshin_ui/lib/src/controls/zs_scroll_area.dart` -- `_BarPainter` holds the controller and reads the position in `paint`.
- `app/test/features/graph/inspector_diff_view_test.dart` -- `_ZoomedDiff.partPicked`; the padding-drag witness, the scroll-bar witness, a header drag from right of the middle.

**Review:** 25 findings: 1 medium, 17 low, 3 false, 4 maybe-false.
- Patched:
  - medium: a witness for the header drag from right of the middle;
  - low: the padding test reads the selection colour; the bar test asserts without a second frame.
- Deferred:
  - `_onSide`'s middle split with the gutter apart (maybe-false; medium if true);
  - the bar after a content change with no rebuild (low, pre-existing);
  - Ralph's running-app check.
- Rejected, with reasons in the triage log:
  - `repaint: controller` (a refactor, nothing measured);
  - the 6-high thumb matcher;
  - `clip + 7`, the test name, the overlay style (false);
  - a padding drag into the other cell (the existing rule);
  - no `zanshin_ui` test of its own;
  - the empty left cell in the gutter band (rare, needs a marker);
  - the plan wording on empty cells (fixed in the notes);
  - the switch routes, and the shared package's reach.

**Follow-up review recommended:** false. One medium entry was patched and no high.

**Verification:** see Checks run and Witnesses below. The full gate was not run (gate rule).

**Residual risks:**
- Not checked in the running app (deferred to Ralph). If his row had no part boxes, defect 1 has another cause.
- With the gutter and the sides apart, the 16 px band still counts as right for edge storage (`_onSide`) and wheel routing (`DiffSideScrolls`).
- An empty left cell's part in that band still counts as right for the start side.

## Verification Notes

**Checks run (2026-12-05):**
- `flutter test test/features/graph/inspector_diff_view_test.dart` (in `app/`) -- 156 passed.
- `flutter test test/features/graph test/features/undo_timeline test/features/settings test/widgetbook` (in `app/`) -- 2243 passed, 3 skipped (pre-existing).
- `flutter test` (all of `app/`, since `ZsScrollArea` serves every scroll area) -- 3240 passed, 32 skipped (pre-existing).
- `flutter test` (in `packages/zanshin_ui/`) -- 536 passed.
- `cargo make --allow-private test-dart-analyze` -- 0 findings (after removing one redundant argument in the new test); `cargo make --allow-private test-ui-analyze` -- 0 findings.
- `dart format --set-exit-if-changed lib test` in `app/` and `packages/zanshin_ui/` -- 0 changed (after formatting the new test once).
- No Rust, FFI or schema change: no cargo checks, codegen or parity oracle. Full gate not run (gate rule).

**Witnesses** (both in `app/test/features/graph/inspector_diff_view_test.dart`, written and run red before the change):
- `side by side, a drag from a cell's right padding beside text in the other cell selects from its last character shown, with and without the part gutter, the sides together or apart` (group `scrolled sideways, the selection holds no hidden character`): red before the change at `gutter: true, together: true, left: true`, `Expected: 'ijklmno' Actual: <null>`; the four cases without the gutter passed before it.
- `with scroll bars always shown, a switch either way shows the bottom bar at once: the split bar apart, one bar together` (group `Scroll sides together off`): red before the change at `together: false` (together → apart), `Expected: Object or closure painting: 'a "something" step'` (no horizontal thumb); run once more with the order apart → together and `zs_scroll_area.dart` stashed: red at `together: true`, the same failure.

**Review patches (2026-12-05), each seen red with its change taken back:**
- The padding-drag test also reads the dragged paragraph's selection colour (before the copy): with `diff_selection_scope.dart` stashed, `gutter: true, together: true, left: true: the selection shows`, `Expected: a value greater than <0> Actual: <0.0>`.
- `a drag past the middle in a side-by-side conflict header or a unified line ends at the pointer; a triple click there copies the header` gains a side-by-side drag that starts right of the middle and moves left: with `diff_selection_scope.dart` stashed, reason 'a drag from right of the middle', `Expected: 'fghijklmnopqrst' Actual: <null>`.
- The scroll-bar test no longer pumps a second frame after `pumpWidget`: the bar shows in the switch's own frame. With `zs_scroll_area.dart` stashed it stays red (`Expected: Object or closure painting`).
- Checks after the patches: `flutter test test/features/graph/inspector_diff_view_test.dart` -- 156 passed; `flutter test test/features/graph test/features/undo_timeline test/features/settings test/widgetbook` -- 2243 passed, 3 skipped; `cargo make --allow-private test-dart-analyze` -- 0 findings; `dart format --set-exit-if-changed lib test` (in `app/`) -- 0 changed. `packages/zanshin_ui` untouched by the patches.

## Review Triage Log

### 2026-12-05 — Review pass
- verdicts: 25 findings — high 0, medium 1, low 17, false 3, maybe-false 4
- findings:
  - `maybe-false` `defer` (blind) `_onSide` still splits stored edges at the middle, so with the gutter and the sides apart a start edge in the left cell's last 16 px is stored as right while `startsLeft` is now left; `_edgesWhereShown` would replay it with the right side's offset while the left side auto-scrolls — `_edgesWhereShown` runs on `ensureChildUpdated` / `didChangeSelectables` (selectables added during the drag); a selectable already holding the start keeps it in its own text positions. What would settle it: a held drag from the left padding with the gutter, apart, auto-scrolling over several rows that build during the drag. Medium if true; deferred.
  - `low` `defer` (blind) Reading the position at paint time helps only when the bar is repainted in the frame where the dimensions arrive; a content size change without a scroll or a rebuild still leaves a stale bar — real but pre-existing (the build-time read had the same gap); the sync switch rebuilds the bar. Deferred.
  - `low` `reject` (blind) Use `CustomPainter(repaint: controller)` and drop the `ListenableBuilder` — a performance refactor with no defect; nothing measured (C4).
  - `low` `patch` (blind) The bar test says "at once" but pumps a second frame — the second `pump` is gone; still green with the fix and red without it.
  - `low` `reject` (blind) The thumb matcher (`height == 6`) is broad and hard-coded — before the fix the together case matched exactly one pill and the apart case none, so nothing else in the diff paints a 6-high RRect; `zs_scroll_area_test.dart` uses the same idiom.
  - `low` `patch` (blind) The padding test reads the copy, not the highlight — it now asserts the dragged paragraph's selection colour is visible; red without the change.
  - `false` `reject` (blind) `clip + 7` is not tied to the cell and the press is not shown right of the middle — the test asserts the left clip lies right of the middle with the gutter, and the press is right of the clip.
  - `low` `reject` (blind) No drag from the padding to the right into the other cell — with `startsLeft` left the end clamps at the left cell's last shown character, the rule a drag from a long left line into the right cell already follows (Story 14.37 closing-run test); no defect named.
  - `false` `reject` (blind) The test name does not fit the right-cell cases — for the right cell the other cell (left) holds the long line beside it; the name holds. `firstWhere` without `orElse` still fails the test plainly.
  - `low` `reject` (blind) `zanshin_ui` has no test of its own for the bar fix — the witness runs at the defect's level (the diff view), the whole `app/` and `zanshin_ui` suites ran green, and the gate runs `app/` when `zanshin_ui` changes.
  - `medium` `patch` (verification-gap) A side-by-side drag that starts on a conflict header right of the middle now keeps the header (before: empty copy, hidden selection), and no test pins it — the header test gains that drag; red without the change (`Expected: 'fghijklmnopqrst' Actual: <null>`).
  - `maybe-false` `defer` (verification-gap, other) The start edge may follow the wrong side's scroll (`_onSide`) — the same entry as the first row.
  - `low` `reject` (edge) An empty left cell's part right of the middle (gutter on) carries no `DiffTextLead`, so the middle still decides there — real; a drag that starts in the last 16 px of an empty left cell is rare, the same as before this change, and the fix needs a marker on empty cells.
  - `maybe-false` `defer` (edge) `_onSide` stores the start edge as right — the same entry as the first row.
  - `low` `defer` (edge) The bar can stay missing when content becomes scrollable with no notify and no rebuild — the same entry as the second row.
  - `low` `reject` (edge) The plan says "from the middle only off every cell" while empty cells fall back to the middle — a plan wording issue; the Implementation Notes now name empty side cells. Same code fact as the empty-cell row.
  - `low` `defer` (intent) The fix ties the cause to the part gutter; without the gutter the old code already worked, so if Ralph's row had no gutter the fix would not explain it — the probe with the gutter off passed before the change in all four cases; the app's working-copy change shows parts. Ralph's running-app check is deferred.
  - `low` `defer` (intent) Defect 1 not re-checked in the running app — this unattended run starts no app; deferred to Ralph with the same entry.
  - `maybe-false` `defer` (intent) `_onSide` still splits at the middle — the same entry as the first row.
  - `low` `patch` (intent) The padding test does not read the highlight — the same entry as the highlight row.
  - `low` `reject` (intent) The bar test switches by rebuilding `_ZoomedDiff`, not through the menu, Settings or the operation view — every route changes the same `InspectorDiffView.scrollTogether` argument (witnessed in Story 14.35's tests); the defect sits below it, in the bar's paint.
  - `false` `reject` (intent) The overlay style is not covered — in overlay style the bar is hidden at rest before and after a switch and the fade logic is unchanged; "as before" holds there.
  - `low` `reject` (intent) The fix changes every `ZsScrollArea`, the witness covers only the diff — the whole `app/` suite (3240 tests) and `zanshin_ui` suite ran green.
  - `low` `patch` (intent) The extra frame after each switch — the same entry as the extra-pump row.
  - `low` `defer` (intent) Defect 2 not checked in the running app — deferred to Ralph with the running-app entry.
