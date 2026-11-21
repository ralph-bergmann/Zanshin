---
title: 'Story 12.8 — Widget rules: catalogue and tests'
type: 'refactor'
created: '2026-11-21'
status: 'done'
baseline_revision: 'cae2136cb54f72f3ffc43bf13e3c85b6f1f949b1'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-12-context.md'
  - '{project-root}/_bmad-output/implementation-artifacts/spec-12-7-widget-rules-zanshin-ui-no-di.md'
  - '{project-root}/../lints/README.md'
warnings: ['oversized']
deferred:
  - summary: >-
      catalogueViewModelFactory (app/widgetbook/catalogue_view_model.dart) builds the catalogue's one ViewModelBuilder by hand behind an avoid_manual_view_model_builder ignore, because build_runner does not read app/widgetbook; proposal: accept, or let build_runner read app/widgetbook and give the catalogue a DI component
    resolved: >-
      2026-11-21 — decided (Ralph, console session): accepted; the ignore stays with its reason (epics.md decision 12.l).
  - '_GraphDemo, _OperationDemo, _ViewModelDemo and _MinimapDemo (app/widgetbook/folders/graph.dart) keep a State because they follow their knobs in didUpdateWidget; proposal: accept "a demo that follows its knobs", or give GraphCanvas a nowMs input and its own transition (touches app/lib) and the two view-model demos a model with knob setters, the Expando key on its ViewModelBuilder'
  - 'TestCard (app/test/features/graph/graph_harness.dart) keeps a State because the tests count its initStates; proposal: accept "a probe whose State is what the test observes" (as 12.7''s probes), or rewrite those tests without a stateful probe'
---

<intent-contract>

## Intent

**Problem:** `inject_lints` reports 58 findings in `app` outside `lib` (`avoid_stateful_widget` 32, `avoid_widget_methods` 26): 51 in `app/widgetbook`, 5 in `app/integration_test/glass_profile_test.dart`, 2 in `app/test` (`graph_harness.dart` `TestCard`, `helpers/shell_host.dart` `_OverlayHost`). DCM reports 6 `prefer-extracting-callbacks` there (`widgetbook/folders/controls.dart:1583`, `:1683`, `widgetbook/folders/windows.dart:532`, `:789`, `test/features/graph/graph_controls_test.dart:106`, `test/features/projects/project_capsule_test.dart:59`). Open item I1: the split divider demo's maximum is below its minimum.

**Approach:** Epic 12's widget pattern for the catalogue, which build_runner does not read (no generated factories): one catalogue helper builds a `ViewModelFactory<T>` from a create function; a demo that drives an app view model or only page-local state becomes a `StatelessWidget` whose private demo model (a `ChangeNotifier`) it gets through such a factory, created where the demo is built. A `State` stays only where Flutter needs one or where the widget follows its props in `didUpdateWidget`, with a reasoned ignore. No change of behaviour.

## Boundaries & Constraints

**Always:** No change of behaviour: same look, layout, keys, semantics identifiers, timings, loading placeholders and when a demo's state is created, kept across knob changes and disposed. The helper `catalogueViewModelFactory<T extends ChangeNotifier>(T Function() create)` lives in `app/widgetbook/catalogue_view_model.dart`; it is the one place that builds a `ViewModelBuilder` by hand, with `// WHY: build_runner does not read app/widgetbook, so the catalogue has no generated factory; no accepted reason, for Ralph.` above `// ignore: inject_lints/avoid_manual_view_model_builder`. An async load is started by a synchronous `init` (`init: (model) => model.start()`, `start` calling `unawaited(_load())`) and the model keeps the old null-check placeholder, unless the old code waited for the whole load before showing anything; the old `mounted` guards become the model's disposed flag. Non-lifecycle methods move to the demo model, a private controller, getters or top-level private functions; build helpers become private widgets. Ignores only as `// WHY: <reason>` on the line above `// ignore: inject_lints/avoid_stateful_widget`; accepted reasons: a `vsync`, an owned `FocusNode`, an owned text, scroll or animation controller, or (tests) a harness that drives the widget under test through `setState`. Any other kept `State` ends its WHY with "no accepted reason, for Ralph" and is listed in `deferred:` and deferred-work.md under `## Surfaced in Story 12.8 (bmad-build-auto, 2026-11-21)`. Tests change only where a symbol changes; same assertions. Absolute paths; never a bare `cd`; jj only in temp folders this run creates.

