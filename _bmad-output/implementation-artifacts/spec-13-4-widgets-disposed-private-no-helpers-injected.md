---
title: 'Story 13.4 — Widgets — disposed instances, private members, no widget helpers, injected classes [UI]'
type: 'refactor'
created: '2026-11-29'
status: 'done'
baseline_revision: '17f6168e7c5d1b58957e44fc83804a9bfddc10a5'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-13-context.md'
  - '{project-root}/_bmad-output/project-context.md'
warnings: ['oversized']
deferred:
  - summary: >-
      Question for Ralph: 21 prefer_widget_private_members ignores on static lookups read by other libraries and public statics of zanshin_ui controls.
    evidence: |-
      InheritedWidget of/maybeOf/insetsOf lookups and zanshin_ui statics (ZsTooltip.resetWarmWindow, ZsSheet.openViews, ...) keep their shape; making them private breaks readers in other libraries, moving them changes a control's API.
      Proposal: prefer_widget_private_members ignore-static: true plus avoid_returning_widgets ignored-names: [of, maybeOf]. Tradeoff: ignore-static also passes new same-library statics; narrower: ignored-names: [of, maybeOf].
    location: >-
      see Auto Run Result, Ignores added
    severity: low
    resolved: >-
      2026-11-30 — fixed (Ralph decided the narrow option, commit 1aa50371): prefer_widget_private_members and
      avoid_returning_widgets skip `of` and `maybeOf` (`ignored-names`); their ignores are gone, the other statics keep
      theirs.
  - summary: >-
      Question for Ralph: 5 prefer_widget_private_members ignores on State fields read through a GlobalKey or tester.state.
    evidence: |-
      SettingsWindowContentState.controller, ProjectsTreeState.controller, ProjectsWindowState.controller, RevsetConfigsWindowState.draft, ZsMenuPanelState.controller are test or catalogue seams.
      Proposal: keep them, or move each to the controller the State already owns in a later story.
    severity: low
    resolved: >-
      2026-11-30 — fixed (Ralph decided, commit 1aa50371; ../lints 4f608c5): the two fields only tests read,
      SettingsWindowContentState.controller and RevsetConfigsWindowState.draft, are @visibleForTesting, which
      prefer_widget_private_members now skips; the three that product or catalogue code reads keep their ignores.
  - summary: >-
      Question for Ralph: 6 avoid_returning_widgets ignores where a function returns a concrete widget a caller reads as data or a builder typedef needs.
    evidence: |-
      openReportToast, ZsToast.withActionFocusSkip, the catalogue _toastSample, zsTextContextMenu, _RenderSliderTrack.config, ZsAppearanceOverride.maybeOf. Proposal: keep them.
    severity: low
    resolved: >-
      2026-11-30 — Ralph decided to keep them (commit 1aa50371): five ignores stay; ZsAppearanceOverride.maybeOf's
      went with the `of`/`maybeOf` ignored-names.
  - summary: >-
      avoid_undisposed_instances reports instances whose owner already disposes them; 13.4 reshaped those sites only to silence it.
    evidence: |-
      List.add into a disposed list (zs_segmented.dart:235, zs_toast.dart:226), an argument handed to a rig that disposes it (floating_shell_test.dart _pump, graph_view_test.dart create/finish), a ..dispose() cascade (app_menu_model_test.dart:796), a switch expression assigned to a field (fake_bookmark_list.dart:140).
    location: >-
      ../lints avoid_undisposed_instances
    severity: low
    resolved: >-
      2026-11-30 — fixed (../lints 4f608c5 and cf619b2; commit 1aa50371): the rule keeps an instance added to a List
      or Set, reached through a switch expression, or disposed on the way (`Foo().dispose()`, `Foo()..dispose()`);
      zs_segmented, zs_toast, fake_bookmark_list and app_menu_model_test are plain again. The rig arguments stay as
      13.4 shaped them: the rule cannot see that a rig disposes what it gets.
---

<intent-contract>

## Intent

**Problem:** `dart analyze` (repo root, 2026-11-29, after 13.3) reports 174 findings of four widget rules in the seven Dart packages: `avoid_undisposed_instances` 77, `avoid_returning_widgets` 50, `prefer_widget_private_members` 38, `avoid_constructing_injected_class` 9. Since decision 13.a the `*-analyze` gate steps fail on every finding.

