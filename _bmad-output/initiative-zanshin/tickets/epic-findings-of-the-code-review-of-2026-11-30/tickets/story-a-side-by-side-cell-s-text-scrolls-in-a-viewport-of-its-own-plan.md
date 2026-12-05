---
title: 'A side-by-side cell''s text scrolls in a viewport of its own'
type: refactor
ticket: '40'
created: '2026-12-05'
status: done
baseline_revision: '4db346c006ece05fb4e6aa358da32b23da682ad9'
route: full
route_source: auto
risk: medium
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
      Question for Ralph: with the sides together the content keeps its outer `DiffPinned(controller: horizontal)`
      inside one `SingleChildScrollView`. One scroll extent built from the cells' reports would change the together
      extent: `_DiffWidthBox` counts rows spanning both sides (a conflict header, the gap and unchanged bands, the mode
      row) at half their overflow today, the cells' reports would count a header in full and the bands and the mode
      row not at all. Keep the outer pin? (Recommendation: keep it; the refactor must not change the extent.)
    evidence: |-
      Design Notes, "The outer pin with sides together stays". Two scroll views on one `ScrollController` would give
      it two positions, and `offset`, the scroll bar and the pins read one.
    severity: low
    resolved: >-
      2026-12-05 — handed on: Story 14.43 scope 2 (Decided, Ralph: the sides together drop the outer pin).
  - summary: >-
      Check for Ralph after the loop: in the running app, scroll a side-by-side diff sideways (sides together and
      apart) and hit-test along a long line's cell from its left to its right edge; the line's text must be hit
      everywhere, the slot's last scroll-offset-wide strip included.
    evidence: |-
      This unattended run starts no app. The widget witness hit-tests every 3 px along both cells' slots with the
      sides together and apart, scrolled by 100.
    severity: low
    resolved: >-
      2026-12-05 — record: checked by the story loop in the running app after Story 14.41 (hit test through the VM):
      side by side together scrolled 100 and apart scrolled 150 / 60, the text is hit across each slot to its right
      end, the text pointer runs to the cell's edge, the arrow over the numbers and the divider.
---

<intent-contract>

## Intent

**Traces:** R5

**Problem:** A side-by-side cell's text is laid out in one box and painted in another: `_SideCellLine` builds `ClipRect > DiffPinned(follows: true) > DiffSideOverflowBox > text`, and the overflow box (the slot's width) moves left with the scroll, so its own-size hit check drops every point in the slot's last scroll-offset-wide strip before it reaches the text.

**Approach:** One render object, `DiffSideTextViewport`, replaces `DiffPinned(follows: true) > DiffSideOverflowBox`: it keeps the slot's size, lays its child out as wide as the text, paints and hit-tests the child moved left by the side's scroll offset, and reports the overflow to `DiffSideWidths` as the overflow box did. The `ClipRect` around it stays (it clips, and many existing tests find the slot by it).

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