**Never:** Touch `app/lib/`, `packages/` or `linter/*.yaml`. New catalogue pages. Fix `prefer_single_widget_per_file` (`CatalogueWindowRoot`) or `prefer-match-file-name` (Story 12.9) or add a new finding of them. Static widget methods, closure-typed fields or functions passed in as a dodge for `avoid_widget_methods`. Add build_runner or a DI component to `app/widgetbook`. Run the full gate (`cargo make test` / `test-full` / `coverage`).

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Flutter object | `State` owns a `ScrollController`, text controller, `FocusNode` or `vsync` (`_ScrollDemo`, `_ScaffoldDemo`, verify others) | `State` kept with WHY + ignore; only lifecycle methods and `build` remain | none |
| App view model / async load | `_DemoSettingsWindow`, `_DemoRevsetConfigsWindow`, `_ShellControlsDemo`, `_InspectorAt`, `_FileMenu`, `bookmarks.dart` / `undo_timeline.dart` `_DemoHost`, `DemoProjectsWindow`, `_IslandStates`, `_SheetHost`, `FloatingShellDemo` | stateless widget + demo model through `catalogueViewModelFactory`; same placeholder until the model is ready | old `mounted` checks → model's disposed flag |
| Page-local state | `_MatrixCell`, `_Stateful<T>`, `_OpenMenu`, `_FieldListDemo`, `_OpenTooltip`, `_CardStates`, `_Toasts`, `_WhitespaceIgnored`, `_PinnedNumbers`, `_CardMenuOpen`, `_CapsuleMenuOpen` | stateless widget + small model; a `State` kept with "no accepted reason, for Ralph" only where a model reads worse than the demo it shows | none |
| Follows props | `didUpdateWidget` re-applies knobs (`_GraphDemo`, `_OperationDemo`, `_ViewModelDemo`, `_MinimapDemo`) | `State` kept, WHY "… follows its knobs in `didUpdateWidget`; no accepted reason, for Ralph"; `_apply`/`_shownBy` out of the `State` | none |
| `ZanshinCatalogue` | public `ZanshinCatalogueState.open` used by `catalogue_extension.dart`, `main.dart`, `test/helpers/catalogue.dart`, `test/widgetbook/catalogue_{smoke,extension}_test.dart` | stateless `ZanshinCatalogue` over a public `ZanshinCatalogueModel` (route, open count, shell theme subscription) created by the caller; `open` on the model; callers follow | the model cancels the subscription in `dispose`; tests dispose it on tear-down |
| Test harness | `TestCard` (the test counts its `initState`s), `_OverlayHost` (owns the `OverlayEntry` it rebuilds), `glass_profile_test.dart` `_Scene` | reasoned ignore (12.7's wording; `TestCard` "no accepted reason, for Ralph"); `_Scene`'s `_load`/`_selectFirst`/`_measure`/`_verticalPosition` move to a private controller or top-level functions, or `_Scene` becomes stateless over a model | none |
| I1 split divider | side by side: `length` 420, `min` 220, `max` `room - 320` = 88 | the side-by-side sample is 720 long (`room` 708, `max` 388, default 34 % = 241), so the divider drags; stacked unchanged | none |

</intent-contract>

## Code Map

Findings on `cae2136c` (`dart analyze` in `app`: 92 = 58 owned + 34 `prefer_single_widget_per_file`; `dcm analyze -c` over `app`: 122 = 6 owned callbacks + 116 `prefer-match-file-name`).

- `app/widgetbook/folders/graph.dart` (2861) -- ASW 15, AWM 7: `_GraphDemo` `:516` (`GraphCardController`, `nowMs` in `didUpdateWidget`), `_OperationDemo` `:585` (`_shownBy`, transition in `didUpdateWidget`), `_ViewModelDemo` `:682` / `_MinimapDemo` `:784` (`_apply` from `initState` + `didUpdateWidget`; kept across knobs by `Expando` `GlobalKey`s `:580`, `:706`, `:780`, `:856`), `_ShellControlsDemo` `:862` (`_load`, `_selectFirst`, temp dir), `_CardStates` `:1683`, `_Toasts` `:1782` (`_replay`), `_WhitespaceIgnored` `:2174`, `_PinnedNumbers` `:2356`, `_InspectorAt` `:2452` (`_load`, `_selectFirst`), `_CardMenuOpen` `:2572`, `_FileMenu` `:2655` (`_load`), `_WordMarks._view` `:2807` (stateless; build helper).
- `app/widgetbook/folders/controls.dart` (1901) -- ASW 6, AWM 1, CB `:1583`, `:1683`: `_MatrixCell` `:203` (implements `MatrixCell`, owns notifiers), `_Stateful<T>` `:246`, `_OpenMenu` `:1044`, `_FieldListDemo` `:1275` (`_pick`), `_OpenTooltip` `:1366`, `_ScrollDemo` `:1601` (`ScrollController`). I1 at `_splitDividerInteractive` `:823`–`:858`.
- `app/widgetbook/folders/windows.dart` (931) -- ASW 3, AWM 2, CB `:532`, `:789`: `_ScaffoldDemo` `:361` (two `ZsTextEditingController`s), `_DemoSettingsWindow` `:704` (`_load`, temp dir, `ProjectSession`), `_DemoRevsetConfigsWindow` `:804` (`_load`).
- `app/widgetbook/catalogue.dart` -- ASW 1, AWM 2 (`open`, `_apply`); `catalogue_extension.dart:20`, `:45` take `ZanshinCatalogueState`; `main.dart:31`–`:52`.
- `app/widgetbook/demo_projects_fakes.dart:286` `DemoProjectsWindow` (public; `GlobalKey<ProjectsWindowState>`, `_load`; `setup` callbacks in `folders/projects.dart:34`–`:91`).
- `app/widgetbook/folders/{bookmarks,sync,undo_timeline,shell,projects}.dart` -- `_DemoHost` `bookmarks.dart:147` (`_goStale`, `_rowButtons`, `_sheet`), `_IslandStates` `sync.dart:393` (`_model`), `_SheetHost` `sync.dart:480` (`_play`), `_DemoHost` `undo_timeline.dart:54` (`_load`), `FloatingShellDemo` `shell.dart:76` (public; `ShellController`, periodic `Timer`; used by `windows.dart:493`, `test/widgetbook/catalogue_windows_test.dart:106`, `:367`), `_CapsuleMenuOpen` `projects.dart:275`.
- `app/integration_test/glass_profile_test.dart:91` `_Scene` (ASW 1, AWM 4); `app/test/features/graph/graph_harness.dart:186` `TestCard`; `app/test/helpers/shell_host.dart:72` `_OverlayHost`; CB in `app/test/features/graph/graph_controls_test.dart:106`, `app/test/features/projects/project_capsule_test.dart:59`.
- Catalogue tests: `app/test/widgetbook/` (smoke test opens every use case; extension, windows, DS-manifest parity tests); `app` suite 2,686 green after 12.7.
- Pattern references: 12.7's controllers owned by a kept `State` and its WHY wording (`packages/zanshin_ui/test/helpers/zs_host.dart:50`, `test/materials/zs_fade_test.dart:18`); `inject_flutter`'s `ViewModelBuilder` (`init` sync or async, `loading`, disposes the model).

## Tasks & Acceptance

**Execution:**
- `app/widgetbook/catalogue_view_model.dart` -- new: `catalogueViewModelFactory` and its private `Provider` -- the catalogue's stand-in for a generated factory.
- `app/widgetbook/folders/graph.dart` -- apply the matrix -- 22 findings.
- `app/widgetbook/folders/controls.dart`, `folders/projects.dart` -- apply the matrix, the two callbacks, I1 -- 8 findings + 2 CB.
- `app/widgetbook/{catalogue,catalogue_extension,main,demo_projects_fakes}.dart`, `folders/{windows,shell}.dart`, `app/test/helpers/catalogue.dart`, `app/test/widgetbook/catalogue_{smoke,extension}_test.dart` -- apply the matrix; `ZanshinCatalogueModel`; callbacks -- 11 findings + 2 CB.
- `app/widgetbook/folders/{bookmarks,sync,undo_timeline}.dart`, `app/integration_test/glass_profile_test.dart`, `app/test/features/graph/graph_harness.dart`, `app/test/helpers/shell_host.dart`, `app/test/features/{graph/graph_controls_test,projects/project_capsule_test}.dart` -- apply the matrix; test callbacks -- 17 findings + 2 CB.
- `_bmad-output/implementation-artifacts/deferred-work.md` + `deferred:` -- every "for Ralph" ignore -- the run's mirroring rule.

**Acceptance Criteria:**
- Given `app` analyzed alone, when `dart analyze` runs, then no `avoid_stateful_widget`, `avoid_widget_methods` or `avoid_manual_view_model_builder` finding remains outside reasoned ignores, `prefer_single_widget_per_file` stays at 34, and nothing else is new.
- Given `app`, when `dcm analyze -c` runs, then no `prefer-extracting-callbacks` remains and only the 116 existing `prefer-match-file-name` findings are reported.
- Given `flutter test` in `app`, when run, then it is green with ≥ 2,686 tests; `dart format --set-exit-if-changed` on `app` exits 0.
- Given every new ignore, when read, then its WHY names an accepted reason, or ends with "no accepted reason, for Ralph" and the case is in `deferred:` and deferred-work.md.
- Given the running catalogue, when Marionette opens a use case in every folder (Controls, Materials, Shell, Projects, Bookmarks, Sync, Undo Timeline, Windows, Icons, Graph) and drives the touched demos (state matrix, open menu, field list pick, tooltip, scroll area, split divider drag side by side, Projects tree, bookmark stale/sheet, sync island states and sheet, undo timeline, View model knob change, Floating shell controls, card menu, Settings and Configurations windows), then they look and behave as before and the side-by-side split divider drags.

## Spec Change Log

## Review Triage Log

### 2026-11-21 — Review pass
- verdicts: 29 findings — high 0, medium 0, low 19, false 10, maybe-false 0
- findings:
  - `[low]` `[patch]` (blind) `graph.dart` `_viewModelDemoKeys` doc still names the removed `ZanshinCatalogueState.open` — reworded to `ZanshinCatalogueModel.open`.
  - `[low]` `[reject]` (blind) `_OverlayHost`'s WHY claims an accepted reason though it calls `markNeedsBuild`, not `setState` — it rebuilds the widget under test when the test pumps a new child, the harness reason; 12.7 accepted the identical `zs_host.dart` harness with this wording; changing it would only split the two.
  - `[low]` `[reject]` (blind) `DemoProjectsWindow` and `FloatingShellDemo` build their factory in their own `build`, unlike the Design Notes — both are public; a `ViewModelFactory` parameter makes `prefer_injected_widget` ask for `@assistedInject` on them and their callers; the `ViewModelBuilder` still creates the model once.
  - `[false]` `[reject]` (blind) I1 is fixed but deferred-work.md still lists it open — the dispatch forbids editing that bullet; the loop annotates it from the Auto Run Result.
  - `[low]` `[patch]` (blind) sprint-status.yaml is not in the change — the 12-8 entry is set to done with a summary, in the closing commit.
  - `[low]` `[reject]` (blind) the split-divider test checks only the side-by-side case — the stacked branch is unchanged code; the test fails on the old geometry (`max` 88 < `min` 220).
  - `[low]` `[reject]` (blind) the 720 sample is not checked against the preview width — the catalogue opens at 1440, the smoke test at the catalogue window size reports no overflow, and a narrower window squeezes the sample's diff pane without an error (cosmetic).
  - `[low]` `[reject]` (blind) `catalogueViewModelFactory` has no direct test — every converted demo runs through it in the smoke tests; the two new tests (knob keeps the model, loaded content shows) pin its create-once behaviour.
  - `[low]` `[reject]` (blind) `_CatalogueViewModel` is not a view model — renamed to `_CatalogueProvider` it adds a DCM `prefer-match-file-name` finding (117), which the spec forbids; a doc comment now says it is the factory's `Provider`.
  - `[low]` `[patch]` (blind) the WHY in `catalogue_view_model.dart` runs past 120 columns — wrapped over two lines, the second directly above the ignore.
  - `[low]` `[reject]` (blind) disposed guards are inconsistent across the new models — the unguarded paths (`_CardMenuOpenModel`, `_FileMenuModel`'s post-frame open, `_IslandStatesModel.start`, `_SheetModel._play`, `_SceneModel._load`) had no `mounted` guard at the baseline either; behaviour unchanged.
  - `[false]` `[reject]` (blind) `_SceneModel` never disposes what it owns — the baseline `_SceneState` had no `dispose`; the profile harness ends with `exit(0)`.
  - `[low]` `[reject]` (blind) `_MatrixCellModel` fixes its state at creation — the matrix columns are constant per row and a re-open builds fresh cells; no reachable reuse with another state.
  - `[low]` `[reject]` (blind) `_DemoProjectsModel` captures `setup` at creation — each use case passes one constant closure; nothing rebuilds the demo with another.
  - `[low]` `[patch]` (blind) the shell-controls key moved and no test covers its knob — same as the verification-gap row below.
  - `[false]` `[reject]` (blind) no verification results recorded — they are recorded in the Auto Run Result, written at finalize.
  - `[low]` `[reject]` (edge) the 720 sample in a use-case area under 768 px — same as the blind preview-width row.
  - `[low]` `[reject]` (edge) `catalogueAt(route, model:)` ignores `route` when a model is given — a test helper; every caller passes a model created at the same route.
  - `[low]` `[patch]` (edge) stale `ZanshinCatalogueState.open` in a doc — same fix as the blind row.
  - `[false]` `[reject]` (edge) the new test contradicts "tests change only where a symbol changes" — that rule covers existing tests' assertions; the matrix audit asks for a test per row, and no existing assertion changed.
  - `[false]` `[reject]` (edge) a two-line WHY leaves the line above the ignore without `WHY:` — 12.7's ignores use the same two-line form; the WHY comment is the block above the ignore.
  - `[low]` `[patch]` (verification-gap) the width knob keeping Floating shell / Controls' model is unverified — new smoke test "graph/floating-shell/controls keeps its model across a window width change" (`same(model)` after `updateQueryField`).
  - `[low]` `[patch]` (verification-gap) the converted async demos' loaded state is never asserted — new smoke tests for `graph/inspector/narrow`, `undo-timeline/undo-timeline/panel`, `projects/projects-window/tree` expect `GraphInspector`, `PinnedPanel`, `ProjectsWindow` after the load.
  - `[false]` `[reject]` (intent) scope 1 read as provenance (a generated factory, the app's view-model types) — the spec chose the hand-built factory because build_runner does not read `app/widgetbook`; the DI alternative is a deferred question for Ralph.
  - `[false]` `[reject]` (intent) kept `State`s use "follows its knobs", not the epic's readability reason — the epic routes any other reason to Ralph as a listed question, which `deferred:` and deferred-work.md do.
  - `[false]` `[reject]` (intent) `_Scene` was refactored, not ignored — the outcome resolves its five findings without an ignore; an ignore covers `avoid_stateful_widget` only, not its four methods.
  - `[false]` `[reject]` (intent) I1 changed the geometry, not a clamp — clamping `max` to `min` leaves `max == min`, so the divider still cannot drag; the follow-up's goal (a demo that drags) needs room, which the 720 sample gives.
  - `[false]` `[reject]` (intent) no Auto Run Result and no recorded checks in the diff — written at finalize.
  - `[low]` `[reject]` (intent) behaviour preservation is tested only by the old tests — the two new smoke tests cover the new keeping and loading mechanism; the 2,691-test app suite and the Marionette pass cover the rest.

## Design Notes

```dart
// A demo after the change: the factory is made where the demo is built.
WidgetbookUseCase(name: 'Open', builder: (context) => _FileMenu(viewModelFactory: catalogueViewModelFactory(_FileMenuModel.new)));

class _FileMenu extends StatelessWidget {
  const _FileMenu({required this.viewModelFactory});
  final ViewModelFactory<_FileMenuModel> viewModelFactory;
  @override
  Widget build(BuildContext context) => viewModelFactory(init: (model) => model.start(), builder: (context, model, _) => /* old build, reading model */);
}
```

A `ViewModelBuilder` creates its model once in `initState` and ignores later widget changes, so a demo whose old `State` read `widget.x` live keeps passing `x` from the widget into the subtree, not through the model. Demos kept across knob changes by an `Expando` key keep that key on the kept `State`. Parallel work: the four Execution groups touch disjoint files; each checks its files with `dart analyze` of `app` (filtered) and DCM; the lead runs the tests once.

## Verification

**Commands** (`R=/Users/ralph.bergmann/development/projects/privat/Zanshin`; absolute paths, no `cd`):
- `dart analyze` with working directory `$R/app` -- expected: 34 (`prefer_single_widget_per_file` only).
- `dcm analyze -c --root-folder=$R $R/app` -- expected: 116, all `prefer-match-file-name`.
- `dart format --output=none --set-exit-if-changed $R/app` -- expected: exit 0.
- MCP `run_tests` for `$R/app` -- expected: green, ≥ 2,686.

**Manual checks:**
- Marionette in the running catalogue (`launch_app` with target `widgetbook/main.dart` in `$R/app`, then `zanshinCatalogue.open`): the folders and demos named in the last AC.

## Auto Run Result

Status: done. Blocking condition: none.

**Summary.** Every finding Story 12.8 owns is gone: 58 `inject_lints` findings (`avoid_stateful_widget` 32, `avoid_widget_methods` 26: `app/widgetbook` 51, `app/integration_test` 5, `app/test` 2) and DCM's 6 `prefer-extracting-callbacks`. A new helper, `catalogueViewModelFactory` (`app/widgetbook/catalogue_view_model.dart`), builds a `ViewModelFactory<T>` from a create function. It stands in for the factory inject.dart would generate, because build_runner does not read `app/widgetbook`. It is the one hand-built `ViewModelBuilder`, behind a reasoned ignore that goes to Ralph. Twenty-two demos and `glass_profile_test.dart`'s `_Scene` are now `StatelessWidget`s over private demo models (`ChangeNotifier`s) they get through such a factory:
- async demos start their load from a synchronous `init`, keep their old placeholders, and use a disposed flag where they checked `mounted`;
- page-state demos (`_MatrixCell`, `_Stateful<T>`, menus shown open, the field list, the tooltip, the chips, cards, toasts, the diff demos, the sync island, the push sheet) keep their state in small models.

`ZanshinCatalogue` is stateless over a public `ZanshinCatalogueModel` (route, open count, shell-theme subscription). Its `open` moved there; `main.dart`, the Marionette extension and the catalogue tests follow. Kept `State`s:
- for an accepted reason: `_ScrollDemo` (its `ScrollController`), `_ScaffoldDemo` (its text controllers), `_OverlayHost` (the harness reason, 12.7's wording);
- "no accepted reason, for Ralph": the four graph demos that follow their knobs in `didUpdateWidget`, and `TestCard`, whose `initState`s the tests count.

**Open items.**
- I1 (the split divider demo's maximum below its minimum): fixed, commit `8f8f50326d0eb950f014d73a9cf4621f9049e6d7`. The premise "in a narrow window" did not hold: the sample was a fixed 420 px long, so side by side `max` was always `room - 320` = 88 against `min` 220. Clamping `max` to `min` would still leave it undraggable. The side-by-side sample is now 720 long (`room` 708, `max` 388, default 34 % = 241); stacked is unchanged. A new smoke test fails on the old geometry.

**Files changed.**
- `app/widgetbook/catalogue_view_model.dart` (new): the factory helper.
- `app/widgetbook/{catalogue,catalogue_extension,main,demo_projects_fakes}.dart`: `ZanshinCatalogueModel`; `DemoProjectsWindow` stateless.
- `app/widgetbook/folders/{graph,controls,windows,shell,projects,bookmarks,sync,undo_timeline}.dart`: the demos as above; the four callbacks; I1.
- `app/integration_test/glass_profile_test.dart`: `_Scene` stateless over `_SceneModel`.
- `app/test/features/graph/graph_harness.dart`, `app/test/helpers/shell_host.dart`: reasoned ignores; `app/test/features/{graph/graph_controls_test,projects/project_capsule_test}.dart`: the key handler as a `_Rig` method.
- `app/test/helpers/catalogue.dart`, `app/test/widgetbook/catalogue_{extension,smoke}_test.dart`: follow `ZanshinCatalogueModel`; five new smoke tests (split divider drags; the shell-controls width knob keeps the model; three async demos leave their placeholder).
- `deferred-work.md` "Surfaced in Story 12.8", `sprint-status.yaml`.

**Review.** 29 findings (high 0, medium 0, low 19, false 10). Patched (5 entries, all low): the stale `ZanshinCatalogueState.open` doc, the WHY line's width, sprint-status, and two smoke tests (the width knob keeps the shell-controls model; three async demos show their loaded content). Deferred: none beyond the three implementation questions already in `deferred:`. Rejected, each with its reason in the Review Triage Log:
- design choices: the `_OverlayHost` wording (12.7's precedent); the two public demos building their factory inside `build` (`prefer_injected_widget`); `_CatalogueViewModel` not renamed (the rename adds a `prefer-match-file-name` finding); the hand-built factory against a generated one (a question for Ralph);
- untested or unreachable corners: the stacked split-divider case; a narrower preview than 768 px; no direct factory test; `catalogueAt`'s ignored route; captured `MatrixState` and `setup`;
- unchanged from the baseline: the unguarded post-frame and load paths;
- the intent auditor's readings (scope 1 provenance, the knob reason, `_Scene` refactored, I1 by geometry, preservation by old tests);
- false claims: I1 bullet edits, `_SceneModel` disposal, missing results, the new test against the test rule, the two-line WHY.

Follow-up review recommended: false — no high and fewer than two medium entries were patched. Patched counts by verdict: high 0, medium 0, low 5.

**Verification (targeted checks; full gate not run per the loop's gate rule).**
- `dart analyze` in `app`: 92 → 34, all `prefer_single_widget_per_file` (after the implementation and again after the review patches).
- `dcm analyze -c --root-folder=$R $R/app`: 122 → 116, all `prefer-match-file-name` (both times).
- `dart format --output=none --set-exit-if-changed $R/app`: exit 0 (both times).
- `cargo make test-app`: 2,686 passed after the implementation, 2,691 after the review patches (five new smoke tests). An MCP `run_tests` run showed six environment-only failures (XDG_CONFIG_HOME not pinned, the message asks for `cargo make test-app`) and one `graph_ports_test` whitespace-count mismatch that passed under `cargo make test-app`.
- MCP `run_tests` on `catalogue_smoke_test.dart`: the new split-divider test, then all 465 after the review patches.
- Marionette in the running catalogue (Paper and Night, no runtime errors): switch state matrix; split divider dragged side by side (34 % → 55 %); menu open on show; field list pick; tooltip open; Projects window with the search setup; capsule menu open; Graph Floating shell / Controls after its load; the Settings window (General and MyApp tabs) and the Configurations window opened for real; Undo Timeline panel. Not driven in Marionette: bookmark stale and delete sheet, sync island states and push sheet, the View model knob change, the card menu, the Shell folder's own use cases (the smoke tests open every use case; the knob change has its own test).
- `glass_profile_test.dart` analyzes clean but was not run (an integration profile).

**Residual risks.** A `ViewModelBuilder` ignores later widget changes, so a converted demo now fixes the values its model captured at creation (`MatrixState`, `setup`); no use case changes them today. At a `window width` of 1000 the Floating shell / Controls demo overflows in the test window (RenderFlex); not checked whether that predates this story (no `app/lib` change here). Six ignores wait on Ralph (the hand-built factory, four knob-following graph demos, `TestCard`).
