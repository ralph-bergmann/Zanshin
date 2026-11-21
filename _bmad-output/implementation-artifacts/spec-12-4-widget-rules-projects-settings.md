---
title: 'Story 12.4 — Widget rules: Projects and Settings'
type: 'refactor'
created: '2026-11-21'
status: 'done'
baseline_revision: '94a74553b215f7e619166cdf0aeb17ca74a9ea26'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-12-context.md'
  - '{project-root}/_bmad-output/implementation-artifacts/spec-12-3-widget-rules-frame-shell-small-features.md'
  - '{project-root}/../lints/README.md'
warnings: ['oversized']
deferred:
  - 'ProjectCapsule keeps a State to release its CalmHold on dispose (RawMenuAnchor reports no close when disposed open); proposal: accept, or make ZsMenuController a Listenable with isOpen and onClose on dispose in zanshin_ui'
  - '_EditorGroup (general_tab.dart) keeps a State for its Custom choice and detected launchers; proposal: accept, or move both into SettingsViewModel reset on a page-key change'
  - 'SettingsProjectTab keeps a State for the Custom… trunk flag; proposal: accept, or hold it in SettingsWindowController reset on a page-key change'
  - 'Marionette check partial: capsule menu and the General tab''s Editor/Identity groups not looked at (second window cannot be scrolled; tests cover them)'
---

<intent-contract>

## Intent

**Problem:** Ralph's analyzer plugin `inject_lints` reports 152 findings in `app/lib/src/features/projects/` and `app/lib/src/features/settings/` (`avoid_widget_methods` 132, `avoid_stateful_widget` 14, `prefer_injected_widget` 6 — the six handed over by Story 12.3, item I1), and DCM reports 24 `prefer-extracting-callbacks` and one `always-remove-listener` (`settings_window.dart:297`) there. The gate stays red until the epic is done.

**Approach:** Apply Story 12.3's pattern without any change of behaviour: build helpers become private widgets, logic and UI state move into controllers or view models the tree reaches by tear-offs, a `State` stays only where Flutter needs one (reasoned ignore), and the six settings widgets that take `vm` get `@assistedInject` with every parameter `@assisted`.

## Boundaries & Constraints

**Always:** No change of behaviour: same look, same keyboard, focus and drag-and-drop behaviour, same semantics identifiers and labels, same timings, same disposal order. Tests keep asserting the same things; a test changes only where a constructor, symbol or file it names changes (e.g. `tester.state<ProjectsWindowState>(...).focusSearch` becomes `...controller.focusSearch`; a `same(state)` no-remount check keeps checking the same object). Ignores only for the epic's accepted reasons (`epic-12-context.md` § Ignores), written as `// WHY: <reason>` on the line above `// ignore: inject_lints/avoid_stateful_widget`, as Story 12.3 did. A widget only its file uses is private. Architecture limits (`app/test/architecture/layers_test.dart`) hold. After DI changes run `dart run build_runner build --delete-conflicting-outputs` in `app/` and commit the generated `*.factory.dart` / `*.inject.dart`. Every question for Ralph (an ignore whose reason the epic does not accept, a test that cannot stay as it is) goes to the spec's `deferred:` and to `deferred-work.md` under `## Surfaced in Story 12.4 (bmad-build-auto, 2026-11-21)`. Absolute paths; never a bare `cd`; never run jj outside a temp dir.

