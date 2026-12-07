---
title: 'Copying a changed line of a unified diff gives a line of the file'
type: bugfix
ticket: '34'
created: '2026-12-04'
status: done
baseline_revision: 'ac7700b610f57ca193f1fe5faa4d1584d4349b9b'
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
      Check for Ralph after the loop (the story's third witness, [UI]): copy a shared row of a unified diff in the running app, then read the clipboard; drag in side by side from the left and see that the right side shows no selection.
    evidence: |-
      Widget witnesses in app/test/features/graph/inspector_diff_view_test.dart drive a real mouse drag and Meta+C through SelectableRegion and read the platform clipboard call and RenderParagraph.selectionColor. This run may start no backgrounded process (no flutter run).
    severity: low
    resolved: >-
      2026-12-07 — checked in the running app (Claude, Marionette): the selection holds the row's text once, and the
      right side shows no selection. The selection was read in the app, not from the system clipboard.
  - summary: >-
      An upward drag that starts past the end of a unified line (right of its text) copies nothing, with plain removed and added rows as well; the same drag starting on the line's last glyph copies the lines.
    evidence: |-
      Seen in a widget test of this run: copyTwoToFour with upward: true, starting at "line four" centerRight + (20, 0) over the two-row fixture, gave a null clipboard. Not checked in the running app; pre-existing, not caused by this change. The test now starts the upward drag on the last glyph.
    location: >-
      app/lib/src/features/graph/diff_selection_scope.dart (_DiffSelectionDelegate)
    severity: medium (unverified)
    resolved: >-
      2026-12-05 — rejected (plan-14-34-closing-run): no defect; the test's start point lay outside the 420 px view, and a drag starting 20 px right of the last glyph inside the view copies the lines.
  - summary: >-
      jj can split one old line over several shared rows (a changed block, as in the `_jj` example of inspector_diff_view_test.dart, where old line 2454 shows in two rows). Each row then copies its own old and new part, so a copy of the block is not the text "Never" copies (all old lines, then all new lines).
    evidence: |-
      diffSharedLines works per row (equal + removed runs, equal + added runs). The story's criteria 3 and 4 cover one shared row; a block of rows sharing a line number is not covered.
    location: >-
      app/lib/src/features/graph/inspector_diff_view.dart (diffSharedLines)
    severity: low
    resolved: >-
      2026-12-05 — fixed (plan-14-34-closing-run, commit 6598edcc): a selection holding a whole block of change rows copies all its old lines, then all its new lines, as "Never" does.
---

<intent-contract>

## Intent

**Traces:** R5

**Problem:** In the unified diff, a changed line that jj draws as one shared row (Inline changes at jj's default) copies as its old and new words run together: `line three` → `line THREE` copies as `line threeTHREE`, a line in neither version of the file. In side by side, the selection highlight also shows on the side that the copy leaves out.

**Approach:** Reproduce both in widget tests first (C1). A shared row that the selection covers whole copies as its old line (equal + removed runs) and its new line (equal + added runs), old first, each on its own line, which is what the two rows of Inline changes "Never" copy. In side by side, the text of the side the selection did not start on paints its selection transparent.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Also never: change how unchanged, added and removed rows copy, side-by-side copy, or the unified layout; define the copy of a selection that covers only part of a shared row; horizontal scrolling per side (14.35).

</intent-contract>

## Implementation Notes

Oneshot: about 60 lines of product code in two files plus widget tests in one.

- `app/lib/src/features/graph/diff_selection_scope.dart` -- a widget that wraps a shared row's text in a nested `SelectionContainer`; its `StaticSelectionContainerDelegate` returns `old\nnew` when the row's whole text is selected, the selected text otherwise. The scope delegate also publishes the start side (`_startsLeft`) as a `ValueListenable<bool?>` through `diffSelectionOf`.
- `app/lib/src/features/graph/inspector_diff_hunk.dart` -- `_LineText` wraps a `HunkLineKind.changed` line in that widget (old = equal + removed runs, new = equal + added runs, each without its line break); a side-by-side cell passes a transparent `selectionColor` while the selection started on the other side.
- `app/lib/src/features/graph/inspector_diff_view.dart` -- the line-break strip of `diffLineText` is shared with the old and new texts.
- `app/test/features/graph/inspector_diff_view_test.dart` -- witnesses in the selection group.

As built:

- **Reproduced (C1).** The unified copy of `line two` / `line [-three-]{+THREE+}` / `line four` gave `line two\nline threeTHREE\nline four`; a side-by-side drag from the left left `new 1` with a painted selection.
- **Shared row.** `DiffSharedRowSelection` (new file `diff_shared_row_selection.dart`; `prefer_single_widget_per_file` keeps it out of the scope's file) wraps a `HunkLineKind.changed` line's text in a nested `SelectionContainer`. Its delegate returns `old\nnew` when its selection covers the whole row (`getSelection()` against `contentLength`), the shown part otherwise. `diffSharedLines` in `inspector_diff_view.dart` builds both lines from the segments (equal + removed, equal + added) and strips the line break as `diffLineText` does (now one private `_withoutLineBreak`).
- **Side-by-side highlight.** The scope delegate's `_startsLeft` became a public `ValueNotifier<bool?> startsLeft`, handed out by `diffSelectionOf`. `_CellSelectionStyle` around a side cell's text sets a transparent `selectionColor` through `DefaultSelectionStyle.merge` while the selection started on the other side; the widget shape stays the same either way, so the cell's paragraph and its selection are not rebuilt. A Select All should set the start edge from the first selectable (Flutter's `didReceiveSelectionBoundaryEvents`), so it would show only the left side, as it copies; not tested.
- Review patches: the wrap moved from `_LineText` to `_UnifiedRowList.addLine`, so a changed row whose only change is its line ending (no word marks, plain `Text`) is wrapped too (the `_LineText` build otherwise crossed `avoid_high_cognitive_complexity`). A side-by-side conflict header (one full-width cell built with `left: false`) counts as left text for the highlight, as the copy already reads it.
- Surprise: the first `flutter test` of the graph folder ran with a temporary mutant still in place (the formatter had reflowed it, so the revert edit missed); the revert was then done and the suites re-run green.

## Review Triage Log

### 2026-12-04 — Review pass
- verdicts: 26 findings — high 0, medium 0, low 22, false 4, maybe-false 0
- findings:
  - `[low]` `[patch]` (blind) a changed row whose only change is its line ending has no word marks, so `_LineText` returned plain `Text` before the wrap and copied one line — the wrap moved to `_UnifiedRowList.addLine` for every `changed` line; witness "…changes only its line ending copies as two lines…" (shared root with the edge-case row below).
  - `[low]` `[reject]` (blind) the first shared-row test repeats the second's assertion — each test is the witness of one criterion (3: old then new; 4: equal to "Never"); keeping both costs nothing.
  - `[low]` `[patch]` (blind) the left-start highlight test could pass if the right cells held no selection — added `expect(paragraph('new 1').selections, isNotEmpty)`.
  - `[low]` `[patch]` (blind) no test of a right-start highlight — highlight checks added to the right-start copy test, seen failing with the hide limited to the right side (shared root with the verification-gap row).
  - `[low]` `[reject]` (blind) no test that a cleared selection restores the colour — `startsLeft` null gives `selectionColor: null`, which inherits the normal colour; a direct correction would add a test for Flutter's own merge.
  - `[low]` `[reject]` (blind) no Select All test over a shared row or side by side — Select All in a diff is rare; the expected Select All behaviour (start edge from the first selectable) is noted as untested in Implementation Notes.
  - `[low]` `[patch]` (blind) no backward drag test for the `min`/`max` check — added the upward half of "…upward and with Changed words off too", seen failing with a one-way check (shared root with the verification-gap row).
  - `[low]` `[reject]` (blind) no test of a drag starting inside a shared row — a partial shared row is out of scope by the story ("Not in this story").
  - `[low]` `[patch]` (blind) the Changed words off path has no copy test — `_ZoomedDiff` takes `wordMarks`; the Changed-words-off half of the new test (shared root with the verification-gap row).
  - `[low]` `[reject]` (blind) the scope record type is spelled in two files — a typedef adds public surface for two sites; the lint `specify_nonobvious_local_variable_types` rules out `final scope =`.
  - `[low]` `[reject]` (blind) every side cell subscribes to `startsLeft` and rebuilds on a press — only built cells subscribe, once per press; no measured cost (C4: measure first).
  - `[low]` `[reject]` (blind) `ZsColors.of(context).text.withValues(alpha: 0)` is roundabout — it follows the file's own transparent pattern (`colors.textMuted.withValues(alpha: 0)` in `_UnifiedRowList`).
  - `[low]` `[patch]` (blind) the `DiffSharedRowSelection` doc reads as a garbled clause — reworded ("the same text as the separate removed and added rows that Inline changes "Never" shows").
  - `[false]` `[reject]` (blind) `startsLeft` notifies from inside `dispose` — Flutter unmounts child elements before the parent State's `dispose`, so the `ValueListenableBuilder`s have removed their listeners; a notify with no listeners does nothing, and the notifier is disposed after `super.dispose()`.
  - `[low]` `[patch]` (edge) a side-by-side conflict header is one full-width cell built with `left: false`, so a left-start selection copied it but hid its highlight — `_CellSelectionStyle` gets `left || line.kind == HunkLineKind.conflictHeader`; witness "…a conflict header copied with a selection started on the left shows that selection" (Actual alpha 0.0 before).
  - `[low]` `[reject]` (edge) `startsLeft` null while `_box` is null at the start edge — the start edge comes from a pointer over the laid-out content, so `_box` is set; unlikely in use, and a fix adds a branch.
  - `[low]` `[patch]` (edge) a line-ending-only changed row copies one line — same root and fix as the first blind row.
  - `[low]` `[patch]` (verification-gap) a right-start selection is never checked for its highlight — highlight checks in the right-start test, seen failing against a right-only hide.
  - `[low]` `[patch]` (verification-gap) the shared-row copy with Changed words off has no test — added (the `_ZoomedDiff` `wordMarks` parameter).
  - `[low]` `[patch]` (verification-gap) an upward drag over a shared row has no test — added; seen failing with a one-way range check. Starting the upward drag right of the line's text copied nothing even with plain rows: deferred (pre-existing).
  - `[low]` `[defer]` (intent) the witnesses use `_line` fixtures, not jj's output for the Inline changes setting, nor the running app — the running-app copy is the story's third witness, Ralph's after the loop (deferred).
  - `[false]` `[reject]` (intent) the test reads render state, not pixels — `RenderParagraph.selectionColor` is the colour the paragraph paints its selection with; a transparent colour paints nothing.
  - `[low]` `[patch]` (intent) only a left-start drag is tested — right-start checks added (same root as the verification-gap row); Select All noted untested.
  - `[low]` `[reject]` (intent) the diff pins the copy of a partial shared row — that copy is the behaviour from before the change; the test only guards the whole-row check.
  - `[false]` `[reject]` (intent) the highlight is hidden on the other side in every row, not only rows with text on both sides — a row with text on one side has nothing on the other to hide, so the rule is the same.
  - `[false]` `[reject]` (intent) boundaries hold by inspection — no defect claimed.

## Verification

**Commands:**
- `flutter test test/features/graph/inspector_diff_view_test.dart` (in `app/`) -- expected: all pass
- `cargo make --allow-private test-dart-analyze` -- expected: no findings
- `dart format --set-exit-if-changed lib test` (in `app/`) -- expected: no changes

**Checks run (final tree):**
- `flutter test test/features/graph/inspector_diff_view_test.dart` -- 131 passed.
- `flutter test test/features/graph test/features/undo_timeline test/features/settings test/architecture` -- 1692 passed, 3 skipped (pre-existing skips).
- `cargo make --allow-private test-dart-analyze` -- 0 findings.
- `dart format --set-exit-if-changed lib test` (in `app/`) -- 0 changed.
- No Rust, FFI or schema change: no cargo checks, codegen or parity oracle needed. Full gate not run (gate rule).

**Witnesses** (all in `app/test/features/graph/inspector_diff_view_test.dart`, each seen failing before its change):
- "unified, a drag over a shared row copies its old line, then its new line, each on its own line" -- Expected `'line two\nline three\nline THREE\nline four'`, Actual `'line two\nline threeTHREE\nline four'`.
- "unified, a shared row copies as the removed and the added row of Inline changes "Never" do" -- the two-row copy passed, then `expect(await copyTwoToFour(tester, shared), never)` failed with the same `line threeTHREE`.
- "side by side, a drag starting on the left shows the selection on the left side only" -- `expect(shows('new $n'), isFalse)`: Expected false, Actual true (`new 1`).
- "side by side, a drag starting in a right cell over several rows copies only the right lines, one per line" (highlight checks added) -- with the hide limited to the right side (`startedLeft != true || left`), `expect(shows(paragraph(left(3))), isFalse)`: Expected false, Actual true.
- "unified, a shared row that changes only its line ending copies as two lines, as "Never" shows it" -- Expected `'…line three\nline three\nline four'`, Actual `'…line three\nline four'`.
- "side by side, a conflict header copied with a selection started on the left shows that selection" -- `expect(shown.selectionColor?.a, greaterThan(0))`: Actual 0.0.
- "unified, a shared row copies as its old and new line upward and with Changed words off too" -- with the whole-row check one-way (`startOffset == 0 && endOffset == contentLength`): Actual `'line two\nline threeTHREE\nline four'`. The Changed-words-off half guards the wrap's place (it passes with the wrap in `addLine` either way).
- "unified, a drag ending inside a shared row copies the part it shows" -- guards the whole-row check (partial selection is out of scope; its copy is unchanged): with the check forced true, Actual `'line two\nline three\n…'`.

## Auto Run Result

Status: built

**Summary.** The finding reproduced (C1): in a unified diff, a drag over the shared row `line [-three-]{+THREE+}` copied `line threeTHREE`, and a side-by-side drag from the left left the right cells highlighted. Now a shared row that the selection covers whole copies as its old line, then its new line, one per line, the same text as the removed and added rows of Inline changes "Never". A selection over part of a row copies as before. In side by side, the side the selection did not start on paints its selection transparent, so only the copied side shows it; a conflict header counts as left text, as the copy reads it.

**Files changed.**
- `app/lib/src/features/graph/diff_shared_row_selection.dart` -- new: `DiffSharedRowSelection`, a nested `SelectionContainer` whose delegate copies a whole shared row as `old\nnew`.
- `app/lib/src/features/graph/inspector_diff_hunk.dart` -- `_UnifiedRowList.addLine` wraps a changed row; `_CellSelectionStyle` hides a side cell's highlight while the selection started on the other side.
- `app/lib/src/features/graph/diff_selection_scope.dart` -- `startsLeft` is a `ValueNotifier` handed out by `diffSelectionOf`.
- `app/lib/src/features/graph/diff_selection_content.dart` -- the record type of `diffSelectionOf`.
- `app/lib/src/features/graph/inspector_diff_view.dart` -- `diffSharedLines`; the line-break strip shared with `diffLineText`.
- `app/test/features/graph/inspector_diff_view_test.dart` -- the witnesses; `_ZoomedDiff` takes `wordMarks`.

**Review.** 26 findings (thorough: blind, edge case, verification gap, intent alignment): 0 high, 0 medium, 22 low, 4 false. Patched (all low): the line-ending-only changed row, the conflict header's highlight, the right-start, upward and Changed-words-off tests, the stronger left-start check, the doc wording. Deferred: the running-app check for Ralph; an upward drag that starts past a line's end copies nothing (pre-existing, seen in a widget test with plain rows); a changed block over several shared rows copies per row. Rejected, with reasons in the triage log: the repeated first test, tests for clearing, Select All and a drag starting inside a row, the record type spelled twice, per-cell subscriptions, the transparent-colour spelling, the `_box`-null start edge, the partial-row pin, and the 4 false findings.

**Follow-up review recommended:** false (patched: 0 high, 0 medium, 12 low rows in 7 entries).

**Verification.** See `## Verification`: diff view tests 131 passed; graph, undo timeline, settings and architecture tests 1692 passed; analyze 0 findings; format clean. Full gate not run (gate rule for this run).

**Residual risks.** Select All side by side is expected to show and copy the left side only, but no test checks it. The witnesses use the `_line` fixture notation for jj's color-words rows, not jj's output; the running-app check is deferred to Ralph.
