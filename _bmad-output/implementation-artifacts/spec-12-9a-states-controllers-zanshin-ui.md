---
title: 'Story 12.9a — States refactored, controllers decoupled: zanshin_ui and zanshin_shell'
type: 'refactor'
created: '2026-11-21'
status: 'ready-for-dev'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-12-context.md'
  - '{project-root}/_bmad-output/implementation-artifacts/spec-12-7-widget-rules-zanshin-ui-no-di.md'
  - '{project-root}/_bmad-output/project-context.md'
warnings: ['oversized']
deferred: []
---

<intent-contract>

## Intent

**Problem:** Story 12.7 left 18 controllers in `packages/zanshin_ui` that hold the `State` that creates them (`_XController(this._state)`, reading `_state.widget` and `_state.context`), one helper that keeps a `BuildContext` (`_SliderInput.track`), ten `State`s without an accepted reason (`ZsMenuAnchor`, `ZsPresence`, `ZsSplitDivider`, `ZsTooltip`, `ZsTooltipBubble`, `ZsDisclosure`, `ZsSurface`, `FolderDropTarget` in `zanshin_shell`, `_RadioRow`, `ZsFieldListRow`) and three stateful test probes. Ralph decided (epics.md 12.h, 12.i; project-context.md § "Flutter widgets and their controllers"): controllers hold state and logic only, never the widget, the `State` or a `BuildContext`; `State`s without an accepted reason are refactored away where that changes no behaviour; public `zanshin_ui` API may change and every caller follows in this story.

**Approach:** Decouple every controller (inputs as call arguments, callbacks wired by the widget, lookups in the widget). Make `ZsMenuController` a caller-owned `ChangeNotifier` that holds the whole menu session, so `ZsMenuAnchor` turns stateless and reports `onClose` when it leaves the tree while open. Add one shared hover/press builder (the one `State` that remains on purpose). Turn `ZsPresence`, `ZsTooltipBubble`, `ZsDisclosure`, `FolderDropTarget`, `_RadioRow`, `ZsFieldListRow` and the three probes stateless. Keep `ZsSplitDivider`, `ZsTooltip` and `ZsSurface` as behaviour-preserving exceptions with a WHY that names the behaviour.

## Boundaries & Constraints