**Never:** Touch other feature folders beyond a constructor call, symbol or import a change here forces (callers: `features/home/home_page.dart`, `app/widgetbook/folders/projects.dart`, `app/widgetbook/demo_projects_fakes.dart`, tests). Fix `prefer_single_widget_per_file` / `prefer-match-file-name` (Story 12.9) or add a new finding of them. Fix catalogue findings (Story 12.8) beyond what a symbol change forces. Static widget methods, closure-typed fields or functions passed in as a dodge for `avoid_widget_methods`. Change `linter/*.yaml`. Run the full gate (`cargo make test` / `test-full` / `coverage`).

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Build helper | `Widget _header(...)`, `_sidebar`, `_sheet`, `_row(...)` in a widget or `State` | a private `StatelessWidget` in the same file taking what it read as fields (often the controller) | none |
| Pure computation | `_nameOf`, `_parentOf`, `_destination`, `_cloneCommand`, `_reason` | a top-level private function, a getter, or a method of the controller | none |
| Logic, handler, listener | `_addFolders`, `_handle`, `_readIdentity`, drop/hover handlers, `_commit`, `_save` | a method of a controller (`ChangeNotifier`); the tree takes a tear-off; `setState` becomes `notifyListeners` with a `ListenableBuilder` | keep the old guards (`mounted` → the controller's `disposed`), the old order of notify, post-frame callbacks and awaits |
| State Flutter needs | `FocusNode`, text, scroll or undo controller, `WidgetsBindingObserver`, `didChangeDependencies` on `ZsAppearance` | `State` kept with `// WHY:` + ignore; its non-lifecycle methods move into a controller it creates in `initState` and disposes in `dispose`; public test/catalogue entry points move with them, reached through a `controller` getter | none |
| State without such an object | UI flags only (`_open`, `_customTrunk`, `_custom`, `_menuOpen`) | `StatelessWidget`; the flag lives in a controller/view model its parent already owns, or the widget gets one; if no owner fits without a behaviour change, keep the `State` with an ignore and defer the question | none |
| DI widget (I1) | `SettingsConfigFilePage`, `SettingsAuthorFact`, `SettingsGeneralTab`, `SettingsImmutablePage`, `SettingsProjectTab`, `SettingsRemotesGroup` take `SettingsViewModel vm` | `@assistedInject` on the constructor, every parameter `@assisted` (callers keep passing `vm`), `part '<file>.factory.dart'` where the generator needs one | none |

</intent-contract>

## Code Map

Findings on `94a74553` (`dart analyze` in `app` alone, plugin only; DCM over the two folders). AWM = `avoid_widget_methods`, ASW = `avoid_stateful_widget`, PIW = `prefer_injected_widget`, CB = DCM `prefer-extracting-callbacks`.

- `app/lib/src/features/projects/projects_window.dart` -- AWM 42, ASW 1 (`ProjectsWindowState`: `_search`/`_cloneUrl`/`_cloneDestination` text controllers, `_searchFocus` FocusNode, `didChangeDependencies` on `ZsAppearance.inactive`, `GlobalKey<ProjectsTreeState> _tree`), CB `:311`, `:321`, `:934`, `:1130`. Public entry points used outside: `focusSearch` (`test/features/projects/projects_window_test.dart:588`, `:604`, `:622`), `search`, `addDirectory`, `openCloneForm`, `submitClone`, `previewDrop` (`app/widgetbook/demo_projects_fakes.dart:297`, `:307`, `:375`; `app/widgetbook/folders/projects.dart:99`). Private data types `_Offer`, `_Question`, `_Notice` stay.
- `app/lib/src/features/projects/projects_tree.dart` -- AWM 37, ASW 1 (`ProjectsTreeState`: drag hover/landing/ghost, rename field), CB `:860`–`:1055`, `:1558` (15). The window calls the tree through `_tree.currentState`; tests read `tester.state<ProjectsTreeState>` (`projects_window_test.dart:1263`, `:1580`, `:1587`). Faces `_RowBox`, `_GroupFace`, `_ProjectFace`, `_MoreButton`, `_NameField` are already widgets.
- `app/lib/src/features/projects/project_capsule.dart` -- AWM 4, ASW 1 (`_open`, `CalmHold _hold` from `ShellScope.maybeOf(context)`), CB `:126`. Built by `features/home/home_page.dart`; test `test/features/projects/project_capsule_test.dart`.
- `app/lib/src/features/projects/project_window_title.dart` -- AWM 1, ASW 1 (sets the window title from `WindowScope.maybeOf(context)` after build). Test `test/features/projects/project_window_title_test.dart`.
- `app/lib/src/features/settings/config_file_page.dart` -- PIW, ASW (text/undo/scroll controllers, FocusNode, `Timer`, `StreamSubscription`), AWM 15.
- `app/lib/src/features/settings/settings_window.dart` -- ASW (`ScrollController`, `WidgetsBindingObserver`, `DialogWindowController` listener), AWM 13; DCM `always-remove-listener` `:297` (`_window = window..addListener(_windowChanged)`; removal is in `_unbindWindow` `:337` — make the add/remove pair visible to DCM without changing order). `SettingsWindowContentState.viewModel` read by `test/helpers/settings_rig.dart:71`.
- `app/lib/src/features/settings/general_tab.dart` -- PIW `SettingsAuthorFact` `:35`, `SettingsGeneralTab` `:68`; AWM 6; ASW `_EditorGroup` (`_custom` flag, `_found` detected once); CB `:459`, `:482`.
- `app/lib/src/features/settings/project_tab.dart` -- PIW + ASW `SettingsProjectTab` (`_customTrunk`), AWM 3, CB `:258`, `:292`.
- `app/lib/src/features/settings/remotes_group.dart` -- PIW + ASW `SettingsRemotesGroup` (`FocusNode`s), ASW `_FormRow` (3 text controllers, FocusNode, `_refusal`, `_running`), AWM 9.
- `app/lib/src/features/settings/settings_widgets.dart` -- ASW `SettingsTextField` (`SettingsTextFieldState` public: text controller, FocusNode), AWM 2.
- `app/lib/src/features/settings/immutable_page.dart` -- PIW `SettingsImmutablePage` only.
- `app/lib/src/features/settings/settings_view_model.dart` -- `@inject` class since 12.3 (why the six widgets count as graph widgets); read only.
- Patterns to copy: Story 12.3's controllers (`app/lib/src/features/shell/shell_toast.dart`, `bookmarks/bookmark_list_view.dart`), `@assistedInject` with all-`@assisted` (`app/lib/src/app/menu/app_menu.dart:738`, `part 'app_menu.factory.dart'`), `SettingsWindow` (`settings_window.dart:52`).

## Tasks & Acceptance

**Execution:**
- Before editing -- record `dart analyze` of `app` and the `cargo make test-app` count (12.3 ended at 2,680) -- baseline for "no new finding" and "same count".
- `app/lib/src/features/projects/{projects_window,projects_tree}.dart` -- apply the matrix; each `State` keeps only lifecycle methods and `build`; a public `ProjectsWindowController` / `ProjectsTreeController` (names free) holds the logic and the old public entry points; the window reaches the tree's controller instead of `GlobalKey<ProjectsTreeState>` calls -- 79 AWM, 2 ASW, 19 CB.
- `app/lib/src/features/projects/{project_capsule,project_window_title}.dart` -- apply the matrix -- 5 AWM, 2 ASW, 1 CB.
- `app/lib/src/features/settings/{settings_window,general_tab,project_tab,remotes_group}.dart` -- apply the matrix; `@assistedInject` on the four PIW widgets; fix `always-remove-listener` -- 31 AWM, 5 ASW, 4 PIW, 4 CB.
- `app/lib/src/features/settings/{config_file_page,settings_widgets,immutable_page}.dart` -- apply the matrix; `@assistedInject` on the two PIW widgets -- 17 AWM, 2 ASW, 2 PIW.
- Callers and tests named in the Code Map -- follow renamed symbols only; same assertions.
- `app/` -- `dart run build_runner build --delete-conflicting-outputs`; commit generated files.
- `deferred-work.md` + `deferred:` -- every question for Ralph -- the run's mirroring rule.

**Acceptance Criteria:**
- Given `app` analyzed alone, when `dart analyze` runs, then no `avoid_stateful_widget`, `avoid_widget_methods` or `prefer_injected_widget` remains in `features/projects/` and `features/settings/` except reasoned `avoid_stateful_widget` ignores, `prefer_single_widget_per_file` stays at 5 there, and no other diagnostic is new anywhere.
- Given the two folders, when `dcm analyze` runs, then it reports no `prefer-extracting-callbacks` or `always-remove-listener` there and `prefer-match-file-name` stays at 13.
- Given `cargo make test-app`, when run, then it is green with the same test count as before (plus any test the review adds).
- Given every new ignore, when read, then a `// WHY:` line names one of the epic's accepted reasons, or the case is listed in `deferred:` for Ralph.
- Given the catalogue, when Marionette opens the Projects window (tree, drag and drop, filter) and every Settings tab including the Config file page (`zanshinCatalogue.open`), then they look and behave as before; if the catalogue cannot be run unattended, the spec records that.

## Spec Change Log

## Review Triage Log

### 2026-11-21 — Review pass
- verdicts: 25 findings — high 0, medium 0, low 18, false 7, maybe-false 0
- findings:
  - `[false]` `[reject]` (intent) I1 changes only annotations, no caller uses the factories — the intent's I1 follow-up asks exactly for `@assistedInject` with `vm` `@assisted`; 12.3 did the same for `AppMenuBar`.
  - `[low]` `[reject]` (intent) `always-remove-listener` cleared by moving the pair into `SettingsWindowController` — the listener is still removed (`dispose` → `_unbindWindow`), order unchanged; no leak, and moving logic out of the `State` is the epic's pattern.
  - `[low]` `[reject]` (intent) three `State`s keep ignores with reasons the epic does not list — already in `deferred:` and deferred-work.md as questions for Ralph, as the spec's matrix requires.
  - `[low]` `[patch]` (intent) no new tests for the new controllers — grouped with the two verification-gap rows below; two capsule tests added.
  - `[false]` `[reject]` (intent) public API narrowing (`SettingsTextFieldState` private, entry points on controllers) — nothing outside the file used `SettingsTextFieldState`; the spec's matrix moves the entry points to the controller.
  - `[false]` `[reject]` (intent) no Auto Run Result or check outcomes in the spec — written at finalize.
  - `[low]` `[patch]` (verification-gap) the capsule's calm-hold release when it leaves the tree with its menu open is untested — test added to `project_capsule_test.dart`.
  - `[low]` `[patch]` (verification-gap) the capsule menu follows a new widget only via `didUpdateWidget`, untested — test added (re-pump with another project and Recent order, then the menu); fails with the swap removed.
  - `[false]` `[reject]` (blind) the window still holds `GlobalKey<ProjectsTreeState>` — it only locates the State; every call goes to the tree's controller (`controller.focusTabStop()`), no State method is called.
  - `[low]` `[reject]` (blind) `always-remove-listener` moved, not fixed — same as the intent row.
  - `[false]` `[reject]` (blind) `_disposed` set last in four controllers lets a re-entrant callback notify — it mirrors the old `mounted`, which stays true until `State.dispose` returns; nothing in those disposes notifies the controller.
  - `[low]` `[reject]` (blind) `_RemotesController.close(refocus:)` has no disposed guard — the old `_close` had none either, and the group leaving in that very frame is unlikely.
  - `[low]` `[patch]` (blind) `SettingsWindowController`'s public constructor does all the work — made private (`SettingsWindowController._`), like the projects controllers.
  - `[low]` `[patch]` (blind) `ProjectWindowTitle`'s comment says it builds only on mount, title or window change — comment corrected (every build checks, as the old `didUpdateWidget` did on every parent rebuild).
  - `[low]` `[reject]` (blind) `_diffOptionLabel` keys labels on the config key — the old label function field would be a closure-typed field, which the spec forbids; only two rows exist.
  - `[low]` `[patch]` (blind) the capsule's dispose case has no test — same as the first verification-gap row.
  - `[low]` `[reject]` (blind) `SettingsProjectTab` uses a `ValueNotifier` beside its `State` — a `setState` closure would be a widget-method/callback finding again; the notifier is the controller pattern.
  - `[low]` `[reject]` (blind) the new `*Factory` classes are unused — noted in deferred-work.md, as 12.3 did for `AppMenuBar`.
  - `[low]` `[reject]` (blind) `SettingsRig.content` now returns a controller — the name is kept so the settings tests' call sites stay unchanged (tests change only where a named symbol changes).
  - `[low]` `[patch]` (blind) two private `_RemoteRow` classes — the Project tab's renamed `_RemoteDefaultRow`.
  - `[low]` `[patch]` (blind) `_Editor`'s doc comment names only the gutter — now "The editor with its gutter of line numbers, both scrolling."
  - `[false]` `[reject]` (blind) the spec records no baseline or results — recorded under Auto Run Result.
  - `[low]` `[reject]` (blind) the Marionette check skipped the capsule menu and the Editor/Identity groups — already in `deferred:` and deferred-work.md; both are covered by widget tests, the capsule now also by the two new tests.
  - `[false]` `[reject]` (edge) `GlobalKey<ProjectsTreeState>` still used — same as the blind row.
  - `[low]` `[reject]` (edge) `always-remove-listener` avoided by moving — same as the intent row.

## Design Notes

Same shape as 12.3: a `State` Flutter needs keeps `initState` / `didChangeDependencies` / `didUpdateWidget` / `dispose` / `build`; the controller it creates holds everything else, gets `BuildContext` access through the `State` it lives and dies with, and is the `listenable` of the `State`'s `ListenableBuilder`. A drag/hover detail that `setState` updated in place becomes a controller field plus `notifyListeners`, rebuilt by the same subtree, so frame timing stays the same.

Parallel work: four disjoint file groups (projects window + tree; capsule + title; settings window/general/project/remotes; config file page/widgets/immutable page), each editing with Edit only and checking its files with `dart analyze` of `app` (filtered) and DCM; the lead runs build_runner and the tests once, after all groups.

## Verification

**Commands** (`R=/Users/ralph.bergmann/development/projects/privat/Zanshin`; absolute paths, no `cd`):
- `dart analyze` with working directory `$R/app` -- expected: none of the owned findings in the two folders; nothing new elsewhere.
- `dcm analyze -c --root-folder=$R $R/app/lib/src/features/projects $R/app/lib/src/features/settings` -- expected: only `prefer-match-file-name` (13).
- `cargo make test-app` -- expected: green, count equal to the baseline.
- `dart format --output=none --set-exit-if-changed $R/app` -- expected: exit 0.

**Manual checks:**
- Marionette in the running catalogue (`launch_app` with target `widgetbook/main.dart`, then `zanshinCatalogue.open`): the Projects window and every Settings tab.

## Auto Run Result

Status: done. Blocking condition: none.

**Summary.** Every finding Story 12.4 owns is gone. In `features/projects/` and `features/settings/`, build helpers became private widgets and logic moved into controllers the widgets or their remaining `State`s own; the tree takes tear-offs of controller methods. Public entry points moved to `ProjectsWindowController` (`focusSearch`, `search`, `addDirectory`, `openCloneForm`, `submitClone`, `previewDrop`, `renameGroup`), `ProjectsTreeController` (`focusTabStop`, `dropHover`) and `SettingsWindowController`, each reached through its `State`'s `controller`. `ProjectWindowTitle` is stateless. A `State` stays only with a `// WHY:` + `// ignore: inject_lints/avoid_stateful_widget`: FocusNodes, text, undo and scroll controllers for most; three with reasons the epic does not list are questions for Ralph (capsule calm hold, `_EditorGroup`, `SettingsProjectTab`). The `always-remove-listener` pair now lives in `SettingsWindowController`, order unchanged.

**Open items.**
- I1 — fixed (`f40c9d3c8e44c8ba54fa2b955cf1c53c6b1cbe5e`): `SettingsConfigFilePage`, `SettingsAuthorFact`, `SettingsGeneralTab`, `SettingsImmutablePage`, `SettingsProjectTab` and `SettingsRemotesGroup` carry `@assistedInject` with every parameter `@assisted`; `prefer_injected_widget` is 0 in `app`.

**Files changed.**
- `app/lib/src/features/projects/{projects_window,projects_tree,project_capsule,project_window_title}.dart`: the refactor.
- `app/lib/src/features/settings/{settings_window,config_file_page,general_tab,project_tab,remotes_group,settings_widgets,immutable_page}.dart`: the refactor and I1.
- Generated: `config_file_page.factory.dart`, `general_tab.factory.dart`, `immutable_page.factory.dart`, `project_tab.factory.dart`, `remotes_group.factory.dart`.
- Tests and catalogue (symbol changes only): `projects_window_test.dart`, `settings_rig.dart`, `widgetbook/folders/projects.dart`; two new tests in `project_capsule_test.dart`.
- `deferred-work.md` "Surfaced in Story 12.4", `sprint-status.yaml`.

**Review.** 25 findings: 8 patched (all low: two capsule tests — calm hold released when the capsule leaves with its menu open, the menu following a new project and Recent order; `SettingsWindowController._` private constructor; `ProjectWindowTitle` comment; `_Editor` doc comment; `_RemoteDefaultRow` rename), 0 newly deferred, 17 rejected (7 false, 10 low; reasons in the Review Triage Log). Patched counts by verdict: high 0, medium 0, low 8. Follow-up review recommended: false.

**Verification (targeted checks; full gate not run per the loop's gate rule).**
- `dart analyze` in `app` alone: 550 → 398 findings; the 152 that went are the owned ones (`avoid_stateful_widget` 81 → 70, `avoid_widget_methods` 429 → 294, `prefer_injected_widget` 6 → 0). In the two folders only the 5 `prefer_single_widget_per_file` remain (unchanged); totals outside them unchanged.
- `dcm analyze -c` over the two folders: 38 → 13, only `prefer-match-file-name` (13, unchanged); no `prefer-extracting-callbacks` or `always-remove-listener`. In `project_capsule_test.dart` only its two pre-existing findings (Story 12.8's).
- `dart format --output=none --set-exit-if-changed app`: exit 0.
- `cargo make test-app`: 2,680 passed before the review patches (baseline 2,680), 2,682 after (two new tests). The new menu test fails with the capsule's `didUpdateWidget` swap removed.
- `dart run build_runner build --delete-conflicting-outputs` in `app`: factories generated.
- Marionette in the running catalogue (implementation run): Projects window tree, filter, Moving case (drag ghost, landing outline, faded source row), clone form; Settings General and Project tabs, Add remote form and Cancel, Immutable commits page, Config file page (edit marks it, Back asks to discard) — as before. Not looked at: the capsule menu and the General tab's Editor and Identity groups (deferred).

**Residual risks.** `ProjectWindowTitle` passes the title from the build that scheduled the check instead of reading the newest after the frame (differs only for two titles within one frame). Choosing Custom… for Trunk while it is already shown no longer triggers an empty rebuild. Three ignore reasons wait on Ralph.
