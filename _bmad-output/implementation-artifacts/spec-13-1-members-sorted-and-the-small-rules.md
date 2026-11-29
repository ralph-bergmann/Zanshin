---
title: 'Story 13.1 — Members sorted; the small rules [lint]'
type: 'refactor'
created: '2026-11-29'
status: 'done'
baseline_revision: 'a956ea3b52ac39a7e4c1684cb4aa7346a4a9ae37'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-13-context.md'
  - '{project-root}/_bmad-output/project-context.md'
warnings: []
deferred: []
---

<intent-contract>

## Intent

**Problem:** `dart analyze` (repo root, 2026-11-29) reports 292 `member_ordering` findings in the seven Dart packages and ten findings of five small rules. Since decision 13.a the `*-analyze` gate steps fail on every finding, older code included.

**Approach:** Sort every type and the top-level functions with the lints repo's `sort_members` tool, then `dart format`, and review the diff. Fix the ten small findings by hand, each without a change of behaviour.

## Boundaries & Constraints

**Always:** No change of behaviour: nothing a user sees and nothing a test asserts changes; the test count of each package stays the same. A comment that described its neighbour and now stands elsewhere is reworded or moved with it. A class whose field initializers depend on each other's order keeps a working order. No topic dividers inside a sorted class. Every `// ignore:` added names the rule and its reason in the same comment (none expected).

**Never:** Touch the findings of 13.2–13.11 (`prefer_typedefs_for_callbacks`, `prefer_moving_to_variable`, widget rules, file names, size rules), except that the story must add no new finding of any rule. No `exclude` entries, no lowering of rule options. No changes outside `app/` and `packages/` besides the spec, the epic context and sprint-status.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Single-child `Column` in a test that keeps the row's own height | `settings_window_test.dart:244`, `zs_field_list_row_test.dart:96` | `Align(alignment: AlignmentDirectional.topStart, ...)` gives the same loose constraints; the measured heights are unchanged | test fails if the constraints differ — then pick the equivalent placement |
| Single-child `Column` that keeps an element alive | `folder_drop_target_test.dart:42` — the test shrinks a two-target `Column` to one target to check drops stay enabled | the same `Column` element survives: build both trees from one helper with an `if` element for the second target, so the remaining target's element is kept | the asserted platform calls stay exactly as now |
| Single-child `Wrap` in the push sheet | `push_sheet.dart:644` inside a `stretch` column | the fix chip stays at the start edge, same size: `Align(alignment: AlignmentDirectional.topStart, child: ...)` | — |

</intent-contract>

## Code Map

- `../lints/bin/sort_members.dart` -- the sort tool; run `dart run /Users/ralph.bergmann/development/projects/privat/lints/bin/sort_members.dart app packages` from the repo root. It skips analyzer-excluded files and files with `ignore_for_file: type=lint`. It can swap non-`late` instance fields (README § member_ordering).
- `analysis_options.yaml` -- root rule file; `prefer_extracting_callbacks` has no line-count option, so every block-body callback in a widget constructor is reported unless the parameter is a `BuildContext` builder. Read-only.
- `app/lib/src/features/graph/inspector_diff_view.dart:1276` -- `builder: (status) { ... }` of the "viewed" button: move the body into a private widget built with an arrow callback.
- `app/widgetbook/folders/projects.dart:71` -- `setup: (state, _) { ... }` of the clone-form use case: move the body into a private top-level function, call it from an arrow.
- `packages/zanshin_ui/test/controls/zs_scroll_area_test.dart:178` -- `onKeyEvent: (node, event) { ... }`: a local function declared before `pumpWidget`, passed as a tear-off.
- `app/lib/src/features/sync/push_sheet.dart:644` -- single-child `Wrap` in `_Refused.build` (parent `Column` is `CrossAxisAlignment.stretch`).
- `app/test/features/settings/settings_window_test.dart:244`, `packages/zanshin_ui/test/controls/zs_field_list_row_test.dart:96`, `packages/zanshin_shell/test/folder_drop_target_test.dart:42` -- single-child `Column`s, see the matrix.
- `app/lib/src/features/graph/graph_actions.dart:995` -- doc comment of `_split` names `[hunks]`, a local; reference `[GraphSplit.hunks]` instead.
- `app/lib/src/features/settings/settings_window.dart:5` -- `ignore_for_file: implementation_imports, invalid_use_of_internal_member`: drop the unused `invalid_use_of_internal_member`.
- `app/lib/src/features/sync/remote_sync.dart:276` -- `pushConfig()` block body with one `return`: make it an expression body (keep both `// l10n-ignore` comments on their lines).