Also always: what the user sees, selects, copies or hovers does not change; every existing test stays green **unchanged** (C5: `[refactor]`); the child's paint transform equals the old one (the selection reads it through `getTransformTo`).

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Also never: a column layout of the side-by-side diff (Ralph's decision, 2026-12-05); touch the unified pin (`DiffPinned` without `follows`) or the outer `DiffPinned(controller: horizontal)` of the sides-together content (see Design Notes); change the selection rules in `diff_selection_scope.dart` or `_TextPointer`'s regions (see Design Notes); change any existing test; publish to claude.ai.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R5-a | Hit near the slot's right end | slot 100 wide, text 300, scrolled 60, point at slot x 95 | the text is hit at its local x 155 | No error expected |
| R5-b | Hit outside the slot | same, point 5 px left of or right of the slot | nothing inside is hit | No error expected |
| R5-c | Size and paint position | same | the viewport is the slot's size and place; the text's top left shows at slot x −60 | No error expected |
| R5-d | Overflow report | same, with `DiffSideWidths` | `overflow(left: true)` is 200 after `publish()`; a right-side viewport reports on the right | No error expected |
| R5-e | No controller | `controller: null` | the text sits at slot x 0, nothing moves | No error expected |

</intent-contract>

## Code Map

- `app/lib/src/features/graph/inspector_diff_hunk.dart` -- `_SideCellLine.build` (about line 1393): `Expanded > ClipRect > DiffPinned(controller: leftText ? pin.horizontal : (pin.rightHorizontal ?? pin.horizontal), follows: true) > DiffSideOverflowBox(widths: pin.widths, left: leftText) > _CellSelectionStyle > _LineText`. Imports `diff_pinned.dart` (still used by `_UnifiedPin` etc.) and `diff_side_overflow_box.dart`. `_TextPointer` (about line 1520): its doc comment names the old mismatch ("which the sideways scroll moves out of a side-by-side cell").
- `app/lib/src/features/graph/diff_side_overflow_box.dart` -- the overflow box: layout (`OverflowBoxFit.deferToChild`, `minWidth: 0, maxWidth: inf`, `Alignment.centerLeft`), the `widths.report` after layout, `attach` re-layout, `detach` drop. Its only user is `_SideCellLine`; the new file takes this logic over and this file goes.
- `app/lib/src/features/graph/diff_pinned.dart` -- `DiffPinned`: the offset `math.max(0, controller.hasClients ? controller.offset : controller.initialScrollOffset)` to reuse; `follows` is used only by `_SideCellLine` and goes with it.
- `app/lib/src/features/graph/diff_side_scrolls.dart` -- `DiffSideWidths` (doc names `DiffSideOverflowBox`); unchanged otherwise.
- `app/lib/src/features/graph/diff_selection_scope.dart` -- line 178 doc of `_textOffset` says "as `DiffPinned` moves it"; the rules stay.
- `app/lib/src/features/graph/inspector_diff_view.dart` -- `_DiffScrollContent` (about line 2208): together = `SingleChildScrollView > _DiffWidthBox(halve) > DiffPinned(horizontal) > content`; apart = `DiffSideScrolls`. Unchanged.
- `app/test/features/graph/inspector_diff_view_test.dart` -- many tests find a cell's slot as `find.ancestor(of: text, matching: find.byType(ClipRect)).first`; the 14.39 pointer witness is at about line 3647 (`_ZoomedDiff`, `ZsScrollArea.horizontalController` / `trailingHorizontalController`, `jumpTo`).

## Tasks & Acceptance

**Execution:**
- [x] `app/lib/src/features/graph/diff_side_text_viewport.dart` -- tracer: add `DiffSideTextViewport({required ScrollController? controller, required DiffSideWidths? widths, required bool left, Widget? child})` first as the old composition (`DiffPinned(follows: true) > DiffSideOverflowBox`) and use it in `_SideCellLine` inside the kept `ClipRect` -- so the witness can run red against the old behaviour.
- [x] `app/test/features/graph/diff_side_text_viewport_test.dart` -- the render-object witness for R5-a to R5-e (`ClipRect > DiffSideTextViewport` in a fixed slot, an opaque 300-wide child, `ScrollController(initialScrollOffset: 60)`, `tester.hitTestOnBinding`, the child's `BoxHitTestEntry.localPosition`); run it red against the tracer.
- [x] `app/test/features/graph/inspector_diff_view_test.dart` -- add (do not change existing tests) a witness: side by side, sides together and apart, a long line scrolled sideways by 100: a hit test every few px along the cell's `ClipRect` rect reaches the line's `RenderParagraph`; run it red against the tracer.
- [x] `app/lib/src/features/graph/diff_side_text_viewport.dart` -- make it a `SingleChildRenderObjectWidget` whose render object (a `RenderShiftedBox`) lays the child out with `BoxConstraints(minHeight: c.minHeight, maxHeight: c.maxHeight)`, sizes `constraints.constrain(child.size)` (no child: `constraints.smallest`), places it centred vertically at x 0, paints, hit-tests and `applyPaintTransform`s it at that offset minus the scroll; listens to the controller (repaint and semantics update), reports and drops the overflow as the overflow box did -- the viewport.
- [x] `app/lib/src/features/graph/diff_side_overflow_box.dart` -- delete; `diff_pinned.dart` -- drop `follows`; `diff_side_scrolls.dart`, `diff_selection_scope.dart`, `_TextPointer` -- reword the docs that name the old pieces or the mismatch -- orphans of this change.

**Acceptance Criteria:**
- R5: WHILE a side-by-side cell's text is scrolled sideways, WHEN a point anywhere inside the text slot is hit-tested, the cell's text shall be hit at the point moved by the side's offset, with the sides together and apart.
- R5: WHEN a point outside the slot is hit-tested, nothing inside the slot shall be hit.
- R5: the slot shall keep its size and position, and each side's scroll extent shall stay as it is (every existing diff test green unchanged).

## Implementation Notes

- The viewport passes the slot's `minHeight` on to the text, so the text always fills the slot's height and the vertical centring offset is 0 in practice. The `computeDryBaseline` override still matters: the default measures the text's baseline at the slot's width, where a text whose first line holds a large run can wrap and get another baseline than the laid-out, unbounded text.

## Auto Run Result

Status: built

**Summary:**
- A side-by-side cell's text slot is now one render object, `DiffSideTextViewport` (a `RenderShiftedBox`). It keeps the slot's size, lays the text out at its full width, and paints, hit-tests and maps (`applyPaintTransform`) the text moved left by the side's scroll offset. So a point anywhere in the slot reaches the text; before, the slot's last scroll-offset-wide strip did not.
- It reports the text's overflow to `DiffSideWidths` as the overflow box did, so each side's scroll extent is unchanged. The `ClipRect` around it stays and clips.
- `DiffSideOverflowBox` is gone and `DiffPinned` lost `follows`.
- What the user sees, selects, copies or hovers does not change. Every existing test stays green unchanged.
- Scope 3: no rule was simplified. The selection rules work on selectables' rects through `getTransformTo` and `boundingBoxes`, not on the hit test, and `_TextPointer` covers areas no text box reaches (Design Notes). Only comments that named the old pieces changed.
- Ralph's check on the outer pin with the sides together: not done. One controller cannot drive two scroll views, and one overlay would change the together scroll extent for rows that span both sides. Recorded as a question in `deferred:`.

**Files changed:**
- `app/lib/src/features/graph/diff_side_text_viewport.dart`: new, the viewport.
- `app/lib/src/features/graph/diff_side_overflow_box.dart`: deleted.
- `app/lib/src/features/graph/inspector_diff_hunk.dart`: `_SideCellLine` uses the viewport inside the kept `ClipRect`; `_TextPointer`'s doc reworded.
- `app/lib/src/features/graph/diff_pinned.dart`: `follows` removed.
- `app/lib/src/features/graph/diff_side_scrolls.dart`, `diff_selection_scope.dart`: docs name the viewport.
- `app/test/features/graph/diff_side_text_viewport_test.dart`: new, nine tests of the viewport.
- `app/test/features/graph/inspector_diff_view_test.dart`: one new witness (the hit test along both cells' slots, sides together and apart); an import added; no existing test changed.

**Review:** 19 findings: 11 low, 8 false; no high, no medium.
- Patched (low): tests for the controller swap, the semantics after a scroll and the dry layout and baseline; the viewport's doc says a `ClipRect` must wrap it; a test renamed; a test comment narrowed.
- Deferred: none from the review. The plan's `deferred:` holds the outer-pin question and the running-app check.
- Rejected, with reasons in the triage log: equal offsets in the inspector witness; the duplicated offset formula; no `debugFillProperties`; a child going null (carried from the old box, unreachable); several positions on one controller (false); scope 3 and the outer-pin check decided by reasoning (false); the paint-mechanism test (false); the running-app witness (deferred, false); no header test (false).

**Follow-up review recommended:** false. Patched: high 0, medium 0, low 6 entries.

**Verification:** see Verification Notes. The full gate was not run (gate rule).

**Residual risks:**
- Not checked in the running app (deferred).

## Plan Change Log

## Review Triage Log

### 2026-12-05 — Review pass
- verdicts: 19 findings — high 0, medium 0, low 11, false 8, maybe-false 0
- findings:
  - `low` `patch` (blind) The controller setter (listener moved on a live viewport) is never tested — real path: a sides together/apart toggle hands mounted cells new controllers (`restartHorizontal`). Added a swap test, seen red with the setter's `addListener` taken out.
  - `low` `reject` (blind) The inspector witness scrolls both sides by the same amount, so a right cell following the left scroll would pass — each side following its own scroll is pinned by the existing sides-apart tests (unchanged, green); the new witness is about hit coverage of the slot, and the unit test checks the local position.
  - `low` `patch` (blind) Semantics on scroll and the dry layout and baseline are untested — tests added for the semantics after a scroll and for the dry layout and baseline, each seen red with its line taken out.
  - `low` `reject` (blind) The scroll-offset formula is in `DiffPinned` and the viewport — two sites, one line each; a shared helper adds public surface for no defect.
  - `low` `patch` (blind) The viewport's doc does not say a `ClipRect` must wrap it — one doc line added.
  - `low` `patch` (blind) The witness comment "Every case runs" does not hold for its first expects — comment narrowed to the hit sampling.
  - `low` `patch` (blind) A test named for the slot's right end samples the left end and middle too — renamed.
  - `low` `reject` (blind) No `debugFillProperties` on the render object — debugging only; adds code with no user or developer harm named.
  - `low` `reject` (edge) A child that goes null while `widths` is set leaves a stale report — carried unchanged from the old overflow box; every caller passes a child, so it is not reachable today.
  - `low` `patch` (edge) Used without a `ClipRect`, the viewport paints the text outside its hit area — every caller has the `ClipRect`; same doc line as above.
  - `false` `reject` (edge) `controller.offset` asserts with several positions — each controller (`horizontal`, `rightHorizontal`) attaches to one scroll view only (`SingleChildScrollView` or one half of `DiffSideScrolls`); `ZsScrollArea`'s scroll bars do not attach positions. Same read as `DiffPinned` before.
  - `low` `patch` (verification-gap) A controller swap on a live viewport is not tested for repaint — same entry as the first row.
  - `false` `reject` (verification-gap, other) Scope 3 and Ralph's outer-pin check were not done and the change does not record the decision — recorded in Design Notes ("Selection rules stay", "The outer pin with sides together stays") and in `deferred:`.
  - `false` `reject` (intent) Scope 3 decided by reasoning instead of a trial removal — the ticket's condition is "a rule only for the mismatch"; the selection rules read selectables' rects through `getTransformTo` and `boundingBoxes`, which the hit test does not touch, so none is only for the mismatch; `_TextPointer` covers areas no text box reaches.
  - `false` `reject` (intent) The outer-pin check answered by a design argument, not a run — a trial needs a new extent model (two scroll views cannot share one controller), and the extent rule change it brings is a behaviour change the refactor forbids whether or not a test sees it; asked as a question for Ralph in `deferred:`.
  - `false` `reject` (intent) The `debugNeedsPaint` test asserts a mechanism, not kept behaviour — it pins that a scroll repaints the moved text, which the old `AnimatedBuilder` did by rebuilding; without it the text could freeze on screen.
  - `false` `reject` (intent) The running-app witness is open — deferred to the story loop or Ralph in `deferred:`, as in Story 14.39; this unattended run starts no app.
  - `false` `reject` (intent) The conflict header has no new test — the Story 14.39 witness and the selection tests run a header scrolled sideways, unchanged and green.
  - `false` `reject` (intent) R-B reading: rules should be tested against the suite by removal — same as the scope 3 row; the intent's "Where a rule is still needed, keep it" is met.

## Design Notes

- **`ClipRect` stays outside the viewport.** It does the clipping (with `pushClipRect` semantics unchanged), and 14 existing tests find the slot by `find.byType(ClipRect)`, which must stay unchanged.
- **Selection rules stay (scope 3).** `_pastLeftText`, `_leftShownEnd`, `_pastEnd` and `_shownAt` exist because Flutter's selection hands an edge to the first selectable whose *rect* holds it, read through `getTransformTo` and `boundingBoxes`, not through a hit test: a left text's rect still runs on under the right cell after this change. `_onSide` stores edges against the text offset, not the hit box. `_TextPointer` also covers the blank after the number, the padding and right of a short line's end, which no text box reaches. None is a rule only for the mismatch; only the comments that name the old pieces change.
- **The outer pin with sides together stays (Ralph's check).** `DiffSideScrolls` with one controller on both halves is not possible as is: two scroll views on one `ScrollController` give it two positions, and `offset`, the scroll bar and the pins read one. One overlay over the whole width with extent `viewport + max(left, right overflow)` would change the together extent: today `_DiffWidthBox` adds half the content's intrinsic overflow, so rows that span both sides (a conflict header, the gap and unchanged bands, the mode row) count at half their overflow; the cells' reports count a header's overflow in full and the bands and the mode row not at all. That is a change the refactor must not make; recorded in `deferred:` for Ralph.

## Verification

**Commands:**
- `flutter test test/features/graph/diff_side_text_viewport_test.dart` (in `app/`) -- expected: red against the tracer, green after.
- `flutter test test/features/graph` (in `app/`) -- expected: all pass, existing tests unchanged.
- `flutter test` (in `app/`) -- expected: all pass.
- `cargo make --allow-private test-dart-analyze` -- expected: no finding.
- `dart format --set-exit-if-changed lib test` (in `app/`) -- expected: no change.

**Manual checks (if no CLI):**
- The running-app hit test along a row (sides together and apart, scrolled) is deferred to the story loop or Ralph: this unattended run starts no app.

**Checks run (2026-12-05, final tree):**
- `flutter test test/features/graph/diff_side_text_viewport_test.dart` (in `app/`) -- red against the tracer (2 of 6), green after (6 of 6); with the review follow-up's three tests, 9 of 9 green.
- `flutter test test/features/graph/inspector_diff_view_test.dart --plain-name "a point anywhere in a cell's text slot"` -- red against the tracer, green after.
- `flutter test` (in `app/`) -- all pass (+3249, 32 skipped as before); this includes every test under `test/features/graph`, the existing ones unchanged (the only edit to `inspector_diff_view_test.dart` outside the new test is `HitTestResult` added to its `gestures` import).
- `cargo make --allow-private test-dart-analyze` -- 0 findings.
- `dart format --set-exit-if-changed lib test` (in `app/`) -- no change.
- After the review patches (coordinator): `flutter test test/features/graph` -- 1515 passed, 3 skipped (pre-existing); `dart format --set-exit-if-changed lib test` -- 0 changed; `cargo make --allow-private test-dart-analyze` -- 0 findings. No Rust, FFI, schema or other package change: no cargo checks, codegen or parity oracle. Full gate not run (gate rule).

**Witnesses** (each run red against the tracer, which was the old composition `DiffPinned(follows: true) > DiffSideOverflowBox` behind the new widget's name):
- `diff_side_text_viewport_test.dart` › `a point anywhere in the slot hits the text moved by the scroll` (R5-a) -- `Expected: Offset(110.0, 10.0) Actual: <null>`, reason `slot x 50.0`: the old overflow box (100 wide, moved left by 60) dropped every point past slot x 40.
- `diff_side_text_viewport_test.dart` › `a scroll moves the text and repaints it` -- `debugNeedsPaint` `Expected: true Actual: <false>` right after `jumpTo`: the old composition repainted only after a rebuild; the viewport marks itself for paint (and semantics) when the controller moves.
- `inspector_diff_view_test.dart` › `side by side, scrolled sideways, a point anywhere in a cell's text slot hits the cell's text, the sides together or apart` -- `failures` not empty: in both cells, sides together and apart, the text was not hit from 75.5 px into its slot to its right end (samples 75.5 … 171.5: the last 100 px, the scroll offset).
- Review follow-up, each run once red against the final viewport with one line taken out, then put back:
  - `diff_side_text_viewport_test.dart` › `a new controller moves the text from then on` -- without `value?.addListener(_scrolled)` in the `controller` setter: `debugNeedsPaint` `Expected: true Actual: <false>` after the new controller scrolls.
  - `diff_side_text_viewport_test.dart` › `a scroll moves the text's semantics` -- without `markNeedsSemanticsUpdate()` in `_scrolled`: `Expected: <20.0> Actual: <50.0>` (the text node's origin stays where it was before the scroll).
  - `diff_side_text_viewport_test.dart` › `its dry layout and dry baseline match its layout` -- without the `computeDryBaseline` override: `Expected: <22.5> Actual: <7.5>` (a rich text whose large run wraps off the first line at the slot's width).
- R5-b (outside the slot), R5-c (size and paint position), R5-d (overflow report and drop) and R5-e (no controller) pass against the tracer and after: they pin what the refactor keeps.
