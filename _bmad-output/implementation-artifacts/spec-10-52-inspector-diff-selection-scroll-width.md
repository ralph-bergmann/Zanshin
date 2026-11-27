---
title: 'Story 10.52 — Inspector diff: the selection follows the pointer, both layouts scroll sideways, the file list keeps its width'
type: 'feature'
created: '2026-11-27'
status: 'done'
baseline_revision: '501ef1838688b40d2f88c909adef9ef3d84a6d3e'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/project-context.md'
warnings: ['multiple-goals', 'oversized']
deferred:
  - summary: >-
      The real-app witness (Ralph's recording repeated at 110 % zoom, the selection stays under the pointer) and a look at both layouts in Paper and Night were not run.
    evidence: |-
      Unattended run, no Marionette session. The cause is confirmed by reading the Flutter SDK (scrollable.dart _ScrollableSelectionContainerDelegate) and Ralph's settings.json (appearance.zoom 110), and the widget test reproduces it (lines 41-49 copied instead of 38-46 at 110 % without the scope) and passes with it, but the running inspector was not driven.
    location: >-
      app/lib/src/features/graph/diff_selection_scope.dart
    severity: medium (unverified)
  - summary: >-
      No test triggers the side-by-side edge replay after a sideways scroll during a selection, the path the textScroll offset protects.
    evidence: |-
      The new copy test at a horizontal offset passes with or without the textScroll shift; StaticSelectionContainerDelegate replays the stored edges only in ensureChildUpdated / didChangeSelectables after a scroll mid-selection, which the tests do not reach.
    location: >-
      app/lib/src/features/graph/diff_selection_scope.dart
    severity: low
    resolved: >-
      2026-11-27 — fixed (spec-10-52-closing-edge-replay-test, commit 999b5969): a widget test scrolls sideways during a held side-by-side drag and copies a cell the drag reaches later from its start; it fails with textScroll: null.
---

<intent-contract>

## Intent

**Problem:** Three findings in the inspector's diff (epics.md Story 10.52): a drag selection lands below the pointer by a distance that grows as the diff is scrolled down; side by side clips long lines, and sideways scrolling only works over the lines themselves (not below the last line); resizing the inspector also resizes the file list, because the list keeps a share of the split.

**Approach:** (1) Root cause, confirmed: Ralph's zoom is 110 % (`settings.json` `appearance.zoom: 110`), and Flutter's `_ScrollableSelectionContainerDelegate` (`flutter/lib/src/widgets/scrollable.dart:1316-1333`, `handleSelectionEdgeUpdate` `:1271-1290`) adds the scroll offset in local units, maps to global, then subtracts it in global units, so under `WindowZoomBox`'s scale k the edge lands `(k − 1) × offset` below the pointer. The diff's selection skips the framework's scroll delegate: a selection container of our own sits between the `SelectionArea` and the diff's scroll views, hides the registrar from the `Scrollable`s, and registers the lines directly with live transforms; it auto-scrolls at the edges as the framework did. (2)+(3) One horizontal scroll view covers the whole diff area in both layouts; side by side keeps its rows in view and moves only each cell's text, numbers fixed. (4) `LayoutSettings` stores the list's width (wide) and height (narrow) in points; the diff takes the rest.

## Boundaries & Constraints

**Always:**
- The selection fix works at every zoom step (90–150 %) and at 100 %; text dragged across is exactly the text between the press and the release, in unified and side by side, at any vertical and horizontal offset.
- Dragging a selection past the diff area's top or bottom edge still scrolls it (auto-scroll), and the selection extends while it scrolls.
- Side by side: one shared horizontal offset for both sides; each cell's line number stays at its place, the text moves; the extent is the widest cell text's overflow. Unified keeps today's behaviour (whole lines move, number columns pinned).
- A sideways swipe (trackpad), a horizontal wheel delta or Shift + wheel anywhere in the diff area — including below the last line — scrolls sideways, in both layouts, bounded (inspector) and unbounded (operation view).
- File list: the stored size is points; shown size = clamp(stored, min 220 / 110, room − diff minimum 320 / 140), never below 0. Shrinking the inspector keeps the list's size until the diff hits its minimum; growing it gives the size back. Dragging the divider (and its keys/reset) stores the new size in points when the drag ends, as today.
- Defaults (Claude proposal, see Design Notes): wide 250 points, narrow 160 points.
- Strings stay as they are (no new UI text); colours and sizes from the DS token layer.

**Never:** wrapping long lines; scrolling the two sides apart; patching the Flutter SDK; migrating old share values (no settings migration exists; the old keys are ignored and drop on the next write); editing anything under `design/` or `design_system/` by hand.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Zoomed drag, scrolled | zoom 1.1, diff scrolled 500 pt down, drag line 38 → line 46 | copied text holds lines 38–46, nothing else | — |
| Unzoomed drag | zoom 1.0, same | same text | — |
| Drag past bottom edge | press in the diff, pointer held below its bottom edge | vertical offset grows; selection extends | stops at the end of the content |
| Side-by-side long line | right cell text wider than its cell | horizontal extent = overflow; scroll moves left and right text equally, numbers stay | short file: extent 0 |
| Wheel below last line | short file, long line, scroll event dx 50 below the last row | horizontal offset 50, text moved | — |
| Shift + wheel | mouse wheel dy 50 with Shift held | horizontal offset 50 | — |
| List keeps size | wide, stored 250, inspector shrinks until room − 320 < 250 | list 250 until then, then room − 320 | below 220: diff minimum wins, list ≥ 0 |
| List size back | inspector grows again | list back to 250 | — |

</intent-contract>

## Code Map

- `app/lib/src/features/window/window_zoom_box.dart:92-190` -- `WindowZoomBox` scales every window's content (paint + hit-test transform); the reason the framework's scroll delegate errs. Read-only.
- `/Users/ralph.bergmann/development/sdks/flutter/packages/flutter/lib/src/widgets/scrollable.dart:1064-1070,1271-1333` -- `Scrollable` builds `_ScrollableSelectionHandler` only when `SelectionContainer.maybeOf(context)` finds a registrar; the faulty unit mix. Read-only evidence.
- `.../widgets/selectable_region.dart:1121-1146` -- a `SelectionResult.pending` makes the `SelectableRegion` re-send the edge event every frame: how auto-scroll extends the selection. `.../widgets/scrollable_helpers.dart:156-320` -- `EdgeDraggingAutoScroller` (public; its edge test stays consistent under scale).
- `app/lib/src/features/graph/inspector_diff_view.dart:1585-1736` -- `_DiffBodyLines.build`: today unified = horizontal `SingleChildScrollView` + `IntrinsicWidth` around the hunks inside the vertical one (`:1696-1719`); side by side has no horizontal scroll; `SelectionArea` at `:1721` / `:1731`. `DiffPin` `:1030-1042` (`horizontal` null side by side). `_DiffBodyController.vertical/horizontal` `:1377-1378`.
- `app/lib/src/features/graph/inspector_diff_hunk.dart` -- `_Pinned` `:1190-1211` (translate by the horizontal offset); `_SideBySideHunk.cell` `:954-1003` (number + `Expanded(_lineText(cell: true))`, clipped to one line); `_lineText` `:1219-1268`; `_UnifiedHunk` pins via `pin.horizontal` `:754`.
- `app/lib/src/features/graph/graph_inspector.dart` -- `InspectorSplit` `:3197-3222` (`files(share)`); `_ChangesSplit` `:3960-4022`; `_ChangesController.dragShare/drag/dragEnd` `:3317-3318,3496-3510`; model `filesShare`/`setFilesShare` `:694-713`, `_shares` `:170-173,227,734-743`; `wideAt` `:1650-1654` (beside from 780).
- `packages/zanshin_settings/lib/src/model/layout_settings.dart` -- `inspectorFilesNarrow` 0.38 / `inspectorFilesWide` 0.34 shares; freezed + json (regenerate with `dart run build_runner build` in the package).
- Tests: `app/test/features/graph/inspector_diff_view_test.dart` (`view(...)` helper, horizontal scroll tests `:1567`, `:1812`, `:1880`), `app/test/features/graph/graph_inspector_test.dart:4392-4495` (split tests), `packages/zanshin_settings/test/model/app_settings_test.dart:56,114,169,187-190`, `packages/zanshin_settings/test/settings_store_test.dart:19`.

## Tasks & Acceptance

**Execution:**
- `app/lib/src/features/graph/diff_selection_scope.dart` (new) -- `DiffSelectionScope` (stateful: a `SelectionContainer` with a `MultiSelectableSelectionContainerDelegate` subclass, then `SelectionContainer.disabled` around the child) and `DiffSelectionContent` (re-scopes the delegate as registrar via `SelectionRegistrarScope`); the delegate auto-scrolls each given `ScrollController` that has a client with `EdgeDraggingAutoScroller` after every edge update and returns `pending` while one scrolls; stops on clear and dispose -- the zoom-safe selection.
- `app/lib/src/features/graph/inspector_diff_view.dart` -- restructure `_DiffBodyLines`: horizontal `SingleChildScrollView` outermost (inside `ZsScrollArea`, both layouts, bounded and unbounded), then a width box (unified: child laid out at max(viewport, intrinsic); side by side: child laid out at viewport, box width viewport + (intrinsic − viewport) / 2) then (side by side: pinned) the vertical `SingleChildScrollView` (bounded only) and the content wrapped in `DiffSelectionContent`; the scroll area wrapped in `DiffSelectionScope`; unified mode row pinned at viewport width; `DiffPin.horizontal` set in both layouts; docs updated.
- `app/lib/src/features/graph/inspector_diff_hunk.dart` -- `_Pinned` becomes public `DiffPinned` with a `follows` flag (moves with the scroll instead of against it); side-by-side cell text in `ClipRect` → `DiffPinned(follows)` → `OverflowBox(fit: deferToChild, maxWidth: ∞, left)` → the one-line text -- numbers stay, text scrolls.
- `packages/zanshin_settings/lib/src/model/layout_settings.dart` -- replace the shares with `inspectorFilesWidth` (default 250) and `inspectorFilesHeight` (default 160), points; regenerate freezed/json; update the package tests.
- `app/lib/src/features/graph/graph_inspector.dart` -- `InspectorSplit.files(size)` clamps a size in points; model `filesSize`/`setFilesSize` and the sizes record; `_ChangesController.dragFiles` (points) and `dragEnd` storing points; `_ChangesSplit` default value from the new defaults.
- Tests -- `inspector_diff_view_test.dart`: zoomed drag selection (unified + side by side, `WindowZoomBox` 1.1 and 1.0, scrolled, copied via ⌘C under macOS), auto-scroll past the bottom edge, side-by-side horizontal scroll (both sides move equally, numbers stay), horizontal wheel and Shift + wheel below the last line (both layouts); update tests that assumed the old structure. `graph_inspector_test.dart`: split keeps its size while the inspector shrinks and gets it back, `InspectorSplit.files` in points, settings writes points. Settings package tests for the new keys and defaults.

**Acceptance Criteria:**
- Given zoom 110 % and a 80-line new file scrolled down, when the user drags from line 38 to line 46 (unified or side by side) and copies, then the clipboard holds exactly lines 38–46.
- Given a selection drag held below the diff's bottom edge, when frames pass, then the diff scrolls down and the selection end follows.
- Given side by side and a line wider than its cell, when scrolled sideways, then both sides' texts move by the same distance and every line number stays where it was.
- Given a short file with a long line, when a horizontal scroll event or Shift + wheel lands below the last line, then the lines move sideways (both layouts).
- Given a stored list width of 250 in the wide layout, when the inspector narrows until the diff would fall under 320 and widens again, then the list stays 250, gives way only past that point, and returns to 250.

## Spec Change Log

## Review Triage Log

### 2026-11-27 — Review pass
- verdicts: 34 findings — high 0, medium 5, low 24, false 4, maybe-false 1
- findings:
  - `[medium]` `[patch]` (blind) side by side, stored selection edges stay at the old screen spot after a sideways scroll while the text moves — `DiffSelectionScope.textScroll`: the stored x adds the text's horizontal offset and maps back with the current one; test copies exact text at a horizontal offset in both layouts.
  - `[low]` `[patch]` (blind) auto-scroll never stops on release, and the test could pass by reaching the end — a `Listener` stops every scroller on pointer up / cancel; test uses 400 lines and asserts release far below `maxScrollExtent` and no further movement (behaviour matched Flutter's own delegate before).
  - `[low]` `[reject]` (blind) the halved width assumes every child is a two-cell row — only the mode row is not; mode notes are short and never wider than the viewport; fix needs per-row measuring.
  - `[low]` `[reject]` (blind) large files: per-cell `AnimatedBuilder`, a full intrinsic pass, `layoutDidChange` per scroll frame — same cost class as unified's per-row pins and `IntrinsicWidth`, and as Flutter's own scroll delegate; no measured regression.
  - `[low]` `[patch]` (blind) zoom coverage only 1.1 and 1.0 — the copy test now runs 0.9, 1, 1.1, 1.25, 1.5 in both layouts (scroll 620 so line 46 is in view).
  - `[low]` `[reject]` (blind) auto-scroll tested only past the bottom — top and side edges run the same `_autoScroll` loop over every controller; extra tests would repeat it.
  - `[low]` `[reject]` (blind) the narrow keep-size path untested end to end — same `InspectorSplit` / `_ChangesSplit` code as wide; the narrow clamp is unit-tested and the narrow reset widget-tested.
  - `[low]` `[patch]` (blind) no trackpad swipe tested — a trackpad pan-zoom below the last line now moves the horizontal offset in both layouts; no code change needed.
  - `[low]` `[reject]` (blind) an edge is dropped when the content box is missing — the box is always attached while selection gestures run; keeping a stale value would be just as wrong.
  - `[low]` `[reject]` (blind) the spec does not record the delegate base class and the file split — a spec edit; recorded in Auto Run Result.
  - `[low]` `[reject]` (blind) Flutter's `_selectionStartsInScrollable` guard is not reproduced — one `SelectionArea` per diff, so a selection always starts inside; physics are still checked in `startAutoScrollIfNecessary`.
  - `[low]` `[reject]` (edge) macOS overscroll bounces the pinned side-by-side rows — the same `max(0, offset)` pin unified's numbers already had; a brief bounce of the whole content.
  - `[medium]` `[patch]` (edge) side-by-side edges after a sideways scroll — same fix as the blind edge row.
  - `[low]` `[patch]` (edge) `_RenderDiffWidthBox` intrinsic heights ask the child at the box width — overridden to ask at the child's layout width.
  - `[low]` `[reject]` (edge) a divider reset in a cramped split stores the clamped size — unchanged from the share version (it stored the clamped share); the divider gives no reset signal.
  - `[low]` `[reject]` (edge) the removed `room > 0` guard can store 0 — needs a divider step in a zero-room split; a stored 0 then shows the 220 / 110 minimum.
  - `[low]` `[reject]` (edge) a long conflict-header row gets half its overflow — conflict headers are short markers; fix needs per-row measuring.
  - `[medium]` `[patch]` (edge, claim) "a scroll moves the edges with the lines" holds for unified only — same fix as the blind edge row; doc updated.
  - `[medium]` `[patch]` (gap) the mode row staying in view while scrolled sideways is untested — test with a mode-change file and a long line at full extent, note's left edge unchanged, both layouts.
  - `[medium]` `[patch]` (gap) selection at a horizontal offset untested — grouped with the edge rows; copy test at a horizontal offset added.
  - `[maybe-false]` `[defer]` (intent) the cause was not observed in the running app and Ralph's recording was not repeated — settle with Marionette at 110 % in a console session; deferred (medium, unverified).
  - `[false]` `[reject]` (intent) the cause sits elsewhere than the story's word-mark hypothesis — the story asks to find the cause first; the widget test at 110 % copies 41–49 without the scope and 38–46 with it.
  - `[false]` `[reject]` (intent) the 1.0 case passed before the change — the same test's 1.1 case failed before it (41–49), so the test discriminates.
  - `[false]` `[reject]` (intent) the framework bug still hits other selectable scroll views — no other `SelectionArea` in the app sits above a `Scrollable` (`git grep SelectionArea(`: only the commit-id popover, no scroll).
  - `[low]` `[reject]` (intent) the diff replaces Flutter's scroll selection behaviour — the consequence of the chosen fix; auto-scroll, release and copy are tested.
  - `[false]` `[reject]` (intent) "as unified has" means whole rows scroll — side by side the right half would leave its column; the intent's "numbers stay in view, both sides move together" is met by moving each cell's text.
  - `[low]` `[reject]` (intent) the side with the shorter text can scroll out of view — inherent in one shared offset; scrolling the sides apart is a non-goal.
  - `[low]` `[patch]` (intent) trackpad swipe untested — same as the blind trackpad row.
  - `[low]` `[reject]` (intent) defaults 250 / 160 are estimates — the literal rule has no wide value at the default 460 width (narrow) and the narrow height depends on the window; recorded as a Claude proposal in Design Notes.
  - `[low]` `[reject]` (intent) the keep-size test re-pumps widths instead of dragging the shell edge — the edge drag reaches `_ChangesSplit` only as new constraints, which the re-pump gives.
  - `[low]` `[reject]` (intent) narrow keep-and-restore untested — same as the blind narrow row.
  - `[low]` `[reject]` (intent) stored shares are lost once — the settings have no migration ("no version field, no migration"); the default applies once.
  - `[low]` `[reject]` (intent) the verification outcomes were not recorded — a spec edit; recorded under Verification below.
  - `[low]` `[reject]` (intent) `deferred:` empty although the real-app check is handed off — a spec edit; now listed and mirrored in deferred-work.md.

### 2026-11-27 — Review pass (follow-up)
- verdicts: 29 findings — high 0, medium 2, low 23, false 3, maybe-false 1
- findings:
  - `[low]` `[reject]` (blind) reset and drag end write the clamped size, a reset at the clamp writes nothing — carried: the earlier "divider reset in a cramped split stores the clamped size" row; `ZsSplitDivider._settle` is unchanged and clamps as it did with shares.
  - `[low]` `[patch]` (blind) the `pin` field doc still says "unified, its horizontal scroll" — doc now says "its horizontal scroll" (`inspector_diff_hunk.dart:156`).
  - `[low]` `[reject]` (blind) `_lineText` doc "keeps one line, clipped" and its `TextOverflow.clip` are stale — the doc stays true (one line, clipped by the cell's `ClipRect`); the overflow setting is inert, no harm.
  - `[low]` `[reject]` (blind) the halving rule breaks for a non-row child wider than the viewport — carried: the earlier "halved width assumes every child is a two-cell row" row.
  - `[low]` `[reject]` (blind) side by side measures the whole content's intrinsic width on every layout — carried: the earlier large-files row.
  - `[low]` `[reject]` (blind) one `AnimatedBuilder` per side-by-side cell — carried: the earlier large-files row (per-cell `AnimatedBuilder`).
  - `[low]` `[reject]` (blind) the unbounded view's horizontal gutter now covers the bottom of a short side-by-side diff — unified unbounded already sat in the same `ZsScrollArea` with a horizontal bar; the bar is a DS overlay and takes the pointer only while that axis scrolls (`_HitWhen`, `zs_scroll_area.dart:405-412`).
  - `[low]` `[reject]` (blind) saved split shares are dropped without conversion — carried: the earlier "stored shares are lost once" row.
  - `[low]` `[patch]` (blind) the old-keys test checks only `inspectorFilesWide` — it now checks `inspectorFilesNarrow` too.
  - `[false]` `[reject]` (blind) a NaN or Infinity size from the hand-edited file breaks layout — JSON has no NaN/Infinity literal and `jsonDecode` rejects it, so the settings file cannot carry one.
  - `[medium]` `[patch]` (blind) horizontal and side-by-side auto-scroll untested — grouped with the gap row below.
  - `[maybe-false]` `[reject]` (blind) keyboard, Shift+click and double-click selection under zoom may leave the stored edges stale — those paths reach `updateLastSelectionEdgeLocation`, which the scope overrides; settling it needs a zoomed word-select-then-scroll test; if true only low (a stale edge replay after a later scroll).
  - `[low]` `[reject]` (blind) `_edgesWhereShown` repeats two `localToGlobal` calls per selectable and event — cost of two transforms per call; no measured problem.
  - `[low]` `[reject]` (blind) a second `DiffSelectionContent` under one scope would collide on the shared `GlobalKey` — only `_DiffBodyLines` builds one, once per scope.
  - `[low]` `[reject]` (edge) side by side, an edge over a line number or gap band shifts by the text offset after a sideways scroll — Flutter replays a stored edge only to selectables not yet updated and in `didChangeSelectables`; a live drag re-sends the pointer every frame; the fix needs per-region hit testing for a rare release spot.
  - `[low]` `[reject]` (edge) unified, an edge inside the pinned mode row drifts after a sideways scroll — same replay limits; the mode note is short.
  - `[low]` `[reject]` (edge) a non-cell child wider than the viewport gets a wrong extent — carried: the earlier halving row.
  - `[low]` `[reject]` (edge) reset or arrow step while `maxFiles` is below the default stores the clamped value — carried: the earlier reset row.
  - `[low]` `[reject]` (edge) the removed `room > 0` guard can store 0 — carried: the earlier `room > 0` row.
  - `[medium]` `[patch]` (gap) selection auto-scroll past a side edge and the side-by-side text-offset mapping untested — test added: a drag held past the right edge scrolls sideways in both layouts and the copy starts at the press; it fails with the horizontal controller removed from `controllers`. The text-offset mapping still passes with `textScroll: null` (Flutter replays the start edge only in `didChangeSelectables` / to new selectables, which a drag does not reach); that part stays under the existing deferred item.
  - `[low]` `[reject]` (intent) the selection tests skip the inspector's `lineMenu` path — the same `content` widget goes to both `SelectionArea` branches (`inspector_diff_view.dart:1745-1757`); only the context menu differs.
  - `[low]` `[reject]` (intent) zoom × vertical × horizontal offset tested by sample, not crossed — the mapping is one `globalToLocal` / `localToGlobal` pair; each axis is tested.
  - `[low]` `[reject]` (intent) auto-scroll at the top edge, side by side and at the end of the content untested — carried for the top edge (the earlier row); side by side is now covered horizontally, and all directions run the same `_autoScroll` loop.
  - `[false]` `[reject]` (intent) horizontal edge auto-scroll goes beyond the intent — the intent says "auto-scrolls at the edges as the framework did", and the framework scrolls every enclosing scrollable on its axis.
  - `[low]` `[reject]` (intent) unbounded "below the last line" tested near the top — the unbounded view keeps its content height, so there is no area below the last line there.
  - `[low]` `[reject]` (intent) Shift+wheel and trackpad tested with synthetic events — the framework path the app owns; the engine's own conversion is outside it.
  - `[low]` `[reject]` (intent) the narrow layout and the floors only unit-tested — carried: the earlier narrow row.
  - `[false]` `[reject]` (intent) side by side now shows a horizontal bar — the intent asks for one horizontal scroll view over the whole area in both layouts; the bar belongs to it.
  - `[low]` `[reject]` (intent) side by side runs an intrinsic pass on every layout — carried: the earlier large-files row.

## Design Notes

- **Why not move the `SelectionArea` inside the scroll views.** That also avoids the faulty delegate but loses auto-scroll at the edges; the scope keeps it with the public `EdgeDraggingAutoScroller` and the `pending` re-send loop.
- **Why the side-by-side width box halves the overflow.** The row is `lead + Expanded(left) + Expanded(right)`; a `Row`'s max intrinsic width with two equal flex children is `lead + 2 × widest cell`, the laid-out cells are `(viewport − lead) / 2`, so the widest cell's overflow is `(intrinsic − viewport) / 2` — exactly the scroll extent needed. Rows stay laid out at the viewport width and pinned; only the text inside each clipped cell follows the scroll.
- **Defaults (Claude proposal).** The inspector's default width (460) shows the narrow layout, so "what the shares give at the default size" has no wide value and no fixed height. Wide: 0.34 of the split's room at the narrowest wide inspector (780 − 32 padding − 12 band ≈ 736) ≈ 250. Narrow: 0.38 of an estimated 420-point split in the default 1200 × 800 window ≈ 160.
- DS synced through #37; no DS component changes.

## Verification

**Commands (gate rule for this run, Ralph 2026-10-20: targeted checks only — do NOT run `cargo make test`, `test-full` or `coverage`; run every command in the foreground):**
- `cargo make --allow-private test-app` -- expected: the app suite passes.
- `cd packages/zanshin_settings && flutter test` (or `dart test`) -- expected: pass.
- `cargo make --allow-private test-dart-analyze` and `cargo make --allow-private test-settings-analyze` -- expected: no findings in changed code.
- `dart format --set-exit-if-changed` on `app/lib app/test packages/zanshin_settings` -- expected: no changes.

**Manual checks (if no CLI):**
- Marionette on the real app at 110 % (Ralph's recording) is left to a console session.

**Checks run (2026-11-27) and outcomes:**
- `cargo make --allow-private test-app` -- 2791 passed after implementation; 2794 passed after the review patches.
- `cd packages/zanshin_settings && flutter test` -- 65 passed, both times.
- `cargo make --allow-private test-dart-analyze` -- "0 findings in code changed after b07be97b", both times.
- `cargo make --allow-private test-settings-analyze` -- "0 findings in code changed after b07be97b", both times.
- `dart format --set-exit-if-changed app/lib app/test packages/zanshin_settings` -- "359 files (0 changed)", both times.
- Root cause check: the zoomed copy test fails without `DiffSelectionScope` (copies lines 41–49 at 110 %) and passes with it.
- Not run, per the run's gate rule: `cargo make test` / `test-full` / `coverage`. No Rust, FFI, schema or jj verb changed, so no cargo test, clippy, codegen or parity oracle applies.

**Checks run in the follow-up review (2026-11-27) and outcomes:**
- `flutter test test/features/graph/inspector_diff_view_test.dart` (in `app`) -- 105 passed.
- New test with `controllers: [vertical]` (temporary mutation, reverted) -- fails (`horizontal.offset` 0.0); with `textScroll: null` -- passes, so the text-offset replay stays untested (deferred item 2).
- `cargo make --allow-private test-app` -- 2795 passed.
- `cd packages/zanshin_settings && flutter test` -- 65 passed.
- `cargo make --allow-private test-dart-analyze` and `test-settings-analyze` -- "0 findings in code changed after b07be97b".
- `dart format --set-exit-if-changed app/lib app/test packages/zanshin_settings` -- "359 files (0 changed)".
- Not run, per the run's gate rule: `cargo make test` / `test-full` / `coverage`; no Rust changed.

## Auto Run Result

Status: done

**Summary.** All four items of epics.md Story 10.52 (no bridge change):
1. **Selection under the pointer.** Cause: Ralph's zoom is 110 %, and Flutter's `_ScrollableSelectionContainerDelegate` adds the scroll offset in local units and removes it in global ones, so under `WindowZoomBox` the edge lands (k − 1) × offset below the pointer. A `DiffSelectionScope` (a `StaticSelectionContainerDelegate` subclass) now sits between the diff's `SelectionArea` and its scroll views, hides the registrar from the `Scrollable`s, takes the lines directly through `DiffSelectionContent`, keeps the edges in content coordinates (x shifted by the text's offset side by side), auto-scrolls past the edges with `EdgeDraggingAutoScroller` and stops on pointer up.
2. **Side by side scrolls sideways.** One shared horizontal offset; rows stay in view (`DiffPinned`), each cell's text follows (`DiffPinned(follows: true)` in a `ClipRect`), the numbers stay; `_DiffWidthBox` makes the extent the widest cell text's overflow.
3. **Sideways anywhere.** The horizontal `SingleChildScrollView` is outermost in the `ZsScrollArea`, both layouts, bounded and unbounded; wheel, Shift + wheel and trackpad swipes below the last line move the lines; unified's mode row stays pinned.
4. **File list keeps its size.** `LayoutSettings.inspectorFilesWidth` (250) / `inspectorFilesHeight` (160) in points; `InspectorSplit.files(size)` clamps; drags store points. Old share keys are ignored and drop on the next write.

**Files changed.**
- `app/lib/src/features/graph/diff_selection_scope.dart` (new) -- the zoom-safe selection container, auto-scroll, stop on release.
- `app/lib/src/features/graph/diff_selection_content.dart` (new) -- re-scopes the registrar inside the scroll views (own file for the lint rules; spec named one file).
- `app/lib/src/features/graph/diff_pinned.dart` (new) -- the public pin (was `_Pinned`), with `follows`.
- `app/lib/src/features/graph/inspector_diff_view.dart` -- body restructure, `_DiffWidthBox`, pinned mode row, docs.
- `app/lib/src/features/graph/inspector_diff_hunk.dart` -- side-by-side cell text scrolls, `DiffPinned` use.
- `app/lib/src/features/graph/graph_inspector.dart` -- split in points (`filesSize`, `setFilesSize`, `dragFiles`).
- `packages/zanshin_settings/lib/src/model/layout_settings.dart` (+ `.freezed.dart`, `.g.dart`) -- the two sizes.
- Tests: `app/test/features/graph/inspector_diff_view_test.dart` (Story 10.52 group: zoomed copy at five zoom steps and a horizontal offset, auto-scroll and release, side-by-side scroll, wheel / Shift + wheel / trackpad below the last line, unbounded, mode row), `app/test/features/graph/graph_inspector_test.dart` (split in points, keep and restore), `packages/zanshin_settings/test/model/app_settings_test.dart`, `packages/zanshin_settings/test/settings_store_test.dart`.

**Review.** 34 findings (high 0, medium 5, low 24, false 4, maybe-false 1). Patched 6 entries: side-by-side edges after a sideways scroll (medium, 4 rows), mode-row test (medium), stop auto-scroll on release (low), more zoom steps (low), trackpad test (low, 2 rows), intrinsic heights of the width box (low). Deferred 2: the real-app witness at 110 % (medium, unverified) and the untested edge-replay path (low). Rejected 23, each with its reason in the triage log (4 false: cause location, the 1.0 case, other selectable scroll views, row-scroll reading; the rest low and either rare with a non-trivial fix, consistent with existing behaviour, or spec edits).

**Follow-up review recommendation:** true. Patched by entry verdict: medium 2, low 4. Named risk: the side-by-side edge replay after a sideways scroll during a selection (the `textScroll` shift) is not covered by any test.

**Verification.** See Verification › Checks run.

**Residual risks.**
- The running app at 110 % was not driven (deferred).
- Side by side lays out the whole content's intrinsic width on every layout, and every cell rebuilds on a horizontal scroll tick; very large files cost more there.
- A long conflict-header row side by side gets only half its overflow as scroll extent.
- Users' stored split shares fall back once to the new defaults.

### Follow-up review pass (2026-11-27)

Status: done

**Summary.** A fresh four-layer review of the whole change since `501ef183`. Three small patches, no change in app behaviour.

**Files changed.**
- `app/test/features/graph/inspector_diff_view_test.dart` -- a selection drag held past the right edge scrolls sideways in both layouts; the copy starts at the press.
- `app/lib/src/features/graph/inspector_diff_hunk.dart` -- the `pin` field doc names the horizontal scroll for both layouts.
- `packages/zanshin_settings/test/model/app_settings_test.dart` -- the old-keys test checks both old share keys.

**Review.** 29 findings (high 0, medium 2, low 23, false 3, maybe-false 1). Patched 3 entries (4 rows): horizontal auto-scroll test (medium, 2 rows), `pin` doc (low), old-keys test (low). Deferred: none new. Rejected 25 rows, each with its reason in the triage log: 11 carried from the first pass, 3 false (NaN in JSON, horizontal auto-scroll beyond the intent, side-by-side bar), 1 maybe-false whose true case is only low (keyboard / word selection under zoom), 10 low with existing behaviour, no named harm or a non-trivial fix for a rare case.

**Follow-up review recommendation:** false. Patched by entry verdict: medium 1, low 2; no high, so the work has converged.

**Verification.** See Verification › Checks run in the follow-up review.

**Residual risks.**
- The side-by-side text-offset edge replay (`textScroll`) is still not covered by a test (deferred item 2); Flutter reaches it only through `didChangeSelectables` or a selectable that has not had the edge yet.
- The running app at 110 % was not driven (deferred item 1).
