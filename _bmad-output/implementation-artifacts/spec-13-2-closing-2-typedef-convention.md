---
title: 'Story 13.2 closing run, second pass — speaking typedefs for contracts, generic ones for one-site callbacks [lint]'
type: 'refactor'
created: '2026-11-29'
status: 'done'
baseline_revision: '170e4f362b32b19a8802f87bca2d24ba089228d0'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-13-context.md'
  - '{project-root}/_bmad-output/project-context.md'
warnings: ['multiple-goals', 'oversized']
deferred:
  - summary: >-
      Question for Ralph: which uses count as "the same callback meaning used in more than one file" for the
      typedef convention's rule (b).
    evidence: |-
      This run named a type only when another file spells it (a test helper, a fake, a catalogue factory, a test
      local), so SearchFieldFocus and DecideInspectorPinned got names because their tests spell the field's type,
      while SettingsWindowState.confirmDiscard (installed by settings_window.dart, assigned in
      settings_config_file_page_test.dart, never spelled outside its file) and the two library-private
      confirm({ValueGetter<bool> closing}) methods stay generic. project-context.md does not say whether a test or
      catalogue file counts, or whether a file that installs a callback without spelling its type does.
    location: >-
      app/lib/src/features/settings/settings_window_state.dart:31; app/lib/src/features/graph/graph_move_sheet.dart:446; app/lib/src/features/graph/graph_name_sheet.dart:217
    severity: low
    resolved: >-
      2026-11-30 — Ralph decided (commit 1aa50371): rule (b) counts the files whose signatures spell the function
      type (tests and catalogue included); installing a callback without spelling its type does not count, so the
      sites above stay generic. project-context.md says so.
---

<intent-contract>

## Intent

**Problem:** The first closing run of Story 13.2 replaced every Flutter-shaped function type with Flutter's generic typedef and deleted named typedefs that were contracts: `OpenUrl` became the generic binding key `AsyncValueSetter<Uri>`, which any second provider of that shape would collide with, and callbacks passed between files lost their names.

**Approach:** Ralph's convention (2026-11-29): a function type gets its own public typedef, written on top of the generic one and documented with `///`, when it is (a) an inject.dart binding key, (b) the same callback meaning used in more than one file, or (c) part of a package's public contract beyond a single widget parameter; a one-site callback keeps the generic typedef; a private typedef never just renames a Flutter typedef. Item 1 applies it across all Dart packages, item 2 turns on `extra_lints/avoid_private_callback_typedefs` and `inject_lints/require_typedef_for_function_binding` (plugin `^0.5.0`) and fixes their findings, item 3 writes the convention into project-context.md.

## Boundaries & Constraints

**Always:** No change of behaviour: an alias is the same type, test counts stay the same. Each new or restored typedef is public, written on the generic typedef (`typedef OpenUrl = AsyncValueSetter<Uri>;`; in `zanshin_core` on its shared set in `lib/src/void_callback.dart`) and has a `///` doc that says what the function does. A field or parameter doc that only repeated the typedef's doc may shrink. Generated files (`*.inject.dart`, `*.factory.dart`) are regenerated with `dart run build_runner build --delete-conflicting-outputs` in `app/`, never edited by hand. Imports follow the layer rules: no feature imports the frame, feature folders import each other without a cycle.

**Never:** Rename existing speaking typedefs or any field, parameter or callback. Touch typedefs or function types of other shapes. Name widget callbacks (`VoidCallback`/`ValueChanged` on a widget's constructor, its assisted factory's mirror, and the internal controllers that thread them) or coincidental same-shape helper parameters in separate files (each test's `settle`/`until(done)`, each rig's `configure`). No `// ignore:`, no `exclude`, no new finding of any rule.

</intent-contract>

## Code Map

Reading of (b) used here: the same function value or the same declared contract is named in more than one file — a value passed from one file's field or parameter into another's, or a test, fake or catalogue file that spells the production field's or parameter's type to supply or read it.

