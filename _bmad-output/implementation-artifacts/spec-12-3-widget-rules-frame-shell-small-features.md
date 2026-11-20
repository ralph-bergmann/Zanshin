---
title: 'Story 12.3 — Widget rules: frame, shell and small features; the DI rules'
type: 'refactor'
created: '2026-11-20'
status: 'done'
baseline_revision: '6ded08a2b3a43e4ec35464f36453629f3a81b78f'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-12-context.md'
  - '{project-root}/../lints/README.md'
warnings: ['oversized']
deferred:
  - 'RefDeleteSheet keeps a State for its chosen option and hover (reason not on the epic list); proposal: a ValueNotifier<RefDeleteChoice> from the host, or accept'
  - 'WindowChromeBuilder keeps a State to follow View.of in didChangeDependencies (reason not on the epic list); proposal: accept or add the reason'
  - 'OverlayPortalController (PushSheetHost, RefDeleteHost, BookmarkListPanel) and MenuController (operation_changes.dart _Files) read as accepted controller reasons; confirm'
  - 'Six new prefer_injected_widget in settings/ (SettingsViewModel is @inject now) handed to Story 12.4'
  - 'ShellController.shownPanel/shownFlyout hold the panels exit memory; ShellEnterExit shared public class'
  - 'push sheet rows and result rows are separate widget types; a checkbox no longer animates on the switch to done'
  - 'inject.dart generator writes inline function types of @assisted params without import prefixes; typedef ProjectGraphSlotsBuilder works around it'
  - 'Marionette check run in the catalogue (shell pinned panel, bookmarks row buttons, delete sheet choice, undo timeline with Show changes and Tab focus, push sheet with Allow, toast replay); the native menu bar (AppMenuBar) has no catalogue page and was not looked at'
---

<intent-contract>

## Intent

**Problem:** Ralph's analyzer plugin `inject_lints` reports about 105 findings in `app/lib/src/app/` and `app/lib/src/features/{shell,window,home,bookmarks,sync,undo_timeline}/` (`avoid_stateful_widget`, `avoid_widget_methods`, `prefer_injected_widget`, `prefer_inject_over_provides`, `comment_references`), DCM reports `prefer-extracting-callbacks` there, and the 17 `prefer_single_entry_point` findings in `app/test/helpers/test_component.dart` plus the two `prefer_injected_widget` findings in `app/widgetbook/folders/windows.dart` are this story's too. The gate is red until the epic is done.

**Approach:** Refactor the widgets to the plugin's pattern without any change of behaviour: build helpers become private widgets, logic and UI state move to view models or controllers, a `State` stays only where Flutter needs one (reasoned ignore), DI-graph widgets get `@assistedInject`, `settingsViewModel` becomes an `@inject` class, the three project-scope providers keep a reasoned ignore.

## Boundaries & Constraints

**Always:** No change of behaviour: same look, same keyboard and focus behaviour, same semantics identifiers and labels, same timings, same disposal order. Tests keep asserting the same things; a test changes only where a constructor, symbol or file it names changes (e.g. `tester.state(...)` of a widget that is no longer stateful becomes `tester.element(...)` for the same no-remount check). Ignores only for the accepted reasons (epic context § Ignores), written as `// WHY: <reason>` on the line above `// ignore: inject_lints/<rule>` (or `// ignore_for_file:`), the convention 12.1 used for `prefer-commenting-analyzer-ignores`. A widget only its file uses is private. Architecture limits (`app/test/architecture/layers_test.dart`): the frame (`app/lib/src/app/`) is imported by no feature, no feature-import cycle. Run `dart run build_runner build --delete-conflicting-outputs` in `app/` after DI changes and commit the regenerated `*.factory.dart` / `*.inject.dart`. Every question for Ralph (an ignore with a reason the epic does not accept, a test that cannot stay as it is) goes to the spec's `deferred:` and to `deferred-work.md` under `## Surfaced in Story 12.3 (bmad-build-auto, 2026-11-20)`. Absolute paths; never a bare `cd`.

