---
title: 'Story 13.2 closing run — Flutter typedefs where the shape matches; shared typedefs in zanshin_core [lint]'
type: 'refactor'
created: '2026-11-29'
status: 'done'
baseline_revision: '3898ac3647046bd998902a9216af0943a07aebac'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-13-context.md'
  - '{project-root}/_bmad-output/project-context.md'
warnings: ['multiple-goals', 'oversized']
deferred: []
---

<intent-contract>

## Intent

**Problem:** Story 13.2 left function types that have exactly the shape of a Flutter typedef: about 40 `ValueGetter<Future<X>>` where `AsyncValueGetter<X>` exists, named typedefs that only rename a Flutter typedef (`OpenUrl`, `AppExit`, …), and inline function types in local variables and records (the lint does not report those). In `zanshin_core`, which has no Flutter, every callback got its own typedef, so several typedefs share one shape.

**Approach:** Item 1 (Ralph, 2026-11-29): in every Flutter package use the Flutter typedef wherever a function type has its exact shape, delete the renaming typedefs and switch their uses, and use an existing own typedef where one already names the same callback. Item 2: add one file of generic typedefs to `zanshin_core` with Flutter's names and shapes (only the ones it uses) and replace every same-shaped typedef and inline function type in its lib, test and benchmark code.

## Boundaries & Constraints

**Always:** No change of behaviour: an alias is the same type, so nothing a user sees and nothing a test asserts changes; test counts stay the same. Pick `ValueChanged<T>` only for "this value changed" notifications, else `ValueSetter<T>`. A deleted typedef's doc that says something its field or parameter doc does not yet say moves onto that field or parameter. `zanshin_core`'s typedef file is not exported from `lib/zanshin_core.dart`: no consumer names these types, and app files import both `package:flutter/...` and `package:zanshin_core/zanshin_core.dart`, so an export would clash. DI-generated files (`*.inject.dart`, `*.factory.dart`) are regenerated with `dart run build_runner build` when a binding's type changes, never edited by hand.

**Never:** Function types with more than one parameter, a non-`void` return plus a parameter, named parameters, or any other shape keep their own typedefs. Do not edit generated files by hand (`lib/src/ffi/bindings.dart`, `*.freezed.dart`, `*.inject.dart`, `*.factory.dart`). No rename of a field, parameter or callback; no `// ignore:`, no `exclude`, no new finding of any rule; no change to existing `ValueChanged`/`ValueSetter` choices outside the replaced sites.

</intent-contract>

## Code Map

Flutter shapes: `VoidCallback` = `void Function()`, `ValueGetter<T>` = `T Function()`, `ValueSetter<T>`/`ValueChanged<T>` = `void Function(T)`, `AsyncCallback` = `Future<void> Function()`, `AsyncValueGetter<T>` = `Future<T> Function()`, `AsyncValueSetter<T>` = `Future<void> Function(T)`, `IndexedWidgetBuilder` = `Widget Function(BuildContext, int)`.

**Item 1 — `ValueGetter<Future<X>>` → `AsyncValueGetter<X>` (42 sites).** `rg -n "ValueGetter<Future" app packages -g '*.dart'`: `sync_model.dart:454`, `settings_window_state.dart:31`, `installed_code_fonts.dart:26`, `app_windows.dart:112,344,351`, `immutable_reasons.dart:75`, `app_exit_handler.dart:15`, `app_menu_model.dart:190` (`Object?`), `graph_search_controller.dart:78`, `boot_module.dart:29,31,32`, `graph_move_sheet.dart:100,337,491`, `graph_card_menu.dart:67,73,871,1047,1054,1085,1112,1360,1411,1496`, `graph_view.dart:104,110`, `graph_toasts.dart:253`, `graph_source.dart:416`, `project_session.dart:58,187,516`, `project_repos.dart:160,161`; tests `scripted_graph_source.dart:73`, `fake_remote_sync.dart:154`, `settings_rig.dart:74`, `graph_move_sheet_test.dart:99`, `graph_view_model_test.dart:1032`, `graph_card_menu_test.dart:502,505`.

