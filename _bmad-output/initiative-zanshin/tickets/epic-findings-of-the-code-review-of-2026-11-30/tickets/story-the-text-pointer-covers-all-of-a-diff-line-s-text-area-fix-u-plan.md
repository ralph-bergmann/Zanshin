---
title: 'The text pointer covers all of a diff line''s text area'
type: bugfix
ticket: '39'
created: '2026-12-05'
status: done
baseline_revision: '745f565d094b5b11c94489d48f64445c0defdf23'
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
      Check for Ralph after the loop (the story is [UI]): in the running app, scroll a diff sideways, side by side with
      the sides together and apart and unified, and hover a long line, a short line and a conflict header from the
      number to the cell's right edge; the pointer must be the text pointer there and the arrow over the numbers, the
      grip strip, the part gutter and the divider.
    evidence: |-
      The ticket asks for the hit test in the running app (VM evaluate or Computer Use). This unattended run starts no
      app; the widget test hovers every one of these spots with a real mouse pointer.
    severity: low
    resolved: >-
      2026-12-05 — record: checked by the story loop in the running app (hit test through the VM, long and short
      lines): side by side together scrolled 100, apart scrolled 150 / 60, and unified scrolled 60 show the text
      pointer without a gap from the blank after the number to the cell's right edge; the arrow over the numbers
      and the divider.
  - summary: >-
      Question for Ralph: should the 8 px left padding before a side-by-side line number show the text pointer too? A
      drag from it selects (from the first character shown), but it lies left of the number, which keeps the arrow.
    evidence: |-
      The ticket's scope starts the text area at the blank after the number, so this run keeps the arrow there (the
      widget test pins it). A text pointer left of the number would make the pointer switch text, arrow, text across
      one cell. A conflict header has no number: its left padding now shows the text pointer.
    location: >-
      app/lib/src/features/graph/inspector_diff_hunk.dart (_SideCell)
    severity: low
    resolved: >-
      2026-12-05 — record: Decided (Ralph, 2026-12-05): the padding before a side-by-side line number keeps the arrow.
---

<intent-contract>

## Intent

**Traces:** R5