## Tasks & Acceptance

**Execution:**
- `app/`, `packages/` -- run the sort tool, then `dart format app packages`; read the diff of every changed file for neighbour comments, field-initializer order and section dividers; fix what reads wrong -- `member_ordering` (292).
- `app/lib/src/features/graph/inspector_diff_view.dart`, `app/widgetbook/folders/projects.dart`, `packages/zanshin_ui/test/controls/zs_scroll_area_test.dart` -- extract the three block callbacks -- `prefer_extracting_callbacks` (3).
- `app/lib/src/features/sync/push_sheet.dart`, `app/test/features/settings/settings_window_test.dart`, `packages/zanshin_ui/test/controls/zs_field_list_row_test.dart`, `packages/zanshin_shell/test/folder_drop_target_test.dart` -- replace the single-child groups as the matrix says -- `avoid_single_child_column_or_row` (4).
- `app/lib/src/features/graph/graph_actions.dart`, `app/lib/src/features/settings/settings_window.dart`, `app/lib/src/features/sync/remote_sync.dart` -- the three one-line fixes above -- `comment_references`, `unnecessary_ignore`, `prefer_expression_function_bodies`.

**Acceptance Criteria:**
- Given the seven packages after the change, when `dart analyze` runs from the repo root, then it lists none of `member_ordering`, `avoid_single_child_column_or_row`, `prefer_extracting_callbacks`, `comment_references`, `unnecessary_ignore`, `prefer_expression_function_bodies`, and the total count dropped by exactly 302 (1,893 → 1,591), so no other finding was added.
- Given each of the seven packages, when its tests run (`flutter test`, `dart test` for pure-Dart packages), then they pass with the same number of tests as before the change.
- Given the changed files, when `dart format --set-exit-if-changed app packages` runs, then nothing changes.

## Spec Change Log

