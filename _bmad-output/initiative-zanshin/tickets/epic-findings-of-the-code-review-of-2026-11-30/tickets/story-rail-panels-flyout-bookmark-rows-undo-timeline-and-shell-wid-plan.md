---
title: 'Rail panels — flyout, bookmark rows, undo timeline and shell widths'
type: bugfix
ticket: '19'
created: '2026-12-06'
status: done
baseline_revision: 'e7b589439ac5923503771d5d074532c416da2e68'
route: full
route_source: auto
risk: medium
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment, witness-audit]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - _bmad-output/project-context.md
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-rail-panels-flyout-bookmark-rows-undo-timeline-and-shell-wid.md
warnings: [oversized]
deferred:
  - summary: >-
      Check for Ralph after the loop (the story is [UI]): in the running app at 1000 px with the inspector open, the
      Bookmarks flyout with a row's right-click menu and the rename sheet beside the row (the flyout stays); a ref row
      with the `*` mark ("differs from origin" in VoiceOver); an older Undo Timeline row reached by Tab, with the hover
      fill and the 2 px focus ring, none in an inactive window.
    evidence: |-
      Widget witnesses in app/test/features/bookmarks/list_rail_item_test.dart (flyout, `*`, row menu by key) and
      app/test/features/undo_timeline/undo_timeline_rail_item_test.dart (focus ring) drive the real panels. This
      unattended run may start no backgrounded process (no flutter run, no Marionette).
    resolved: >-
      2026-12-07 — checked in the running app (Claude, Marionette): the flyout stays, the * rows and the older
      timeline row's fill and ring are right, none in an inactive window. VoiceOver was not used. Seen with it: the
      Working copy pill lies over the flyout at 1000 px; reported to Ralph.
  - summary: >-
      The delete sheet (Delete… of a bookmark or tag with a tracked remote) opened from the flyout: a tap in the sheet
      closes the flyout behind it. The sheet is hosted above the graph, not inside the flyout, so it does not inherit
      the flyout's tap group. Left as the plan says, not widened here.
    evidence: |-
      By reading the code, not reproduced by a test: `RefDeleteHost` (app/lib/src/features/bookmarks/ref_delete_flow.dart)
      shows the sheet through an OverlayPortal at its own place in the tree, `project_graph_host.dart:92`, outside
      `_Flyout`'s `ZsOverlayTapGroup` (app/lib/src/features/shell/shell_panels.dart). The new `ZsOverlayTapRegion` finds
      no group there, so a tap in the sheet is outside the rail group and `closeFlyout` runs. A fix could give the host
      the rail group, or put the sheet's host inside the shell.
    resolved: >-
      2026-12-06 — fixed (plan-14-19-closing-run, commit 44cc423b): the graph slot gets the rail group; the delete sheet is a tap region of it.
  - summary: >-
      Question for Ralph: keep Undo's root-parent guard? Undo is disabled with "Undoing it would restore the root
      operation" when the undo target's parent is the root operation, but jj allows restoring to the root. This run kept the
      guard (the Boundaries keep the disabled reasons) and only applies it to the right target, now read by id when it
      lies beyond the loaded page. Proposal: keep it, since restoring to the empty root is rarely meant.
    evidence: |-
      `UndoTimelineModel.headOnRoot` (app/lib/src/features/undo_timeline/undo_timeline_model.dart); witness "an undo head
      whose target lies beyond the page: the target and its parent are read once by id" in
      app/test/features/undo_timeline/undo_timeline_model_test.dart.
    resolved: >-
      2026-12-06 — decided (Ralph): keep the root-parent guard.
  - summary: >-
      Undo's tooltip shows only "jj undo", so "Undo's tooltip names X" (criterion 19) is checked through the operation
      Undo passes to the runner, not through the tooltip text; the tooltips must not change in this story.
    evidence: |-
      Witness "a CLI undo whose target lies beyond the 50 loaded rows: Undo names that target, read by id" in
      app/test/features/undo_timeline/undo_timeline_rail_item_test.dart reads `FakeTimelineActions.undone`.
    resolved: >-
      2026-12-06 — record: how criterion 19 is checked; nothing to do.
  - summary: >-
      Redo's target beyond the loaded page still falls back to the head: a head `redo: restore to operation X` with X
      (or the undo it follows) beyond the 50 loaded rows names the wrong operation in Redo, or leaves Redo disabled.
    evidence: |-
      Review of 2026-12-06 (blind hunter, edge-case hunter). Pre-existing; P10 names only Undo, so the read by id covers
      undo heads only (`_readBeyondPage` returns unless the head starts with the undo prefix). The fix would read the
      redo target and its parent the same way.
    location: >-
      app/lib/src/features/undo_timeline/undo_timeline_model.dart (redoTarget, _readBeyondPage)
    severity: low
    resolved: >-
      2026-12-06 — fixed (plan-14-19-closing-run, commit e33ca3e1): redo targets beyond the page are read by id along jj redo's chain.
---

<intent-contract>

## Intent

**Traces:** R19

**Problem:** Nine findings in the rail panels (report §10.3, §12): menus and popovers opened from the flyout close it (D7); a local bookmark with two tracked remotes, or a ref without distances, reads "diverged" (D8, T27); a landing operation rebuilds every Undo Timeline row and drops the focus (D9); Back from Show changes loses the scroll offset and the row (D12, T28); a bookmark row's menu and verbs are pointer-only (D13); an older operation row shows no focus (D14) and hides Show changes from VoiceOver (P8); a confirmed delete or rename that cannot run is silent (D15); a later read error keeps the stale notice (P2); Undo is named from the wrong operation when its target is beyond the loaded page (P10); the stand-ins hide D7, D9 and D15 (T40–T42).

**Approach:** The story file (in `context:`) is the spec: criteria 1–8 and 12–21 bind (9–11 moved to 14.47). Reproduce each finding with a widget or model test at the level of the defect, see it red, then fix it where the defect is. A finding that does not reproduce gets no fix and is named in `## Auto Run Result` with the reason.

## Boundaries & Constraints

**Always:**
- R19. Reproduce first; a non-reproducing finding gets no fix. A defect or result for later goes into frontmatter `deferred:` as a map with `summary` and `evidence`.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.
- Fixtures: where a test needs a graph layout whose key, change id and commit id differ, use `recordedFixtureLayout('real-shapes')` (14.24). Widths use the defaults, panel 300 and inspector 460; the flyout tests open the inspector (at 1000 px the panel collapses only with it, `shell_layout.dart:116-161`).
- New user-facing strings go through `app/lib/l10n/app_en.arb` (then `flutter gen-l10n` in `app/`); controllers hold no widget, `State` or `BuildContext`; new `///` docs on new public items; comments name no story, epic or finding id.

