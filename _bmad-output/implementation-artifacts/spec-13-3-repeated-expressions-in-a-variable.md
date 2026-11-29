---
title: 'Story 13.3 — Repeated expressions in a variable — prefer_moving_to_variable [lint]'
type: 'refactor'
created: '2026-11-29'
status: 'done'
baseline_revision: '6d5e72ef290d8c42709f27fb6ec5fd18a2eab685'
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

**Problem:** `dart analyze` (repo root, 2026-11-29, after 13.2) reports 478 `prefer_moving_to_variable` findings in the seven Dart packages: `app/lib` 410, `zanshin_ui` 49, `zanshin_core` 14, `zanshin_settings` 5 (tests and `app/widgetbook` are excluded by decision 13.c). Since decision 13.a the `*-analyze` gate steps fail on every finding.

**Approach:** In each reported function, move the repeated expression into one local variable and use it at every occurrence. A value that a callback reads later, or that changes between two reads, stays a fresh read: a second local named for the new state, or, where no local fits, an `// ignore:` with its reason.

## Boundaries & Constraints

**Always:** No change of behaviour: nothing a user sees and nothing a test asserts changes; each package's test count stays the same. A local holds the same value every occurrence read before: bind it at a point every replaced occurrence was already evaluated on, never earlier than a guard that protected the read (`hasClients` before `position`, a null check before `!`, a branch condition), and never across an `await`, a mutation, a `setState`, a notifier write or a call that can change the value. A closure that runs later (listener, `onTap`, post-frame callback, timer, `Future.then`) reads a value that can change by then (`_controller.text`, a notifier's `.value`, a scroll offset, `widget.x` in a `State`'s long-lived closure, `mounted`-guarded reads after `await`) inside the closure, not from a local of the enclosing function; a local inside the closure is fine. Hoisting a stable object (`context.l10n`, `ZsColors.of(context)`, `SchedulerBinding.instance`, a `final` field's object, `widget.model` inside one `build`) is fine. Every `// ignore:` names the rule and gives the reason in the same comment (`// ignore: extra_lints/prefer_moving_to_variable, <reason>`), and the spec lists each one. Local variable types follow the active lints (`omit_obvious_local_variable_types`, `specify_nonobvious_local_variable_types`).

**Never:** Touch the findings of 13.4–13.11 or add a finding of any rule, the size rules included (a hoist that pushes a function over `avoid_long_functions` or another threshold must be reshaped so it does not). Rename symbols, move code between files, extract methods or widgets. Change `analysis_options.yaml`, the rule's options or `exclude` lists. Edit tests or `app/widgetbook` (out of the rule's scope). No changes outside `app/` and `packages/` besides this spec, the epic context, sprint-status and deferred-work.

</intent-contract>

## Code Map

Full list: `dart analyze 2>&1 | grep prefer_moving_to_variable` from the repo root (478 lines, each `file:line:col`). The rule (`../lints/README.md` § `prefer_moving_to_variable`, source `../lints/lib/src/rules/prefer_moving_to_variable.dart`) reports every occurrence of a method call or property access that appears more than once in the outermost function body (closures count together with it) **as the target of a further access**; a call that is the whole initializer of a variable (`final GraphLayout layout = _inputs.layout;`) or a plain argument does not count; `ZsType` targets are ignored.

