---
title: 'Story 13.2 — Typedefs for callbacks [lint]'
type: 'refactor'
created: '2026-11-29'
status: 'done'
baseline_revision: '80f614338e7740083638d286cd410665b4aacf29'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-13-context.md'
  - '{project-root}/_bmad-output/project-context.md'
warnings: ['oversized']
deferred: []
---

<intent-contract>

## Intent

**Problem:** `dart analyze` (repo root, 2026-11-29, after 13.1) reports 300 `prefer_typedefs_for_callbacks` findings in the seven Dart packages: 134 whose message names a Flutter typedef, 166 that need a typedef of their own. Since decision 13.a the `*-analyze` gate steps fail on every finding.

**Approach:** Replace each reported inline function type with the Flutter typedef its message names, or with a named typedef: one per callback meaning, shared across files where the same callback appears in several, declared next to the type that uses it. `zanshin_core` declares its own typedefs.

## Boundaries & Constraints

**Always:** No change of behaviour: the alias is the same type, so nothing a user sees and nothing a test asserts changes, and each package's test count stays the same. Every new typedef has a `///` doc comment that says what the callback does (public and private, as the existing typedefs do). A new public typedef that a package's consumer needs is added to that package's barrel `show` list. Reuse a typedef the codebase or Flutter already has before adding one (`WidgetTesterCallback`, `ValueWidgetBuilder<T>`, the existing typedefs in `rg "^typedef " app packages`). A new typedef keeps the parameter names the inline type had.

**Never:** Rename a callback, field or parameter (non-goal). Touch the findings of 13.3–13.11, but add no new finding of any rule. No `// ignore:` and no `exclude` entries for this rule, no rule-option changes. A public `zanshin_core` typedef whose name clashes with a Flutter typedef (`VoidCallback`, `ValueGetter`, …): app files import both. No changes outside `app/` and `packages/` besides the spec, the epic context, sprint-status and deferred-work.

</intent-contract>

## Code Map

The full finding list is `dart analyze 2>&1 | grep prefer_typedefs_for_callbacks` from the repo root (300 lines: `app/lib` 151, `app/test` 81, `app/widgetbook` 18, `zanshin_core` 28, `zanshin_ui` 17, `zanshin_shell` 3, `zanshin_settings` 2).

**Flutter typedefs (134 findings).** Replace with the typedef the message names (`VoidCallback`, `AsyncCallback`, `ValueChanged<T>`, `ValueGetter<T>`, keeping a trailing `?`). `package:flutter/widgets.dart` and `material.dart` already make them visible; add `import 'package:flutter/foundation.dart';` (or extend its `show`) only where the analyzer reports the name undefined.

