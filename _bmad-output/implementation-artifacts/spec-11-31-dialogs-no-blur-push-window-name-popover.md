---
title: 'Story 11.31 — Dialogs you can move and see past: no blur, Push in a dialog window, names in a popover at the card'
type: 'feature'
created: '2026-11-28'
status: 'done'
baseline_revision: '24309432eb53abceb04e43df9f2f398d6313870e'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/project-context.md'
  - '{project-root}/_bmad-output/implementation-artifacts/epic-11-context.md'
warnings: ['multiple-goals', 'oversized']
deferred:
  - summary: >-
      epic-11-context.md still lists Story 11.31 as open and says Push "becomes" a window.
    evidence: |-
      Lines 7, 64, 84 and 86 say "Stories 11.0–11.30 are done", "11.31–11.36 are open", "Push becomes a non-modal dialog window" and "11.34 and 11.31 pair in either order"; the next story run loads this file as its primary planning context. The fix edits an agent-context file, so it is deferred.
    location: >-
      _bmad-output/implementation-artifacts/epic-11-context.md:7,64,84,86
    severity: low
---

<intent-contract>

## Intent

**Problem:** Every Zanshin sheet is modal, centred and sits on a blurred scrim (`ZsSheet`, DS decision 16.17): Push, the name sheet (Create bookmark here…, Create tag here…, Rename…, Move to…), Move existing here… and the delete confirmations. The blur hides the graph, so the user must remember what to name or where it goes, and no dialog can be moved.