Per area (file: count):
- `app/lib/src/features/graph` 261 -- `graph_canvas.dart` 53, `graph_inspector.dart` 30, `graph_minimap.dart` 23, `graph_view.dart` 19, `graph_search_field.dart` 18, `render_graph_viewport.dart` 11, `render_graph_card.dart` 11, `inspector_diff_view.dart` 11, `layout_invariant.dart` 10, `inspector_diff_hunk.dart` 7, `graph_stack_popover.dart`, `graph_gaps.dart`, `graph_content.dart` 5 each, `graph_toasts.dart`, `graph_shown_view.dart`, `graph_card_menu.dart`, `revset_configs/revset_configs_window.dart`, `revset_configs/revset_configs_draft.dart` 4 each, `graph_stack_card.dart`, `graph_source.dart`, `graph_peek.dart`, `graph_gap_callout.dart`, `file_masks_anchor.dart` 3 each, `project_files.dart`, `new_change_button.dart`, `inspector_list_row.dart`, `graph_view_model.dart`, `graph_search_store.dart`, `graph_edge_painter.dart`, `graph_drag.dart`, `graph_day_axis.dart`, `file_mask_matcher.dart` 2 each.
- `app/lib` outside the graph 149 -- `projects/projects_tree.dart` 18, `undo_timeline/operation_changes_model.dart` 12, `settings/settings_general_tab.dart` 12, `projects/projects_window.dart` 11, `sync/push_sheet.dart`, `settings/settings_remotes_group.dart`, `settings/settings_project_tab.dart`, `bookmarks/bookmark_row_tile.dart` 8 each, `shell/floating_shell.dart`, `app/menu/app_menu_model.dart` 6 each, 4 each in `undo_timeline_rail_item.dart`, `sync_island.dart`, `floating_shell_view_model.dart`, `settings_window.dart`, `settings_immutable_page.dart`, `projects_item.dart`, `home/project_scope.dart`, `home/project_graph_host.dart`, 2 each in `window_zoom_box.dart`, `undo_timeline_model.dart`, `sync_model.dart`, `settings_view_model.dart`, `settings_config_file_page.dart`, `worker_project_repos.dart`, `tree_drop_placement.dart`, `project_capsule.dart`, `bookmarks/ref_delete_flow.dart`, `bookmarks/list_model.dart`.
- `packages/zanshin_ui/lib/src` 49 -- `controls/zs_text_field.dart` 8, `controls/zs_split_button.dart` 6, `controls/zs_scroll_area.dart` 5, `design/zs_shadow.dart` 4, 3 each in `materials/zs_surface_transition.dart`, `controls/zs_segmented.dart`, `zs_resize_edge.dart`, `zs_focus_ring.dart`, 2 each in `materials/zs_surface.dart`, `icons/zs_nami_mark.dart`, `controls/zs_skeleton.dart`, `zs_search_field.dart`, `zs_menu_panel.dart`, `zs_confirm_dialog.dart`, `zs_button.dart`.
- `packages/zanshin_core/lib/src` 14 -- `graph_layout/layout_input.dart` 8, `graph_layout/stacks.dart`, `ffi/log_forwarder.dart`, `ffi/ffi_buffer.dart` 2 each.
- `packages/zanshin_settings/lib/src/project_states.dart` 5.

Typical sites:
- `graph_canvas.dart:307` -- `controller.hasClients && controller.position.hasViewportDimension && controller.position.hasPixels`: `position` throws without clients, so the local is bound after the `hasClients` check (early return or a nested expression), not before.
- `graph_canvas.dart:1832-1836` -- `c._inputs`, `c._horizontal`, `c._vertical` read in one `build` after the `_laidOut` guard: plain locals after the guard.
- `graph_canvas.dart` `Paint()..color = c.accentLiveRing.withValues(alpha: c.accentLiveRing.a * fade)` -- a local per colour.
- `graph_canvas.dart` `_inputs.cards.menuOpen.value` / `_inputs.cards.hovered.value` and `_inputs.layout` in an `if`/`else if` chain: a local for `_inputs.layout` / `_inputs.cards`; a `.value` read stays where it was evaluated unless every branch read it first.
- `app_menu_model.dart:695-700` -- a block of repeated model reads in one method.

## Tasks & Acceptance

