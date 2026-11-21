---
title: 'Story 12.7 — Widget rules: zanshin_ui and zanshin_shell, without DI'
type: 'refactor'
created: '2026-11-21'
status: 'done'
baseline_revision: '1f1b9dd1423118fec21f20cb22715b80f96d13d9'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-12-context.md'
  - '{project-root}/_bmad-output/implementation-artifacts/spec-12-6-widget-rules-graph-inspector-search.md'
  - '{project-root}/../lints/README.md'
warnings: ['oversized']
deferred:
  - 'ZsMenuAnchor (zs_menu.dart) keeps a State for its RawMenuAnchor MenuController, the ZsMenuController it makes when none is given, and whether the menu leaves; proposal: accept, or make ZsMenuController a ChangeNotifier that owns the MenuController and require every caller to pass one (public API change in every caller)'
  - 'ZsPresence keeps a State for its exit Timer; proposal: accept, or a presence controller owned by each caller (public API change)'
  - 'ZsTooltip keeps a State for its RawTooltip GlobalKey and focus timer, ZsTooltipBubble for its closing-animation listener; proposal: accept, or let the hosts (RawTooltip builder, the graph affordance layer) report the closing (touches ZsTooltip and the graph)'
  - 'ZsSplitDivider keeps a State for its cursor OverlayPortalController, the drag and the value last reported; proposal: accept, or a divider controller owned by each caller (public API change)'
  - '_RadioRow (zs_radio.dart) and ZsFieldListRow keep a State so their hover/press looks end with their element (same case as 12.5''s _CollapseButton and 12.6''s _ClearButton); proposal: accept "interaction looks that end with the element", or a shared hover/press builder in zanshin_ui'
  - 'ZsDisclosure keeps a State for its uncontrolled open flag; proposal: accept "an uncontrolled value the widget keeps", or drop the uncontrolled mode so callers always pass open (public API change)'
  - 'ZsSurface keeps a State for the GlobalKey that carries the content''s state across the filter coming and going; proposal: accept, or always keep the clip and filter in the tree (an identity filter: more painting, and the "no filter in the tree" contract goes)'
  - 'FolderDropTarget (zanshin_shell) keeps a State to retain/release its view with the drop dispatcher; proposal: accept, or register the view in RenderFolderDropTarget (create, update, dispose) — a render-object change'
  - 'Marionette check partial: driven in Paper and Night — the button state matrix (forced hover, press, focus), select (open, keyboard pick, focus back on the trigger), menu (open, keyboard to the Copy submenu, Esc), text field (focus, text, error border), scroll area (scroll, bar), resize edge (drag 300 → 340), split divider (drag; the demo clamps to its maximum, 22 %); not driven: hover looks (no hover in Marionette); tests cover them'
  - summary: >-
      Three zanshin_ui test harness widgets keep a State because the test observes that State, a reason outside the accepted list.
    evidence: |-
      _FocusProbe reports the focus from initState; zs_fade_test's _Probe counts its initStates; zs_glass_test's _Probe is read with tester.stateList to check the same States survive. None drives the widget under test through setState. Proposal: accept "a probe whose State is what the test observes", or rewrite the tests without a stateful probe (more test code, same assertions).
    location: >-
      packages/zanshin_ui/test/controls/zs_menu_test.dart:886, packages/zanshin_ui/test/materials/zs_fade_test.dart:18, packages/zanshin_ui/test/materials/zs_glass_test.dart:114
    severity: low
    resolved: >-
      2026-11-21 — fixed (spec-12-9a-states-controllers-zanshin-ui, commit 4e10f664): _FocusProbe records the focus on its first build and both _Probes are stateless; the tests compare elements.
  - summary: >-
      The catalogue's split divider demo can get a maximum below its minimum in a narrow window, so the divider clamps and does not drag.
    evidence: |-
      app/widgetbook/folders/controls.dart:843-844 sets min 220 and max room - 320 (side by side); for room < 540 the maximum is below the minimum. Pre-existing; seen in the Story 12.7 Marionette check (clamped at 22 %).
    location: >-
      app/widgetbook/folders/controls.dart:843
    severity: low
    resolved: >-
      2026-11-21 — fixed (spec-12-8-widget-rules-catalogue-tests, commit 8f8f5032): the side-by-side sample is now 720 px long (max 388 above min 220), so the divider drags; a smoke test covers it.