- 2026-11-29 (implementation): the two height tests use `UnconstrainedBox(alignment: AlignmentDirectional.topStart, ...)`, not `Align`. `Align` passes the window's height as the limit and the row grew to 600; the `Column` gave no height limit, and `UnconstrainedBox` gives none either (the matrix's fallback: the equivalent placement). `push_sheet.dart` keeps `Align`: its parent `Column` already gives no height limit. Verify step: `zs_field_list_row_test.dart` uses `Alignment.topCenter`, because its `Column` had the default `CrossAxisAlignment.center` (the settings test's `Column` was `start`, so `topStart` stays there).
- 2026-11-29 (implementation): the sort moved top-level functions across the `// ── … ──` sections of seven `zanshin_core/lib/src/ffi/` files (and the icons section of `ds_parity_test.dart`) and the header comments of `file.dart`, `mutate.dart` and `squash_split.dart`. The model classes moved back between their dividers, the headers back under the imports, and the private request helpers that must follow every public function went to a closing `Request-buffer helpers` or `Argument guards` section. The class-level dividers of `ZanshinWorker`, `FfiBuffer`, `LayoutEngine` and `StackLayout` were removed. Comments above fields whose group the sort split were reworded for the fields they now stand above.

## Review Triage Log

### 2026-11-29 — Review pass
- verdicts: 16 findings — high 0, medium 0, low 11, false 5, maybe-false 0 (the edge-case layer reported none)
- findings:
  - `[low]` `[patch]` (blind) sprint-status still shows 13-1 `backlog` — set `13-1-members-sorted-and-the-small-rules: done` and `epic-13: in-progress` in the finalize commit.
  - `[low]` `[patch]` (blind) the Verification section records no outcomes — the run's gate rule asks for every check and its result; recorded under `## Auto Run Result` › Verification.
  - `[false]` `[reject]` (blind) `dart analyze` vs `dart analyze --plugins` give different baselines — `dart analyze` from the root loads the plugins from `analysis_options.yaml`; it reported 1,893 before and 1,591 after, the epic's count.
  - `[false]` `[reject]` (blind) Code Map line numbers go stale after the sort — the fix edits this build's spec; the anchors served the implementation and are not read later.
  - `[low]` `[patch]` (blind) `LayoutEngine` / `StackLayout` lost their §4.x cross-references with the removed dividers — the implementer put each § reference into the doc of its group's first field.
  - `[low]` `[patch]` (blind) `_DiffBodyController` line-menu comments repeat each other and use `[menuEntries]` in a `//` comment — one comment kept, no link brackets.
  - `[low]` `[reject]` (blind) top-level variables in `inspector_diff_view.dart` and the widgetbook projects folder now sit between moved private functions — the rule fixes the function order; moving variables near their readers is a style call with no named harm, and nobody meets it in daily use.
  - `[low]` `[patch]` (blind) `_CanvasController`: "The canvas's inputs" doc runs into an undocumented group, and comments lean on controllers that moved — comments reworded to cover their group and name the controllers.
  - `[low]` `[patch]` (blind + verification-gap) the push sheet's Wrap→Align is pinned by no test — `getRect` checks added to the existing non-tracking-remote test: the chip starts at the refusal row's start edge and is narrower than the column.
  - `[low]` `[patch]` (blind) `folder_drop_target_test.dart` comment claims the helper keeps target `a`'s element, which two literals did too — comment reworded to say what the helper builds.
  - `[low]` `[patch]` (blind) `UnconstrainedBox` lifts the width limit too, but the comments say only "No height limit" — comments now say no size limit.
  - `[low]` `[patch]` (blind) `FfiBuffer._finalizer` now stands above `_freeTokenFnPtr`, which it reads (works only through lazy statics) — the order predates the sort (the sort only moved the pair up from the class end), but the fix is a direct swap inside one `member_ordering` group; `_freeTokenFnPtr` now comes first.
  - `[low]` `[patch]` (intent) verification outcomes not recorded in the artifact — same root cause as the blind finding above; recorded under `## Auto Run Result`.
  - `[false]` `[reject]` (intent) test bodies change beyond renames — the story's own scope item 2 places three of the small findings in test files; each test keeps its assertions and count.
  - `[false]` `[reject]` (intent) production widget trees changed under a `[lint]` tag without a catalogue check — the intent asks a catalogue check only of `[UI]` stories; the push sheet change is now pinned by a test, `_ViewedFace` takes the old builder body verbatim.
  - `[false]` `[reject]` (intent) new top-level `// ──` section headings in `zanshin_core/lib/src/ffi/` go beyond the intent — they restore the files' existing sectioning after the sort moved functions across it (spec change log entry 2); no behaviour or reader harm.

## Verification

**Commands:**
- `dart analyze` (repo root) -- expected: 1,591 issues, none of the six rules.
- `flutter test` in `app`, `packages/zanshin_ui`, `packages/zanshin_settings`, `packages/zanshin_shell`, `packages/zanshin_shell_macos`, `packages/zanshin_shell_platform_interface`; `cargo make --allow-private test-core` for `packages/zanshin_core` (it needs the built cdylib and the pinned env) -- expected: green, test counts equal to before.
- `cargo make --allow-private test-<pkg>-analyze` per package -- expected: still red until 13.11 (decision 13.a), but its findings list none of the six rules.
- `dart format --set-exit-if-changed app packages` -- expected: no change.

## Auto Run Result

Status: done

**Summary.** All 292 `member_ordering` findings sorted with `sort_members.dart app packages` plus `dart format`, then reviewed by hand; the ten small findings fixed. Root `dart analyze`: 1,893 → 1,591 (exactly −302), none of the six rules left, no other finding added. No behaviour change; no `// ignore:` or `exclude` added.

**Files changed (259; 255 code files under `app/` and `packages/`).**
- 253 files: members and top-level functions sorted (sort tool), formatted.
- `zanshin_core/lib/src/ffi/{commit_views,fetch,file,mutate,squash_split,movement,tags}.dart`, `test/ds_parity_test.dart` -- model classes and header comments back inside their `// ──` sections; private helpers in a closing `Request-buffer helpers` / `Argument guards` section.
- `ZanshinWorker`, `FfiBuffer`, `LayoutEngine`, `StackLayout` -- class-level dividers removed; their § references and section text moved into field docs or a plain comment.
- `graph_canvas.dart`, `graph_inspector.dart`, `graph_view_model.dart`, `graph_minimap.dart`, `inspector_diff_view.dart`, `render_graph_card.dart`, `isolate.dart` -- field comments the sort split reworded for the fields they stand above.
- `inspector_diff_view.dart` (`_ViewedFace`), `widgetbook/folders/projects.dart` (`_openCloneForm`), `zs_scroll_area_test.dart` (`recordOuter`) -- block callbacks extracted.
- `push_sheet.dart` (`Align`), `settings_window_test.dart` and `zs_field_list_row_test.dart` (`UnconstrainedBox`, `topStart` / `topCenter`), `folder_drop_target_test.dart` (one `Column` with `if (withB)`) -- single-child groups.
- `graph_actions.dart`, `settings_window.dart`, `remote_sync.dart` -- `[GraphSplit.hunks]`, unused ignore dropped, expression body.
- `push_sheet_test.dart` -- two `getRect` asserts on the fix chip (review patch).
- `sprint-status.yaml` -- 13-1 `done`, epic-13 `in-progress`.

**Review.** 16 findings: 10 patched (all low), 1 low rejected (top-level variable placement after the function sort: rule-mandated order, no named harm), 5 false rejected (see the triage log). Nothing deferred. Patched by verdict: high 0, medium 0, low 10. Follow-up review recommended: false.

**Verification (targeted checks per the run's gate rule; the full gate was not run).**
- Baseline test counts, before the change: ui 525, settings 66, shell 28, shell_macos 19, shell_platform_interface 7, core 1225, app 2960.
- `dart analyze` (repo root): 1,591 issues, 0 of the six rules (before: 1,893). Run after implementation and after the review patches.
- `dart format --set-exit-if-changed app packages`: 0 changed, after implementation and after the patches.
- `cargo make --allow-private test-<pkg>-analyze` for `dart`, `core`, `ui`, `settings`, `shell`, `shell-pi`, `shell-macos`: each red (decision 13.a, other rules' findings), each with 0 findings of the six rules.
- `flutter test`: zanshin_ui +525, zanshin_settings +66, zanshin_shell +28, zanshin_shell_macos +19, zanshin_shell_platform_interface +7, all passed; `cargo make --allow-private test-flutter` (app) +2960 passed. After the patches: ui +525, shell +28, app +2960 again.
- `cargo make --allow-private test-core`: +1225 passed after implementation; re-run after the patches (comment edits and one static-field swap in `ffi_buffer.dart`): +1225 passed.
- Matrix rows: covered by `settings_window_test.dart` and `zs_field_list_row_test.dart` (heights), `folder_drop_target_test.dart` (platform calls), `push_sheet_test.dart` (chip rect, new asserts) — all ran and passed.

**Residual risks.** The push sheet and the inspector's Viewed toggle were not checked in the running catalogue (`[lint]` story; the chip placement is now pinned by a test). The sort may swap non-`late` field initializers; reviewers compared 37 reordered classes and found only side-effect-free initializers, and the suites pass.
