---
title: 'Story 13.5 — Files named after their first type — `prefer_match_file_name` [lint]'
type: 'refactor'
created: '2026-11-29'
status: 'blocked'
baseline_revision: '1ae7ba1757d4f13703bda32dfb634984fa8ebb0e'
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

**Problem:** `dart analyze` (repo root, 2026-11-29, after 13.4) reports 43 `prefer_match_file_name` findings: 42 in `zanshin_core` (31 in `lib/src/ffi`, 6 in `lib/src/worker`, 3 in `lib/src/graph_layout`, `revset_text.dart`, `environment/login_shell.dart`) and `app/lib/main.dart` (`MainComponent`). The rule wants a file named after its first public class, enum, mixin, named extension or extension type (case and `_` ignored; typedefs and functions do not count). Since decision 13.a the `*-analyze` gate steps fail on every finding.

**Approach:** Per file, as the story's Scope says: when the file already holds the type its name names (a plural name counts for its singular type), move that type to the top of the file and, for a plural name, rename the file to the singular; otherwise rename the file after the file's main type (the model its verbs return) and move that type to the top if it is not first. Imports, exports, generated inject code, docs and comments that name a moved file follow it. `app/lib/main.dart` goes into the rule's `exclude` list with a WHY comment.

## Boundaries & Constraints