---

<intent-contract>

## Intent

**Problem:** `inject_lints` reports 160 findings in `packages/zanshin_ui` (`avoid_widget_methods` 125, `avoid_stateful_widget` 35: 31 in `lib`, 4 test harness widgets) and 1 in `packages/zanshin_shell` (`FolderDropTarget`); DCM reports 18 `prefer-extracting-callbacks` (17 in `zanshin_ui/lib`, 1 in `zanshin_shell/test/folder_drop_target_test.dart:326`) and 5 `always-remove-listener` (`zs_control_core.dart:211`, `zs_text_field.dart:419`, `:423`, `:711`, `:715`). Neither package has inject.dart, and neither gets it.

**Approach:** Story 12.6's pattern without DI and without any change of behaviour: build helpers become private widgets, pure computations become getters, top-level private functions or private helper classes, and logic plus interaction state (hover, press, open, selection, timers) move into a private `ChangeNotifier` controller the remaining `State` creates and disposes, reached by tear-offs. A `State` stays only where Flutter needs one (a `vsync`, a `FocusNode`, a text, scroll or animation controller) with a reasoned ignore.

## Boundaries & Constraints

**Always:** No change of behaviour: same look, layout and painting, same keyboard, focus, hover, press, scroll and gesture behaviour, same semantics identifiers, labels and roles, same timings (timers, animation durations, post-frame callbacks), same order of listener adds/removes and disposal, same rebuild scope (`setState` → `notifyListeners` with one `ListenableBuilder` around the same subtree, never narrower or wider; or the `State` listens to its controller and calls `setState` itself where the whole `build` was the scope). No change to a control's public API: constructors, parameters, public classes and public methods of non-widget classes stay; exported names stay importable with the same call syntax. `ZsMenuPanelState` stays public; its `activateEntry` moves behind a `controller` getter (a public controller class with a private constructor, as 12.6's `RevsetConfigsWindowController`), and `zs_select.dart:398` follows. `ZsMenuController` keeps its API and points at the new anchor controller. `ZsToast.withActionFocusSkip(bool)` keeps its call syntax for `app/lib/src/features/shell/shell_toast.dart:407` and `zs_toast_test.dart:140` (an extension in `zs_toast.dart`, exported with it). `ZsAppearanceOverride.applyTo` moves to `ZsAppearance` (its only caller is `zs_root.dart:41`). Ignores only as `// WHY: <reason>` on the line above `// ignore: inject_lints/avoid_stateful_widget`; an accepted reason is a `vsync`, a `FocusNode`/`FocusScopeNode` it owns, a text, scroll or animation controller it owns, or (tests) a harness that drives the widget under test through `setState`; a `State` kept for any other reason (a `Timer`, an `OverlayPortalController`, a self-created `ChangeNotifier`, hover/press looks that must end with the element) ends its WHY line with "no accepted reason, for Ralph" and is listed in `deferred:`. A widget only its file uses is private. Every question for Ralph goes to `deferred:` and to `deferred-work.md` under `## Surfaced in Story 12.7 (bmad-build-auto, 2026-11-21)`. Absolute paths; never a bare `cd`.

