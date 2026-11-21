---
title: 'Story 12.1 — The lint config fixed; the members sorted; the small DCM rules'
type: 'chore'
created: '2026-11-20'
status: 'done'
baseline_revision: '2a4e773424bf36ea31d9a43e7f74a0e616083781'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-12-context.md'
  - '{project-root}/_bmad-output/project-context.md'
warnings: ['oversized']
deferred:
  - summary: >-
      Section dividers no longer fit a class sorted by inject_lints/member_ordering, and no rule says how to keep them.
    evidence: |-
      The sort groups members by kind, so one topic spreads over fields, getters and methods. This story moved each
      divider to the methods it names; fields and getters lost their labels. Stories 12.3-12.9 move code again and will
      strand dividers again. Mirrored to deferred-work.md "Surfaced in Story 12.1".
    location: >-
      app/lib/src/features/graph/graph_card_render.dart, graph_stack_card.dart, projects_window.dart (examples)
    severity: low
    resolved: >-
      2026-11-21 — fixed (spec-12-9-file-structure-dcm-in-gate, commit c1cb68a7): Ralph's rule is no topic dividers inside classes member_ordering sorts; 97 such divider lines are gone from 17 files.
---

<intent-contract>

## Intent

**Problem:** Commit `d2dc4c14` added the `inject_lints` plugin and a DCM rule list to `linter/flutter.yaml`. Scope parts (1) config fix and (2) member sort are already on `main` (console session; commits `2a7e2481` and `2a4e7734`), but the sort moved section-divider comments away from the members they named, and six small DCM rules still report 100 findings across the six Flutter packages.

**Approach:** Confirm parts (1) and (2) by their witnesses, fix the section dividers the sort stranded, then fix the small DCM rules by hand: `prefer-first` (89), `prefer-commenting-analyzer-ignores` (7), `prefer-correct-test-file-name` (1), `consistent-update-render-object` (1), `check-for-equals-in-render-object-setters` (1), `avoid-unnecessary-stateful-widgets` (1).

## Boundaries & Constraints

