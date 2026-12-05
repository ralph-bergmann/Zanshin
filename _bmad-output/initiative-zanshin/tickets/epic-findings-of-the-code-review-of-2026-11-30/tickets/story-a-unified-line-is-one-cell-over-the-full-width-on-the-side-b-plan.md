---
title: 'A unified line is one cell over the full width, on the side-by-side cell''s viewport'
type: refactor
ticket: '41'
created: '2026-12-05'
status: done
baseline_revision: 'fcfb0b503464e2bec708837db7a637126171fb39'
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
  - summary: 'Question for Ralph: side by side, the gap band stays in view and likely cuts off its Show pill or "Show all" in a narrow body (for example the Undo Timeline''s 400 px panel), where unified now scrolls to it. Should side-by-side bands move with the scroll too? Recommendation: yes, as its own story.'
    evidence: 'operation_changes_model_test.dart line 867 (Story 10.33): in the 400 px panel the unified whitespace gap row is wider than the body; clipped in view, its Show pill was unreachable (tap at Offset(1113, 472) hit nothing). _SideGapBand puts its text in a Flexible inside a band that stays in view.'
    resolved: >-
      2026-12-05 — handed on: Story 14.43 (Decided, Ralph: gap bands scroll in both layouts as in unified).
  - summary: >-
      Question for Ralph: should a control in a text slot that `Scrollable.ensureVisible` or VoiceOver's `showOnScreen`
      targets scroll the overlay sideways into view? A focus move (Tab) into a slot now scrolls it: `_TextSlot` jumps
      its controller just far enough that the focused control lies inside it. `Scrollable.ensureVisible` itself and
      `showOnScreen` still find no horizontal scroll, since unified and the sides apart both lie under scroll views laid
      over the lines. Recommendation: yes, as its own story (for example a slot that maps `showOnScreen` to its
      controller).
    evidence: |-
      `operation_changes_model_test.dart`, the Story 10.33 test: `tester.ensureVisible(gapShow)` scrolled the unified gap
      row's Show pill into the 400 px panel on the baseline and does not after this change (the tap landed at
      Offset(1113, 472)); the test now scrolls the horizontal controller itself. The focus case is pinned by
      `unified, focus on a gap row's Show past the body's edge scrolls it into its slot`.
    severity: low
    resolved: >-
      2026-12-05 — fixed (plan-14-41-closing-run, commit d2608d47): the text slot implements RenderAbstractViewport,
      so ensureVisible and showOnScreen scroll its side in unified and with the sides apart; the Story 10.33 test is
      back to tester.ensureVisible. VoiceOver reaching a node scrolled fully out sideways stays open in the closing
      run's plan (for Ralph).
  - summary: >-
      Check for Ralph after the loop: in the running app, unified, scrolled sideways, hit-test along a row (the text
      across the whole slot, the arrow over the numbers), and do a drag, a double click and a copy; in a narrow body,
      Tab to a gap row's Show and see it scroll into view.
    evidence: |-
      The ticket's running-app witness. This unattended run starts no app; the widget tests W1 to W7 cover the same
      paths in the test host.
    severity: low
    resolved: >-
      2026-12-05 — record: checked in part by the story loop in the running app: unified, scrolled sideways, the text
      is hit across the whole slot, the text pointer from the blank after the numbers, the arrow over the numbers; a
      double click selects the word under the pointer; a layout switch keeps the sideways offset. Not checked there:
      the copy (the clipboard needs full-screen control) and Tab to a gap row's Show (the scratch repo has no gap row);
      the widget tests W1 to W7 cover both.
  - summary: >-
      Watch for Ralph: every text slot (each line in both layouts) now holds a non-focusable `Focus` node for the
      reveal, though only unified gap rows hold focusable controls; not measured on a large diff.
    evidence: |-
      `_TextSlot` in `app/lib/src/features/graph/inspector_diff_hunk.dart`. Measure before optimising (epic constraint
      C4); if it shows, give only the gap rows' slots the hook.
    severity: low
    resolved: >-
      2026-12-05 — handed on: note on Story 14.14 (measure first).
---

<intent-contract>

## Intent

**Traces:** R5

**Problem:** The two diff layouts scroll sideways in two ways: unified puts the whole content in a horizontal `SingleChildScrollView` and holds each row's number group still with `DiffPinned`, side by side keeps the rows in view and scrolls each cell's text in its own `DiffSideTextViewport` under scroll views laid over the content (`DiffSideScrolls`). The selection code branches on it (`textScroll: unified ? null : horizontal`), and every defect so far had to be found and fixed once per layout.

