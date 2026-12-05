---
title: 'Each side of a side-by-side diff can scroll on its own'
type: feature
ticket: '35'
created: '2026-12-05'
status: built
baseline_revision: 'a16953a74f604ecf17f66e7693c39efe62772664'
route: full
route_source: auto
risk: medium
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: true
context:
  - _bmad-output/project-context.md
  - _bmad-output/implementation-artifacts/design/scroll-sync-study.jsx
warnings: [oversized]
deferred:
  - summary: >-
      Running-app check for Ralph: in side by side with "Scroll sides together" off, scroll each side with the
      wheel, Shift + wheel, the trackpad and its half of the bottom bar; toggle the setting in the diff options menu
      and in Settings › General › Diffs; check the split bar and that turning it on moves the old side to the new side.
    evidence: |-
      The story is [UI]. This unattended run starts no app, so the witnesses are widget tests that send real wheel,
      trackpad and mouse events through the diff view and read the texts' positions.
    severity: low
---

<intent-contract>

## Intent

**Traces:** R5

**Problem:** Side by side, one horizontal scroll moves both sides: with a long line on the new side, the old side's text scrolls out of view with it. Ralph wants IntelliJ's "Synchronize Scrolling" as a remembered toggle, "Scroll sides together" (on by default), in the diff options menu under a heading "Side by side" (Scroll Sync Study, option A) and in Settings › General › Diffs under Layout.

**Approach:** A new `GeneralSettings.diffScrollTogether` (default true) flows to `InspectorDiffView` like `diffLayout`. On (together), the side-by-side body stays exactly as it is. Off (apart), the lines are not inside a horizontal scroll view any more: a horizontal scroll over each half moves only that side's cell texts, each side scrolls as far as its own widest text, the bottom bar splits in two, and the selection maps each side's text with its own offset. Turning together on moves the old side to the new side's offset.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

Also always: user-facing strings through `app_en.arb` (then `flutter gen-l10n` in `app/`, commit the generated files); freezed/json files regenerated with `dart run build_runner build` in `packages/zanshin_settings`; comments name no story; controls take an `identifier`.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Also never: change the together mode's widget tree or behaviour, the unified layout, vertical scrolling (shared in both modes), or how a selection starts, ends and copies (Stories 14.34, 14.36, 14.37); add line wrapping or a header button for the toggle (option B); change the options button's `active` glyph rule; publish to claude.ai.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R5 | Together (default) | fresh settings, side by side, long new line; horizontal wheel or trackpad pan over the right half | both sides' texts move by the same offset; numbers stay | none |
| R5 | Apart, scroll one side | `diffScrollTogether: false`; wheel / Shift+wheel / trackpad pan / bar drag over one half | that half's texts move, the other half's texts do not; numbers of both stay | none |
| R5 | Apart, extents | old side widest overflow 40, new side 300 | the old side stops at 40, the new at 300; a side with no overflow does not scroll | none |
| R5 | Apart, selection | sides at different offsets; drag, double or triple click in either cell | copies the same characters as together mode would at that side's offset (shown text only, start side only) | none |
| R5 | Together back on | apart, old at 0, new at 120 | old side jumps to 120, then both move together | none |
| R5 | Together off | together at offset 80 | both sides stay at 80 (each clamped to its own extent) | none |
| R5 | Menu | options menu open, side by side / unified | "Side by side" heading + checkable "Scroll sides together" (checked while on) / neither | none |
| R5 | Remembered | toggled off in the menu; another change, the operation view, an app restart | still apart; Settings switch reads and writes the same field | a failed settings write is swallowed, as for `diffLayout` |

</intent-contract>

## Code Map