**Item 1 — renaming typedefs to delete (uses from `rg -nw <name> app`):**
- `app/lib/src/links.dart:9` `OpenUrl` → `AsyncValueSetter<Uri>`: `app_module.dart:76` (DI provider — binding key changes, regenerate `main.inject.dart`, `test_component.inject.dart`), `app_menu_model.dart:248`, `revset_configs_window.dart:15` (import `show`), 87, 440, 1306.
- `app_windows.dart:601` `AppExit` → `AsyncCallback` (field 96); `app_windows.dart:627` `DialogFollower` → `AsyncValueSetter<DialogWindowController>` (field 102, doc 616, `app_windows_test.dart:306`; its doc's "seam exists for tests" moves to field `followDialog`).
- `sync_model.dart:23` `ProjectRefresh` → `AsyncValueGetter<bool>` (81, `sync_model_test.dart:28`).
- `graph_drag.dart:467` `GraphDragPayloadOf` → `ValueGetter<GraphDragPayload?>` (1049).
- `graph_child_delegate.dart:9` `GraphCardBuilder` → `IndexedWidgetBuilder` (25, `graph_viewport.dart:13` export `show`, 78; the "must be stable" note moves to the field docs).
- Tests: `home_page_test.dart:75` `_BeforeHome` (95), `list_rail_item_test.dart:30` `_RigBody` (44), `undo_timeline_rail_item_test.dart:30` `_ModelBody` (50) → `AsyncValueSetter<…>`; `graph_inspector_test.dart:6954` `_OnCopy` → `ValueSetter<String>` (1071); `sync_model_test.dart:24` `_Configure` → `ValueSetter<FakeRemoteSync>` (28).

**Item 1 — inline types:** `push_sheet_model.dart:15` `SyncRun`'s `Future<T> Function() run` → `AsyncValueGetter<T>`; locals `settings_window_state.dart:63`, `project_session.dart:260` → `AsyncValueGetter<bool>?`; `zanshin_boot_sequence.dart:179`, `app_windows.dart:407` → `AsyncCallback?`; `graph_minimap.dart:677,893` record field → `ValueGetter<MinimapRasterInput>`; `graph_search_field_test.dart:123,128,129,142` → `ValueGetter<bool>?`; `floating_shell_view_model_test.dart:85,107` → `ValueGetter<int>`; `home_page_test.dart:697` record → `ValueSetter<FakeProjectRepos>`.
**Item 1 — existing own typedef of the same meaning:** `graph_canvas.dart:278,1134` → `GraphShowChange?` (already imported, used at 158); `inspector_diff_hunk.dart:405` → `DiffLineMenuRequest?`, 605/681 → `DiffGapExpandCallback?`; `inspector_diff_view.dart:1634` → `HunkPartPicked?`, 1661 → `HunkLinesRead?`, 1662 → `DiffLineMenu?`; `graph_search_field.dart:426` → `ZsRowEnabled?` (passed to `ZsFieldListController.attach(enabled:)`; add `ZsRowEnabled` to the `zs_field_list_row.dart` `show` in `packages/zanshin_ui/lib/zanshin_ui.dart`); `worker_project_repos_test.dart:484,511,521,574,582,590` → the file's `_Git`.

**Item 2 — `zanshin_core`:** new `packages/zanshin_core/lib/src/void_callback.dart` (named after its first typedef for `prefer_match_file_name`) with `VoidCallback`, `ValueGetter<T>`, `ValueSetter<T>`, `AsyncCallback`, `AsyncValueGetter<T>`. Sites: `worker/isolate.dart` `_HandleIdRead` (86, use 3682) → `ValueGetter<int?>`, `_NetworkStart<T>` (89, 3683) → `AsyncValueGetter<T>`, `_CommandDispatch` (5755, 5793) → `ValueSetter<WorkerCommand>`, `_Shutdown` (5761, 5801, 5890) and `_AnswerStep` (5773, 5840) → `VoidCallback`, local 5858 → `VoidCallback?`, `_IdAllocator` (5998, 6011) → `ValueGetter<int>`; `worker/network_operation.dart:6` `NetworkCancel` (33) → `AsyncCallback`; `graph_layout/layout_engine.dart:70` `LayoutPhaseEnd` (91) → `VoidCallback`; `ffi/events.dart:106` `ZanshinEventSink` (121, 154) → `ValueSetter<ZanshinRawEvent>`; `ffi/diagnostics.dart:37` `GetDiagnostics` → `typedef GetDiagnostics = ValueGetter<Diagnostics>;` (see Design Notes); tests `ffi/config_test.dart:20` `_AdapterCall` (141) → `VoidCallback`, `ffi/warning_test.dart:468` → `ValueGetter<Object?>`, `worker/op_verbs_test.dart:241` → `AsyncValueGetter<Object?>`, `worker/git_test.dart:344` → `AsyncValueGetter<Object>`; benchmarks `graph_layout_cli.dart:52`, `router_cli.dart:53` → `ValueSetter<…>`, `graph_layout_occupancy.dart:100`, `graph_content_page.dart:134`, `graph_wire.dart:62,65,81` → the matching typedefs. Kept (other shapes): `WorkerCommandBuild`, `_CommandError`, `_NetworkCall`, `_NetworkReply`, `_NetworkFailure`, `_NodeAt`, `RequestBytesCall`, `HandleRequestBytesCall`, `NativeTokenCallback`, `_Check`, `warning_test.dart:469`, `git_test.dart:363`, `login_shell_test.dart:147`, `bookmark_ops_test.dart:370`, `tags_test.dart:83`, `git_test.dart:314`, `op_log_test.dart:328`.

## Tasks & Acceptance

**Execution:**
- `packages/zanshin_core/lib/src/void_callback.dart` -- add the five typedefs with `///` docs -- item 2.
- `packages/zanshin_core/{lib,test,benchmark}` -- replace the item-2 sites; move deleted typedef docs onto fields/parameters where they add something -- item 2.
- `packages/zanshin_ui/lib/zanshin_ui.dart` -- export `ZsRowEnabled` -- the app names it.
- `app/lib`, `app/test` -- the item-1 sites above; add `import 'package:flutter/foundation.dart';` only where the analyzer reports a name undefined -- item 1.
- `app/` -- `dart run build_runner build --delete-conflicting-outputs`; commit the regenerated `*.inject.dart` -- the `OpenUrl` binding key changed.
- `dart format` the touched packages.

**Acceptance Criteria:**
- Given the Flutter packages after the change, when `rg -n "ValueGetter<Future|Function\(\)" app/lib app/test app/widgetbook packages/zanshin_ui packages/zanshin_settings packages/zanshin_shell*` runs (excluding generated files), then it finds none, and none of the deleted typedef names remain.
- Given `zanshin_core` after the change, when its function types are listed, then none has one of the five shapes outside `void_callback.dart` and the generated `bindings.dart`, and `lib/zanshin_core.dart` does not export `void_callback.dart`.
- Given each touched package, when its analyze step and tests run, then the finding count is unchanged from before the change and the tests pass with the same count.

## Spec Change Log

## Review Triage Log

### 2026-11-29 — Review pass
- verdicts: 20 findings — high 0, medium 0, low 14, false 6, maybe-false 0 (the verification-gap and edge-case layers reported none)
- findings:
  - `[low]` `[reject]` (intent) `GetDiagnostics` kept as a name, a deviation from "replace every typedef" — its inline shape is replaced by the shared `ValueGetter<Diagnostics>`; the name stays because it is the inject.dart binding key the app names (inject_generator keys a function type by its alias), and the app cannot name zanshin_core's unexported `ValueGetter`; recorded in Design Notes.
  - `[low]` `[reject]` (intent) `OpenUrl`'s deletion makes the DI key the generic `AsyncValueSetter<Uri>`, unlike `GetDiagnostics` — the intent names `OpenUrl` for deletion explicitly; app-only, so provider and consumers use the same Flutter alias; no second `Future<void> Function(Uri)` provider exists.
  - `[false]` `[reject]` (intent) Design Note says `LayoutPhaseEnd` typed public constructor parameters — the fix would edit this build's spec; no code harm.
  - `[low]` `[reject]` (intent) `ZsRowEnabled` export widens `zanshin_ui`'s API — required by the intent's "use an own typedef of the same shape and meaning", which needs the name visible to the app.
  - `[low]` `[patch]` (intent) `OpenUrl`'s "recording stand-in in tests" doc dropped — moved onto `AppModule.openUrl()`'s doc.
  - `[false]` `[reject]` (intent) `LayoutPhaseEnd`'s "so a caller can time each phase" dropped — `computeGraphGrid`'s doc already says `[onPhaseEnd]` runs after each timed phase.
  - `[false]` `[reject]` (intent) `graph_actions_test.dart:1312` `GraphAction Function(String, String)` could be `GraphTextAction` — different meaning (two change ids versus typed text and an id) and a two-parameter shape the intent leaves alone.
  - `[false]` `[reject]` (intent) no `## Auto Run Result` yet — written at finalize.
  - `[low]` `[reject]` (blind) DI key for the browser opener is the bare Flutter type — same root cause as the intent's `OpenUrl` finding; rejected for the same reason.
  - `[low]` `[patch]` (blind) `GetDiagnostics` definition does not say why its name must stay — one why-paragraph added to its doc.
  - `[low]` `[reject]` (blind) public zanshin_core API resolves to unexported aliases named like Flutter's (hover, dartdoc) — the intent allows keeping them unexported; consumers pass closures and never name them; dartdoc is not published.
  - `[low]` `[patch]` (blind) `void_callback.dart` named after one of five typedefs without saying why — header comment now names `prefer_match_file_name`.
  - `[low]` `[patch]` (blind) `followDialog` doc lost "when it sits on another display" — merged doc restores the condition.
  - `[low]` `[patch]` (blind) `followDialog` doc said the test seam twice — merged into one sentence (same patch as above).
  - `[low]` `[patch]` (blind) `_CommandDispatch`/`_Shutdown` docs dropped, leaving `_NetworkScheduler._dispatch` and `_whenIdle` undocumented — the docs moved onto both fields; `OpenUrl` part covered by the intent patch above.
  - `[low]` `[patch]` (blind) `payloadOf`'s "null starts none" ambiguous on a field nullable at two levels — now "a null payload starts none".
  - `[false]` `[reject]` (blind) nothing guards against a regression — the intent asks for the conversion, not a guard; the lint covers typedef/field/parameter sites, and a guard test would be new scope.
  - `[false]` `[reject]` (blind) `_RigBody` deleted but `_ShellBody` kept; "setter" reads oddly for a body — the intent names `_RigBody` and `_BeforeHome` for deletion and keeps two-parameter shapes like `_ShellBody` and non-Flutter shapes like `_HomeWrap`.
  - `[low]` `[reject]` (blind) `SyncModel._refresh` doc splits an undocumented private field group — the intent moves a deleted typedef's doc onto its field; the blank lines are cosmetic, no named harm.
  - `[low]` `[reject]` (blind) `ZsRowEnabled` export for one local — same root cause as the intent's export finding; rejected for the same reason.

## Design Notes

**`GetDiagnostics` stays as a name.** It is a DI binding key: `ZanshinDiagnosticsModule` provides it and the app's `projects_module.dart`, `projects_environment.dart` and `test_component.dart` name it. inject_generator keys a typedef'd function type by its alias (name and library), so replacing it with `zanshin_core`'s `ValueGetter<Diagnostics>` would split the key: the app cannot name `zanshin_core`'s unexported `ValueGetter`, and Flutter's `ValueGetter<Diagnostics>` is another alias. So its definition uses the shared typedef and the name stays: `typedef GetDiagnostics = ValueGetter<Diagnostics>;`. The regenerated inject files must show no change for it. `OpenUrl` lives entirely in the app, so its key moves to Flutter's `AsyncValueSetter<Uri>` on both sides.

**Not exported.** `NetworkCancel` and `LayoutPhaseEnd` typed public constructor parameters; their replacements come from an unexported file, which Dart allows. Consumers pass closures and never name the type.

## Verification

**Commands:**
- `cargo make --allow-private test-<pkg>-analyze` for `dart`, `core`, `ui` -- expected: finding counts equal to before (Story 13.3's state), no new rule.
- `cargo make --allow-private test-core`; `cargo make --allow-private test-flutter`; `flutter test` in `packages/zanshin_ui` -- expected: green, same counts.
- `dart format --set-exit-if-changed app packages` -- expected: no change.

## Auto Run Result

Status: done

**Items.**
1. Fixed — `10e66421f9e3fed7fe141f5d8e8872787255a5ca`. All 42 `ValueGetter<Future<X>>` are `AsyncValueGetter<X>`; `OpenUrl`, `AppExit`, `DialogFollower`, `ProjectRefresh`, `GraphDragPayloadOf`, `GraphCardBuilder`, `_BeforeHome`, `_RigBody`, `_ModelBody`, `_OnCopy`, `_Configure` deleted, their docs moved onto the fields where they added something; inline types in `SyncRun`, locals and records use the Flutter typedef; `GraphShowChange`, `DiffLineMenuRequest`, `DiffGapExpandCallback`, `HunkPartPicked`, `HunkLinesRead`, `DiffLineMenu`, `ZsRowEnabled` (now exported by `zanshin_ui`) and the test's `_Git` replace inline types of their shape and meaning. `app/widgetbook`, `zanshin_settings` and `zanshin_shell*` had no matching site. Inject files regenerated for the `OpenUrl` key (`_AsyncValueSetterOfUri$Provider`).
2. Fixed — `3465227f9b59ee353aceedf8676dfe99098a1452`. New `packages/zanshin_core/lib/src/void_callback.dart` (`VoidCallback`, `ValueGetter<T>`, `ValueSetter<T>`, `AsyncCallback`, `AsyncValueGetter<T>`; `AsyncValueSetter` unused, so left out). `_HandleIdRead`, `_NetworkStart`, `_CommandDispatch`, `_Shutdown`, `_AnswerStep`, `_IdAllocator`, `NetworkCancel`, `LayoutPhaseEnd`, `ZanshinEventSink`, `_AdapterCall` deleted; inline types in `warning_test`, `op_verbs_test`, `git_test` and five benchmarks replaced. **Export choice:** `void_callback.dart` is not exported from `lib/zanshin_core.dart` — no consumer names these types, and app files import both `package:flutter/...` and `package:zanshin_core/zanshin_core.dart`, so an export would clash. `GetDiagnostics` stays as `typedef GetDiagnostics = ValueGetter<Diagnostics>;` because it is the DI binding key the app names (Design Notes); the regenerated inject files show no change for it.

**Files changed.** 63 Dart files under `app/` and `packages/` (type swaps, `package:flutter/foundation.dart` added in 14 files and three `show` lists extended where a name was undefined, `ShowEntry` dropped from `graph_canvas.dart`'s `show`); `app/lib/main.inject.dart`, `app/test/helpers/test_component.inject.dart`, `settings_general_tab.factory.dart` regenerated; `zanshin_ui.dart` exports `ZsRowEnabled`; this spec.

**Review.** 20 findings: 7 low patched (6 root causes, all docs: `OpenUrl` doc onto `AppModule.openUrl()`, `GetDiagnostics` why-note, `void_callback.dart` file-name note, `followDialog` merged doc, `_dispatch`/`_whenIdle` docs, `payloadOf` wording), 7 low rejected (`GetDiagnostics` kept, `OpenUrl` generic DI key ×2, `ZsRowEnabled` export ×2, unexported aliases in public API, `_refresh` doc placement), 6 false rejected (spec note wording, `LayoutPhaseEnd` doc, `GraphTextAction`, Auto Run Result timing, regression guard, `_ShellBody`/`_HomeWrap`); reasons in the triage log. Nothing deferred, so `deferred-work.md` is unchanged. Patched by verdict: high 0, medium 0, low 7. Follow-up review recommended: false.

**Verification (targeted checks per the run's gate rule; the full gate was not run).**
- Analyze before the change (baseline `3898ac36`): `cargo make --allow-private test-dart-analyze` 535 findings, `test-core-analyze` 152, `test-ui-analyze` 126 (red by decision 13.a, other rules). After implementation and again after the review patches: 535, 152, 126; per-rule counts unchanged (implementation agent's per-rule comparison).
- `dart format --set-exit-if-changed app packages`: 0 changed, after implementation and after the patches.
- `flutter test` in `packages/zanshin_ui`: +525 passed. `cargo make --allow-private test-core`: +1225 passed. `cargo make --allow-private test-flutter` (app): +2960 passed (counts equal to Story 13.2's recorded counts; no test added or removed). Not re-run after the review patches: those changed comments only.
- Acceptance search: `rg "ValueGetter<Future|Function\(\)"` over the Flutter packages (generated files excluded) finds nothing; no deleted typedef name remains in `app` or `packages`.
- `dart run build_runner build` in `app`: regenerated inject files; only the `OpenUrl` provider name and import aliases changed.
- No Rust touched: no cargo test/clippy/fmt/codegen.

**Residual risks.** The browser opener's DI key is now the generic `AsyncValueSetter<Uri>`; a second provider of that shape would collide (Ralph decided the deletion). `GetDiagnostics` relies on inject_generator keying by the outermost alias, verified by the unchanged generated code.