**Execution:**
- Before editing -- save `dart analyze` (repo root) per-rule counts and the test counts of `app`, `zanshin_ui`, `zanshin_core`, `zanshin_settings` -- the baseline for "exactly −478" and "same count".
- `app/lib/src/features/graph/` -- hoist every reported expression per the Boundaries; ignores only where a local cannot hold the value.
- `app/lib/src/` outside `features/graph/` -- same.
- `packages/zanshin_ui/lib/src/`, `packages/zanshin_core/lib/src/`, `packages/zanshin_settings/lib/src/` -- same.
- `dart format app packages` -- format.
- This spec -- list every `// ignore:` added (file:line, reason) in the Auto Run Result.

**Acceptance Criteria:**
- Given the seven packages after the change, when `dart analyze` runs from the repo root, then it lists no `prefer_moving_to_variable` and the total drops by exactly 478 (1,291 → 813) with every other rule's count unchanged (avoid_long_functions 264, avoid_high_cognitive_complexity 226, avoid_high_cyclomatic_complexity 106, avoid_undisposed_instances 77, avoid_returning_widgets 50, prefer_match_file_name 43, prefer_widget_private_members 38, avoid_constructing_injected_class 9).
- Given `app`, `zanshin_ui`, `zanshin_core` and `zanshin_settings`, when their tests run, then they pass with the same test count as before the change.
- Given every new `// ignore: extra_lints/prefer_moving_to_variable`, when read, then its comment gives the reason (a value read later by a callback, or one that changes between the reads).
- Given the changed files, when `dart format --set-exit-if-changed app packages` runs, then nothing changes.

## Spec Change Log

## Review Triage Log

