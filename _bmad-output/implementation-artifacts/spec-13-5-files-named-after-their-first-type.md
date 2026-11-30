---
title: 'Story 13.5 — Files named after their first type — `prefer_match_file_name` [lint]'
type: 'refactor'
created: '2026-11-29'
status: 'done'
baseline_revision: '58ce0dcf5e8ce37d9be0ffe5b62048a12036c90e'
review_loop_iteration: 1
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-13-context.md'
  - '{project-root}/_bmad-output/project-context.md'
warnings: ['oversized']
deferred:
  - summary: >-
      project-context.md still says a lint finding is ignored only by an `// ignore:` with a comment
      or a folder `exclude`, and that every file outside the excluded folders is named after its
      first type; Story 13.5 adds a single-file `exclude` (`app/lib/main.dart`) and 12 file-level
      `ignore_for_file` headers for adapter files.
    evidence: |-
      `_bmad-output/project-context.md:125-136` (the `prefer_match_file_name` and "Ignoring a finding
      is the exception" paragraphs) describe neither case; a later agent reading the canonical rules
      may treat the 12 headers as violations and remove them. The fix edits an agent-context file.
    location: >-
      _bmad-output/project-context.md:125-136
    severity: medium
    resolved: >-
      2026-11-30 — fixed (commit 1aa50371): project-context.md names the `app/lib/main.dart` exclude and the
      file-level ignore with a WHY comment for a file that mainly holds functions.
  - summary: >-
      Nothing in the gate compiles `spikes/graph-layout-lab` against the current `zanshin_core`,
      so a rename of a `graph_layout` file it imports breaks the lab silently.
    evidence: |-
      `crates/xtask/src/tasks/gate_plan.rs:154` maps `spikes/` to `Need::Nothing` and the root
      `analysis_options.yaml:15` excludes `spikes/**`; Story 13.5 re-pointed the lab's imports and
      checked them only with a manual `dart compile kernel spikes/graph-layout-lab/bin/lab_check.dart`.
    location: >-
      spikes/graph-layout-lab/bin/lab_check.dart
    severity: low
    resolved: >-
      2026-11-30 — no longer applies (commit 934feec5): Ralph removed the spikes; the lab is in the git history.
---

<intent-contract>

## Intent

**Problem:** `dart analyze` (repo root, 2026-11-29, after 13.4) reports 43 `prefer_match_file_name` findings: 42 in `zanshin_core` (31 in `lib/src/ffi`, 6 in `lib/src/worker`, 3 in `lib/src/graph_layout`, `revset_text.dart`, `environment/login_shell.dart`) and `app/lib/main.dart` (`MainComponent`). The rule wants a file named after its first public class, enum, mixin, named extension or extension type (case and `_` ignored; typedefs and functions do not count). Since decision 13.a the `*-analyze` gate steps fail on every finding.

**Approach:** Per file, one of three moves (Ralph, 2026-11-29, decision 3): (a) the file already holds the type its name names → move that type to the top; (b) the file's types form one family around one type, so that type's name describes the file → rename the file after it (moving it to the top if needed); (c) the file is mainly functions (adapters for several verbs) and its first type is incidental → keep the current, descriptive name and add a file-level `// ignore_for_file: extra_lints/prefer_match_file_name` with a WHY comment that says why. `app/lib/main.dart` goes into the rule's `exclude` list. Imports, exports, generated inject code, docs, spikes and planning docs that name a renamed file follow it.

## Boundaries & Constraints

**Always:**
- Use exactly the mapping in the Code Map. Moving a type means cutting the whole declaration with its doc comment and pasting it as the first type declaration of the file (after imports, file-level comments and the top-level constants already there); nothing inside it changes. The section divider that heads the moved type (`// ── Dart model ──` and the like) moves with it, so each divider still heads the declarations it names.
- Rename with `git mv` so history follows.
- No change of behaviour and no public API change: `package:zanshin_core/zanshin_core.dart` exports the same names (only the `src/` paths change). Test counts stay the same (zanshin_core 1225, app 2960).
- Update every reference to a renamed path: `import`/`export` directives in `packages/zanshin_core/{lib,test,benchmark}` and the barrel; comments in `packages/zanshin_core` that name a renamed file; `docs/ffi-abi.md`, `docs/graph-layout.md`, `docs/rust-error-codes.md`, `_bmad-output/project-context.md`. A doc line number that pointed into a file whose types moved is updated to the type's new line or dropped to the bare path.
- Spikes (decision 1): update the `package:zanshin_core/src/graph_layout/...` imports in `spikes/graph-layout-lab` and the spike prose that names a current product path, so `dart compile kernel spikes/graph-layout-lab/bin/lab_check.dart` succeeds as at baseline. Other spikes only as far as a rename breaks them.
- Planning docs (decision 2): renamed paths follow in `_bmad-output/planning-artifacts/epics.md` and in the open (not struck) entries of `_bmad-output/implementation-artifacts/deferred-work.md`.
- Regenerate inject code in `app` (`dart run build_runner build --delete-conflicting-outputs`) and commit what it generates.
- `analysis_options.yaml` (root): `app/lib/main.dart` in `extra_lints` → `prefer_match_file_name` → `exclude`; the WHY comment says `MainComponent` stays in `main.dart` because moving the component to another file is a non-goal and `main.inject.dart` is generated next to it.
- Each kept file's WHY comment sits directly above its `ignore_for_file` line and names the verbs the file adapts and why its first type does not describe it.
- `dart format` the touched Dart files.

**Never:** Rename a type, a function or a test file (test files are outside the rule). Split a file or move a type to another file. Touch other rules' findings or add a finding of any rule. Add an `// ignore:` or `ignore_for_file` beyond the 12 kept files in the Code Map. Edit dated `path@commit` references in spikes, the two dated research reports in `_bmad-output/planning-artifacts/`, struck `deferred-work.md` entries, or other `_bmad-output/implementation-artifacts/` history (old specs keep old paths). Change `analysis_options.yaml` beyond the one `exclude` entry and its comment.

</intent-contract>

## Code Map

Rule: `../lints/lib/src/rules/prefer_match_file_name.dart` (first public type declaration, else first private one without `_`; `ClassTypeAlias` counts; typedefs do not). Findings list: `dart analyze 2>&1 | grep prefer_match_file_name` from the repo root.

**Starting state** (as run; both attempt patches are deleted in the story's commit, which holds the result). The re-derivation started by applying `spec-13-5-attempt-2.patch` against `58ce0dcf` with `git apply --index` (it applied cleanly). It holds the first review pass's whole change: the mapping below implemented, kept files with their headers, dividers, inject code, docs, spikes and planning docs. Then make only the corrections listed under **Corrections after review pass 1**, and delete both `spec-13-5-attempt-1.patch` and `spec-13-5-attempt-2.patch` (the first is the blocked run's attempt against `1ae7ba17`, superseded). `1ae7ba17` and `58ce0dcf` have the same code; baseline content of any file is `git show 58ce0dcf:<path>`.

**Corrections after review pass 1** (on top of attempt-2):
- `_bmad-output/implementation-artifacts/deferred-work.md`: an entry is its headline bullet plus every sub-bullet under it, so a struck headline (`- ~~**…**~~`) makes the whole entry struck. Undo attempt-2's edits inside struck entries — the sub-bullets under the headlines at :633, :1098, :1459, :1502, :1652, :2031, :2612, :2645, :2751, :2924 (baseline text back). Keep its edits in open entries (:151, :482, :509, :544, :548, :629, :703, :2606, :3109).
- Planning docs: a bare file name (no directory) that refers to a renamed `zanshin_core` file follows its rename too, in `epics.md` and in open `deferred-work.md` entries (e.g. `epics.md` `handle.dart:183`, `handle.dart:690`, `isolate.dart:1699-1708`, `graph.dart:406`, `stacks.dart`, `router.dart`, `events.dart:17-33`; the open decode-twin entry's "`status.dart` / `bookmarks.dart` / `remotes.dart`"). Decide `events.dart` by context (`RepoEvent`/`OpHeadsChangedEvent` → `repo_event.dart`; raw FFI events → `zanshin_raw_event.dart`). A bare name that refers to an old `app/lib/src/...` file (e.g. `epics.md` :2708-2738 `commands.dart`, `correlation.dart`), to a kept (c) file, or to a file outside `zanshin_core` stays.
- Planning docs `:line` suffixes: drop the suffix of every reference into a file whose types moved — renamed (b) files and the four (a) files alike (e.g. `epics.md` `drop_actions.dart:281`). Other suffixes stay as written.
- `packages/zanshin_core/lib/src/ffi/revset_search.dart` WHY comment: `RevsetErrorKind` is the kind of the shared `RevsetErrorDetail` that every refused revset carries, not "a part of a count's error"; say so.

Mapping, all under `packages/zanshin_core/lib/src/`:

**(a) Type moves, name kept (4):** `ffi/change.dart` (first `Change`), `ffi/diff.dart` (`Diff`), `ffi/drop_actions.dart` (`DropActions`), `ffi/precondition.dart` (`Precondition`). The attempt's content stands, except the dividers.

**(b) Renames (26)** — "first X" = the type moved to the top; "(already first)" = rename only. The attempt's content stands except `router.dart` and the dividers:
- `environment/login_shell.dart` → `login_shell_environment_result.dart`, first `LoginShellEnvironmentResult` (what `adoptLoginShellEnvironment` returns; the `LoginShellRead` family follows).
- `ffi/bookmarks.dart` → `bookmark.dart`, first `Bookmark`; `ffi/commit_contents.dart` → `commit_content.dart` (already first); `ffi/events.dart` → `zanshin_raw_event.dart` (already first); `ffi/fetch.dart` → `git_fetch_result.dart`, first `GitFetchResult`; `ffi/graph.dart` → `graph_topology_view.dart`, first `GraphTopologyView`; `ffi/movement.dart` → `movement_targets.dart`, first `MovementTargets`; `ffi/mutate.dart` → `mutation_result.dart` (already first); `ffi/op_log.dart` → `operation.dart`, first `Operation`; `ffi/push.dart` → `git_push_result.dart`, first `GitPushResult`; `ffi/remotes.dart` → `remote.dart` (already first); `ffi/repo_detect.dart` → `repo_detect_result.dart`, first `RepoDetectResult`; `ffi/resolve.dart` → `resolve_list.dart`, first `ResolveList`; `ffi/select_tree.dart` → `selected_tree.dart`, first `SelectedTree`; `ffi/status.dart` → `working_copy_status.dart` (already first); `ffi/tags.dart` → `tag.dart`, first `Tag`; `ffi/warning.dart` → `zanshin_warning.dart` (already first).
- `graph_layout/layout_request.dart` → `layout_mode.dart` (already first); `graph_layout/router.dart` → `route_classes.dart` (already first; replaces the attempt's `route_geometry.dart`, keeping the class → geometry order of `docs/graph-layout.md` §14 — restore the baseline `router.dart` content); `graph_layout/stacks.dart` → `stack_layout.dart` (already first).
- `worker/commands.dart` → `worker_command.dart`; `worker/correlation.dart` → `command_correlator.dart`; `worker/events.dart` → `repo_event.dart`; `worker/handle.dart` → `repo_handle.dart`; `worker/isolate.dart` → `zanshin_worker.dart`; `worker/responses.dart` → `worker_response.dart` (all already first).

**(c) Kept with `ignore_for_file` (12)** — undo the attempt's rename and type move (baseline content at the old path), keep the attempt's import updates for renamed siblings (`responses.dart`, `mutate.dart`, `warning.dart`, `op_log.dart`, `status.dart`, `select_tree.dart`), and re-point every reference the attempt moved to the new name back to the old path (barrel, imports, tests, benchmark, docs, inject code). Reason per file (the WHY comment states it, naming the type that is first in baseline order — e.g. `ConfigScope`, `FileType`, `UntrackedReason` — where that differs from the attempt's type named below):
- `ffi/repo.dart` (attempt: `object_hash.dart`) — open/init/clone/close/detect/convert adapters and the network token; `ObjectHash` is only the hash-kind argument of init.
- `ffi/rebase.dart` (attempt: `arrange_action.dart`) — rebase/parallelize/arrange/simplify-parents adapters; `ArrangeAction` is only the arrange verb's argument.
- `ffi/config.dart` (attempt: `config_entry.dart`) — list/get/path/set/unset/file read/write/gc adapters with a result each; `ConfigEntry` is only the list row.
- `ffi/file.dart` (attempt: `file_entry.dart`) — list/show/annotate/search adapters; `FileEntry` is only the list row.
- `ffi/file_ops.dart` (attempt: `track_result.dart`) — track/untrack/chmod/edit/delete adapters; `TrackResult` answers only track.
- `ffi/git.dart` (attempt: `git_import_result.dart`) — import/export/remote add/remove/rename/set-url/colocation adapters; `GitImportResult` answers only import.
- `ffi/metaedit_duplicate_fix.dart` (attempt: `fix_result.dart`) — metaedit/duplicate/fix adapters; `FixResult` answers only fix.
- `ffi/commit_views.dart` (attempt: `show_entry.dart`) — show/evolog/interdiff adapters; `ShowEntry` is only the show view.
- `ffi/squash_split.dart` (attempt: `squash_plan.dart`) — squash/squash-plan/split adapters; `SquashPlan` answers only the plan query.
- `ffi/revset_search.dart` (attempt: `found_changes.dart`) — revset counts and change search; `FoundChanges` answers only the search.
- `ffi/workspace.dart` (attempt: `workspace_entry.dart`) — list/root/add/update-stale/forget/rename/remove adapters; `WorkspaceEntry` is only the list row.
- `revset_text.dart` (attempt: `revset_text_pattern.dart`) — revset text builders (`authorRevset`, `descriptionRevset`, …); `RevsetTextPattern` is only the match-mode argument of some of them.

**Dividers.** The attempt left wrong headings in `git_fetch_result.dart` (empty `// ── Dart model ──` at :180, `GitFetchResult` above `// ── Arguments ──`), `drop_actions.dart` (`DropActions` above `// ── Arguments ──`) and `bookmark.dart` (`Bookmark` under `// ── FFI adapter ──`). Check every (a)/(b) file with a moved type the same way.

**Reference sites.** Barrel `packages/zanshin_core/lib/zanshin_core.dart`; imports in `packages/zanshin_core/{lib,test,benchmark}`; `app/lib/main.inject.dart`, `app/test/helpers/test_component.inject.dart` (generated); `docs/ffi-abi.md`, `docs/graph-layout.md`, `docs/rust-error-codes.md`, `_bmad-output/project-context.md`. Spikes: imports in `spikes/graph-layout-lab/{lib/engine.dart,lib/scene.dart,lib/metrics.dart,lib/lines.dart,bin/lab_check.dart,bin/lab_layout.dart,bin/lab_metrics.dart}` (`layout_request`, `router`, `stacks`); prose `spikes/graph-layout-lab/README.md:548`, `spikes/graph-layout-ab/README.md:92,660`, `spikes/graph-layout-ab/tools/router-oracle.mjs:8`, `spikes/graph-layout-ab/dart/lib/src/stacks.dart:11` (only the product path in the comment; the spike's own file keeps its name). Planning: `epics.md` names renamed paths ~30 times (`worker/isolate.dart`, `worker/handle.dart`, `ffi/graph.dart`, `graph_layout/router.dart`, …); `deferred-work.md` open entries (e.g. :151, :509, :544, :548, :629, :704, :3110). In planning docs, rewrite the `dir/file.dart` path forms (with or without the `packages/zanshin_core/lib/src/` prefix) and bare file names per **Corrections after review pass 1**. `app/lib/src/worker/isolate.dart` in `deferred-work.md` is an older app path, not a mapped one — leave it. Root `analysis_options.yaml:79-86` holds the rule's `exclude` list and its WHY comment.

## Tasks & Acceptance

**Execution:**
- `packages/zanshin_core/lib/src/**` -- correct the attempt to the mapping: revert the 12 kept files to their old paths and baseline order with the `ignore_for_file` + WHY, `route_geometry.dart` → `route_classes.dart` from baseline `router.dart`, dividers fixed.
- `packages/zanshin_core/{lib,test,benchmark}`, barrel -- re-point every reference to the final paths; fix `directives_ordering`.
- `analysis_options.yaml` -- reword the WHY comment for the `main.dart` exclude.
- `app` -- regenerate inject code; commit the two `.inject.dart` files.
- `docs/*.md`, `_bmad-output/project-context.md` -- paths follow the final mapping; kept files back to their baseline text and line numbers.
- `spikes/graph-layout-lab`, `spikes/graph-layout-ab` -- imports and prose per the Code Map.
- `_bmad-output/planning-artifacts/epics.md`, `_bmad-output/implementation-artifacts/deferred-work.md` (open entries) -- renamed paths follow.
- `_bmad-output/implementation-artifacts/spec-13-5-attempt-1.patch`, `spec-13-5-attempt-2.patch` -- delete (after applying attempt-2).
- `dart format` on `packages/zanshin_core`, `spikes/graph-layout-lab` and the regenerated files.

**Acceptance Criteria:**
- Given the seven packages after the change, when `dart analyze` runs from the repo root, then it lists no `prefer_match_file_name` and the total drops by exactly 43 (632 → 589) with the three size rules unchanged (261 / 224 / 104).
- Given `zanshin_core` and `app`, when their test suites run, then they pass with 1225 and 2960 tests.
- Given `package:zanshin_core/zanshin_core.dart`, when compared with the baseline, then it exports the same names.
- Given the repo outside struck `deferred-work.md` entries, the two research reports, dated `path@commit` references and other `_bmad-output/implementation-artifacts/` history, when searched for a renamed old path (the 26 in (b)) or an attempt name of a kept file (the 12 in (c)) or `route_geometry.dart`, then nothing names it.
- Given the 12 kept files, when read, then each starts with a WHY comment and `// ignore_for_file: extra_lints/prefer_match_file_name`, and its content equals baseline apart from that, import paths and comment paths of renamed siblings.
- Given `spikes/graph-layout-lab`, when `dart compile kernel spikes/graph-layout-lab/bin/lab_check.dart` runs, then it exits 0.
- Given the changed Dart files, when `dart format --set-exit-if-changed packages/zanshin_core app/lib app/test spikes/graph-layout-lab` runs, then nothing changes.

## Spec Change Log

### 2026-11-29 — Ralph's answers to the blocked run's questions
- Trigger: intent gap (spikes read-only vs. imports must follow; planning docs; misleading model names).
- Amended: intent-contract (three moves (a)/(b)/(c), spikes and planning docs in scope, `ignore_for_file` allowed for the 12 kept files, `main.dart` WHY comment), Code Map (12 files kept, `router.dart` → `route_classes.dart`, divider rule).
- Avoids: 12 file names that misdescribe their adapters (`object_hash.dart` for repo open/init/clone), a broken graph-layout lab, planning docs naming dead paths.
- KEEP: the attempt's 26 renames and 4 type moves, the barrel's 214 names, `directives_ordering` fixes, inject regeneration, the docs updates for renamed files.

### 2026-11-29 — Review pass 1 loopback (bad_spec)
- Trigger: (1) the Code Map named sub-bullets of struck `deferred-work.md` entries (:1099, :1460, :2752, :2925) as open, so the change edited ~10 struck entries the intent excludes; (2) the Code Map kept bare file names in planning docs, while the intent says planning docs that name a renamed file follow it (`epics.md` `handle.dart:183`, `events.dart:17-33`, …); plus two direct corrections folded in (`epics.md` `drop_actions.dart:281` suffix, `revset_search.dart` WHY wording).
- Amended: Code Map — new Starting state (apply `spec-13-5-attempt-2.patch`), **Corrections after review pass 1**, the reference-sites paragraph.
- Avoids: edited history in resolved backlog entries; open planning text pointing at files that no longer exist; a WHY comment that misstates what `RevsetErrorKind` is.
- KEEP: everything in `spec-13-5-attempt-2.patch` apart from the four corrections — the 26 renames, 4 type moves, 12 kept files with their headers (baseline first types named), `route_classes.dart`, dividers (one heading per declaration group, duplicates allowed), barrel (214 names), inject code, docs, spike updates, the `main.dart` exclude and its WHY comment, the open-entry `deferred-work.md` and `epics.md` path rewrites.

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

### 2026-11-29 — Review pass
- verdicts: 17 findings — high 0, medium 1, low 9, false 7, maybe-false 0
- attempted change saved before the revert: [spec-13-5-attempt-2.patch](spec-13-5-attempt-2.patch) (`git apply --index` on `58ce0dcf`)
- findings:
  - `[medium]` `[defer]` (blind) `project-context.md:125-136` still describes only `// ignore:` comments and folder `exclude`s and the plain naming rule; the 12 `ignore_for_file` headers and the single-file `main.dart` exclude are undocumented in the canonical rules — real; the fix edits an agent-context file, so deferred (frontmatter `deferred`).
  - `[false]` `[reject]` (blind) the spec records no verification for this run — the run had not reached Finalize; the fix is a spec edit, written at Finalize.
  - `[false]` `[reject]` (blind) the spec links a deleted patch and describes a temporary staged state — a spec edit; the links name the saved attempts, as the earlier triage did.
  - `[low]` `[bad_spec]` (blind) `revset_search.dart`'s WHY calls `RevsetErrorKind` "a part of a count's error", but it is the kind of the shared `RevsetErrorDetail` that `precondition.dart` decodes for every refused verb — real; folded into the Code Map corrections.
  - `[low]` `[bad_spec]` (blind; intent R6) `epics.md:12830` keeps `drop_actions.dart:281`, a suffix into an (a) file whose types moved — real; the Code Map now drops suffixes into (a) files too.
  - `[low]` `[bad_spec]` (blind) open planning text keeps bare names of renamed files (`events.dart:17-33`, `handle.dart:183`, `handle.dart:690`, the decode-twin entry's `status.dart` / `bookmarks.dart` / `remotes.dart`) — real; the Code Map's bare-name exception contradicted the intent ("planning docs that name a renamed file follow it"); amended.
  - `[false]` `[reject]` (blind) stale line suffixes under new paths (`repo_handle.dart:982`, `zanshin_worker.dart:160`) look verified — the suffixes were already wrong at baseline (pre-existing, not caused by the rename beyond a ±1 import reflow); planning-doc line references drift with every edit and the intent keeps them.
  - `[low]` `[reject]` (blind; intent R2/R3) duplicated section headings in `bookmark.dart`, `drop_actions.dart`, `graph_topology_view.dart` — cosmetic; they follow the intent's rule that each divider heads the declarations it names, and regrouping whole sections moves more than the one type the intent allows.
  - `[low]` `[reject]` (blind) `zanshin_worker.dart`'s import aliases (`repo_ffi_bookmarks`, `repo_ffi_op_log`, …) still carry the old file names — real but cosmetic; renaming them touches every use site in a 6000-line file, more than a direct correction, and readers resolve the alias through its import line.
  - `[false]` `[reject]` (blind) the `analysis_options.yaml` WHY ties to the story ("a non-goal") — the intent-contract mandates exactly that reason.
  - `[false]` `[reject]` (blind) `architecture.md` (:322, :493-497) still lists `commands.dart`, `isolate.dart`, `correlation.dart`, `status.dart` — those name the original `app/lib/src/worker/` and `domain/` design layout, which does not exist since before this story; they never named the `zanshin_core` files.
  - `[low]` `[bad_spec]` (edge) `epics.md` names product files by old bare names (`stacks.dart` :4204, `router.dart` :4282, `graph.dart:406`, `isolate.dart:1699-1708`, `handle.dart:41`, `events.dart:40`, …) — same root as the bare-name row; amended.
  - `[low]` `[reject]` (intent R2/R3) types reordered around `GraphTopologyView` and headings duplicated — as the divider row above.
  - `[low]` `[bad_spec]` (intent R4) sub-bullets of struck `deferred-work.md` entries were edited (~10 sites: :637, :1099, :1460, :1504, :1653, :2032, :2613, :2646, :2752, :2925) — real; the intent's "struck entries" covers the whole entry and the Code Map wrongly listed some as open; corrections added.
  - `[false]` `[reject]` (intent R5) `graph-layout-ab` prose edited beyond what a rename breaks — the intent's spike rule covers "the spike prose that names a current product path" in any spike; only code changes are limited to what a rename breaks.
  - `[low]` `[bad_spec]` (intent R6) `drop_actions.dart:281` stale and `repo_handle`/`zanshin_worker` suffixes kept — the first is the suffix row above (amended); the kept suffixes follow the intent's literal rule.
  - `[false]` `[reject]` (intent R7) two test `group()` names changed — they name the renamed source file and follow it like comments; no test file was renamed; carried from the earlier triage's KEEP.

### 2026-11-29 — Review pass
- verdicts: 20 findings — high 0, medium 2, low 5, false 13, maybe-false 0
- findings:
  - `[low]` `[defer]` (verification-gap) no automated compile of `spikes/graph-layout-lab` against `zanshin_core`: the gate maps `spikes/` to `Need::Nothing` (`gate_plan.rs:154`) and analysis excludes `spikes/**` — pre-verified; pre-existing policy, deferred (frontmatter `deferred`).
  - `[false]` `[reject]` (intent R2) `op_log.dart` → `operation.dart`, `remotes.dart` → `remote.dart`, `precondition.dart` are borderline under the (a)/(b)/(c) criterion — the intent binds "exactly the mapping in the Code Map"; `operation`/`remote` name the noun every verb of the file is about, and `precondition.dart` is an (a) file whose name already names its type.
  - `[false]` `[reject]` (intent ii) the Code Map's suffix correction could read as all 26 (b) files, the diff drops only into files whose types moved — the diff matches the intent block's own wording ("a file whose types moved").
  - `[false]` `[reject]` (intent iv) test `group()` labels changed — carried: the pass-1 row (R7) still holds; test counts unchanged, no test file renamed.
  - `[medium]` `[defer]` (intent) `project-context.md:125-136` still describes only `// ignore:` and folder excludes — carried: same location and claim as the pass-1 defer row; already in frontmatter `deferred`.
  - `[low]` `[patch]` (edge) kept `zanshin_worker.dart:N` / `repo_handle.dart:N` anchors in `epics.md` / `deferred-work.md` point one line off — real: `directives_ordering` dropped the blank line before the same-directory imports in `zanshin_worker.dart` (−1), and the formatter wrapped one import in `repo_handle.dart` (+1); patch restores the removed blank line (`repo_handle.dart`'s wrap is the formatter's and stays).
  - `[false]` `[reject]` (blind) `docs/ffi-abi.md` drops suffixes into rename-only files while planning docs keep them — carried KEEP from pass 1; a bare path stays correct, and the intent's docs rule only obliges updating suffixes into moved-type files, it does not forbid dropping others.
  - `[low]` `[patch]` (blind) the change shifts kept anchors by one line and removed an import blank line unasked — same root as the edge row; same patch.
  - `[low]` `[reject]` (blind) dated mentions in `epics.md:10448`, `:10506` ("`…/handle.dart:2088` on 2026-10-31") now name `repo_handle.dart` — real but cosmetic; the intent (decision 2) has renamed paths follow in `epics.md` with no exception for dated mentions (its only dated exception is spike `path@commit`), so restoring them would contradict it.
  - `[false]` `[reject]` (blind) three `commands.dart` mentions in `epics.md` (:3240, :5157, :5926) left — they cite Story 3.9's Dart `commands.dart` in the original `app/lib/src/worker/` layout ("from Epic 3 Story 3.9"), which the Code Map keeps; the implementer checked and kept them.
  - `[medium]` `[defer]` (blind) `project-context.md` contradicts the code and the deferral reason does not hold — carried: same claim as the pass-1 defer row (the file's only edit here is a path, which the intent lists; the rule text is agent-context and stays deferred).
  - `[false]` `[reject]` (blind) the spec depends on a patch it deletes — a spec edit; Finalize rewrites the Starting state to the past tense.
  - `[false]` `[reject]` (blind) no verification recorded — carried: written at Finalize (spec edit).
  - `[false]` `[reject]` (blind) test files keep old names — carried from the first triage (test files are outside the rule; the intent forbids renaming them).
  - `[false]` `[reject]` (blind) `route_classes.dart` names only the first stage of the router — Ralph chose `route_classes.dart` for `router.dart` (dispatch 2026-11-29) and the Code Map binds it.
  - `[low]` `[reject]` (blind) `zanshin_worker.dart` import aliases keep old file names — carried: same claim as the pass-1 row.
  - `[false]` `[reject]` (blind) the `analysis_options.yaml` WHY is tied to the story — carried: the intent mandates that reason.
  - `[false]` `[reject]` (blind) the 12 WHY comments list today's verbs and could go stale — no bad outcome now; a future verb is a future edit of that file.
  - `[false]` `[reject]` (blind) the spec's open-entry list omits the `:1681` hunk — the edit there is in an open entry, as the rule requires; listing line numbers is a spec edit.
  - `[false]` `[reject]` (blind) a test comment now says `graph_topology_view.dart`'s "since Story 4.12" — the intent has comments that name a renamed file follow it.

## Design Notes

**Choosing the move (decision 3).** A name describes the file when the file's types form one family around one type: the parts and kinds of one model, or the argument and answer of one verb (`push.dart` → `git_push_result.dart`, `op_log.dart` → `operation.dart`, every worker file). A file of adapters for several verbs with unrelated answers keeps its descriptive name: renaming `git.dart` after `GitImportResult` would hide remote add and colocation from a reader looking for them. Test files keep their names; they are outside the rule.

Example of a kept file's head (wording per file from the Code Map):

```dart
// WHY: this file holds the repo open/init/clone/close/detect/convert adapters; its only type,
// `ObjectHash`, is init's hash-kind argument, so a file named after it would hide the adapters.
// ignore_for_file: extra_lints/prefer_match_file_name
```

## Verification

**Commands** (repo root; the story loop's gate rule: no `cargo make test`/`test-full`/`coverage`):
- `dart analyze` -- expected: 589 issues, no `prefer_match_file_name`.
- `cargo make --allow-private test-core-analyze` and `cargo make --allow-private test-dart-analyze` -- expected: red on the size rules only (until 13.11), no `prefer_match_file_name`.
- `cargo make --allow-private test-core` (or `dart test` in `packages/zanshin_core`) -- expected: green, 1225 tests.
- `flutter test` in `app` -- expected: green, 2960 tests.
- `dart format --set-exit-if-changed packages/zanshin_core app/lib app/test spikes/graph-layout-lab` -- expected: no change.
- `dart compile kernel spikes/graph-layout-lab/bin/lab_check.dart -o <scratch>/lab.dill` -- expected: exit 0.
- `rg` for the renamed old paths, the 12 attempt names and `route_geometry.dart` within the scope of the old-path criterion -- expected: no hit.
- Barrel names compared with `git show 58ce0dcf:packages/zanshin_core/lib/zanshin_core.dart` -- expected: the same 214 names.

## Auto Run Result

Previous run (2026-11-29): blocked on an intent gap (spikes read-only, planning docs, misleading names); Ralph answered the three questions the same day — see the Spec Change Log. Its attempt was the starting state of this run.

Status: done (2026-11-29, one bad_spec loopback, then one patch pass).

**Summary.** All 43 `prefer_match_file_name` findings are gone: 26 `zanshin_core` files renamed after their first type (`git mv`, types moved where needed, dividers moved with them), 4 files keep their name with the named type moved to the top, 12 adapter files keep their descriptive name with a WHY comment and `// ignore_for_file: extra_lints/prefer_match_file_name`, and `app/lib/main.dart` is in the rule's `exclude`. No type, function or test file renamed; the barrel exports the same names.

**Files kept with an ignore (decision 3), each with its reason in the WHY comment:**
- `ffi/repo.dart` — repo open/init/clone/close/detect/convert adapters and the network token; `ObjectHash` is only init's hash-kind argument.
- `ffi/rebase.dart` — rebase/parallelize/arrange/simplify-parents adapters; `ArrangeAction` is only arrange's argument.
- `ffi/config.dart` — config list/get/path/set/unset/file/gc adapters, a result each; `ConfigScope` is only the level argument of some.
- `ffi/file.dart` — file list/show/annotate/search adapters; `FileType` is only a field of the list row.
- `ffi/file_ops.dart` — track/untrack/chmod/edit/delete adapters; `UntrackedReason` is only part of track's answer.
- `ffi/git.dart` — git import/export/remote/colocation adapters; `GitRefUpdateKind` is only part of import's answer.
- `ffi/metaedit_duplicate_fix.dart` — metaedit/duplicate/fix adapters; `FixToolStderr` is only part of fix's answer.
- `ffi/commit_views.dart` — show/evolog/interdiff adapters; `RevisionRef` is only interdiff's argument.
- `ffi/squash_split.dart` — squash/squash-plan/split adapters; `SquashPlan` answers only the plan query.
- `ffi/revset_search.dart` — revset counts and change search; `RevsetErrorKind` is the kind of the shared revset error detail.
- `ffi/workspace.dart` — workspace list/root/add/update-stale/forget/rename/remove adapters; `SparseInheritance` is only add's argument.
- `revset_text.dart` — revset text builders; `RevsetTextPattern` is only the match-mode argument of some.

**Files changed.**
- `packages/zanshin_core/lib/src/**` — 26 renames, 4 type moves, 12 ignore headers, dividers; `router.dart` → `route_classes.dart`.
- `packages/zanshin_core/lib/zanshin_core.dart`, `lib/**`, `test/**`, `benchmark/**` — imports and comment paths re-pointed; two test `group()` labels follow their file.
- `app/lib/main.inject.dart`, `app/test/helpers/test_component.inject.dart` — regenerated.
- `analysis_options.yaml` — `app/lib/main.dart` exclude and its WHY.
- `docs/ffi-abi.md`, `docs/graph-layout.md`, `docs/rust-error-codes.md`, `_bmad-output/project-context.md` — paths follow.
- `spikes/graph-layout-lab/**` (imports, README), `spikes/graph-layout-ab/**` (prose) — paths follow.
- `_bmad-output/planning-artifacts/epics.md`, `_bmad-output/implementation-artifacts/deferred-work.md` (open entries; plus the new 13.5 section) — paths follow.
- `spec-13-5-attempt-1.patch` — deleted (attempt-2 was never committed).

**Review breakdown.** Pass 1: 17 findings — 6 low routed bad_spec (struck `deferred-work.md` sub-bullets edited; bare file names in planning docs; `drop_actions.dart:281` suffix; `revset_search.dart` WHY wording), 1 medium deferred (`project-context.md` rule text), 3 low and 7 false rejected (reasons in the triage log). Pass 2: 20 findings — 1 low patch entry (2 findings: the removed blank line before the same-directory imports in `zanshin_worker.dart`, restored), 1 low deferred (no gate check compiles the spike lab), the medium `project-context.md` item carried, 2 low and 13 false rejected (reasons in the triage log). Patched counts by verdict: high 0, medium 0, low 1. Follow-up review recommendation: false — no high or medium entry was patched.

**Verification** (targeted, per the loop's gate rule; no full gate):
- `dart analyze` (repo root): 589 issues (632 before), no `prefer_match_file_name`, no `directives_ordering`; size rules 261 / 224 / 104 — re-run after the patch.
- `cargo make --allow-private test-core-analyze` and `test-dart-analyze` (implementer): red on the size rules only (110 and 374), no other rule.
- `cargo make --allow-private test-core`: 1225 tests, all passed (lead, before the loopback; implementer, after it).
- `flutter test` in `app`: 2951 passed, 7 skipped, 2 failed of 2960 (lead and implementer). Both failures (`worker_project_repos_test` "init creates a Git-backed workspace…", `repo_settings_reads_test` "the remote verbs…") expect no warnings and get `jj.config_deprecated` for `git.sign-on-push` from this machine's user jj config; with `JJ_CONFIG` pointed at a minimal config both files pass (32 tests). Not caused by this change.
- `dart format --set-exit-if-changed packages/zanshin_core app/lib app/test spikes/graph-layout-lab`: no change (re-run after the patch on `packages/zanshin_core`).
- `dart compile kernel spikes/graph-layout-lab/bin/lab_check.dart`: exit 0.
- Old-path search (26 old paths, 12 attempt names, `route_geometry.dart`) outside the excluded history: only dated `path@commit` references in `spikes/structural-diff-probe/README.md` and old `app/lib/src/worker/` paths remain.
- Barrel: the same 214 names as `58ce0dcf`.

**Residual risks.** The two app tests above fail on this machine until the deprecated `git.sign-on-push` key leaves the user's jj config — the story loop's final gate will see them. Kept `repo_handle.dart:N` anchors in planning docs are one line off (formatter wrap of one import). `project-context.md` does not yet describe the 12 ignore headers (deferred).