**Never:** DI (inject.dart) in either package. Touch `app/` beyond a symbol a change here forces (none expected). Touch `app/widgetbook/` (Story 12.8). Fix `prefer_single_widget_per_file` (13 in `zanshin_ui`) or `prefer-match-file-name` (Story 12.9), or add a new finding of them. Change render objects or painters beyond what a moved method forces. Static widget methods, closure-typed fields or functions passed in as a dodge for `avoid_widget_methods`. Change `linter/*.yaml`. Run the full gate (`cargo make test` / `test-full` / `coverage`).

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Build helper | `_row`, `_anchor`, `_trigger`, `_list`, `_segment`, `_bar`, `_box`, `_paint`, `_part`, `_sheet`, `_header`, `_tooltip`, `_text`, `_thumb`, `_picture`, … | private `StatelessWidget` in the same file taking what it read as fields | none |
| Pure computation | `_look`, `_style`, `_shape`, `_clamp`, `_share`, `_snap`, `_format`, `_along`, `_trackLength`, `_geometry`, `_position`, `_color`, `_selectionColor`, `_id`, … | getter, top-level private function, or method of a private non-widget class | none |
| Logic, handler, listener, timer | `_open`/`_close`, `_handleKey`, `_press`/`_release`, `_pointer*`, `_drag*`, `_hover`, `_changed`, `_seed`, `_run`, `_onTick`, `_unmount`, `_enter`/`_gone`, … | method of a private controller; the tree takes a tear-off; `setState` → `notifyListeners` | keep the old guards (`mounted` → the controller's disposed flag, set first in `dispose`), old order of notify, post-frame callbacks and awaits |
| State Flutter needs | `vsync` (badge, checkbox, switch, focus ring, progress bar, skeleton, resize edge, spinner, segmented, surface transition, sheet), owned `FocusNode`s (control core, select, radio, menu panel, confirm dialog, toast, segmented, scroll area, text/search field), owned scroll/text controllers (select, text field) | `State` kept with `// WHY:` + ignore; only lifecycle methods and `build` stay; Flutter objects may live in the controller, built with the `State` as `vsync` | none |
| State without such an object | `_ZsMenuAnchorState`, `_ZsTooltipState`, `_ZsTooltipBubbleState`, `_ZsSliderState`, `_ZsPresenceState`, `_ZsDisclosureState`, `_ZsFieldListRowState`, `_ZsSurfaceState`, `_RadioRowState`, `_Bar`, `_ZsSplitDividerState`, `_FolderDropTargetState` (verify each) | `StatelessWidget` when its state can live in a listenable its parent already owns or is handed; otherwise keep the `State` with "no accepted reason, for Ralph" | none |
| `always-remove-listener` | re-subscription in `didUpdateWidget` | add/remove pair inside the controller (or a paired `_subscribe`/`_unsubscribe` the `State` calls); removal happens at the same moment as before | none |
| Test harness | `test/materials/zs_glass_test.dart:117` `_Probe`, `test/materials/zs_fade_test.dart:18` `_Probe`, `test/helpers/zs_host.dart:50` `_OverlayHost`, `test/controls/zs_menu_test.dart:886` `_FocusProbe` | reasoned ignore only (the harness reason, or the Flutter object it owns); the test is not rewritten | none |

</intent-contract>

## Code Map

Findings on `1f1b9dd1` (`dart analyze` per package: `zanshin_ui` 173 = 160 owned + 13 `prefer_single_widget_per_file`; `zanshin_shell` 1). AWM / ASW / CB / ARL as in 12.6. `dcm analyze -c` over both packages: 62 (18 CB, 5 ARL, the rest `prefer-match-file-name`).

- `packages/zanshin_ui/lib/src/controls/zs_menu.dart` (1394) -- AWM 19, ASW 2, CB 6 (`:350`, `:355`, `:363`, `:390`, `:995`, `:1021`). `_ZsMenuAnchorState` `:272` (`_open`, `_close`, `_refocusOpener`, `_activated`, `_anchor`; reached by `ZsMenuController._anchor` `:160`–`:170`); public `ZsMenuPanelState` `:586` (owned `FocusNode` `:600`, sub/type/blink `Timer`s; `_itemAt`…`_handleKey`, `_row`, public `activateEntry` `:793`).
- `packages/zanshin_ui/lib/src/controls/zs_select.dart` (567) -- AWM 9, ASW 1, CB 4 (`:264`, `:269`, `:276`, `:512`). `_ZsSelectState` `:189` (own `FocusNode`, `ScrollController`, `GlobalKey<ZsMenuPanelState>` `:191`, `activateEntry` call `:398`).
- `packages/zanshin_ui/lib/src/controls/zs_control_core.dart` (418) -- AWM 13, ASW 1, ARL 1 (`:211`, re-subscription to `statesController` in `didUpdateWidget`). Base of most controls; its look and timing reach every control.
- `packages/zanshin_ui/lib/src/controls/zs_text_field.dart` (896) -- AWM 6, ASW 2, ARL 4. `ZsTextEditingController` `:36` stays as is. `_ZsTextFieldState` `:388`, `_ZsSearchFieldState` `:682` (own controller/`FocusNode`, `didUpdateWidget` re-subscriptions `:415`–`:423`, `:707`–`:715`).
- `zs_radio.dart` (AWM 2, ASW 2 incl. `_RadioRow` `:277`, CB `:259`), `zs_checkbox.dart` (2, 1; `ToggleableStateMixin`), `zs_switch.dart` (1, 1; `ToggleableStateMixin`), `zs_segmented.dart` (5, 1; `_nodes`, `_slide`), `zs_slider.dart` (4, 1, CB `:200`, `:205`), `zs_button.dart` (2), `zs_chip.dart` (1), `zs_split_button.dart` (2), `zs_field_list.dart` (ASW 1, CB `:212`), `zs_focus_ring.dart` (ASW 1), `zs_disclosure.dart` (1, 1) -- all under `packages/zanshin_ui/lib/src/controls/`.
- `zs_scroll_area.dart` (AWM 13, ASW 2 incl. `_Bar` `:370`, CB `:155`, `:174`), `zs_resize_edge.dart` (10, 1; `OverlayPortalController`, reset ticker, ageing `Timer`), `zs_split_divider.dart` (8, 1; `OverlayPortalController` only), `zs_tooltip.dart` (3, 2; static warm/cool timers stay static), `zs_toast.dart` (2, 1; public `withActionFocusSkip` `:102`), `zs_confirm_dialog.dart` (2, 1, CB `:194`), `zs_badge.dart` (3, 1), `zs_presence.dart` (1, 1), `zs_progress_bar.dart` (1, 1), `zs_skeleton.dart` (1, 1), `zs_spinner.dart` (ASW 1), `zs_drag_ghost.dart` (1) -- under `controls/`.
- `packages/zanshin_ui/lib/src/materials/`: `zs_sheet.dart` (6, 1), `zs_surface.dart` (ASW 1), `zs_surface_transition.dart` (2, 1), `zs_window_scaffold.dart` (1). `design/zs_appearance.dart:348` `applyTo`, `design/zs_root.dart:73` `_selectionColor`, `icons/zanshin_icon.dart:44`, `:62`.
- `packages/zanshin_shell/lib/src/folder_drop_target.dart` (120) -- ASW 1 (`_FolderDropTargetState` `:62`); `packages/zanshin_shell/test/folder_drop_target_test.dart:326` CB.
- Tests: `packages/zanshin_ui/test` (488 tests green), `packages/zanshin_shell/test` (26 green). No test reaches a private `State` of these widgets; `zs_glass_test.dart:306`–`:314` reads `tester.stateList(probe)` of its own `_Probe`.
- Dependents: every app view uses these controls; `app` tests (`cargo make test-app`, 2,686 after 12.6) are the wide behaviour check.
- Patterns to copy: 12.6's `app/lib/src/features/graph/graph_search_field.dart` (`_SearchFieldController.follow` for a re-subscription), `revset_configs_window.dart` (`RevsetConfigsWindowState.controller`), 12.5's `graph_canvas.dart` (`_CanvasController` owned by its `State`), `app/lib/src/features/shell/shell_toast.dart` (`_ToastMotion` with `vsync` passed in).

## Tasks & Acceptance

**Execution:**
- `packages/zanshin_ui/lib/src/controls/{zs_menu,zs_select}.dart` -- apply the matrix; `activateEntry` behind `ZsMenuPanelState.controller` -- 28 AWM, 3 ASW, 10 CB.
- `packages/zanshin_ui/lib/src/controls/{zs_control_core,zs_text_field,zs_radio,zs_checkbox,zs_switch,zs_segmented,zs_slider,zs_button,zs_chip,zs_split_button,zs_field_list,zs_focus_ring,zs_disclosure}.dart` -- apply the matrix; re-subscriptions paired -- 39 AWM, 12 ASW, 4 CB, 5 ARL.
- `packages/zanshin_ui/lib/src/controls/{zs_scroll_area,zs_resize_edge,zs_split_divider,zs_tooltip,zs_toast,zs_confirm_dialog,zs_badge,zs_presence,zs_progress_bar,zs_skeleton,zs_spinner,zs_drag_ghost}.dart` -- apply the matrix; `withActionFocusSkip` as an extension -- 45 AWM, 13 ASW, 3 CB.
- `packages/zanshin_ui/lib/src/{materials,design,icons}/…` (the files above), the four test harness widgets, `packages/zanshin_shell/lib/src/folder_drop_target.dart`, `packages/zanshin_shell/test/folder_drop_target_test.dart` -- apply the matrix; `applyTo` onto `ZsAppearance` -- 13 AWM, 8 ASW, 1 CB.
- Tests -- follow renamed symbols only; same assertions; add a test where a moved lifecycle path (widget swap of a listened object, a timer after dispose) loses its only coverage.
- `_bmad-output/implementation-artifacts/deferred-work.md` + `deferred:` -- every question for Ralph -- the run's mirroring rule.

**Acceptance Criteria:**
- Given `zanshin_ui` and `zanshin_shell` each analyzed alone, when `dart analyze` runs, then no `avoid_stateful_widget` or `avoid_widget_methods` finding remains except reasoned ignores, `prefer_single_widget_per_file` stays at 13 in `zanshin_ui`, and nothing else is new (≤ 13 and 0 issues).
- Given both packages, when `dcm analyze -c` runs, then it reports no `prefer-extracting-callbacks` or `always-remove-listener`, and only the existing `prefer-match-file-name` findings (39).
- Given `flutter test` in `zanshin_ui`, `zanshin_shell` and `cargo make test-app`, when run, then all are green with ≥ 488, 26 and 2,686 tests.
- Given every new ignore, when read, then a `// WHY:` line names an accepted reason, or ends with "no accepted reason, for Ralph" and the case is in `deferred:`.
- Given the catalogue, when Marionette drives the control pages (states matrix, menus, select, text field, scroll area, resize edge, split divider) in Paper and Night, then they look and behave as before; what Marionette cannot reach (hover) is recorded in the spec.

## Spec Change Log

## Review Triage Log

### 2026-11-21 — Review pass
- verdicts: 25 findings — high 0, medium 0, low 20, false 5, maybe-false 0
- findings:
  - `[low]` `[reject]` (blind) `ZsSlider` changed from `StatefulWidget` to `StatelessWidget` and lost its track `GlobalKey` — the class, constructor and parameters stay; no caller in the repo depends on its `State` or the key (the track never reparents); turning a `State` without a Flutter object into a stateless widget is the matrix's first choice.
  - `[low]` `[patch]` (blind) `_TrackListener`'s doc says its render object is the track's box; the new `context.mounted` guard is untested — the comment now says the listener's box has the track's size and origin; the guard covers a track removed mid-drag, which no caller does, so no test was added.
  - `[low]` `[reject]` (blind) no tests for a `ZsRadio` states-controller swap, a `ZsMenuAnchor` controller swap, a badge leave after dispose, a blink timer after dispose — none of these paths had a test before (the task asks for one where a moved path loses its only coverage); no caller swaps those controllers after mount.
  - `[low]` `[reject]` (blind) `ZsFieldListRow`'s `onPointerDown` became a ternary to pass `prefer-extracting-callbacks` — same behaviour; a named method on the kept `State` would add an `avoid_widget_methods` finding, and a helper class adds code for one line.
  - `[low]` `[reject]` (blind) every whole-`build` scope uses a `ListenableBuilder` plus a body widget, two extra elements per control — the spec allows it, 12.3–12.6 did the same, and the suites (494 + 2,686) show no cost; no frame budget measured as hit.
  - `[low]` `[reject]` (blind) `applyTo` became `ZsAppearance.withOverride`, a data class now names a widget type, no unit test — same file, one caller (`zs_root.dart`), covered by `zs_root_test.dart:45`'s override test.
  - `[false]` `[reject]` (blind) the Spec Change Log and Review Triage Log are empty although the run deviated — the change log records bad_spec loopbacks only, the triage log is written here, and the Auto Run Result records the deviations.
  - `[low]` `[defer]` (blind) the split divider demo's maximum below its minimum has no follow-up item — pre-existing in `app/widgetbook/folders/controls.dart:843`–`:844`; added to `deferred:` and deferred-work.md with Story 12.8 as the place to fix it.
  - `[false]` `[reject]` (blind) the new controllers use two naming conventions — no caller diverges and no rule breaks; library privacy covers both.
  - `[low]` `[patch]` (blind) `_PresenceTimer.mounted` sits beside `_disposed` "standing in for mounted" — renamed the field to `shown`.
  - `[low]` `[reject]` (blind) the deferred question on `ZsSplitDivider` does not say `ZsResizeEdge` has the same shape — the fix edits this build's spec and its mirror.
  - `[low]` `[reject]` (blind) `withActionFocusSkip` as an extension needs `ZsToastActionFocusSkip` in scope — it is in the barrel's `show` list; every caller imports the whole barrel; a `show ZsToast` import does not exist.
  - `[false]` `[reject]` (edge) `_ScrollAreaView.dragged` notifies after dispose when the area goes mid bar-drag — at the baseline the bar's `onDrag(false)` called the area's `setState` on the same path (`zs_scroll_area.dart:204`, `:223` on `1f1b9dd1`), which asserts the same way; behaviour unchanged.
  - `[low]` `[reject]` (edge) `_BarDrag` now outlives a horizontal bar removed mid-drag — needs a horizontal controller dropped during a drag; the next press resets it; the baseline left the area's `_drag` set the same way.
  - `[low]` `[patch]` (edge) `_FocusProbe`'s WHY names no accepted reason and does not say "for Ralph" — WHY now ends "no accepted reason, for Ralph."; the question is in `deferred:` and deferred-work.md.
  - `[low]` `[patch]` (edge) the two `_Probe` WHY lines name no accepted reason — same fix and the same deferred question as the row above.
  - `[low]` `[patch]` (verification-gap) the menu's "highlight off when the exit starts" path is asserted only after dispose — `zs_menu_test.dart` now expects 'Commit off' right after the Esc frame; it fails with `controller._follow(oldWidget)` removed.
  - `[low]` `[reject]` (verification-gap, other) `ZsFieldListRow` ternary — same as the blind row.
  - `[low]` `[reject]` (verification-gap, other) `ZsSlider` supertype — same as the blind row.
  - `[low]` `[reject]` (intent) ten `State`s kept behind ignores instead of being restructured — the epic sends a `State` without an accepted reason to Ralph as a question with a proposal; each is in `deferred:` and deferred-work.md, as in 12.4–12.6.
  - `[low]` `[reject]` (intent) a broad reading of "a control's API" counts `withOverride`, the new extension name and the slider's supertype — no call site changes; the spec names each of them.
  - `[false]` `[reject]` (intent) the diff follows 160 / 18 instead of the story's 156 / 17 — the spec's counts come from `dart analyze` and `dcm analyze` on `1f1b9dd1`; the story's are older.
  - `[low]` `[reject]` (intent) new tests cover the re-subscription paths only, not rebuild scope or event order — the existing suites drive those paths (494 `zanshin_ui`, 2,686 app tests green).
  - `[false]` `[reject]` (intent) `cargo make test-app` sits outside the story's witnesses — an extra check that every app view still behaves; no harm.
  - `[low]` `[reject]` (intent) +1,400 lines against "where that keeps the control simple" — the growth is the controllers and body widgets the epic's pattern asks for; no file got a controller its logic did not need.

## Design Notes

Same shape as 12.3–12.6: a kept `State` holds `initState` / `didChangeDependencies` / `didUpdateWidget` / `dispose` / `build` only; its controller holds everything else, gets `widget`/`context`/`vsync` only through calls from the `State`, and notifies where the `State` called `setState`. `zs_control_core.dart` is the base of nearly every control: change it with special care for event order (pointer down/up, key repeat, focus highlight, hover sync). Several controls render per row or per item (menu rows, segments, radio rows): add no per-row controller or `ListenableBuilder` beyond the old `State`s.

Parallel work: the four Execution groups are disjoint; each edits with Edit only and checks its files with `dart analyze` of the package (filtered) and DCM; the lead runs the tests once, after all groups.

## Verification

**Commands** (`R=/Users/ralph.bergmann/development/projects/privat/Zanshin`; absolute paths, no `cd`):
- `dart analyze` with working directory `$R/packages/zanshin_ui`, then `$R/packages/zanshin_shell` -- expected: 13 (`prefer_single_widget_per_file` only), 0.
- `dcm analyze -c --root-folder=$R $R/packages/zanshin_ui $R/packages/zanshin_shell` -- expected: only `prefer-match-file-name`.
- `dart format --output=none --set-exit-if-changed $R/packages/zanshin_ui $R/packages/zanshin_shell` -- expected: exit 0.
- MCP `run_tests` for both packages; `cargo make test-app` -- expected: green.

**Manual checks:**
- Marionette in the running catalogue (`launch_app` with target `widgetbook/main.dart` in `$R/app`, then `zanshinCatalogue.open`): the control pages named in the AC, in Paper and Night.

## Auto Run Result

Status: done. Blocking condition: none.

**Summary.** Every finding Story 12.7 owns is gone: in `zanshin_ui` 160 plugin findings (`avoid_widget_methods` 125, `avoid_stateful_widget` 35) and in `zanshin_shell` 1; DCM's 18 `prefer-extracting-callbacks` and 5 `always-remove-listener`. No inject.dart. Build helpers became private widgets (`_CoreBody`, `_Panel`/`_PanelRow`, `_SelectAnchor`/`_SelectTrigger`/`_SelectList`, `_TextFieldBody`, `_SheetPanel`, `_WindowHeader`, …), pure helpers top-level functions, and logic plus interaction state moved into private controllers owned by the remaining `State`s (`_CoreController`, `_MenuAnchorController`, `_SelectController`, `_TextFieldController`, `_SearchFieldController`, `_ScrollAreaView`, `_EdgeDrag`, `_SplitDrag`, `_BadgeMotion`, `_PresenceTimer`, `_SheetController`, `_SurfaceMotion`, …), reached by tear-offs; re-subscriptions moved into each controller's `follow`. `ZsSlider` and the scroll area's `_Bar` became stateless. `ZsMenuPanelState` stays public with a `controller` getter (`ZsMenuPanelController`, private constructor) that owns `activateEntry`; `ZsMenuController` keeps its API. `ZsToast.withActionFocusSkip` is now the extension `ZsToastActionFocusSkip` (exported, call sites unchanged); `ZsAppearanceOverride.applyTo` became `ZsAppearance.withOverride`. Kept `State`s carry a `// WHY:` + ignore: about twenty for an accepted reason (vsync, an owned `FocusNode`, text or scroll controller), ten production widgets and three test probes with "no accepted reason, for Ralph", all in `deferred:` and deferred-work.md.

**Files changed.**
- `packages/zanshin_ui/lib/src/controls/*.dart` (28 files), `materials/{zs_sheet,zs_surface,zs_surface_transition,zs_window_scaffold}.dart`, `design/{zs_appearance,zs_root}.dart`, `icons/zanshin_icon.dart`, `lib/zanshin_ui.dart` (extension in the `show` list): the refactor.
- `packages/zanshin_ui/test/controls/{zs_control_core,zs_text_field,zs_scroll_area,zs_tooltip,zs_presence}_test.dart`: new tests for moved lifecycle paths (states/text/focus/scroll controller swaps, bubble animation swap, exit timer after removal); `zs_menu_test.dart`: highlight off at the exit's start; four test harnesses: reasoned ignores.
- `packages/zanshin_shell/lib/src/folder_drop_target.dart` (ignore), `packages/zanshin_shell/test/folder_drop_target_test.dart` (`_UpdateLog` tear-off).
- `deferred-work.md` "Surfaced in Story 12.7", `sprint-status.yaml`.

**Review.** 25 findings (high 0, medium 0, low 20, false 5). Patched (4 entries, all low): the menu test's early 'Commit off' assertion (fails with `_follow` removed), the three probes' WHY lines ("no accepted reason, for Ralph" + a deferred question), `_TrackListener`'s doc comment, `_PresenceTimer.mounted` → `shown`. Deferred (1): the catalogue's split divider demo with max below min in a narrow window (pre-existing, for Story 12.8). Rejected 20, each with its reason in the Review Triage Log: `ZsSlider`'s supertype and dropped key; untested swap paths that had no test before; the `ZsFieldListRow` ternary; `ListenableBuilder` element depth; `withOverride`'s shape; the extension's import scope; `_BarDrag` outliving a removed bar; the split-divider question's wording (would edit the spec); the intent auditor's readings (strict vs. Ralph-question, broad API, test surface, size); and five false claims (empty logs, naming conventions, notify after dispose that the baseline had too, old story counts, `test-app` as an extra check). Follow-up review recommended: false — no high and fewer than two medium entries were patched. Patched counts by verdict: high 0, medium 0, low 4.

**Verification (targeted checks; full gate not run per the loop's gate rule).**
- `dart analyze` per package: `zanshin_ui` 173 → 13 (only `prefer_single_widget_per_file`), `zanshin_shell` 1 → 0; `app` unchanged at 92.
- `dcm analyze -c` over both packages: 62 → 39, all `prefer-match-file-name`.
- `dart format --output=none --set-exit-if-changed` on both packages: exit 0.
- MCP `run_tests`: `zanshin_ui` 494 passed (488 + 6), `zanshin_shell` 26 passed — before and after the review patches.
- `cargo make test-app`: 2,686 passed after the implementation and again after the review patches.
- Marionette in the running catalogue (implementation run, Paper and Night, no runtime errors): button state matrix (forced hover, press, focus), select (open, keyboard pick, focus back), menu (keyboard into the Copy submenu, Esc), text field (focus, text, error border), scroll area, resize edge (drag), split divider (drag; the demo clamps). Not driven: hover looks (Marionette has no hover).

**Residual risks.** Every refactored control now has a `ListenableBuilder` and a body widget under its `State` (two extra elements each, inherited lookups registered one level lower); some controllers keep a back-reference to their `State`; `_BarDrag` can keep a drag flag if a horizontal bar disappears mid-drag; the `ZsToastActionFocusSkip` extension needs the barrel import; thirteen ignore reasons wait on Ralph.