- `packages/zanshin_settings/lib/src/model/general_settings.dart` -- add `@Default(true) bool diffScrollTogether` after `diffLayout`; regenerate `.freezed.dart` / `.g.dart`. Tests listing the full JSON (`test/model/app_settings_test.dart`, `test/settings_store_test.dart`) gain the key; add a default/round-trip test like `diffWordMarks`'s.
- `app/lib/src/features/graph/inspector_diff_view.dart` -- `InspectorDiffView` gets `scrollTogether` (default true) and `onScrollTogetherChanged` (null: no menu row); `diffOptionsEntries` gains `layout`, `scrollTogether`, `onScrollTogetherChanged` and, side by side with a callback, adds separator + `ZsMenuHeader(strings.diffSideBySideHead)` + `ZsMenuItem(label: strings.diffScrollTogether, checked: scrollTogether, identifier: 'diff-options-scroll-together')` before the final separator and note. `_DiffBody` gets `scrollTogether`. `_DiffBodyController` (line ~1672): `horizontal` becomes replaceable, add `rightHorizontal` and `widths` (`DiffSideWidths`). `_DiffScrollContent` (line ~2103): the apart branch. `DiffPin` (line ~1240): add `rightHorizontal` and `widths`.
- `app/lib/src/features/graph/diff_side_scrolls.dart` (new) -- the apart machinery: `DiffSideWidths`, `DiffSideOverflowBox`, `DiffSideScrolls` (see Design Notes).
- `app/lib/src/features/graph/inspector_diff_hunk.dart` -- `_SideCellLine` (line ~1351): the text follows `pin.rightHorizontal ?? pin.horizontal` on the right side (a conflict header counts as left), and `OverflowBox` becomes `DiffSideOverflowBox(widths: pin.widths, left: …)` with the same layout. `_CellSelectionStyle` (line ~1400) registers right texts through the scope's right registrar.
- `app/lib/src/features/graph/diff_selection_scope.dart` -- `rightTextScroll` (null: `textScroll`); per-side offsets; side-tagged selectables; auto-scroll skips the other side's horizontal controller while the start side is known.
- `app/lib/src/features/graph/diff_selection_content.dart` -- unchanged unless `diffSelectionOf`'s record shape needs it.
- `packages/zanshin_ui/lib/src/controls/zs_scroll_area.dart` -- optional `trailingHorizontalController`: with it the bottom bar splits at the middle, left half on `horizontalController`, right half on the new one; Tab stop and hover consider both; ←/→ stay on `horizontalController`. Hover and drag widen both halves (one horizontal bar in two parts).
- `app/lib/src/features/graph/graph_inspector.dart` -- model field `_scrollTogether` read in the constructor and `_settingsChanged` (like `_wordMarks`, line ~1345), getter, `setScrollTogether(bool)` like `setLayout` (line ~632); pass both at the `InspectorDiffView` (line ~5925).
- `app/lib/src/features/undo_timeline/operation_changes_model.dart` -- the same model fields; the description view (line ~1222) passes `scrollTogether` only, the focused diff (line ~1247) both.
- `app/lib/src/features/settings/settings_general_tab.dart` -- `_DiffsGroup`: a `SettingsRow` with a `ZsSwitch` (`identifier: 'settings-diff-scroll-together'`) right after `_DiffLayoutRow`, as the Changed words row is built.
- `app/lib/l10n/app_en.arb` -- `diffSideBySideHead` "Side by side", `diffScrollTogether` "Scroll sides together", `settingsDiffScrollTogether` "Scroll sides together", `settingsDiffScrollTogetherHint` "Side by side: one horizontal scroll moves both sides.", `settingsDiffScrollTogetherSwitch` (VoiceOver name), each with an `@` description.
- `_bmad-output/implementation-artifacts/design_system/components/content/DiffView.{prompt.md,d.ts}`, `.../controls/ScrollArea.{prompt.md,d.ts}` -- document the menu row and the split bar (repo files only).
- Tests: `app/test/features/graph/inspector_diff_view_test.dart` (helpers `horizontalOf`, the wheel / trackpad tests near line 3851, glyph helpers near 3300), `app/test/features/graph/graph_inspector_test.dart` (layout write near 2985), `app/test/features/settings/settings_window_test.dart` (Changed words switch near 63), `app/test/features/undo_timeline/operation_changes_model_test.dart`, `packages/zanshin_ui/test/` (the ScrollArea's tests).

## Tasks & Acceptance

**Execution:**
- [x] `packages/zanshin_settings/...` -- the field, regenerated files, JSON tests -- the remembered setting.
- [x] `app/test/features/graph/inspector_diff_view_test.dart` -- write the witnesses first and run them red: (a) apart, a horizontal wheel and a trackpad pan over the right half move the right text and not the left text, and over the left half the reverse; together, both move; numbers' x unchanged in both; (b) apart, each side's maximum offset leaves its own widest line's end at its clip edge and no further; (c) apart → together moves the left text to the right text's offset, then a scroll moves both; together → apart keeps both where they were; (d) the menu rows (side by side: heading + checked item, tap calls back `false`; unified: neither); (e) apart with the sides at different offsets, a drag in the right cell and one in the left cell copy only that side's shown characters, as Story 14.37's tests check.
- [x] `app/lib/src/features/graph/diff_side_scrolls.dart`, `inspector_diff_view.dart`, `inspector_diff_hunk.dart`, `diff_selection_scope.dart` -- the apart mode and the menu rows -- until (a)–(e) pass and every existing test in the file still passes.
- [x] `packages/zanshin_ui/lib/src/controls/zs_scroll_area.dart` + its test -- the split bar; witness: dragging the right half's thumb moves only `trailingHorizontalController`, the left half's only `horizontalController`; without the new controller the bar is as before.
- [x] `graph_inspector.dart`, `operation_changes_model.dart`, `settings_general_tab.dart`, `app_en.arb` (+ `flutter gen-l10n`) -- wiring. Witnesses: in the inspector, tapping "Scroll sides together" writes `diffScrollTogether: false` and the diff of another change is still apart; the Settings switch is on by default, writes the field, and follows a write from elsewhere; the operation view follows the field.
- [x] Design-system repo docs -- DiffView and ScrollArea entries.

**Acceptance Criteria:**
- WHEN the app setting is fresh and the user scrolls the new side horizontally, the old side shall move by the same amount.
- WHILE "Scroll sides together" is off, WHEN the user scrolls one side horizontally (wheel, Shift+wheel, trackpad or that half's bar), only that side's texts shall move, each side shall scroll as far as its own widest line, and every line number shall stay in place.
- WHILE the options menu is open in side by side, the menu shall show the heading "Side by side" and the item "Scroll sides together", checked while on; WHILE the layout is unified, it shall show neither.
- WHEN the user turns "Scroll sides together" on with the sides apart, the old side shall move to the new side's offset and both shall move together from then on.
- WHEN "Scroll sides together" was turned off and the app restarts or another change, project or the operation view shows a side-by-side diff, the sides shall scroll apart; Settings › General › Diffs shall show a switch "Scroll sides together" under Layout that reads and writes the same setting.

## Implementation Notes

- Built as the Design Notes describe. New files: `app/lib/src/features/graph/diff_side_scrolls.dart` (`DiffSideScrolls`, `DiffSideWidths`) and `diff_side_overflow_box.dart` (`DiffSideOverflowBox`, the reporting `OverflowBox`; it replaces `OverflowBox` in every side-by-side cell, and with null `widths` it reports nothing).
- `DiffPinned` reads `controller.initialScrollOffset` while the controller has no client yet. Without it the first frame after a mode switch drew the texts at 0 (the restarted controllers attach after the texts build, and attaching notifies nothing), so witness (c) failed at "both stay".
- `ZsScrollArea.trailingHorizontalController`: the bottom bar splits into two halves (`_HorizontalBar`), each with its own drag; ← / → move both horizontal controllers.
- Settings: `_DiffScrollTogetherRow` right under Layout (a private widget, to keep `_DiffsGroup.build` under 50 lines). The operation view's description block follows the setting; its focused diff also writes it.
- Design-system repo docs: the `.d.ts` and `.prompt.md` of DiffView (menu row) and ScrollArea (`split`) are updated; the `.jsx` mock-ups are not.

## Plan Change Log

## Review Triage Log

### 2026-12-05 — Review pass
- verdicts: 36 findings — high 0, medium 9, low 20, false 6, maybe-false 1
- findings:
  - `[medium]` `[patch]` (intent-alignment) No test walks the ticket's witness through the real control: the inspector test calls the menu item's `onSelected` and checks only `trailingHorizontalController != null`; the scroll witness sets `scrollTogether` as a parameter. — Fix: an inspector widget test from a fresh settings store taps `diff-options-scroll-together` and scrolls, reading both sides' offsets (R1, R2, R4).
  - `[low]` `[patch]` (intent-alignment) R1 "fresh app setting" is shown at model level and by the checked menu item, never by a scroll from a fresh store. — Same root cause and fix as the row above.
  - `[false]` `[reject]` (intent-alignment) The split bar's drag is tested only in isolation, not inside the diff view. — `zs_scroll_area_test.dart` drags each half of the split bar against two real scroll views; the diff view hands its right controller to that same `trailingHorizontalController` parameter, which the inspector test reads. No wiring is left untested.
  - `[medium]` `[patch]` (intent-alignment) The keyboard (←/→) does not scroll the new side when the sides are apart. — Same root cause as the blind-hunter keyboard row; fix there.
  - `[low]` `[patch]` (intent-alignment) R4 is driven by re-pumping `_ZoomedDiff`, not through the menu. — Same root cause and fix as the first row.
  - `[false]` `[reject]` (intent-alignment) R5 "another project" has no test. — The setting is the app-wide `GeneralSettings.diffScrollTogether`; every inspector reads the same field, whatever the project, and the "another change" test reads it through the same path. No per-project state exists that could differ.
  - `[low]` `[reject]` (intent-alignment) No test scrolls vertically in apart mode. — A vertical wheel has no horizontal delta, and a horizontal `Scrollable` registers a pointer signal only for a delta along its own axis, so the overlays never take it; the patch for the vertical-jump row also wheels down in apart mode, which covers it.
  - `[low]` `[reject]` (intent-alignment) A layout switch while apart restarts the horizontal scroll (unified opens at the new side's offset). — There is no shared offset while apart; starting unified at the new side's offset is a defensible choice, and the reverse only springs a too-far offset back to the extent once. Rare, and a different rule would add branches.
  - `[low]` `[reject]` (intent-alignment) Toggling the mode clears the selection (`rightTextScroll` changes). — The edges' offsets belong to controllers that are replaced; keeping the selection would need remapping edges across the swap. Toggling a menu setting with a selection open is rare; how a selection starts, ends and copies is unchanged.
  - `[low]` `[reject]` (intent-alignment) The design-system `.jsx` mock-ups are not updated for `scrollTogether` / `split`. — The `.d.ts`/`.prompt.md` contracts are updated; the mock-ups are only met when Ralph publishes the design system, and adding the rows and a split bar to two mock-ups is more than a direct correction. Named under residual risks.
  - `[low]` `[patch]` (intent-alignment) The DiffView `.d.ts` says the menu "ends with" the "Side by side" rows; a separator and the note follow them. — Fix: wording corrected to where the rows sit.
  - `[medium]` `[patch]` (verification-gap) The `_autoScroll` rule "the other side's scroll stays" has no witness; no held-drag test runs apart. — Fix: a macOS held-drag test per start side in the 'Scroll sides together off' group, seen red without the `continue`.
  - `[medium]` `[patch]` (verification-gap) No test shows a side's extent shrinks when its widest cell leaves the tree (`DiffSideWidths.drop`). — Fix: test (b) ends with a diff whose long new line sits in a second row, then a diff without that row, and expects the right extent 0; seen red without `drop` (`Expected: <0> Actual: <1201.0>`). A re-used first row would not detach, so the row must leave the tree.
  - `[medium]` `[patch]` (verification-gap) The split bar's trailing fade-in and the gutter hover over the trailing half are untested. — Fix: two `zs_scroll_area_test.dart` cases in overlay style, each seen red with its line taken out.
  - `[false]` `[reject]` (verification-gap, other) A drag that crosses the middle auto-scrolls the start side. — Apart, each side's pane ends at the middle, and a left-start selection's end edge is held to the left cell's last shown character (`_leftShownEnd`); scrolling that side as the pointer passes its pane's edge is how the pane reveals more of its own text, not a defect. The other side's scroll stays.
  - `[medium]` `[patch]` (blind-hunter) Keyboard users cannot scroll the new side when the sides are apart: ←/→ move only `horizontalController`. — Fix: ←/→ move the trailing controller by the same step too (as they moved both sides before this change); test in `zs_scroll_area_test.dart`.
  - `[maybe-false]` `[reject]` (blind-hunter) The two empty overlay scroll views are exposed to VoiceOver. — Would need a VoiceOver run in the app to see whether the empty scroll regions are announced; the scroll actions they expose are also the only VoiceOver path to each side's horizontal scroll. If true it is low.
  - `[low]` `[reject]` (blind-hunter) A selection edge on a conflict header's right half is mapped with the right side's offset while the header's text follows the left one. — Without a scroll the round trip in `_onSide`/`_edgesWhereShown` is the identity; it differs only when the right side scrolls during a drag that ends on a conflict header, and a right-start selection does not copy the header. Rare, and tagging edges by the text under them adds logic.
  - `[medium]` `[patch]` (blind-hunter) The new `_autoScroll` rule has no witness. — Same root cause and fix as the verification-gap auto-scroll row.
  - `[false]` `[reject]` (blind-hunter) A held drag that crosses the middle may auto-scroll the start side toward 0. — Same refutation as the verification-gap "other" row: that is the pane edge of the start side.
  - `[low]` `[reject]` (blind-hunter) Turning together off with an offset past a short side's extent is not clamped: the side springs back. — The end state is that side's maximum, as the matrix states; only one spring-back animation differs. Clamping would add a post-frame callback for a rare case.
  - `[false]` `[reject]` (blind-hunter) Turning together on may start beyond the together extent. — The together extent is the widest cell's overflow over both sides (`_DiffWidthBox`), which bounds the right side's own widest overflow, so the right side's offset is always inside it.
  - `[low]` `[reject]` (blind-hunter) Switching the layout while apart restarts the scroll, untested. — Same reasoning as the intent-alignment layout-switch row.
  - `[low]` `[reject]` (blind-hunter) A diagonal wheel event is taken by the horizontal overlay, losing its vertical part. — On macOS the trackpad and Magic Mouse arrive as pan-zoom gestures, which the gesture arena gives to the dominant axis; plain wheels send one axis per event. Rare, and reordering signal resolution adds code.
  - `[low]` `[reject]` (blind-hunter) The widgetbook has no `scrollTogether` knob. — Developers meet it only in the catalogue, and a new knob plus use case is more than a direct correction.
  - `[low]` `[reject]` (blind-hunter) The design-system docs promise props the `.jsx` mock-ups do not implement. — Same reasoning as the intent-alignment mock-up row.
  - `[low]` `[patch]` (blind-hunter) The `onOption` doc says the menu "ends with" the "Side by side" rows; the test name repeats it. — Same fix as the intent-alignment wording row.
  - `[low]` `[reject]` (blind-hunter) The options button's VoiceOver name does not report the setting when it is off. — The plan keeps the button's name and glyph rule; adding the setting needs a new string and label logic, and the menu shows the state.
  - `[low]` `[patch]` (blind-hunter) The settings witness only changed the finder's identifier; the description block's wiring has no witness. — Fix: the row and the description diff's argument each taken out for one run; Witnesses updated.
  - `[low]` `[patch]` (blind-hunter) Edited doc comments run past 120 columns (`general_settings.dart:12`, `inspector_diff_view.dart` ~57). — Fix: re-wrapped.
  - `[false]` `[reject]` (blind-hunter) `DiffSideScrolls.performLayout` measures every line again on each layout after a change. — `RenderBox` caches intrinsic widths; a change clears only the caches on the changed cell's path, so the query re-measures only that cell. Together mode's `_DiffWidthBox` runs the same query, and the code comment states why it is there.
  - `[low]` `[patch]` (blind-hunter) A test settles twice in a row with no reason given. — Fix: the second `settle` removed (or given a reason if needed).
  - `[medium]` `[patch]` (edge-case-hunter) In a bounded body, toggling the setting rebuilds the vertical `SingleChildScrollView` under another parent: the diff jumps to the top. — Fix: the vertical scroll view keeps its state across the mode switch; witness test scrolls down, toggles both ways, and reads the vertical offset.
  - `[low]` `[reject]` (edge-case-hunter) The conflict header's edge uses the right offset on its right half. — Same reasoning as the blind-hunter conflict-header row.
  - `[low]` `[reject]` (edge-case-hunter) The mode switch does not clamp the start offset per side. — Same reasoning as the blind-hunter spring-back row.
  - `[medium]` `[patch]` (edge-case-hunter) The new side's overflow is unreachable by keyboard while apart. — Same root cause and fix as the blind-hunter keyboard row.

## Design Notes

**Apart body** (`_DiffScrollContent`, side by side and `!scrollTogether`): no horizontal `SingleChildScrollView`, no `_DiffWidthBox`, no `DiffPinned` around the content. The tree is `DiffSelectionScope(controllers: [vertical, horizontal, rightHorizontal], textScroll: horizontal, rightTextScroll: rightHorizontal)` > `ZsScrollArea(horizontalController: horizontal, trailingHorizontalController: rightHorizontal)` > `DiffSideScrolls(content, left: horizontal, right: rightHorizontal, widths, viewport)`, where content is the mode note + lines, in the vertical `SingleChildScrollView` when bounded. Together keeps today's tree untouched.

**`DiffSideScrolls`** -- a `Stack` subclass (fit passthrough) of three children: the content, then over each half a horizontal `SingleChildScrollView` on that side's controller whose only child is an extent box (width = half the viewport + that side's overflow, painting nothing). Its render object (`RenderStack` subclass):
- `hitTestChildren` tests every child, topmost first, and returns whether any was hit, so a point is on its half's scroll view *and* on the lines (wheel, trackpad and drag reach the half's `Scrollable`; clicks, selection, menus and vertical scrolling reach the lines).
- `performLayout`: `content.getMaxIntrinsicWidth(double.infinity)` first, only so that any change inside the lines lays this box out again (as `_DiffWidthBox` relies on); then `content.layout(constraints, parentUsesSize: true)`; then `invokeLayoutCallback((_) => widths.publish())`; then `super.performLayout()` (the content is clean, the overlays read the fresh widths).

**`DiffSideWidths`** -- a `ChangeNotifier`; `report(cell, left:, overflow:)` keeps each cell's overflow, `drop(cell)` on detach, `publish()` recomputes both maxima and notifies only when one changed. The extent boxes listen and `markNeedsLayout`; this is legal only inside the stack's layout callback, which is why `publish` runs there.

**`DiffSideOverflowBox`** -- an `OverflowBox` (minWidth 0, maxWidth infinity, centerLeft, deferToChild) whose render object, after its layout, reports `child.size.width - size.width` (≥ 0) to `widths` when it has one; null widths (together, unified) behave as `OverflowBox` does today.

**Mode switch** -- `_DiffBodyState.didUpdateWidget` tells the body controller when `scrollTogether` flips. It replaces both horizontal controllers with new ones (`initialScrollOffset`) and disposes the old ones after the frame: turning together on starts both at the right side's offset (always inside the together extent); turning it off starts both at the together offset. Reading an offset: `hasClients ? offset : <the other side's>`. The new `textScroll` clears the selection (existing `didUpdateWidget` rule), which is fine on a layout change.

**Selection, apart** -- `_DiffSelectionDelegate` keeps the selectables registered through a forwarding right registrar (exposed by `diffSelectionOf`, used by `_CellSelectionStyle` for right texts) in a set; a selectable's text offset is `rightTextScroll`'s when it is in that set, else `textScroll`'s. A stored edge keeps the side it was laid on (left of the content's middle or not) and shifts by that side's offset. With `rightTextScroll` null or equal to `textScroll` every path computes what it computes today.

**Why not nested scroll views:** the inner `Scrollable` would win every wheel and pan on both halves; Flutter has no per-region routing. Why not a widget-level width from a post-frame report: the first apart frame would have no extent, and the offsets carried over a mode switch would spring back to 0.

## Verification

**Commands:**
- `flutter test test/features/graph/inspector_diff_view_test.dart` (in `app/`) -- expected: all pass.
- `flutter test test/features/graph test/features/undo_timeline test/features/settings test/l10n test/widgetbook` (in `app/`) -- expected: all pass.
- `flutter test` (in `packages/zanshin_ui/` and `packages/zanshin_settings/`) -- expected: all pass.
- `cargo make --allow-private test-dart-analyze`, `cargo make --allow-private test-ui-analyze`, `cargo make --allow-private test-settings-analyze` -- expected: no finding.
- `dart format --set-exit-if-changed lib test` in `app/`, `packages/zanshin_ui/`, `packages/zanshin_settings/` -- expected: no change.

**Manual checks (if no CLI):**
- This unattended run starts no app; the running-app check (scroll each side, toggle in the menu and in Settings, the split bar) goes to `deferred` for Ralph.

**Verification notes (2026-12-05):**
- `flutter test` in `packages/zanshin_settings/`: all 67 pass. In `packages/zanshin_ui/`: all 532 pass.
- `flutter test test/features/graph/inspector_diff_view_test.dart` (in `app/`): all 152 pass.
- `flutter test test/features/graph test/features/undo_timeline test/features/settings test/l10n test/widgetbook` (in `app/`): all 2245 pass, 3 skipped. `test/features/settings` again after the `_DiffScrollTogetherRow` extraction: all 147 pass.
- `cargo make --allow-private test-dart-analyze`, `test-ui-analyze`, `test-settings-analyze`: 0 findings each (the first run of `test-dart-analyze` found `avoid_long_functions` in `_DiffsGroup.build`; fixed by `_DiffScrollTogetherRow`).
- `dart format --set-exit-if-changed lib test` in `app/`, `packages/zanshin_ui/`, `packages/zanshin_settings/`: 0 changed.
- Full gate not run (gate rule of this run).

**Witnesses** (each seen failing without its change; where the test came after the change, the change was taken back for one run):
- `app_settings_test.dart` "scrolling the sides together defaults to on and off survives a JSON round trip" and the JSON maps with `diffScrollTogether` -- before the field: the load error and JSON mismatches.
- `zs_scroll_area_test.dart` "with a trailing horizontal controller the bottom bar splits at the middle: …" -- `Expected within 0.01 of 121.62… Actual 60.81` (one bar over the whole width).
- `inspector_diff_view_test.dart` (a) "a wheel, Shift + wheel or trackpad pan over one half moves only that side's text; …" -- with the parameter inert: `Expected <0> Actual <30.0>` (the other side moved too).
- (b) "each side scrolls as far as its own widest line: …" -- with `widths.publish()` taken out: `Expected: a value greater than <0> Actual: <0.0>`.
- (c) "together on moves the old side to the new side's offset, …" -- with `restartHorizontal()` taken out: `Expected: <120> Actual: <0.0>`; with `DiffPinned`'s `initialScrollOffset` fallback taken out: reason 'both stay', `Expected Offset(-52.0, 42.0) Actual Offset(28.0, 42.0)`.
- (d) "side by side the options menu ends with "Side by side" and a checkable "Scroll sides together"; …" -- with the menu rows taken out: `Found 0 widgets with text "SIDE BY SIDE"`.
- (e) "with the sides at different offsets, a drag, a double and a triple click in either cell copy that side's shown text" -- with one text offset for both sides: reason 'the new side', `Expected: 'vwxyz0' Actual: <null>`.
- `graph_inspector_test.dart` "Scroll sides together: the options menu writes it off, a newly built diff stays apart, follows another writer" -- without `scrollTogether:` at the `InspectorDiffView`: `Expected: false Actual: <true>`.
- `operation_changes_model_test.dart` "Scroll sides together reaches the description block and the focused file, which writes it" -- without `scrollTogether:` at the focused diff: `Expected (false, false) Actual (false, true)`.
- `settings_window_test.dart` "Scroll sides together: a switch under Layout, on by default, …" -- with `_DiffScrollTogetherRow` taken out of `_DiffsGroup`: `Found 0 widgets with text "Scroll sides together"`.

**Review fixes (2026-12-05):**
- A mode switch kept the vertical scroll only by luck of the tree: the bounded body's vertical `SingleChildScrollView` now carries a `GlobalKey` owned by `_DiffBodyController` (in `_DiffVerticalScroll`). ← / → in `ZsScrollArea` move the trailing controller too. Doc comments re-wrapped to 120 columns; the DiffView `.d.ts` and the menu test name say where the rows sit (before the note); the ScrollArea DS docs say ← → move both halves.
- Checks: `flutter test` of `inspector_diff_view_test.dart`, `graph_inspector_test.dart`, `settings_window_test.dart`, `operation_changes_model_test.dart` (536 pass), `zs_scroll_area_test.dart` (21 pass), `packages/zanshin_settings` (67 pass); `test-dart-analyze`, `test-ui-analyze`, `test-settings-analyze` 0 findings; `dart format --set-exit-if-changed` no change in the three packages.
- Witnesses:
  - `inspector_diff_view_test.dart` "a vertical wheel scrolls the lines down apart and together; a mode switch keeps the vertical offset" -- before the key: reason 'together: false, then true', `Expected: <120> Actual: <0.0>`.
  - "a selection drag held past the right edge scrolls only the side it started on" -- with the `continue` in `_autoScroll` taken out: reason 'started on the new side: the other side stays', `Expected: <0> Actual: <400.0>`.
  - (b) extended with a diff whose long new line sits in a row that goes away -- with `_widths?.drop(this)` taken out of `detach`: reason 'its widest cell is gone', `Expected: <0> Actual: <1201.0>`.
  - `zs_scroll_area_test.dart` "→ moves both halves 40, ← brings both back" -- before the fix: `Expected (40, 40) Actual (40.0, 0.0)`.
  - "scrolling only the trailing controller shows the bar; so does a swapped trailing controller" -- without the trailing listener in `follow`, and again without it in `attach`: the thumb is not painted (`Expected: Object or closure painting`).
  - "with only the trailing half scrolling, the gutter over it widens its thumb" -- without `_scrolls(_trailingController)` in `pointerHover`: no 10-high thumb painted.
  - `graph_inspector_test.dart` "Scroll sides together, tapped in the options menu: …" (R1, R2, R4 through the real menu taps, from a fresh settings store) -- without `scrollTogether:` at the inspector's `InspectorDiffView`: reason 'R2: the old side stays', `Expected (30, 60) Actual (60.0, 60.0)`.
  - `operation_changes_model_test.dart` "Scroll sides together reaches the description block …" -- without `scrollTogether:` at the description diff: `Expected (false, false) Actual (true, false)`.
- The duplicated `await settle(tester);` after `graph.select(_mutable)` in the inspector test is gone; the test passes without it.
- Re-run after the review fixes (orchestrator): `flutter test test/features/graph test/features/undo_timeline test/features/settings test/l10n test/widgetbook` (in `app/`): all 2248 pass, 3 skipped. `flutter test` in `packages/zanshin_ui/`: all 535 pass; in `packages/zanshin_settings/`: all 67 pass. `test-dart-analyze`, `test-ui-analyze`, `test-settings-analyze`: 0 findings each. `dart format --set-exit-if-changed lib test` in the three packages: 0 changed. Full gate not run (gate rule of this run).

## Auto Run Result

Status: built

**Summary.** A side-by-side diff can now scroll its sides apart. "Scroll sides together" is a remembered `GeneralSettings.diffScrollTogether` (default on). It sits in the diff options menu under the heading "Side by side", shown only in that layout, and in Settings › General › Diffs under Layout. With the setting off:
- a horizontal scroll view over each half scrolls only that side's texts (`DiffSideScrolls`);
- each side reaches as far as its own widest line (`DiffSideOverflowBox` reports each cell's overflow);
- line numbers stay pinned;
- the bottom bar splits at the middle (`ZsScrollArea.trailingHorizontalController`), and ← / → move both halves;
- the selection maps each side with its own offset, and a held drag auto-scrolls only the side it started on.

Turning the setting on moves the old side to the new side's offset. A mode switch keeps the vertical position.

**Files changed:**
- `app/lib/src/features/graph/diff_side_scrolls.dart` (new): the hit-all stack with one horizontal scroll view per half, and `DiffSideWidths`.
- `app/lib/src/features/graph/diff_side_overflow_box.dart` (new): the `OverflowBox` that reports each cell's text overflow per side.
- `app/lib/src/features/graph/inspector_diff_view.dart`:
  - `scrollTogether` and the menu rows;
  - the right controller and `restartHorizontal`;
  - the apart branch of `_DiffScrollContent`;
  - the keyed vertical scroll (`_DiffVerticalScroll`).
- `app/lib/src/features/graph/inspector_diff_hunk.dart`: the right texts follow the right controller and register with the right registrar.
- `app/lib/src/features/graph/diff_selection_scope.dart`, `diff_selection_content.dart`: an offset per side for edges and text starts; auto-scroll skips the other side.
- `app/lib/src/features/graph/diff_pinned.dart`: falls back to `initialScrollOffset` before the controller has a client.
- `app/lib/src/features/graph/graph_inspector.dart`, `app/lib/src/features/undo_timeline/operation_changes_model.dart`: follow and write the setting.
- `app/lib/src/features/settings/settings_general_tab.dart`: the switch under Layout.
- `app/lib/l10n/*`: five new strings.
- `packages/zanshin_settings/lib/src/model/general_settings*.dart`: the new field.
- `packages/zanshin_ui/lib/src/controls/zs_scroll_area.dart`: the split bottom bar; ← / → move both halves.
- Design-system docs (`DiffView`, `ScrollArea` `.d.ts` / `.prompt.md`).
- Tests in `inspector_diff_view_test.dart`, `graph_inspector_test.dart`, `settings_window_test.dart`, `operation_changes_model_test.dart`, `zs_scroll_area_test.dart`, `app_settings_test.dart` and `settings_store_test.dart`.

**Review findings:** 36 findings: 9 medium, 20 low, 6 false, 1 maybe-false.
- Patched, by root cause:
  - medium: the end-to-end witness through the menu (R1/R2/R4); the `_autoScroll` witness; the `drop` witness; the split bar's fade-in and hover witnesses; the vertical jump on a mode switch; the keyboard reach of the new side.
  - low: the "ends with" wording; the settings and description-block witnesses; comment wrapping; the double `settle`.
- Deferred: nothing new.
- Rejected, with their reasons in the Review Triage Log:
  - false: the split bar drag tested only in isolation; "another project"; the auto-scroll at the middle (two rows); the together extent; the intrinsic cost.
  - maybe-false: VoiceOver on the empty overlays.
  - low: vertical scroll untested apart (now covered); the layout switch restart (two rows); the selection clearing on a toggle; the `.jsx` mock-ups (two rows); the conflict header edge (two rows); the spring-back without clamping (two rows); diagonal wheel events; the widgetbook knob; the options button's name.

**Follow-up review recommendation:** `true`. This pass patched six medium entries. The named unverified risk: the new `GlobalKey` on the vertical scroll view reparents the whole lines subtree on a mode switch. No test checks that the selection, the focus and the line menu survive that reparenting, or that it does not break in the unbounded (host-scrolled) body. ← / → moving both halves is also a new behaviour of the shared `ZsScrollArea`.

**Verification:** see the verification notes above. All targeted app, `zanshin_ui` and `zanshin_settings` tests pass, with 0 analyzer findings and 0 format changes. Every behaviour change has a recorded witness. The full gate was not run (gate rule).

**Residual risks:**
- Not checked in the running app (deferred for Ralph).
- In apart mode the content's max intrinsic width is queried on every layout (cached per cell).
- Turning together off at an offset past a short side's extent springs that side back once.
- The design-system `.jsx` mock-ups do not show the new menu rows or the split bar; Ralph's publishing step should add them.
