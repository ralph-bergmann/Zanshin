---
title: 'Tab goes through each island in its visual order'
type: bugfix
ticket: '60'
created: '2026-12-08'
status: done
baseline_revision: 'b675f1b97301fd26895d077c170efcefc0beea9e'
route: full
route_source: auto
risk: medium
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '_bmad-output/project-context.md'
warnings: [oversized]
deferred:
  - summary: >-
      ⇧Tab onto the inspector's parent link skips the two buttons of its peek, which Tab visits on the way forward once the peek is open.
    evidence: |-
      Seen in the running app: when the focus rests on the parent link, its peek opens after a delay, and Tab then goes to "Copy change id" and "Select parent". ⇧Tab from the control after the link lands on the link, because the peek is closed at that moment; the next ⇧Tab goes on to the control before it. The peek's code is unchanged by this run. Opening the peek at once on ⇧Tab would add two stops that a quick walk forward does not have, so which of the two is right is a decision for Ralph.
    location: >-
      app/lib/src/features/graph/graph_inspector.dart:4032
    severity: low
    resolved: >-
      2026-12-08 — decided (Ralph): it stays as it is; ⇧Tab does not open the peek at once.
  - summary: >-
      ⇧Tab from a panel's resize edge into a long list that is not scrolled to its end lands on the last row that is built, not on the last row of the list.
    evidence: |-
      From reading the code, not reproduced: the lists are built lazily (`ListView.builder`), so rows far below the visible part have no focus node yet. After a full walk forward the list is at its end and the way back is complete; the gap shows only when the focus reaches the edge another way. The baseline has the same lists and the same gap.
    location: >-
      app/lib/src/features/undo_timeline/undo_timeline_rail_item.dart:214
    severity: low
    resolved: >-
      2026-12-08 — fixed (plan-14-60-closing-run, commit 75d2b98a): ⇧Tab into a list moves it to its end first and
      focuses the last button there.
---

<intent-contract>

## Intent

**Traces:** R6, R19

**Problem:** In the project window, Tab does not follow what the eye sees. The inspector's resize edge comes before the inspector's controls; the panel's edge comes before the panel's controls once the pin switched to another item; the "Working copy" pill comes between two stops of the inspector; a row that came or moved in an open list is reached after all others, and the list jumps back for it.

**Approach:** Each island sorts its stops by their place in the widget tree, its resize edge last, and the shell puts the pill after all islands. ⇧Tab visits the same stops in the opposite order, the buttons a row shows only while it has focus included.

## Boundaries & Constraints

**Always:**

- The resize edge of a pinned panel and of the open inspector comes right after that island's own controls (R6), also after the island was closed and opened again, after the pin switched to another item and after its content changed.
- The pill comes after the inspector's resize edge (Ralph, 2026-12-07) (R19).
- The order of the islands among each other, the paint order of the shell's layers, every position and size, and the arrow keys stay as they are.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**

- No change to F6 and its regions (the toast keeps its place in the order), to what ↩ and Space do, to which controls are Tab stops, or to the Projects and Settings windows (so no change in `packages/zanshin_ui`).
- No `FocusTraversalOrder` around the shell's slots: it is inherited and leaks into the ordered group of the inspector's parent link. No hidden (`Offstage`) row buttons: the arrow keys would find them.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R6 | Inspector | Inspector open, at its default width and wide (files beside the diff), Tab | Header, title, actions, files header, files, divider, diff header, diff, then `inspector-edge` | No error expected |
| R6 | Inspector opened again | Inspector closed and opened, or another change selected | Same order, edge last | No error expected |
| R6 | Panel | Panel pinned; then the pin switched to another rail item; then unpinned and pinned | `panel-close` and the panel's controls, then `panel-edge` | No error expected |
| R6 | A gap row of the unified diff | Row with arrows left and "Show all" right | Arrows, then "Show all", as on screen | No error expected |
| R19 | Pill | Pill shown, inspector open | Pill right after `inspector-edge` | No error expected |
| R19 | Timeline | Open timeline; an operation lands; Tab | Rows 0, 1, 2, … in list order, each row followed by its buttons, then the edge; the list never scrolls back | No error expected |
| R19 | Bookmarks, Tags, Notifications | Open list; a row comes, changes or moves; Tab | Rows in list order, each followed by its buttons, then the edge | No error expected |
| R6 | Backwards | ⇧Tab over each walk above | The same stops in the opposite order | No error expected |