**Always:**
- No change of behaviour: same look, layout, painting, keys, semantics identifiers/labels/roles, keyboard, focus, hover, press, gestures, timings, event order and rebuild scope. Tests change only where an API changed (a required controller, `ZsDisclosure.open`), where a probe is rewritten, or where a new test covers a moved path.
- Controller rule (P1–P6, Design Notes): no field of type `Widget`/widget class, `State` or `BuildContext` in any controller, helper or model class in `packages/zanshin_ui/lib` and `packages/zanshin_shell/lib`; no `State` copies `widget` into a controller. A `TickerProvider` handed to a controller is fine.
- Public API changes, exactly these: `ZsMenuController` becomes a `ChangeNotifier` (owners dispose it); `ZsMenuAnchor.controller`, `ZsMenuButton.controller`, `ZsSplitButton.controller` become `required`; `ZsDisclosure.open` becomes a required `bool` and `initiallyOpen` goes; a public static `ZsTooltip.markClosed(Duration warmFor)` for hosts of a `ZsTooltipBubble`; the new exported `ZsHoverPressBuilder`. Everything else public keeps its call syntax (`ZsMenuPanelState.controller` stays public).
- Every caller follows in this story: `packages/zanshin_ui` (lib, test), `app/lib`, `app/widgetbook`, `app/test`. A new `ZsMenuController` in `app` is owned by an object that already exists with a fitting lifetime (Code Map lists the owner per site) and disposed there; per-row anchors get one controller per row key (a map like the owner's existing per-id focus maps, pruned the same way where the owner prunes).
- Kept `State`s carry `// WHY:` + ignore: an accepted reason (vsync, an owned `FocusNode`, an owned text/scroll/animation controller; tests: a harness driving the widget under test through `setState`), or the behaviour removal would change (the three exceptions and `ZsHoverPressBuilder`). No story or decision ids in new or changed comments.
- Absolute paths; never a bare `cd`; jj only in temp folders this run creates. Edit/Write for files.

**Never:** DI in `zanshin_ui`/`zanshin_shell`. Closure-typed fields, static widget methods or functions passed in as a dodge for `avoid_widget_methods`. New `StatefulWidget`s in `app`. Refactoring `app`'s own controllers beyond what an API change forces (Story 12.9b). File splits/renames (Story 12.9). Changing `linter/*.yaml`. The full gate (`cargo make test` / `test-full` / `coverage`).

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Menu anchor leaves the tree while open | anchor unmounted with its menu open (RawMenuAnchor closes with `inDispose` and calls no `onClose`) | the anchor's latest `onClose` runs once; `controller.isOpen` reads false; listeners hear it after the frame (not during unmount) | controller already disposed by its owner → no call, no assert |
| Menu controller handed to a new anchor | `controller: b` replaces `a` | `a`'s open session ends as above; `b` drives the menu | none |
| `ZsMenuController.open` with no anchor | no anchor attached | nothing happens (as before) | no assert |
| Presence closes, reopens, is removed | `open` true → false → true within `exit`; removed mid-exit | same as `zs_presence_test.dart`: layer kept `exit` with `closing: true`, then gone; reopening keeps the element; removal leaves no timer | builder may be called while hidden; its result is not mounted |
| Bubble closing | a `ZsTooltip` bubble or the inspector's copy bubble starts to leave | the shared warm window starts at that moment, as before | a host that removes its bubble without reversing (graph canvas) reports nothing, as before |
| Disclosure toggled | `open` given, header activated / → / ← | `onToggle(next)` runs; the disclosure shows what `open` says | `onToggle` null → nothing changes |
| Hover/press ends with the element | a row under a still pointer leaves the tree | its hover/press is gone; a new row at that place starts unhovered | none |
| Folder drop target moves views / unmounts | `View.of` changes; target unmounted | dispatcher released for the old view, retained for the new one; released on unmount | none |

</intent-contract>

## Code Map

Baseline `25a3b1eb` (record exact `dart analyze` / `dcm analyze` / test counts before editing). Controllers that hold their `State` today (class line, creating `State` line), what they read, and the decoupled shape (from the planning survey):

- `packages/zanshin_ui/lib/src/controls/zs_control_core.dart` -- `_CoreController` `:203` (made `:167`). Reads `statesController`, `focusNode`, `enabled`/`disabledReason`, `busy`, `selected`, `error`, `onActivate`, `activateOnKeys`, `ZsAppearance.of(context).inactive`. Shape: `attach`/`follow` take the given states controller/focus node and the flags (old values passed in, or compared with what it last applied); `followAppearance(bool inactive, …)`; handlers take `interactive`/`activateOnKeys`/`onActivate` from `_CoreBody`'s closures; `_CoreBody` gets the widget as a field. Base of nearly every control: keep event order exactly.
- `zs_text_field.dart` -- `_TextFieldController` `:424` (`:394`), `_SearchFieldController` `:781` (`:751`): resolve and keep the given/own text controller, focus node, states controller from `attach`/`follow` arguments; `look`/`style` pure; keys and `clearQuery(onChanged:, onClear:)` wired in the bodies' build; bodies get the widget. Uses `ZsMenuPanel` for its context menu (constructor unchanged).
- `zs_menu.dart` -- `ZsMenuController` `:159`, `_MenuAnchorController` `:315` (`:276`), `ZsMenuPanelController` `:673` (`:643`, public field `controller`). Panel reads `highlight`, `closing`, `entries`, `blink`, `onActivated`, `takeFocus`, `submenu`, `onDismiss`, `onPointerEnter`, motion tokens (`durBlink`, `delaySubmenu[Out]`, `durTypeahead`); timers and the `_hi` setter need `closing`/`entries` → last-applied values from `_attach`/`_follow` arguments; `onActivated` captured as an argument when activation starts; `_Panel`/`_PanelRow` get the widget. `zs_select.dart:401` calls `currentState?.controller.activateEntry(i)` — pass what it needs as arguments. Test probe `_FocusProbe` `test/controls/zs_menu_test.dart:890` (used `:433`).
- `zs_menu_button.dart:71`, `zs_split_button.dart:89` -- build a `ZsMenuAnchor` without a controller today.
- `zs_select.dart` -- `_SelectController<T>` `:210` (`:192`): reads `focusNode`, `onChanged`, `disabledReason`, `options`, `value`, `mono`, `onCustom`, `placement`, `zsStrings`, `rowStep`; entries/row height/geometry computed in the bodies from the widget; `focusFor(given)` keeps the own node.
- `zs_segmented.dart` -- `_SegmentedController<T>` `:222` (`:132`): `syncNodes(count)`; `tabStop`/`selected` pure; `handleKey(event, …)`/`choose(i, …)` wired in build; `_Segment` gets the widget.
- `zs_radio.dart` -- `_RadioController<T>` `:120` (`:91`) reads only `statesController`; `_RadioBody` gets the widget. `_RadioRow` `:322` keeps `_hovered` via `MouseRegion` setState (`:350`) → `ZsHoverPressBuilder`.
- `zs_field_list.dart` -- `ZsFieldListRow` `:133` keeps `_hovered`/`_pressed` (`:183`–`:217`) → `ZsHoverPressBuilder` (same nesting: `Semantics` › `MouseRegion` › `Listener` › `GestureDetector`). `ZsFieldListController` holds no State (leave).
- `zs_disclosure.dart` -- `_DisclosureController` `:97` keeps the uncontrolled flag → removed with the mode; `ZsDisclosure` stateless; activation calls `onToggle?.call(next)` when `next != open`.
- `zs_confirm_dialog.dart` -- `_ConfirmKeys` `:217` (`:104`) reads `tone`, `busy`, `onCancel`, `onConfirm` → keep only the two `FocusNode`s (as `_ToastNodes`, `zs_toast.dart:198`); the rest closures over `widget` in build.
- `zs_slider.dart` -- `_SliderInput` `:233` holds `ZsSlider slider` and `BuildContext? track`, made per build (`:141`, `:293`) → no widget/context fields; the box comes from the `Listener` closure at event time.
- `zs_scroll_area.dart` -- `_ScrollAreaView` `:151` (`:93`): keep controllers from `attach`/`follow` arguments (hit-test, post-frame and listener paths need them); `readShell(context)` also hands `delayScrollHide`; `_AreaBody` already gets `area`. `_BarDrag` `:558` holds the view only (ok).
- `zs_resize_edge.dart` -- `_EdgeDrag` `:166` (`:138`, `AnimationController(vsync: _state)`): vsync as `TickerProvider` argument; methods take the widget values, motion, `hasOverlay`, the box; reset ticks reach `onChanged`/`onChangeEnd` through a listener the State registers on the reset controller (reads `widget` when it runs); `dispose` gets what it reports as arguments.
- `zs_split_divider.dart` -- `_SplitDrag` `:134` (`:110`): methods take the widget values, `hasOverlay`, the box; `_SplitBand` already gets `divider`. `ZsSplitDivider` keeps its `State` (exception, Design Notes).
- `zs_tooltip.dart` -- `_TooltipFocus` `:183` (`:129`): `handleFocusChange(focused, delay)`; `position` a top-level function of `(layout, placement)`; keeps the `RawTooltip` key and the focus timer; new `watch(animation, warmFor)` listens to the `RawTooltip` animation's status and marks the warm window on reverse. `_BubbleClosing` `:393` goes; `ZsTooltipBubble` `:256` stateless. `ZsTooltip` keeps its `State` (exception).
- `zs_presence.dart` -- `_PresenceTimer` goes; `ZsPresence` stateless on a `TweenAnimationBuilder<double>` (Design Notes). Tests `test/controls/zs_presence_test.dart` unchanged and green.
- `zs_badge.dart` -- `_BadgeMotion.start(widget, context)` takes arguments only (compliant; may take `ZsMotion` instead of the context).
- `materials/zs_sheet.dart` -- `_SheetController` `:209` (`:116`, vsync): `start(viewId, motion)`, `run/follow` with `closing`, `busy`, `initialFocus` arguments; `onClosed` reached from a listener the State registers or an argument; `_SheetPanel` gets the widget and builds the Esc action in build.
- `materials/zs_surface_transition.dart` -- `_SurfaceMotion` `:161` (`:113`, vsync): `start/run(motion, closing, surfaceMotion)`; `onClosed` as for the sheet.
- `materials/zs_surface.dart` -- `_ZsSurfaceState` `:105` GlobalKey reparents the content when the filter/opacity wrapper comes or goes. Keeps its `State` (exception): tests assert no `BackdropFilter`/`ClipRRect`/`Opacity` unless needed (`test/materials/zs_glass_test.dart:266`–`:316`, `zs_fade_test.dart:139`–`:158`, `zs_menu_material_test.dart:39`).
- `test/materials/zs_fade_test.dart:18`, `test/materials/zs_glass_test.dart:114` -- `_Probe`s count `initState`s / read `tester.stateList` → stateless; compare `tester.element(...)` identity.
- `packages/zanshin_shell/lib/src/folder_drop_target.dart` -- `_FolderDropTargetState` `:65` retain/release by `View.of(context).viewId` → `RenderFolderDropTarget` gets the view id in `createRenderObject`/`updateRenderObject` (retain on create and on change, release old on change and in `dispose`, where it already calls `forget`). Tests `packages/zanshin_shell/test/folder_drop_target_test.dart`.
- `packages/zanshin_ui/lib/zanshin_ui.dart` -- barrel: export `ZsHoverPressBuilder`.

App callers (owner of each new `ZsMenuController`; "+dispose" = owner's `dispose` must dispose it):
- `app/lib/src/features/settings/remotes_group.dart:277` per remote → `_RemotesController` `:78` (map by name beside its `_more` focus map; dispose all) — uses `onOpen`/`onClose`.
- `app/lib/src/features/settings/immutable_page.dart:153` single → `SettingsViewModel` (`settings_view_model.dart:331`, `dispose` `:460`), already passed as `vm`.
- `app/lib/src/features/projects/projects_tree.dart:1274` per row → `ProjectsTreeController` `:249` (per-id map like `_moreFocusFor` `:450`, pruned like `:455`–`:462`, disposed like `:1041`).
- `app/lib/src/features/projects/project_capsule.dart:115` → `controller: widget.menuController ?? <own>`, the own one created and disposed by `_CapsuleMenu` `:157`.
- `app/lib/src/features/graph/inspector_diff.dart:1368` `_DiffOptionsMenu` (`ZsMenuButton`) → new `InspectorDiffView` parameter passed by its hosts: `graph_inspector.dart:3579` (`_ChangesController` `:3031`), `undo_timeline/operation_changes.dart:1132` (`OperationChangesModel` `:163`), `app/widgetbook/folders/graph.dart:2397` (`_WhitespaceIgnoredModel`), `app/test/features/graph/inspector_diff_test.dart` helpers (~`:2232`, ~`:2611`).
- `inspector_diff.dart:1601` `_DiffBodyController.menu` +dispose (`:1765`).
- `app/lib/src/features/graph/graph_inspector.dart:2706` per ref chip in `_Chips` (gets `refs`, `tags`, `drag` today; built `:1606`) → `_Chips` also gets the `InspectorViewModel` (`:99`, `dispose` `:1349`), which keeps one controller per chip identity (kind and name) in a map disposed with it (not pruned, like `_RemotesController`'s focus map); `:2895` Squash `ZsSplitButton` in `_Actions` → a controller on the same `InspectorViewModel` (`_Actions.model`); `:3066` `_ChangesController.menu` +dispose (`:3328`); `:4593` composer `ZsSplitButton` → `_ComposerController` `:4251` (+dispose `:4355`).
- `app/lib/src/features/graph/graph_card_menu.dart:849` `_MenuHostController.menu` +dispose (`:944`).
- `app/lib/src/features/bookmarks/bookmark_list_view.dart:704` per row → `_RowTileController` `:722` (+dispose via `_HoverFocus` `:512`).
- `app/widgetbook/folders/controls.dart` -- `_OpenMenuModel` `:1077` +dispose; `_menuInteractive` `:1099`, `_menuButtonInteractive` `:1169`, `_splitButtonInteractive` `:1259` → a demo model through `catalogueViewModelFactory` (the `_Stateful`/`_Value` or `_OpenMenu` pattern); matrix cells `:1131`, `:1145`, `:1210`, `:1228`, `:1241` → `cell.own(...)` on `_MatrixCellModel` `:220`; disclosure demos `:1821` (passes `open`), `:1835` (uncontrolled → `_Stateful<bool>`, as `:384`).
- `app/widgetbook/folders/graph.dart` -- `_CardMenuOpenModel` `:2736` (add `dispose`), `_FileMenuModel` ~`:2781` +dispose; `app/widgetbook/folders/projects.dart:304` `_CapsuleMenuOpenModel` +dispose.
- `app/lib/src/features/graph/graph_inspector.dart` `_CopyIdController.copy()` (~`:1889`–`:1891`, `await fade.reverse()`) → call `ZsTooltip.markClosed(warmFor)` where the reverse starts. `graph_canvas.dart:2107` `_TipBubble` never reverses: unchanged.
- `app/test/app/zanshin_marionette_test.dart:28` -- `ZsDisclosure()` object pattern: follow the `open` type change if it reads it.

## Tasks & Acceptance

**Execution:**
- `packages/zanshin_ui/lib/src/controls/zs_hover_press_builder.dart` (new) + barrel -- `ZsHoverPressBuilder({required builder(context, hovered, pressed), cursor = MouseCursor.defer})`: `MouseRegion` › `Listener` (primary-button down → pressed; up/cancel → released) › `builder`; its `State` with a WHY (a `MouseRegion` that leaves the tree reports no exit, so hover and press must end with this element) -- the one sanctioned remaining `State`; 12.9b's `_CollapseButton`, `_ClearButton`, `_ListItem`, `_MaskRow` use it.
- `zs_menu.dart`, `zs_menu_button.dart`, `zs_split_button.dart`, `zs_select.dart`, `test/controls/zs_menu_test.dart` (+ every zanshin_ui test building these) -- `ZsMenuController` as described (Design Notes); anchor stateless with required controller and the unmount report; panel and select controllers decoupled; `_FocusProbe` stateless (records the focus on its first build).
- `zs_control_core.dart`, `zs_text_field.dart`, `zs_segmented.dart`, `zs_confirm_dialog.dart`, `zs_slider.dart`, `zs_radio.dart`, `zs_field_list.dart`, `zs_disclosure.dart` -- decouple; `_RadioRow` and `ZsFieldListRow` on `ZsHoverPressBuilder`; `ZsDisclosure` controlled-only, stateless; its tests host `open` with Flutter's `StatefulBuilder` (no new `State` class).
- `materials/zs_sheet.dart`, `materials/zs_surface_transition.dart`, `materials/zs_surface.dart` (WHY only), `zs_scroll_area.dart`, `zs_resize_edge.dart`, `zs_split_divider.dart`, `zs_tooltip.dart`, `zs_presence.dart`, `zs_badge.dart`, `test/materials/zs_fade_test.dart`, `test/materials/zs_glass_test.dart` -- decouple; exceptions' WHYs; presence and bubble stateless; probes stateless.
- `packages/zanshin_shell/lib/src/folder_drop_target.dart` (+ its test if needed) -- registration in the render object; `FolderDropTarget` stateless.
- `app/lib/**`, `app/widgetbook/**`, `app/test/**` -- the caller changes listed in the Code Map, nothing more.
- Tests -- add a test where a moved path loses its only coverage: anchor unmounted while open reports `onClose` once and `isOpen` false; `ZsHoverPressBuilder` (hover and press reach the builder; a removed row's look does not carry over); folder drop target release on view change/unmount (if not covered); disclosure → / ← / activation through `onToggle`.
- `_bmad-output/implementation-artifacts/deferred-work.md` + `deferred:` -- every question for Ralph, mirrored per the run's rule.

**Acceptance Criteria:**
- Given the witness search (Verification), when run over `packages/zanshin_ui/lib` and `packages/zanshin_shell/lib`, then it finds no controller/helper field of type `State`, widget or `BuildContext` and no `widget` copied into a controller.
- Given every `avoid_stateful_widget` / `avoid-unnecessary-stateful-widgets` ignore left in both packages (lib and test), when read, then its WHY names an accepted reason, or it is `ZsHoverPressBuilder`, `ZsSplitDivider`, `ZsTooltip` or `ZsSurface` with the behaviour removal would change.
- Given `dart analyze` and `dcm analyze` per package (`zanshin_ui`, `zanshin_shell`, `app`, each alone), when run, then nothing is new against the baseline (`zanshin_ui`: only the 13 `prefer_single_widget_per_file`, +1 allowed if the new file is counted there; `zanshin_shell` 0).
- Given `flutter test` in `zanshin_ui`, `zanshin_shell` and `app` (via `cargo make test-app`), when run, then all are green with at least the baseline counts.
- Given the catalogue, when Marionette drives the control pages (states matrix, menus, menu/split buttons, select, text field, disclosure, split divider, tooltips) in Paper and Night, then they behave as before; what Marionette cannot reach (hover) is recorded.

## Spec Change Log

## Review Triage Log

## Design Notes

**Controller rules (apply to every controller in both packages).**
- P1 A controller holds its own state, the Flutter objects it owns (focus nodes, animation controllers built with a `TickerProvider` argument, `OverlayPortalController`s, timers) and values handed in by calls.
- P2 The `State` calls it from its lifecycle methods with plain arguments: `attach(given: widget.statesController, disabled: …)`, `follow(oldGiven: oldWidget.statesController, given: widget.statesController, …)`, `appearance(inactive)`. Values a timer, listener, post-frame or hit-test path needs are kept as the last values handed in.
- P3 Body widgets get the widget (or the values they need) as fields from the `State`'s build.
- P4 Widget callbacks run from the body's build closures (`onTap: () => core.activate(widget.onActivate, interactive)`; arrow closures pass DCM's `prefer-extracting-callbacks`). A callback that runs later is passed as an argument when the work starts, or read by a listener the `State` adds in `initState` to a listenable the controller owns (the closure reads `widget` when it runs; no removal needed when the controller disposes that listenable). No closure-typed fields in a `State`.
- P5 Lookups (`ZsMotion.of`, `ZsAppearance.of`, `View.of`, `Overlay.maybeOf`, `findRenderObject`, `zsStrings`) happen in the `State` or body and reach the controller as arguments.
- P6 A controller's own `_disposed` flag that guards its timers and listeners stays; its comment no longer calls it a stand-in for `mounted`.

**`ZsMenuController`.** A `ChangeNotifier` that owns the `RawMenuAnchor`'s `MenuController`, the opener, `closing`, the refocus flag and the exit's hide callback (everything `_MenuAnchorController` holds now). `isOpen` (also while leaving), `open({position})`, `close()` keep their meaning; it notifies where the anchor rebuilt and also when the menu is gone, so `isOpen` listeners hear the close. `ZsMenuAnchor` builds a `ListenableBuilder` on it; `onOpen`/`onClose` are wired in build. A private render-object widget around the anchor's overlay tells the controller when the anchor leaves the tree (its render object's `dispose`) or switches controllers; if a session is open (opened, no `onClose` yet) it ends it, runs the anchor's latest `onClose` (held by the render object, updated per build) and notifies listeners in a microtask (never during unmount). `open` with no anchor attached does nothing. Owners create it, hand it to one anchor at a time and dispose it.

**`ZsPresence` without a State.** `TweenAnimationBuilder<double>(tween: Tween(end: open ? 0 : 1), duration: exit, child: builder(context, !open), builder: (_, t, child) => open || t < 1 ? child! : const SizedBox.shrink())`. A ticker started in a frame takes that frame's timestamp, so `pump(exit)` ends the exit exactly as the `Timer` did; each change runs the full `exit` from the current value; the child is built once per presence build, not per tick. Differences: the exit is frame-driven (a muted `TickerMode` would hold it; neither package nor `app` uses one), and the builder may be called while hidden (its result is not mounted; the planning survey found no builder that throws on construction).

**Behaviour-preserving exceptions (keep the `State`, WHY names the behaviour).**
- `ZsSplitDivider`: it forgets its reported value on every new widget the parent passes (only `didUpdateWidget` sees that; a caller-owned controller would keep a value the parent ignored), and a drag cut short by removal must hide the window-wide cursor portal with the element.
- `ZsTooltip`: the keyboard-focus timer must be cancelled when the element goes; a timer kept elsewhere outlives it. It also hosts its bubble's closing report now.
- `ZsSurface`: dropping the `GlobalKey` means keeping the clip, filter and opacity always in the tree, which changes the tree its tests assert ("no filter unless needed").

**Parallel work.** Three disjoint groups by file: menus (zs_menu, zs_menu_button, zs_split_button, zs_select + the app/widgetbook/test menu callers), core (zs_control_core, zs_text_field, zs_segmented, zs_confirm_dialog, zs_slider, zs_radio, zs_field_list, zs_disclosure, the hover/press builder + disclosure callers), motion/materials (sheet, surface transition, surface, scroll area, resize edge, split divider, tooltip + copy-id host, presence, badge, the two `_Probe` tests, `zanshin_shell`). Shared files (`app/widgetbook/folders/controls.dart`, `graph_inspector.dart`) are edited region by region; on "modified since read", re-read and redo.

## Verification

**Commands** (`R=/Users/ralph.bergmann/development/projects/privat/Zanshin`; absolute paths, no `cd`):
- Witness: `rg -n "this\._state\b|_state\.widget|_state\.context|get _widget\b|BuildContext\??\s+\w+;" $R/packages/zanshin_ui/lib $R/packages/zanshin_shell/lib` -- expected: no output; plus `rg -n "^\s+(final |late (final )?)?(_\w+State|State<\w+>)(<[^>]*>)?\??\s+_?\w+;" $R/packages/zanshin_ui/lib $R/packages/zanshin_shell/lib` -- expected: no output; plus a read of every class that `extends ChangeNotifier` or is named `_*Controller`/`_*Drag`/`_*Motion`/`_*Focus`/`_*View` in both packages for widget-typed fields -- expected: none.
- Ignores: `rg -n -B3 "avoid_stateful_widget|avoid-unnecessary-stateful-widgets" $R/packages/zanshin_ui $R/packages/zanshin_shell` -- expected: each WHY as in the AC.
- `dart analyze` with working directory `$R/packages/zanshin_ui`, `$R/packages/zanshin_shell`, `$R/app` (one at a time) -- expected: nothing new.
- `dcm analyze --root-folder=$R $R/packages/zanshin_ui`, then `$R/packages/zanshin_shell`, then `$R/app` -- expected: nothing new.
- `dart format --output=none --set-exit-if-changed $R/packages/zanshin_ui $R/packages/zanshin_shell $R/app` -- expected: exit 0.
- MCP `run_tests` for `zanshin_ui` and `zanshin_shell`; `cargo make test-app` -- expected: green.

**Manual checks:**
- Marionette in the running catalogue (`launch_app` with target `widgetbook/main.dart` in `$R/app`, then `zanshinCatalogue.open`): the pages named in the AC, in Paper and Night.