**Shared typedefs (one per callback meaning, used by several files):**
- `packages/zanshin_settings/lib/src/settings_store.dart:116` -- `typedef SettingsChange<T> = T Function(T current);` exported by the barrel (it exports the file whole). Replaces every `X Function(X …)` edit of a settings value: `settings_store.dart:116`, `project_states.dart:178`, app `settings_view_model.dart:440`, `graph_preferences.dart:109`, `graph_search_store.dart:72`, `project_registry.dart:361,370`, `file_mask_matcher.dart:121` (`List<FileMask>`), `revset_configs_draft.dart:141`.
- `app/lib/src/features/graph/graph_source.dart` (next to `GraphRequest`, line 41) -- `GraphLayoutReply = GraphLayout Function(GraphRequest request)`: test helpers `scripted_graph_source.dart:25,46`, `fake_bookmark_list.dart:128`, tests `list_model_test.dart:484`, `graph_view_controls_test.dart:775,877`, `graph_search_field_test.dart:1224`, widgetbook `fake_graph_source.dart:57`, `folders/graph.dart:943,965,982`.
- `app/lib/src/features/graph/graph_content.dart:23` -- `GraphContentFetch` for the async content fetch; also `graph_source.dart:414`.
- `app/lib/src/features/graph/inspector_diff_view.dart` -- `HunkLinesRead` (`Future<List<HunkLine>> Function(int start, int end)`: lines 126, 1354, 1433, 1504, 1551, test `inspector_diff_view_test.dart:853`); `DiffLineMenu` (`List<ZsMenuEntry> Function(BuildContext context, int line)`: 97, 1358, 1598, test 2049); `HunkLineSide` (`int? Function(HunkLine line)`: 622, widgetbook `folders/graph.dart:1293,1297`).
- `app/lib/src/features/graph/inspector_diff_hunk.dart` -- `HunkPartPicked = bool Function(HunkKey part)`: 160, 231, `inspector_diff_view.dart:133,1356`, test `inspector_diff_view_test.dart:264`.
- `app/lib/src/features/graph/graph_gap_callout.dart:41` -- `GraphShowChange = Future<ShowEntry> Function(String commitId)`: also `graph_canvas.dart:158`, `graph_gaps_test.dart:364,381`.
- `app/lib/src/features/graph/graph_card_menu.dart` -- `GraphActionFor = GraphAction Function(String id)`: 238, `app/menu/app_menu_model.dart:284` (the menu already imports graph files).
- `app/lib/src/l10n/strings.dart` -- `LocalizedText = String Function(AppLocalizations strings)`: `graph_toasts.dart:255`, `sync_model.dart:540`.
- `packages/zanshin_ui/lib/src/controls/zs_menu_anchor.dart:176` -- `ZsMenuRowWrap = Widget Function(Widget row)`, added to the barrel's `show`; also app `graph_card_menu.dart:422`.
- `app/test/helpers/fake_remote_sync.dart:43` -- `PushAnswer = GitPushResult Function(PushRequest request)`: also `push_sheet_model_test.dart:273`, `push_sheet_test.dart:456`.
- `flutter_test`'s `WidgetTesterCallback` -- `graph_search_field_test.dart:1307`, `graph_toasts_test.dart:59`, `graph_view_controls_test.dart:890`, `sync_model_test.dart:1012`.
- `ValueWidgetBuilder<T>` (widgets) -- `zanshin_ui/lib/src/controls/zs_lerp_builder.dart:36`.
- `packages/zanshin_core/lib/src/ffi/request_bytes.dart` -- `RequestBytesCall<T> = T Function(ffi.Pointer<ffi.Uint8> bytes, int length)` (46, `ffi/mutate.dart:390`, and `RequestBytesCall<ffi.Pointer<ZanshinBuf>>` at 112) and a handle variant for `ffi.Pointer<ZanshinBuf> Function(int, ffi.Pointer<ffi.Uint8>, int)` (`ffi/bookmark_ops.dart:189`, `ffi/tags.dart:215`).
- `packages/zanshin_core/lib/src/ffi/ffi_buffer.dart:55` -- one typedef for the native `ffi.Void Function(ffi.Pointer<ZanshinBuf>)`: also `ffi/events.dart:102,121`; `test/ffi/events_test.dart:125` reuses it if the test can import the file, else a private test typedef.
- `packages/zanshin_core/lib/src/ffi/events.dart:117,150` -- `ZanshinEventSink = void Function(ZanshinRawEvent event)`; add it to the `zanshin_core.dart` export of `events.dart`'s worker barrel only if a consumer names it.

**Single-site findings.** Everything else (about 90 sites): a typedef in the same file, private (`_Name`) when only that file uses it, public when the callback is part of a public field or parameter that other files pass. Examples: `zs_control_core.dart:70` builder → `ZsControlStatusBuilder`; `folder_drop_target.dart:27,101` → `FolderDragUpdate`; `settings_text_field.dart:34,37,46,149,150` → validate/commit/register typedefs; `zanshin_core/lib/src/worker/isolate.dart` (3674, 3675, 529, 5764, 5765, 5772, 5790–5792, 5811, 5861, 5979) → private typedefs in that file.

## Tasks & Acceptance

**Execution:**
- `app/`, `packages/` -- replace the 134 Flutter-typedef findings, then add an import only where the analyzer asks for one -- mechanical part.
- `packages/zanshin_settings/lib/src/`, `packages/zanshin_ui/lib/src/controls/`, `packages/zanshin_core/lib/src/ffi/` -- declare the shared package typedefs above; export what app uses -- packages first, so app and tests can use them.
- `app/lib/`, `app/test/`, `app/widgetbook/` -- declare the shared app typedefs above and use them at every listed site; then the single-site findings -- the rest.
- `packages/zanshin_core/`, `packages/zanshin_shell/lib/src/folder_drop_target.dart`, remaining `zanshin_ui` sites -- single-site findings.
- `dart format app packages` -- format.

**Acceptance Criteria:**
- Given the seven packages after the change, when `dart analyze` runs from the repo root, then it lists no `prefer_typedefs_for_callbacks` and the total drops by exactly 300 (1,591 → 1,291), so no other finding was added.
- Given each of the seven packages, when its tests run, then they pass with the same test count as before the change.
- Given the changed files, when `dart format --set-exit-if-changed app packages` runs, then nothing changes.

## Spec Change Log

## Review Triage Log