**Never:**
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.
- Not here: D10/D11 panel and inspector widths (14.47); splitting `operation_changes_model.dart` (14.13); the calm hold for the rail panels' menus and the hover that changes a timeline row's height (report §10.7).
- Do not change: a tap outside the flyout and the rail closes it; a bookmark row's state with one tracked remote; the delete and rename CLI flow (`only here`, `on push`, `now`); the disabled buttons' reasons and tooltips (decisions 16.39, 16.44), the root-parent guard of Undo included.
- No Rust, schema or FFI change; no publish to claude.ai; no `flutter run`, Marionette or backgrounded process in this unattended run (the visual check of the touched panels goes to `deferred:` for Ralph).

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R19-1 | Row menu in the flyout | 1000×900, inspector open, Bookmarks pinned → flyout with the real Bookmarks panel; secondary-tap local `main`, tap Rename…, pump 300 ms | flyout still shown; rename sheet beside the row | — |
| R19-2 | Rename in the flyout | that sheet: tap the field, type `trunk`, tap Rename | `jj bookmark rename main trunk` ran; flyout never closed | — |
| R19-3 | Operation view popovers | same window, Undo Timeline flyout, Show changes open; open "Hide files by name", tap its field, type a mask; or open the diff options menu, pick an entry | flyout stays; mask or option takes effect | — |
| R19-4 | Tap outside | flyout open, no menu open; tap the graph | flyout closes (unchanged) | — |
| R19-5 | Two tracked remotes | local `main` tracked on `origin` (synced) and `upstream` (remote behind by 2) | row mark `↑2`; label reads "ahead of upstream by 2" | — |
| R19-6 | No distances | tracked remote tag `v1@origin` ≠ local `v1`; local bookmark whose out-of-sync tracked remote has no distances (or zero both sides) | mark `*`, long state "differs from ‹remote›", never `↕`/"diverged"; T27's tag expectation changes to the new state | — |
| R19-7 | Undo keeps focus | 1440 px, focus on Undo; ↩; runner busy while it runs; new head lands with an op-heads event | focus on newest row's Undo throughout (disabled while busy); same for Redo | — |
| R19-8 | Restore keeps focus | focus on Restore of older op X; ↩; restore's op lands on top | focus on Restore of X's row, one row lower | — |
| R19-12 | Back from Show changes | log of ≥ 40 ops, scrolled down, Show changes of an older row; Esc, or tap Back | list at the same offset; focus on that row's Show changes button; T28 changes | — |
| R19-13 | Older row focus | Tab onto an older row | hover fill + 2 px `focusRing` ring inside its edge; no ring while `ZsAppearance.inactive` | — |
| R19-14 | Row menu by keyboard | focus on a bookmark or tag row (panel tree); context-menu key, or ⇧F10 | menu at the row, same entries as a secondary tap; Esc closes it, focus back on the row | — |
| R19-15 | Row verbs for VoiceOver | row not hovered, not focused | custom actions = enabled row verbs (New change here, Delete…, Track/Untrack, Rename… on a local bookmark) + Copy name, each running its menu entry; disabled verbs left out | — |
| R19-16 | Show changes for VoiceOver | older operation row, not hovered or focused | custom action "Show changes" opens that operation's changes | — |
| R19-17 | Confirm that cannot run | delete sheet of a tracked bookmark (and a tag), or the rename sheet, open; then another action starts (held runner) or the working copy turns stale; confirm | nothing runs; warn toast "nothing ran" with "Another action is running" or "Working copy is stale"; the sheet has closed | — |
| R19-18 | Error after stale | Undo Timeline and Bookmarks panel show "Working copy is stale"; the next read fails with a non-stale error | each shows that error; the stale notice is gone | — |
| R19-19 | Undo target beyond page | head = `undo: restore to operation <X>`, X not among the 50 loaded rows | Undo's tooltip names X (read by id); Undo disabled only for jj's refusal (target is root) or the kept root-parent guard | a failed read keeps the head fallback |
| R19-20 | Stand-ins | the panel tests | a flyout test mounts the real Bookmarks panel at 1000 px; `FakeTimelineActions` accepts a verb, is busy while it runs, lands an operation with an op-heads event; `RecordingGraphActions` can be held busy and released | — |
| R19-21 | Restore guard | pointer resting on an older row's Restore; an op lands, rows move down by one; click within 500 ms | no restore (and no Undo/Redo at the top); a click after 500 ms, or after the pointer moved, runs Restore of the row under the pointer | — |

</intent-contract>

## Code Map

Paths under `app/` unless they start with `packages/`.