**Never:** Touch the feature folders of 12.4–12.6 (`projects`, `settings`, `graph`) beyond a constructor call or import a change here forces. Fix `prefer_single_widget_per_file` / `prefer-match-file-name` (Story 12.9) or add a new finding of them. Fix the other catalogue findings in `windows.dart` (Story 12.8) beyond the two `prefer_injected_widget`. Static widget methods or closure-typed fields as a dodge for `avoid_widget_methods`. Change `linter/*.yaml`. Run the full gate (`cargo make test` / `test-full` / `coverage`).

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Build helper | `Widget _header(...)`, `List<Widget> _buttons(...)` in a widget or `State` | a private `StatelessWidget` in the same file, taking what it read as fields; a list helper becomes a widget that builds the list's container | none |
| Pure computation | `String _reason(...)`, `_command`, `_actionLabel`, `_keyed` | a top-level private function, a getter, or a method of the model it reads | none |
| Logic, handler, listener | `_sync`, `_report`, `_pick`, `_restore`, `_enter`, `_key`, `_run` | a method of a view model / controller (`ChangeNotifier` or plain class); the tree takes a tear-off (`onPressed: model.save`) | keep the old guards (`mounted` → the controller's `disposed`), the old order of notify and post-frame callbacks |
| State Flutter needs | a `State` owning an `AnimationController`/vsync, `FocusNode`, text or scroll controller | `State` kept with `// WHY:` + `// ignore: inject_lints/avoid_stateful_widget`; its non-lifecycle methods move into a controller it creates in `initState` (vsync = the `State`) and disposes in `dispose` | none |
| State without such an object | UI flags (hover, focus, chosen option), a listener, a stream | `StatelessWidget`; the flags live in a view model: through an injected `ViewModelFactory<T>` for a widget the DI graph builds, else in the model or controller its parent already owns (e.g. a hovered-row `ValueNotifier` in the panel's controller) | if no owner fits without changing behaviour, keep the `State` with an ignore and ask Ralph (deferred) |
| DI widget | `AppMenuBar`, `ProjectGraphHost`, `OperationChangesView`, `CatalogueWindows`, `CatalogueWindowRoot` | `@assistedInject` on the constructor; caller-passed values `@assisted`, graph types injected; a `part '<file>.factory.dart'` where the generator needs one (not for `app/widgetbook`, which build_runner does not read) | none |

</intent-contract>

## Code Map

Findings on `6ded08a2` (`dart analyze` in `app` alone; DCM over the scope folders). Counts per file, plugin rule `avoid_widget_methods` = AWM, `avoid_stateful_widget` = ASW:

- `app/lib/src/features/sync/push_sheet.dart` -- AWM 16, ASW 2 (`PushSheetHost` holds `OverlayPortalController`, `CalmHold`; `PushSheet` holds `FocusNode`s, `ZsTextEditingController`, `ScrollController`). Model: `push_sheet_model.dart`. Build helpers `_header`, `_body`, `_sectionHeader`, `_row`, `_refused`, `_fixIt`, `_rejection`, `_inlineAllow`, `_allowChip`, `_changeRow`, `_resultRows`, `_resultRow`, `_doneNote`, `_footer`.
- `app/lib/src/features/sync/sync_island.dart` -- AWM 2 (`_fetch`, `_push` on a `StatelessWidget`).
- `app/lib/src/features/bookmarks/bookmark_list_view.dart` -- AWM 15, ASW 3, DCM callback `:177`. `BookmarkListPanel` (text controller, `OverlayPortalController`, `_renaming`, `_closing`), `_FolderRow` / `BookmarkRowTile` (`FocusNode`, hover, focus). Model: `ListModel` (`bookmark_list_model.dart`).
- `app/lib/src/features/bookmarks/ref_delete.dart` -- AWM 2, ASW 3, DCM callback `:308`. `RefDeleteHost` (`OverlayPortalController`, `_shown`, `_closing`), `RefDeleteSheet` (`_choice`), `_ChoiceRow` (hover). Flow: `RefDeleteFlow` in the same file.
- `app/lib/src/features/shell/floating_shell.dart` -- AWM 12, ASW 3, DCM callback `:659`. `_FloatingShellState` (4 `FocusNode`s, preview, stale, inspector, `_beforeToast`); `_MinimapMotion` (`_gone`, no ticker); `_FadeMotion` (ticker). Controller: `shell_controller.dart`.
- `app/lib/src/features/shell/pinned_panel.dart` -- AWM 2, ASW 3: `ShellPanels` (`_panel`, `_flyout`), `PinnedPanel` (`ScrollController`), `ShellPanelMotion` (ticker). `floating_shell_test.dart:513-526` checks the `State` of `ShellPanels` / `PinnedPanel` survives.
- `app/lib/src/features/shell/shell_toast.dart` -- AWM 8, ASW 1: `ShellToastView` (3 `AnimationController`s, `FocusNode`, hover). Queue: `ShellToasts` in the same file.
- `app/lib/src/features/undo_timeline/undo_timeline_view.dart` -- AWM 5, ASW 2: `UndoTimelinePanel` (`FocusNode`, `_open` view), `_OperationRow` (hover, focus). Model: `undo_timeline_model.dart`.
- `app/lib/src/features/undo_timeline/operation_changes.dart` -- `OperationChangesView` `prefer_injected_widget` (`:701`, its `model` is `OperationChangesModel`, `@assistedInject` already), AWM 2 (`_header`, `_body`), ASW `_Files` (`MenuController`), DCM callback `:750`. Built by `undo_timeline_view.dart:149` and `app/widgetbook/folders/undo_timeline.dart:120`.
- `app/lib/src/features/home/home_page.dart` -- AWM 3 (`HomePage._place`, `_OpenReportToastState._report`, `_track`), ASW `_OpenReportToast` (listener on `session.openReport`), `_OnWindowActive` (`didChangeDependencies` on `ZsAppearance.inactive`). Page view model: `FloatingShellViewModel` (`shell/floating_shell_view_model.dart`, `@inject`).
- `app/lib/src/features/home/project_graph_host.dart` -- ASW + `prefer_injected_widget` + AWM 3 (`_sync`, `_drop`, `_reload`): one `ProjectScope` per open repo, publishes `ActiveGraph`. `inject_flutter`'s `SubcomponentBuilder` / `ViewModelFactory` are candidates. Tests: `app/test/features/home/project_graph_host_test.dart` build it directly (`:60`, `:179`, `:333`).
- `app/lib/src/features/home/project_scope.dart` -- `prefer_inject_over_provides` at `:74` `graphViewModel`, `:137` `projectFiles`, `:189` `graphToasts`: all `@singleton` of the `ProjectComponent` subcomponent → keep, `// WHY:` + ignore.
- `app/lib/src/app/app_module.dart:77` -- `settingsViewModel` → `@inject` on `SettingsViewModel`'s constructor (`settings/settings_view_model.dart:332`; it has an optional `readsOf` used by `test/helpers/settings_rig.dart:113` and `windows.dart:761`). If the generator cannot skip the optional parameter, keep `readsOf` reachable for those two without a provider (e.g. a second constructor) — behaviour unchanged.
- `app/lib/src/app/menu/app_menu.dart:734` -- `AppMenuBar` `prefer_injected_widget`; `model` is null during the boot (`app/boot/boot_window_host.dart:140`) → `@assisted`. Test: `test/app/menu/app_menu_test.dart:270`.
- `app/lib/src/app/boot/splash_card.dart:32` -- ASW, `SingleTickerProviderStateMixin` → ignore.
- `app/lib/src/features/window/window_chrome_builder.dart` -- ASW (`StreamSubscription`, view id), AWM `_apply`, `_stop`. `zanshin_window_root.dart:117` AWM `_keyed`. `splash_window_controller.dart:37` `comment_references`.
- `app/widgetbook/folders/windows.dart:51` `CatalogueWindows` (an `InheritedWidget` taking `ActiveWindowTracker`), `:85` `CatalogueWindowRoot` -- `prefer_injected_widget` only.
- `app/test/helpers/test_component.dart` -- 17 `prefer_single_entry_point` → one `ignore_for_file` with the reason (README: a test component needs several entry points).
- Existing DI examples: `HomePage` (`ViewModelFactory<FloatingShellViewModel>`, `@assistedInject`), `zanshin_window_root.dart:42`, `OperationChangesModel` (`@assistedInject` + `@assisted`).

## Tasks & Acceptance

**Execution:**
- Before editing -- record `dart analyze` of `app` (finding list) and the `cargo make test-app` count -- the baseline for "no new finding" and "same count" (12.2 ended at 2,678).
- `app/lib/src/features/sync/{push_sheet,sync_island}.dart` -- apply the matrix to every owned finding -- scope 1.
- `app/lib/src/features/bookmarks/{bookmark_list_view,ref_delete}.dart` -- apply the matrix; DCM callbacks `:177`, `:308` become tear-offs -- scope 1.
- `app/lib/src/features/shell/{floating_shell,pinned_panel,shell_toast}.dart` -- apply the matrix; DCM callback `:659` -- scope 1.
- `app/lib/src/features/undo_timeline/{undo_timeline_view,operation_changes}.dart` -- apply the matrix; `OperationChangesView` `@assistedInject` -- scopes 1, 2.
- `app/lib/src/features/home/{home_page,project_graph_host,project_scope}.dart` -- apply the matrix; `ProjectGraphHost` `@assistedInject`; the three providers' ignores -- scopes 1–3.
- `app/lib/src/app/{app_module.dart,menu/app_menu.dart,boot/splash_card.dart}`, `app/lib/src/features/settings/settings_view_model.dart` -- `SettingsViewModel` `@inject`, provider removed; `AppMenuBar` `@assistedInject`; splash ignore -- scopes 1–3.
- `app/lib/src/features/window/{window_chrome_builder,zanshin_window_root,splash_window_controller}.dart` -- apply the matrix; fix the comment reference -- scopes 1, 5.
- `app/widgetbook/folders/windows.dart` -- `@assistedInject` on `CatalogueWindows`, `CatalogueWindowRoot` -- scope 2.
- `app/test/helpers/test_component.dart` -- `ignore_for_file` with reason -- scope 4.
- Tests named in the Code Map -- adjust only where a constructor or symbol changed -- keep same assertions.
- `app/` -- `dart run build_runner build --delete-conflicting-outputs`; commit generated files.
- `deferred-work.md` + `deferred:` -- every question for Ralph -- the run's mirroring rule.

**Acceptance Criteria:**
- Given `app` analyzed alone, when `dart analyze` runs, then no `avoid_stateful_widget`, `avoid_widget_methods`, `prefer_injected_widget`, `prefer_inject_over_provides`, `prefer_single_entry_point` or `comment_references` remains in the scope files, the plugin's other findings outside the scope are unchanged, and no other diagnostic is new.
- Given the scope folders, when `dcm analyze` runs, then it reports no `prefer-extracting-callbacks` or `always-remove-listener` there (except `windows.dart:524`/`:781`, Story 12.8) and no rule's count rises (before: `prefer-match-file-name` 26 in the same paths).
- Given `cargo make test-app` and `flutter test` of every other touched package, when run, then they are green with the same test count as before.
- Given every new ignore, when read, then a `// WHY:` line names one of the epic's accepted reasons, or the case is listed in `deferred:` for Ralph.
- Given the catalogue, when Marionette opens the menu bar's window, the floating shell with a toast, the bookmarks panel, the push sheet and the undo timeline (`zanshinCatalogue.open`), then they look and behave as before; if the catalogue cannot be run unattended, the spec records that.

## Spec Change Log

## Review Triage Log

### 2026-11-21 — Review pass
- verdicts: 30 findings — high 0, medium 2, low 22, false 6, maybe-false 0
- findings:
  - `[low]` `[reject]` (intent) four widgets annotated `@assistedInject` with every parameter `@assisted`, factories unused — scope item 2 asks for exactly "Each gets `@assistedInject`"; routing the call sites through factories changes the boot and catalogue wiring for no rule.
  - `[low]` `[patch]` (intent) `_Files` keeps its `State` for a `MenuController`, not flagged — added to the controller question in `deferred:` and deferred-work.md.
  - `[low]` `[reject]` (intent) push-sheet checkbox animation and the shell's exit memory differ — both already in `deferred:` / deferred-work.md for Ralph.
  - `[false]` `[reject]` (intent) smaller shifts: `_OnWindowActive` in `build`, listener in `init`, toasts stored once — `build` and `didChangeDependencies` both run in the same rebuild pass with the same flag guard; the shell view model's `toasts` is one object for the host's whole life (the host sits under that view model's builder).
  - `[low]` `[reject]` (intent) no tests target the new view models — the verification-gap layer checked coverage (`home_page_test.dart:332-534`, `project_graph_host_test.dart`, undo/bookmarks/toast tests); its two real gaps are patched below.
  - `[medium]` `[defer]` (intent) six new `prefer_injected_widget` in `settings/` against the AC "no other diagnostic is new" — they sit in Story 12.4's files, which own every plugin finding left there (epic ownership rule); already in `deferred:` and deferred-work.md.
  - `[low]` `[reject]` (intent) menu bar not checked in Marionette — it is native and has no catalogue page; noted in deferred.
  - `[false]` `[reject]` (intent) the spec records no check outcomes — recorded under Auto Run Result at finalize.
  - `[false]` `[reject]` (intent) mirroring in the same commit cannot be judged — spec and deferred-work.md are committed together at finalize.
  - `[low]` `[patch]` (blind) `_BookmarkListPanelController` keeps the first `ListModel` — `didUpdateWidget` now hands the panel's current model to the controller (`model` no longer final).
  - `[low]` `[patch]` (blind) `showOpenReports` adds a second listener on a second call — the listener is added only once.
  - `[low]` `[reject]` (blind) `ProjectGraphHostViewModel` gets `ActiveGraph` / toasts through `start()` — a design choice with no named failure; `start` runs once per view model through `init`.
  - `[low]` `[reject]` (blind) annotation-only `@assistedInject` — same as the first intent row.
  - `[low]` `[reject]` (blind) undo-timeline hover rebuilds every row and may hold a gone row's element — invisible on a page-sized list; a stale element never matches a new row, so the look is as before.
  - `[low]` `[reject]` (blind) view memory written during `build` into `ShellController` / `_ShellView` — acknowledged in deferred; behaviour checked in Marionette and `pinned_panel_test.dart:119`.
  - `[false]` `[reject]` (blind) `_OnWindowActive` side effect in `build` — same as the intent row: same pass, same flag guard as the old `didChangeDependencies`.
  - `[low]` `[reject]` (blind) `_railItem` duplicated in `floating_shell.dart` and `pinned_panel.dart` — the two States each had their own `_item` before; not this story's duplication.
  - `[false]` `[reject]` (blind) controllers keep a `BuildContext` without a mounted check — they live and die with their `State`; the old code used the same `State.context`.
  - `[low]` `[reject]` (blind) no tests for the new view-model logic — same as the intent row.
  - `[low]` `[patch]` (blind) `RefDeleteSheet` ignore comment carries review status — the "open question for Ralph" clause removed; the question stays in deferred-work.md.
  - `[low]` `[patch]` (blind) the deferred-work note says `_Row`/`_ResultRow` replaced `_RowShell` — corrected: two widget types around the shared `_RowShell`.
  - `[low]` `[reject]` (blind) `_Refused` hardcodes spacing 3 while `_Rejection` takes it — its only parent passes 3/stretch, so the layout is identical (checked in the catalogue's push sheet).
  - `[medium]` `[defer]` (blind) new settings findings and generated files missing from the diff — the findings are the deferred 12.4 hand-over; the `*.inject.dart` files were left out of the review diff on purpose and compile in the 2,680-test run.
  - `[low]` `[patch]` (edge) duplicate `openReport` listener — same fix as the blind row.
  - `[false]` `[reject]` (edge) the host keeps the first `toasts` / `activeGraph` — both are fixed for the host's life (shell view model's queue, a singleton).
  - `[low]` `[patch]` (edge) `confirm` after `closed` dereferences a null `renaming` — `confirm` now renames only while a name is set.
  - `[low]` `[reject]` (edge) push-sheet checkbox animation claim — acknowledged in deferred.
  - `[low]` `[reject]` (edge) exit memory on the controller — acknowledged in deferred.
  - `[low]` `[patch]` (verification-gap) the minimap's new Offstage rule is untested — test added to `floating_shell_test.dart` (offstage behind the inspector, onstage in calm, offstage after).
  - `[low]` `[patch]` (verification-gap) the delete sheet's shared hover is untested — test added to `ref_delete_test.dart` (fill on the hovered row only, follows the pointer).

## Design Notes

Controller for a `State` Flutter needs (shape, not code to copy):

```dart
// WHY: Flutter needs a State for the toast's AnimationControllers (vsync).
// ignore: inject_lints/avoid_stateful_widget
class ShellToastView extends StatefulWidget { ... }

class _ShellToastViewState extends State<ShellToastView> with TickerProviderStateMixin {
  late final _ToastMotion _motion = _ToastMotion(vsync: this, toasts: widget.toasts);
  @override
  void dispose() { _motion.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => MouseRegion(onEnter: _motion.enter, ...);
}
```

Parallel work: disjoint file groups (sync; bookmarks; shell; undo_timeline + window; home + app + widgetbook + test_component). Each worker edits with Edit only and checks its files with `dart analyze` of `app` (filtered to its files) and the DCM command; the lead runs build_runner and the tests once, after all groups.

## Verification

**Commands** (`R=/Users/ralph.bergmann/development/projects/privat/Zanshin`; absolute paths, no `cd`):
- `dart analyze` with working directory `$R/app` -- expected: none of the owned findings in the scope files; nothing new elsewhere.
- `dcm analyze --root-folder=$R $R/app/lib/src/app $R/app/lib/src/features/shell $R/app/lib/src/features/window $R/app/lib/src/features/home $R/app/lib/src/features/bookmarks $R/app/lib/src/features/sync $R/app/lib/src/features/undo_timeline $R/app/widgetbook/folders/windows.dart` -- expected: only `prefer-match-file-name` (26) and the two `windows.dart` callbacks.
- `cargo make test-app` -- expected: green, count equal to the baseline.
- `dart format --output=none --set-exit-if-changed $R/app` -- expected: exit 0.

**Manual checks:**
- Marionette in the running catalogue (`flutter run -d macos -t widgetbook/main.dart` via the Dart MCP `launch_app`, then `zanshinCatalogue.open`): the five views of the last AC.

## Auto Run Result

Status: done. Blocking condition: none.

**Summary.** Every finding Story 12.3 owns is gone. In `app/lib/src/app/` and `features/{shell,window,home,bookmarks,sync,undo_timeline}/`, build helpers became private widgets and logic moved into private controllers the widgets or their remaining `State`s own; the tree takes tear-offs of controller methods. A `State` stays only with a `// WHY:` + `// ignore: inject_lints/avoid_stateful_widget` (FocusNodes, AnimationControllers, a ScrollController, text controllers; OverlayPortalController, MenuController and two other reasons are questions for Ralph). `HomePage` gets `HomePageViewModel` (window-active refresh, open-report toasts) and `ProjectGraphHost` gets `ProjectGraphHostViewModel` through injected `ViewModelFactory`s; `ProjectGraphHost`, `AppMenuBar`, `OperationChangesView`, `CatalogueWindows` and `CatalogueWindowRoot` carry `@assistedInject`. `SettingsViewModel` is an `@inject` class (`.withReads` for the test rig and catalogue); the three project-scope providers keep a reasoned ignore; `test_component.dart` has one `ignore_for_file`; the comment reference is fixed.

**Files changed.**
- `app/lib/src/features/{sync,bookmarks,shell,undo_timeline,window,home}/*.dart`: the refactor; new `home/home_page_view_model.dart`, `home/project_graph_host_view_model.dart`; `shell/shell_controller.dart` holds the panels' exit memory.
- `app/lib/src/app/{app_module.dart,menu/app_menu.dart,boot/splash_card.dart}`, `features/settings/settings_view_model.dart`: DI rules, splash ignore.
- Generated: `main.inject.dart`, `test_component.inject.dart`, `app_menu.factory.dart`, `project_graph_host.factory.dart`, `operation_changes.factory.dart`.
- Tests: `project_graph_host_test.dart` (graph factory), `zanshin_app_test.dart` (`activeGraph` read from the host), `floating_shell_test.dart` (`tester.element`; new minimap Offstage test), `ref_delete_test.dart` (new choice-row hover test), `settings_rig.dart`, `test_component.dart`; `app/widgetbook/folders/windows.dart`.
- `deferred-work.md` "Surfaced in Story 12.3", `sprint-status.yaml`.

**Review.** 30 findings: 8 patched (all low: bookmark panel model follows the widget, `confirm` null guard, idempotent open-report listener, two missing tests, the RefDeleteSheet comment, the deferred-work note, the MenuController question), 2 deferred (medium: the six `prefer_injected_widget` findings in `settings/` handed to Story 12.4), 20 rejected (6 false, 14 low; reasons in the Review Triage Log). Patched counts by verdict: high 0, medium 0, low 8. Follow-up review recommended: false.

**Verification (targeted checks; full gate not run per the loop's gate rule).**
- `dart analyze` in `app` alone: no owned finding left in the scope files; plugin totals 104 → 81 `avoid_stateful_widget`, 502 → 429 `avoid_widget_methods`, 4 → 0 `prefer_inject_over_provides`, 17 → 0 `prefer_single_entry_point`, 1 → 0 `comment_references`; `prefer_injected_widget` 5 → 6 (all six new, in `settings/`, deferred to 12.4); `prefer_single_widget_per_file` unchanged per file (34).
- `dcm analyze` over the scope paths: `prefer-match-file-name` 26 (unchanged), `prefer-extracting-callbacks` only `windows.dart:532`/`:789` (Story 12.8), no `always-remove-listener`.
- `dart format --output=none --set-exit-if-changed app`: exit 0.
- `cargo make test-app`: 2,678 passed before the review patches (2,678 at baseline), 2,680 after (two new tests).
- Marionette in the running catalogue: shell pinned panel, bookmarks row buttons, delete sheet (choice switch), undo timeline (Show changes, Back, Tab to a row's actions), push sheet (Allow empty descriptions → flag in the command), toast replay — as before. The native menu bar has no catalogue page and was not looked at.

**Residual risks.** Behaviour notes in deferred-work.md: the push sheet's result rows mount anew on the switch to done, the panels' exit memory lives on `ShellController`. Several ignore reasons wait on Ralph. The six settings findings keep `dart analyze` of `app` red for `prefer_injected_widget` until Story 12.4.