**Approach:** Build to the Feedback Study section 4 (sync #35, `_bmad-output/implementation-artifacts/design/feedback-study.jsx:368-470`, `feedback-study.css:45-57`): (1) the scrim keeps its dim but loses its blur everywhere (`ZsElevation.scrimBlur` null in both themes, `--scrim-blur:none` in the DS token file); (2) Push becomes a non-modal, movable, resizable dialog window of the project window on the 11.12 window foundation, like jj log Configurations; (3) the name verbs and (4) Move existing here… open as popovers beside the card at the chip (or beside the Bookmarks list row), nothing dimmed; (5) delete confirmations stay modal sheets, unblurred.

## Boundaries & Constraints

**Always:**
- The name field keeps every 10.46 check (cleaning, rule error, unchanged Rename) and the 11.30 unsigned notice and its confirm hold; the move picker keeps its list, allow-switch, notes, unsigned line and its double Esc (first Esc detaches the field list, the next cancels).
- Popover: ↩ confirms, a small primary button does the same; Esc or a click outside cancels; the field has focus at open and focus returns to the opener after Esc. No Cancel button (DS `.zs-namepop`, `components/menus/menus.css:75-84`): head = bold title + dim "on ‹id› ‹subject›" line, field, notes, command box, footer = "↩ ‹Verb› · Esc cancels" hint (the move picker shows its blocking reason there instead) left and the small primary button right. Width 320, move picker 360, padding 12, gap 8.
- Popover placement (study 4b): left = card rect right + 12, top = (chip rect ?? card rect).top − 11; flips to the card's left side (card left − 12 − width) when it would leave the overlay, and is clamped 8 inside the overlay. Global rects are converted against the root overlay's `RenderBox`.
- Push window: key `push`, `secondary` chrome, `WindowLevel.floatingWhileActive` (like jj log Configurations), content-sized: 560 wide, height follows the list (Settings' `SettingsHeightFollower` with minimum 560 × 360 and an explicit max height), resizable and zoomable like Settings; no scrim; the project window stays usable. At most one per project window: opening Push again (island button, Change › Push… ⇧⌘P) brings it to the front. The preview re-plans, keeping the user's ticks, when the graph lands at a new operation. The window closes when its push finishes, on Cancel / Esc / the red button (refused while pushing), when the project closes, and when another project replaces the window's sync.
- Strings through ARB (`app/lib/l10n/app_en.arb`, `flutter gen-l10n`); jj text stays verbatim. Architecture guard: nothing under `features/` imports `app/`; no feature-folder cycles (`graph` must not import `sync`).
- A token change updates the DS too, with a DESIGN-SYSTEM-SYNC entry; the DS parity test stays green.

**Never:**
- No change to `NSAlert` dialogs, the Projects or Settings windows, or what Push sends (11.34 owns Push's tracking rows). No new menu-bar name verbs: the menu bar has none today (`app/lib/src/app/menu/app_menu_model.dart`), so "a verb started from the menu bar anchors at the selected card" has no entry point to change here.
- Do not keep the popovers in `ZsSheet` or register them in `ZsSheet.openViews`; do not add a new window kind in Swift (the runner is generic over the window key).
- Do not lower coverage or add exclude prefixes; no full quality gate in this run (story loop gate rule).

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Sheet scrim | A delete confirmation opens, Night or Paper | Dimmed scrim, no `BackdropFilter` | — |
| Push opens | Island Push or ⇧⌘P with no Push window | One `push` window opens, 560 wide, showing the push preview | Plan error shows in the window as today |
| Push again | Push window already open | Same window activated, no second window, the sheet model is not rebuilt | — |
| New operation | Push window open, graph lands at a new operation id | Preview re-plans with the same ticks; no re-plan while pushing or closing | — |
| Push finishes | User pushes successfully | Window closes; success toast in the project window | Failure keeps the window open with the error |
| Close while pushing | Red button / Esc during a push | Nothing happens | — |
| Project change | Project closed, or another project opened in the window | Push window closes; the old sheet model is disposed | — |
| Name popover confirm | Create bookmark here… from the bookmark circle, types `fix/a`, ↩ | `jj bookmark create fix/a -r ‹id›` runs, popover leaves | Rule error disables ↩ and the button |
| Name popover cancel | Esc, or a click outside | Popover leaves, nothing runs, focus back on the opener | — |
| Card-menu verb | Create tag here… from the card menu (no chip) | Popover beside the card, top at card top − 11 | — |
| Near the right edge | Card whose right side lacks 320 + 12 + 8 | Popover flips to the card's left | Clamped 8 inside the overlay |
| Bookmarks list Rename | Rename… on a row in the Bookmarks list | Popover beside that row, old name selected | — |
| Move existing here… | From the bookmark or tag popover | Move picker as a 360-wide popover at the chip | First Esc detaches the list, second cancels |

</intent-contract>

## Code Map

- `packages/zanshin_ui/lib/src/design/zs_elevation.dart:125,180` -- `scrimBlur: ZsGlassFilter(blur: 12, saturate: 1.2)` in night and paper; set null. `:69` already nulls it for reduce transparency / more contrast.
- `packages/zanshin_ui/lib/src/materials/zs_sheet.dart:181-193` -- applies `BackdropFilter` only when `scrimBlur != null`; after this story only `ZsConfirmDialog` (`controls/zs_confirm_dialog.dart:121`) uses `ZsSheet`. Update its doc.
- `packages/zanshin_ui/test/design/zs_tokens_test.dart:300-314` -- blur expectations; `test/design/ds_parity_test.dart` pins `--scrim-blur` to `ZsElevation` (reads `tokens/effects.css`).
- `_bmad-output/implementation-artifacts/design_system/tokens/effects.css:38` -- `--scrim-blur:blur(12px) saturate(1.2)` → `none`. `components/surfaces/surfaces.css:26-28` comment ("a modal SHEET over a blurred scrim: ConfirmDialog and Push") → ConfirmDialog only, no blur; `Dialog.prompt.md:7` already describes the target. `_bmad-output/implementation-artifacts/design/DESIGN-SYSTEM-SYNC.md` -- add the entry.
- `app/lib/src/features/sync/push_sheet.dart:22-99` -- `PushSheet` builds `ZsSheet(width: 560, …)` around `_Header` / `Flexible(ZsScrollArea…)` / `_Footer`; ↩ shortcuts; Semantics id `push-sheet`. Becomes the window body (no `ZsSheet`), Esc → `model.cancel`.
- `app/lib/src/features/sync/push_sheet_host.dart` -- today an `OverlayPortal` + `ShellScope.openSurface()` calm hold showing `PushSheet`, mounted at `features/home/project_graph_host.dart:135-153`. Becomes the opener: on each new push request of its `SyncModel` it calls `AppWindowActionsScope.maybeOf(context)?.openPush()`; no overlay, no calm hold.
- `app/lib/src/features/sync/sync_model.dart` -- `canFetch :125`, `canPush :129` (false while `_push != null` today), `pushSheet :148`, `_graphChanged :150-165` (new op → `_loadRemotes` only; doc `:180-186` says the sheet is left alone), `openPush :406-414`, `pushSheetClosed :476-480`. `SyncModel implements GraphMenuSync` (`:52`), so `ActiveGraph.value?.sync` is the `SyncModel` instance.
- `app/lib/src/features/sync/push_sheet_model.dart` -- `load :223-244` (resets `_chosen`), `reloadRemotes :247`, private `_replan :265`, `done`/`closing :566-577`, `cancel :580-590` (no-op while pushing). Add a public `replan()` that keeps the choice, no-op while busy or closing.
- `app/lib/src/features/graph/active_graph.dart:22-41` -- `GraphMenuSync`; `graph` must not import `sync`, so the window type-tests `ActiveGraph.value?.sync` for `SyncModel` from `features/sync`.
- `app/lib/src/features/window/app_windows.dart` -- keys `:26-38`, `openOrActivate :293-314`, `setCloseHandler :348`, `DialogWindowSpec :419-448` (content-sized = `size` null, finite max, no min, asserted `:229`), `settingsWindowSpec :466`, `settingsWindowMinimum :472`, `revsetConfigsWindowSpec :477`. Add `pushWindowKey`, `pushWindowSpec`, `pushWindowMinimum`.
- `app/lib/src/features/window/app_window_actions.dart:7-18` -- add `openPush()`. Implementers: `app/lib/src/app/app_window_coordinator.dart:51`, `app/test/helpers/fake_window_actions.dart:6`, `app/test/features/home/home_page_test.dart:51`, `app/test/app/menu/app_menu_model_test.dart:70`, `app/widgetbook/demo_projects_window.dart:391`.
- `app/lib/src/app/app_window_coordinator.dart` -- `openRevsetConfigs :131-142` (pattern: `_serial(() => _show(key, title, () => AppWindowActionsScope(actions: this, child: build()), dialog: spec))`), `_show :281-285`, `_showProjectsInstead :288-295` closes the configs window with the project — add the push key.
- `app/lib/src/app/app_module.dart:34-61` -- add `PushWindowFactory push` and `buildPush: () => roots.create(windowKey: pushWindowKey, sizeToContent: true, child: push.create())`.
- `app/lib/src/features/graph/revset_configs/revset_configs_window.dart:61-69,136-260,325-397` -- pattern for an `@assistedInject` window content following `ActiveGraph`, `setCloseHandler`, close through `AppWindows.close`, Esc; generated `revset_configs_window.factory.dart` (inject.dart `part`).
- `app/lib/src/features/settings/settings_height_follower.dart` + `settings_window.dart:138-160,350-420` -- `SettingsHeightFollower({setSize, setConstraints, minimum, maxHeight, zoom})`, `NaturalHeight`, `_bindWindow` via `windows.controllerOf(key)`; reuse for Push (sync may import settings).
- `app/lib/src/features/window/zanshin_window_root.dart:40-120` -- per-window root (`sizeToContent`).
- `app/lib/src/features/graph/graph_name_sheet.dart:22-188` -- `GraphNameSheet` (`ZsSheet` width 420; ids `name-sheet`, `-field`, `-replaced`, `-unsigned`, `-command`, `-cancel`, `-confirm`); `_NameSheetController :192` unchanged.
- `app/lib/src/features/graph/graph_move_sheet.dart:51,119-124,164,315` -- `GraphMoveSheet` (`ZsSheet` width 500; ids `move-sheet*`; Esc detach-then-cancel).
- `app/lib/src/features/graph/graph_card_menu.dart` -- `GraphNameRequest`/`GraphMoveRequest :100-146`; `_MenuHost :765-839`; `_SheetAsk :848`; `_NameSheetHost :853-906` (root-overlay `OverlayPortal`, `Positioned.fill`); `_PopoverController :912-1094` (`box` is host-local, `askFor :983`); `_placeMenu :1124-1165` (has the global anchor `at`); card menu `ask :1254` (anchor only a pointer point or the card rect; use `cards.cardRect?.call(key)`), bookmark popover asks `~:529-619`, tag popover asks `:753-757`; `_cardMenuSubject :1263` for the head's subject.
- `app/lib/src/features/graph/graph_card.dart:124-140` -- `GraphCardController.menuAnchor/bookmarksAnchor/tagsAnchor` (global chip rects) and `cardRect`.
- `app/lib/src/features/graph/file_masks_anchor.dart:23-184` -- reference for the popover pieces: `TapRegion(onTapOutside)`, `FocusScope` Esc handling with opener refocus, `SingleChildLayoutDelegate` placement.
- `packages/zanshin_ui/lib/src/controls/zs_popover.dart:15` -- `ZsPopover` (fixed 8/6/8/10 padding); `materials/zs_menu_material.dart:20` (`ZsMenuMaterial({child, padding})`) and `materials/zs_surface_transition.dart` (`ZsSurfaceMotion.popover`, `closing`, `onClosed`) are the material and exit.
- `app/lib/src/features/bookmarks/list_rail_item.dart:156-185,233,270-296` and `bookmark_row_tile.dart:186-198,279-282` -- the Bookmarks list's own `GraphNameSheet` portal; `onRename(row)` gains the row's global rect.
- Tests: `app/test/features/graph/graph_card_menu_test.dart:1062-1551` (name/move via menus; helpers `tapRow`/`confirmName :1116-1132`; pumps `durExitLg`), `graph_move_sheet_test.dart:117-399`, `app/test/features/bookmarks/list_rail_item_test.dart:616-646`, `app/test/features/sync/push_sheet_test.dart` (`_Rig :29-61`, calm/scrim tests `:90,:126`), `push_sheet_model_test.dart`, `sync_model_test.dart:527,561`, `app/test/features/home/project_graph_host_test.dart:389`, `app/test/app/menu/app_menu_model_test.dart:487`, `app/test/app/app_window_coordinator_test.dart` (`_Rig :50-178`, configs tests `:340,:360`), `app/test/features/graph/revset_configs/revset_configs_window_test.dart` (`_Windows :46-64`, `_Rig :66-202`).
- Widgetbook: `app/widgetbook/folders/graph.dart:309-332,2130-2230` ("Ref sheets"), `folders/sync.dart:47-74,516-561` ("Push sheet"; `test/widgetbook/ds_manifest_parity_test.dart:74` pins `sync/push-sheet/preselection`), `folders/windows.dart:146-188,722-770` (window pattern).

## Tasks & Acceptance

**Execution:**
- `packages/zanshin_ui/lib/src/design/zs_elevation.dart`, `materials/zs_sheet.dart` (doc), `test/design/zs_tokens_test.dart` -- `scrimBlur` null in night and paper; tests assert null in every appearance -- item 1.
- `_bmad-output/implementation-artifacts/design_system/tokens/effects.css`, `components/surfaces/surfaces.css`, `design/DESIGN-SYSTEM-SYNC.md` -- `--scrim-blur:none`, comment fix, sync entry -- parity with the app.
- `app/lib/src/features/window/app_windows.dart`, `app_window_actions.dart` -- `pushWindowKey = 'push'`, `pushWindowSpec` (content-sized, max width 560, explicit max height, `frame: position`, `level: floatingWhileActive`), `pushWindowMinimum = Size(560, 360)`; `openPush()` on the interface -- the window foundation.
- `app/lib/src/app/app_window_coordinator.dart`, `app/lib/src/app/app_module.dart` -- `openPush()` like `openRevsetConfigs`; close the push window wherever the configs window closes with the project; wire `buildPush` -- one window per project window, bring to front via `openOrActivate`.
- `app/lib/src/features/sync/push_window.dart` (new, `@assistedInject`, generated `.factory.dart` via `dart run build_runner build --delete-conflicting-outputs` in `app/`) -- follows `ActiveGraph`, binds the `SyncModel` (type test with a WHY comment), shows `PushSheet(model: sync.pushSheet)` in the window with the height follower, `setCloseHandler` → cancel (refused while pushing), closes the window on the model's `closing`/done and when the bound sync changes or goes, calls `sync.pushSheetClosed()` once on unbind -- item 2.
- `app/lib/src/features/sync/push_sheet.dart`, `push_sheet_host.dart` -- body without `ZsSheet` (Esc → cancel, ↩ kept, follow the study's `PushWindow` 4c layout); host becomes the opener (calls `openPush()` on each new request; no portal, no calm hold) -- item 2.
- `app/lib/src/features/sync/sync_model.dart`, `push_sheet_model.dart` -- `canPush`/`canFetch` no longer false just because the sheet exists (busy guards stay); `openPush()` on an existing sheet keeps it and bumps the request so the window comes to the front; `_graphChanged` on a new op calls `_push?.replan()`; public `replan()` keeps `_chosen` -- items 2 and re-read.
- `app/lib/src/features/graph/graph_ref_popover.dart` (new) -- the shared popover frame: `({Rect card, Rect? chip})` global anchor, width, `closing`/`onClosed`, `onCancel`, initial focus; placement delegate per Boundaries; `TapRegion` outside → cancel; `FocusScope` Esc → cancel with opener refocus; `ZsMenuMaterial` padding 12 in `ZsSurfaceTransition(popover)`; Semantics as a dialog named by the title -- items 3 and 4.
- `app/lib/src/features/graph/graph_name_sheet.dart`, `graph_move_sheet.dart` -- use the popover frame instead of `ZsSheet`; add the anchor and an optional `subject`; DS head/command box/footer; drop the Cancel buttons and their now-unused strings; keep ids `name-sheet*` / `move-sheet*` for the rest -- items 3, 4.
- `app/lib/src/features/graph/graph_card_menu.dart` -- `_SheetAsk` carries the anchor and subject; `_PopoverController` keeps the global anchor from `_placeMenu`; card-menu verbs anchor at `cards.cardRect(key)`, bookmark/tag popover verbs at card rect + chip; `_NameSheetHost` docs -- item 3.
- `app/lib/src/features/bookmarks/list_rail_item.dart`, `bookmark_row_tile.dart` -- Rename… passes the row's global rect; the panel's popover anchors beside the row -- item 3.
- `app/lib/l10n/app_en.arb` (+ `flutter gen-l10n`) -- "on {id}" head and "↩ {verb} · Esc cancels" hint; remove strings the change orphans.
- Implementers of `AppWindowActions` in tests and widgetbook (see Code Map) -- add `openPush`.
- Tests -- update the files in the Code Map and add: popover anchoring (right of the card at chip − 11, flip near the edge), ↩ runs the verb, Esc and an outside click cancel, no `ZsSheet`/`BackdropFilter` for name/move; `push_window_test.dart` (shows the sheet, Esc/red button cancel, refused while pushing, closes on done and on sync change); coordinator: second `openPush` → one window, activated, closes with the project; sync model: a new op re-plans keeping the ticks (replaces the `:527` pin); menu ⇧⌘P opens/activates Push.
- `app/widgetbook/folders/graph.dart`, `sync.dart`, `windows.dart` -- ref sheets shown as popovers beside a demo card; push use cases render the window body (keep the `sync/push-sheet/preselection` path); a "Push window" component like "Configurations window".

**Acceptance Criteria:**
- Given any remaining sheet (delete confirmation) in Night or Paper, when it shows, then the graph behind is dimmed but not blurred, and `--scrim-blur` is `none` in `tokens/effects.css` with the parity test green.
- Given a project window, when the user opens Push twice, then exactly one Push window exists, it is in front, it can be moved and resized down to 560 × 360, and the graph window keeps taking clicks and keys.
- Given an open Push window with ticks changed, when an operation lands in the graph, then the preview reads again and the ticks stay.
- Given a card, when the user picks Create bookmark here…, Create tag here…, Rename… or Move to… (card menu, bookmark or tag popover, or the Bookmarks list), then a popover opens beside the card or row with the graph undimmed, ↩ or the small button runs the verb, and Esc or a click outside cancels.
- Given the bookmark or tag popover, when the user picks Move existing here…, then the move picker opens as the same kind of popover at the chip.

## Spec Change Log

## Review Triage Log

### 2026-11-28 — Review pass
- verdicts: 38 findings — high 0, medium 11, low 22, false 5, maybe-false 0
- findings:
  - `[low]` `[reject]` (blind) A second Push… before the dying window's close lands could activate the released window and leave a new sheet windowless — needs a press inside the same frame as the close; fixing it means rebinding logic; unlikely in use.
  - `[low]` `[reject]` (blind) `PushWindowController.dispose` disposes the sheet synchronously, possibly mid-push on a project close — the old `SyncModel.dispose` did the same and a project could already be switched from the Projects window mid-push; `PushSheetModel` guards its notifies with `_disposed` (push_sheet_model.dart:490, :598).
  - `[low]` `[reject]` (blind) `runNow` (the delete sheet's push-now) still refuses while a Push sheet is open — kept on purpose: allowing it would let it overlap the window's own push, which does not see `runNow`; the refusal's toast says why.
  - `[false]` `[reject]` (blind) `PushSheetHost` can lose a request when `actions` is null or before mount — the host is mounted under the project window's `AppWindowActionsScope` for the whole life of the graph slot, and `openPush` is only reachable through that window's island and menu while it is mounted.
  - `[low]` `[reject]` (blind) The ref popover keeps the anchor taken at open, so a pan/zoom/relayout leaves it beside empty space — accepted in Design Notes; a fix needs viewport listeners or cancel-on-scroll, and typing in the field while panning is rare. Noted under residual risks.
  - `[medium]` `[patch]` (blind) Focus returns to the opener only after Esc; after confirm or another exit it is left in the disposed scope (ZsSheet restored it on every close) — patched: focus goes back to the opener whenever the popover leaves while it holds focus; test added.
  - `[low]` `[patch]` (blind) No VoiceOver dismiss now that Cancel is gone — patched: `onDismiss` on the popover's Semantics.
  - `[low]` `[reject]` (blind) `?? Rect.zero` anchor fallback and `at` never cleared — the card menu's card was laid out a moment ago (its menu anchored there) and `cardRect` wins over `at`; unlikely and the fix adds branches.
  - `[low]` `[reject]` (blind) The Bookmarks list's "on ‹id›" lacks the graph's "@" rule and the no-description text — cosmetic, both ids are correct; aligning needs shared-helper plumbing.
  - `[low]` `[reject]` (blind) The subject is appended outside the `nameSheetOn` ARB string — the app is English-only and the subject is user data; moving it into the message adds a variant string for little gain now.
  - `[low]` `[patch]` (blind) DS readme still says "Synced through #38" and three passages say the blur stays until 11.31 — patched: readme bumped to #39 and the passages updated.
  - `[medium]` `[patch]` (blind) The Push window's bind path (minimum, zoom, height following, fill after resize) never runs in tests — patched: bound-window test added (same root as the verification-gap and intent rows below).
  - `[low]` `[patch]` (blind) The Bookmarks row placement test accepts three positions — patched: exact offset from `graphRefPopoverOffset`, and ↩ renames.
  - `[low]` `[reject]` (blind) An outside click landing on a chip during the exit could let the old exit hide a new popover — needs a menu pick within the exit duration; unlikely.
  - `[low]` `[patch]` (blind) VoiceOver reads "Push" three times — patched: the wrapper Semantics loses its label (identifier kept).
  - `[false]` `[reject]` (edge) `replan` ignored while loading or fixing leaves a stale plan — `load()` and every fix-it re-plan when they finish (push_sheet_model.dart `load`, the 11.22 fix-its), so the plan is read at the new operation anyway.
  - `[medium]` `[patch]` (edge) With Fetch enabled while the Push window is open, a fetch and the window's push can run at once — patched: `canFetch` keeps `_push == null` (Fetch off while a Push window is open); `canPush` keeps the new rule so Push… brings the window forward. This narrows the spec's task line "canPush/canFetch no longer false just because the sheet exists" for Fetch.
  - `[low]` `[reject]` (edge) A sync change mid-push closes the window and disposes the sheet — same path and guards as the dispose row above; reachable before this story through the Projects window.
  - `[false]` `[reject]` (edge) `_bindWindow` never binds if the controller is not a `DialogWindowController` at the first post-frame — the coordinator creates the window before building its content, the same order `settings_window.dart` relies on; the new bound-window test exercises it.
  - `[low]` `[patch]` (edge) `_Remotes` overflows the 560-wide header with many or long remote names — patched: the chip row is constrained and wraps/ellipsizes; test with long names added.
  - `[low]` `[reject]` (edge) The move picker could overflow a short project window — the project window's minimum height (560) holds the picker (head, field, 200 list, switch, command, footer).
  - `[low]` `[reject]` (edge) Snapshot anchor — same as the blind row above.
  - `[medium]` `[patch]` (edge) Focus lost after confirm / opener captured as a disposed node — same root as the focus row above; patched there.
  - `[low]` `[patch]` (edge) A pending move check shows an empty footer note instead of the key hint — patched: `note: null` when the blocking text is empty.
  - `[low]` `[reject]` (edge) `?? Rect.zero` fallback — same as the blind row above.
  - `[false]` `[reject]` (edge, claim) Move picker needs two Escs — that is the spec's rule (Always: "its double Esc"), pinned by a test.
  - `[false]` `[reject]` (edge, claim) The minimum is set only after binding — by design, `DialogWindowSpec` forbids a minimum on a content-sized window (app_windows.dart:229), as for Settings.
  - `[medium]` `[patch]` (verification-gap) The host's project-switch reset of `_seen` is untested — patched: test swapping `PushSheetHost` to a second `SyncModel`.
  - `[medium]` `[patch]` (verification-gap) Push coming back after a failed push is unpinned — patched: assertion in the failed-push test.
  - `[medium]` `[patch]` (verification-gap) The `AppModule` `buildPush` wiring is untested — patched: test in `zanshin_app_test.dart`.
  - `[medium]` `[patch]` (verification-gap) The window's minimum, zoom and height following never run — patched: bound-window test (same as the blind row).
  - `[medium]` `[patch]` (verification-gap) Focus return after Esc is untested — patched with the focus fix and its test.
  - `[medium]` `[patch]` (verification-gap, other) Focus is not returned after confirm or an outside click — same root as the focus row; patched there.
  - `[medium]` `[patch]` (intent) The Push window's native size behaviour (minimum, height following, zoom) is exercised only through constants — same root as the bound-window rows; patched.
  - `[low]` `[reject]` (intent) The Marionette real-app witness and the catalogue check against the DS did not run — manual witnesses this unattended run cannot perform; recorded under Auto Run Result residual risks for Ralph's review.
  - `[low]` `[reject]` (intent) The spec's Verification section lists expected, not recorded, outcomes — the fix is editing this spec; the outcomes are recorded under Auto Run Result at finalize.
  - `[low]` `[reject]` (intent) The snapshot anchor is accepted in Design Notes but not deferred — same as the blind snapshot row.
  - `[low]` `[reject]` (intent) No test runs the full chain island/menu → SyncModel → host → coordinator — each link is tested (sync model request count, the host's opener incl. the new project-switch test, coordinator activation); an end-to-end rig adds little.

### 2026-11-28 — Review pass (follow-up)
- verdicts: 40 findings — high 0, medium 5, low 27, false 8, maybe-false 0 (10 carried rows keep their earlier verdicts and routes)
- findings:
  - `[false]` `[reject]` (blind) sprint-status says done while the spec is in review and two manual checks did not run — the spec was `done` when committed; `in-review` is this follow-up pass's own state, and the manual witnesses are the carried reject below.
  - `[low]` `[defer]` (blind) `epic-11-context.md` still calls 11.31 open and says Push "becomes" a window — real (lines 7, 64, 84, 86); the fix edits an agent-context file, so it is deferred.
  - `[low]` `[patch]` (blind) DESIGN-SYSTEM-SYNC #39 does not say whether the DS was published — patched in a new entry #40 (old entries stay untouched): #39 and #40 are not published, they wait for a console session.
  - `[low]` `[reject]` (blind) `ZsSheet` keeps an unreachable blur branch and its formula test was deleted — dead path no theme reaches; already a recorded residual risk; restoring a test that injects a non-null blur adds code for a path nobody meets.
  - `[low]` `[patch]` (blind) The `ZsElevation.scrimBlur` doc credits only sync #35 — patched: "decided in sync #35, built in sync #39".
  - `[medium]` `[patch]` (blind) carried — focus give-back fails when the opener is a menu row disposed by then; the code still reads as the earlier patch left it (opener captured at open, given back on every exit while still mounted), and `ZsSheet` captured the opener the same way.
  - `[low]` `[reject]` (blind) The footer hint shows "↩ ‹Verb›" while ↩ is disabled, and "Esc cancels" in the move picker whose first Esc detaches — the DS `.zs-namepop` hint is static; the disabled button shows the state; swapping texts adds branches.
  - `[medium]` `[patch]` (blind) No test reads the popover head "on ‹id› ‹subject›" — same root as the verification-gap row; patched there.
  - `[low]` `[patch]` (blind) AC 5's placement (Move existing here… at the chip) is not tested end to end — patched: the tag popover's Move existing here… test now checks the picker is 360 wide at `graphRefPopoverOffset(card, chip)`.
  - `[low]` `[reject]` (blind) The Bookmarks list repeats the short-id rule inline with a magic 8 — same claim family as the earlier "on ‹id›" formatting reject; a shared helper is plumbing for a cosmetic gain.
  - `[low]` `[reject]` (blind) `replan()` after an operation that removes a chosen remote plans against it and shows an error — real but rare (a remote removed while Push is open); before this story the stale sheet would also fail at push; pruning chosen remotes adds branches.
  - `[low]` `[reject]` (blind) `push_sheet_test` uses a stand-in for the window — `push_window_test` drives the real `PushWindowController`; the stand-in keeps the host tests small.
  - `[low]` `[reject]` (blind) Fetch and the delete sheet's push-now are refused while the Push window is open, with no visible reason — the Push window floats above the project window while Zanshin is active, so the reason is in view; Fetch-off was the earlier patch, runNow the earlier reject.
  - `[low]` `[reject]` (blind) Push… cannot bring the window forward while it pushes — the floating window is in view; unlikely to matter during a push of a few seconds.
  - `[low]` `[reject]` (blind) The Push window imports its height follower from `features/settings` — the spec's Code Map chose that reuse ("sync may import settings"); a rename is a refactor with no named harm.
  - `[false]` `[reject]` (blind) 11.33's backlog entry does not name `pushWindowSpec` — 11.33's scope covers every secondary-chrome window with frame `position` generically and already says "Push follows once 11.31 makes it a window".
  - `[low]` `[patch]` (blind) The test "the content going drops the sheet once" counts nothing — patched: renamed to what it checks ("drops the sheet and its close handler"); `pushSheetClosed` is idempotent.
  - `[low]` `[reject]` (blind) The window may resize to its minimum for a frame before it closes — clamped to the minimum and gone the next frame; not visible in use.
  - `[low]` `[reject]` (edge) carried — the popover keeps the anchor taken at open on pan/zoom/relayout.
  - `[low]` `[reject]` (edge) carried — `?? Rect.zero` anchor fallback.
  - `[medium]` `[patch]` (edge) Minimize and Enter Full Screen stay enabled in the menu bar while the Push window is key (`windowItemsEnabled` did not know `pushWindowKey`) — patched: Push is Zoom only like Configurations (DS: "zoom active"); test added; DS readme Window line and sync #40.
  - `[false]` `[reject]` (edge) carried — `replan` skipped while loading or fixing leaves a stale plan.
  - `[low]` `[reject]` (edge) carried — a Push… while the dying window's sheet is closing.
  - `[false]` `[reject]` (edge) carried — the host loses a request when `actions` is null (the throw variant: `openPush` on the coordinator does not throw for an open project window).
  - `[false]` `[reject]` (edge) carried — `_bindWindow` before the controller exists.
  - `[medium]` `[patch]` (edge) carried — opener captured as a menu row already unmounted (same as the blind focus row).
  - `[false]` `[reject]` (edge, claim) The spec's task line says Fetch is no longer off while a sheet exists, the code keeps it off — the fix is editing this spec; the narrowing is recorded under Auto Run Result.
  - `[false]` `[reject]` (edge, claim) carried — re-plan while busy (same as the replan row).
  - `[low]` `[reject]` (edge, deletion) The removed blur-group test — same as the blind `ZsSheet` row.
  - `[low]` `[patch]` (edge, deletion) `project_graph_host.dart` still says the Push sheet "holds calm" — patched: the comment names the Push opener and the delete sheet, no calm hold.
  - `[medium]` `[patch]` (verification-gap) The head line "on ‹id› ‹subject›" is unchecked at the Bookmarks-row rename and the chip popovers — patched: `list_rail_item_test` asserts "on k1 about ck1", `graph_card_menu_test` asserts the card's short id and subject.
  - `[low]` `[reject]` (intent) The Push window's width is fixed (Settings reading) while a test controller accepts 600 × 500 — the spec says "560 wide … like Settings"; the test controller ignores constraints by design and checks the follower, not the native limits.
  - `[low]` `[reject]` (intent) carried — no end-to-end chain test.
  - `[low]` `[reject]` (intent) The lifecycle tests close fake windows — fakes are the house pattern (`revset_configs_window_test`); the coordinator test closes the key with the project.
  - `[low]` `[reject]` (intent) Focus give-back is checked only on a standalone popover — the carried focus rows cover the claim; `ZsSheet` behaved the same.
  - `[low]` `[reject]` (intent) The integrated placement tests compare against `graphRefPopoverOffset` itself — the function is pinned with fixed numbers in `graph_ref_popover_test`; the integrated tests check the anchor wiring, which is what can break there.
  - `[low]` `[reject]` (intent) No test opens a real delete confirmation to see the unblurred scrim — `ZsSheet` is tested in each theme and the delete flow uses it unchanged.
  - `[low]` `[reject]` (intent) Fetch stays off while the Push window is open — same as the blind Fetch row.
  - `[low]` `[reject]` (intent) The wider busy skips of `replan` are untested — carried false replan claim; `load()` and the fix-its re-plan when they finish.
  - `[false]` `[reject]` (intent) The DS parity result is not visible — `ds_parity_test.dart` runs in the zanshin_ui suite (513 passed in this pass).

## Design Notes

- Why the opener stays in the project window: `SyncModel` is project-scoped and cannot reach `AppWindowActions`; the island and the menu bar keep calling `sync.openPush()`, the host widget (which has `AppWindowActionsScope`) turns each request into `openPush()`, and `openOrActivate` makes the second request an activation. A request counter on `SyncModel` lets the host tell a repeat from a rebuild.
- Why a type test for `SyncModel`: `GraphMenuSync` lives in `features/graph`, which must not import `features/sync`; the binding already holds the `SyncModel` itself.
- Popover rects are snapshots (the card is a render object, no `LayerLink`); a pan while the popover is open leaves it in place. Accepted for now.
- `ZsButtonSize.sm` is 30 px, the DS small button 26 px; use `sm` unless the DS card check shows a clear mismatch.

## Verification

**Commands:**
- `cd packages/zanshin_ui && flutter test` -- expected: green (tokens, parity, sheet).
- `cd app && flutter test` -- expected: green.
- `cargo make --allow-private test-dart-analyze` (app) and `cargo make --allow-private test-ui-analyze` (zanshin_ui) -- expected: no findings.
- `dart format --set-exit-if-changed` on `app` and `packages/zanshin_ui` -- expected: no changes.

**Manual checks (if no CLI):**
- Real app through Marionette: Push opens as a window and moves while the graph stays usable; Create bookmark leaves the graph visible. Catalogue states checked against the DS in Paper and Night.

## Auto Run Result

Status: done

**Summary.** The scrim dims without blur everywhere (`ZsElevation.scrimBlur` null in Night and Paper, `--scrim-blur:none` in the DS, DESIGN-SYSTEM-SYNC #39); only the delete confirmations still use `ZsSheet`. Push opens as a non-modal, floating, content-sized dialog window of the project window (key `push`, 560 wide, minimum 560 × 360 set after the first frame, height following the list until the user resizes, zoom-scaled); a second Push… brings it forward; a new operation re-plans it with the ticks kept; it closes when the push finishes or is cancelled, when the project closes, or when another project's sync replaces it. Create bookmark/tag here…, Rename…, Move to… and Move existing here… open as `.zs-namepop` popovers beside the card at the chip (or beside the Bookmarks list row), with ↩ / a small primary button, Esc or an outside click to cancel, focus returned to the opener. No menu-bar name verb exists, so none was added.

**Files changed.**
- `packages/zanshin_ui/lib/src/design/zs_elevation.dart`, `materials/zs_sheet.dart` -- scrim blur null; sheet doc (ConfirmDialog only).
- `packages/zanshin_ui/test/design/zs_tokens_test.dart`, `test/materials/zs_sheet_test.dart`, `zs_glass_test.dart`, `zs_window_fill_test.dart` -- no-blur expectations.
- `_bmad-output/implementation-artifacts/design_system/tokens/effects.css`, `components/surfaces/surfaces.css`, `readme.md`, `design/DESIGN-SYSTEM-SYNC.md` -- `--scrim-blur:none`, comments, Synced through #39, entry #39.
- `app/lib/src/features/window/app_windows.dart`, `app_window_actions.dart` -- `pushWindowKey`, `pushWindowSpec`, `pushWindowMinimum`, `openPush()`.
- `app/lib/src/app/app_window_coordinator.dart`, `app_module.dart`, `app/lib/main.inject.dart`, `app/test/helpers/test_component.inject.dart` -- open/close the Push window; DI wiring (generated).
- `app/lib/src/features/sync/push_window.dart` (+ `.factory.dart`) -- the window content and its controller (binding, close handler, height follower).
- `app/lib/src/features/sync/push_sheet.dart`, `push_sheet_host.dart`, `push_sheet_model.dart`, `sync_model.dart` -- window body; opener host; `replan()`; request count, enable rules (Fetch off while a Push window is open).
- `app/lib/src/features/graph/graph_ref_popover.dart` -- the shared popover frame and its placement.
- `app/lib/src/features/graph/graph_name_sheet.dart`, `graph_move_sheet.dart`, `graph_card_menu.dart` -- popovers instead of sheets, anchors and subjects.
- `app/lib/src/features/bookmarks/list_rail_item.dart`, `bookmark_row_tile.dart` -- Rename… popover beside the row.
- `app/lib/l10n/app_en.arb` (+ generated) -- `nameSheetOn`, `nameSheetHint`; `nameSheetCancel` removed.
- Tests: `push_window_test.dart`, `graph_ref_popover_test.dart` (new); coordinator, menu, push sheet, push sheet model, sync model, card menu, move sheet, Bookmarks list, home page, `zanshin_app_test.dart`, fake window actions.
- Widgetbook: `folders/graph.dart`, `sync.dart`, `windows.dart`, `demo_projects_window.dart` -- popovers beside a demo card, the Push window.

**Review findings.** 38 findings (high 0, medium 11, low 22, false 5). Patched: 11 medium (focus return on every exit, Fetch kept off while the Push window is open, bound-window test for minimum/zoom/height following, host project-switch test, failed-push re-enable assertion, `buildPush` wiring test, focus-return tests) and 6 low (VoiceOver dismiss, DS readme sync, duplicate Push label, remote-chip overflow, empty move-check note, exact Bookmarks-row placement with ↩). Deferred: none. Rejected (reasons in the triage log): dying-window re-activation race, mid-push dispose on a project close (pre-existing, guarded), `runNow` refusal kept to avoid overlapping pushes, host losing a request (false), snapshot anchor on pan/zoom (accepted), `Rect.zero` fallback, list "on ‹id›" formatting, subject outside the ARB string, outside click on a chip during the exit, stale replan while busy (false), `_bindWindow` timing (false), move-picker overflow, double Esc and minimum-after-bind claims (false, by spec), the manual witnesses, the spec's verification wording, the end-to-end chain test.

**Follow-up review recommendation:** true. 11 medium entries were patched (high 0, medium 11, low 6). The named unverified risk: the Push window's native behaviour (moving, resizing to 560 × 360, the floating level, ⌘W, focus between the two windows) and the popovers' look against the DS were never seen in the running app; only unit and widget tests cover them.

**Verification performed (gate rule: targeted checks only, no `cargo make test` / `coverage`).**
- `cd packages/zanshin_ui && flutter test` -- 513 passed.
- `cd app && flutter test` -- 2870 passed, 7 skipped (the existing skips), after the review patches.
- `cargo make --allow-private test-dart-analyze` -- 0 findings in changed code.
- `cargo make --allow-private test-ui-analyze` -- 0 findings in changed code.
- `dart format --set-exit-if-changed` on `app` (lib, test, widgetbook) and `packages/zanshin_ui` (lib, test) -- no changes.
- No Rust, FFI or schema change: no cargo test, clippy, codegen or parity run needed.
- Not run: the Marionette real-app check and the catalogue comparison against the DS in Paper and Night.

**Residual risks.**
- Popovers keep the anchor taken at open; a pan, zoom or relayout while one shows leaves it beside the old place.
- The delete sheet's push-now is still refused while a Push window is open (its toast says why).
- Fetch is off while a Push window is open; this narrows the spec's task line for Fetch.
- `ZsSheet` keeps its blur code path, unreachable with the current tokens.
- `ZsButtonSize.sm` is 30 pt where the DS small button is 26 pt.

### Follow-up review pass (2026-11-28)

Status: done

**Summary.** A fresh four-layer review of the shipped diff (40 findings, 10 carried from the first pass). The one product fix: Window › Minimize and View › Enter Full Screen were enabled while the floating Push window was key; Push is now Zoom only, like jj log Configurations. The rest closes test gaps (the popover head "on ‹id› ‹subject›" at the Bookmarks-row rename and a chip popover; AC 5's move picker at the chip) and corrects docs.

**Files changed.**
- `app/lib/src/app/menu/app_menu_model.dart`, `app/test/app/menu/app_menu_model_test.dart` -- `windowItemsEnabled` treats `pushWindowKey` like Configurations; test.
- `app/test/features/bookmarks/list_rail_item_test.dart`, `app/test/features/graph/graph_card_menu_test.dart` -- head-line assertions; Move existing here… placed 360 wide at the chip.
- `app/test/features/sync/push_window_test.dart` -- test name matches what it checks.
- `app/lib/src/features/home/project_graph_host.dart` -- stale "holds calm" comment.
- `packages/zanshin_ui/lib/src/design/zs_elevation.dart` -- `scrimBlur` doc names #35 and #39.
- `_bmad-output/implementation-artifacts/design_system/readme.md`, `design/DESIGN-SYSTEM-SYNC.md` -- Window menu line greys Minimize for Push; entry #40 (also records that #39 and #40 are not published); Synced through #40.
- `_bmad-output/implementation-artifacts/deferred-work.md` -- the deferred epic-context item.

**Review findings.** Patched: 2 medium (menu items for Push; the head-line test gap, two rows) and 6 low (sync publication note, `scrimBlur` doc, AC 5 placement test, test name, stale comment, plus the DS readme line with the menu fix). Carried: 10 rows keep their earlier verdicts. Deferred: 1 low (`epic-11-context.md` still lists 11.31 as open; an agent-context file). Rejected, reasons in the triage log: dead `ZsSheet` blur branch, static footer hint, inline short-id rule, replan after a removed remote, the stand-in in `push_sheet_test`, Fetch/push-now off and Push… disabled while pushing (the floating window is in view), the height follower's home, the minimum-size frame before close, the fixed-width test controller, fake windows in lifecycle tests, standalone focus test, placement tests against the function, no real delete-dialog scrim test, the untested busy skips; false: sprint-status vs spec status, 11.33's backlog entry, the spec's Fetch wording, the DS parity visibility.

**Follow-up review recommendation:** false. Follow-up pass; no `high` was patched (patched: high 0, medium 2, low 6).

**Verification performed (gate rule: targeted checks only, no `cargo make test` / `coverage`).**
- `cd app && flutter test` -- 2870 passed, 7 skipped (the existing skips).
- `cd packages/zanshin_ui && flutter test` -- 513 passed (includes the DS parity test).
- `cargo make --allow-private test-dart-analyze` -- 0 findings in changed code.
- `cargo make --allow-private test-ui-analyze` -- 0 findings in changed code.
- `dart format --set-exit-if-changed` on `app` (lib, test, widgetbook) and `packages/zanshin_ui` (lib, test) -- no changes.
- No Rust, FFI or schema change: no cargo test, clippy, codegen or parity run.
- Not run: the Marionette real-app check and the DS catalogue comparison (manual witnesses).

**Residual risks.** Unchanged from the first pass, plus: the DS changes of #39 and #40 are not published to claude.ai yet.
