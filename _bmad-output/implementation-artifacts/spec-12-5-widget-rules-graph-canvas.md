---
title: 'Story 12.5 — Widget rules: graph canvas, minimap and graph chrome'
type: 'refactor'
created: '2026-11-21'
status: 'done'
baseline_revision: '3a69aa1544cb5be4998963c5bb706b5bcbb9b367'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-12-context.md'
  - '{project-root}/_bmad-output/implementation-artifacts/spec-12-4-widget-rules-projects-settings.md'
  - '{project-root}/../lints/README.md'
warnings: ['oversized']
deferred:
  - '_MenuHost, _NameSheetHost and _RefMenuHost (graph_card_menu.dart) keep a State for state that lasts exactly as long as their element; proposal: accept that as an ignore reason, or one State per popover with the hosts stateless'
  - 'GraphMinimap keeps a State to free its raster images, text painters and hover notifier on dispose (the ScrollController is handed in); proposal: accept, or move them into GraphMinimapSource (longer image lifetime)'
  - 'GraphGapCallout keeps a State for its one jj show Future; proposal: accept, or let the canvas controller create the Future and pass it in (changes the public parameter show)'
  - '_CollapseButton (graph_canvas.dart) keeps a State so its hover look ends with its element (an unmounted MouseRegion reports no exit); proposal: accept, or a controller-held flag reset wherever the button leaves'
  - 'Marionette check partial: zoom, card drag and the gap legend popover not reachable from Marionette (touch pinch, no hover); tests cover them'
---

<intent-contract>

## Intent

**Problem:** Ralph's analyzer plugin `inject_lints` reports 146 findings in twelve files of `app/lib/src/features/graph/` (`avoid_widget_methods` 126, `avoid_stateful_widget` 20), and DCM reports 20 `prefer-extracting-callbacks` and 5 `always-remove-listener` there. The gate stays red until the epic is done.

**Approach:** Apply Story 12.3/12.4's pattern without any change of behaviour: build helpers become private widgets, logic and UI state move into private controllers (`ChangeNotifier`) the tree reaches by tear-offs, and a `State` stays only where Flutter needs one (a `vsync`, a `FocusNode`, a scroll or text controller), with a reasoned ignore. Its non-lifecycle methods move into the controller it creates and disposes.

## Boundaries & Constraints

**Always:** No change of behaviour: same look, same layout and painting, same scroll performance (no extra rebuilds of the canvas viewport or its cards per frame; a `setState` that rebuilt one subtree becomes `notifyListeners` with a `ListenableBuilder` around that same subtree), same keyboard, focus, hover, drag and gesture behaviour, same semantics identifiers and labels, same timings (timers, animation durations, post-frame callbacks), same order of listener adds/removes and disposal. Public constructors and public API of the twelve files stay as they are (`GraphCanvas`, `GraphView`, `GraphMinimap`, `GraphCard`, `GraphStackCard`, `GraphCardController`, `GraphMinimapSource`, `GraphCardMenuHost`, `GraphNameSheet`, `GraphViewOptionsButton`, `GraphDropMenu`, `GraphGapLegend`, `GraphGapCallout`, `GraphStackPopover`, `GraphAtPill`, `AtPill`, …). Tests keep asserting the same things; a test changes only where a symbol it names changes. Ignores only for the epic's accepted reasons (`epic-12-context.md` § Ignores), written as `// WHY: <reason>` on the line above `// ignore: inject_lints/avoid_stateful_widget`, as Stories 12.3/12.4 did. A widget only its file uses is private. Architecture limits (`app/test/architecture/layers_test.dart`) hold. Every question for Ralph (an ignore whose reason the epic does not accept, a test that cannot stay as it is) goes to the spec's `deferred:` and to `deferred-work.md` under `## Surfaced in Story 12.5 (bmad-build-auto, 2026-11-21)`. Absolute paths; never a bare `cd`; never run jj outside a temp dir.