### 2026-11-29 — Review pass
- verdicts: 20 findings — high 0, medium 0, low 15, false 5, maybe-false 0 (the verification-gap layer reported none)
- findings:
  - `[low]` `[patch]` (blind) new public `GraphCardRect` duplicates the private `_CardRect` in `graph_card_menu.dart` for the same callback — `_CardRect` deleted, `_RefMenuHost.cardRect` typed `GraphCardRect`.
  - `[false]` `[reject]` (blind) `ValueGetter<Future<T>>` should be `AsyncValueGetter<T>` — the lint message names `ValueGetter<Future<T>>` and the intent says to use the typedef the message names.
  - `[low]` `[patch]` (blind) `SettingsChange<T>` doc says "the store writes the result", wrong for `RevsetConfigsDraft.edit` and the nested edits — doc reworded to "Returns the settings value [current] with one change applied."
  - `[low]` `[reject]` (blind) `GraphActionFor` lives in `graph_card_menu.dart`, so `app_menu_model.dart` imports it from there — it sits next to its main user (`graph_card_menu.dart`'s `verb`); the menu already imports graph files and the layer test passes; no named harm, moving it is a style call.
  - `[low]` `[reject]` (blind) new public `zanshin_ui` builder typedefs are not in the barrel's `show` list — consumers pass closures and never name them; exporting adds public surface nobody needs (spec rule: export what a consumer names).
  - `[low]` `[reject]` (blind) `NetworkCancel` and `LayoutPhaseEnd` type exported API but are not exported — same reasoning: the app constructs `NetworkOperation` with closures, which works; exporting adds unneeded surface.
  - `[false]` `[reject]` (blind) `WorkerCommandBuild`, `_HandleIdRead`, `_NetworkStart<T>` sit far from their uses in `isolate.dart` — they sit directly above `ZanshinWorker`, the class whose methods use them, as the spec asks.
  - `[false]` `[reject]` (blind) `unregister` typed `ValueChanged<Object>` misreads a remove call — the lint message names `ValueChanged<Object>`; the intent says to use it.
  - `[low]` `[reject]` (blind) builder and handler name suffixes follow no single convention — cosmetic, no named harm; renaming many public typedefs is more than a direct correction.
  - `[low]` `[reject]` (blind) some names read as values (`GraphShortId`, `MoreLabel`, `LocalizedText`, `FolderDragUpdate`) — same: naming style, no reader would misuse a typedef in a signature; not worth a rename sweep.
  - `[low]` `[patch]` (blind) `_YTest`, `_StatPart`, `_SyncOf` docs do not say what the callback does — reworded (monotone predicate `_first` searches for; picks the added or removed count; builds the sync model over [graph]).
  - `[low]` `[patch]` (blind) sprint-status still lists 13-2 as `backlog` — set to `done` in the finalize commit.
  - `[false]` `[reject]` (blind) two `foundation.dart` import styles — the one `show ValueGetter` import exists because a bare import made `dart:typed_data` an unnecessary import (an analyzer finding); the rest add the import only where the name was undefined.
  - `[false]` `[reject]` (blind) `FolderExists` and `MoreLabel` are public though single-file — `FolderExists` types the public constructor parameter `folderExists` (`this._folderExists`), `MoreLabel` the public `nameList` function; private typedefs there would raise `library_private_types_in_public_api`.
  - `[low]` `[patch]` (edge) `GraphCardRect` / `_CardRect` duplicate — same root cause as the first blind finding; fixed by that patch.
  - `[low]` `[patch]` (edge) `SettingsChange` doc wrong at `revset_configs_draft.dart:141` — same root cause as the blind doc finding; fixed by that patch.
  - `[low]` `[reject]` (intent) by-shape reading (one typedef per shape) versus the implemented by-meaning reading — the spec's Design Notes record the choice; the story's "named for what the callback does" supports it; no user or developer harm named.
  - `[low]` `[patch]` (intent) verification outcomes not recorded in the spec — recorded under `## Auto Run Result` › Verification.
  - `[low]` `[reject]` (intent) public typedefs not exported from barrels — same as the blind export findings; rejected for the same reason.
  - `[low]` `[patch]` (intent) sprint-status not updated in the diff — same root cause as the blind sprint-status finding; fixed in the finalize commit.

## Design Notes

"A function type that repeats across files gets one typedef" is read per callback meaning: the same callback passed through several files (`readLines`, `partPicked`, `respond`) gets one shared typedef; the same shape with an unrelated meaning (a test's `Widget Function(Widget home)` wrapper versus a menu row wrapper, `zanshin_core`'s `void Function()` for a layout phase end versus a worker step) gets a name for what it does. Flutter typedefs are the exception: they apply wherever the message names them, whatever the meaning. Settings edits share one generic `SettingsChange<T>` because every such callback does the same thing — returns the changed copy of a stored settings value.

```dart
/// Returns [current] with one change applied; the store writes the result.
typedef SettingsChange<T> = T Function(T current);

Future<void> update(SettingsChange<AppSettings> change) { … }
```

## Verification

**Commands:**
- `dart analyze` (repo root) -- expected: 1,291 issues, none `prefer_typedefs_for_callbacks`.
- `flutter test` in `packages/zanshin_ui`, `zanshin_settings`, `zanshin_shell`, `zanshin_shell_macos`, `zanshin_shell_platform_interface`; `cargo make --allow-private test-core`; `cargo make --allow-private test-flutter` (app) -- expected: green, counts as in 13.1 (ui 525, settings 66, shell 28, shell_macos 19, shell_platform_interface 7, core 1225, app 2960; recheck before the change).
- `cargo make --allow-private test-<pkg>-analyze` for `dart`, `core`, `ui`, `settings`, `shell`, `shell-pi`, `shell-macos` -- expected: still red (other rules, until 13.11), 0 `prefer_typedefs_for_callbacks`.
- `dart format --set-exit-if-changed app packages` -- expected: no change.

## Auto Run Result

Status: done

**Summary.** All 300 `prefer_typedefs_for_callbacks` findings fixed. The 134 Flutter-typedef sites use the typedef the message names (`VoidCallback`, `AsyncCallback`, `ValueChanged<T>`, `ValueGetter<T>`); the 166 others use about 99 new documented typedefs, shared where one callback crosses files (`SettingsChange<T>`, `GraphLayoutReply`, `GraphContentFetch`, `HunkLinesRead`, `DiffLineMenu`, `HunkLineSide`, `HunkPartPicked`, `GraphShowChange`, `GraphActionFor`, `GraphCardRect`, `LocalizedText`, `PushAnswer`, `ZsMenuRowWrap`, `RequestBytesCall<T>`, `HandleRequestBytesCall`, `NativeTokenCallback`, `ZanshinEventSink`) and file-local otherwise; `WidgetTesterCallback` and `ValueWidgetBuilder<T>` reused. Root `dart analyze`: 1,591 → 1,291 (exactly −300); per-rule counts otherwise identical. No behaviour change, no `// ignore:` or `exclude` added, no rename.

**Files changed (137).**
- 135 Dart files under `app/` and `packages/`: inline function types replaced; `package:flutter/foundation.dart` imported in about 19 files where a Flutter typedef was not yet visible; imports the change left unused removed (`dart:ffi` in `bookmark_ops.dart` and `tags.dart`, `ShowEntry` in `graph_gaps_test.dart`).
- `packages/zanshin_ui/lib/zanshin_ui.dart` -- `ZsMenuRowWrap` added to the `zs_menu_anchor.dart` `show` list (the app names it).
- `_bmad-output/implementation-artifacts/sprint-status.yaml` -- 13-2 `done`.
- This spec.

**Review.** 20 findings: 7 patched (all low; 5 root causes: `GraphCardRect`/`_CardRect` duplicate, `SettingsChange` doc, three vague typedef docs, sprint-status, verification record), 8 low rejected (`GraphActionFor` placement, barrel exports ×3, name-suffix convention, value-like names, by-shape reading), 5 false rejected (`AsyncValueGetter`, isolate typedef placement, `unregister` type, import styles, public single-file typedefs); reasons in the triage log. Nothing deferred, so `deferred-work.md` is unchanged. Patched by verdict: high 0, medium 0, low 7. Follow-up review recommended: false.

**Verification (targeted checks per the run's gate rule; the full gate was not run).**
- `dart analyze` (repo root): 1,291 issues, 0 `prefer_typedefs_for_callbacks` (before: 1,591, 300); per-rule count diff before/after shows only the 300 removed. Re-run after the review patches: 1,291.
- `dart format --set-exit-if-changed app packages`: 0 changed, after implementation and after the patches.
- `cargo make --allow-private test-<pkg>-analyze`: `dart` 945 findings, `core` 166, `ui` 175, `settings` 5 (red, other rules, decision 13.a), `shell`, `shell-pi`, `shell-macos` 0 (green); each with 0 `prefer_typedefs_for_callbacks`. `dart` and `settings` re-run after the patches: same counts, 0 of the rule.
- `flutter test`: zanshin_ui +525, zanshin_settings +66, zanshin_shell +28, zanshin_shell_macos +19, zanshin_shell_platform_interface +7, all passed (counts equal to 13.1's). zanshin_settings re-run after the patches: +66.
- `cargo make --allow-private test-core`: +1225 passed.
- `cargo make --allow-private test-flutter` (app): +2960 passed after implementation and again after the patches.
- No I/O matrix in this spec; no Rust touched, so no cargo test/clippy/fmt/codegen run.

**Residual risks.** Some new public names were picked to avoid clashes (`DiffGapExpandCallback`, `ConfigValueRead`, `FolderExists`, `ProjectsWindowBuilder`); Ralph may want to rename them. The by-meaning reading of "one typedef per repeated type" leaves same-shape typedefs with different names (e.g. `zanshin_core`'s `void Function()` sites).