**Always:** No change of behaviour: nothing a user sees and nothing a test asserts changes. Every `// ignore:` gets its reason as a comment line directly above it (the shape `packages/zanshin_shell/lib/src/zanshin_shell.dart:6-10` already uses; DCM accepts a line above or text after the codes). Analyze one package at a time (a combined `dart analyze` drops `app`'s plugin findings). Absolute paths only; never a bare `cd`.

**Never:** Touch the rules owned by 12.2–12.9 (`prefer-moving-to-variable`, `prefer-match-file-name`, `prefer-extracting-callbacks`, `always-remove-listener`, the plugin's widget and DI rules, `prefer_single_widget_per_file`). Re-run `sort_members.dart` (already done). Edit `linter/flutter.yaml` (part 1 done). Add a DCM gate step (12.9). Run the full gate (`cargo make test` / `test-full` / `coverage`) in this run — the story loop runs it once at its end.

</intent-contract>

## Code Map

- `linter/flutter.yaml` -- read-only. Part (1) is done here: plugin `diagnostics` is a map, `member_ordering` and `prefer_single_widget_per_file` on, DCM list without `prefer-static-class`, `member-ordering`, `prefer-single-widget-per-file`.
- Commit `2a4e7734` ("dart run sort_members.dart", 179 files) -- part (2). Planning check on its result: `dart analyze` per package shows no "Invalid format" warning and no `member_ordering` in any of the six packages.
- Section dividers (`// ---- name ----`, `// ── Name ───…`) moved by `2a4e7734`, some now head members of another kind (e.g. `graph_canvas.dart:1512` "build" now heads `_onMetrics`; `projects_tree.dart:269` "build" heads `get _held`). Files: `app/lib/src/features/graph/{graph_canvas,graph_card_render,graph_minimap,graph_search_controller,graph_search_field,graph_stack_card}.dart`, `app/lib/src/features/graph/revset_configs/revset_configs_window.dart`, `app/lib/src/features/projects/{projects_tree,projects_window}.dart`, `app/lib/src/features/settings/settings_view_model.dart`, `app/lib/src/features/sync/push_sheet_model.dart`, `app/test/helpers/fake_projects_environment.dart`, `packages/zanshin_ui/lib/src/design/zs_colors.dart`. List of all sorted files: `git show --name-only --format= 2a4e7734`.
- `prefer-first` (89, "Prefer using 'first' instead of accessing the element at zero index"): `x[0]` / `elementAt(0)` on an Iterable/List. 66 in `app/test`, 22 in `packages/zanshin_ui/test`, 2 in `app/widgetbook` (`graph/synthetic_layout.dart`, `folders/graph.dart`), 4 in `app/lib` (`settings/project_tab.dart`, `graph/inspector_path_label.dart`, `graph/graph_minimap.dart`, `graph/graph_edges.dart:204`). Exact sites: `dcm analyze` output (see Verification).
- `prefer-commenting-analyzer-ignores` (current lines after the sort): `app/integration_test/glass_profile.dart:68`, `:82` (`invalid_use_of_internal_member`), `:198` (`avoid_print`); `app/lib/main.dart:9` (`implementation_imports, invalid_use_of_internal_member` on the `_features.dart` import), `:106` (`specify_nonobvious_property_types` on `MainComponent.create`); `app/test/features/graph/graph_focus_test.dart:45` (`avoid_print`); `app/test/helpers/test_component.dart:94` (`specify_nonobvious_property_types` on `TestComponent.create`).
- `app/integration_test/glass_profile.dart` -- the only file in `app/integration_test`; its doc comment (line 61) names itself in the `flutter run -t` line. `docs/perf/glass-profile-2026-11-02.md:18` names it as the harness.
- `app/lib/src/features/graph/graph_viewport.dart:163-223` -- `createRenderObject` passes `childManager: context as TwoDimensionalChildManager` (line 190); `updateRenderObject` sets every other argument. `RenderTwoDimensionalViewport` keeps the child manager final with no setter (Flutter's own `TwoDimensionalViewport` subclasses do the same), so the finding is a false positive with no code fix.
- `packages/zanshin_ui/lib/src/controls/zs_slider.dart:333-342` -- `set config(_SliderTrack value)` compares `value.width` first, no equality early-return. `_SliderTrack` is the `LeafRenderObjectWidget` itself (`updateRenderObject` does `renderObject.config = this`, line 316); `Widget.==` is identity.
- `packages/zanshin_ui/test/materials/zs_glass_test.dart:113-124` -- `_Probe` / `_ProbeState`, a test leaf "to prove that content keeps its state when the glass turns solid"; check whether a test reads `_ProbeState` (e.g. `tester.state`) before converting.

## Tasks & Acceptance

**Execution:**
- Section dividers in the files listed in the Code Map -- for each divider, check that the members up to the next divider fit its name; where they no longer do, move the divider to the first member it names if that keeps it truthful, otherwise delete it. Also scan the `2a4e7734` diff for moved comments that refer to a neighbour (`above`, `below`, `next`, `previous`, `following`) and fix any that now point at the wrong member -- the sort's own review step (scope part 2).
- Every `prefer-first` site -- replace `[0]` / `elementAt(0)` with `.first` -- DCM rule; same value on a non-empty list.
- The seven ignores -- add a one-line reason directly above each, e.g. glass_profile: the multi-window API is internal and this profile drives it the way `main.dart` does; `avoid_print`: the harness/benchmark reports on stdout; `main.dart:9`: the windowing flag lives only in a framework-internal library; `specify_nonobvious_property_types`: the generated `create` has a long generated function type.
- `app/integration_test/glass_profile.dart` -- `git mv` to `glass_profile_test.dart`; update its own `-t integration_test/glass_profile.dart` doc line and `docs/perf/glass-profile-2026-11-02.md:18` -- `prefer-correct-test-file-name`.
- `packages/zanshin_ui/lib/src/controls/zs_slider.dart` -- add `if (value == _config) return;` as the first statement of `set config` -- `check-for-equals-in-render-object-setters`; identity equality, so an updated widget still relayouts or repaints as before.
- `app/lib/src/features/graph/graph_viewport.dart` -- add `// ignore: consistent-update-render-object` on `updateRenderObject` with the reason above it: the child manager is the element itself, fixed for the render object's life, and the render object has no setter for it. This reason is not one of the epic's four accepted ones, so mirror it to deferred-work as a question for Ralph with this proposal.
- `packages/zanshin_ui/test/materials/zs_glass_test.dart` -- turn `_Probe` into a `StatelessWidget` if no test reads its `State`; otherwise keep it with an ignore whose reason says which test reads the state -- `avoid-unnecessary-stateful-widgets`.

**Acceptance Criteria:**
- Given the six Flutter packages, when `dart analyze` runs in each one on its own, then none shows "Invalid format for the 'plugins/inject_lints/diagnostics' section" and none reports `member_ordering`.
- Given the six packages, when `dcm analyze` runs over them, then it reports none of `prefer-first`, `prefer-commenting-analyzer-ignores`, `prefer-correct-test-file-name`, `consistent-update-render-object`, `check-for-equals-in-render-object-setters`, `avoid-unnecessary-stateful-widgets`, and the other rules' counts do not rise (prefer-moving-to-variable 3,503, prefer-match-file-name 161, prefer-extracting-callbacks 85, always-remove-listener 13 before this story).
- Given the six packages, when `flutter test` runs in each, then it is green with the same number of tests as before.
- Given each touched package, when `dart format --set-exit-if-changed` runs, then nothing changes.

## Spec Change Log

## Review Triage Log

### 2026-11-20 — Review pass
- verdicts: 25 findings — high 0, medium 0, low 17, false 8, maybe-false 0
- findings:
  - `[low]` `[patch]` (verification-gap) the `_test` rename lets `flutter test integration_test` discover the profiling harness — nothing runs `integration_test` today (Makefile.toml `flutter test` defaults to `test/`); patched the doc comment to say the suffix is only for DCM and the harness runs with `flutter run`, never `flutter test`.
  - `[false]` `[reject]` (intent) the witnesses are not in the diff — they are recorded under this spec's Auto Run Result (dcm, per-package dart analyze, flutter test, dart format).
  - `[low]` `[reject]` (intent) behaviour preservation is checked by tests the diff edits; the slider guard has no observable effect — `.first` equals `[0]` on non-empty lists; the guard is the spec's DCM fix and `zs_slider_test.dart:102-105` still catches dropped updates.
  - `[false]` `[reject]` (intent) the neighbour-comment scan is not shown — the implementer scanned the `2a4e7734` diff and found none to fix (step-03 report).
  - `[low]` `[reject]` (intent) the locals `firstGuide`/`belowFirst`/`aboveFirst` cross into 12.2's rule — they only cover repeats this story's `.first` created; without them the count AC (no rise) breaks.
  - `[false]` `[reject]` (intent) the `// WHY:` line above differs from "same comment" — DCM accepts it (rule docs; `dcm analyze` reports no `prefer-commenting-analyzer-ignores`).
  - `[low]` `[patch]` (intent) the renamed harness still says "Not a test" — same root as the first row; doc comment patched.
  - `[false]` `[reject]` (intent) two ignores use reasons outside the accepted list — the epic routes those to Ralph, and both are deferred-work questions.
  - `[low]` `[reject]` (intent) the spec's `prefer-first` per-folder breakdown adds to 94, not 89 — the fix edits this spec; dcm reports 0 now either way.
  - `[low]` `[patch]` (edge-case) `flutter test integration_test` would run the harness — same root as the first row; doc comment patched.
  - `[low]` `[patch]` (edge-case) the harness doc comment is stale after the rename — patched with the first row.
  - `[low]` `[patch]` (edge-case) `zs_colors.dart`: `selectionText` (states.css:71) sits under the "readable aliases · colors.css" divider — added a "text selection aliases · DS tokens/states.css:71" divider before it.
  - `[false]` `[reject]` (edge-case) `graph_card_render.dart` "interaction state, from the controller" heads non-controller members — the members under it (`_sync`, `_onDropTarget`, `_onHovered`, `_onSelected`, `_onFocused`) are controller listeners; lifecycle methods follow by the sort's fixed order.
  - `[low]` `[patch]` (blind) the rename makes the harness look like a test — same root as the first row; doc comment patched.
  - `[low]` `[patch]` (blind) `deferred-work.md` "The cost of glass" names the old harness path — patched with "renamed `glass_profile_test.dart` in Story 12.1".
  - `[low]` `[reject]` (blind) `.first` next to `[1]`, `[2]` reads worse than slot access — the rule asks for it; list patterns would be a wider rewrite of fixed-slot code for a cosmetic gain.
  - `[false]` `[reject]` (blind) repeated `.first` risks a rise in `prefer-moving-to-variable` — measured: 3,503 before, 3,501 after.
  - `[low]` `[reject]` (blind) the slider's identity guard never fires — true and harmless; it is the spec'd fix for the DCM rule, and a field-wise comparison or an ignore adds code or a question for no behaviour.
  - `[low]` `[reject]` (blind) `_Probe` could be stateless with an element-identity check — changes what the test reads, which the epic leaves to Ralph; added as the alternative in the deferred-work question.
  - `[false]` `[reject]` (blind) dividers in `graph_canvas.dart:1512`, `push_sheet_model.dart:544`, `graph_card_render.dart:428` head the wrong members — `_onMetrics`/`_onScroll` are the build's `NotificationListener` callbacks, `_recheck` dry-runs the `request` (the command), and the card's section holds the controller listeners.
  - `[low]` `[patch]` (blind) `selectionText` under the wrong divider in `zs_colors.dart` — same as the edge-case row; divider added.
  - `[low]` `[defer]` (blind) no rule says how dividers work under `member_ordering`; later stories will strand them again — deferred (frontmatter + deferred-work.md) as a question for Ralph.
  - `[false]` `[reject]` (blind) the seven older ignores are not checked against the epic's accepted reasons — Story 12.1's own scope lists these seven and asks only to add the reason.
  - `[low]` `[patch]` (blind) `sprint-status.yaml` still says `backlog` — updated to `done` at finalize.
  - `[low]` `[reject]` (blind) `epic-12-context.md` hedges the sort and places the rename note under dependencies — a generated cache with no reader harm.

## Verification

**Commands** (repo root `/Users/ralph.bergmann/development/projects/privat/Zanshin` as `$R`; absolute paths, no `cd`):
- `dcm analyze --root-folder=$R $R/app $R/packages/zanshin_ui $R/packages/zanshin_settings $R/packages/zanshin_shell $R/packages/zanshin_shell_macos $R/packages/zanshin_shell_platform_interface` -- expected: none of the six rules above (count rule ids with `grep -oE '^ +[a-z]+(-[a-z]+)+ :'`). The JSON reporter is not on Ralph's license; use the console reporter.
- `dart analyze $R/<package>` for each of the six packages, one at a time -- expected: no "Invalid format", no `member_ordering`, no new finding.
- `flutter test` in `app` and `packages/zanshin_ui` (the packages with code changes; via the Dart MCP `run_tests` tool) -- expected: green, same test count.
- `dart format --set-exit-if-changed` on the touched files -- expected: exit 0.

## Auto Run Result

Status: done. Blocking condition: none.

**Summary.** Scope parts (1) and (2) were already on `main` (commits `2a7e2481`, `2a4e7734`) and are confirmed by their witnesses; nothing was re-run. This run did part (2)'s review step (section dividers the sort stranded) and part (3), the six small DCM rules, which now report zero.

**Files changed.**
- Section dividers moved, deleted or renamed ("build helpers" where `build` moved into the lifecycle block): `app/lib/src/features/graph/{graph_canvas,graph_card_render,graph_minimap,graph_search_controller,graph_search_field,graph_stack_card}.dart`, `app/lib/src/features/projects/{projects_tree,projects_window}.dart`, `app/lib/src/features/settings/settings_view_model.dart`, `app/lib/src/features/sync/push_sheet_model.dart`, `app/test/helpers/fake_projects_environment.dart`, `packages/zanshin_ui/lib/src/design/zs_colors.dart`. `revset_configs_window.dart` was already right. No moved comment pointed at a wrong neighbour.
- `prefer-first`: 89 sites `[0]` → `.first` in `app/lib` (4), `app/widgetbook` (2), `app/test` and `packages/zanshin_ui/test`; three locals (`firstGuide`, `belowFirst`, `aboveFirst`) keep `prefer-moving-to-variable` from rising.
- `prefer-commenting-analyzer-ignores`: a `// WHY:` line above the 7 ignores (`app/lib/main.dart` ×2, the glass harness ×3, `graph_focus_test.dart`, `test_component.dart`).
- `app/integration_test/glass_profile.dart` → `glass_profile_test.dart` (doc comment says the suffix is for DCM and it runs with `flutter run`); `docs/perf/glass-profile-2026-11-02.md` and the deferred-work glass entry name the new file.
- `packages/zanshin_ui/lib/src/controls/zs_slider.dart`: identity early return in `set config`.
- `app/lib/src/features/graph/graph_viewport.dart`: reasoned `// ignore: consistent-update-render-object` (the child manager has no setter).
- `packages/zanshin_ui/test/materials/zs_glass_test.dart`: reasoned `// ignore: avoid-unnecessary-stateful-widgets` on `_Probe` (a test reads its `State`).
- `_bmad-output/implementation-artifacts/deferred-work.md`: "Surfaced in Story 12.1" — two ignore-reason questions for Ralph and the divider rule.
- `_bmad-output/implementation-artifacts/epic-12-context.md`: compiled epic context (new).

**Review.** 25 findings: 9 patch rows (4 root causes: harness doc comment, deferred-work harness path, `zs_colors` divider, sprint-status), 1 deferred (divider rule), 15 rejected (8 false, 7 low not worth it) — reasons in the Review Triage Log. Patched counts by verdict: high 0, medium 0, low 4 entries. Follow-up review recommended: false.

**Verification (targeted checks; full gate not run per the loop's gate rule).**
- `dcm analyze` over the six packages: none of the six owned rules; `prefer-moving-to-variable` 3,503 → 3,501, `prefer-match-file-name` 161, `prefer-extracting-callbacks` 85, `always-remove-listener` 13 (unchanged).
- `dart analyze`, one package at a time: no "Invalid format", no `member_ordering`; plugin findings unchanged (app 667, zanshin_ui 173, zanshin_shell 1, the other three 0).
- `cargo make test-app` (the app's `flutter test` with the pinned environment): 2,678 tests, all passed. A plain `flutter test` in `app` fails 7 tests on the unpinned jj/git config, as before.
- `flutter test` in `packages/zanshin_ui` (Dart MCP `run_tests`): 488 passed. `zanshin_settings`, `zanshin_shell`, `zanshin_shell_macos`, `zanshin_shell_platform_interface` have no code change and were not run.
- `dart format --set-exit-if-changed` on `app`, `packages/zanshin_ui`: exit 0.

**Residual risks.** No Marionette check: nothing visible changed (comments, four `.first` swaps, an identity guard). Two ignores wait on Ralph's answer (deferred-work.md).
