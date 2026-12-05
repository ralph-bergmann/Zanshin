---
title: 'Story 14.36 closing run: a drag from the blank before scrolled text starts at the first character shown'
type: bugfix
ticket: ''
created: '2026-12-05'
status: built
baseline_revision: '7df98d4c298e121414b54fa15c781a61783f4efe'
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
warnings: []
deferred:
  - summary: >-
      With the diff scrolled sideways, a drag whose end edge lands on the pinned group (unified) or left of a cell's
      clipped text (side by side) ends on hidden characters, and the copy holds them.
    evidence: |-
      Only the start edge is moved (`_shownStart` handles `startEdgeUpdate`); an end edge maps through the paragraph
      at the pointer's global position, which lies over text hidden under the pin or the clip. Pre-existing since
      Story 10.52; not caused by this run. Inferred from the code, not reproduced.
    location: >-
      app/lib/src/features/graph/diff_selection_scope.dart (_DiffSelectionDelegate._shownStart)
    severity: low
    resolved: >-
      2026-12-05 — handed on: Story 14.37, item 1 (Ralph asked for the ticket).
  - summary: >-
      Side by side, a drag that starts in a cell's right padding, past its clipped text, starts on a character
      clipped at the cell's right edge.
    evidence: |-
      The start x lies right of the text's inset, so it passes unchanged and maps into the text that runs on past the
      clip. Pre-existing; the deferred item names only the blank before the text. Inferred from the code.
    location: >-
      app/lib/src/features/graph/inspector_diff_hunk.dart (_SideCell)
    severity: low
    resolved: >-
      2026-12-05 — handed on: Story 14.37, item 2 (Ralph asked for the ticket).
  - summary: >-
      With the diff scrolled sideways, a double or triple click in the blank before a line's text selects the hidden
      word or line part under the pointer.
    evidence: |-
      A double click sends a `SelectWordSelectionEvent`, which `_shownStart` does not move. Side by side since the
      blank selects, unified since Story 14.36. Not caused by this run; the deferred item covers drags only.
      Inferred from the code, not reproduced.
    location: >-
      app/lib/src/features/graph/diff_selection_scope.dart (_DiffSelectionDelegate._shownStart)
    severity: low
    resolved: >-
      2026-12-05 — handed on: Story 14.37, item 3 (Ralph asked for the ticket).
---

<intent-contract>

## Intent

**Problem:** Story 14.36's run deferred one item. (1) With the diff scrolled sideways, a mouse drag that starts in the blank left of a line's shown text starts the selection at the character under the pointer, which is hidden: unified under the pinned numbers, side by side clipped by the cell. The copy then holds characters the user does not see. A widget test confirmed it in both layouts: scrolled by four characters, a drag from 7 px left of the text copies `defghijk` instead of `efghijk`. Side by side, a drag from the cell's 8 px padding left of the number copies `cdefghijk` (more hidden characters, the same defect).

**Approach:** Mark the region left of a line's shown text with a `DiffTextLead` (a `MetaData` that knows where in it the text shows). When the diff's selection delegate gets a start edge, it hit-tests the content at that point; on a `DiffTextLead` left of its text edge, the start moves right to that edge, the first character shown. Unified, the lead is the pinned group (grip, gutter, numbers, 8 px blank); side by side, the whole cell left of the clipped text (padding, number, spacing).

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Never change Story 14.36's code beyond what item 1 needs: the grip, the gutter and the number columns still do not start a selection, and an unscrolled drag from the blank still selects the whole line.

**Acceptance:**
- WHEN the diff is scrolled sideways and a mouse drag starts in the blank left of a line's shown text, in either layout, the selection shall start at the first character shown, and the copy shall hold no hidden character.
- WHEN side by side a drag starts in a cell's padding left of its number, the selection shall start at the first character shown.
- WHEN the diff is not scrolled sideways, a drag from the blank shall select from the line's first character, as before (the Story 14.36 test passes unchanged).

</intent-contract>

## Implementation Notes

Oneshot: about 40 lines in three files plus one widget test.