**Problem:** Over a diff line's text the mouse pointer is partly the arrow, although a drag there selects. The text pointer comes only from Flutter's `Text` (a `MouseRegion` over the text's own box), so side by side, scrolled sideways, the arrow covers the right part of each cell's shown text (as wide as the scroll offset: the cell's `DiffSideOverflowBox` is the cell's width, and its hit test runs after the text's translation) and a short line's whole row; unified, the 8 px blank after the pinned numbers and the part right of a short line's end show the arrow.

**Approach:** Each line's text area gets a `MouseRegion` with the text pointer of its own: side by side the cell from the blank after the number to its right edge (padding included, the divider excluded); unified the row with the pin's 8 px blank. The number columns, the grip strip and the part gutter get the arrow (`SystemMouseCursors.basic`) inside it, so they keep the pointer they show now.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Also never: change what a drag selects (Stories 14.36 to 14.38) or pointer shapes elsewhere in the app (ticket non-goals); change hit testing of the selection, the hover or the menus (the new regions are mouse regions only); publish to claude.ai.

**Acceptance:**
- WHILE a diff is scrolled sideways, WHEN the mouse hovers a line's row anywhere from the blank after the line number (unified: after the pinned number group) to the cell's right edge, its padding included, the pointer shall be the text pointer, for a long line and right of a short line's end, unified and side by side with the sides together or apart.
- WHEN the mouse hovers a line number, the pointer shall be the arrow, in both layouts.

</intent-contract>

## Implementation Notes

Oneshot: about 20 lines of product code in `inspector_diff_hunk.dart` plus one widget test.

- `app/lib/src/features/graph/inspector_diff_hunk.dart` -- `_SideCell`: the text-pointer region inside the cell's left padding, so it reaches from the number to the right padding; `_SideCellLine`: the number in an arrow region. `_UnifiedRow`: the row in a text-pointer region; `_UnifiedPin`: the grip, gutter and numbers (`_NoSelect`) in an arrow region, so only the 8 px blank shows the text pointer.
- `app/test/features/graph/inspector_diff_view_test.dart` -- the witness in group `scrolled sideways, the selection holds no hidden character`.

As built:

- **Reproduced in every case before the change** (scroll offset 100, both sides when apart): side by side, a long line showed the arrow from about 84 px into its text area to the cell's right edge (the last ~100 px of the shown text plus the padding: the scroll offset's width, as Ralph's measurement in the running app shows) and over the blank after the number; a short line scrolled out of view showed the arrow over its whole cell. Unified: the arrow over the pin's 8 px blank after the numbers and right of a short line's end. The numbers already showed the arrow.
- Cause, confirmed by the coordinator's hit-test path in the running app: the cell's `DiffSideOverflowBox` has the clip's width but is hit-tested after the text's translation by the scroll offset, so `RenderBox.hitTest`'s own-size check drops every point in the clip's last offset-wide strip before it reaches the paragraph and its `MouseRegion`.
- Fix: a private `_TextPointer` (a `MouseRegion` with `SystemMouseCursors.text`) around each line's text area: side by side inside the cell's left padding, with the right padding moved inside it (the divider, the cell's right border, stays outside); unified around the row. The numbers (both layouts) and, unified, the pin's grip, gutter and numbers sit in a `MouseRegion` with `SystemMouseCursors.basic`, so they keep the arrow (the grip's `defer` resolves to it as before; the checkbox keeps its own pointer). The left padding before a side-by-side number keeps the arrow (the ticket's area starts after the number).
- Not changed: the overflow box's hit test. The coordinator suggested fixing the pointer where the scroll offset is applied; that alone would reach only the shown text of a long line, not the blank after the number, the right padding or right of a short line's end (the paragraph's box ends with its text), which the ticket's scope 1 also asks for. With the text-area region in place a hit-test change shows no difference in the pointer, so it would have no witness. The witness scrolls each side and hovers to the slot's right end.
- Review patch: the unified conflict-header row (a plain `Container`, not a `_UnifiedRow`) is wrapped in `_TextPointer` too, and a side-by-side header's left padding moves inside its text region, since a header has no number.
- `_TextPointer` exists because the extra `MouseRegion` lines pushed `_SideCell.build` past the 50-line lint (`avoid_long_functions`); it also holds the one "why" comment for both layouts.

## Verification

**Commands:**
- `flutter test test/features/graph/inspector_diff_view_test.dart` (in `app/`) -- expected: all pass.
- `flutter test test/features/graph` (in `app/`) -- expected: all pass.
- `cargo make --allow-private test-dart-analyze` -- expected: no finding.
- `dart format --set-exit-if-changed lib test` (in `app/`) -- expected: no change.

**Manual checks (if no CLI):**
- This unattended run starts no app; the running-app check goes to `deferred` for Ralph.

## Auto Run Result

Status: built

**Summary:**
- Reproduced in a widget test before the change, scrolled sideways.
  - Side by side, sides together and apart: the arrow over the last scroll-offset-wide strip of a long line's shown text and over the right padding. A short line's or a conflict header's cell showed the arrow over nearly all of it.
  - Unified: the arrow over the 8 px blank after the pinned numbers and over the row's right padding.
- A private `_TextPointer` (a `MouseRegion` with the text pointer) now covers each line's text area. Side by side it runs from the blank after the number to the cell's right edge, padding included. A header has no number, so its area starts at the cell's left edge. Unified it covers the whole row, and a conflict header's row too.
- The numbers, and in the unified pin the grip and gutter, sit in an arrow region (`SystemMouseCursors.basic`), so they keep the arrow. The divider and the side-by-side part gutter lie outside every text region.
- The coordinator relayed Ralph's hit-test path and suggested fixing the pointer where the scroll offset is applied (`DiffSideOverflowBox` / `DiffPinned`). Not done, for two reasons:
  - That fix alone reaches only the shown text of a long line. It misses the blank after the number, the padding and the area right of a short line's end: the paragraph's box ends with its text, and the ticket's scope 1 asks for all three.
  - With the text-area region in place, a hit-test change shows no difference in the pointer, so it would have no witness.
  - Nothing else reads a hit in that strip: the cell's ancestors (`DiffTextLead`, `_MenuOn`, the selection's gestures) are still hit through the cell's box.
- The witness scrolls each side and hovers to the slot's right end, as asked.

**Files changed:**
- `app/lib/src/features/graph/inspector_diff_hunk.dart`:
  - `_TextPointer`, added;
  - `_SideCell`: the text region inside the left padding, and a header's left padding inside it;
  - `_SideCellLine` and `_UnifiedPin`: the arrow regions;
  - `_UnifiedRow` and the unified conflict-header row: wrapped in `_TextPointer`.
- `app/test/features/graph/inspector_diff_view_test.dart`: the witness.

**Review:** 18 findings: 15 low, 3 false; no high, no medium.
- Patched (low):
  - the unified conflict-header row gets the text pointer, and the side-by-side header's left padding joins the text area;
  - the witness runs with and without the part gutter, scrolled by 100 and to the end, with a conflict header and a changed short line. Before each text area it scans the lead (grip, gutter, padding, numbers) for no text pointer.
- Deferred:
  - Ralph's running-app check;
  - the question whether the left padding before a side-by-side number gets the text pointer.
- Rejected, with reasons in the triage log:
  - the hit path left unchanged (false);
  - the no-newline marker inside the text area;
  - the empty side cell;
  - moving the arrow into `_NoSelect`;
  - the test's 8 px literals;
  - the unified right edge read as the viewport's (false);
  - the plan bookkeeping (false).

**Follow-up review recommended:** false. Only low entries were patched (patched: high 0, medium 0, low 8 rows in two entries: the unified header and the lead scan).

**Verification:** see Verification Notes. The full gate was not run (gate rule).

**Residual risks:**
- Not checked in the running app (deferred to Ralph).
- The no-newline marker row shows the text pointer and an empty side cell the arrow; a drag from either starts a selection.

## Verification Notes

**Checks run (2026-12-05):**
- `flutter test test/features/graph/inspector_diff_view_test.dart` (in `app/`) -- 158 passed (after the review patches).
- `flutter test test/features/graph` (in `app/`) -- 1505 passed, 3 skipped (pre-existing), before the review patches.
- `flutter test` (all of `app/`) -- 3242 passed, 32 skipped (pre-existing), before and after the review patches.
- `cargo make --allow-private test-dart-analyze` -- 0 findings. Two findings were fixed on the way: `avoid_long_functions` on `_SideCell.build`, which is why `_TextPointer` exists, and `omit_obvious_local_variable_types` in the test.
- `dart format --set-exit-if-changed lib test` (in `app/`) -- 0 changed.
- No Rust, FFI, schema or other package change: no cargo checks, codegen or parity oracle. Full gate not run (gate rule).

**Witnesses** (in `app/test/features/graph/inspector_diff_view_test.dart`, group `scrolled sideways, the selection holds no hidden character`):
- `scrolled sideways, the pointer is the text pointer from the blank after the number to the cell's right edge, right of a short line's end too, and the arrow over the number, both layouts, the sides together or apart`:
  - Written and run red before the change, at `expect(failures, isEmpty)`.
  - First version: every case failed. Side by side, a long line showed the arrow from 84.5 px into its text area to the edge (`[0.5, 6.5, 84.5, 90.5, …]`), and a short line over all of it. Unified: `[0.5, 6.5]` (the pin's blank).
  - After the review patches, run again against the baseline `inspector_diff_hunk.dart`: red in every case, including `unified … end: true, <<<<<<< conflict … [408.5, 414.5, 417.5]` (the header row's right padding) and the side-by-side header (`[0.5, 6.5, 12.5, …]`).
  - With the unified pin's arrow region set to `MouseCursor.defer`: red at `unified … the text pointer this far into the lead: [0.5, 3.5, …]` and `over the number SystemMouseCursor(text)`.
  - Green with the change.

## Review Triage Log

### 2026-12-05 — Review pass
- verdicts: 18 findings — high 0, medium 0, low 15, false 3, maybe-false 0
- findings:
  - `false` `reject` (intent) The diff fixes the cursor surface, not the hit path: the overflow box still drops the scroll-offset strip for every hit-test consumer — nothing else reads a hit there: the cell's ancestors (`DiffTextLead` MetaData for `_leadAt`, `_MenuOn`, the `SelectionArea` gestures) are hit through the cell's `DecoratedBox`, and the paragraph's spans carry no recognizers. The selection works with global positions (Stories 14.36–14.38 tests green).
  - `low` `patch` (intent) Scope 2 is checked only at a number's centre: no grip, gutter, checkbox or gap rows — the witness now runs with the part gutter and scans each lead (grip, gutter, padding, numbers) for no text pointer; red with the unified pin's arrow region taken back.
  - `low` `reject` (intent) The no-newline marker now shows the text pointer, although the marker itself does not select — it lies inside the line's area and is no `_NoSelect`, so a drag from it starts a selection; the text pointer matches that. Not in the ticket's list of what keeps the arrow.
  - `false` `reject` (intent) Unified "the cell's right edge" is read as the viewport's edge — that is the visible end while scrolled; the witness now also scrolls to the end, where the row's own right edge (its padding) shows.
  - `low` `defer` (intent) The running-app witness is not shown — this unattended run starts no app; deferred to Ralph.
  - `low` `patch` (verification-gap) Unified pin: the arrow over the grip strip, the part gutter and the blank between the number columns is not checked — the lead scan with the gutter on; same group as above.
  - `low` `patch` (verification-gap) The unified conflict-header row gets no text pointer, side by side it does — real: its right padding showed the arrow (red at baseline, `end: true`; at scroll 100 its paragraph spans the row, so the claim "right of a short header's end" holds only for the padding). Wrapped in `_TextPointer`; a header joins the witness.
  - `low` `patch` (verification-gap, other) The same unified header row — same entry.
  - `low` `patch` (edge) The unified conflict-header row has no `_TextPointer` — same entry.
  - `low` `reject` (edge) An empty side cell (no line) shows the arrow, though a drag there selects — the ticket covers a line's text area, and an empty cell has no line and no text (Ralph's decision: the text pointer covers the text). Unchanged by this diff.
  - `low` `patch` (edge) The plan claims every line kind is covered while the unified header was not — fixed by the header patch.
  - `low` `patch` (blind) Unified conflict-header rows are left out — same entry.
  - `low` `reject` (blind) The no-newline marker row shows the text pointer — same reason as the intent row above.
  - `low` `defer` (blind) The left padding before a side-by-side number keeps the arrow although a drag there selects; a header has no number — the header part is patched (its left padding is in the text area now). For numbered lines the ticket starts the area at the blank after the number; whether the padding left of the number should get the text pointer too is a question for Ralph, deferred.
  - `low` `reject` (blind) The arrow regions are duplicated and belong in `_NoSelect` — moving the cursor into `_NoSelect` also reaches its other uses (gap rows, the side-by-side gutter) for no defect; two sites, each with its own reason.
  - `low` `patch` (blind) The witness leaves out most of scope 2 — same entry as the lead scan.
  - `low` `reject` (blind) The test hard-codes the 8 px paddings — they are the product's spacing; the spans are measured from the clip and the pin; a change of the padding is unlikely and would only narrow what is checked.
  - `false` `reject` (blind) The plan's `deferred` is empty and has no Witnesses list — plan bookkeeping filled at finalize, not a code defect.