**Restore (item 1, previous definitions at `3898ac36`):**
- `app/lib/src/links.dart` -- `OpenUrl = AsyncValueSetter<Uri>` (a, b): `app_module.dart:78` provider, `app_menu_model.dart:247`, `revset_configs_window.dart:88,443,1308` (re-add `OpenUrl` to the `links.dart` `show`). Regenerate `main.inject.dart`, `test_component.inject.dart`.
- `app/lib/src/features/window/app_windows.dart` -- `DialogFollower = AsyncValueSetter<DialogWindowController>` (b): field 103, `app_windows_test.dart:307`.
- `app/lib/src/features/sync/sync_model.dart` -- `ProjectRefresh = AsyncValueGetter<bool>` (b): field 80, `sync_model_test.dart:30`.
- `app/lib/src/features/graph/graph_child_delegate.dart` -- `GraphCardBuilder = IndexedWidgetBuilder` (b): field 22, `graph_viewport.dart:87` (re-add to its `export … show`).
- `packages/zanshin_core/lib/src/worker/network_operation.dart` -- `NetworkCancel = AsyncCallback` (c: the public `NetworkOperation` constructor, built by `isolate.dart`, `app/widgetbook/folders/sync.dart`): field 31; export it next to `NetworkOperation` in `lib/zanshin_core.dart:154`.

**Leave generic (item 1):** `AppExit` (`exitProcess`, named only in `app_windows.dart`; tests pass closures), `GraphDragPayloadOf` (one file), `LayoutPhaseEnd` (`computeGraphGrid` is not exported; only a benchmark passes a closure), `ZanshinEventSink` (`ffi/events.dart`, not exported, one file), `_NetworkStart<T>`, `_HandleIdRead`, `_CommandDispatch`, `_Shutdown`, `_AnswerStep`, `_IdAllocator`, `_AdapterCall` (private, one file each); `zsFieldKeys`' `onEscape` (`zanshin_ui`, not exported, one file); `confirmDiscard` (settings page's own confirm, one file); `zanshin_settings`/`zanshin_shell*` (only widget callbacks and private helpers).

