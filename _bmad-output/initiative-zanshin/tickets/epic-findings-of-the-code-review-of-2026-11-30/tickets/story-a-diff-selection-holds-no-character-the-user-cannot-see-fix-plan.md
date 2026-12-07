---
title: 'A diff selection holds no character the user cannot see'
type: bugfix
ticket: '37'
created: '2026-12-05'
status: done
baseline_revision: 'c6aec0a6266ac3b04113685ae98cf292a8a7bf15'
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
      Side by side, when a row's left line runs on past its cell, a drag inside the right cell's shown text selects
      the left line's hidden overflow, which lies under the right cell, and the copy is empty.
    evidence: |-
      Reproduced in a widget probe during this run (not kept as a test): one context line of 116 characters on both
      sides, scrolled sideways, a drag inside the right cell's shown text selected offsets 28 to 34 of the LEFT
      paragraph, and Meta+C copied nothing (the copy keeps the side the press was on). Flutter's selection delegate
      gives the edge to the first selectable whose rect holds the point, and the left paragraph's rect runs on under
      the right cell (OverflowBox inside the left cell's ClipRect). `_onStartSide`'s doc already names the overlap.
      Pre-existing, outside the three items of Story 14.37; the right-cell witness of this run uses a short old line.
    location: >-
      app/lib/src/features/graph/inspector_diff_hunk.dart (_SideCellLine) and
      app/lib/src/features/graph/diff_selection_scope.dart (_DiffSelectionDelegate)
    severity: medium
    resolved: >-
      2026-12-05 — fixed (plan-14-37-closing-run, commit ab77bf82): a drag, double or triple click in the right
      cell selects the right text; a drag from the left stops at the left cell's last character shown.
  - summary: >-
      Question for Ralph: should a selection whose unit runs on under the pin or the clip copy only the shown part?
      Today a triple click (the whole line), a double click on a shown word cut by the edge (the whole word), and the
      lines a multi-line drag passes over (whole lines) copy their hidden characters, as a text editor copies text
      scrolled out of view. Proposal: keep it; those units are what the gesture names.
    evidence: |-
      Triple click in the blank or on the shown text of a line scrolled four characters copies the whole line,
      `abcd…789` plus dots, in both layouts (probe in this run). A double click on a shown `i` of `abcdefghijk…`
      selects the whole word, hidden `abcd` included (probe). Story 14.37's Scope 2 reads "the selection, and so the
      copy, holds only characters shown"; the items name gestures in the blank, and the non-goals name copy rules
      and drags inside the shown text. Raised by all four review lenses.
    severity: low
    resolved: >-
      2026-12-07 — decided (Ralph): it stays as it is; such a selection copies the whole word or line, as in a text
      editor.
  - summary: >-
      Check for Ralph after the loop (the story is [UI]): in the running app, scroll a diff sideways and, in both
      layouts, drag to the numbers or a cell's padding, drag from a cell's right padding, and double click in the
      blank before a line's text; each copy holds only characters shown.
    evidence: |-
      The ticket asks for Marionette or Computer Use. This unattended run may start no backgrounded process (no
      flutter run), so the witnesses are widget tests that drive a real mouse and Meta+C through SelectableRegion.
    severity: low
    resolved: >-
      2026-12-07 — checked in the running app (Claude, Marionette): every selection held only characters shown. The
      selection was read in the app, not from the system clipboard.
---

<intent-contract>

## Intent

**Traces:** R5

**Problem:** Story 14.36's closing run moved only a drag's start edge out of the blank before a scrolled line's text (`_DiffSelectionDelegate._shownStart`). Three older ways to select characters hidden under the pinned numbers (unified) or clipped by a side-by-side cell remain, all inferred from the code: (1) a drag's end edge on the pin or left of a cell's clipped text; (2) side by side, a drag start in a cell's right padding, past the clip; (3) a double or triple click in the blank before the text.

**Approach:** Reproduce each in a widget test first (C1). For each reproduced one, generalize `_shownStart`: a `DiffTextLead` also knows where its text stops showing (`trailing`, from its right edge: a side-by-side cell's padding and border; 0 unified, where the lead is the pin). A start or end edge, or a word click, on a lead outside the span where its text shows moves to that span's nearest edge. A word click moved this way selects the word at the first (or last) character shown and then trims the word at that character, so the copy holds only the shown part. An item that does not reproduce is recorded in `## Auto Run Result` with what was tried, and gets no fix.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Also never: change the copy rules (Stories 14.5, 14.34) or how a drag or click inside the shown text selects; let the grip, the gutter or a line number start a selection; change Story 14.36's behaviour (an unscrolled drag from the blank selects from the line's first character).

**Acceptance:**
- WHEN the diff is scrolled sideways and a drag ends on the pinned numbers (unified) or left of a cell's clipped text (side by side), the selection shall end at the first character shown, and the copy shall hold no hidden character.
- WHEN side by side a drag starts in a cell's right padding, past its clipped text, the selection shall start at the last character shown, and the copy shall hold no character clipped at the cell's right edge.
- WHEN the diff is scrolled sideways and a double click lands in the blank before a line's text, the selection shall hold the shown part of the word at the first character shown, and the copy no hidden character.
- WHEN a triple click lands in the blank, the outcome is recorded (reproduced and fixed, or not reproduced with the reason).

</intent-contract>

## Implementation Notes

Oneshot: about 40 lines of product code in three files plus widget tests.

- `app/lib/src/features/graph/diff_text_lead.dart` -- `DiffTextLead` gets `trailing` (default 0): where its text stops showing, from its right edge.
- `app/lib/src/features/graph/diff_selection_scope.dart` -- `_shownStart` becomes a dispatch that moves start and end edges and word clicks on a lead into its shown span; a moved word click is trimmed with one edge update at the shown edge.
- `app/lib/src/features/graph/inspector_diff_hunk.dart` -- `_SideCell` passes `trailing: 8 + edge.width` (its right padding and border).
- `app/test/features/graph/inspector_diff_view_test.dart` -- witnesses in group Story 10.52, modelled on the Story 14.36 closing-run test (`scrolled sideways, a drag from the blank …`). For item 2, scroll so a glyph's right edge sits exactly on the clip's right edge, so a start 8 px into the padding maps to a boundary past a wholly hidden character.

As built:

- **Reproduced (C1).** Items 1, 2 and 3 (double click) reproduced in widget tests, in both layouts; each case red without the change (Witnesses below).
- **Item 3, triple click: not reproduced as a hidden part.** A triple click in the blank selects and copies the whole line, the same as a triple click on the shown text: a line does not wrap, so the paragraph a triple click selects is the line, not a part under the pointer. No fix.
- **Item 3, double click.** Before the change it selected the hidden `d` alone, not the word: the first click collapsed the selection with its start moved (Story 14.36) and its end not, so the second click's word fell inside that one-character selection and stayed. Now the click's edges both move, and the word at the first character shown is selected, then trimmed there with a start edge (`letters.substring(4)`).
- `_DiffSelectionDelegate._shownStart` became `_dispatchShown` plus `_shownAt`; a moved edge goes by character, so a word-granular edge (a drag after a double click) does not reach back into the hidden text.
- `_SideCell`'s `trailing` is `8 + edge.width`: Container adds the border's width to its padding, and the left cell has a 1 px right border.
- **Test fixture for the right cell (item 2).** With a long line on both sides, a drag inside the right cell's shown text selects the left line's hidden overflow, which runs on under the right cell, and copies nothing (probe: selection 28..34 in the left paragraph, copy null). Pre-existing, outside the three items: deferred. The right-cell case uses a short old line beside the long new one.
- **Review patches.** A moved word click returns the word select's result, not the trimming edge's. Tests added for the right-padding drag end, the right-padding double click (both cells) and a word-granular drag into the blank (both layouts). Docs: `DiffTextLead` (the unified span is the pin's right edge alone), `_UnifiedPin`, and a comment on `_shownAt`'s `max`.
- A double click on a line number, unscrolled, selects the line's first word both before and after this change (probe, both layouts): Flutter's word select falls back to the nearest selectable.

## Review Triage Log

### 2026-12-05 — Review pass
- verdicts: 29 findings — high 0, medium 0, low 23, false 6, maybe-false 0
- findings:
  - `false` `reject` (blind) A double click on a line number or the grip now selects text, even unscrolled — a probe double-clicked the unscrolled number in both layouts with and without the change: both copied the first word; Flutter's `_handleSelectBoundary` already falls back to the nearest selectable.
  - `false` `reject` (blind) A word that ends at the shown edge makes the trim collapse to an empty selection — the word is taken at the boundary nearest the edge: a mostly hidden last letter puts it after that letter (the next word, or the space), a mostly shown one keeps it in; the trim then keeps at least that character.
  - `low` `defer` (blind) Triple click copies the whole line with its hidden part — the same as a triple click on the shown text; a question for Ralph (deferred, second item).
  - `low` `patch` (blind) The right padding is only half tested; the `start: false` word branch has no test — added a drag to the right padding and a double click there, both cells, each seen red without the change.
  - `low` `patch` (blind) Dropping the granularity of a moved edge has no witness — added "a double click on a shown word, dragged into the blank …", seen red with the granularity kept.
  - `low` `reject` (blind) Shift+arrow can extend into clipped characters — the user moves the edge one unit at a time on purpose; handling two more event kinds with their own rules is more than a correction for a path rarely used to copy from a diff.
  - `low` `patch` (blind) The right-cell overflow bug the fixture avoids is tracked nowhere — added to `deferred` with the probe's numbers.
  - `low` `reject` (blind) `trailing: 8 + edge.width` repeats the Container's padding and border — the witness test asserts the clip edge and the copy for both cells (with and without the border), so a drift fails it; as for `inset` in Story 14.36.
  - `low` `patch` (blind) `DiffTextLead`'s doc does not fit the unified pin; the `max` is unexplained — doc and a one-line comment added.
  - `low` `defer` (blind) The running-app witness is missing — deferred to Ralph (third item); this run starts no app.
  - `low` `defer` (edge) A double click inside the shown span on a word cut by the edge copies the hidden part — inside the shown text, the question for Ralph (second item).
  - `low` `reject` (edge) An edge outside every lead (past the diff's edge, an empty cell) is not clamped — a drag past the left edge auto-scrolls the text into view, and an empty cell has no text of its own; rare, and the fix is a second clamping rule.
  - `low` `defer` (edge) The lines a multi-line drag passes over copy whole — the question for Ralph (second item).
  - `low` `reject` (edge) A lead narrower than its inset plus trailing clamps past the clip — needs a cell narrower than its padding and number column; not met in use.
  - `false` `reject` (edge) A double click in the right padding of a short line leaves a dangling end edge — the end edge at the clip maps past the text to its end offset, inside the line the word select already chose.
  - `low` `reject` (edge) A double click on a cell's "No newline" marker row — the moved point keeps the marker's height and goes through the same nearest-selectable fallback as before; rare, at most one character differs.
  - `low` `patch` (edge) A moved word click returns the trimming edge's result, not the word's — now returns the word select's result.
  - `false` `reject` (edge) Unscrolled, a double click on the pin now selects the first word — the probe shows the same before the change.
  - `low` `patch` (verification-gap) No test for a double click in a side-by-side right padding — the test added in the blind row above, seen red: `abcdefghijklmnopqrstuvwxyz0123456789` for `abcdefghijklmnop`.
  - `low` `defer` (verification-gap) The triple-click result is a judgment for Ralph — the question (second item).
  - `low` `patch` (verification-gap) `_UnifiedPin`'s doc names only the start — rewritten for edges and word clicks.
  - `false` `reject` (verification-gap) A double click on an unscrolled line number is a new behaviour — the probe shows the same before the change.
  - `low` `patch` (intent) The change is wider than its tests: the right-padding end and the right-padding double click — the tests above.
  - `low` `defer` (intent) Triple click, invariant reading — the question (second item).
  - `low` `defer` (intent) A double click on shown text still selects the whole word — the question (second item).
  - `low` `defer` (intent) No Marionette or Computer Use witness — Ralph's check (third item).
  - `false` `reject` (intent) The diff cannot show the tests fail without the fix — the Witnesses below record each red run with its values.
  - `low` `defer` (intent) The right-cell fixture avoids the overflow path — the overflow bug is deferred (first item).
  - `low` `patch` (intent) The granularity change has no witness — the test above.

## Verification

**Checks run (final tree, after the review patches):**
- `flutter test test/features/graph/inspector_diff_view_test.dart` -- 144 passed.
- `flutter test test/features/graph test/features/undo_timeline test/widgetbook` -- 2081 passed, 3 skipped (pre-existing).
- `cargo make --allow-private test-dart-analyze` -- 0 findings (after fixing 7 lint findings in the new code: combinator order, local variable types).
- `dart format --set-exit-if-changed lib test` (in `app/`) -- 0 changed.
- No Rust, FFI or schema change: no cargo checks, codegen or parity oracle. Full gate not run (gate rule).

**Witnesses** (group `scrolled sideways, the selection holds no hidden character` in `app/test/features/graph/inspector_diff_view_test.dart`; each case seen red with `app/lib` stashed, later cases run first by skipping the earlier ones for one run):
- `a drag that ends on the pinned numbers or left of a cell's text ends at the first character shown`: unified on the numbers `Expected: 'efghijk' Actual: 'cdefghijk'`; side by side in the blank `Expected: 'efghijk' Actual: 'defghijk'`; side by side in the padding `Expected: 'efghijk' Actual: 'cdefghijk'`.
- `side by side, a drag from or to a cell's right padding, or a double click there, stops at the last character shown (both cells)`: from the padding, left cell `Expected: 'jklmnop' Actual: 'jklmnopq'`, right cell the same; to the padding and the double click (expects turned into prints for one run, `app/lib` stashed), both cells: to the padding `jklmnopq` for `jklmnop`, double click `abcdefghijklmnopqrstuvwxyz0123456789` for `abcdefghijklmnop`.
- `a double click in the blank before a line's text selects the shown part of the first word shown`: unified and side by side `Expected: 'efghijklmnopqrstuvwxyz0123456789' Actual: 'd'`.
- `a double click on a shown word, dragged into the blank before the text, stops at the first character shown`: with the moved edge keeping its word granularity, `Expected: 'efgh ijkl' Actual: 'abcdefgh ijkl'` (unified).

**Commands:**
- `flutter test test/features/graph/inspector_diff_view_test.dart` (in `app/`) -- expected: all pass.
- `flutter test test/features/graph test/features/undo_timeline test/widgetbook` (in `app/`) -- expected: all pass.
- `cargo make --allow-private test-dart-analyze` -- expected: no finding.
- `dart format --set-exit-if-changed lib test` (in `app/`) -- expected: no change.

## Auto Run Result

Status: built

**Items:**
1. Drag end: reproduced and fixed. Scrolled four characters sideways, a drag from the shown text to the unified numbers copied `cdefghijk`, to the side-by-side blank `defghijk`, to the cell's padding `cdefghijk`. Each now copies `efghijk`.
2. Right padding, side by side: reproduced and fixed, in both cells. A drag from the padding copied one hidden character past the clip (`jklmnopq`). It now starts at the last character shown. A drag to the padding and a double click there are fixed the same way.
3. Double click: reproduced and fixed, in both layouts. A double click in the blank copied the hidden `d`. It now selects the shown part of the first word shown. **Triple click: not reproduced as a hidden part.** It selects and copies the whole line, the same as a triple click on the shown text. Lines do not wrap, so a triple click's paragraph is the line, not the part under the pointer. Whether a whole line or word should copy only its shown part is a question for Ralph (deferred).

**Summary:** `DiffTextLead` gets `trailing`, where its text stops showing. `_DiffSelectionDelegate` moves every start or end edge, and every word click, that lands on a lead outside that span to the span's nearest edge. A moved edge goes by character. A moved word click is trimmed at the edge.

**Files changed:**
- `app/lib/src/features/graph/diff_text_lead.dart` -- `trailing`; docs for both layouts.
- `app/lib/src/features/graph/diff_selection_scope.dart` -- `_shownStart` replaced by `_dispatchShown` and `_shownAt`.
- `app/lib/src/features/graph/inspector_diff_hunk.dart` -- `_SideCell` passes `trailing: 8 + edge.width`; `_UnifiedPin` doc.
- `app/test/features/graph/inspector_diff_view_test.dart` -- the four witness tests in group `scrolled sideways, the selection holds no hidden character`.

**Review:** 29 findings: 0 high, 0 medium, 23 low, 6 false.
- Patched (low):
  - the word click's return value;
  - tests for the right-padding drag end, the right-padding double click and a word-granular drag;
  - the deferred entry for the right-cell overflow;
  - three doc fixes.
- Deferred:
  - the right-cell overflow bug (medium: a drag in the right cell can select the left line's hidden overflow and copy nothing);
  - the question on whole lines and words;
  - Ralph's running-app check.
- Rejected, with reasons in the triage log: keyboard extension, the hand-computed `trailing`, an edge outside every lead, a too-narrow cell, the "No newline" row, and six false findings. Two of the false findings were the claimed new double-click behaviour on line numbers, which the probe shows was the same before the change.

**Follow-up review recommended:** false (patched: 0 high, 0 medium, 9 low rows).

**Verification:** see Checks run and Witnesses above. The full gate was not run, per the gate rule.

**Residual risks:**
- Not checked in the running app (deferred to Ralph).
- The right-cell overflow bug remains.
- `trailing` repeats the cell's padding and border by hand; the witness test guards it.
