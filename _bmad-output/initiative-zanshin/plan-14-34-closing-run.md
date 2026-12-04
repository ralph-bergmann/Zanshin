---
title: 'Story 14.34 closing run: an upward drag past a line end, and a line jj splits over several shared rows'
type: bugfix
ticket: ''
created: '2026-12-04'
status: built
baseline_revision: '21ec907f5667a32e6e1caf2e802583051da33d5d'
route: oneshot
route_source: auto
risk: low
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 1
followup_review_recommended: false
context:
  - _bmad-output/project-context.md
warnings: []
deferred: []
---

<intent-contract>

## Intent

**Problem:** Story 14.34's run deferred two items. (1) An upward drag that starts past the end of a unified line copied nothing in a widget test. (2) jj can split one old line over several rows of a changed block (the `_jj` example: old line 2454 shows in rows 2454/2454 and 2454/2459, with four added rows between). Each shared row copies its own old and new part, so a copy of the block is not the text Inline changes "Never" copies: all old lines of the block, then all new lines (jj `show_color_words_diff_lines`, the branch without inline words).

**Approach:** (1) Verify first. Investigation showed the test's start point lay outside the view: the line's text box spans the whole 420 px row, so `centerRight + (20, 0)` is at x 429. A start 20 px right of the last glyph, inside the view, copies the lines. Reject the item and keep the corrected helper as the regression guard. (2) Fix: every change row of the unified diff (removed, added, changed) gives its old and new side to the copy. The scope joins consecutive wholly selected change rows of one block (a run of change rows between other rows), then copies the old sides' lines, then the new sides' lines. A single whole shared row keeps today's copy; a part of a row copies as shown.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Never change Story 14.34's code beyond what items 1 and 2 need; side-by-side copying stays as it is.