**Approach:** Per rule, as the story's Scope says: keep and dispose an undisposed instance where its owner is disposed (`addTearDown(x.dispose)` in a test); make a public widget/`State` member private, or move it to the controller that owns it; turn a helper returning a widget into a widget class; get an injected class from the graph through its generated factory, as Story 12.3 did with `@assistedInject`.

## Boundaries & Constraints

**Always:**
- No change of behaviour: nothing a user sees and nothing a test asserts changes (look, keys, semantics identifiers, keyboard behaviour, focus order, tree shape that a test or layout depends on). Test counts stay the same (app 2960, zanshin_ui 525, zanshin_core 1225, zanshin_settings 66, shell 28, shell_macos 19, shell_platform_interface 7).
- Tests change only where a symbol is renamed or moved, where a `dispose`/`addTearDown` is added, or where a widget the test builds by hand now needs the factories its injected children come from (a test rig may build those factories by hand: tests are outside `avoid_constructing_injected_class`).
- `prefer_widget_private_members`, per member: used only in its own library → private (`_name`); a static helper that only builds a widget (`GraphView.atPill`/`minimap`/`inspector`/`staleNotice`) → callers build the widget (or a new widget class) themselves, the null condition at the call site; otherwise (a static lookup such as `of`/`maybeOf`/`insetsOf` on an `InheritedWidget` read from other libraries, a public static of a `zanshin_ui` control, a `State` field a test or the catalogue reads through `tester.state`/a `GlobalKey`) → an `// ignore: extra_lints/prefer_widget_private_members, <reason>` (Design Notes).
- `avoid_returning_widgets`: a helper becomes a private (or, if read from other libraries, public) widget class with the same output. A function that must return a concrete widget type that a caller reads as data (`openReportToast` → `ZsToast`, read by `withActionFocusSkip`/`tooltipMono`; `ZsToast.withActionFocusSkip`; a widget used as a render-object config) may keep its shape with an `// ignore: extra_lints/avoid_returning_widgets, <reason>` when no class keeps the type.
- `avoid_undisposed_instances`: a widget-owned instance goes into a `State` field (or the existing controller) and is disposed in that owner's `dispose`; a catalogue use case that creates one inline gets a small private `StatefulWidget` that owns and disposes it, or reuses an existing owner.
- `avoid_constructing_injected_class`: the constructing class injects the generated `XFactory` (non-`@assisted` constructor parameter) and calls `create(...)`; a class that cannot get it from the graph because it runs before the graph exists (`ZanshinWindowHost` builds `AppMenuBar` for the boot's first frame) changes so the hand-built widget no longer takes a graph type and no longer needs `@assistedInject` (e.g. `AppMenuBar` reads a `ValueListenable<AppMenuModel?>`), keeping the menu bar's shape from the first frame.
- Every `// ignore:` names the rule (`extra_lints/<rule>`) and gives the reason in the same comment; the spec lists each one with file:line, as a question for Ralph with the proposal in Design Notes, and mirrors the question into `deferred` and `deferred-work.md`.
- Regenerate inject code (`dart run build_runner build --delete-conflicting-outputs` in `app`) after constructor changes and commit what it generates.

**Never:** Touch other rules' findings or add a finding of any rule (size rules included: an extraction that pushes a function over a threshold is reshaped). Change `analysis_options.yaml` or a rule's options. Rename public symbols beyond what the rules require. Change a layout algorithm or painting. Changes outside `app/` and `packages/` besides this spec, sprint-status and deferred-work.

</intent-contract>

## Code Map

Full list: `dart analyze 2>&1 | grep -E 'avoid_undisposed_instances|prefer_widget_private_members|avoid_returning_widgets|avoid_constructing_injected_class'` from the repo root (174 lines). Rules: `../lints/README.md` (§ avoid_undisposed_instances, § avoid_returning_widgets, § prefer_widget_private_members) and `~/.pub-cache/hosted/pub.dev/inject_lints-0.4.1/README.md` (§ avoid_constructing_injected_class, § prefer_injected_widget — a public widget taking a graph type must be `@assistedInject`, so moving a factory into a widget may cascade).

- `avoid_constructing_injected_class` (9): `settings/settings_window.dart:120-131` (ConfigFilePage, GeneralTab, ImmutablePage, ProjectTab), `settings_general_tab.dart:314` and `settings_project_tab.dart:218` (SettingsAuthorFact), `settings_project_tab.dart:113` (SettingsRemotesGroup), `app/boot/zanshin_window_host.dart:140` (AppMenuBar, built by `main.dart:78` before the graph; `AppMenuBarFactory` is used nowhere), `undo_timeline/undo_timeline_rail_item.dart:150` (OperationChangesView in `_UndoTimelinePanelState.build`; the panel is built by `UndoTimelineRailItem`, built by `home/home_page.dart:97`, which is `@assistedInject`). Generated factories: `*.factory.dart` next to each class; graph: `app/lib/main.dart` (`@Component`), `app/lib/src/app/app_module.dart`, test graph `app/test/helpers/test_component.dart`. Test rig building SettingsWindow by hand: `app/test/helpers/settings_rig.dart:110`.
- `prefer_widget_private_members` (38): `graph/graph_view.dart:68-91` (4 static slot builders; callers `home/project_graph_host.dart:164-167`, `widgetbook/folders/graph.dart`, `integration_test/glass_profile_test.dart`, `test/features/graph/graph_{view,minimap,inspector}_test.dart`); same-library only: `projects/projects_tree.dart:102` heightOf, `zs_focus_ring.dart:38` offsetFor, `zs_menu_panel.dart:58` step, `widgetbook/folders/windows.dart:67,70`; State fields read by tests/catalogue: `revset_configs_window.dart:104,112`, `projects_tree.dart:209`, `projects_window.dart:169`, `settings_window.dart:81`, `zs_menu_panel.dart:167` (check each reader); `settings_height_follower.dart:195` maxHeight (check readers); cross-library static lookups: `immutable_reasons.dart:137`, `inspector_check_reveal.dart:21`, `inspector_checks_shown.dart:13`, `project_capsule.dart:64`, `shell_rail.dart:25`, `shell_scope.dart:21-40`, `app_window_actions.dart:43`, `installed_code_fonts.dart:85`, `zs_tooltip.dart:62-78`, `zs_appearance_override.dart:24` (also avoid_returning_widgets), `zs_shell_scope.dart:15-22`, `icon_registry.dart:39`, `zs_fade.dart:20`, `zs_sheet.dart:66` — move to private where the reader list shows the same library only.
- `avoid_returning_widgets` (50): graph 28 (`graph_inspector.dart` 9, `inspector_diff_hunk.dart` 9, `graph_search_field.dart` 3 incl. top-level `graphSearchHighlight`, `graph_view.dart` 4, `graph_gap_legend.dart`, `inspector_diff_view.dart`, `inspector_path_label.dart`, `revset_configs_window.dart` 1 each); app outside graph 8 (`home/open_report_toast.dart:15`, `projects_tree.dart:1282`, `projects_window.dart:1434`, `settings_immutable_page.dart:52`, `settings_remotes_group.dart:216`, `push_sheet.dart:265`, `window/zanshin_window_root.dart:123`); widgetbook 10 (`controls.dart` 4, `graph.dart` 2, `materials.dart`, `projects.dart`, `shell.dart`, `windows.dart:72`); zanshin_ui 4 (`zs_slider.dart:338` getter, `zs_text_field.dart:293` exported `zsTextContextMenu` — callers `zs_text_field.dart:626`, `zs_search_field.dart:220`, `app/.../settings_config_file_page.dart:707`; `zs_toast.dart:117`; `zs_appearance_override.dart:24`).
- `avoid_undisposed_instances` (77): lib 4 — `zs_segmented.dart:235` FocusNode, `zs_toast.dart:226` FocusNode, `graph/graph_stack_popover.dart:249` CurvedAnimation, `graph/graph_viewport.dart:65` GraphChildDelegate; widgetbook 6 (`controls.dart:235,238,576,903,1679`, `windows.dart:724`); tests 67 (`graph_card_test.dart` 24 GraphCardController, `floating_shell_test.dart` 21 `_Rig`, `graph_view_test.dart` 4 ShellController, `undo_timeline_rail_item_test.dart` 4 + `operation_changes_model_test.dart` 1 FakeTimelineActions, `window_zoom_box_test.dart` 2 + `app_windows_test.dart` 1 + `settings_window_test.dart` 1 WindowRegistry, `graph_search_field_test.dart` 2 ValueNotifier, `fake_bookmark_list.dart:140-141` ListModel, `settings_rig.dart:113,118`, `word_marks.dart:48`, `graph_inspector_test.dart:5177`, `app_menu_model_test.dart:796`, `floating_shell_view_model_test.dart:118`, `zanshin_ui/test/controls/zs_text_field_test.dart:201`). A helper that returns a new instance to a test keeps it alive for the test: register the dispose with `addTearDown` inside the helper when it has a `WidgetTester`/test scope, or at the call site.

## Tasks & Acceptance

**Execution:**
- Before editing -- the rule counts above and the test counts in Boundaries are the baseline (813 issues).
- `app/lib/src/features/graph/**`, `app/test/features/graph/**`, `app/lib/src/features/home/project_graph_host.dart`, `app/widgetbook/folders/graph.dart`, `app/integration_test/glass_profile_test.dart` -- every finding of the four rules in these files.
- `app/lib/src/features/settings/**`, `app/lib/src/features/undo_timeline/**`, `app/lib/src/app/**`, `app/lib/src/features/home/home_page.dart`, `app/lib/main.dart`, their tests and `app/test/helpers/settings_rig.dart`, `test_component.dart` -- the injected-class findings and every other finding in these files; regenerate inject code.
- The rest of `app/lib`, `app/widgetbook`, `app/test` -- every finding of the four rules.
- `packages/zanshin_ui/**` and the app call sites of a changed `zanshin_ui` symbol -- every finding of the four rules.
- `dart format app packages`.
- Marionette in the running catalogue (`zanshinCatalogue.open`): the segmented control, a toast, the stack popover, every Settings tab, the undo timeline's operation changes; the native menu bar has no catalogue page (record it).
- This spec -- list every `// ignore:` added (file:line, reason) in the Auto Run Result; mirror the questions into `deferred` and `deferred-work.md`.

**Acceptance Criteria:**
- Given the seven packages after the change, when `dart analyze` runs from the repo root, then it lists none of the four rules and the total drops by exactly 174 (813 → 639) with every other rule unchanged (avoid_long_functions 264, avoid_high_cognitive_complexity 226, avoid_high_cyclomatic_complexity 106, prefer_match_file_name 43).
- Given `app`, `zanshin_ui`, `zanshin_core`, `zanshin_settings` and the three shell packages, when their tests run, then they pass with the counts in Boundaries.
- Given every new `// ignore:`, when read, then it names the rule and the reason, and the spec lists it as a question for Ralph.
- Given the running catalogue, when Marionette opens the segmented control, a toast, the stack popover, every Settings tab and the undo timeline's operation changes, then they look and behave as before.
- Given the changed files, when `dart format --set-exit-if-changed app packages` runs, then nothing changes.

## Spec Change Log

## Review Triage Log

### 2026-11-29 — Review pass
- verdicts: 28 findings — high 0, medium 4, low 24, false 0, maybe-false 0
- findings:
  - `[low]` `[reject]` (blind) the slot null rules are written at four sites (host, catalogue, `glass_profile_test`, `graph_view_test`) — production has one copy (`ProjectGraphSlots._of`), now pinned by the host test below; a shared helper returning a widget is what the rule forbids.
  - `[medium]` `[patch]` (blind) tests named "the shell slot is null" only check model state; nothing tests the host's slot conditions — renamed the three test descriptions; host assertions added (see the verification-gap rows).
  - `[low]` `[reject]` (blind) six hand-written factory stand-ins are copied in `settings_rig.dart` and `widgetbook/folders/windows.dart` — the catalogue cannot import `app/test`, and a shared copy in `lib` would be a hand-built injected class there.
  - `[low]` `[reject]` (blind) the injected settings widgets have no graph dependencies, so the factories are ceremony; `AppMenuBar` escapes `prefer_injected_widget` only because type arguments are not checked — the story asks for the classes from the graph as Story 12.3 did; the `ValueListenable<AppMenuModel?>` shape is the spec's Boundaries choice.
  - `[low]` `[defer]` (blind) several disposal "fixes" only reshape code the rule wrongly reports (`List.add`, a rig that disposes its argument, `..dispose()`, a switch expression assigned to a field) — false positives of `../lints` `avoid_undisposed_instances`, not caused by this story; deferred and mirrored to deferred-work.md.
  - `[low]` `[reject]` (blind) `GraphViewport` makes and disposes a delegate on every update, untested — the old widget made a new delegate on every build too; the graph tests rebuild the viewport on every reload and scroll and pass.
  - `[low]` `[patch]` (blind) `_fade`'s doc says "tokens or direction" but it is remade on every dependency change — doc corrected.
  - `[low]` `[reject]` (blind) `_ActionButton` recomputes `_Actions`' enable rule — both read `graphBlockedReason` and `hasActions` of the same graph in the same frame; passing them in adds parameters for no named divergence.
  - `[low]` `[reject]` (blind) `GraphSearchHighlight` inlines the weight-600 style instead of `_weight` — moving `_weight` to a shared library adds public surface for two lines.
  - `[low]` `[patch]` (blind) `CatalogueWindows._of` / `_trackerOf` repeat the lookup and assert — the shared `_scope` is back, reading a value off the scope (returning the scope widget is the original finding).
  - `[low]` `[patch]` (blind) the `ignore-static` proposal leaves out that it also passes same-library statics — tradeoff and the narrower `ignored-names` option added to deferred-work.md and the deferred entry.
  - `[low]` `[reject]` (blind) `MatrixCell.own` still creates a notifier per cell rebuild — the old `own(X())` did the same; catalogue only, cells rarely rebuild.
  - `[low]` `[patch]` (blind) the public `RevsetConfigsWindowState` doc links the private `[_controller]` — now plain backticks.
  - `[low]` `[patch]` (blind) `SettingsGeneralTab.editors` became nullable without saying null means `detectedEditors` — constructor doc says so and why (the generated factory drops defaults).
  - `[low]` `[reject]` (blind) `word_marks.dart` disposes the painting context outside `try`/`finally` — a throwing `paint` fails the test anyway.
  - `[low]` `[reject]` (edge) the catalogue's Settings demo now disposes `InstalledCodeFonts`, so a `refresh` finishing after close would notify a disposed notifier — the read takes milliseconds and the demo must be closed in that window; the fix is a new disposed guard.
  - `[low]` `[reject]` (edge) the same for `settings_rig.dart` — the rig settles the read before teardown and the settings suites pass.
  - `[low]` `[reject]` (edge) the new `avoid_stateful_widget` ignore on `GraphViewport` is not listed as a question — its reason (a State owning a disposable the framework widget takes) is Epic 12's "Flutter needs a State" case; it is listed in the Auto Run Result.
  - `[medium]` `[patch]` (verification-gap) the host's inspector slot null condition is untested — `project_graph_host_test.dart` asserts null / `GraphInspector` / null across select and clear, inside the existing test.
  - `[medium]` `[patch]` (verification-gap) the host's stale-notice slot wiring is untested — the same test asserts null, then a `StaleNotice` with `jj workspace update-stale` after a stale op-heads event, and that its Update runs `updateStale`.
  - `[low]` `[reject]` (intent) 26 private-member findings are ignored, not fixed — the spec's chosen reading; each is a recorded question with a proposal.
  - `[low]` `[reject]` (intent) `AppMenuBar` leaves the graph instead of coming from it — it is built for the boot's first frame, before the graph exists; the spec's Boundaries name this case.
  - `[medium]` `[patch]` (intent) changed tests check test-local copies of the slot wiring — grouped with the verification-gap rows; host assertions added.
  - `[low]` `[reject]` (intent) settings tests exercise hand-written factories, not the generated ones — as the blind stand-in row; the generated wiring is compiled by `build_runner` and used by `zanshin_app_test`.
  - `[low]` `[reject]` (intent) the stack popover and the menu bar were not checked in Marionette — hover cannot be driven and the native menu bar has no catalogue page; recorded under residual risks.
  - `[low]` `[patch]` (intent) deferred-work.md entries do not follow the run's template (severity, **Follow-up:**) — rewritten in the template; spec `deferred` rewritten in the summary/evidence shape.
  - `[low]` `[reject]` (intent) one new `avoid_stateful_widget` finding is suppressed; 7 size findings disappeared — as the edge row; the size drop is a benign side effect recorded as a deviation.
  - `[low]` `[patch]` (intent) the analyze steps the gate rule names were not recorded — run: `test-dart-analyze` 375 findings, `test-ui-analyze` red on size rules only; none of the four rules in either.

## Design Notes

**Static lookups — the question for Ralph.** `extra_lints/prefer_widget_private_members` reports public statics, so every `InheritedWidget` lookup (`ShellScope.maybeOf`, 23 reads in 13 files; `ZsFade.of`; `CodeStyleScope.of`; `IconRegistryScope.maybeOf` …) and `zanshin_ui`'s public statics (`ZsTooltip.resetWarmWindow`, 18 reads in tests) are findings. Making them private breaks every reader in another library; moving them to top-level functions or to the class they return changes a control's API, which the epic forbids, and no decision chose a shape. So these keep their shape with an ignore (reason: "a lookup read by other libraries" / "public API of the control"). Proposal for Ralph: `prefer_widget_private_members: ignore-static: true` and `avoid_returning_widgets: ignored-names: [of, maybeOf]` (the lints README suggests the latter), which would replace these ignores. Same treatment for a public `State` field that tests read through `tester.state` (reason: "the test seam the tests read"), with the proposal to keep or move it to the controller the State already owns.

Shape of a slot builder moved to the call site:

```dart
inspector: scope.inspector.graph.selected == null ? null : GraphInspector(model: scope.inspector),
```

Work split for parallel workers (disjoint files): (1) graph, (2) settings/undo timeline/app frame + DI, (3) the rest of `app`, (4) `zanshin_ui`. Workers check their files with `dart analyze <files>`; the lead runs the package tests once all are done.

## Verification

**Commands** (repo root `/Users/ralph.bergmann/development/projects/privat/Zanshin`):
- `dart analyze` -- expected: 639 issues, none of the four rules.
- `cargo make --allow-private test-flutter` (app), `flutter test` in `packages/zanshin_ui`, `zanshin_settings`, the three shell packages -- expected: green, counts as in Boundaries.
- `cargo make --allow-private test-<pkg>-analyze` for `dart`, `ui` -- expected: still red (size rules until 13.11), none of the four rules.
- `dart format --set-exit-if-changed app packages` -- expected: no change.

## Auto Run Result

Status: done

**Summary.** All 174 findings of the four rules are gone. Four workers split the files as in Design Notes; the lead ran the analysis, the tests and the catalogue check.
- `avoid_constructing_injected_class` (9): `SettingsWindow` injects the four page factories, `SettingsGeneralTab` the author-fact factory, `SettingsProjectTab` the remotes-group and author-fact factories, and each calls `create(...)`. `HomePage` injects `OperationChangesViewFactory` and hands `operationViews.create` to `UndoTimelineRailItem` and `UndoTimelinePanel` as a function (`OperationChangesViewOf`), so the public panel needs no `@assistedInject`. `AppMenuBar` is no longer `@assistedInject` (its generated factory is deleted): it takes a `ValueListenable<AppMenuModel?>`, and `ZanshinWindowHost` builds it from its first frame with its existing `_menu` notifier. `main.dart`, `app_module.dart` and `test_component.dart` are unchanged; `build_runner` regenerated `main.inject.dart`, `test_component.inject.dart` and `settings_general_tab.factory.dart`. `SettingsGeneralTab.editors` became nullable (`editors ?? detectedEditors`) because the generated `create` drops parameter defaults.
- `avoid_returning_widgets` (50): helpers became private widget classes with the same output (graph inspector, diff hunk, search menu, gap legend, path label, settings `_BuiltinRow` / `_UrlLine`, `_RowCore`, `_VersionLine`, `_RemoteChip`, `_WindowKeyed`, catalogue `_Pad` / `_Live` / `_Dialog` / `_ScrollList` / `_OverCanvas` / `_Demo`). Two became public: `GraphSearchHighlight` (new file `graph_search_highlight.dart`, read by the move sheet) and the catalogue's `DemoCapsule`. Six keep their shape with an ignore (below).
- `prefer_widget_private_members` (38): same-library members became private (`_offsetFor`, `_step`, `_heightOf`, `_layoutOf`, `_tallest`, `_controller` in the jj log Configurations window, the catalogue's `_of` / `_trackerOf`). `GraphView.atPill` / `minimap` / `inspector` / `staleNotice` are gone: the host, the catalogue, `glass_profile_test` and the graph tests build the slots themselves, the null condition at the call site. 26 keep their shape with an ignore.
- `avoid_undisposed_instances` (77): `zs_segmented` and `zs_toast` put the `FocusNode` in a local before the list that already disposed it; `graph_stack_popover` keeps the list's `CurvedAnimation` in a State field and disposes it; `GraphViewport` became a `StatefulWidget` that owns and disposes its `GraphChildDelegate` around a private `_GraphScrollView`; the catalogue's `MatrixCell.own` takes a creator; tests register `addTearDown(x.dispose)` in a helper or keep the instance in a local their rig already disposes.

**Ignores added (32 lines).** Each is a `// WHY:` line directly above the `// ignore:` line, as the repo's existing ignores are (the line below is the ignore line). Questions for Ralph are mirrored into `deferred` and `deferred-work.md`.
- Accepted reason (Epic 12: Flutter needs a State for an instance it owns): `app/lib/src/features/graph/graph_viewport.dart:36` `avoid_stateful_widget` -- the State owns and disposes the child delegate.
- Question, static lookups and public statics (`prefer_widget_private_members`): `graph/immutable_reasons.dart:138` (`ImmutableReasonScope.maybeOf`), `graph/inspector_check_reveal.dart:22` (`revealedOf`), `graph/inspector_checks_shown.dart:14` (`InspectorChecksShown.of`), `projects/project_capsule.dart:65` (`menuPositionOf`), `shell/shell_rail.dart:26` (`buttonCentre`), `shell/shell_scope.dart:22,28,38` (`insetsOf`, `of`, `maybeOf`), `window/app_window_actions.dart:44` (`AppWindowActionsScope.maybeOf`), `window/installed_code_fonts.dart:86` (`CodeStyleScope.of`) -- all under `app/lib/src/features/`; `packages/zanshin_ui/lib/src/controls/zs_tooltip.dart:63,68,75,85` (`isWarm`, `semanticsOf`, `markClosed`, `resetWarmWindow`), `design/zs_appearance_override.dart:25` (`maybeOf`, also `avoid_returning_widgets`), `design/zs_shell_scope.dart:16,22,27` (`maybeOf`, `alwaysShowsScrollBars`, `jumpsToClickedSpot`), `icons/icon_registry.dart:40` (`IconRegistryScope.maybeOf`), `materials/zs_fade.dart:21` (`ZsFade.of`), `materials/zs_sheet.dart:67` (`openViews`) -- under `packages/zanshin_ui/lib/src/`. Reason: a lookup read by other libraries, or public API of the control. Proposal: `ignore-static: true` and `ignored-names: [of, maybeOf]`, as in Design Notes.
- Question, State fields read through a `GlobalKey` or `tester.state` (`prefer_widget_private_members`): `app/lib/src/features/settings/settings_window.dart:98` (`controller`), `projects/projects_tree.dart:210` (`controller`), `projects/projects_window.dart:170` (`controller`), `graph/revset_configs/revset_configs_window.dart:113` (`draft`), `packages/zanshin_ui/lib/src/controls/zs_menu_panel.dart:168` (`controller`). Reason: the test seam the tests read, or another library's widget reads it through a `GlobalKey`. Proposal: keep, or move each to the controller the State owns.
- Question, a concrete widget read as data (`avoid_returning_widgets`): `app/lib/src/features/home/open_report_toast.dart:16` (`openReportToast` → `ZsToast`), `app/widgetbook/folders/graph.dart:2067` (`_toastSample`, the `ShellToastBuilder` typedef), `packages/zanshin_ui/lib/src/controls/zs_toast.dart:118` (`withActionFocusSkip`), `zs_text_field.dart:294` (`zsTextContextMenu`, the `contextMenuBuilder`; a class would change the control's API), `zs_slider.dart:340` (the render object's `config` getter, which `avoid_setters_without_getters` keeps), plus `zs_appearance_override.dart:25` above. Proposal: keep.

**Deviation: 7 size findings gone.** Turning graph helpers into widget classes shrank their parents' `build`, so `_MenuList.build` (long, cognitive, cyclomatic), `_GapText.build` and `_GapArrows.build` (long), `_Title.build` (cognitive) and `_UnifiedHunk.build` (cyclomatic) left the size rules. No finding of any rule was added. `dart analyze` therefore reports 632, not 639: avoid_long_functions 261 (264), avoid_high_cognitive_complexity 224 (226), avoid_high_cyclomatic_complexity 104 (106), prefer_match_file_name 43.

**Behaviour notes (same output, keys, identifiers and focus).** New elements in the tree where a helper became a class, and `AppMenuBar` above its `ValueListenableBuilder` instead of below it. `GraphViewport` disposes the old delegate in `didUpdateWidget` before the render viewport swaps it (the swap only removes its listener and reads it). The catalogue's Settings demo now disposes its `InstalledCodeFonts`. `_ActionButton` in the inspector lost two parameters no caller passed; `_NoNewline` lost a `Padding(EdgeInsets.zero)`. The stale-notice wiring (`StaleNotice` from `model.stale`) is now written at each call site (host, catalogue, `graph_view_test`).

**Files changed.** 77 modified files in `app/lib`, `app/test`, `app/widgetbook`, `app/integration_test` and `packages/zanshin_ui`, the new `app/lib/src/features/graph/graph_search_highlight.dart`, the deleted `app/lib/src/app/menu/app_menu_model.factory.dart`, `sprint-status.yaml` (13-4 `done`), `deferred-work.md`, this spec. The review pass added assertions to `app/test/features/home/project_graph_host_test.dart` and renamed three test descriptions.

**Verification.**
- `dart analyze` (repo root): 813 → 632, none of the four rules, no errors (see the deviation above).
- `dart format --set-exit-if-changed app packages`: no change.
- `cargo make --allow-private test-flutter` (app): +2960, all passed. `flutter test` in `packages/zanshin_ui`: +525, all passed. `zanshin_core`, `zanshin_settings` and the three shell packages have no changed file; their tests were not re-run.
- Marionette in the running catalogue: the segmented control (state matrix) and the toasts (Replay) look as before; the graph view model opens and expands a stack; the Settings window shows General, the project tab with its remotes, Immutable commits and Config file (element trees read through `get_interactive_elements`: the window reports 0×0 bounds and cannot be screenshotted, the same at the baseline revision, checked with a stash); the undo timeline's "Show changes" shows the operation's changed commits and diff. The stack popover opens only on hover, which Marionette cannot do, and has no open use case: `graph_stacks_test.dart` covers it. The native menu bar has no catalogue page.

**Review.** 28 findings (high 0, medium 4, low 24, false 0, maybe-false 0). Patched: one entry at medium (the host's inspector and stale-notice slots now asserted in `project_graph_host_test.dart`'s existing test, the three misnamed test descriptions renamed — grouping the blind, both verification-gap and one intent row) and low entries: the `_fade` doc, the private-member doc link, the `editors` null doc, `CatalogueWindows._scope` restored as a value reader, deferred-work.md in the run's template with the `ignore-static` tradeoff, the analyze steps run. Deferred: `avoid_undisposed_instances` false positives in `../lints` (low, mirrored to deferred-work.md). Rejected, with reasons in the triage log: slot wiring copies in catalogue and tests, the duplicated factory stand-ins, factories as ceremony, the viewport delegate churn, `_ActionButton`'s enable rule, the weight helper, `MatrixCell.own` growth, `word_marks` try/finally, the two `InstalledCodeFonts` dispose races, the `GraphViewport` ignore as a question, the ignored private members, `AppMenuBar` outside the graph, hand-written settings factories in tests, the unchecked popover and menu bar, the new suppressed `avoid_stateful_widget` and the size side effect. Patched counts by verdict: high 0, medium 1, low 6. Follow-up review recommended: false (one medium entry, no high).

**Final verification (after the review patches; gate rule of this run: targeted checks, no full gate).**
- `dart analyze` (repo root): 632 issues — avoid_long_functions 261, avoid_high_cognitive_complexity 224, avoid_high_cyclomatic_complexity 104, prefer_match_file_name 43; none of the four rules, no errors.
- `cargo make --allow-private test-dart-analyze`: 375 findings, red on the size and file-name rules (13.5–13.11), none of the four rules. `cargo make --allow-private test-ui-analyze`: red on size rules only, none of the four rules.
- `dart format --set-exit-if-changed app packages`: 0 changed.
- `cargo make --allow-private test-flutter` (app): +2960, all passed. `flutter test` in `packages/zanshin_ui`: +525, all passed. Counts equal to 13.3's.
- Not run: `zanshin_core`, `zanshin_settings` and the shell packages (no changed file); no Rust touched, so no cargo test, clippy, fmt or codegen.

**Residual risks.** The stack popover (hover only) and the native menu bar were not looked at in Marionette; the menu bar's construction changed most (`AppMenuBar` now wraps its own `ValueListenableBuilder`; `zanshin_window_host_test.dart` and `app_menu_model_test.dart` drive it). The catalogue's Settings demo now disposes its `InstalledCodeFonts`: closing the demo while a font read is still running would assert in a debug build. 32 new ignores wait on Ralph's answer to the three questions.