</intent-contract>

## Code Map

Causes, each reproduced in a widget test that presses Tab on the baseline:

- **Inspector edge, pill.** The window sorts by `ReadingOrderTraversalPolicy` and nothing groups the inspector. The tall edge is leftmost in the first band, so it comes before `inspector-change-id`. The pill's band overlaps the inspector's and lies further left, so it comes between `inspector-diff-options` and the diff. For the same reason, in a wide inspector `inspector-file-list` comes after the file checkboxes below it.
- **Panel edge.** `ShellPanels` sorts by `WidgetOrderTraversalPolicy`, which in fact keeps the order the focus nodes were attached in. When the pin switches, the new panel's nodes attach after the edge's: `[panel-edge, panel-close, …]`.
- **Timeline row.** Same policy: an operation lands, the former newest row gets its operation's key, mounts anew and is attached last: `[… show-0, restore-2, …, show-5, restore-1, show-1, panel-edge]`.
- **⇧Tab over rows.** A row's buttons mount only while the row is hovered or focused, so on the way back every row is one stop: `[panel-edge, row, row, row, …]`.

Files:

- `app/lib/src/features/shell/shell_panels.dart` -- `ShellPanels.build`, the `FocusTraversalGroup` around panel, edge and flyout.
- `app/lib/src/features/shell/floating_shell.dart` -- `_FloatingShellState.build` (the `escape` `Focus`), `_ShellView` (owns `inspectorFocus`, `bottomFocus`, `pillFocus`), `_Chrome`, `_InspectorSlot`, `_InspectorEdge`. The class comment says the inspector's edge "lives here as a sibling"; keep it true. `_RailSlot` stays.
- `app/lib/src/features/graph/inspector_diff_hunk.dart` -- `_UnifiedGapRow`: its `Stack` holds the text's button before the arrows and the fold checkbox, because their opaque backing paints over the band. In tree order "Show all" would come first. `_SideGapBand` is in order.
- `app/lib/src/features/graph/graph_inspector.dart` -- read only. The parent link (~4032) is an ordered group of its own.
- `app/lib/src/features/undo_timeline/undo_timeline_rail_item.dart`, `app/lib/src/features/bookmarks/{list_rail_item,bookmark_row_tile}.dart`, `app/lib/src/features/notifications/notifications_rail_item.dart` -- read only: the rows and their identifiers (`undo-timeline-row-N`, `undo-timeline-restore-N`, `undo-timeline-show-N`, `bookmark-row-N`, `tag-row-N`, `notification-N`).
- Tests to extend: `app/test/features/shell/floating_shell_test.dart` (`_Rig`), `app/test/features/shell/pinned_panel_test.dart` (~648, its local `focused()` reads the nearest `ZsControl` identifier), the three rail-item tests (the timeline's shell pump ~794, `withShell` in `list_rail_item_test.dart`, `_Rig` in `notifications_rail_item_test.dart`), `app/test/widgetbook/catalogue_smoke_test.dart` (`graph/floating-shell/controls` is the real shell with the real inspector, diff and pill). Fakes: `FakeTimelineSource.operations` and `emit(OpHeadsChangedEvent(0, <String>[]))`, `FakeBookmarkListSource`, `ShellToasts`.

## Tasks & Acceptance

**Execution:**
- [x] `app/test/helpers/` -- one shared helper that presses Tab or ⇧Tab n times (two pumps after each) and returns the focused controls' identifiers; `pinned_panel_test.dart` uses it instead of its local one -- five test files need it.
- [x] `app/test/features/shell/`, `undo_timeline/`, `bookmarks/`, `notifications/`, `app/test/widgetbook/` -- one walk per matrix row, forwards and backwards, over the real `FloatingShell`; run red on the baseline first -- the witnesses.
- [x] `app/lib/src/features/shell/island_traversal_policy.dart` -- new `IslandTraversalPolicy` and the mixin `RevealedControlsTraversal`, see Design Notes.
- [x] `app/lib/src/features/shell/shell_panels.dart` -- take `IslandTraversalPolicy`.
- [x] `app/lib/src/features/shell/floating_shell.dart` -- inspector and edge in one traversal group; the shell's own policy with the pill last.
- [x] `app/lib/src/features/graph/inspector_diff_hunk.dart` -- a `FocusTraversalGroup` (its default policy reads left to right) inside `_UnifiedGapRow`'s `_NoSelect`.
- [x] `_bmad-output/implementation-artifacts/design_system/components/actions/AtPill.prompt.md` -- the Keyboard line says where the pill comes; one dated line in the change list of `design_system/readme.md` in the style of its 2026-12-07 entries ("No component or token change; not yet published to the DS artifact.").

**Acceptance Criteria:**
- R6: WHEN focus goes through a pinned panel or an open inspector with Tab, the system shall visit the island's controls in their order on screen and then its resize edge.
- R19: WHILE the pill is shown and the inspector is open, the system shall visit the pill after the inspector's resize edge.
- R19: WHEN a row of an open timeline, Bookmarks, Tags or Notifications list came, changed or moved, the system shall reach each row in its place in the list and shall not scroll the list back.
- R6: WHEN ⇧Tab is pressed, the system shall visit the stops of each of these walks in the opposite order.
- WHILE a toast shows, WHEN F6 is pressed, the system shall do what it did before.

## Implementation Notes

- Built as the Design Notes say. `_InspectorSlot` now takes the shell and works out `open` and `aside` itself; `_InspectorEdge` is its child.
- `tab_walk.dart` returns null while the focus is on no Tab stop (the shell's own focus lies around every row).
- One test beyond the matrix: ⇧Tab from the top bar into the flyout. The flyout has no edge, so this is the walk that needs the mixin on the shell's policy.
- The rail's group keeps `WidgetOrderTraversalPolicy` (`_RailSlot` stays). So ⇧Tab from the first rail button straight into the flyout would skip the last row's buttons. This happens only when the top bar has no Tab stop.
- The toast: its place relative to the inspector changed for a Tab pressed after F6. Before, the toast came between two stops of the inspector or after its last one, depending on their height. Now that the inspector is one group, the toast comes before it. F6 itself and the toast's buttons (no Tab stops until F6) are unchanged.
- The timeline: when Tab leaves the last row for the edge, the row hides its buttons and gets lower, so a list scrolled to its end moves with that end. No row is reached by scrolling back.

## Plan Change Log

## Review Triage Log

### 2026-12-08 — Review pass
- verdicts: 32 findings — high 0, medium 3, low 23, false 6, maybe-false 0
- findings:
  - Blind Hunter
    - `[low]` `[reject]` `ShellPanels` makes a new policy on each build, so the arrow keys' history is lost there — true, but the baseline did the same; keeping it needs a new constructor parameter.
    - `[low]` `[reject]` The arrow keys' history is split across the shell's and the inspector's policy — true from reading the code; it matters only when an arrow key crosses the border of a group, and then the geometry decides. A shared history needs more code than the effect is worth.
    - `[low]` `[patch]` The readme promises that ⇧Tab visits all stops of the way forward, which is not true for the parent link's peek — the sentence now names the exception; the behaviour itself is deferred.
    - `[false]` `[reject]` The rail keeps the old policy, so a row's buttons are skipped and later rail items come last — needs a top bar without a Tab stop, or rail items added after the first build; the app always has the project capsule and adds its rail items together.
    - `[low]` `[reject]` The toast's place relative to the inspector changed for a Tab pressed after F6 — follows from making the inspector one group; F6 and its regions are unchanged. Recorded in the Implementation Notes.
    - `[low]` `[reject]` The catalogue walk has repeated identifiers, so swapped rows of one kind would not show — the order of rows is proven by the list walks with numbered identifiers; new identifiers in production code only for this test are not worth it.
    - `[medium]` `[patch]` Only one state of the inspector is walked under the new order — grouped with the composer finding below: all Tab tests of `graph_inspector_test.dart` now run under `IslandTraversalPolicy`. Side-by-side rows and the fold checkbox still have no walk of their own.
    - `[low]` `[patch]` Nothing tells the author of a slot that its controls must be listed in screen order — added to "What a slot must bring" in the doc of `FloatingShell`.
    - `[low]` `[reject]` No test for the guard "the focus has left the node since" in `_focusLastControl` — needs a focus change between a key and the next frame; unlikely in use, and the guard is one condition.
    - `[low]` `[patch]` ⇧Tab moves the focus twice, and no test checks the scroll offset on the way back — grouped with the first gap below: the timeline test now checks that each focused row button is in view.
    - `[low]` `[patch]` Comments in `floating_shell.dart` still describe the edge and the slots as before — corrected.
    - `[low]` `[patch]` The loop that tabs to a control is written twice, once without an assertion — now `tabTo` in `tab_walk.dart`, with the assertion.
    - `[low]` `[patch]` No test shows the order of all islands with the pill — the island walk now includes the pill.
  - Edge Case Hunter
    - `[low]` `[reject]` A second ⇧Tab before the next frame skips a row's buttons — true; Tab forward has the same limit, because the buttons mount with the next frame in both directions.
    - `[low]` `[defer]` ⇧Tab from the edge into a lazy list that is not at its end lands on the last built row — not caused by this change.
    - `[low]` `[reject]` `ShellPanels` makes a new policy on each build — as the first Blind Hunter row.
    - `[low]` `[patch]` In a narrow window the stale notice can come between the inspector's edge and the pill, against "right after" in `AtPill.prompt.md` — the line now says "after every island and its resize edge, the open inspector's included".
    - `[low]` `[defer]` ⇧Tab onto the parent link skips the buttons of its peek — the peek's code is unchanged; which behaviour is right is open.
    - `[false]` `[reject]` ⇧Tab from the rail into the flyout skips the last row's buttons — needs a top bar without a Tab stop, which the app does not have.
  - Verification Gap
    - `[low]` `[patch]` No test shows that the button focused by ⇧Tab is on screen — the timeline test checks it at each row button on the way back.
    - `[low]` `[patch]` No test shows that the arrow keys' way back survives a rebuild — new test "↓ and ↑ in the inspector return to the control they came from, also after the shell rebuilt".
    - `[medium]` `[patch]` The inspector's Tab tests, the composer's included, run under another policy than the window uses — `pump` in `graph_inspector_test.dart` wraps the body in a group with `IslandTraversalPolicy`; all pass.
    - `[false]` `[reject]` Other: the plan's `deferred` list is empty although the notes point to it — about the plan file, names no defect in the code; the list is filled by this pass.
    - `[low]` `[reject]` Other: the arrow keys' history is split across policies — as the second Blind Hunter row.
    - `[low]` `[reject]` Other: `ShellPanels` makes a new policy on each build — as the first Blind Hunter row.
  - Intent Alignment
    - `[false]` `[reject]` The walks in the running app are not visible in the diff — they were done; see the verification notes.
    - `[false]` `[reject]` The causes are not named in the diff — they are in the Code Map, each reproduced on the baseline.
    - `[low]` `[defer]` ⇧Tab and the parent link's peek — as the Edge Case Hunter row.
    - `[low]` `[reject]` ⇧Tab reaches a row's button one frame after the row — as the first Edge Case Hunter row.
    - `[medium]` `[patch]` Other states of the inspector are not exercised — as the Blind Hunter row on the one walked state.
    - `[low]` `[patch]` "Right after the inspector's edge" holds only without a stop in between — as the Edge Case Hunter row on the stale notice.
    - `[false]` `[reject]` The change goes beyond the intent with the gap row's group and the flyout walk — no defect: the group keeps the order on screen that the intent asks for, and the walk is a test.

## Design Notes

A prototype of this design passed the walks and all 2766 tests of the touched areas.

**Tree order.** `IslandTraversalPolicy extends WidgetOrderTraversalPolicy with RevealedControlsTraversal` overrides `sortDescendants`: collect each node's element and its ancestors, walk the tree from `WidgetsBinding.instance.rootElement!` with `visitChildren` into the collected elements only, number them, and sort the nodes by number with `mergeSort` (no node gets lost when two share an element). A lazy list visits its children by index.

**The way back.** `RevealedControlsTraversal on FocusTraversalPolicy` overrides `previous`: after `super.previous`, `FocusManager.instance.applyFocusChangesIfNeeded()`; if the now focused node has no `traversalDescendants`, look again after the next frame, and if it still has the primary focus, focus the last one it has then. A node that already has some was reached from one of them. The row buttons are Tab stops today on the way forward, so this adds no stop.

**Inspector slot.** One `Positioned` as wide as the inspector plus `resizeHitOut` holds the group and a `Stack` of the inspector (right-aligned, as wide as before) and the edge (left 0, `radiusPanel` from top and bottom). A full-window group would change the inspector's place among the islands. The edge stays outside `inspectorFocus`.

**Pill last.** A `ReadingOrderTraversalPolicy` subclass with the mixin, in a `FocusTraversalGroup` around the shell's `escape` `Focus`: `super.sortDescendants`, then the descendants of `pillFocus` moved to the end. Not of `bottomFocus`: the toast keeps its place.

Keep both policies of the shell in `_ShellView`, so a rebuild does not drop the arrow keys' history.

## Verification

**Commands:**
- `cargo make test-app test/features/shell test/features/home test/features/bookmarks test/features/undo_timeline test/features/notifications test/features/graph test/widgetbook` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `dart format --output=none --set-exit-if-changed app` -- expected: 0 changed

**Manual checks (if no CLI):**
- In the running app: one Tab walk with the panel pinned and the inspector open, and one through the timeline after a fetch.

### Verification notes

Checks (2026-12-08):

- `cargo make test-app test/features/shell test/features/home test/features/bookmarks test/features/undo_timeline test/features/notifications test/features/graph test/widgetbook`: 2775 passed, 0 failed.
- `cargo make --allow-private test-dart-analyze`: 0 findings.
- `dart format --output=none --set-exit-if-changed app`: 0 changed.
- Catalogue on macOS with Marionette, `graph/floating-shell/controls`: from the last "Show all" of the diff, Tab went to the inspector's resize edge and then to the "Working copy" pill. The inspector, its shadow and the edge looked right; no comparison with a screenshot of the baseline.
- The running app (debug build, driven with Marionette, against a scratch home and a scratch repository with a local remote):
  - Timeline pinned, then a fetch: Tab went `panel-close`, `undo-timeline-undo`, `undo-timeline-show-0`, rows 1 to 18 in list order, each followed by its buttons, `panel-edge`. ⇧Tab visited the same stops in the opposite order.
  - Tags pinned and the inspector open on a change with three files: the bar, the rail, the bell, the inspector from `inspector-change-id` to the diff, `inspector-edge`, the graph, `panel-close`, `tag-filter`, `panel-edge`. ⇧Tab visited the same stops in the opposite order.
  - Found there: when focus rests on the inspector's parent link, its peek opens after a delay and Tab goes through its two buttons; ⇧Tab onto the link does not visit them. See `deferred`.
  - Synthetic Tab keys do nothing in a text field on macOS (the system's text input sends `insertTab:` there), so the walk left the two text fields with `nextFocus` / `previousFocus`.
- After the review patches, the same test paths in two runs: 1042 passed (all but `test/features/graph`) and 1734 passed (`test/features/graph`), 0 failed. `test-dart-analyze`: 0 findings. `dart format`: 0 changed. The running app was not walked again: after its walks, only comments changed in `app/lib`.
- The full quality gate was not run (gate rule).

Witnesses. All forward walks ran against the baseline's `app/lib` files:

- `pinned_panel_test.dart`, "Tab reaches the panel's own controls, then its edge; also after the pin switched …": Expected `['two-0', 'two-1', 'panel-edge']`, Actual `['two-0', 'two-1', 'rail-one']`.
- `floating_shell_test.dart`, "Tab goes through the inspector's controls to its edge, then to the @ pill; …": Expected `['first-1', 'first-2', 'inspector-edge', 'pill']`, Actual `['first-1', 'pill', 'first-2', 'rail-bookmarks']`. With only the pill's move taken back: at location [3] is `rail-bookmarks` instead of `pill`.
- `floating_shell_test.dart`, "Tab goes from island to island: …": at location [4] is `inspector-edge` instead of `inspector`.
- `undo_timeline_rail_item_test.dart`, "after an operation landed, Tab goes through the rows in list order, …": Expected `['undo-timeline-row-1']`, Actual `['undo-timeline-row-2']`.
- `notifications_rail_item_test.dart`, "after a message came and one moved to the top, …": at location [1] is `notification-fold-2` instead of `notification-fold-0`.
- `list_rail_item_test.dart`, "after a bookmark came, changed and moved, …" and the same for a tag: at location [1] is `bookmark-row-3` / `tag-row-3` instead of `ref-folder-folder/`.
- `catalogue_smoke_test.dart`, "graph/floating-shell/controls, the inspector at its default width: …": at location [20] is `graph.at-pill` instead of null (the code). "… at 900, files beside: …": at location [10] is `graph.at-pill` instead of `inspector-file-list`.
- The gap row, both catalogue tests with only the group in `_UnifiedGapRow` taken back: at location [22] is `inspector-unchanged-all` instead of `inspector-unchanged-down`.
- ⇧Tab, with only the step in `RevealedControlsTraversal.previous` taken back: at location [0] is `bookmark-row-4` instead of `bookmark-row-delete-4`, `tag-row-4` instead of `tag-row-delete-4`, `undo-timeline-row-30` instead of `undo-timeline-show-30`.
- `list_rail_item_test.dart`, "⇧Tab from the top bar into the flyout, …", with only the mixin on the shell's policy taken back: at location [0] is `bookmark-row-6` instead of `bookmark-row-delete-6`.
- Added by the review: the in-view check of the timeline walk, with a plain `requestFocus()` in `_focusLastControl`: "undo-timeline-show-30 is in view", Expected bottom 887.0, Actual 941.0.
- Added by the review: `floating_shell_test.dart`, "↓ and ↑ in the inspector return to the control they came from, also after the shell rebuilt", with the inspector's policy made on each build: Expected `left`, Actual `right`.

The island walk's failure above was seen before the review added the pill to it. The inspector tests that now run under `IslandTraversalPolicy` guard existing behaviour and were not seen failing.

## Auto Run Result

Status: built

**Summary.** Tab goes through a pinned panel and the open inspector in their order on screen, then to that island's resize edge, also after the island was opened again, the pin switched or the content changed. The "Working copy" pill comes after the inspector's edge. A row that came, changed or moved in the timeline, Bookmarks, Tags or Notifications is reached in its place, and the list does not jump back. ⇧Tab visits the same stops in the opposite order, a row's buttons included. F6, ↩ and Space, the set of Tab stops, and the Projects and Settings windows are unchanged.

**Files changed**

- `app/lib/src/features/shell/island_traversal_policy.dart` (new): the order by place in the widget tree, and the step of ⇧Tab into a row's buttons.
- `app/lib/src/features/shell/shell_panels.dart`: the panels use that order.
- `app/lib/src/features/shell/floating_shell.dart`: the inspector and its edge are one group; the shell puts the pill last.
- `app/lib/src/features/graph/inspector_diff_hunk.dart`: a gap row of the unified diff keeps its order on screen.
- `app/test/helpers/tab_walk.dart` (new) and tests in `shell`, `undo_timeline`, `bookmarks`, `notifications`, `graph` and `widgetbook`.
- `design_system/components/actions/AtPill.prompt.md` and `design_system/readme.md`: the new order; not published.

**Review.** 32 findings: 3 medium, 23 low, 6 false.

- Patched (1 medium entry, 8 low entries): the inspector's Tab tests run under the window's order (medium); the readme's ⇧Tab sentence; the pill's Keyboard line; the rule for slot authors; outdated comments; the shared `tabTo`; the pill in the island walk; the in-view check on the way back; the test for the arrow keys' way back.
- Deferred (2 low): the parent link's peek on ⇧Tab; ⇧Tab into a lazy list that is not at its end.
- Rejected, with the reason:
  - New policy per build in `ShellPanels` (three reports): the baseline did the same; a fix needs a new parameter.
  - Arrow-key history split across groups (two reports): matters only across a group's border, where the geometry decides.
  - The toast's place relative to the inspector after F6: follows from grouping the inspector; F6 is unchanged.
  - Repeated identifiers in the catalogue walk: the list walks prove the order of rows.
  - No test for the guard in `_focusLastControl`: needs a focus change between a key and the next frame.
  - A second ⇧Tab before the next frame skips a row's buttons (two reports): Tab forward has the same limit.
  - The rail keeps the old policy (two reports): false, the app's top bar always has a Tab stop and its rail items come together.
  - Empty `deferred` list, missing running-app walks, missing causes: false, all three are in this plan.
  - Beyond the intent (gap row, flyout walk): false, no defect.

**Follow-up review recommendation:** false. Patched entries: high 0, medium 1, low 8.

**Verification.** 2776 tests of the touched areas pass, the analyze step has 0 findings, the format check changes nothing. Two walks in the running app, forwards and backwards, before the review patches. See the verification notes.

**Residual risks.** The full quality gate was not run (gate rule). The side-by-side diff and the fold checkbox have no Tab walk of their own. A slot whose controls are not listed in screen order needs its own `FocusTraversalGroup`; only the doc of `FloatingShell` says so.