### 2026-11-29 — Review pass
- verdicts: 20 findings — high 0, medium 0, low 15, false 5, maybe-false 0 (edge-case layer: none; verification-gap layer: none)
- findings:
  - `[low]` `[reject]` (blind) singletons and enum `values` should be `ignored-targets` instead of hoisted locals — the spec's Never forbids option changes beyond Ralph's decisions; Ralph added only `widget` (coordinator decision); the locals read the same values.
  - `[low]` `[reject]` (blind) `graph_shown_view.dart` builds `RevsetTextPattern.values.asNameMap()` eagerly for the `file` scope; `const textPatterns` only renames — a tiny map on a parse path, no named harm; recorded under residual risks.
  - `[low]` `[patch]` (blind) `graph_inspector.dart` `_ChangesBody` reads `model.files` in `lineMenu: switch (…)` next to the `projectFiles` local of the same value — now `switch (projectFiles)`.
  - `[low]` `[reject]` (blind) `layout_invariant.dart` `metrics!` bangs hide the link to `tops` — `metrics` is `tops?.metrics`, non-null exactly where `tops` is; reshaping the branches adds more than it removes.
  - `[low]` `[patch]` (blind) `push_sheet.dart` folded `!done` into `emptyRemotes` — the local is now `model.emptyRemotes` and the use site keeps `!done && emptyRemotes.isNotEmpty`, as before.
  - `[low]` `[reject]` (blind) `project_capsule.dart` compound pattern is hard to read; an ignore would serve better — the epic allows ignores only for its accepted reasons, and the pattern reads the same value.
  - `[low]` `[reject]` (blind) irrefutable `case final chars` and `_Discard(:final result)` patterns bind without testing — style; behaviour is identical.
  - `[low]` `[reject]` (blind) sibling files spell the `_Discard` pattern differently; `builtins` read inside `builtin()` but `bookmarks` in `build` — cosmetic; each read is within the function the rule counts.
  - `[low]` `[reject]` (blind) cascades on `SchedulerBinding.instance..addPostFrameCallback` and `Logger.root..level` hide side effects in declarations — a plain local plus call trips `cascade_invocations`; the calls run in the same order as before.
  - `[false]` `[reject]` (blind) reason after a comma in the `graph_card_menu.dart` ignores — both ignores are gone: with `widget` in `ignored-targets` (Ralph's decision) the closures read `widget.cards` again without an ignore.
  - `[low]` `[reject]` (blind) `render_graph_viewport.dart` swaps the `overlaps` operands with no stated reason — the swap keeps `cardRect(node)` an argument so it no longer counts as a repeat; `Rect.overlaps` is symmetric.
  - `[low]` `[reject]` (blind) restructured logic (`_joined`, `_Meta`, `failure`, the scroll pattern, `& Size.zero`, `_jump`) ships with no new tests — the epic requires unchanged test counts; the verification-gap layer and the lead traced each to the same result, and the suites pass.
  - `[low]` `[reject]` (blind) `window_zoom_box.dart` captures `HardwareKeyboard.instance` while `zs_focus_ring.dart` reads per event — `ServicesBinding.keyboard` is `late final` (`services/binding.dart:80`), `FocusManager.instance` is reset by the test binding; the two cases differ, so both are correct.
  - `[false]` `[reject]` (blind) sprint-status still `backlog` and no tracking update — the finalize commit sets `done`; the counts are in this spec.
  - `[low]` `[patch]` (intent) shell, shell-pi and shell-macos tests not recorded — run: zanshin_shell +28, zanshin_shell_macos +19, zanshin_shell_platform_interface +7.
  - `[low]` `[patch]` (intent) the per-package `test-<pkg>-analyze` steps not recorded — run: dart 535, core 152, ui 126 findings (other rules), settings and the three shell steps green; 0 `prefer_moving_to_variable` in each.
  - `[false]` `[reject]` (intent) the zero-finding witness depends on the `../lints` fixes outside this diff — intended: Ralph's decision, the analyzer already runs the fixed plugin (restored sites report nothing).
  - `[low]` `[reject]` (intent) documented evaluation changes (`asNameMap()` on every path, `ZsMotion.of` dependency in `zs_resize_edge.dart`) — benign and recorded under residual risks.
  - `[false]` `[reject]` (intent) the spec says 80 files, the diff has 79 — the count is rewritten in the final Auto Run Result (75 after the restores).
  - `[false]` `[reject]` (intent) the same-commit mirroring rule is unobservable — nothing was deferred, so `deferred-work.md` has nothing to mirror.

## Design Notes

The volume suits parallel workers with disjoint files, for example: (1) `graph_canvas.dart`, the `render_*` files, `layout_invariant.dart` and the other graph painting/drag/gap/stack files; (2) the rest of `features/graph/` (inspector, minimap, view, search, toasts, menu, content, source, revset configs, file masks); (3) `app/lib` outside the graph; (4) the three packages. Workers edit with Edit only and check their files with `dart analyze <files>`; the lead runs the package tests once all are done (parallel `flutter test` runs in one package share build state).

Shape of a guarded hoist:

```dart
bool _laidOut(ScrollController controller) {
  if (!controller.hasClients) return false;
  final ScrollPosition position = controller.position;
  return position.hasViewportDimension && position.hasPixels;
}
```

## Verification

**Commands** (absolute paths, repo root `/Users/ralph.bergmann/development/projects/privat/Zanshin`):
- `dart analyze` (repo root) -- expected: 813 issues, none `prefer_moving_to_variable`, every other rule's count as before.
- `cargo make --allow-private test-flutter` (app), `cargo make --allow-private test-core`, `flutter test` in `packages/zanshin_ui` and `packages/zanshin_settings` -- expected: green, counts as before (13.2: app 2960, core 1225, ui 525, settings 66).
- `cargo make --allow-private test-<pkg>-analyze` for `dart`, `core`, `ui`, `settings` -- expected: still red (other rules until 13.11), 0 `prefer_moving_to_variable`.
- `dart format --set-exit-if-changed app packages` -- expected: no change.

## Auto Run Result

Status: done

**Summary.** All 478 `prefer_moving_to_variable` findings are gone. Three sources: locals in 75 Dart files under `app/lib/` and `packages/{zanshin_ui,zanshin_core,zanshin_settings}/lib/`, Ralph's `widget` entry in `ignored-targets`, and two rule fixes in `extra_lints` (`c2ccb62`: an assignment to a variable in the chain separates the reads; `87f02d5`: a read on the right side of an assignment to the same expression does not count). Each repeated expression is one local named for what it holds, bound after any guard that protected it and inside the closure where the closure runs later. A few sites use a pattern where a collection element or a type check left no place for a local (`project_capsule.dart`, `operation_changes_model.dart`, `render_graph_card.dart`, `projects_tree.dart`, `settings_window.dart`, `revset_configs_window.dart`, `render_graph_viewport.dart`). No rename, no moved code, no extracted method or widget, no test or `app/widgetbook` change, no `// ignore:` added.

**Files changed.**
- 75 Dart files under `app/lib/` and `packages/*/lib/` -- repeated expressions in locals; a few imports or `show` entries for the new locals' types.
- `analysis_options.yaml` -- `widget` added to `prefer_moving_to_variable`'s `ignored-targets`, WHY comment extended (Ralph).
- `_bmad-output/project-context.md` -- the rule-options line names `widget` next to `ZsType`.
- `_bmad-output/implementation-artifacts/sprint-status.yaml` -- 13-3 `done`.
- This spec.

**Ignores added (0).** The two ignores the implementation added in `graph_card_menu.dart` `_CardMenuHostState.initState` (`open: () => widget.cards.menuOpen`, `anchor: () => widget.cards.menuAnchor`) are gone: with `widget` ignored, the closures read `widget.cards` at call time without one.

**Review.** 20 findings: 4 patched (all low: `switch (projectFiles)` in `graph_inspector.dart`, `!done` back at the use site in `push_sheet.dart`, the shell-package test runs and the per-package analyze steps recorded), 11 low rejected and 5 false rejected (reasons in the triage log), nothing deferred, so `deferred-work.md` is unchanged. Patched by verdict: high 0, medium 0, low 4. Follow-up review recommended: false.

**Hoists past a short-circuit or branch.** Only reads that are cheap, side-effect free and cannot throw (final fields, stable singletons, `context.l10n`) moved to paths that did not evaluate them before, e.g. `layout_input.dart` `validateStackInput`, `push_sheet.dart` `_Rejection.build`, `graph_toasts.dart` `_text`, `graph_shown_view.dart` `fromJson` (`RevsetTextPattern.values.asNameMap()` now built on every path). `zs_resize_edge.dart` now reads `ZsMotion.of(context)` in `build` instead of in later callbacks, so the widget also depends on `MediaQuery`'s disable-animations aspect.

**Verification.**
- `dart analyze` (repo root): 1,291 → 813 issues (exactly −478), 0 `prefer_moving_to_variable`; every other rule unchanged (avoid_long_functions 264, avoid_high_cognitive_complexity 226, avoid_high_cyclomatic_complexity 106, avoid_undisposed_instances 77, avoid_returning_widgets 50, prefer_match_file_name 43, prefer_widget_private_members 38, avoid_constructing_injected_class 9).
- `dart format app packages`: 0 changed.
- `flutter test`: zanshin_ui +525, zanshin_settings +66, all passed. `cargo make --allow-private test-core`: +1225 passed. `cargo make --allow-private test-flutter` (app): +2960 passed. Counts equal to 13.2's.
- **Restored for the rule fix** (coordinator, Ralph 2026-11-29: an assignment to a variable in the chain separates the reads; fixed in `../lints` commit `c2ccb62`). The implementation had added a second local at these places; they are back to their original code:
  - `app/lib/src/app/menu/app_menu_model.dart:698-701` `_graphChanged` -- `_bound?.model` / `_bound?.preferences` / `_bound?.sync` read before and after `_bound = graph.value`.
  - `packages/zanshin_ui/lib/src/controls/zs_text_field.dart:465-466` `ZsFieldController.follow` -- `this.focus` read before and after `this.focus = …`.
  - `packages/zanshin_ui/lib/src/controls/zs_text_field.dart:473-474` `ZsFieldController.follow` -- `this.controller` read before and after `this.controller = …`.
  - Diff check by the lead: `packages/zanshin_ui/lib/src/controls/zs_focus_ring.dart` `zsRingFollowsInput` had `FocusManager.instance` hoisted out of the two global handlers, which live for the process; `flutter_test`'s binding puts in a new `FocusManager` between tests (`binding.dart:2362`), so the handlers would keep a stale one. The read is back inside the handlers (a local inside the key handler, with a WHY comment). `dart analyze` of the file: no `prefer_moving_to_variable`; `flutter test` zanshin_ui +525.
  - After the restore: `dart analyze` (repo root) 813 issues, 0 `prefer_moving_to_variable`, other rules unchanged, so the plugin build already has the fix; `dart format --set-exit-if-changed app packages` 0 changed; `flutter test` zanshin_ui +525; `flutter test test/app/menu/app_menu_model_test.dart` (app) +30.
- **Restored for `widget` in `ignored-targets`** (coordinator, Ralph 2026-11-29). A `widget.`-rooted chain the implementation had moved into a local is back to its original code:
  - `app/lib/src/features/bookmarks/ref_delete_flow.dart:234-235` -- `widget.flow.cancel` / `widget.flow.confirm`.
  - `app/lib/src/features/graph/file_masks_anchor.dart:264,318-319` -- `widget.settings.value…`, `widget.settings.toggleFileMask` / `removeFileMask`.
  - `app/lib/src/features/graph/inspector_diff_view.dart:1639,1647,1658` -- `widget.diff` in `_DiffBodyLines.build`.
  - `app/lib/src/features/shell/floating_shell.dart:186-187` -- `widget.controller.calm…` / `widget.controller.inactive` in `didUpdateWidget`.
  - `packages/zanshin_ui/lib/src/materials/zs_surface_transition.dart:145,155` -- `widget.motion._to` / `_from` / `_origin`.
  - `app/lib/src/features/graph/graph_card_menu.dart:1254-1255` -- the two ignores removed (above).
- **Restored for the rule fix `87f02d5`** (coordinator, Ralph 2026-11-29: a read on the right side of an assignment to the same expression does not count):
  - `packages/zanshin_ui/lib/src/materials/zs_surface.dart:324` -- `paint.color = paint.color.withValues(alpha: paint.color.a * _fade)`. A search of the diff found no other self-update site.
- **Final checks (after the restores and the review patches).**
  - `dart analyze` (repo root): 813 issues, 0 `prefer_moving_to_variable`, every other rule unchanged; the restored sites report nothing, so the analyzer runs the `87f02d5` plugin build.
  - `cargo make --allow-private test-<pkg>-analyze`: `dart` 535 findings (was 945), `core` 152 (166), `ui` 126 (175), all other rules, red until 13.11; `settings` (was 5), `shell`, `shell-pi`, `shell-macos` green; 0 `prefer_moving_to_variable` in each.
  - `dart format --set-exit-if-changed app packages`: 0 changed.
  - `flutter test`: zanshin_ui +525, zanshin_settings +66, zanshin_shell +28, zanshin_shell_macos +19, zanshin_shell_platform_interface +7. `cargo make --allow-private test-flutter` (app): +2960. `zanshin_core` unchanged since its +1225 run. All counts equal to 13.2's.
  - No Rust touched: no cargo test, clippy, fmt or codegen run. No I/O matrix.

**Residual risks.** `graph_shown_view.dart` `fromJson` builds `RevsetTextPattern.values.asNameMap()` on every path; `zs_resize_edge.dart` now also rebuilds when the reduce-motion setting changes. No Marionette check (13.3 is not a `[UI]` story); the values are the same and the suites pass. The zero-finding result needs the `extra_lints` plugin at `87f02d5` or later.