**Always:**
- Use exactly the mapping in the Code Map (old file → new file, type that comes first). Moving a type means cutting the whole declaration with its doc comment and pasting it as the first type declaration of the file (after imports, file-level comments and the top-level constants already there); nothing inside it changes.
- Rename with `git mv` so history follows.
- No change of behaviour and no public API change: `package:zanshin_core/zanshin_core.dart` exports the same names (only the `src/` paths change). Test counts stay the same (zanshin_core 1225, app 2960).
- Update every reference to a renamed path: `import`/`export` directives in `packages/zanshin_core/lib`, `packages/zanshin_core/test`, the barrel `lib/zanshin_core.dart`; comments in `packages/zanshin_core` that name an old file (`mutate.dart`'s model → `mutation_result.dart`'s model); `docs/ffi-abi.md`, `docs/graph-layout.md`, `docs/rust-error-codes.md`, `_bmad-output/project-context.md` (one `isolate.dart` mention). A doc line number that pointed into a moved file is updated to the type's new line or dropped to the bare path.
- Regenerate inject code in `app` (`dart run build_runner build --delete-conflicting-outputs`): `app/lib/main.inject.dart` and `app/test/helpers/test_component.inject.dart` import `src/ffi/config.dart`, `src/ffi/op_log.dart` and `src/worker/isolate.dart`. Commit what it generates.
- `analysis_options.yaml` (root): add `app/lib/main.dart` to `extra_lints` → `prefer_match_file_name` → `exclude`, and extend the WHY comment above it (main.dart holds the app's entry point and its `@Component`; Flutter needs that file name).
- `dart format` the touched Dart files.

**Never:** Rename a type, a function or a test file (test files are outside the rule; `test/ffi/push_test.dart` keeps its name). Split a file or move a type to another file. Touch other rules' findings or add a finding of any rule. Add an `// ignore:`. Edit `spikes/` or `_bmad-output/implementation-artifacts/` history (old specs keep old paths). Change `analysis_options.yaml` beyond the one `exclude` entry and its comment.

</intent-contract>

## Code Map

Rule: `../lints/lib/src/rules/prefer_match_file_name.dart` (first public type declaration, else first private one without `_`; `ClassTypeAlias` counts; typedefs do not by default). Findings list: `dart analyze 2>&1 | grep prefer_match_file_name` from the repo root.

Mapping, all under `packages/zanshin_core/lib/src/` (`=` keeps the file name; "first" = the type to move to the top; "(already first)" = rename only):

- `environment/login_shell.dart` → `environment/login_shell_environment_result.dart`, first `LoginShellEnvironmentResult` (the exported result; `LoginShellRead` family follows).
- `ffi/bookmarks.dart` → `ffi/bookmark.dart`, first `Bookmark`.
- `ffi/change.dart` =, first `Change`.
- `ffi/commit_contents.dart` → `ffi/commit_content.dart` (already first).
- `ffi/commit_views.dart` → `ffi/show_entry.dart`, first `ShowEntry`.
- `ffi/config.dart` → `ffi/config_entry.dart`, first `ConfigEntry`.
- `ffi/diff.dart` =, first `Diff`.
- `ffi/drop_actions.dart` =, first `DropActions`.
- `ffi/events.dart` → `ffi/zanshin_raw_event.dart` (already first).
- `ffi/fetch.dart` → `ffi/git_fetch_result.dart`, first `GitFetchResult`.
- `ffi/file.dart` → `ffi/file_entry.dart`, first `FileEntry`.
- `ffi/file_ops.dart` → `ffi/track_result.dart`, first `TrackResult`.
- `ffi/git.dart` → `ffi/git_import_result.dart`, first `GitImportResult`.
- `ffi/graph.dart` → `ffi/graph_topology_view.dart`, first `GraphTopologyView`.
- `ffi/metaedit_duplicate_fix.dart` → `ffi/fix_result.dart`, first `FixResult`.
- `ffi/movement.dart` → `ffi/movement_targets.dart`, first `MovementTargets`.
- `ffi/mutate.dart` → `ffi/mutation_result.dart` (already first).
- `ffi/op_log.dart` → `ffi/operation.dart`, first `Operation`.
- `ffi/precondition.dart` =, first `Precondition`.
- `ffi/push.dart` → `ffi/git_push_result.dart`, first `GitPushResult`.
- `ffi/rebase.dart` → `ffi/arrange_action.dart` (already first).
- `ffi/remotes.dart` → `ffi/remote.dart` (already first).
- `ffi/repo.dart` → `ffi/object_hash.dart` (its only type).
- `ffi/repo_detect.dart` → `ffi/repo_detect_result.dart`, first `RepoDetectResult`.
- `ffi/resolve.dart` → `ffi/resolve_list.dart`, first `ResolveList`.
- `ffi/revset_search.dart` → `ffi/found_changes.dart`, first `FoundChanges`.
- `ffi/select_tree.dart` → `ffi/selected_tree.dart`, first `SelectedTree`.
- `ffi/squash_split.dart` → `ffi/squash_plan.dart` (already first).
- `ffi/status.dart` → `ffi/working_copy_status.dart` (already first).
- `ffi/tags.dart` → `ffi/tag.dart`, first `Tag`.
- `ffi/warning.dart` → `ffi/zanshin_warning.dart` (already first).
- `ffi/workspace.dart` → `ffi/workspace_entry.dart`, first `WorkspaceEntry`.
- `graph_layout/layout_request.dart` → `graph_layout/layout_mode.dart` (already first).
- `graph_layout/router.dart` → `graph_layout/route_geometry.dart`, first `RouteGeometry`.
- `graph_layout/stacks.dart` → `graph_layout/stack_layout.dart` (already first).
- `revset_text.dart` → `revset_text_pattern.dart` (already first).
- `worker/commands.dart` → `worker/worker_command.dart`; `worker/correlation.dart` → `worker/command_correlator.dart`; `worker/events.dart` → `worker/repo_event.dart`; `worker/handle.dart` → `worker/repo_handle.dart`; `worker/isolate.dart` → `worker/zanshin_worker.dart`; `worker/responses.dart` → `worker/worker_response.dart` (all already first).

Reference sites (found 2026-11-29): `packages/zanshin_core/lib/zanshin_core.dart` (barrel), relative/package imports across `packages/zanshin_core/lib` and `test/**`, `app/lib/main.inject.dart:19-22`, `app/test/helpers/test_component.inject.dart:92-95` (generated), `docs/ffi-abi.md` (lines ~387, 1016, 1096, 1116, 1123, 1403, 1684, 1695, 1749, 1794, 1834, 2274, 2653-2749), `docs/graph-layout.md:1719,1813`, `docs/rust-error-codes.md:209,245`, `_bmad-output/project-context.md:797`. No Rust crate, xtask rule or gate path names these files. `app/lib/main.dart:106` `MainComponent` → exclude. Root `analysis_options.yaml:79-86` holds the rule's `exclude` list.

## Tasks & Acceptance

**Execution:**
- Before editing -- record the baseline: 632 issues (avoid_long_functions 261, avoid_high_cognitive_complexity 224, avoid_high_cyclomatic_complexity 104, prefer_match_file_name 43).
- `packages/zanshin_core/lib/src/**` -- `git mv` each file in the mapping, move the named type to the top where the mapping says, update every import/export and comment naming an old file in `lib/` and `test/`.
- `packages/zanshin_core/lib/zanshin_core.dart` -- point each export at its new path, same `show` lists.
- `analysis_options.yaml` -- add `app/lib/main.dart` to the rule's `exclude`, WHY comment extended.
- `app` -- regenerate inject code; commit the two `.inject.dart` files.
- `docs/ffi-abi.md`, `docs/graph-layout.md`, `docs/rust-error-codes.md`, `_bmad-output/project-context.md` -- old paths → new paths.
- `dart format` on `packages/zanshin_core` and the regenerated files.

**Acceptance Criteria:**
- Given the seven packages after the change, when `dart analyze` runs from the repo root, then it lists no `prefer_match_file_name` and the total drops by exactly 43 (632 → 589) with the three size rules unchanged.
- Given `zanshin_core` and `app`, when `dart test` / `flutter test` run, then they pass with 1225 and 2960 tests.
- Given `package:zanshin_core/zanshin_core.dart`, when compared with the baseline, then it exports the same names.
- Given the repo outside `spikes/` and `_bmad-output/implementation-artifacts/`, when searched for an old path in the mapping, then nothing names it.
- Given the changed files, when `dart format --set-exit-if-changed packages/zanshin_core app/lib/main.inject.dart app/test/helpers/test_component.inject.dart` runs, then nothing changes.

## Spec Change Log

## Review Triage Log

### 2026-11-29 — Review pass
- verdicts: 19 findings — high 0, medium 0, low 13, false 6, maybe-false 0
- attempted change saved before the revert: [spec-13-5-attempt-1.patch](spec-13-5-attempt-1.patch) (`git apply` on `1ae7ba17` applies it cleanly; 163 files, 38 renames)
- findings:
  - `[low]` `[intent_gap]` (verification-gap, other) `spikes/graph-layout-lab` imports `package:zanshin_core/src/graph_layout/{layout_request,router,stacks}.dart` in 8 places; the lab compiles at baseline (`dart compile kernel spikes/graph-layout-lab/bin/lab_check.dart`, exit 0) and the renames break it — the story says imports that name a moved file follow it, but this spec's intent-contract forbids editing `spikes/`; the read-only contract holds the root cause.
  - `[low]` `[intent_gap]` (blind) the "no old path" criterion fails: `_bmad-output/planning-artifacts/epics.md` names old paths 33 times (some in open stories, e.g. `worker/handle.dart:982`), two research reports 3 times — grouped with the spike row's question (which docs follow a moved file); moot under intent_gap.
  - `[low]` `[intent_gap]` (edge) same claim as the row above (planning artifacts still name old paths) — same group.
  - `[low]` `[intent_gap]` (blind) open entries in `deferred-work.md` (39 hits, e.g. `worker/isolate.dart`, `ffi/mutate.dart:167-211`) point at dead paths — same group.
  - `[low]` `[intent_gap]` (intent) the repo-wide old-path criterion is not shown by the diff — same group.
  - `[low]` `[reject]` (blind) the Code Map's reference list leaves out `packages/zanshin_core/benchmark/` — the diff did update the five benchmark files; the fix is editing this spec.
  - `[low]` `[intent_gap]` (blind) section dividers now label the wrong content (`git_fetch_result.dart` empty `// ── Dart model ──` header, `GitFetchResult`/`DropActions` above `// ── Arguments ──`, `ShowEntry`/`Bookmark` under the adapter heading) — real; a direct correction, moot under intent_gap; the re-run must place a moved type under its siblings' heading.
  - `[low]` `[intent_gap]` (blind) `router.dart → route_geometry.dart` moves a ~170-line block against the Design Note's own "keep the first type" case and reverses the class → geometry stage order of `docs/graph-layout.md` §14 — real; moot; `route_classes.dart` (already first) is the smaller move.
  - `[low]` `[intent_gap]` (blind) several new names misdescribe the file (`object_hash.dart` holds the open/init/clone adapters, `arrange_action.dart` holds rebase/parallelize/simplify-parents, `fix_result.dart` holds metaedit/duplicate) — real; the readable alternative (an `exclude` for `lib/src/ffi/**`, or splitting) is outside the story's two options, so it is a question for Ralph.
  - `[low]` `[intent_gap]` (intent) the diff takes the rename-heavy reading (38 of 42 renamed) where the motivation suggests moving first — same root as the row above.
  - `[low]` `[reject]` (blind) test files keep their old names and the spec's reason ("they name the verb they test") is wrong for several — test files are outside the rule and the story's "tests that name a moved file follow it" reads as references, like imports and docs; the reason's wording is a spec edit.
  - `[low]` `[reject]` (intent) test file names do not follow the new source names — as the row above.
  - `[low]` `[intent_gap]` (blind) the `analysis_options.yaml` WHY comment explains the file name, not why `MainComponent` stays in `main.dart` — real; moot; the reason is that moving the component to another file is a non-goal and `main.inject.dart` is generated next to it.
  - `[false]` `[reject]` (blind) wrapped comments now run to 82–89 columns — the formatter's `page_width` is 120 (`analysis_options.yaml:4`); no lint or format check fails, the paragraphs stay readable.
  - `[false]` `[reject]` (blind) the verification steps lack a barrel-name command and the format paths differ — the edge layer compared the barrel (214 names, identical); the format run covered `packages/zanshin_core app/lib app/test`, a superset; any fix edits this spec.
  - `[false]` `[reject]` (blind) no `.git-blame-ignore-revs` entry — the repo has no such file and no convention for one; adding it is new infrastructure, not a defect of this change.
  - `[false]` `[reject]` (blind) the spec says cut-and-paste the type while the change moved the other types down in five files — the resulting files are identical either way (sorted-line comparison per file, only path comments differ).
  - `[false]` `[reject]` (intent) the witnesses are not recorded — they were run and are recorded under Auto Run Result (analyze 589, core 1225 green, app 2960 green, format clean, old-path search clean).
  - `[false]` `[reject]` (intent) the barrel's `show` lists were not all compared — the edge layer compared them: the same 214 names before and after.

## Design Notes

**Choosing the name.** The ffi files hold one jj noun each (adapters, models, decoders), so most have no type named after the noun. Splitting is a non-goal, so each takes the name of the model its verbs return (`git.dart` → `git_import_result.dart`, `push.dart` → `git_push_result.dart`, `op_log.dart` → `operation.dart`), keeping the noun in the name where the type carries it. Where no returned model is central (`rebase.dart`, `revset_text.dart`, `layout_request.dart`, `repo.dart`) the file keeps its current first type and only changes its name, the smallest move. Test files keep their names: they name the verb they test and are outside the rule.

## Verification

**Commands** (repo root `/Users/ralph.bergmann/development/projects/privat/Zanshin`; the story loop's gate rule: no `cargo make test`/`test-full`/`coverage`):
- `dart analyze` -- expected: 589 issues, no `prefer_match_file_name`.
- `cargo make --allow-private test-core-analyze` and `test-dart-analyze` -- expected: red on the size rules only (until 13.11), no `prefer_match_file_name`.
- `dart test` in `packages/zanshin_core` -- expected: green, 1225 tests.
- `flutter test` in `app` -- expected: green, 2960 tests.
- `dart format --set-exit-if-changed packages/zanshin_core app/lib app/test` -- expected: no change.
- `rg` for the old paths outside `spikes/` and `_bmad-output/implementation-artifacts/` -- expected: no hit.

## Auto Run Result

Status: blocked
Blocking condition: intent gap — this spec's intent-contract forbids editing `spikes/`, but the story says imports that name a moved file follow it, and the renames break `spikes/graph-layout-lab` (it compiles at baseline). The intent-contract is read-only during the run, so the questions below need Ralph before a re-run.

**Questions for Ralph (each with a proposal):**
1. **Spikes.** May the story update the 8 `package:zanshin_core/src/graph_layout/...` imports in `spikes/graph-layout-lab` (`lib/engine.dart`, `lib/scene.dart`, `lib/metrics.dart`, `lib/lines.dart`, `bin/lab_check.dart`, `bin/lab_layout.dart`, `bin/lab_metrics.dart`) and the spike prose that names a current product path (`graph-layout-lab/README.md:548`, `graph-layout-ab/README.md:92,660`, `graph-layout-ab/tools/router-oracle.mjs:8`, `graph-layout-ab/dart/lib/src/stacks.dart:11`)? Proposal: yes; `path@commit` references (`structural-diff-probe/README.md`) stay, they name a file at a past commit.
2. **Planning docs and the backlog.** Should old paths follow the renames in `_bmad-output/planning-artifacts/epics.md` (33 hits, some in open stories, e.g. `worker/handle.dart:982`), the two research reports (3 hits) and the open entries of `deferred-work.md` (39 hits)? Proposal: epics.md and deferred-work.md yes, dropping `:line` suffixes that no longer point at the same code; the dated research reports stay.
3. **Naming.** The attempt renamed 38 of the 42 files after their main model, because most ffi files hold one jj noun and no type named after it. Some names now misdescribe the file: `repo.dart` → `object_hash.dart` holds the open/init/clone adapters, `rebase.dart` → `arrange_action.dart` holds rebase/parallelize/simplify-parents, `metaedit_duplicate_fix.dart` → `fix_result.dart`. Alternatives: (a) keep the model names; (b) add `packages/zanshin_core/lib/src/ffi/**` to the rule's `exclude` with a WHY comment (one noun per file, no type named after it), which keeps 31 noun names and leaves 11 files to fix. Proposal: (a), with `router.dart` → `route_classes.dart` (already first, keeps the class → geometry order of `docs/graph-layout.md` §14) instead of `route_geometry.dart`.

**Attempt (reverted, saved).** [spec-13-5-attempt-1.patch](spec-13-5-attempt-1.patch) holds the whole change against `1ae7ba17` and applies cleanly with `git apply`: 38 `git mv` renames per the Code Map, 24 pure type moves (only path comments differ per file), imports and the barrel re-pointed (same 214 exported names), `directives_ordering` fixed, comments and four test group labels renamed, inject code regenerated (`main.inject.dart`, `test_component.inject.dart`), `app/lib/main.dart` in the rule's `exclude`, `docs/ffi-abi.md`, `docs/graph-layout.md`, `docs/rust-error-codes.md`, `project-context.md` updated. A re-run should start from it and add: the spike and planning updates Ralph allows, section dividers moved with their types (`git_fetch_result.dart`, `drop_actions.dart`, `show_entry.dart`, `bookmark.dart`), the router choice, and a WHY comment that says `MainComponent` stays in `main.dart` because moving it to another file is a non-goal.

**Verification of the attempt (targeted, per the loop's gate rule; no full gate):**
- `dart analyze` (repo root): 589 issues (632 before), no `prefer_match_file_name`; size rules unchanged (261 / 224 / 104).
- `cargo make --allow-private test-core-analyze`, `test-dart-analyze` (implementer): size-rule findings only.
- `cargo make --allow-private test-core`: 1225 tests, all passed (run twice: implementer and lead).
- `cargo make test-app` (implementer): 2960 tests, all passed.
- `dart format --set-exit-if-changed packages/zanshin_core app/lib app/test`: no change.
- Old-path search outside `spikes/` and `_bmad-output/`: no hit. `dart compile kernel spikes/graph-layout-lab/bin/lab_check.dart` at baseline: exit 0 (the attempt breaks it).

The working tree is back at `1ae7ba17` apart from this spec and the patch.