**Never:** Touch files of Story 12.6 (`graph_search_field.dart`, `graph_inspector.dart`, `revset_configs/`, `inspector_diff.dart`, `graph_move_sheet.dart`, `file_masks.dart`, `inspector_check_reveal.dart`) or other folders beyond a symbol or import a change here forces. Fix `prefer_single_widget_per_file` / `prefer-match-file-name` (Story 12.9) or add a new finding of them. Change layout, painting, render objects (`RenderGraphStackCard`, `_GraphCardLeaf`, the painters, layout delegates) beyond what a moved method forces. Static widget methods, closure-typed fields or functions passed in as a dodge for `avoid_widget_methods`. Change `linter/*.yaml`. Run the full gate (`cargo make test` / `test-full` / `coverage`).

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Build helper | `_card`, `_peekLayer`, `_tipLayer`, `_gapLayer`, `_bracketLayer`, `_dropMenuLayer`, `_pills`, `_strip`, `_row`, `_hiddenRow`, `_skeletonRow`, `_caption`, `_paint` | a private `StatelessWidget` in the same file taking what it read as fields (often the controller) | none |
| Pure computation | `_dayOf`, `_toViewport`, `_rowsFor`, `_axisFor`, `_edgesFor`, `_mappingOf`, `_windowFor`, `_labelsOf`, `_runOfKey`, `_bracketOf` | a method of the controller, a getter, or a top-level private function | none |
| Logic, handler, listener | `_listen`/`_unlisten`, `_dragChanged`, `_hoverChanged`, timers, `_onKey`, `_pressAt`, `_jump`, menu `_changed`/`_closed`, `_confirm`, `_load`, `_delete` | a method of a controller; the tree takes a tear-off; `setState` becomes `notifyListeners` | keep the old guards (`mounted` → the controller's disposed flag), the old order of notify, post-frame callbacks and awaits |
| State Flutter needs | `TickerProviderStateMixin`, `ScrollController`, `FocusNode`, text controller | `State` kept with `// WHY:` + ignore; only lifecycle methods and `build` stay; it creates its controller in `initState`/a late field and disposes it in `dispose`; `ScrollController`/`AnimationController` may live in the controller, built with the `State` as `vsync` | none |
| State without such an object | `_GraphAtPillState`, `_GraphGapCalloutState`, `_GraphStackCardState`, `_MenuHostState`, `_NameSheetHostState`, `_RefMenuHostState`, `_CollapseButton` | `StatelessWidget` when its state can live in a listenable its parent already owns or one it is handed; if no owner fits without a behaviour change, keep the `State` with an ignore and defer the question | none |
| `always-remove-listener` | `graph_canvas.dart:750`, `graph_minimap.dart:770`, `graph_view.dart:139`, `:173`, `:411` | add/remove pair inside the controller; removal still happens at the same moment as before | none |

</intent-contract>

## Code Map

Findings on `3a69aa15` (`dart analyze` in `app` alone: 398 issues; DCM over the twelve files: 29, of which 4 `prefer-match-file-name` belong to 12.9). AWM = `avoid_widget_methods`, ASW = `avoid_stateful_widget`, CB = DCM `prefer-extracting-callbacks`, ARL = DCM `always-remove-listener`.

- `app/lib/src/features/graph/graph_canvas.dart` (1962 lines) -- AWM 59, ASW 5 (`GraphCanvas`/`_GraphCanvasState` `:114`/`:211` with `TickerProviderStateMixin`, two `ScrollController`s `:240`, AnimationControllers `_flash`, `_dim`, `_pulse`, `_enter`, `_transition`, timers `_peekTimer`/`_tipTimer`/`_gapTimer`/`_gapCloseTimer`; `_GapFade` `:1749`, `_PeekMotion` `:1782`, `_TipBubble` `:1847` — single tickers; `_CollapseButton` `:1910` — no ticker), CB `:641`, `:1124`, `:1270`, `:1275`, `:1935`, ARL `:750` (`_attachDrag`, removed in `_detachDrag`). Helpers to turn into widgets: `_card`, `_peekLayer`, `_tipLayer`, `_gapLayer`, `_bracketLayer`, `_dropMenuLayer`, `_paintBrackets`/`_paintFlash`/`_paintPulse` (painting callbacks — move to the controller, keep the same paint order).
- `app/lib/src/features/graph/graph_minimap.dart` -- AWM 18, ASW 1 (`_GraphMinimapState` `:610`, no ticker; watches a `ScrollController` it is handed `:770`, raster requests/decoding async, `_texts` cache), CB `:979`, `:987`, `:997`, `:1005`, ARL `:770`. `GraphMinimapSource`, `MinimapMapping`, `MinimapLabels` are public non-widgets; keep.
- `app/lib/src/features/graph/graph_view.dart` -- AWM 13, ASW 1 (`_GraphViewState` `:121`, `FocusNode _focus`; listens to `_cards.selected`, `_focus`, a calm `CalmHold`, the view model's `now`/`drag`), CB `:210`, ARL `:139`, `:173`, `:411`.
- `app/lib/src/features/graph/graph_card_menu.dart` -- AWM 9, ASW 4 (`_MenuHost` `:735` listens to `widget.open`; `_NameSheetHost` `:902`; `_RefMenuHost` `:1153` async `_load`/`_delete`; `GraphNameSheet` `:1259` text controller + FocusNode), CB `:938`, `:954`, `:1009`.
- `app/lib/src/features/graph/graph_controls.dart` -- AWM 5, ASW 1 (`GraphViewOptionsButton` `:163`, `FocusNode _button`), CB `:205`, `:213`, `:239`.
- `app/lib/src/features/graph/graph_gap_legend.dart` -- AWM 9, ASW 1 (single ticker `_fade`), CB `:113`, `:118`, `:122`.
- `app/lib/src/features/graph/graph_card.dart` -- AWM 6, ASW 1 (`_GraphCardState` `:627`, two AnimationControllers); `GraphCardController` `:50` is a public non-widget controller — reuse, do not reshape.
- `app/lib/src/features/graph/graph_gap_callout.dart` -- AWM 3 (`_row`, `_hiddenRow`, `_skeletonRow`), ASW 1.
- `app/lib/src/features/graph/graph_stack_popover.dart` -- AWM 2, ASW 1 (ticker `_motion`, `ScrollController`).
- `app/lib/src/features/graph/at_pill.dart` -- AWM 1 (`AtPill._paint` `:51`), ASW 2 (`GraphAtPill` `:111`, `_PillMotion` `:148` ticker).
- `app/lib/src/features/graph/graph_stack_card.dart` -- AWM 1 (`_contentChanged`), ASW 1 (`GraphStackCard` `:153`).
- `app/lib/src/features/graph/graph_drop_menu.dart` -- ASW 1 (ticker `_fade`).
- No test reaches into a `State` of these files (`tester.state<…>` / `currentState`); tests: `app/test/features/graph/`.
- Patterns to copy: `app/lib/src/features/shell/shell_toast.dart:90`–`:210` (`_ShellToastViewState` + `_ToastMotion` controller with `vsync` passed in), `app/lib/src/features/projects/projects_tree.dart:65`, `:249`.

## Tasks & Acceptance

**Execution:**
- Before editing -- baseline recorded above; test count from Story 12.4's end: 2,682.
- `app/lib/src/features/graph/graph_canvas.dart` -- apply the matrix; `_GraphCanvasState` keeps lifecycle methods and `build`, a private `_CanvasController` (name free) holds the rest; the five `State`s resolved -- 59 AWM, 5 ASW, 5 CB, 1 ARL.
- `app/lib/src/features/graph/{graph_minimap,graph_view}.dart` -- apply the matrix -- 31 AWM, 2 ASW, 5 CB, 4 ARL.
- `app/lib/src/features/graph/{graph_card_menu,graph_controls,graph_drop_menu}.dart` -- apply the matrix -- 14 AWM, 6 ASW, 6 CB.
- `app/lib/src/features/graph/{graph_gap_legend,graph_card,graph_gap_callout,graph_stack_popover,at_pill,graph_stack_card}.dart` -- apply the matrix -- 22 AWM, 7 ASW, 3 CB.
- Tests and callers -- follow renamed symbols only; same assertions.
- `deferred-work.md` + `deferred:` -- every question for Ralph -- the run's mirroring rule.

**Acceptance Criteria:**
- Given `app` analyzed alone, when `dart analyze` runs, then none of the twelve files holds an `avoid_stateful_widget` or `avoid_widget_methods` finding except reasoned `avoid_stateful_widget` ignores, `prefer_single_widget_per_file` stays at 8 there, and no other diagnostic is new anywhere (total 398 − 146 = 252 or fewer).
- Given the twelve files, when `dcm analyze` runs, then it reports no `prefer-extracting-callbacks` or `always-remove-listener` and only the 4 `prefer-match-file-name`.
- Given `cargo make test-app`, when run, then it is green with 2,682 tests (plus any the review adds).
- Given every new ignore, when read, then a `// WHY:` line names one of the epic's accepted reasons, or the case is listed in `deferred:` for Ralph.
- Given the catalogue, when Marionette drives the graph (`zanshinCatalogue.open`): scroll, zoom, select, drag, card menu, minimap, gap legend, then they look and behave as before; if the catalogue cannot be run unattended, the spec records that.

## Spec Change Log

## Review Triage Log

### 2026-11-21 — Review pass
- verdicts: 25 findings — high 0, medium 3, low 13, false 9, maybe-false 0
- findings:
  - `[low]` `[patch]` (intent) the diff adds no tests, so moved lifecycle semantics rest on the unchanged suite — grouped with the verification-gap rows below; tests added for the ShellScope swap, the @ pill's direction and the collapse button's hover look.
  - `[false]` `[reject]` (intent) no check outcomes recorded in the spec — written under Auto Run Result at finalize.
  - `[false]` `[reject]` (intent) `cargo make test-app` instead of `flutter test` — the task runs `flutter test` in `app`; same surface.
  - `[low]` `[reject]` (intent) six ignores placed in code rather than asked first — the epic asks for a question with a proposal; each is in `deferred:` and deferred-work.md with proposals, as Story 12.4 did (`project_capsule.dart`).
  - `[low]` `[reject]` (intent) private State-owned controllers instead of injected view models — the 12.3/12.4 pattern on `main` for widget-internal UI state; nothing here is app state a view model owns.
  - `[false]` `[reject]` (intent) the story's `always-remove-listener` line numbers differ from the spec's — same five sites, line numbers moved since the story was written.
  - `[medium]` `[patch]` (blind) the `ShellScope` dependency moved from `_GraphViewState` to `_GraphBody`, so a ShellScope change no longer runs `dependenciesChanged` (calm re-attach, hover gate) — `dependenciesChanged` now depends on `ShellScope` through the State's context; regression test added (shell controller swap).
  - `[false]` `[reject]` (blind) controllers keep a back-reference to the State and read its widget/context — the old State methods ran with the same widget and context; every timer/listener path keeps its disposed guard; Story 12.4's controllers do the same.
  - `[false]` `[reject]` (blind) `_SheetAsk.confirmName` casts `request` — it is passed only to `GraphNameSheet` in the `GraphNameRequest` branch of the switch; a move request never reaches it.
  - `[medium]` `[patch]` (blind) `GraphStackCard` builds a new `Listenable.merge` each build, re-subscribing on every card rebuild — a stable listenable now (the content cache, else one shared silent listenable).
  - `[low]` `[reject]` (blind) the scroll path gained elements (`_CanvasCard`, `_CardMotion` + `ListenableBuilder`) and nothing measures it — one cheap element per mounted card, no per-frame rebuild added; restructuring for it would undo the refactor.
  - `[low]` `[reject]` (blind) `_GraphCaption` relies on `showsCaption` checked by its only caller — a private widget with one call site; unlikely to be misused.
  - `[false]` `[reject]` (blind) the spec's counts (20 callbacks, 4 file-name findings) do not add up — true of the spec (the baseline holds 19 `prefer-extracting-callbacks` and 5 `prefer-match-file-name`), but the fix edits this build's spec; the real counts are recorded under Auto Run Result.
  - `[false]` `[reject]` (blind) the spec records no verification results — written at finalize.
  - `[low]` `[patch]` (blind) the diff changes no tests — same group as the first intent row.
  - `[low]` `[patch]` (blind) the WHY comments of five deferred ignores read as accepted — each now ends with "no accepted reason, for Ralph", like `GraphGapCallout`'s.
  - `[low]` `[patch]` (blind) `_CanvasController._shownPeek` only aliases `_shownPeekKey` — getter removed. (`_CollapseHover`/`_CollapseFace` stay: a handler in the State would be a widget-method finding again.)
  - `[false]` `[reject]` (blind) child widgets write controller state during build (`_menuRect`, `stripHeight`, `shownContent`) — the old build helpers wrote the same fields in the same build; the timing is unchanged.
  - `[medium]` `[patch]` (verification-gap) no test swaps the shell controller under a mounted `GraphView` — test added in `graph_view_test.dart`; same root cause as the blind ShellScope row.
  - `[low]` `[patch]` (verification-gap) no test changes the @ pill's direction while open or reads it during the fade-out — two assertions added in `graph_view_test.dart`.
  - `[low]` `[patch]` (verification-gap) no test checks the collapse button's hover look — decoration colours asserted in `graph_stacks_test.dart`.
  - `[low]` `[patch]` (verification-gap, other) the ShellScope move is a behaviour change — same root cause as the blind ShellScope row.
  - `[low]` `[patch]` (edge) `GraphStackCard`'s per-build `Listenable.merge` — same root cause as the blind row.
  - `[low]` `[patch]` (edge) the ShellScope dependency moved off the State — same root cause as the blind row.
  - `[false]` `[reject]` (edge) `_PillMotion`'s `widget.direction!` throws if it mounts closed — `ZsPresence` builds its child only while mounted, and it mounts only when `open` (= direction non-null) turns true (`zs_presence.dart:31`, `:59`).

### 2026-11-21 — Review pass
- verdicts: 29 findings — high 0, medium 0, low 15, false 14, maybe-false 0
- findings:
  - `[low]` `[patch]` (verification-gap) no widget test mounts a stack card whose member content lands after the first build, so `GraphStackCard`'s `ListenableBuilder(content ?? …)` could stop following the cache unnoticed — test added in `graph_stacks_test.dart` ("a member content page that lands after the first build reaches the stack card"); it fails with the listenable fixed to `kAlwaysCompleteAnimation`.
  - `[false]` `[reject]` (intent) the diff shows no analyzer or DCM output — the counts were measured and are recorded under Auto Run Result; re-measured this pass (252 issues, DCM clean).
  - `[false]` `[reject]` (intent) remaining inline closures (`onEnter: (_) => rows.enter(row)`, `ask: …`) may still trip `prefer-extracting-callbacks` — DCM reports none over the twelve files.
  - `[low]` `[reject]` (intent) six ignores without an accepted reason — carried: the epic asks for a question with a proposal; each is in `deferred:` and deferred-work.md.
  - `[low]` `[reject]` (intent) extra element layers (`_CanvasCard`, the stack card's `ListenableBuilder`, `_Canvas`, `_GraphBody`) and no rebuild-count test — carried: one cheap element per mounted card, no per-frame rebuild added.
  - `[false]` `[reject]` (intent) values read at a later moment (`host.model` at confirm, cached `ZsMotion` in `_LegendControl`, `stripHeight`, `_LegendChip`'s context for `_shift`) — carried for the confirm and `stripHeight` rows; the cached `ZsMotion` is refreshed in every `didChangeDependencies`, the only moment it can change, and `_LegendChip`'s render object is the chip the old code found through the State's context.
  - `[low]` `[patch]` (intent) the `ShellScope` dependency moved — carried (patched last pass).
  - `[false]` `[reject]` (intent) `GraphStackCard` and `GraphAtPill` changed supertype — the matrix asks exactly for that ("`StatelessWidget` when its state can live in a listenable …"); every constructor is unchanged and nothing outside references their `State`.
  - `[low]` `[patch]` (intent) tests were edited beyond renames — carried: additions only, pinning moved behaviour.
  - `[false]` `[reject]` (intent) new private widgets could add `prefer_single_widget_per_file` findings — re-measured: still 8 in the twelve files; the rule counts public widgets only.
  - `[false]` `[reject]` (blind) controllers keep a back-reference to their State — carried.
  - `[low]` `[reject]` (blind) the canvas widgets reach about 30 private members of `_CanvasController`; `shownPeekKey` alone is public — library privacy is Dart's unit and every reader is in the same file; `shownPeekKey` is public for the reason the last pass recorded (`use_late_for_private_fields_and_variables`); no caller can diverge.
  - `[false]` `[reject]` (blind) builds write to another object (`_menuRect`, `stripHeight`, `gone()`, `shownContent`) — carried.
  - `[false]` `[reject]` (blind) `_SheetAsk.confirmName` casts the request — carried.
  - `[low]` `[reject]` (blind) the caption condition is split between `showsCaption` and `_GraphCaption` — carried.
  - `[false]` `[reject]` (blind) `dependenciesChanged` now runs on every shell layout change — the old `build` called `context.dependOnInheritedWidgetOfExactType<ShellScope>()` on the State's own context (baseline `graph_view.dart:199`), so `didChangeDependencies` already ran on every layout change.
  - `[low]` `[patch]` (blind) the shell-swap test never proves the old calm listener was removed — the test now scrolls the old shell's calm after the swap and expects the hover to stay.
  - `[low]` `[reject]` (blind) no targeted tests for `_RefReadController`, `_MenuHostController`, `_NameSheetController`, `_CardMotion`, `_LegendControl` — straight moves of the old code under the host behaviours the existing suite drives; recorded as residual risk last pass; nothing in everyday use reaches a different path.
  - `[low]` `[reject]` (blind) the pill test polls up to 200 frames for the reveal — bounded, and the expect after it fails loudly; the reveal duration is internal to the canvas, so a fixed pump would couple the test to it.
  - `[false]` `[reject]` (blind) `late GraphDirection _last = widget.direction!` hides an invariant — carried.
  - `[low]` `[reject]` (blind) six WHY comments end with "no accepted reason, for Ralph" — the epic's ignore form requires a `// WHY:` line; the phrase marks the reason as unaccepted until Ralph decides, and each is listed in `deferred:`.
  - `[low]` `[patch]` (blind) a new section comment carries a story id (`// ---- content (Story 10.11) ----`, absent at the baseline) — now `// ---- content ----`.
  - `[false]` `[reject]` (blind) `_SheetHostController` and `_CollapseHover` lack a disposed guard — every caller is an event from a mounted descendant (the sheet's own exit, a `MouseRegion` of the button), as with the old `setState` calls, which had no `mounted` guard either.
  - `[low]` `[reject]` (blind) `_NameSheetController` stores a `BuildContext` for strings — it lives exactly as long as its State and reads the State's context; no caller sees a stale context.
  - `[false]` `[reject]` (blind) `_CardMotion.start` and `_LegendControl.start` are misnamed — each doc comment says what it takes ("Takes the durations of [motion]"); no named harm.
  - `[low]` `[reject]` (blind) `kAlwaysCompleteAnimation` as a never-notifying listenable — carried: the last pass patched to exactly this to keep the builder's listener stable.
  - `[low]` `[patch]` (blind) the `_RefReadController` doc line runs to 139 columns — rewrapped at 120.
  - `[false]` `[reject]` (edge) the edge-case layer reported no findings — nothing to verify; counted for completeness.
  - `[false]` `[reject]` (intent) the never-list surface — no 12.6 file, `linter/*.yaml` or render object touched; descriptive, no defect.

## Design Notes

Same shape as 12.3/12.4: a `State` Flutter needs keeps `initState` / `didChangeDependencies` / `didUpdateWidget` / `dispose` / `build`; the controller it creates holds everything else, gets the `State` as `vsync` and `BuildContext` access only through calls from the `State`, and notifies where the `State` called `setState`. For `GraphCanvas`, `setState` probably rebuilt the whole canvas; keep exactly that scope (one `ListenableBuilder` at the same place), never narrower or wider, so frame cost stays the same.

Parallel work: four disjoint file groups as in the Execution list, each editing with Edit only and checking its files with `dart analyze` of `app` (filtered) and DCM; the lead runs the tests once, after all groups.

## Verification

**Commands** (`R=/Users/ralph.bergmann/development/projects/privat/Zanshin`; absolute paths, no `cd`):
- `dart analyze` with working directory `$R/app` -- expected: none of the owned findings in the twelve files; nothing new elsewhere.
- `dcm analyze -c --root-folder=$R <the twelve files>` -- expected: only `prefer-match-file-name` (4).
- `cargo make test-app` -- expected: green, 2,682 tests.
- `dart format --output=none --set-exit-if-changed $R/app` -- expected: exit 0.

**Manual checks:**
- Marionette in the running catalogue (`launch_app` with target `widgetbook/main.dart`, then `zanshinCatalogue.open`): graph scroll, zoom, select, drag, card menu, minimap, gap legend.

## Auto Run Result

Status: done. Blocking condition: none.

**Summary.** Every finding Story 12.5 owns in the twelve graph files is gone: 146 plugin findings (`avoid_widget_methods` 126, `avoid_stateful_widget` 20) and 24 DCM findings (`prefer-extracting-callbacks` 19, `always-remove-listener` 5; the spec's "20" and "4 `prefer-match-file-name`" were miscounted, the baseline held 19 and 5). Build helpers became private widgets (`_Canvas`, `_CanvasCard`, `_BracketLayer`, `_GapLayer`, `_DropMenuLayer`, `_PeekLayer`, `_TipLayer`, `_GraphBody`, `_GraphCaption`, `_MinimapCard`/`_MinimapStrip`/`_MinimapPills`, `_LegendChip`, `_NodeRow`/`_HiddenRow`/`_SkeletonRow`, `_AtPillFace`, `_PopoverBody`); logic and UI state moved into private controllers owned by the remaining `State`s (`_CanvasController`, `_GraphViewController`, `_MinimapController`, `_CardMotion`, `_MenuHostController`, `_SheetHostController`, `_RefReadController`, `_NameSheetController`, `_ViewOptions`, `_LegendControl`, `_RowRest`, `_CollapseHover`), reached by tear-offs; each `setState` became `notifyListeners` under one `ListenableBuilder` at the old rebuild scope. `GraphAtPill` and `GraphStackCard` are stateless. No public API changed. A `State` stays only with a `// WHY:` + ignore: twelve for an accepted reason (vsync, FocusNode, text/scroll controller); six with a reason the epic does not list, marked "no accepted reason, for Ralph" and listed in `deferred:` (`_MenuHost`, `_NameSheetHost`, `_RefMenuHost`, `GraphMinimap`, `GraphGapCallout`, `_CollapseButton`).

**Files changed.**
- `app/lib/src/features/graph/{graph_canvas,graph_view,graph_minimap,graph_card_menu,graph_controls,graph_gap_legend,graph_card,graph_gap_callout,graph_stack_popover,at_pill,graph_stack_card,graph_drop_menu}.dart`: the refactor.
- `app/test/features/graph/graph_view_test.dart`: new test for a swapped shell controller; the @ pill test now follows a direction change while open and reads the leaving pill.
- `app/test/features/graph/graph_stacks_test.dart`: the collapse button's hover look asserted.
- `deferred-work.md` "Surfaced in Story 12.5", `sprint-status.yaml`.

**Review.** 25 findings: 10 patched (2 medium: the `ShellScope` dependency moved off `_GraphViewState`, fixed by depending on it in `dependenciesChanged` with a regression test; `GraphStackCard`'s per-build `Listenable.merge`, now `content ?? kAlwaysCompleteAnimation` — each counted with its duplicate rows), 0 newly deferred, 15 rejected (9 false, 6 low; reasons in the Review Triage Log). `_shownPeek`: the getter was removed and the field made a non-private member of the private controller (`shownPeekKey`), since a private nullable field read from other classes trips `use_late_for_private_fields_and_variables`. Patched counts by verdict: high 0, medium 2 groups, low 4 groups. Follow-up review recommended: true — two medium entries were patched; the unverified risk is the moved lifecycle paths no new test covers: the card-menu host remount (`_MenuHostController.attach` clearing `open`), the minimap's raster/decode results landing after dispose, and the drop menu's hit geometry written by `_DropMenuLayer` during build.

**Verification (targeted checks; full gate not run per the loop's gate rule).**
- `dart analyze` in `app` alone: 398 → 252 issues; the 146 that went are exactly the owned ones; the per-file diff outside the twelve files is empty; `prefer_single_widget_per_file` stays at 8 in them.
- `dcm analyze -c` over the twelve files and the two edited tests: only `prefer-match-file-name` (5 in the twelve files, unchanged; 1 pre-existing in `graph_view_test.dart`); no `prefer-extracting-callbacks`, `always-remove-listener` or `prefer-moving-to-variable`.
- `dart format --output=none --set-exit-if-changed app`: exit 0.
- `cargo make test-app`: 2,682 passed before the review patches (baseline 2,682), 2,683 after (one new test). The swap test fails with `ShellScope.maybeOf` back; the pill test fails with `_last = direction` removed.
- A plain `flutter test` (MCP `run_tests`) of `test/features/graph` fails one test, "Story 10.41: text_field.dart under -w…" in `graph_ports_test.dart` ((17, 17, 11, 13) instead of (21, 21, 9, 11)), also when run alone; it passes in both `cargo make test-app` runs, which pin `JJ_CONFIG=""` and the jj identity (`Makefile.toml` `test-app` env), so it reads the developer's jj config outside the pinned environment. It imports none of the changed files.
- Marionette in the running catalogue (implementation run): floating shell (select a card, the inspector follows; right-click card menu), view-model viewport (select, scroll), Long history (minimap labels and viewport window, @ pill, card skeletons resolving); card menu and gap legend compared against the baseline code. Not reachable from Marionette: zoom, card drag, the gap legend popover (deferred).

**Follow-up review pass (2026-11-21).** Four layers over the diff since `3a69aa15` (app only): 29 findings, high 0, medium 0, low 15, false 14. Five patched (all low): a widget test for a stack card whose members' content lands after the first build (`graph_stacks_test.dart`; fails with the card's listenable fixed to `kAlwaysCompleteAnimation`); the shell-swap test now also proves the old shell's calm is no longer followed (`graph_view_test.dart`); the new section comment `// ---- content (Story 10.11) ----` lost its story id (`graph_canvas.dart`); the `_RefReadController` doc line rewrapped at 120 columns (`graph_card_menu.dart`); the carried `ShellScope` and test-addition rows count as patched last pass. Nothing newly deferred, so nothing added to deferred-work.md. 24 rejected, each with its reason in the Review Triage Log (carried rows keep last pass's verdicts). Follow-up review recommended: false — a follow-up pass that patched no high has converged. Patched counts by verdict: high 0, medium 0, low 5 entries.

Verification of the follow-up pass (targeted; full gate not run per the loop's gate rule):
- `flutter test` (MCP `run_tests`) of the two changed tests: pass; the stack-card test fails with the listenable mutated, then passes after the revert.
- `cargo make test-app`: green, 2,684 tests (2,683 + 1 new).
- `dart analyze` in `app` alone: 252 issues, unchanged; `prefer_single_widget_per_file` still 8 in the twelve files.
- `dcm analyze -c` over `graph_canvas.dart`, `graph_card_menu.dart` and the two tests: only the pre-existing `prefer-match-file-name` findings (`graph_card_menu.dart:43`, `graph_view_test.dart:66`).
- `dart format --output=none --set-exit-if-changed` on `app/lib/src/features/graph` and `app/test/features/graph`: exit 0.

**Residual risks.** Each canvas card and stack card has one more element; `GraphCard`'s animation controllers are created at `initState` instead of the first `didChangeDependencies`; `GraphViewOptionsButton`'s Settings row and the name sheet's confirm read the current widget and model instead of the ones captured at the last build; `_closeGap` can notify from inside `didUpdateWidget` (a descendant rebuild, allowed); six ignore reasons wait on Ralph.