- `app/lib/src/features/graph/diff_selection_scope.dart` -- add `DiffTextLead` (a `MetaData`, `HitTestBehavior.translucent`, with `inset`, where in it the text shows); `_DiffSelectionDelegate.dispatchSelectionEvent` moves a start edge left of a hit lead's text edge to that edge.
- `app/lib/src/features/graph/inspector_diff_hunk.dart` -- `_UnifiedRow` wraps the pinned group in `DiffTextLead(inset: pinWidth)`; `_SideCell` wraps the cell in `DiffTextLead(inset: 8 + number column + 8)`, or 8 for a conflict header (no number).
- `app/test/features/graph/inspector_diff_view_test.dart` -- the witness test (group Story 10.52).

Done as planned. Notes from the run:
- `DiffTextLead` lives in its own file, `app/lib/src/features/graph/diff_text_lead.dart` (`prefer_single_widget_per_file`).
- The lead must sit inside `DiffPinned`: a `MetaData` outside its `Transform` stays at the row's unscrolled place, so a hit at the shown pin would miss it.
- Wrapping the unified pin pushed `_UnifiedRow.build` to 52 lines (`avoid_long_functions`, limit 50), so the pinned group became the private widget `_UnifiedPin`, its code moved unchanged.
- The test found a conflict header's cell (no number, inset 8) too; a case for it went into the witness test.

## Review Triage Log

### 2026-12-05 — Review pass
- verdicts: 17 findings — high 0, medium 0, low 8, false 9, maybe-false 0
- findings:
  - `low` `defer` (blind) The end edge is not moved: a backward drag ending on the pin or left of a clip copies hidden characters — real, pre-existing since Story 10.52, outside the item (a drag that starts); deferred.
  - `low` `defer` (blind) Side by side, a start in a cell's right padding begins on a character clipped at the right edge — real, pre-existing, outside the item (the blank before the text); deferred.
  - `false` `reject` (blind) A partly scrolled-out glyph's inclusion depends on rounding — the start lands at the nearest boundary to the shown edge, as a click there does; a glyph wholly hidden is never copied, a partly shown one is seen.
  - `low` `reject` (blind) The side-by-side inset repeats the cell padding, the spacing and the number width — the witness test asserts the fifth glyph at the clip's left and the copy for the number and header cases, so a drift fails it; reading the clip from the render tree adds complexity for a guarded case.
  - `low` `patch` (blind) `DiffTextLead`'s docs describe `child` as "the blank and the numbers", wrong for the side-by-side cell — doc rewritten for both uses.
  - `false` `reject` (blind) Extracting `_UnifiedPin` is not needed — wrapping in place made `_UnifiedRow.build` 52 lines and `avoid_long_functions` (limit 50) failed the analyze step.
  - `low` `reject` (blind) The test misses the right cell, a unified conflict header and number-glyph starts — the right cell runs the same `_SideCell` code; number glyphs, gutter and grip are `_NoSelect` and the Story 14.36 test plus the tests at 608-649 show they start no selection; an unscrolled blank start is covered by the Story 14.36 test.
  - `false` `reject` (blind) The `at.dx >= shown` branch is untested — the "at 110 %, scrolled down and sideways" test starts on shown text inside the side-by-side cell's lead and still copies from the press.
  - `false` `reject` (blind) A second hit test per drag start — it runs once per start edge, not per frame; no measurable cost, and the method's doc says why it looks for the lead.
  - `low` `defer` (edge) End edge into the blank copies hidden characters — same root cause as the first row; deferred there.
  - `low` `defer` (edge) A double or triple click on the blank selects the hidden word — real, pre-existing (side by side since the blank selects, unified since Story 14.36), outside the item (drags); deferred.
  - `low` `defer` (verification-gap, other) A double click in the blank selects a hidden word — same as the row above.
  - `false` `reject` (intent) The side-by-side padding case goes past "the 8 px blank" — it is the same defect, a start left of the shown text, and the item asks to start at the first visible character in both layouts.
  - `false` `reject` (intent) Gutters on are untested for the unified inset — the inset is the pin's own `pinWidth`, which includes the gutter.
  - `false` `reject` (intent) Partial glyph and the right cell are untested — same as the rows above.
  - `false` `reject` (intent) `## Auto Run Result` missing and no commit hash — written at finalize.
  - `false` `reject` (intent) The plan's Approach places `DiffTextLead` in `diff_selection_scope.dart` — a plan note with no code defect; the run notes record the move to its own file.