**Acceptance:**
- WHEN a unified drag covers the whole `_jj` block (from the start of row 2453 to past the end of row 2460's text), the copy shall be row 2453, the old line 2454 once, the six new lines 2454 to 2459, then row 2460, the same text the same drag copies from the block as "Never" shows it.
- WHEN one whole shared row is selected, or a drag ends inside a row, the copy shall stay as today (the existing Story 14.34 tests pass unchanged).
- WHEN an upward drag starts 20 px right of the last glyph of a line, inside the view, the copy shall hold the lines.

</intent-contract>

## Implementation Notes

Oneshot: about 80 lines in three files plus tests.

- `app/lib/src/features/graph/diff_shared_row_selection.dart` -- becomes `diff_change_row_selection.dart`: `DiffChangeRowSelection` wraps a change row's text with its `block`, `oldSide`, `newSide` (line breaks kept); its delegate returns a `DiffRowContent` (a `SelectedContent` with the sides and whether the row is selected whole). `diffRowsText` turns whole rows of one block into their old lines, then their new lines.
- `app/lib/src/features/graph/diff_selection_scope.dart` -- `getSelectedContent` joins consecutive whole `DiffRowContent`s of one block through `diffRowsText`; everything else as today.
- `app/lib/src/features/graph/inspector_diff_view.dart` -- `diffSharedLines` becomes `diffSides`, the raw old and new side of a change line.
- `app/lib/src/features/graph/inspector_diff_hunk.dart` -- `_UnifiedRowList` wraps every change row, with a block object renewed at each other row.

Done as planned. Notes from the run:
- Item 1: a trace of the scope delegate showed no selection event at all for the old start point; the drag started outside the `InspectorDiffView` (x 429 in a 420 wide view). A plain `SelectionArea` probe started past a line's text copies as expected, and so does the diff with the start 20 px right of the last glyph. `copyTwoToFour` now computes that point from the paragraph's last glyph box and asserts it lies inside the view; the upward cases use it.
- Item 2: the block object is `_UnifiedRowList._block`, set on the first change row of a run and cleared by an unchanged row, a gap row, a context row and a conflict header. The no-newline marker row does not end a block (it only follows a file's last line). Hunks show no selectable row between them (their gap row is `SelectionContainer.disabled`), so the scope compares blocks by identity; the test with two hunks pins that.
- `_copied` is a top-level function in `diff_selection_scope.dart`: inside `getSelectedContent` the analyzer flagged cognitive complexity 21 (limit 15), and as a static member it broke `member_ordering`.

Re-derivation after review pass 1 (bad_plan): the code was reverted to the baseline and the KEEP patch applied again, then:
- `DiffRowBlock` (a row count) replaces the plain block object; each `DiffChangeRowSelection` and `DiffRowContent` carries its `index`. `diffRowsText` regroups only when the rows run from index 0 to the block's last row; otherwise it gives each row's old, then new lines.
- `_UnifiedRowList._copiedAs` hands a change line its block, index and sides (the analyzer refused a longer `addLine` and a widget-returning helper); its `_block` comment names the no-newline marker.
- Tests: the `_jj` test asserts the full text; new widget tests for a partly selected split block, an interleaved `-`/`+` block and a closed whitespace gap between two change runs at `-w` (`_ZoomedDiff` and the helper take an `ignoring` read); unit tests of `diffRowsText` in `app/test/features/graph/diff_change_row_selection_test.dart`; `copyTwoToFour` is now `copyLines`.

## Design Notes

A block copies as its old lines, then its new lines, only when the selection holds the block whole: from its first row to its last, each row whole. A selection that holds only some rows of a block (it starts or ends inside the block, or starts or ends on a row boundary inside it) copies those rows one by one: a whole row as its own old side's lines, then its own new side's lines (Story 14.34's rule for one shared row; a removed or added row is then its text), a partly selected row as shown. Each row knows its block and its index in it; the block knows how many rows it has.

Example, the `_jj` block (rows 2454/2454, 2455–2458 added, 2454/2459): a drag from row 2453 to past row 2460 copies `old 2454`, then new 2454–2459. A drag from the middle of row 2454/2454 to past row 2460 copies the part of 2454/2454 as shown, rows 2455–2458, then row 2454/2459's old part and its new line, as Story 14.34 did.

## Plan Change Log

### 2026-12-05 — review pass 1 (bad_plan)
- Trigger: blind-hunter, edge-case-hunter, verification-gap (other finding) and intent-alignment all found that a selection holding only some rows of a split block regroups them: rows 2455–2459 whole after a partial 2454/2454 copied the old fragment `GitResetHeadError::from_git(err.into_error()))?;` as a line above the added lines, where Story 14.34 copied it next to its new line; a selection ending inside the block copied `        .map_err(|err| ` alone as an old line.
- Amended: Design Notes above (a block regroups only when held whole; otherwise per row).
- Known-bad state avoided: a partly selected block copying a stray old fragment as a line of its own, or worse than Story 14.34's per-row copy.
- KEEP: everything of pass 1 (`/private/tmp/claude-502/s/146136093909/scratchpad/keep-pass1.patch`): the rename to `DiffChangeRowSelection`, `DiffRowContent`, `diffRowsText`, `diffSides`, `_copied`, the `_block` resets, the corrected drag helper, both new widget tests. Also apply in the re-derivation the low patches of pass 1: the `_jj` test asserts the full expected text; an interleaved plain `-`/`+` block test (Never order); a test with a closed whitespace gap row between two change runs of one hunk; unit tests of `diffRowsText` (CRLF, a side without a final line break, an empty side, a side that is only `\n`); the `_block` comment names the no-newline marker; the helper `copyTwoToFour` is renamed `copyLines`.

## Review Triage Log

### 2026-12-05 — Review pass
- verdicts: 22 findings — high 0, medium 5, low 11, false 6, maybe-false 0
- findings:
  - `[low]` `[patch]` Blind: the `_jj` test compares the new code with itself (the "Never" rows are change rows too) and checks only a prefix — folded into the re-derivation (KEEP): assert the full expected text.
  - `[medium]` `[bad_plan]` Blind: a drag starting inside row 2454/2454 to past the block's end regroups rows 2455–2459 and moves old fragment `GitResetHeadError::from_git(err.into_error()))?;` above the added lines; Story 14.34 kept it beside its new line — real, caused by this change; plan amended (Design Notes: regroup only a whole block).
  - `[low]` `[patch]` Blind: plain `-`/`+` blocks are regrouped and no test pins it — folded into the re-derivation: an interleaved `-a`,`+A`,`-b`,`+B` block test.
  - `[low]` `[patch]` Blind: no unit tests for `diffSides` / `diffRowsText` (CRLF, no final newline, empty side, `\n` only) — folded into the re-derivation: unit tests of `diffRowsText`; `diffSides` is covered through the widget tests.
  - `[low]` `[reject]` Blind: `diffRowsText` repeats the line-break rule of `_withoutLineBreak` — a duplicated three-line rule with no user-facing defect; sharing it means `diff_change_row_selection.dart` importing the 2 200-line `inspector_diff_view.dart` for one private helper made public.
  - `[false]` `[reject]` Blind: `diffSides` treats every other kind as changed and would double a context line — its only caller passes removed, added and changed lines only (`inspector_diff_hunk.dart` `addLine`), and the doc names "a change line".
  - `[low]` `[reject]` Blind: the sides are computed for every change row on each build — a `where`/`map`/`join` over a row's few segments, next to the `_LineText` spans built for the same row; no measurable cost, and moving it into the delegate adds a dependency on `HunkLine` there.
  - `[low]` `[patch]` Blind: the `_block` comment says any other row ends a block, but the no-newline marker does not — folded into the re-derivation: the comment names the marker.
  - `[low]` `[patch]` Blind: the helper name `copyTwoToFour` no longer fits — folded into the re-derivation: renamed `copyLines`.
  - `[false]` `[reject]` Blind: the plan lacks Witnesses and check outcomes — plan-only, no code defect; they are written at Finalize.
  - `[low]` `[patch]` Verification gap: no test covers the block reset at a gap row inside one hunk; dropping `_block = null` in `addGap` would merge two runs across a closed whitespace gap — folded into the re-derivation: a widget test with a closed gap between two change runs, witnessed by removing that reset.
  - `[medium]` `[bad_plan]` Verification gap (other): a drag starting inside 2454/2454 copies the joined old fragment as a line — same root cause as the Blind partial-block finding.
  - `[false]` `[reject]` Intent: item 1's rejection settles only the harness; the real inspector may have pressable space right of the diff (reading 1C) — in the app the same `InspectorDiffView` spans the inspector, and a line's text box spans its row (the test found `centerRight` at x 409 of 420), so any press right of a line's text inside the diff lands in its paragraph; a press outside the diff view is outside the `SelectionArea` and selects nothing in any Flutter view.
  - `[low]` `[reject]` Intent: the helper no longer exercises a drag that ends past the view's right edge — that path is covered by `a selection drag held past the right edge scrolls sideways; the copy still starts at the press (both layouts)`.
  - `[low]` `[patch]` Intent: the change regroups plain `-`/`+` runs too, wider than the item — intended: "Never" prints a block's old lines, then its new lines (jj `show_color_words_diff_lines`, the branch without inline words), and the `_jj` block needs its added rows; same patch as the interleaved-block test.
  - `[medium]` `[bad_plan]` Intent: only whole-block selections are tested; a partial block copies the old fragment — same root cause as the Blind partial-block finding.
  - `[false]` `[reject]` Intent: the "Never" fixture is hand-built, not checked against the CLI — it follows the pinned source read in this run (`git -C ../jj show v0.47.1:cli/src/diff_util.rs`, `show_color_words_diff_lines`: without inline words it prints every `lines.before` row from `line_number.left`, then every `lines.after` row from `line_number.right`), so `-2454`, then `+2454`…`+2459`.
  - `[false]` `[reject]` Intent: no `## Auto Run Result`, no Witnesses, no check outcomes in the plan — plan-only, written at Finalize.
  - `[medium]` `[bad_plan]` Edge: a selection starting on a later whole row of a block (first split row unselected) copies an old fragment as a full line — same root cause.
  - `[medium]` `[bad_plan]` Edge: a selection ending inside a block before the row that completes a split old line copies `        .map_err(|err| ` as a full line — same root cause.
  - `[false]` `[reject]` Intent (descriptive): the two-hunk test would give the same text before the change, so it is no witness — it is a witness of the `identical` block check in `_copied` (seen red with the check off: `Actual: 'line two\nline three\nline nine\n…'`); the pre-change code never grouped, so it needs no witness against the baseline.
  - `[low]` `[reject]` Intent: the plan's acceptance says the existing tests "pass unchanged" while the helper geometry changed — the test bodies and expectations are unchanged; the moved end point stays in the same row past its text, which the helper doc states.

### 2026-12-05 — Review pass (loop 1)
- verdicts: 17 findings — high 0, medium 0, low 13, false 4, maybe-false 0
- findings:
  - `[low]` `[patch]` Blind: the whole-block check reads only the end indices, not that every row is there — `diffRowsText` now compares the number of rows with the block's `count`; the row index is gone.
  - `[low]` `[patch]` Blind: no test for the drag that sent pass 1 back (starting inside row 2454/2454) — added as the third case of the partial-block test: `.map_err(|err| {`, the added rows, then row 2454/2459's old part and new line.
  - `[low]` `[reject]` Blind: a partly selected block copies half-line old fragments such as `        .map_err(|err| ` — that is Ralph's 2026-12-04 per-row rule for a shared row (its old part, then its new part), kept for a part of a block by design; the `diffRowsText` doc now says a line may come out in parts.
  - `[low]` `[patch]` Blind: `DiffRowBlock.rows` is a mutable box with a confusing name, bumped inside a record literal — renamed `count`, bumped in its own statement.
  - `[low]` `[patch]` Blind: the `_block` comment gives the wrong reason for the no-newline marker — it now says added rows may follow the old file's last line and the marker holds no selectable text. No test: ending the block there changes no copy (a block of only removed rows copies as its old lines, one of only added rows as its new lines).
  - `[low]` `[patch]` Blind: the docs miss the per-row case of a partly selected block, and `_copied`'s doc misses the grouping — `DiffChangeRowSelection`'s doc and `_copied`'s doc updated.
  - `[low]` `[patch]` Blind: `diffRowsText` throws on an empty list without saying so — its doc says "at least one".
  - `[low]` `[reject]` Blind: the `-w` test hand-builds its `FileDiff` with an unexplained fingerprint — the same shape and `'f'`/`'w'` fingerprints as the file's `ignoring` helper; extending `_file` for one test adds more than it saves.
  - `[low]` `[patch]` Verification gap: no test for the block reset at a context row inside one hunk — `unified, a context row or a conflict header between two blocks of one hunk ends the first block`, seen red with the reset in `_copiedAs` taken out.
  - `[low]` `[patch]` Verification gap: no test for the block reset at a conflict header — the same test's second case, seen red with that reset taken out.
  - `[false]` `[reject]` Intent: carried — item 1's evidence lives in the harness, not the app; a press right of a line's text inside the diff lands in its row-wide paragraph, a press outside the view is outside the `SelectionArea`.
  - `[low]` `[reject]` Intent: carried — downward drags no longer end past the view's edge; covered by the edge auto-scroll copy test.
  - `[false]` `[reject]` Intent: carried — the "Never" fixture is hand-built; it follows the pinned `show_color_words_diff_lines`.
  - `[low]` `[reject]` Intent: a selection that starts inside the block still copies the old fragment as a line — same as the Blind fragment row: Ralph's per-row rule, kept by the Design Notes.
  - `[low]` `[reject]` Intent: carried — plain `-`/`+` runs are regrouped, wider than the item; "Never" prints a block's old lines, then its new lines; pinned by the interleaved-block test.
  - `[false]` `[reject]` Intent: a block partly scrolled out of a lazy list may not count as whole — a block lies inside one hunk, and `_Rows` builds every row of a hunk in a `Column`, so all its rows are built and selectable.
  - `[false]` `[reject]` Intent: carried — no Witnesses list or Auto Run Result yet; written at Finalize below.
- Edge-case hunter: no findings.

## Verification

**Witnesses:**
- `unified, a line jj splits over several shared rows copies as "Never" does: the old line, then the new lines` — red at the baseline: `expect(await copyBlock(split), shown)`, `Actual: '        .into_inner()\n        .map_err(|err| \n        .map_err(|err| {\n…'`.
- `unified, a selection that holds only some rows of a split line copies each row as its old, then its new part` — red against the pass-1 code (regrouping without the whole-block check): `Actual: 'GitResetHeadError::from_git(err.into_error()))?;\n            let (source, out) = err.into_parts();\n…'`.
- `unified, removed and added rows of one block copy as "Never" shows them: the old lines, then the new lines` — red with the regrouping off (each row on its own, as the baseline copies): `Actual: 'line two\nline three\nline THREE\nline 3b\n…'`.
- `unified at -w, change rows on both sides of a closed whitespace gap copy each block as its own old, then new lines` — red with `_block = null` taken out of `addGap`: `Actual: 'line a\nline b\nline A\nline B'`.
- `unified, a context row or a conflict header between two blocks of one hunk ends the first block` — red with the reset in `_copiedAs` taken out (first case) and with the conflict-header reset taken out (second case): `Actual: 'line two\nline a\nline A\nline a2\n…'`.
- `unified, shared rows of two hunks with no line between them copy each as its old line, then its new line` — red with the `identical` block check in `_copied` taken out: `Actual: 'line two\nline three\nline nine\n…'`.
- Item 1 changes no behaviour: only the test helper's start point moved inside the view.

**Checks run:**
- `cd app && flutter test test/features/graph/inspector_diff_view_test.dart test/features/graph/diff_change_row_selection_test.dart` -- 140 passed.
- `cd app && flutter test test/features/graph` -- 1482 passed, 3 skipped.
- `cd app && flutter test` -- one failure, `graph_real_repo_test.dart`: "an untouched composer whose description changed unseen commits nothing and shows the hint; a second Commit writes the text it shows"; it passed alone and in the `test/features/graph` run; a real-worker composer test, unrelated to the diff copy.
- `cargo make --allow-private test-dart-analyze` -- 0 findings (earlier runs flagged complexity, member ordering, a long `addLine`, a widget-returning helper and repeated expressions; all fixed).
- `cd app && dart format --set-exit-if-changed lib test` -- 0 changed.
- A probe (deleted) showed a plain `SelectionArea` copies an upward drag that starts past a line's text.

**Commands:**
- `cd app && flutter test test/features/graph/inspector_diff_view_test.dart test/features/graph/diff_change_row_selection_test.dart` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` -- expected: no findings
- `cd app && dart format --set-exit-if-changed lib test` -- expected: no changes

## Auto Run Result

Status: built

Items:
1. Rejected: no defect. The test's start point, `centerRight + (20, 0)` of "line four", lay at x 429 in the 420 px view, because a line's text box spans its whole row; the drag started outside the `SelectionArea` and no selection event reached the diff. An upward drag that starts 20 px right of the last glyph, inside the view, copies the lines (plain removed and added rows and shared rows); the test helper `copyLines` now starts there and asserts the point lies inside the view.
2. Fixed (commit 6598edccd3ed9f2b486771419fe9ac458cd0ec4a): every removed, added and changed row of the unified diff carries its old and new side and its block (a run of change rows between other rows). A selection that holds a whole block copies its old lines, then its new lines, the text Inline changes "Never" copies; old line 2454 of the `_jj` example now copies once and whole. A selection that holds a part of a block copies row by row as Story 14.34 did; a part of a row copies as shown.

Summary: `DiffSharedRowSelection` became `DiffChangeRowSelection` (with `DiffRowBlock`, `DiffRowContent`, `diffRowsText`), `diffSharedLines` became `diffSides`, `_copied` in the selection scope joins whole rows of one block, `_UnifiedRowList` wraps every change row and ends a block at any other row.

Files changed:
- `app/lib/src/features/graph/diff_change_row_selection.dart` (was `diff_shared_row_selection.dart`): the change row's selection, its block, its content and the block copy.
- `app/lib/src/features/graph/diff_selection_scope.dart`: the copy joins whole change rows of one block.
- `app/lib/src/features/graph/inspector_diff_view.dart`: `diffSides`, the raw sides of a change line.
- `app/lib/src/features/graph/inspector_diff_hunk.dart`: the unified rows wrap change rows and count blocks.
- `app/test/features/graph/inspector_diff_view_test.dart`: the helper `copyLines` (start inside the view, `ignoring` read), six new copy tests, `_ZoomedDiff.ignoring`.
- `app/test/features/graph/diff_change_row_selection_test.dart`: unit tests of `diffRowsText`.

Review: pass 1, 22 findings: 5 medium routed to bad_plan (a partly selected block regrouped its rows), re-derived with the whole-block rule; 7 low folded into the re-derivation as patches; 4 low and 6 false rejected. Pass 2 (loop 1), 17 findings: 8 low patched (the count check, a mid-row start test, the block rename, comments and docs, context-row and conflict-header tests); 5 low and 4 false rejected, some carried from pass 1; reasons in the triage log. Nothing deferred.

Follow-up review recommended: false (pass 2 patched high 0, medium 0, low 8).

Verification: see the verification notes; no full gate (gate rule of this run).

Residual risks:
- The `addUnchanged` block reset has no test; an unchanged row only stands before or after a hunk's own rows, so it never splits two runs.
- A partly selected split block still copies parts of a line as lines, by Story 14.34's per-row rule. If Ralph wants a part of a block to copy whole lines, that is a new rule for him to decide.
- Item 1 was settled in widget tests, not in the running app.