**New names for (b) (item 1):**
- `Clock = ValueGetter<DateTime>` -- new `app/lib/src/clock.dart` (src root like `links.dart`): `graph_preferences.dart:69` → `graph_view_model.dart:121,309`, `undo_timeline_model.dart:21,35`, `project_session.dart:43,54`, `graph_view_model_test.dart:28`.
- `CloseGuard = AsyncValueGetter<bool>` -- `app_windows.dart` (113, 345, 352): `windows.mayClose` feeds `project_session.dart:58,260` (`mayLeave`, via `projects_module.dart:28`) and `app_exit_handler.dart:15` (`mayQuit`).
- `CloseHandler = AsyncCallback` -- `app_windows.dart` (112, 336, 408); overrides in `push_window_test.dart:40,46` and `revset_configs_window_test.dart:52,61`.
- `GraphRefsRead = AsyncValueGetter<List<Bookmark>>` -- `graph_card_menu.dart` next to `GraphDeleteBookmark` (94): `graph_view.dart:75,81`, `graph_card_menu.dart:68,74,872,1048,1055,1086,1113,1361,1412,1497`, `graph_move_sheet.dart:101,338,492`, `graph_move_sheet_test.dart:100`, `graph_card_menu_test.dart:503,506`.
- `DetectEditors = ValueGetter<List<String>>` -- `graph/project_files.dart` next to `detectedEditors`: `settings_general_tab.dart:67,78,490`, `settings_view_model.dart:463`, `app/widgetbook/folders/windows.dart:720`, `settings_rig.dart:190`, `settings_window_test.dart:339`; regenerates `settings_general_tab.factory.dart`.
- `ReadCodeFonts = AsyncValueGetter<List<String>?>` -- `installed_code_fonts.dart:26`; `settings_rig.dart:82` (→ `InstalledCodeFonts.withReader`).
- `SettingsFlush = AsyncCallback` -- `settings_view_model.dart` (83, 422, 429); `settings_text_field.dart:16` (`SettingsFlushRegister`'s parameter; import from the view model).
- `TypingInInspector = ValueGetter<bool>` -- `shell/calm_controller.dart:31` (and its constructor); `calm_controller_test.dart:119`.
- `SearchFieldFocus = ValueGetter<bool>` -- `graph_search_controller.dart:136`; `graph_search_field_test.dart:123,128,129,142`.

**Item 2:** `analysis_options.yaml:21` `version: ^0.4.0` → `^0.5.0`, add `require_typedef_for_function_binding: true` (sorted) to `inject_lints.diagnostics` and `avoid_private_callback_typedefs: true` to `extra_lints.diagnostics`. Rules: `../lints/lib/src/rules/avoid_private_callback_typedefs.dart` (private non-generic typedef equal to a Flutter typedef; Flutter packages only), `../inject.dart_new/packages/inject_lints/lib/src/rules/require_typedef_for_function_binding.dart` (`@provides` returning a function type without an own non-generic, non-Flutter alias). Expected findings: `app_module.dart:78` only (fixed by `OpenUrl`). Fallback if 0.5.0 does not resolve: `path: /Users/ralph.bergmann/development/projects/privat/inject.dart_new/packages/inject_lints`, recorded in the Auto Run Result.

**Item 3:** `_bmad-output/project-context.md` § Code Quality & Style Rules, **Naming conventions** list (line ~511, after the Dart naming bullet).

## Tasks & Acceptance

**Execution:**
- `analysis_options.yaml` -- plugin bump and the two rules -- item 2.
- `app/lib`, `app/test`, `app/widgetbook`, `packages/zanshin_core/lib` -- the restores and new names in the Code Map, imports added where needed -- item 1.
- `app/` -- `dart run build_runner build --delete-conflicting-outputs`; commit regenerated `*.inject.dart` and `*.factory.dart` -- binding key and factory parameter types changed.
- `_bmad-output/project-context.md` -- one bullet "(Ralph, 2026-11-29)" with (a)–(c), the one-site and private rules, the two enforcing rules, and that (b) and (c) are checked in review because a lint rule sees one library at a time -- item 3.
- `dart format` the touched packages.

**Acceptance Criteria:**
- Given the change, when `cargo make --allow-private test-<pkg>-analyze` runs for `dart`, `core`, `ui`, `settings`, `shell`, `shell-pi`, `shell-macos`, then neither new rule reports anything and no rule's count is higher than before the change.
- Given the regenerated `main.inject.dart`, when the browser opener's provider is read, then it is keyed by `OpenUrl`, not `AsyncValueSetter<Uri>`.
- Given every typedef this run adds or restores, when it is read, then it is public, defined on a generic typedef, and has a `///` doc.
- Given the touched packages, when `flutter test` / `cargo make --allow-private test-core` run, then they pass with the same counts as before.

## Spec Change Log

## Review Triage Log

### 2026-11-29 — Review pass
- verdicts: 23 findings — high 0, medium 0, low 12, false 11, maybe-false 0 (verification-gap layer: none)
- findings:
  - `[low]` `[patch]` (edge) `CloneTicket._cancel` / `attach(cancel:)` in `project_repos.dart` take `NetworkOperation.cancel` from `worker_project_repos.dart` but stay `AsyncCallback` — both now typed `NetworkCancel`.
  - `[false]` `[reject]` (intent) the diff shows no analyzer run for "no count rose" — the run is recorded in Verification below: 375 / 152 / 105 / 0 / 0 / 0 / 0, per rule equal to before, no finding of either new rule.
  - `[false]` `[reject]` (intent) Auto Run Result, `deferred-work.md` and verification notes missing — written at finalize, not part of the reviewed code diff.
  - `[low]` `[patch]` (intent) `NetworkCancel` exported but the app's `CloneTicket` keeps `AsyncCallback` — same root cause and fix as the edge finding.
  - `[low]` `[patch]` (intent) `CloseGuard` reused for `mayLeave` and `mayQuit` while its doc names only the windows' close — doc reworded to cover close, quit and leaving the open project (same fix as the blind `CloseGuard` finding).
  - `[low]` `[defer]` (intent) `confirmDiscard` and `_changeTarget` stay generic, a judgment call on what (b) covers — grouped with the blind (b)-reading findings: the convention does not say whether a file that installs a callback without spelling its type, or a test file, counts; Ralph decides.
  - `[low]` `[reject]` (intent) `settings_text_field.dart` now imports the view model for `SettingsFlush` — a view imports its view model in the allowed direction; moving the typedef next to `SettingsFlushRegister` would make the view model import its view.
  - `[false]` `[reject]` (intent) `SyncModel._refresh` lost its field doc — its type `ProjectRefresh` carries exactly that doc (the pre-first-run state); nothing is lost on hover.
  - `[false]` `[reject]` (intent) `NetworkCancel` aliases the unexported `AsyncCallback` — Dart resolves it to `Future<void> Function()` for consumers; consumers name `NetworkCancel`, which is exported.
  - `[false]` `[reject]` (intent) the left-generic reasons live only in the plan — recorded in the Auto Run Result at finalize.
  - `[false]` `[reject]` (blind) `NetworkCancel` is a one-site callback nobody outside builds — `app/widgetbook/folders/sync.dart:301,331,434` constructs `NetworkOperation` through the public constructor, so (c) holds; the name is the restored one.
  - `[low]` `[defer]` (blind) `ValueGetter<bool> closing` in `graph_move_sheet.dart:446` and `graph_name_sheet.dart:217` stays generic — both are methods of library-private controllers whose values are never the same function; whether (b) covers such coincidental same-meaning parameters is the open (b) reading, deferred to Ralph.
  - `[low]` `[defer]` (blind) `confirmDiscard` stays generic while `SearchFieldFocus`/`DecideInspectorPinned` got names — this run named a type only when another file spells it; the convention leaves the reading open, deferred to Ralph.
  - `[low]` `[defer]` (blind) the convention does not say whether a test or catalogue file counts as "more than one file" — fix edits project-context.md (agent rules); deferred to Ralph.
  - `[false]` `[reject]` (blind) the convention does not say where an app typedef lives — Epic 13's decision for typedefs says "next to its user", which every placement follows.
  - `[low]` `[patch]` (blind) `CloseGuard`'s doc describes only `AppWindows.mayClose` — reworded (see intent row); `project_session.dart` already imported the window feature (`app_window_actions.dart`), so no new feature dependency.
  - `[low]` `[reject]` (blind) `SettingsFlush` splits the pair across two files — same as the intent row: the alternative reverses the view/view-model direction.
  - `[false]` `[reject]` (blind) `GraphRefsRead` deepens the card-menu/move-sheet import cycle — `graph_move_sheet.dart` imported `graph_card_menu.dart` before this change (line 13 at the baseline); no import was added.
  - `[false]` `[reject]` (blind) nothing shows the two new rules fire — the implementation's throwaway probe file triggered both rules before it was deleted; the analyze counts show neither reports on the tree.
  - `[low]` `[patch]` (blind) `TypingInInspector` is named after its producer, reads like a boolean, and repeats the field doc — renamed to `DecideInspectorPinned` with a doc of its own.
  - `[low]` `[patch]` (blind) docs repeat or disagree: `GraphCardBuilder`'s stability note on typedef and field, `DetectEditors` "PATH" versus "login shell's PATH" — field doc shrunk to "Builds a node's card.", `DetectEditors` now says the login shell's `PATH`.
  - `[false]` `[reject]` (blind) `SyncModel._refresh` lost its doc — see the intent row: `ProjectRefresh` carries it.
  - `[false]` `[reject]` (blind) the diff leaves out the spec — by design, the spec is the claims file reviewed separately.

## Design Notes

`GetDiagnostics` already follows the convention (binding key on the shared set) and stays. `NetworkCancel` gets exported because (c) is about the visible contract; app code defines no clashing name. Widget callbacks are excluded from (b) because the convention's own example (`final VoidCallback onTap;`) keeps them generic and (c) exempts a single widget parameter; naming every `onTap` threaded through two widgets would contradict that.

## Verification

**Commands:**
- `cargo make --allow-private test-<pkg>-analyze` for `dart`, `core`, `ui`, `settings`, `shell`, `shell-pi`, `shell-macos`, before and after -- expected: no new-rule finding, no count rise.
- `cargo make --allow-private test-flutter` (app), `cargo make --allow-private test-core`, `flutter test` in `packages/zanshin_ui` -- expected: green, same counts.
- `dart format --set-exit-if-changed app packages` -- expected: no change.

## Auto Run Result

Status: done

**Items.**
1. Fixed — `50db765a941445b2f309641fbc8a6d3d5557cb2b`. The convention is applied across all Dart packages; every typedef below is public, written on a generic typedef, and documented with `///`.
2. Fixed — `50db765a941445b2f309641fbc8a6d3d5557cb2b`. `inject_lints` `^0.5.0` resolved from pub.dev, so the path fallback was not needed. `require_typedef_for_function_binding` and `avoid_private_callback_typedefs` are on; the only finding they would have had (`app_module.dart`'s provider) is fixed by `OpenUrl`, and neither reports anything now. A throwaway probe file, deleted afterwards, showed both rules load and fire.
3. Fixed — `f7a5d07796fc5debebd1df6aeb56ac1004faf8e5`. One bullet "(Ralph, 2026-11-29)" under § Code Quality & Style Rules › Naming conventions in `_bmad-output/project-context.md`, naming both rules and saying (b) and (c) are checked in review because a lint rule sees one library at a time.

**Typedefs restored.**
- `OpenUrl = AsyncValueSetter<Uri>` (`links.dart`) — (a) the browser opener's binding key, and (b) three files. The regenerated inject files key it as `_OpenUrl$Provider`.
- `DialogFollower = AsyncValueSetter<DialogWindowController>` (`app_windows.dart`) — (b) `app_windows_test.dart` spells it.
- `ProjectRefresh = AsyncValueGetter<bool>` (`sync_model.dart`) — (b) `sync_model_test.dart` spells it.
- `GraphCardBuilder = IndexedWidgetBuilder` (`graph_child_delegate.dart`, re-exported by `graph_viewport.dart`) — (b) both files.
- `NetworkCancel = AsyncCallback` (`zanshin_core` `network_operation.dart`, now exported) — (c) the public `NetworkOperation` constructor, which the catalogue calls; the app's `CloneTicket` uses it too.

**Typedefs added for (b).** `Clock` (new `app/lib/src/clock.dart`; graph preferences → graph view model, undo timeline, project session, a test), `CloseGuard` and `CloseHandler` (`app_windows.dart`; the guard chain feeds `ProjectSession.mayLeave` and the quit's `mayQuit`, the handler is overridden in two tests), `GraphRefsRead` (`graph_card_menu.dart`; graph view → card menu → move sheet, two tests), `DetectEditors` (`project_files.dart`; Settings tab, its view model, the catalogue, the rig, a test), `ReadCodeFonts` (`installed_code_fonts.dart`; the settings rig), `SettingsFlush` (`settings_view_model.dart`; `SettingsFlushRegister`), `DecideInspectorPinned` (`calm_controller.dart`; its test), `SearchFieldFocus` (`graph_search_controller.dart`; its test).

**Left generic, with the reason.**
- `AppExit` (`exitProcess`) — named only in `app_windows.dart`; tests pass closures.
- `GraphDragPayloadOf` (`payloadOf`) — one file.
- `LayoutPhaseEnd` (`onPhaseEnd`) — `computeGraphGrid` is not exported; only a benchmark passes a closure.
- `ZanshinEventSink` — `ffi/events.dart` is not exported; one file.
- `_NetworkStart<T>`, `_HandleIdRead`, `_CommandDispatch`, `_Shutdown`, `_AnswerStep`, `_IdAllocator`, `_AdapterCall` — private, one file each; a private typedef must not rename the shared set.
- `zsFieldKeys`' `onEscape` — `zanshin_ui`, not exported, spelled in one file.
- `confirmDiscard`, the sheets' `closing` getters — spelled in one file each; whether (b) covers them is deferred to Ralph (below).
- Widget callbacks (`VoidCallback`, `ValueChanged`) and their assisted-factory mirrors, and same-shape helper parameters of separate test files (`settle`/`until(done)`, rig `configure`) — single widget parameters or one-site callbacks. `zanshin_settings` and `zanshin_shell*` hold only those and private helpers.
- `GetDiagnostics` already followed the convention and is unchanged.

**Files changed.** `analysis_options.yaml`; 33 Dart files under `app/lib`, `app/test`, `app/widgetbook` and `packages/zanshin_core/lib` (type swaps, typedef declarations, imports; `app/lib/src/clock.dart` new); regenerated `main.inject.dart`, `test_component.inject.dart`, `settings_general_tab.factory.dart`; `project-context.md`; this spec; `deferred-work.md`.

**Review.** 23 findings (verification-gap layer: none). Patched, all low: 4 root causes — `CloneTicket` typed `NetworkCancel`, `CloseGuard` doc covers close, quit and leaving the project, `TypingInInspector` renamed `DecideInspectorPinned` with its own doc, `DetectEditors`/`GraphCardBuilder` doc wording. Deferred, low: 1 root cause (4 findings) — the reading of (b), a question for Ralph, mirrored into `deferred-work.md`. Rejected low: `SettingsFlush` import direction (×2, the alternative makes the view model import its view). Rejected false: 11 (analyzer evidence and finalize deliverables, `_refresh` doc, `NetworkCancel` alias and constructor callers, typedef placement, import cycle, rules firing, spec outside the diff, plan-only reasons); reasons in the triage log. Patched by verdict: high 0, medium 0, low 4. Follow-up review recommended: false.

**Verification (targeted checks per the run's gate rule; the full gate was not run).**
- Analyze before (baseline `170e4f36`) and after implementation, per rule: `test-dart-analyze` 375, `test-core-analyze` 152, `test-ui-analyze` 105 (red by decision 13.a, other rules), `test-settings-analyze`, `test-shell-analyze`, `test-shell-pi-analyze`, `test-shell-macos-analyze` 0; no rule's count rose, no finding of either new rule. After the review patches: `test-dart-analyze` 375 again.
- `cargo make --allow-private test-flutter` (app): +2960 passed; `cargo make --allow-private test-core`: +1225 passed; `flutter test` in `packages/zanshin_ui`: +525 passed — counts equal to before. After the review patches (types and docs only): `flutter test` of `calm_controller_test`, `projects_window_test`, `settings_window_test`, `app_windows_test` +178 passed; the analyze step compiles every test.
- `dart format --set-exit-if-changed app packages`: 0 changed, after implementation and after the patches.
- `dart run build_runner build` in `app`: inject files show only the `OpenUrl` provider and import-alias renumbering; the factory shows the `DetectEditors` parameter type.
- No Rust touched: no cargo test, clippy, fmt or codegen.

**Residual risks.** The plugin bump makes the next gate run every step (`gate_plan` maps `analysis_options.yaml` to everything). Whether (b) should name `confirmDiscard` and the sheets' `closing` waits on Ralph's reading. During the review patches one `cargo make --allow-private test-flutter` run over `worker_project_repos_test`, `calm_controller_test` and `app_windows_test` had 2 failures that the rerun did not repeat (+74 passed); the patch only swapped types for aliases, and which tests failed was not recorded.