## Verification

**Commands:**
- `flutter test test/features/graph/inspector_diff_view_test.dart` (in `app/`) -- expected: all pass.
- `cargo make --allow-private test-dart-analyze` -- expected: no finding.
- `dart format --set-exit-if-changed lib test` (in `app/`) -- expected: no change.

**Checks run:**
- `flutter test test/features/graph/inspector_diff_view_test.dart --plain-name "scrolled sideways, a drag from the blank"` -- passed.
- `flutter test` (all of `app/`) -- passed, 3220 tests, 32 skipped.
- `cargo make --allow-private test-dart-analyze` -- 0 findings.
- `dart format --set-exit-if-changed lib test` -- 0 changed.

**Witnesses:**
- `scrolled sideways, a drag from the blank before a line's text starts at the first character shown (both layouts)` (group Story 10.52), each case seen red with its part of the change taken back:
  - unified, the whole change stashed: `Expected: 'efghijk' Actual: 'defghijk'` (reason `DiffLayoutSetting.unified, from the padding: false`).
  - side by side blank, the cell's lead at inset 0: `Expected: 'efghijk' Actual: 'defghijk'` (reason `DiffLayoutSetting.sideBySide, from the padding: false`).
  - side by side padding, the cell's lead at inset 0, the case run first: `Expected: 'efghijk' Actual: 'cdefghijk'` (reason `DiffLayoutSetting.sideBySide, from the padding: true`).
  - conflict header, its inset 0: `Expected: 'efghijk' Actual: 'defghijk'` (reason `DiffLayoutSetting.sideBySide, kind "#", from the padding: false`).
- After the review patch (doc only): `dart format` 0 changed, `flutter test test/features/graph/inspector_diff_view_test.dart` passed (140), analyze 0 findings.

## Auto Run Result

Status: built

**Items:**
1. Fixed (9ccfd09445232aa9e729a8b549a3aa6a92f0b38c). Verified real first: scrolled four characters sideways, a drag from 7 px left of the text copied `defghijk` (a hidden `d`) in both layouts, and side by side a drag from the cell's padding left of the number copied `cdefghijk`. A start left of the shown text now starts at the first character shown, in both layouts, the padding and a conflict header's cell included.

**Summary:** `DiffTextLead` (a `MetaData` with the inset where the text shows) marks the unified pinned group and the side-by-side cell. The diff's selection delegate hit-tests a start edge; on a lead left of its inset, the start moves to the inset.

**Files changed:**
- `app/lib/src/features/graph/diff_text_lead.dart` -- new: the `DiffTextLead` marker.
- `app/lib/src/features/graph/diff_selection_scope.dart` -- `_shownStart` moves a start edge on a lead to its text's first character shown.
- `app/lib/src/features/graph/inspector_diff_hunk.dart` -- the pinned group becomes `_UnifiedPin`, wrapped in a lead (inset `pinWidth`); `_SideCell` wraps the cell in a lead (inset 8 + number + 8, or 8 for a conflict header).
- `app/test/features/graph/inspector_diff_view_test.dart` -- the witness test.

**Review:** 17 findings. 1 patch applied (low: the `DiffTextLead` docs). 3 deferred (low, pre-existing, outside the item): an end edge on the pin or left of a clip, a start in a side-by-side cell's right padding, a double or triple click in the blank. Rejected: partial glyph rounding (false: nearest boundary, as a click), the hand-computed side inset (guarded by the witness test), `_UnifiedPin` not needed (false: `avoid_long_functions`), missing start-position cases (same code paths, or `_NoSelect` regions covered by existing tests), the untested pass-through branch (false: covered by the 110 % test), the second hit test (false: once per start), the padding case going past the item (false: same defect), gutters on (false: the inset is `pinWidth`), the missing result section (false: written here), the plan's file location note (no code defect).

**Follow-up review recommended:** false (patched: 0 high, 0 medium, 1 low).

**Verification:** see Checks run and Witnesses above; no full gate, per the gate rule.

**Residual risks:** the three deferred items above; the inset of a side-by-side cell repeats its padding, spacing and number width, guarded by the witness test.