**Approach:** A unified line row keeps its parts (grip, gutter, two number columns, blank) but its text sits in the same text slot as a side-by-side cell (`ClipRect > DiffSideTextViewport`), so the numbers stand still because only the text moves; `DiffPinned` leaves unified. Unified scrolls sideways under `DiffSideScrolls` with one scroll view over the full width, its extent from the slots' overflow reports (`DiffSideWidths`). The selection gets one text rule for both layouts; only the two-side rules of side by side (the copy keeps the side the selection started on, decision 14.a) keep a flag.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

Also always: what the user sees, selects, copies or hovers stays as it was, except the unified differences this story removes, each listed in Design Notes ("Differences removed"); a new difference found while implementing is recorded there too. Existing tests stay green; a test changes only where it found a unified-only widget that is gone or moved (for example `find.byType(Stack)` where the row's structure changed), and then only its finder, with the same assertion — list each such edit in Implementation Notes. The side-by-side layout (sides together and apart) stays exactly as Story 14.40 left it.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Also never: change the side-by-side sides-together structure (`SingleChildScrollView > _DiffWidthBox > DiffPinned(horizontal) > content`, the open question in Story 14.40's `deferred:`); a column layout or two unified panes (Ralph, 2026-12-05); change the copy-keeps-the-start-side rule or `_CellSelectionStyle` of side by side; drop the unified number group's opaque backing (it keeps the look); publish to claude.ai.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R5-a | Unified, scrolled sideways | a long line, offset 100 | the numbers and the grip stay; the text moves left by 100, clipped at the slot's left edge (the number group's right edge) and 10 px before the body's right edge | No error expected |
| R5-b | Unified extent | lines of several widths | `maxScrollExtent` is as before: at the end, the widest line's end meets its slot's right edge, 10 px before the body's | No error expected |
| R5-c | Unified right padding | a long line scrolled so its last shown character ends at the slot's edge | a drag from or to the 10 px padding, or a double click there, stops at the last character shown, as in a side-by-side cell | No error expected |
| R5-d | Unified gap and header rows | an unchanged gap and a conflict header, offset 100 | the gap row's text and buttons stay in view; the header's text moves in its slot, clipped at its 10 px padding | No error expected |
| R5-e | Layout switch | unified at offset 40 → side by side together or apart, and back | the new layout starts at offset 40 | No error expected |
| R5-f | Unified selection start off any line | a drag starting right of the middle on a row with no text lead (the mode row, the 4 px hunk spacer) | the copy holds every selected line (no side filter in unified) | No error expected |

</intent-contract>

## Code Map

- `app/lib/src/features/graph/inspector_diff_hunk.dart` -- `_UnifiedRowList.addLine` (about line 887; the conflict header branch at 892 is `_TextPointer > Container(fill, padding h10) > _LineText`); `_UnifiedRow` (957: `_TextPointer > Stack(passthrough)[Container(fill, padding left pinWidth right 10, child: text), Positioned(left 0, width pinWidth, top/bottom 0, DiffPinned(pin.horizontal, _UnifiedPin))]`); `_UnifiedPin` (1014: `DiffTextLead(inset: width) > Container(key 'inspector-line-pin', color alphaBlend(fill, _pinBase), padding right 8) > MouseRegion(basic) > _NoSelect > Row[grip, gutter, number, 8, number]`); `_UnifiedGapRow` (1061: same Stack shape, `DiffPinned` around the opaque, hatched group); `_SideCellLine` (1365: `Expanded > ClipRect > DiffSideTextViewport(controller, widths: pin.widths, left: leftText) > _CellSelectionStyle > _LineText`) -- the slot to share; `_SideCell` (1298: `DiffTextLead(inset, trailing: 8 + edge)`) -- the lead rule to copy. Class doc (38-44) and `_pinBase` doc name the pin.
- `app/lib/src/features/graph/inspector_diff_view.dart` -- `DiffPin` (1275; docs of `horizontal`, `widths`); `_DiffBody._apart` (1692) and `didUpdateWidget` (1702: `restartHorizontal` only on an `_apart` change); `_DiffBodyController.pin` (1776: `widths: apart ? widths : null`), `restartHorizontal` (1787: new controllers start at the right side's offset if attached, else the left's); `_DiffScrollContent` (2208: unified mode row in `DiffPinned` at viewport width; `textScroll: unified ? null : horizontal`; `right != null ? DiffSideScrolls : SingleChildScrollView > _DiffWidthBox(halve: !unified) > (unified ? content : DiffPinned(content))`); `_DiffWidthBox` (2287, `halve`); the class doc's **Scrolling** paragraph (52-58).
- `app/lib/src/features/graph/diff_side_scrolls.dart` -- `DiffSideScrolls(content, left, right, widths, viewport)`: a `Positioned` scroll view over each half with a `_SideExtent(half: viewport / 2)`; `_RenderDiffSideScrolls` publishes the widths in layout and hit-tests every child; `DiffSideWidths.overflow(left:)`.
- `app/lib/src/features/graph/diff_selection_scope.dart` -- `textScroll` (null = text moves with the content); `textScroll == null` guards `_onStartSide` (317) and `dispatchSelectionEventToChild` (284, `_pastLeftText`); `didUpdateWidget` (77) clears the selection when the text scrolls change; `_shownAt` (414) comment "Unified the lead is the pin…" and its `math.max` guard.
- `app/lib/src/features/graph/diff_text_lead.dart`, `diff_side_text_viewport.dart`, `diff_pinned.dart` -- docs name the unified pin / "side-by-side cell"; `DiffPinned` stays (the sides-together outer pin uses it).
- `app/test/features/graph/inspector_diff_view_test.dart` -- `_rowOf` (5538: unified row = `Stack` ancestor, side by side = `IntrinsicHeight`); unified-specific finders on `inspector-line-pin` at 513, 2878-2895, 3412, 3487, 3522, 3740; group `Story 10.52: the selection follows the pointer; both layouts scroll sideways` (3205) with `_ZoomedDiff`, `horizontalOf`, `drag`, `copy`; the 14.37 right-padding test (3537, side by side only); the 14.40 hit test (3810, side by side only); the extent test (4175, side by side only).
- `app/test/features/graph/diff_side_text_viewport_test.dart` -- the viewport's unit tests; unchanged.

## Tasks & Acceptance

**Execution:**
- [x] `app/test/features/graph/inspector_diff_view_test.dart` -- witnesses first, each run against the baseline code before the change: (W1) the test `side by side, a drag from or to a cell's right padding, or a double click there, stops at the last character shown (both cells)` also runs in unified (one cell, the line's `ClipRect` as the clip; name it for both layouts) -- red before (R5-c); (W2) new: unified and side by side, scrolled sideways by 100, an unchanged gap row's text and its Show all keep their place, and a conflict header's text is clipped at its padding (its `ClipRect` left = row left + 10 unified, + 8 side by side) -- red before for unified (R5-d); (W3) new: a layout switch keeps the sideways offset, unified ↔ side by side together and unified ↔ apart -- green before, then red with the new structure while `restartHorizontal` still runs only on an `_apart` change (R5-e); (W4) the 14.40 hit test `side by side, scrolled sideways, a point anywhere in a cell's text slot hits…` also runs in unified (record whether it was red before); (W5) new: unified, a long line scrolled sideways: the numbers stay, the text moves by the offset, and at `maxScrollExtent` its end meets its `ClipRect`'s right edge, 10 px before the body's (R5-a, R5-b; green before and after, it pins the extent); (W6) new: unified, a drag that starts on the mode row right of the middle and ends on a line copies the selected lines (R5-f; green before, red with the shared rule if the side filter ran in unified).
- [x] `app/lib/src/features/graph/diff_side_scrolls.dart` -- `right` becomes nullable: null puts one scroll view on `left` over the whole `viewport`, its extent `viewport + widths.overflow(left: true)`; `_SideExtent.half` becomes its width; docs say both uses -- the unified overlay.
- [x] `app/lib/src/features/graph/inspector_diff_hunk.dart` -- a private `_TextSlot` (`ClipRect > DiffSideTextViewport(controller: left ? pin.horizontal : (pin.rightHorizontal ?? pin.horizontal), widths: pin.widths, left: left)`) used by `_SideCellLine` and the unified rows; `_UnifiedRow`: `_TextPointer > DiffTextLead(inset: pinWidth, trailing: 10) > Stack[Container(fill, padding left pinWidth right 10, child: _TextSlot(left: true, child: text)), Positioned(... child: the number group)]`, no `DiffPinned`; `_UnifiedPin` becomes the number group without its `DiffTextLead` (key and opaque backing kept); `_UnifiedGapRow` loses its `DiffPinned`; the unified conflict header row gets `DiffTextLead(inset: 10, trailing: 10)` and its text in a `_TextSlot(left: true)`; the no-newline marker row keeps its marker in the slot (it moves with the text, as before); drop the `diff_pinned.dart` import; reword the docs that name the pin (no story references in rewritten lines).
- [x] `app/lib/src/features/graph/inspector_diff_view.dart` -- `_DiffBody` gets `_overlay` (unified, or the sides apart); `didUpdateWidget` restarts the horizontal scrolls when the layout or `_apart` changes; `pin(...)` hands `widths` while `_overlay`; `_DiffScrollContent`: the mode row is `mode` in both layouts, `textScroll: horizontal`, `sides: !unified`, `DiffSideScrolls(right: _apart ? rightHorizontal : null)` while `_overlay`, else the sides-together `SingleChildScrollView` unchanged; `_DiffWidthBox` loses `halve` and its unified branch; docs (`DiffPin`, `restartHorizontal`, the class doc's **Scrolling**) say what the code does now.
- [x] `app/lib/src/features/graph/diff_selection_scope.dart` -- `textScroll` required and non-null; a required `bool sides` (whether the texts stand on two sides) replaces `textScroll == null` in `_onStartSide` and `dispatchSelectionEventToChild`; `didUpdateWidget` also clears when `sides` changes; `_shownAt`'s comment says the `math.max` guards a slot narrower than its lead.
- [x] `app/lib/src/features/graph/diff_text_lead.dart`, `diff_side_text_viewport.dart`, `diff_side_scrolls.dart` (`DiffSideWidths`) -- docs: a line's text slot in both layouts; no unified pin.
- [x] `app/test/features/graph/inspector_diff_view_test.dart` -- move only the finders that broke (same assertions), list them in Implementation Notes.

**Acceptance Criteria:**
- R5: WHILE the diff is unified and scrolled sideways, the number group, grip and gutter shall stay in place and only each line's text shall move, inside its slot.
- R5: WHILE the diff is unified, its sideways scroll shall come from one scroll view laid over the full width (`DiffSideScrolls`), and no `DiffPinned` or `SingleChildScrollView` shall wrap its content.
- R5: WHEN the user switches between unified and side by side, the sideways offset shall carry over, the vertical offset shall stay, and a selection shall be cleared, as before.
- R5: the selection and pointer tests of Stories 14.36 to 14.40 that can run in one cell run in both layouts and pass; every other existing diff test passes with its assertions unchanged.

## Implementation Notes

- No existing test's finder broke: `_rowOf` still finds the unified row's `Stack`, and the `inspector-line-pin` key stays on the number group, whose right edge is the slot's left edge. No existing test changed apart from the two the witnesses widen (W1, W4).
- `_UnifiedPin` lost its `width` parameter (the `DiffTextLead` moved up to the row). The conflict header row became its own private widget, `_UnifiedHeaderRow`, because `addLine` passed the analyzer's 50-line limit.
- `DiffSelectionScope.sides` is `body.layout == DiffLayoutSetting.sideBySide`. The delegate's `textScroll` is `late` and non-null.
- `restartHorizontal` now runs when the layout or `_apart` changes. Its start rule (right offset if attached, else left) is unchanged; only its doc was rewritten.
- Gap rows: once the unified content was laid out at the viewport width, a gap or fold row wider than the body made its `Row` overflow (`RenderFlex overflowed by 186 / 202 / 1 px`). This happened in three existing tests: `unified at -w, change rows on both sides of a closed whitespace gap…` in `inspector_diff_view_test.dart`, and `Story 10.41: a file picked whole without part picks opens its whitespace gaps, without Hide` and `Story 10.40: a right-click no line answers (a gap row)…` in `graph_inspector_test.dart`. Each was red with the overflow. A first fix clipped the row's text (`UnconstrainedBox`, `hardEdge`). That cut off the Show pill in the Undo Timeline's 400 px panel (`operation_changes_model_test.dart` line 867). The coordinator then decided, within the plan's no-change-of-behaviour rule, that unified gap, unchanged and fold rows keep their old sideways behaviour: `_UnifiedGapRow` puts its text (with its buttons and pill) in the same `_TextSlot` as a line, so it moves with the scroll and reports its overflow to the extent. The number group (grip, gutter, arrows) stays. The viewport lays the text out at unbounded width, so the `Row` cannot overflow, and the three tests are green. Side by side keeps its `Flexible` unchanged.
- `operation_changes_model_test.dart` (Story 10.33 test, line 867) failed after the change. Its `tester.ensureVisible(gapShow)` used to scroll sideways because the gap row sat inside the horizontal `SingleChildScrollView`. Under `DiffSideScrolls` the scroll view lies over the content, not around it, so `Scrollable.ensureVisible` finds no horizontal `Scrollable` above the pill. The overlay is what the ticket asks for (scope 2, and its verify line: no `SingleChildScrollView` around unified content), and the sides-apart layout has had the same limit since `DiffSideScrolls` arrived. So the coordinator changed this one test: after `ensureVisible` (which still scrolls vertically) it scrolls the focused diff's horizontal controller to its end, with a one-line comment saying why; every assertion is unchanged. The lost sideways reveal is recorded under "Differences removed" and as a question for Ralph in `deferred:`.
- Plan deviation (coordinator): the I/O matrix row R5-d says a unified gap row's text and buttons stay in view. The code keeps them moving with the lines (Design Notes, "Unified gap rows keep moving with the lines"), because a row that stays in view loses its pill in a narrow body, which the contract's own **Always** rule (no change of what the user sees beyond a removed layout difference) does not allow. The intent contract is read-only in this run, so its row is unchanged; the header part of R5-d holds.

## Plan Change Log

## Review Triage Log

### 2026-12-05 — Review pass
- verdicts: 23 findings — high 0, medium 3, low 13, false 7, maybe-false 0
- findings:
  - `false` `reject` (intent) Scope 1: unified rows are not literally `_SideCell`, and the pin naming survives. The diff implements the plan's reading (Design Notes, "Stack, not Row"): same parts in the same order, the same text slot, viewport, lead rule and overlay; the geometry stays to the pixel. The private pin names are renamed by the patch on the blind hunter's naming row below.
  - `false` `reject` (intent) Scope 3: unified gap rows move with the scroll while side-by-side bands stay, and W2 pins that. This is the recorded coordinator decision: a band that stays in view loses its pill in a narrow body (Implementation Notes, plan deviation on R5-d). The side-by-side half is a question for Ralph in `deferred:`.
  - `false` `reject` (intent) Scope 4: `sides` is a layout test by another name. It gates only the two-side rules (decision 14.a's copy keeps the start side; a left text running under the right cell). The text rule (offsets, lead clamp, pointer) is one rule. With the side rules on in unified, W6 went red (`[1, 2, 3]` expected, `[]` actual).
  - `low` `reject` (intent) The extent of header and gap rows is argued, not measured (W2 checks only `> 100`). They sit in the same slot as a line, whose extent W5 measures; adding per-row extent tests guards nothing seen to break.
  - `medium` `patch` (intent) A control in a unified slot is no longer revealed by `ensureVisible` or focus. Grouped with the blind and edge rows on focus: `_TextSlot` now reveals a focused control. See those rows.
  - `low` `reject` (intent) The Undo Timeline test now jumps sideways instead of relying on `ensureVisible`, which hides the change. The change is recorded (Design Notes, `deferred:`), and Tab focus is now revealed (patch). `tester.ensureVisible` cannot reach the overlay by design (scope 2).
  - `low` `patch` (intent) The held-drag sideways-scroll test runs side by side only, though unified now uses the same stored-edge path. The test is extended to unified.
  - `low` `defer` (intent) The running-app check (scope witness 3) was not done; this unattended run starts no app. Deferred to Ralph.
  - `low` `reject` (intent) No test asserts the verify line's structure (no `DiffPinned` / `SingleChildScrollView` around unified content). W1, W4 and W5 find the unified `ClipRect` and the slot geometry, which only the new structure has; a widget-type assertion would pin the implementation, not behaviour.
  - `low` `patch` (verification-gap) The unified conflict header's `DiffTextLead(10, 10)` has no selection test. Added `(unified, '#')` to the blank-before-text test (and W1 where it fits).
  - `low` `patch` (verification-gap) The test name "a drag that ends on the pinned numbers…" and a comment ("under the pin or the clip") describe the removed pin. Reworded; assertions unchanged.
  - `medium` `patch` (edge) Tab or VoiceOver to a clipped gap-row button in unified does not reveal it. Real: `InspectorFlatButton` is a focusable `ZsControlCore`, and Flutter's traversal reveals through `Scrollable.ensureVisible`, which finds no horizontal `Scrollable` under the overlay. Patch: `_TextSlot` jumps its controller to a focused descendant. VoiceOver's `showOnScreen` stays in the narrowed `deferred:` question.
  - `false` `reject` (edge) The plan's R5-d disagrees with the code on unified gap rows. This is recorded as a deliberate deviation in Implementation Notes; it is no defect in the code.
  - `medium` `patch` (blind) Same as the edge row on focus: grouped, same patch.
  - `low` `reject` (blind) The Undo Timeline jump to `maxScrollExtent` breaks if a longer line joins the fixture. The fixture is fixed, and a miss fails at the next `find.text` assertion; it is unlikely to be met.
  - `false` `reject` (blind) W3 does not pin which offset wins from apart to unified. `restartHorizontal` takes the right side's offset when it has clients, unchanged from the baseline, where apart → unified also restarted (an `_apart` change).
  - `low` `patch` (blind) The slot's left clip edge is not asserted. W5 now expects the line's `ClipRect` left at the number group's right edge.
  - `low` `reject` (blind) The no-newline marker row and the fold row's pill have no witness of their own. The marker moves with its text as on the baseline (no change). The fold pill is the control the focus witness and the Undo Timeline test reach.
  - `false` `reject` (blind) The `cell` flag still differs (`maxLines: 1` side by side, unbounded unified), so a hard break (`\f`, U+2028) shows two lines only unified. This predates the change (the unified text was never `cell`), and changing it would change unified's row heights, which this refactor must not do.
  - `low` `patch` (blind) Comments in `diff_side_scrolls.dart` and `diff_side_text_viewport.dart` still say "half" or "cell". Reworded.
  - `low` `patch` (blind) The private names say "pin" where the docs say "number group". Renamed `_UnifiedPin`, `_pinBase`, `pinWidth`, `gapPin`; the key `inspector-line-pin` and the public `DiffPin` stay (Design Notes).
  - `false` `reject` (blind) `pin(apart: true, overlay: false)` and `rightTextScroll` with `sides: false` are accepted. Each has one private caller, which derives both from `_apart` / `_overlay` / the layout; no caller can pass the bad combination.
  - `low` `patch` (blind) The `DiffSideScrolls` constructor doc is hard to read. Reworded.

## Design Notes

- **Stack, not Row, for the unified row.** The row keeps its `Stack`: the number group sits over the `Container`'s left padding, the text slot fills the rest. Nothing overlaps any more (the slot clips), so this is a layout, not a pin; it needs no `IntrinsicHeight`, keeps the geometry to the pixel, and `_rowOf` keeps finding the row. The key `inspector-line-pin` stays on the number group: it is a test id, and renaming it touches eight test sites for no behaviour.
- **The opaque backing stays.** Without text beneath, it is no longer needed to hide anything, but removing it changes the look where the well is not the solid window fill; the opacity test stays as is.
- **One text rule, one side rule.** In both layouts the content now stays in view and each text moves inside it, so `textScroll` is always the horizontal controller: the stored edges, `_shownAt`'s clamp to the shown span (the `DiffTextLead` now wraps the whole unified row, inset the number group, trailing the 10 px padding, like a cell) and the pointer are one rule. The side rules (`_onStartSide`: the copy keeps the start side, decision 14.a; `_pastLeftText`: a left text running on under the right cell) exist only with two sides; with them on in unified, a selection started right of the middle on a row without a lead (the mode row, the 4 px hunk spacer) would copy nothing. So they keep a flag, `sides`, named for the rule, not the layout.
- **Extent.** A unified line's slot is `viewport − pinWidth − 10` wide, so `viewport + overflow` = `pinWidth + text + 10`, the row's old intrinsic width; the header (`10 + text + 10`) likewise, and a gap row's text slot (`gapPin + text + 10`) too.
- **Restart on a layout switch.** Unified and side by side together now sit in different scroll views, so the switch needs `restartHorizontal` as the together toggle does; it carries the old offset (`right` is unattached in both, so the left one's).
- **Differences removed** (unified now does what side by side does): a scrolled conflict header's text is clipped at its 10 px left padding (before, it ran to the body's left edge); a line's text is clipped 10 px before the body's right edge (before, it ran to the edge; only at the scroll's end did the 10 px padding show), and a drag or double click in that padding stops at the last character shown; `Scrollable.ensureVisible` and VoiceOver's `showOnScreen` no longer scroll a unified diff sideways to a control past the body's edge, as with the sides apart (deferred question); a focus move (Tab) to a control in a unified slot still does, through the slot's own focus hook.
- **Unified gap rows keep moving with the lines.** Their text, buttons and pill sit in a text slot like a line's, so they scroll and widen the extent as before; only the number group stays. A gap row that stayed in view would be cut off in a body narrower than it and lose its pill: the Undo Timeline's 400 px panel showed it (coordinator's decision, 2026-12-05). Side by side's gap band stays in view (deferred question).

## Verification

**Commands:**
- `flutter test test/features/graph/inspector_diff_view_test.dart` (in `app/`) -- expected: each witness red before its change as named, all green after.
- `flutter test test/features/graph` (in `app/`) -- expected: all pass.
- `flutter test` (in `app/`) -- expected: all pass.
- `cargo make --allow-private test-dart-analyze` -- expected: no finding.
- `dart format --set-exit-if-changed lib test` (in `app/`) -- expected: no change.

**Witnesses** (`app/test/features/graph/inspector_diff_view_test.dart`, each run against the baseline code first):
- W1 `a drag from or to a line's right padding, or a double click there, stops at the last character shown (unified, a line and a conflict header, and both side-by-side cells)`. Red before: `Bad state: No element` (unified has no `ClipRect` around the line). Unified uses `letters * 3` so that its first word still runs past the wider slot. The unified header case (review) is red with `_UnifiedHeaderRow`'s `DiffTextLead` taken out: `Expected: '456789a' Actual: '456789ab'` (from the padding, kind "#").
- W2 `scrolled sideways by 100, a gap row's text and Show all move with the lines unified and keep their place side by side, and a conflict header's text moves inside its padding (both layouts)` (group Story 10.43). The gap part now restates the baseline (unified moves by 100, side by side stays), so it is green before and after and only pins it. The unified header part was red before: `Bad state: No element` (no `DiffTextLead` or `ClipRect` around the header). An earlier version asserted that unified gap rows stay; the coordinator's decision reversed that.
- W3 `a switch between unified and side by side, the sides together or apart, keeps the sideways offset`. Green before. Red with the new structure while `restartHorizontal` ran only on an `_apart` change: `Expected: [40.0, null] Actual: [0.0, null]`.
- W4 `scrolled sideways, a point anywhere in a line's text slot hits its text: unified, and side by side in each cell, the sides together or apart`. Red before: `Bad state: No element` (no unified `ClipRect`).
- W5 `unified: a long line's text moves by the scroll, the numbers stay; at the end the widest line's end meets its clip, 10 px before the row's end`. The extent assertions (text moves by 40, numbers stay, the end at the row's right − 10) were green before. Its `ClipRect` assertions were red before: `Bad state: No element`. Since the review it also asserts that the clip starts where the row's `inspector-line-pin` group ends.
- W6 `unified, a drag that starts on the mode row right of the middle and ends on a line copies the lines selected`. Green before. Red with `sides: true` in unified: `Expected: [1, 2, 3] Actual: []`.
- W7 `unified, focus on a gap row's Show past the body's edge scrolls it into its slot` (review). Focus comes through `requestFocus` on the button's own focus node: the test host binds no Tab traversal shortcuts, so a Tab moved no focus. Red without the `_TextSlot` focus hook: `Expected: true Actual: <false>` at `Show lies inside its slot`.
- `scrolled sideways, a drag from the blank before a line's text starts at the first character shown (both layouts)` gained a unified conflict header case (review). Red with `_UnifiedHeaderRow`'s `DiffTextLead` taken out: `Expected: 'efghijk' Actual: 'defghijk'`.
- `a sideways scroll during a held drag: a line or cell the drag reaches later is selected from its start (both layouts)` (was side by side only) now also runs unified, with a fixed 60 px scroll; green in both layouts. No change of behaviour was made for it, so it only pins unified.
- Gap rows in a slot: three existing tests were red with a `RenderFlex overflowed` error while unified gap rows were laid out at the viewport width with no slot. They are green with the text in `_TextSlot` (Implementation Notes).

**Checks run:**
- `flutter test test/features/graph`: all 1519 passed (before the gap-slot change).
- `flutter test` (in `app/`), after the gap-slot change: 3254 passed, 32 skipped, 2 failed.
  - `test/features/undo_timeline/operation_changes_model_test.dart`, `Story 10.33: the focused file has the diff options menu…`, line 867: `Found 0 widgets with text "1 line with only whitespace changes"`. It passes on the baseline. The tap on `inspector-gap-show` lands at `Offset(1113.0, 472.0)`, past the panel: `tester.ensureVisible` no longer scrolls sideways. Resolved by the coordinator's test edit (Implementation Notes); green in the coordinator's run below.
  - `a jj config write keeps Show and the focus on a shown hidden file` (same file) failed once under the full-suite load. It passed alone twice, within its file, and in the earlier full run. I count it as flaky, not caused by this change.
- Coordinator, after the Story 10.33 test edit (Implementation Notes): `flutter test test/features/undo_timeline/operation_changes_model_test.dart` -- 43 passed (the hidden-file test included); `flutter test` (in `app/`) -- 3256 passed, 32 skipped (as before), 0 failed; `cargo make --allow-private test-dart-analyze` -- 0 findings; `dart format --set-exit-if-changed lib test` -- 0 changed. The hidden-file test did not fail again.
- W2 against the baseline: red at the unified header's `DiffTextLead` finder (`Bad state: No element`, line 1078). Its gap part passed.
- `cargo make --allow-private test-dart-analyze`: 0 findings.
- `dart format --set-exit-if-changed lib test` (in `app/`): no change.
- After the review fixes (focus hook, header cases, held drag in both layouts, W5's clip start, renames, comments): `flutter test test/features/graph/inspector_diff_view_test.dart` -- 164 passed; `cargo make --allow-private test-dart-analyze` -- 0 findings; `dart format --set-exit-if-changed lib test` -- 0 changed. The whole suite was not run again.
- Coordinator, final tree after the review patches: `flutter test` (in `app/`) -- 3257 passed, 32 skipped (as before), 0 failed; `cargo make --allow-private test-dart-analyze` -- 0 findings; `dart format --set-exit-if-changed lib test` -- 0 changed. No Rust, FFI, schema or other package changed: no cargo checks, codegen or parity oracle. Full gate not run (gate rule).

**Manual checks (if no CLI):**
- In the running app (deferred to Ralph if no app can be started): unified, scrolled sideways, the hit test along a row finds the text across the whole slot and the arrow over the numbers; a drag, a double click and a copy behave as before.

## Auto Run Result

Status: built

**Summary:**
- A unified line row keeps its parts (grip, gutter, two number columns, blank), but its text now sits in the same text slot as a side-by-side cell (`_TextSlot`: `ClipRect > DiffSideTextViewport`). The numbers stand still because only the text moves; `DiffPinned` left unified.
- Unified scrolls sideways under `DiffSideScrolls` with one scroll view over the full width, its extent from the slots' overflow reports (`DiffSideWidths`). The extent is unchanged: a slot is `viewport − numbers − 10` wide.
- The unified conflict header and the gap, unchanged and fold rows put their text in a slot too. Gap rows keep moving with the lines (coordinator's decision: a band that stays in view loses its pill in a narrow body). This deviates from the matrix row R5-d, which says they stay; recorded in Implementation Notes.
- The selection has one text rule for both layouts (`textScroll` always the horizontal controller; a `DiffTextLead` around the whole unified row). Only the two-side rules keep a flag, `sides`.
- A layout switch restarts the horizontal scrolls, so the sideways offset carries over.
- A focus move into a slot scrolls it to the focused control (Tab to a clipped gap-row button). `Scrollable.ensureVisible` itself and VoiceOver's `showOnScreen` do not reach the overlay (deferred question).
- Differences removed (unified now does what side by side does): a scrolled header's text clips at its 10 px padding; a line's text clips 10 px before the body's right edge, and a drag or double click there stops at the last character shown.

**Files changed:**
- `app/lib/src/features/graph/inspector_diff_hunk.dart`: `_TextSlot` with its focus reveal; unified line, header and gap rows on it; pin names renamed to "numbers".
- `app/lib/src/features/graph/inspector_diff_view.dart`: `_overlay`, the restart on a layout switch, `widths` for unified, `DiffSideScrolls` for unified, `_DiffWidthBox` without `halve`, docs.
- `app/lib/src/features/graph/diff_side_scrolls.dart`: `right` nullable (one scroll view over the whole width), docs.
- `app/lib/src/features/graph/diff_selection_scope.dart`: `textScroll` required, `sides` flag, clears on a `sides` change.
- `app/lib/src/features/graph/diff_text_lead.dart`, `diff_side_text_viewport.dart`: docs.
- `app/test/features/graph/inspector_diff_view_test.dart`: witnesses W1 to W7, existing tests widened to unified (right padding, hit test, header cases, held drag), two wording fixes.
- `app/test/features/undo_timeline/operation_changes_model_test.dart`: the Story 10.33 test scrolls sideways itself instead of relying on `ensureVisible`.

**Review:** 23 findings: 3 medium, 13 low, 7 false.
- Patched: the focus reveal (one medium entry: three rows); the header selection cases; the held-drag test in unified; W5's clip start; the stale test wording; the private pin renames; the comments and the constructor doc in `diff_side_scrolls.dart` / `diff_side_text_viewport.dart`.
- Deferred: the running-app check.
- Rejected, with reasons in the triage log: scope 1 not literally `_SideCell`; gap rows differing by layout (recorded decision); `sides` as a layout flag; the header and gap extent not measured; the Undo Timeline jump hiding the change and its fragility; no structural assertion of the verify line; no witness for the no-newline row; W3's offset rule (false, unchanged from the baseline); the `cell` flag (false, predates the change); the unchecked parameter combinations (false, one private caller each); the R5-d plan disagreement (false, recorded deviation).

**Follow-up review recommended:** false. Patched: high 0, medium 1 entry, low 6 entries.

**Verification:** see Verification. The final tree passes `flutter test` in `app/` (3257 passed, 32 skipped), the analyze step (0 findings) and the format check. The full gate was not run (gate rule).

**Residual risks:**
- Not checked in the running app (deferred).
- `Scrollable.ensureVisible` and VoiceOver's `showOnScreen` do not scroll a unified slot sideways (deferred question).
- Every slot holds a `Focus` node; not measured on a large diff (deferred watch).
- Matrix row R5-d disagrees with the code on gap rows (recorded deviation).