- `lib/src/features/shell/shell_panels.dart:169-213` -- `_Flyout`: `TapRegion(groupId: railGroup, onTapOutside: closeFlyout)` around `BackdropGroup > ShellPanelMotion > PinnedPanel`. Every overlay a panel body opens lives in the root overlay under its own group or none, so a tap in it is "outside" (D7). `railGroup` is created at `floating_shell.dart:254-255`; the rail joins it at :712-713. No parent-tap-group mechanism exists anywhere.
- Overlays opened from a panel body (D7): `packages/zanshin_ui/lib/src/controls/zs_menu_anchor.dart:419-433` (`RawMenuAnchor` + `TapRegion(groupId: info.tapRegionGroupId, onTapOutside: …)`; submenus join it, `zs_menu_panel.dart:843-849`); `zs_select.dart:664-672`; the text field context menu `zs_text_field.dart:276` (`TextFieldTapRegion`); app: `lib/src/features/graph/graph_ref_popover.dart:177-178` (the rename `GraphNameSheet`'s popover, `TapRegion` without group, closes on outside tap), `lib/src/features/graph/file_masks_anchor.dart:64-76` ("Hide files by name"). The diff options menu is a `ZsMenuAnchor` inside `InspectorDiffView` (`operation_changes_model.dart:1256-1277`, `optionsMenu: model.diffOptions`). Overlays built through `OverlayPortal`/`RawMenuAnchor` keep the anchor's inherited widgets.
- `lib/src/features/bookmarks/list_model.dart` -- `BookmarkRowState` (:483-516); `bookmarkRowState` (:722, `@visibleForTesting`) → `_localRowState` (:754-780: no target → deleted, conflicted, divergent, no tracked remote → local, `bookmark.synced` → synced, first tracked remote without target → notPushed, else `_arrows(up: remote.behind, down: remote.ahead)`), `_remoteRowState` (:783-806), `_arrows` (:735-749: anything not clearly ahead/behind is `diverged`, both-null included). Tags never carry distances (`tagRow` :470-480). `_read` (:241-275): a non-stale error leaves `_stale` set (P2).
- `packages/zanshin_core/lib/src/ffi/bookmark.dart:175-193` -- `RemoteBookmark.ahead/behind` are `RefDistance?` (`lower`, `upper` null = unbounded); read-only.
- `lib/src/features/bookmarks/bookmark_row_tile.dart` -- `_RowBody` semantics (:216-247, label `bookmarksRow(display, bookmarkStateLong(...))`, no custom actions); `_RowMenu` (:252-291, `ZsMenuAnchor` opened by `onSecondaryTapUp`, `rename` at :270-275 passes the row's global rect); `_RowTileController` (:294-, `rowMenu`, `key()` :301 → `rowActivateKey`); `bookmarkStateShort` (:313-324), `bookmarkStateLong` (:326-342), `_RowBox` `Focus` (:439-446), `_RowState` mark colours (:533-557), `_runAction` (:560-569), `_rowMenu` entries (:572-610), `_reason` (:613-620: `graph.actionsEnabled ? null : stale ? staleTitle : bookmarksBusy`), `_RowButtons` (:624-668).
- Prior art for D13: `lib/src/features/graph/graph_inspector.dart:4742-4770` `_MenuTabStop` (shortcuts `SingleActivator(contextMenu)` and `SingleActivator(f10, shift: true)` → `menu.open`, `Semantics(customSemanticsActions: {cardShowMenu: menu.open})`); `graph_view.dart:339-354`; `render_graph_card.dart:463-474`. `ZsMenuController.open({Offset? position})` at `zs_menu_anchor.dart:300`.
- `lib/src/features/bookmarks/list_rail_item.dart` -- `_BookmarkListPanelController.confirm` (:319-324) ignores `graph.run`'s result (D15); rename overlay in the root overlay (:156-229). `_notes` (:351-363) shows stale and the failed read together.
- `lib/src/features/bookmarks/ref_delete_flow.dart:50-61` -- `run`/`confirm` drop the `GraphActionDisabled` the runner returns while busy or stale (`graph_view_model.dart:747-748`). `RefDeleteFlow` is created at `lib/src/features/home/project_scope.dart:344`; the list models at :347-367 (no toasts). `ShellToasts` reaches project code only through DI: `ProjectComponent.create(repo, root, ShellToasts toasts)` (:399).
- `lib/src/features/graph/graph_toasts.dart:327-346` -- `_guarded`: the warn toast "nothing undone" (`ShellToastEntry(tone: warn, build: ZsToast(tone: warn, message: …, identifier: 'graph-toast'))`) to mirror for D15. `GraphDisabledReason` at `graph_actions.dart:907`. ARB: `bookmarksBusy` "Another action is running" (:1715), `staleTitle` "Working copy is stale" (:292).
- `lib/src/features/undo_timeline/undo_timeline_rail_item.dart` -- `_UndoTimelinePanelState.build` swaps the list for the changes view (:156-172, D12); `_OperationList` keys rows by operation id with no `findChildIndexCallback` (:197-216, D9); `_UndoTimelinePanelController.back` focuses the list (:240-250, T28); `_OperationRow` row `Focus` (:332-340) and `_OperationRowBody` fill without ring (:368-375, D14); `_OperationSummary` custom actions only Restore (:410-420, P8); `_OperationButtons`/`_undoRedo`/`_Action` (:525-651; `ZsButton` takes a `focusNode`, `zs_button.dart:44-57`).
- `lib/src/features/undo_timeline/undo_timeline_model.dart` -- `_read` (:144-184, P2 at :157-164); `undoTarget`/`headOnRoot`/`_restoredBy`/`_byId` (:69-128): a target outside the page falls back to the head (P10). `UndoTimelineSource` (:188-194) and `RepoUndoTimelineSource` (:197-208).
- `packages/zanshin_core/lib/src/worker/repo_handle.dart:713` -- `opShow({String? operation, String? showChangesIn})` → `OpShow.operation` (`ffi/operation.dart:347-352`); the only read of one operation by id. Pass `showChangesIn: 'none()'` to keep its diff empty.
- `lib/src/features/undo_timeline/operation_changes_model.dart` -- `OperationChangesView` (:764-801: `Focus(autofocus)`, Esc → `onBack`), Back button (:998-1003), `ListView(primary: true)` (:892-899; the list and the view share the panel's `PrimaryScrollController`, so the list cannot stay mounted beside the view), masks anchor (:1212-1224), `diffOptions` (:87).
- `packages/zanshin_ui/lib/src/controls/zs_control_core.dart:39-41, :269-276, :390-, :582` -- a focused control keeps its focus while disabled (14.6); D9's criteria 7–8 rest on it. Read-only.
- jj CLI `cli/src/commands/undo.rs` @ v0.48.0: a head `undo: restore to operation <hex>` loads that operation at any depth; refuses "Cannot undo root operation" (target has no parent) and "Cannot undo a merge operation"; restoring to the root is allowed — Zanshin's root-parent guard (`undoTimelineRootParent`) is its own and stays (Boundaries).
- Tests and stand-ins: `test/helpers/shell_host.dart` (`shellHost`, `useShellWindow`, `demoRailItems` :52-69 plain text, T40); `test/features/shell/pinned_panel_test.dart` (:193 the flyout closes on Esc and outside tap; `_Rig` :350-395 with `inspector:`); `test/helpers/fake_bookmark_list.dart` (`RecordingGraphActions` :180-218 answers at once, no gate — T42; `BookmarkRig` :131-176 wires a real `GraphViewModel`, `RefDeleteFlow`, `ListModel`; `localRow`/`remoteRow` :84-96; a gate pattern to copy: `test/features/graph/graph_view_model_test.dart:2050` `_Actions`); `test/features/bookmarks/list_model_test.dart:524-533` (T27: `moved` tag expects `diverged`) and :75-104; `test/features/bookmarks/list_rail_item_test.dart` (`withPanel` :40-78, `withShell` :81-106 at 1440); `test/helpers/fake_undo_timeline.dart` (`FakeTimelineSource` :62-, `operations`, `emit`, `gate`, `refuse`; `FakeTimelineActions` :356- returns `GraphActionDisabled(busy)` for every verb and never notifies — T41); `test/features/undo_timeline/undo_timeline_rail_item_test.dart` (`withTimeline` :52, row focus inline :311-316, `_button` :461); `test/features/undo_timeline/operation_changes_model_test.dart:545-553` (T28 expects `'undo timeline list'`; `withView` :48 with 3 operations); `test/features/undo_timeline/undo_timeline_model_test.dart:155-156` pins the head fallback (P10, changes).

## Tasks & Acceptance

**Execution:**
- [x] `test/helpers/fake_bookmark_list.dart`, `test/helpers/fake_undo_timeline.dart` -- T42: `RecordingGraphActions` can hold a run on a gate and release it (default unchanged: answers at once). T41: `FakeTimelineActions` takes the `FakeTimelineSource`; a verb records as now, is busy (`actionsEnabled` false, notifies) while an optional gate holds, then appends an operation to the source, emits `OpHeadsChangedEvent`, goes idle and returns `GraphActionDone` -- the real runner's order (`graph_view_model.dart:740-778`); adapt existing users.
- [x] Witnesses first, run red: D7 (criteria 1–3, real Bookmarks and Undo Timeline panels in `FloatingShell` at 1000×900 with the inspector, T40), D8 (`bookmarkRowState` with synced `origin` + behind `upstream`; the row's mark and semantics label; T27's change), D9 (criteria 7, 8), D12 (T28 changed, ≥ 40 ops, scrolled), D14, D13 (keys and custom actions), P8, D15 (held runner and stale; bookmark, tag, rename), P2 (both models, and both panels' notes), P10 (model; plus `RepoUndoTimelineSource`'s read by id against a real worker on a fixture repo), criterion 21 (pointer resting, fake async).
- [x] `packages/zanshin_ui/lib/src/controls/zs_overlay_tap_group.dart` (new, exported from `zanshin_ui.dart`) -- an inherited widget carrying an optional tap-region group, and a helper that wraps an overlay's content in `TapRegion(groupId: that group)` when one is inherited -- D7: an overlay opened inside the flyout counts as inside the rail group.
- [x] `zs_menu_anchor.dart`, `zs_select.dart`, `zs_text_field.dart` (context menu); app `graph_ref_popover.dart`, `file_masks_anchor.dart` -- wrap the overlay content with that helper, keeping each overlay's own region and `onTapOutside` -- D7.
- [x] `lib/src/features/shell/shell_panels.dart` -- the flyout provides `railGroup` as the inherited group around its panel -- D7.
- [x] `lib/src/features/bookmarks/list_model.dart` -- compare a local row with the first tracked remote of its name that is not synced (none → synced); a new state `differs` when distances are zero or unknown on both sides (local and remote rows, tags included); `diverged` only when both sides are > 0; a non-stale read error clears `_stale` -- D8, P2.
- [x] `lib/src/features/bookmarks/bookmark_row_tile.dart` + ARB -- `differs`: short `*` in `textDim`, long `bookmarksStateDiffers` "differs from {remote}"; the row menu opens from the context-menu key and ⇧F10 at the row (Esc returns focus to the row); the row's verbs and Copy name as custom semantics actions built from the same list as the menu, enabled ones only -- D8, D13.
- [x] `lib/src/features/bookmarks/list_rail_item.dart`, `ref_delete_flow.dart`, `lib/src/features/graph/graph_toasts.dart`, `lib/src/features/home/project_scope.dart` + ARB -- a confirm (rename; delete of bookmark or tag) while `graph.actionsEnabled` is false runs nothing and shows a warn toast that nothing ran, with `bookmarksBusy` or `staleTitle` as the reason; one public toast builder in `graph_toasts.dart` beside `_guarded`; `ShellToasts` reaches the flow and the panel through `project_scope.dart` (optional parameters, null in tests that do not check toasts) -- D15.
- [x] `lib/src/features/undo_timeline/undo_timeline_rail_item.dart` -- (D9) the newest row has a stable key and older rows keep theirs across moves via `findChildIndexCallback`; (D12) Show changes records the opened operation and the list's offset; Back and Esc restore the offset after the frame and focus that row's Show changes button (a controller-owned `FocusNode` passed to it; the row shows its buttons until the focus arrives); (D14) an older row whose own node has the focus shows the hover fill and a 2 px `focusRing` border inside its edge, none while inactive; (P8) older rows add a "Show changes" custom action; (criterion 21) a guard that ignores Restore, Undo and Redo presses for 500 ms after the head operation changed while the pointer rested in the list, lifted by any pointer move.
- [x] `lib/src/features/undo_timeline/undo_timeline_model.dart` -- P2: a non-stale error clears `_stale`. P10: `UndoTimelineSource` gains a read of one operation by id (`RepoUndoTimelineSource`: `opShow(operation: id, showChangesIn: 'none()').operation`); when the head's undo target (and, for the guard, its parent) is not loaded, the model reads it once per head and notifies; `undoTarget`/`headOnRoot` use it; a failed read keeps today's fallback.
- [x] `_bmad-output/implementation-artifacts/design_system/` -- only if it lists the panel row's states: add `differs` (`*`, "differs from ‹remote›").

**Acceptance Criteria:**
- R19-AC1: WHEN the run ends, each finding that reproduced shall have a witness seen red before its fix, listed under Witnesses, and each that did not shall be named in `## Auto Run Result` with the reason.
- R19-AC2: WHEN the run ends, `deferred:` shall hold Ralph's visual check (flyout with row menu and rename sheet, the `*` mark, the older row's ring) and the delete sheet case below if it reproduces.

## Implementation Notes

- **D7.** `ZsOverlayTapGroup` is a plain `InheritedWidget`; `ZsOverlayTapRegion` (its own file, one widget per file) wraps an overlay's content. A text field's context menu is built in its overlay entry's own context, and Flutter captures the themes there, not at the field, so its region reads the group at the field (`from: state.context`). The flyout provides `railGroup` inside its own `TapRegion`.
- **D12.** The offset is read in the row through `Scrollable.maybeOf(context)`, not `PrimaryScrollController.maybeOf`: a `primary: true` list hides the primary controller from its children. Back gets the controller from the panel's `State` context. The Show changes `FocusNode` stays on the last shown operation's row, so a later rebuild does not drop the focus.
- **D13.** One entry list (`_menuOf`) feeds the right-click menu and VoiceOver's custom actions (enabled entries only). The row's key handler opens the menu on the context-menu key and ⇧F10; `ZsMenuController` gives focus back to the opener on Esc.
- **D15.** The confirm checks `graph.actionsEnabled` before it runs; the panel reaches the toasts through `model.deletes?.toasts`, the one optional parameter `project_scope.dart` fills. The inject components (`lib/main.inject.dart`, `test/helpers/test_component.inject.dart`) were regenerated with `dart run build_runner build`.
- **Criterion 21.** The guard lives in the panel controller: `follow(head)` (called by the list's build) arms a 500 ms `Timer` when the head changed while the pointer rests in the list; `onEnter`/`onExit`/`onHover` lift it; `press` runs Restore, Undo and Redo only while it is not armed.
- `graph_search_field_test.dart`'s `_GatedActions` declared its own `gate`; it now uses the one `RecordingGraphActions` gained (same order: it waits before it records).
- Review pass fixes (2026-12-06): the guard of criterion 21 holds only pointer clicks (a `Listener` marks the press, cleared in a microtask after the button's tap), so ↩, Space and VoiceOver run; `show()` resets the pointer state and the guard; a failed read beyond the page keeps nothing and clears `_beyondHead`, so the next read of the log retries; ⇧F10 needs exactly Shift (`SingleActivator.accepts`); the submenu overlay joins the surface's group; `FakeTimelineActions.redoLast` lands "redo: restore to operation <id>" with the undo head's parent; `FakeBookmarkListSource.error` takes any object; DS readme and `_ds_bundle.js` name `*` / `differs` (the chrome block's source hash was stale since `8b1da8a5`; now current).

## Plan Change Log

- D12: the design note's `PrimaryScrollController.maybeOf(context)` in `onPressed` reads null inside a `primary: true` list; the row reads `Scrollable.maybeOf(context)?.position.pixels` instead.
- D15: the toast builder `nothingRanToast` sits after `graphOutcomeEntry`, not beside `_guarded`: the analyzer's member ordering puts public functions before private ones.
- D7: the helper is a second widget, `ZsOverlayTapRegion`, in `zs_overlay_tap_region.dart` (the analyzer allows one public widget per file).

## Review Triage Log

### 2026-12-06 — Review pass
- verdicts: 39 findings — high 0, medium 9, low 21, false 4, maybe-false 5
- findings:
  - `[medium]` `[patch]` (verification-gap) the text field context menu's join of the flyout's tap group has no test — test added in `zs_overlay_tap_group_test.dart`, grouped and ungrouped, seen red with the wrap taken back.
  - `[medium]` `[patch]` (verification-gap) nothing checks that DI gives `RefDeleteFlow` the project's toasts — assertion added in `project_graph_host_test.dart`.
  - `[low]` `[patch]` (verification-gap) a non-FFI error after a stale read in `ListModel` is untested — the fake source can throw any object; case added to the P2 test.
  - `[medium]` `[patch]` (verification-gap, other) the 500 ms guard also drops keyboard and VoiceOver activations — guard limited to pointer clicks; VoiceOver Restore runs unguarded; keyboard witness added.
  - `[low]` `[defer]` (intent-alignment) criterion 19's "tooltip names the operation": Undo's tooltip never named an operation (`GraphUndo.command` is `jj undo`, pre-existing); the diff fixes the name passed to the runner — already in `deferred:` for Ralph.
  - `[low]` `[defer]` (intent-alignment) criterion 19's "disabled only where jj undo refuses" vs the kept root-parent guard — pre-existing Zanshin rule, Boundaries keep the reasons; question already in `deferred:`.
  - `[low]` `[reject]` (intent-alignment) D15 checks `actionsEnabled` instead of the run's result — `_execute` checks `_disabled` synchronously before its first await, so check and run see the same state; a jj refusal at a later step already gets the refusal toast. Fix would add a result path for no reachable case.
  - `[maybe-false]` `[defer]` (intent-alignment) the delete sheet opened from the flyout closes it — already in `deferred:`; settle with a flyout test that taps inside the delete sheet; medium if true (unverified).
  - `[medium]` `[patch]` (intent-alignment) the guard covers keyboard ↩ and VoiceOver — same as the verification-gap row above.
  - `[false]` `[reject]` (intent-alignment) criterion 7 is tested with the fake runner — criterion 20 names this stand-in, which now follows the runner's order (busy, land, op-heads event, idle).
  - `[low]` `[patch]` (intent-alignment) the local tag row's "differs from origin" is not asserted — assertion added.
  - `[low]` `[reject]` (intent-alignment) criteria 14/15 tested on bookmark rows only — tag rows run the same `_RowBody`/`key()` code; unlikely to diverge, the fix is extra tests only.
  - `[low]` `[reject]` (intent-alignment) the rename sheet's position beside the row is not asserted — the anchor rect code is unchanged by this story; extra assertion only.
  - `[low]` `[reject]` (intent-alignment) criteria 12/13 reach focus by `requestFocus`, not Tab — `shellHost` has no traversal shortcuts; the ring reads primary focus, however it arrived.
  - `[medium]` `[patch]` (blind) guard blocks keyboard and VoiceOver presses — same root cause as above; patched there.
  - `[medium]` `[patch]` (blind) `_inside` stays true after the list unmounts for Show changes — `MouseRegion.onExit` does not fire on unmount; `show()` now clears `_inside` and the guard.
  - `[low]` `[defer]` (blind) redo's target beyond the loaded page still falls back to the head — pre-existing; P10 names Undo only.
  - `[low]` `[patch]` (blind) a failed read by id is never retried for that head — `_beyondHead` reset on failure.
  - `[false]` `[reject]` (blind) a preview row swallows the context-menu key — preview rows set `canRequestFocus: tree` (false) and `key()` acts only with primary focus, so a preview row never gets the key.
  - `[low]` `[patch]` (blind) ⇧F10 also fires with ⌘/⌥/⌃ — exact-Shift check added.
  - `[low]` `[patch]` (blind) the DS `differs` state is only in `chrome.jsx` — readme glyph lists and the bundle's kit block (with its hash) updated; `BookmarkChip.jsx` is the card chip, outside this story.
  - `[low]` `[reject]` (blind) D15 copies the runner's refusal check — as the intent-alignment D15 row: same tick, no reachable divergence.
  - `[low]` `[reject]` (blind) rename reaches the toasts through the delete flow — both are wired in `project_scope.dart`, now asserted; a coupling with no failing caller today.
  - `[low]` `[reject]` (blind) Back restores a pixel offset, not the row — criterion 12 asks for the offset; operations landing while the view is open is rare, and the focus still goes to the row when it is built.
  - `[medium]` `[patch]` (blind) no witness for the text field context menu and select in a tap group — text field test added (see first row); `ZsSelect` opens in no rail panel today.
  - `[false]` `[reject]` (blind) the order among two out-of-sync remotes is undocumented — criterion 5 and the ticket say "the first tracked remote that is not in sync", which is what the code does, in jj's list order.
  - `[low]` `[reject]` (blind) `findChildIndexCallback` is O(n) per key — logs are paged by 50; no measured cost, a map adds code for nothing seen.
  - `[low]` `[patch]` (blind) `FakeTimelineActions.redoLast` lands a redo description without an id — now names the restored operation, as jj does.
  - `[false]` `[reject]` (blind) the jj version references are inconsistent — the pin is jj-lib 0.48.0 (project-context.md), so the Code Map's v0.48.0 is right; CLAUDE.md's v0.47.1 is stale, and untouched tag citations are out of the comment rule.
  - `[low]` `[reject]` (blind) some witnesses give failures by kind — a plan-file finding that names no code defect.
  - `[low]` `[reject]` (blind) a `Timer` used as a stopwatch — works under fake and real time; style only.
  - `[medium]` `[patch]` (edge) the guard drops keyboard/VoiceOver presses — patched with the rows above.
  - `[medium]` `[patch]` (edge) `_inside` stale on unmount — patched with the row above.
  - `[low]` `[reject]` (edge) focus on the newest row's Show changes is lost when an operation lands — needs Back onto the newest row and then a landing op; the fix needs the shown node to follow a row, more than a direct correction.
  - `[low]` `[patch]` (edge) a parent read failing after the target read stores a partial result — any failure now keeps no partial result.
  - `[maybe-false]` `[defer]` (edge) redo beyond the page — same as the blind redo row (pre-existing).
  - `[maybe-false]` `[patch]` (edge) a submenu opened in the flyout is outside its tap group — no reachable flyout menu has a submenu today; the wrap is a one-line correction, applied.
  - `[maybe-false]` `[reject]` (edge) a local bookmark with `synced` false but every tracked remote row synced reads synced — depends on whether jj's local `synced` counts the `git` mirror; would only be low. Settle by a colocated repo whose Git ref differs.
  - `[maybe-false]` `[patch]` (edge, claim) the plan's "a failed read keeps today's fallback" does not hold for a partial read — fixed with the partial-read row above.

### 2026-12-06 — Review pass (follow-up; lenses plus a witness audit of `## Verification` → Witnesses)
- verdicts: 44 findings — high 0, medium 1, low 30, false 7, maybe-false 6
- findings:
  - `[maybe-false]` `[defer]` (blind) the flyout's tap group misses the delete sheet and the push sheet — carried: the delete sheet is already in `deferred:`; the push sheet is opened by no rail-panel row (its verbs are New change here, Delete…, Track/Untrack, Rename…, Copy name), so that part does not reach the flyout.
  - `[low]` `[reject]` (blind) rename's "nothing ran" toast goes through `model.deletes?.toasts` — carried: both are wired in `project_scope.dart`, asserted; no failing caller.
  - `[false]` `[reject]` (blind) a rename that cannot run throws away the typed name — criterion 17 and Ralph's decision of 2026-12-05 say the sheet has already closed; the behaviour is the spec.
  - `[low]` `[reject]` (blind) "Nothing ran — {reason}" joins two strings — the same pattern as the existing `toastStaleUpdateFailed` "… — {reason}"; the app is English-only; two messages would add strings for no seen harm.
  - `[low]` `[defer]` (blind) redo's target beyond the page — carried: already in `deferred:`.
  - `[low]` `[reject]` (blind) Undo is enabled and names the head while the read by id is pending — the window is one `opShow` call; before this story Undo always named the head; closing it needs a pending state, more than a direct correction.
  - `[false]` `[reject]` (blind) only the first parent is read, but `headOnRoot` checks every parent — a target with two parents is a merge operation, which `jj undo` refuses ("Cannot undo a merge operation", `cli/src/commands/undo.rs`), so a root second parent never changes what Undo can do.
  - `[maybe-false]` `[reject]` (blind) a local bookmark with `synced` false and every tracked remote synced reads ✓ — carried: low at most; settle with a colocated repo whose Git ref differs.
  - `[low]` `[reject]` (blind) the 500 ms guard gives no feedback, and its `_clicking` flag relies on the tap firing in the same dispatch — "does nothing" is criterion 21's wording; `ZsButton` has no double-tap recognizer, so its tap fires on pointer up in that dispatch.
  - `[low]` `[reject]` (blind) `panel.follow` runs in `build` — the list rebuilds on every model notify while mounted, and `show()` resets the guard when it unmounts; style only.
  - `[false]` `[reject]` (blind) ⇧F10 or the context-menu key is swallowed on preview rows — carried: preview rows cannot take focus, and `key()` acts only with primary focus. The keys are the ones criterion 14 names.
  - `[low]` `[reject]` (blind) `_GatedActions` waits on the gate twice — test helper; a second await on a completed future is a no-op; it keeps its own order (wait, then record) on purpose.
  - `[low]` `[reject]` (blind) the target-id parsing repeats `_restoredBy`'s — two lines, style only.
  - `[low]` `[reject]` (blind) `back()` clears `returning` without a notify — `requestFocus` on a mounted node takes, and the focus change rebuilds the row; a miss needs the node unmounted between two frames.
  - `[low]` `[reject]` (blind) the DS kit's sample data has no `differs` row — sample data only; the state and glyph are in the kit and readme.
  - `[low]` `[defer]` (edge) redo beyond the page — carried, in `deferred:`.
  - `[false]` `[reject]` (edge) a merge target's root parent beyond the page — as the blind row: jj refuses a merge target.
  - `[low]` `[reject]` (edge) a target that can never be read is read again at every log read — only after the target was abandoned; one cheap `opShow` per read; the previous pass chose retry on purpose.
  - `[low]` `[reject]` (edge) rename toasts through the delete flow — carried.
  - `[maybe-false]` `[defer]` (edge) the delete sheet closes the flyout — carried, in `deferred:`.
  - `[maybe-false]` `[reject]` (edge) `synced` false with every remote synced — carried.
  - `[medium]` `[patch]` (verification-gap) the parent read of a loaded target, whose parent is the root beyond the page, has no test — test added ("an undo head whose target is loaded but whose parent, the root, is not …"), seen red with the parent read limited to a read target.
  - `[maybe-false]` `[defer]` (verification-gap, other) the delete sheet in the flyout — carried, in `deferred:`.
  - `[low]` `[reject]` (intent) criterion 21's Restore part is witnessed by a touch press — Ralph's decision of 2026-12-05 makes the guard part of criterion 21; the mouse non-reproduction is named in `## Auto Run Result`.
  - `[low]` `[defer]` (intent) criterion 19's tooltip and root-parent guard — carried, in `deferred:`.
  - `[low]` `[reject]` (intent) criterion 17's toast is read from `rig.toasts.current`, not the rendered tree — the test builds the entry and reads its text; `ShellToasts` rendering is covered by the shell's own tests.
  - `[low]` `[reject]` (intent) criterion 1's "beside the row" is not asserted — carried.
  - `[low]` `[reject]` (intent) the flyout tests' graph is a placeholder — the flyout closes on any tap outside the rail group; the graph's own widgets add nothing to that region logic.
  - `[false]` `[reject]` (intent) criteria 7/8 use the stand-in runner — carried: criterion 20 names it, and it follows the runner's order.
  - `[low]` `[reject]` (intent) criterion 12 tests the offset, not the row — carried.
  - `[low]` `[reject]` (intent) criterion 13 focuses by `requestFocus`, not Tab — carried.
  - `[low]` `[reject]` (intent) criteria 14/15 on bookmark rows only — carried.
  - `[low]` `[reject]` (intent) the bookmark and timeline tests use hand-built rows, not the 14.24 fixture — the Boundaries ask for the fixture where a test needs a graph layout; these tests need none; the real-worker test uses `real-shapes`.
  - `[low]` `[reject]` (intent) some witnesses were seen red "by kind" — carried (plan text, no code defect).
  - `[false]` `[reject]` (intent) the boundary "one tracked remote unchanged" has no new test — the existing one-remote state tests in `list_model_test.dart` are unchanged and pass.
  - `[false]` `[reject]` (intent) the delete and rename CLI flow is unpinned — its code is unchanged (only a check in front of it), and the rename witness reads `jj bookmark rename main trunk`.
  - `[low]` `[patch]` (witness audit) the P10 witness "a failed read of the target beyond the page keeps the head as the fallback" cannot fail on P10 — Witnesses entry corrected: it witnesses the read's `catch`, seen red with the catch rethrowing.
  - `[low]` `[patch]` (witness audit) `ListModel`'s `_stale = false` in the generic catch is listed as "no behaviour change" — Witnesses entry moved; seen red with the line taken back.
  - `[low]` `[patch]` (witness audit) `ZsSelect`'s list joining the tap group has no test — test added in `zs_overlay_tap_group_test.dart`, grouped and ungrouped, seen red with the wrap taken back.
  - `[low]` `[reject]` (witness audit) `show()` clearing the pointer state has no test — on macOS a click needs the mouse in the list, whose enter and hover lift the guard first; only a touch press, which macOS has no source of, could observe it.
  - `[low]` `[reject]` (witness audit) the guard lift on enter/exit has no test — re-entering also sends a hover, which lifts the guard, so removing it changes nothing observable.
  - `[maybe-false]` `[reject]` (witness audit) `synced` false with every remote synced has no test — carried.
  - `[low]` `[patch]` (witness audit) a read by id that lands for an old head or after dispose has no test — dispose test added, seen red (`used after being disposed`); the old-head part is false: operations read by id are immutable, so a late read stores correct entries.
  - `[low]` `[patch]` (witness audit) Back after VoiceOver's Show changes is untested — test added (`withView(voiceOver: true)`), seen red with the action's offset set to null.

## Design Notes

- **D7 through tap groups.** Flutter counts a tap as inside a group when it hits any `TapRegion` of that group, nested regions included. An overlay wrapped in an outer `TapRegion(groupId: railGroup)` keeps its own region's behaviour (a tap on the flyout still cancels the rename sheet) and no longer closes the flyout. Only overlays built from inside the flyout inherit the group. `RefDeleteSheet` is hosted above the graph (`project_graph_host.dart:92`), not inside the flyout: if a tap in it closes the flyout, record that in `deferred:` rather than widen this story.
- **D9 keys.** `ValueKey('head')` for index 0, `ValueKey(id)` for the others, `findChildIndexCallback` maps an id to its new index. The head's element is reused for the new head, so Undo/Redo keep their elements; X's row element moves one down with its focused Restore.
- **D12.** The list cannot stay mounted beside the view (both use the panel's `PrimaryScrollController`). Read the offset in the button's `onPressed` (`PrimaryScrollController.maybeOf(context)`) and pass it to the controller as a number.
- **Criterion 21.** Arm only while a `MouseRegion` around the list reports the pointer inside; a `Timer` (fake in widget tests) lifts it; `onHover` lifts it at once.
- **P10 vs criterion 19.** The root-parent guard is Zanshin's own (jj allows restoring the root) but the Boundaries keep the disabled reasons; keep it, apply it to the right target, and put the question to Ralph in `deferred:`.

## Verification

**Commands:**
- `cd app && flutter test test/features/bookmarks test/features/undo_timeline test/features/shell test/features/graph` -- expected: all pass.
- `cd packages/zanshin_ui && flutter test` -- expected: all pass.
- `cargo make --allow-private test-dart-analyze` and `cargo make --allow-private test-ui-analyze` -- expected: no findings.
- `dart format --set-exit-if-changed app packages/zanshin_ui` -- expected: no changes.
- `cd app && flutter test` -- expected: all pass (the touched helpers have other users).

**Checks run (final tree):**
- `cd app && flutter test test/features/bookmarks test/features/undo_timeline test/features/shell test/features/graph` -- 1859 passed, 3 skipped (run before the analyzer clean-up; the full run below covers the final tree).
- `cd packages/zanshin_ui && flutter test` -- 571 passed.
- `cargo make --allow-private test-ui-analyze` -- 0 findings.
- `cargo make --allow-private test-dart-analyze` -- 0 findings.
- `dart format --set-exit-if-changed app packages/zanshin_ui` -- 0 changed.
- `cd app && flutter test` -- 3354 passed, 32 skipped (final tree, after the analyzer clean-up).
- Not run (gate rule): `cargo make test`, `test-full`, `coverage`. No Rust, schema or FFI change.
- Follow-up review pass (tests only; every production file back as committed, `git diff -- app/lib packages/zanshin_ui/lib` empty):
  - `cd app && flutter test test/features/bookmarks test/features/undo_timeline test/features/shell test/features/graph` -- 1865 passed, 3 skipped.
  - `cd packages/zanshin_ui && flutter test` -- 574 passed.
  - `cargo make --allow-private test-dart-analyze` -- 1 finding (`prefer_single_quotes` in the new model test), fixed, then 0 findings.
  - `cargo make --allow-private test-ui-analyze` -- 0 findings.
  - `dart format --set-exit-if-changed app packages/zanshin_ui` -- 0 changed.
  - `cd app && flutter test` -- 3360 passed, 32 skipped.

**Witnesses** (each seen failing without its change; D8, P2, P10, D9 and D12 ran red in the first part of this run, before a context reset, so their failures are given by kind):
- D8 -- `list_model_test.dart`: "a local bookmark compares with its first tracked remote that is out of sync, not with the first one" (the row compared with the synced `origin`: synced, not ahead of `upstream`); "unknown or zero distances on both sides differ, they never read diverged" (got `diverged`); T27's tag case now expects `differs` (got `diverged`). `list_rail_item_test.dart`: "two tracked remotes: the row compares with the one out of sync; unknown distances show *" (mark `↕`/`✓` instead of `↑2` and `*`).
- P2 -- `list_model_test.dart` "a failure after a stale read replaces stale with its error"; `undo_timeline_model_test.dart` "a failure after a stale read replaces stale with its error, whatever kind it is"; the two panels' "a failed read after a stale one shows its error instead of "Working copy is stale"" (the stale note stayed).
- P10 -- `undo_timeline_model_test.dart` "an undo head whose target lies beyond the page: the target and its parent are read once by id" (no read by id; the target fell back to the head); "a failed read of the target beyond the page keeps the head as the fallback" passes on the baseline (no read by id there) and witnesses only the new read's `catch` (follow-up pass below); `undo_timeline_rail_item_test.dart` "a CLI undo whose target lies beyond the 50 loaded rows: Undo names that target, read by id"; `repo_undo_timeline_source_test.dart` "an operation is read by its id at any depth, the root included; an unknown id is refused" (real worker, fixture repo; red until `RepoUndoTimelineSource.operation` existed).
- D9 -- `undo_timeline_rail_item_test.dart` "the focus stays on Undo while it runs disabled and after the new head landed; the same for Redo" and "the focus stays on Restore to here of the restored row, one row lower once the restore landed" (the primary focus left the button once the operation landed).
- D12 -- `operation_changes_model_test.dart` "Esc/Back returns to the scrolled list at its offset, focus on the row's Show changes" (T28 changed; offset 0 and focus on the list node).
- D14 -- `undo_timeline_rail_item_test.dart` "an older row with the keyboard focus shows the hover fill and a 2 px focus ring (inactive: false)" (line 437: expected `flHover`, actual null); the `inactive: true` case passes before and after.
- P8 -- `undo_timeline_rail_item_test.dart` "VoiceOver reaches Show changes on an older row that is neither hovered nor focused" (line 454: no Show changes custom action); the root-parent and VoiceOver tests now also expect Show changes (red the same way).
- Criterion 21 -- `undo_timeline_rail_item_test.dart` "a click on Restore, Undo or Redo right after the rows moved under the resting pointer does nothing" (line 509: `actions.undone` expected empty, actual one undo).
- D13 -- `list_rail_item_test.dart` "keyboard: the context-menu key or ⇧F10 opens the row menu at the row; Esc returns focus to the row" (line 609: no "Delete…" entry, the menu did not open); "VoiceOver: a row neither hovered nor focused offers its enabled verbs and Copy name" (line 647: no custom actions).
- D15 -- `list_rail_item_test.dart` "a confirm that cannot run (busy|stale): nothing runs, a warn toast says why", bookmark and tag delete and rename (null check on `rig.toasts.current`: no toast). Nothing ran before the change either (the runner refused); the silence was the defect.
- D7 -- `list_rail_item_test.dart` "in the flyout (1000 px, inspector open) the row menu and the rename sheet keep it open; the graph closes it" (line 772: `flyoutOpen` false after Rename…); `operation_changes_model_test.dart` "in the flyout (1000 px, inspector open) the diff options menu and the masks popover keep it open" (line 355: `flyoutOpen` false after the menu pick). `packages/zanshin_ui/test/controls/zs_overlay_tap_group_test.dart` pins the widget itself (written after the change; the app witnesses are its red runs).
- Review pass (2026-12-06):
  - Criterion 21, keys: `undo_timeline_rail_item_test.dart` "the guard holds pointer clicks only: ↩ on the focused Undo right after the rows moved runs it" (line 565: `Bad state: No element`, no undo ran).
  - P10, partial read: `undo_timeline_model_test.dart` "a failed read of the parent keeps nothing of the target; the next read of the log tries again" (line 253: the partial target was kept; with only `read.clear()` back, line 258: no retry, the target stayed the head).
  - D13, exact modifiers: `list_rail_item_test.dart` "keyboard: the context-menu key or ⇧F10 …" (line 630: ⌘⇧F10 opened the menu).
  - D7, overlays: `zs_overlay_tap_group_test.dart` "a tap in a menu, and in its submenu, … is inside it" (line 72: expected 0 outside taps, actual 1, with the submenu's `ZsOverlayTapRegion` taken back) and "a tap in a text field's context menu inside a surface is inside it" (line 99: expected 0, actual 1, with `from: state.context` taken back; the region then finds no group). The ungrouped cases pass before and after.
  - No behaviour change, no red run: `project_graph_host_test.dart` now pins `refDelete.toasts`; `list_rail_item_test.dart`'s `*` test reads the local `v1` row too; `FakeTimelineActions.redoLast` corrected as a stand-in. (`list_model_test.dart` "a failure jj did not report after a stale read …" was listed here; it witnesses `_stale = false` in `ListModel`'s generic catch, a behaviour change: see the follow-up pass.)
- Follow-up review pass (2026-12-06), each seen red with its change taken back for one run:
  - P2, `ListModel`'s generic catch: `list_model_test.dart` "a failure jj did not report after a stale read replaces stale with an unknown error" (line 382: expected `(false, ffi.unknown)`, actual `(true, ffi.unknown)`, with `_stale = false;` taken back).
  - P10, the read's `catch`: `undo_timeline_model_test.dart` "a failed read of the target beyond the page keeps the head as the fallback" (`ZanshinFfiException(jj.io_error: disk full)` escaped, with the catch made to rethrow it).
  - P10, a loaded target whose parent is beyond the page: `undo_timeline_model_test.dart` "an undo head whose target is loaded but whose parent, the root, is not: only the parent is read" (new; line 242: `source.reads` expected `[root]`, actual `[]`, with the parent read limited to a target that was itself read).
  - P10, a read landing after dispose: `undo_timeline_model_test.dart` "a read beyond the page that lands after dispose notifies nobody" (new; `Bad state: A UndoTimelineModel was used after being disposed.`, with `_disposed ||` taken back).
  - D7, the select list: `zs_overlay_tap_group_test.dart` "a tap in a select list opened inside a surface is inside it" (new; expected 0 outside taps, actual 1, with `ZsSelect`'s `ZsOverlayTapRegion` taken back). The ungrouped case passes before and after.
  - P8 with D12, Back after VoiceOver's Show changes: `operation_changes_model_test.dart` "Back after VoiceOver's Show changes returns to the scrolled list at its offset" (new; `withView` gained `voiceOver:`; "operation 30" not found after Back, with the custom action's `offset:` set to null).
- T40–T42 -- the stand-ins changed as the plan says: the flyout tests mount the real Bookmarks and Undo Timeline panels; `FakeTimelineActions` is busy while a verb runs and lands an operation with an op-heads event; `RecordingGraphActions` has a `gate`.

## Auto Run Result

Status: built

**Summary.** All nine findings and the three stand-in gaps reproduced and are fixed. Menus, popovers, the select list and a text field's context menu opened from inside the flyout now count as inside it, so the row menu, the rename sheet, the diff options menu and "Hide files by name" no longer close it; a tap on the graph still does. A bookmark row compares with its first out-of-sync tracked remote, and a ref with no distances shows `*` "differs from ‹remote›". In the Undo Timeline, rows keep their elements when an operation lands (focus stays on Undo, Redo or Restore), Back and Esc return to the scrolled offset with focus on that row's Show changes, an older row with the keyboard focus gets the hover fill and a 2 px ring, VoiceOver gets Show changes on older rows, and for 500 ms after the rows moved under a resting pointer a press on Restore, Undo or Redo does nothing. A bookmark row's menu opens from the context-menu key and ⇧F10, and its enabled verbs and Copy name are VoiceOver actions. A confirmed delete or rename that cannot run says so in a warn toast. A read error after a stale read replaces the stale note. Undo's target beyond the loaded page is read by id.

**Did not reproduce as written.**
- Criterion 21, the Restore part with a mouse click: when one operation lands, the hovered row moves down with the pointer resting on it, so the pointer ends on that row's texts, never on another row's Restore (row geometry measured in the witness). The guard still covers Restore; its witness presses the hovered row's Restore with a touch, which moves no mouse. The Undo and Redo part reproduced with a real mouse click (the newest row's buttons stay under the pointer and name the new head).
- D15's "nothing runs" part: the runner already refused, so nothing ran before the change either; the missing toast was the defect.

**Files changed.** App: `bookmarks/{bookmark_row_tile,list_model,list_rail_item,ref_delete_flow}.dart`, `graph/{file_masks_anchor,graph_ref_popover,graph_toasts}.dart`, `home/project_scope.dart` (+ regenerated `lib/main.inject.dart`, `test/helpers/test_component.inject.dart`), `shell/shell_panels.dart`, `undo_timeline/{undo_timeline_model,undo_timeline_rail_item}.dart`, ARB + generated localizations, `widgetbook/folders/undo_timeline.dart`. `zanshin_ui`: new `zs_overlay_tap_group.dart`, `zs_overlay_tap_region.dart`; `zs_menu_anchor.dart`, `zs_select.dart`, `zs_text_field.dart`, `zanshin_ui.dart`. DS kit: `ui_kits/desktop/chrome.jsx` (`differs`). Tests and helpers as listed under Witnesses.

The review pass also touched `zs_menu_panel.dart` (submenu overlay joins the group), `project_graph_host_test.dart`, and the DS `readme.md` and `_ds_bundle.js` (`differs`, `*`, the chrome.jsx block and its source hash).

**Review findings (2026-12-06, four lenses, 39 findings).** Patched (9 medium, 8 low/maybe-false entries): the 500 ms guard now blocks pointer clicks only (keyboard ↩/Space and VoiceOver run); `show()` clears the pointer-inside state the unmounted `MouseRegion` never reports; a failed read by id keeps no partial result and is retried on the next log read; ⇧F10 needs exactly Shift; a submenu's overlay joins the flyout's group; the text field context menu reads the group at the field (`ZsOverlayTapRegion(from:)`; the earlier `InheritedTheme` route never carried it, found by the new test); tests for the text field and submenu cases, the DI toasts wiring, the non-FFI error after stale, the local tag's "differs from origin"; `FakeTimelineActions.redoLast` names the restored operation; DS readme and bundle updated. Deferred: redo's target beyond the page (pre-existing, new `deferred:` entry); criterion 19's tooltip wording and root-parent guard, and the delete sheet in the flyout (already in `deferred:`). Rejected, with the reasons in the triage log: D15's pre-check vs the run's result (same tick), rename's toasts through the delete flow, pixel offset vs row on Back, O(n) index callback, Timer as stopwatch, tag-row and position test gaps, focus by `requestFocus`, focus on the newest row's Show changes after a landing (needs more than a direct fix), the `synced`/git-mirror question (low at most); false: preview rows and the context-menu key, two-remote order, jj tag references, criterion 7's stand-in.

**Follow-up review recommended after the first pass: true** (now false, see the follow-up pass below). Two or more medium entries were patched (counts: high 0, medium 9 rows in 4 entries — guard on keyboard/VoiceOver, pointer-inside on unmount, text field context menu test and fix, DI toasts assertion — low 8). Unverified risk: the guard's pointer detection (a `Listener` flag cleared in a microtask after pointer up) and the text field context menu's group read through `from: state.context` are shown in widget tests only, not in the running app.

**Verification.** See `## Verification`. After the review patches: `packages/zanshin_ui` `flutter test` 572 passed; `test-ui-analyze` and `test-dart-analyze` 0 findings; `dart format --set-exit-if-changed app packages/zanshin_ui` 0 changed (one file reformatted on the first run, then clean); `cd app && flutter test` 3357 passed, 32 skipped; `cargo fmt --all --check` clean. Full gate not run (gate rule for this run).

**Follow-up review pass (2026-12-06).** Four lenses plus a witness audit, which read each Witnesses entry against its test. 44 findings: high 0, medium 1, low 30, false 7, maybe-false 6. The pass changed tests and the plan only; no production line changed.
- Patched (1 medium, 5 low): a test for a loaded undo target whose parent, the root, lies beyond the page; a test for a read by id that lands after dispose; a test for `ZsSelect`'s list in the flyout's tap group; a test for Back after VoiceOver's Show changes (`withView` gained `voiceOver:`); two Witnesses entries corrected: the P10 "failed read" test witnesses only the read's `catch`, and `ListModel`'s generic catch now clears stale, a behaviour change and not "no behaviour change" as listed. Each was seen red with its change taken back for one run (see Witnesses).
- Deferred: nothing new; the delete sheet in the flyout, redo beyond the page and criterion 19's tooltip and guard stay in `deferred:`.
- Rejected, with reasons in the triage log: the toast's joined string, the pending-read window, the guard's silence and `follow` in `build`, `_GatedActions`, the duplicate id parsing, `returning` without a notify, the kit's sample data, the retry of a target that cannot be read, the untested pointer-state resets (not observable with a mouse), and the surface notes of the intent audit. False: the rename sheet keeping its name (the spec closes it), merge targets (jj refuses them), the preview-row keys, the stand-in runner, the one-remote and CLI-flow boundaries.
- Follow-up review recommended: false. This pass patched no high finding (patched: medium 1, low 5).
- Verification: see `## Verification` → "Follow-up review pass": app suites 1865 passed, `zanshin_ui` 574 passed, full app 3360 passed, analyze 0 findings in both packages, format clean.

**Residual risks.** Not checked in the running app (deferred to Ralph). The delete sheet opened from the flyout still closes it (deferred, by code reading). The guard's 500 ms and its arming by the list's build are checked in fake time only.
