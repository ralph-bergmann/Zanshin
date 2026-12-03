---
title: 'jj write verbs behave like the CLI'
type: bugfix
ticket: '2'
created: '2026-12-03'
status: built
baseline_revision: 'a545522e2c0ea16089a7f7fe1cbf0f51ddff6914'
route: full
route_source: auto
risk: low
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/project-context.md'
warnings: [oversized]
deferred: []
---

<intent-contract>

## Intent

**Problem:** Four write-path differences from `jj` v0.47.1 (code review 2026-11-30, §2.4): J3 `abandon` with several targets writes its op description and `abandoned_change_ids` in argument order with duplicates, where `jj abandon` uses the evaluated revset's order (newest first), each commit once; J6 `git remote add/remove/rename` write the raw remote name into the op description, where the CLI writes `RemoteName::as_symbol()` (quoted when needed); J7 `resolve` checks a conflict in v0.46.0's order (normal file, sides, executable), where v0.47.1 checks every path for normal file then executable bit, and only then the number of sides; J5 `bookmark_create`, `bookmark_delete`, `file_track`, `file_untrack` and `abandon(&[])` refuse a missing argument only after the pre-verb snapshot, so a dirty working copy gets snapshotted (an operation written) by a call the CLI refuses in clap.

**Approach:** Witness each finding red first (oracle scenarios where the oracle can see it, `zanshin-jj` integration tests otherwise), then fix it in the shared place: order and dedupe abandon's targets by evaluating them as a revset; format remote names with `as_symbol()`; split resolve's check into the per-file first stage and a later sides stage; route the five verbs through `with_checked_verb`.

## Boundaries & Constraints

**Always:**
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.
- Reproduce each finding first (epic C1). A finding that does not reproduce gets no fix and is recorded with its reason in `## Auto Run Result`; a defect or result for later goes into frontmatter `deferred:` (map with `summary`, `evidence`).
- CLI parity is decided (C3): match the CLI at v0.47.1, read with `git -C ../jj show v0.47.1:<path>`.
- Story boundaries: what each verb does to the repository with complete arguments does not change; single-target op descriptions keep their order and text.
- Edit with Edit/Write only; code comments name no story/epic ids; a comment you rewrite that cites v0.46.0 cites v0.47.1.

**Never:**
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.
- No other verb wrapper changes and no wrapper refactor (14.11); no `file_delete` / `file_chmod` arity move. No FFI or schema change (the `envelope.fbs` comments stay). No new crate dependency.
- `abandon(&[])` keeps refusing (Zanshin's typed API has no `@` default there); only its timing moves.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| J3 ancestor-first | BASE, abandon A, B, C | op `abandon commit <C> and 2 more`; `abandoned_change_ids` [C, B, A] | — |
| J3 named twice | abandon C, B, A, B | same description, each change once | — |
| J3 single | abandon B | `abandon commit <B>` unchanged | — |
| J6 | remote `up--stream` added, renamed to `über`, removed | descriptions `add git remote "up--stream"` etc., as the CLI writes | — |
| J7 one path | 3-sided conflict that also conflicts in the executable bit, `:ours` | refuses `"<path>" has conflicts in executable bit` (CLI's first line) | ConflictNotResolvable |
| J7 two paths | first path only 3-sided, second 3-sided + executable conflict | refuses with the second path's executable message | ConflictNotResolvable |
| J5 | unsnapshotted edit; empty names / paths / ids | InvalidInput; no operation; edit still unsnapshotted | refusal before snapshot |

</intent-contract>

## Code Map

- `crates/zanshin-jj/src/mutate.rs` -- `MutationResult::abandoned_change_ids` doc (`:94`, says "echoed verbatim"); `plan_abandon` (`:1509`, resolves per id in argument order; also called with one id by `drop_actions.rs:701`); `abandon` (`:1551`: empty check `:1556`, description `:1600-1608`, result echoes `change_ids` `:1614`); doc cites `abandon.rs:85` @ v0.46.0. Ordering pattern to copy: `parallelize.rs:46-49` (`RevsetExpression::commits(ids).evaluate(tx.base_repo().as_ref())`, `pollster::block_on(set.stream().try_collect())`). CLI: `cli/src/commands/abandon.rs:75-188` @ v0.47.1 (`IndexSet` from the evaluated union; description uses `to_abandon[0]`, `len() - 1`).
- `crates/zanshin-jj/src/repo.rs` -- `with_verb` (`:603`), `with_checked_verb` (`:617`, uses `with_verb` = stats on), `with_verb_stats` (`:647`); `abandon` (`:1713`), `bookmark_create` (`:3198`), `bookmark_delete` (`:3234`), `file_track` (`:5035`, `with_verb_stats(.., false, ..)`), `file_untrack` (`:5086`). Models: `bookmark_set`/`bookmark_forget` (`:3386`, `:3417`). Docs of the five verbs say where each refusal happens.
- `crates/zanshin-jj/src/bookmark_ops.rs` -- `validate_names` (`:113`, both clap arities: no names, an empty name), `check_set_args` (`:914`), `check_names_given` (`:925`); `delete` empty check (`:394`, message "bookmark delete requires at least one name pattern"). CLI: `bookmark/create.rs:49` (`required = true`, `parse_bookmark_name`), `bookmark/delete.rs:44` (`required = true`; pattern parsing after the snapshot).
- `crates/zanshin-jj/src/wc_ops.rs` -- `parse_paths` (`:389`, empty check `:390`; shared with `file_delete` and others — keep it there); `file_track` (`:424`), `file_untrack` (`:542`). CLI: `file/track.rs:42`, `file/untrack.rs:38` (`required = true`; path parsing after the snapshot).
- `crates/zanshin-jj/src/git.rs` -- `git_remote_add` (`:486`, description `:494`), `git_remote_remove` (`:570`, `:582`), `git_remote_rename` (`:620`, `:628`); `RemoteNameBuf` values `remote`/`old`/`new` already exist. CLI: `git/remote/add.rs:63`, `remove.rs:43`, `rename.rs:46-52` @ v0.47.1. `as_symbol()` quotes unless every `.`/`-`/`+`-separated part is non-empty `[A-Za-z0-9_/]` (`core/src/ref_name.rs:334-441`). The `Remote … already uses the same URL.` warning keeps the raw name (as the CLI).
- `crates/zanshin-jj/src/resolve.rs` -- `check_conflict` (`:215`, one match: normal → sides → executable), `resolve_list` (`:252`, `unresolvable` per file), `merge_tool_file` (`:319`), `resolved_tree` (`:410`, first loop checks every file before the tool runs). CLI v0.47.1: `cli/src/merge_tools/mod.rs:360-387` (`from_tree_and_path`: not normal → executable), `:391-400` (`check_two_sided`), `:486-497` (`edit_files`: all files' `from_tree_and_path`, then `check_two_sided` per file for `Builtin`/`Ours`/`Theirs`/external tools).
- `packages/zanshin_core/lib/src/ffi/mutation_result.dart:211` -- Dart doc of `abandonedChangeIds` ("echoed verbatim").
- `crates/zanshin-jj/tests/it/mutate.rs` -- abandon tests `:557-696`; `abandon_several_changes_uses_the_plural_description_in_argument_order` (`:626`) pins the old rule (passes by accident: its input is already newest-first); `abandon_empty_slice_returns_invalid_input` (`:685`). Fixture `tiny-3-commits` via `oracle_layout` (commit1 → commit2 → commit3, `wc`).
- `crates/zanshin-parity/tests/oracle/` -- `scenarios.rs`: `Scenario` (`:82`), `simple` (`:109`), `abandon_middle` (`:948`), `clap_refusal_scenarios` (`:4287`, `files: DIRTY_C` pattern), `resolve_scenarios` (`:6310`, `resolve_outcome`, `CONFLICTED_AT`), `scenarios()` chain (`:3197-3230`); value scenarios set `cli_value: Some(..)` and `Outcome.value`. `git_scenarios.rs` (`REMOTE` `:385`, `strings`, list fns chained into `scenarios()`). `compare.rs` `Outcome`, `zanshin_outcome`. `main.rs` `parity!` list (`id => Done|NoOp|Refused`) and the count in `every_scenario_has_a_test` (`:614`, 519). `driver.rs` `Step` (`Write`, `Jj`, `Git`, …).

## Tasks & Acceptance

**Execution:**
- [x] `crates/zanshin-parity/tests/oracle/scenarios.rs`, `main.rs` -- J3 witnesses next to `abandon_middle`: `abandon_several_ancestor_first` (Zanshin `abandon(&[A, B, C])`, CLI `abandon A B C`) and `abandon_several_named_twice` (`[C, B, A, B]`, CLI the same four), both `Done`; run red.
- [x] `crates/zanshin-jj/tests/it/mutate.rs` -- rewrite the argument-order test as `abandon_several_changes_lists_them_in_revset_order_once`: `abandon(&[commit1, commit3, commit1])` → description `abandon commit <commit3 hex> and 1 more`, `abandoned_change_ids == [commit3, commit1]`; run red.
- [x] `crates/zanshin-jj/src/mutate.rs` -- J3: `plan_abandon` orders and dedupes the resolved commits by evaluating `RevsetExpression::commits(ids)` (root guard per id first, then order, then `guard_rewritable`); `abandon` reports the ordered commits' change ids (`reverse_hex`); doc of `abandoned_change_ids` and `abandon` (cite v0.47.1 `abandon.rs`).
- [x] `packages/zanshin_core/lib/src/ffi/mutation_result.dart` -- doc: abandon's changes in `jj abandon`'s order, each once.
- [x] `crates/zanshin-parity/tests/oracle/git_scenarios.rs`, `scenarios.rs`, `main.rs` -- J6 witnesses: `remote_add_quoted_name` (BASE + `../remote.git`; add `up--stream`), `remote_rename_quoted_names` (setup adds `up--stream`; rename to `über`), `remote_remove_quoted_name` (setup adds `up--stream`; remove), all `Done`; a new list fn chained in `scenarios()`. Confirm with the pinned `jj op log` that the CLI quotes both names; if a name is refused or unquoted, pick another that `as_symbol()` quotes and that jj accepts. Run red.
- [x] `crates/zanshin-jj/src/git.rs` -- J6: the three descriptions use `remote.as_symbol()` / `old.as_symbol()` / `new.as_symbol()`; doc lines cite v0.47.1.
- [x] `crates/zanshin-parity/tests/oracle/scenarios.rs`, `main.rs` -- J7 value witnesses in `resolve_scenarios`, both `Refused`, CLI `resolve --tool :ours`, Zanshin `ResolveTool::Ours`: `resolve_sides_and_executable_refused` (one path conflicted 3-ways, e.g. merge of three changes that each add `f.txt` differently, one with `file chmod x`) and `resolve_refusal_order_across_paths` (`f1.txt` only 3-sided, `f2.txt` 3-sided plus an executable conflict). Zanshin value: the first line of the `ConflictNotResolvable` message; CLI value: the text after `Caused by: ` on stderr's first such line (check the real stderr first). Run red.
- [x] `crates/zanshin-jj/src/resolve.rs` -- J7: `check_conflict` refuses only "not normal files" then "executable bit"; a separate sides check; `resolve_list`'s `unresolvable` = first stage, else sides; `resolved_tree` runs the sides check over every checked file after its first loop; docs cite v0.47.1 `mod.rs` lines.
- [x] `crates/zanshin-parity/tests/oracle/scenarios.rs`, `main.rs` -- J5 witnesses in `clap_refusal_scenarios` with `files: DIRTY_C`, all `Refused`: `bookmark_create_no_name_dirty_wc` (CLI `bookmark create`), `bookmark_delete_no_name_dirty_wc` (`bookmark delete`), `file_track_no_path_dirty_wc` (`file track`), `file_untrack_no_path_dirty_wc` (`file untrack`); update the count in `every_scenario_has_a_test` to the new total. Run red.
- [x] `crates/zanshin-jj/tests/it/mutate.rs` -- J5 witness `an_empty_argument_writes_no_operation_on_a_dirty_working_copy`: write an unsnapshotted file, call each of the five verbs with an empty argument, assert `InvalidInput`, op-log head unchanged; then `repo.snapshot()` reports `was_snapshot_taken`; run red (abandon is the one the oracle cannot see).
- [x] `crates/zanshin-jj/src/repo.rs`, `bookmark_ops.rs`, `wc_ops.rs`, `mutate.rs` -- J5: the five verbs go through `with_checked_verb` (add a stats-off variant for `file_track`, e.g. `with_checked_verb_stats`, with `with_checked_verb` delegating); pure checks: `validate_names("bookmark", "create", …)`, a `check_delete_args` with the existing message, a `check_paths_given(verb, paths)` that `parse_paths` also calls, a `check_abandon_args` with the existing message; drop the in-verb duplicates where repo.rs is the only caller; update the five verbs' `# Errors` docs (refused before the pre-verb snapshot).
- [x] this plan -- `## Verification` → "Witnesses" with each witness and its red line; every check run with its outcome.

**Acceptance Criteria:**
- Given A → B → C, when Zanshin abandons them named ancestor-first, or descendant-first with B twice, then the op description is the CLI's (`abandon commit <C> and 2 more`) and `abandoned_change_ids` is [C, B, A].
- Given a remote name the CLI quotes, when Zanshin adds, renames and removes it, then each op description matches `jj git remote add|rename|remove`.
- Given a conflict failing more than one resolve check, when Zanshin resolves it with `:ours`, then it refuses with the message `jj resolve` gives at v0.47.1.
- Given an unsnapshotted edit, when one of the five verbs gets an empty argument, then it refuses, no operation is written, and the edit is still unsnapshotted.
- Given complete arguments, when any of these verbs runs, then every existing test and oracle scenario still passes.

## Implementation Notes

- All four findings reproduced (every witness below failed before its change), so none is
  recorded as not reproducing and nothing is deferred.
- J7's CLI text was checked first with the pinned `jj` on both shapes: stderr carries
  `Error: Failed to resolve conflicts` then `Caused by: "f.txt" has conflicts in executable bit`
  (`"f2.txt"` for the two-path shape).
- J6: the pinned CLI accepts `up--stream` and `über` and quotes both in its op descriptions.
- J5: the four clap-visible scenarios live in a new list fn, `required_argument_refusal_scenarios`
  (chained after `clap_refusal_scenarios`, which would otherwise exceed clippy's line limit).
- The zanshin-jj witness reads the op-log head through jj-lib (`op_head`): `Repo::op_log`
  snapshots first, as `jj op log` does, so it cannot observe "no operation written".
- `bookmark_create` keeps calling `validate_names` in the verb body: it converts the names to
  `RefNameBuf`s there (as `set` does); only `delete`'s and `abandon`'s empty checks moved out.
- Doc touch-ups the change made stale: `GitImportResult::mutation` and `MutationResult`'s
  git_fetch/squash paragraph no longer call `abandoned_change_ids` a caller echo.
- Oracle scenario count: 520 → 532.
- Review fix-ups: a `resolve_list` witness for the new per-path order
  (`resolve::a_three_sided_executable_conflict_lists_the_executable_refusal`); an oracle witness
  for `bookmark_create`'s empty name, now refused before the snapshot
  (`bookmark_create_empty_name_dirty_wc`); `ConflictedFile::unresolvable` documented as the
  file's own refusal; `abandon`'s empty list documented as Zanshin's own refusal (the CLI
  defaults to `@`), made where clap refuses the other four verbs; "newest first" reworded as
  the revset's order (descendants before ancestors); the last "caller echo" phrasings
  (`Repo::git_import`, `RepoHandle`'s fetch doc) and the test name
  `abandon_non_wc_change_rebases_descendants_and_reports_the_abandoned_change` updated.

## Plan Change Log

## Review Triage Log

### 2026-12-03 — Review pass
- verdicts: 23 findings — high 0, medium 3, low 19, false 1, maybe-false 0 (the three medium rows are one grouped entry: the unwitnessed `resolve_list` order; each lens's finding keeps its own row)
- findings:
  - `[low]` `[reject]` (intent) `abandoned_change_ids` is witnessed with two changes ancestor-first, not AC1's three descendant-first — `abandon_several_changes_lists_them_in_revset_order_once` fails on both order and repetition (red: `[commit1, commit3, commit1]` vs `[commit3, commit1]`); the oracle covers AC1's exact arrangement for the description. A second arrangement adds nothing a regression would not already break.
  - `[low]` `[reject]` (intent) a single-target prefix now comes back as the full change id — the Design Notes' decision ("the same changes"); every caller passes full ids today. Not worth a guard or a new test.
  - `[false]` `[reject]` (intent) AC2's example (`.` / `-`) is not what the scenarios use — the AC asks for "a remote name that jj quotes"; a single `.` or `-` is not quoted (`is_safe_identifier`, `core/src/ref_name.rs:435` @ v0.47.1), so `up--stream` / `über` are the names that meet it.
  - `[low]` `[reject]` (intent) not-normal vs sides across paths has no scenario — the same deferred sides check the two-path scenario witnesses; a symlink setup in the oracle adds no new code path.
  - `[low]` `[reject]` (intent) the J7 value compares only the message's first line — the remaining lines are jj's conflict summary, which existing tests pin (`an_executable_bit_conflict_is_unresolvable`); the first line names which refusal won, the thing the story fixes.
  - `[medium]` `[patch]` (intent) `resolve_list`'s `unresolvable` order changed without a test — grouped with the verification-gap and blind findings below; test added.
  - `[low]` `[patch]` (intent) `bookmark_create`'s empty-string name now refuses before the snapshot without a witness — grouped below; oracle scenario added.
  - `[medium]` `[patch]` (verification-gap) `resolve_list` 3-sided + executable conflict unpinned — added `resolve.rs` list test asserting the executable text and equality with `resolve`'s refusal; seen red with the old order.
  - `[low]` `[patch]` (verification-gap) `bookmark_create(&[""])` on a dirty working copy unwitnessed — added oracle scenario `bookmark_create_empty_name_dirty_wc`; seen red with the pre-check narrowed.
  - `[low]` `[patch]` (verification-gap) test name `abandon_non_wc_change_rebases_descendants_and_echoes_input` describes the retired echo — renamed.
  - `[low]` `[patch]` (verification-gap, other) `repo.rs` `git_import` doc still calls abandon's field a caller echo — reworded.
  - `[low]` `[reject]` (edge-case) `schemas/envelope.fbs:2773-2775` (and its generated copies) still say `MutationResult.abandoned_change_ids` "echoes" for `zanshin_abandon` — the plan keeps the schema untouched; the sentence still separates the import's own abandonments from abandon's result, which is its purpose; the fix means regenerating three generated files for one word.
  - `[low]` `[patch]` (blind) stale "caller echo" wording (`repo.rs:2108`, `repo_handle.dart:832`, `envelope.fbs`) — `repo.rs` reworded (same patch as above) and `repo_handle.dart`'s fetch doc reworded the same way; `envelope.fbs` rejected as in the edge-case row.
  - `[low]` `[patch]` (blind) abandon's empty refusal described as clap's — test doc and `Repo::abandon` doc now say it is Zanshin's own refusal at the same point (`jj abandon` without a revision abandons `@`).
  - `[low]` `[patch]` (blind) `bookmark_create` empty-string name unwitnessed — same patch as the verification-gap row.
  - `[medium]` `[patch]` (blind) `resolve_list` change unwitnessed and its field doc only per file — same test as the verification-gap row; `ConflictedFile::unresolvable` doc now says it is this file's own refusal.
  - `[low]` `[reject]` (blind) no test pins the moved refusal texts — the texts moved verbatim (`check_delete_args`, `check_paths_given`, `check_abandon_args`) and `abandon_empty_slice_returns_invalid_input` / `file_delete.rs:111` pin the same patterns; a text-only regression is unlikely and harmless.
  - `[low]` `[reject]` (blind) `plan_abandon` loads each target twice and mixes `tx.repo()` with `tx.base_repo()` — the transaction is fresh, so both views are the same repo; one extra commit load per target is negligible.
  - `[low]` `[patch]` (blind) "newest first" reads as a timestamp order — docs now say the evaluated revset's order, descendants before ancestors.
  - `[low]` `[reject]` (blind) `Repo::abandon`, FFI `zanshin_abandon` and Dart `RepoHandle.abandon` docs do not restate the result shape — the field docs (`MutationResult`, Dart `MutationResult`) are where it is described; repeating it in three callers adds copies to keep in sync.
  - `[low]` `[reject]` (blind) `check_paths_given` duplicates `file_chmod`/`file_delete`'s inline checks, and its call in `parse_paths` can no longer refuse — consolidating the wrappers is 14.11's; the call in `parse_paths` is a harmless guard for any later caller.
  - `[low]` `[reject]` (blind) `bookmark_create` calls `validate_names(..).map(drop)` instead of a named `check_create_args` — style only; `validate_names` already documents both clap arities.
  - `[low]` `[reject]` (blind) `BARE_REMOTE` repeats `REMOTE`'s first step and the remote scenarios reuse `push`'s read-back — test-table duplication of one line; the read-back compares nothing the scenarios could get wrong.

## Design Notes

- J3: order in `plan_abandon`, not only in `abandon`: the `drop_actions` row passes one id, so its result is unchanged, and the rewritability guard then sees the same set the CLI checks. `abandoned_change_ids` becomes the resolved changes' full ids, no longer the caller's text; every caller passes full ids today.
- J5: the arity checks become pure functions called before the snapshot, as `check_set_args` / `check_names_given` already are. Keep each verb's existing refusal text so callers and tests that match it keep working.
- J7 split (sketch): `check_conflict` → `(Option<file>, Option<String>)` for normal/executable; `fn sides_refusal(path, &file) -> Option<String>`; `resolved_tree`: after the per-file loop, `if let Some(message) = checked.iter().find_map(..) { return Err(ConflictNotResolvable { message }) }`.

## Verification

**Commands:**
- `cargo test -p zanshin-parity --test oracle` -- expected: all pass incl. the new scenarios (each seen red first; filter by name while iterating).
- `cargo test -p zanshin-jj --test it` and `cargo test -p zanshin-jj --lib` -- expected: pass.
- `cargo test -p zanshin-ffi --test it repo_write_ffi:: bookmark_ops_ffi::` (abandon / bookmark FFI paths), and any `zanshin-ffi` module that hits `resolve` or file track -- expected: pass.
- `cargo test -p zanshin-mcp` if it calls a changed verb -- expected: pass.
- `cargo clippy -p zanshin-jj -p zanshin-parity -p zanshin-ffi --all-targets -- -D warnings`; `cargo fmt --all --check` -- expected: clean.
- `dart format --set-exit-if-changed packages/zanshin_core`; `cargo make --allow-private test-core-analyze` -- expected: clean (doc-only Dart change).

**Witnesses** (each seen red before its change):
- `abandon_several_ancestor_first` (oracle) -- `UNEXPECTED op descriptions` zanshin `abandon commit commit:A and 2 more`, cli `abandon commit commit:C and 2 more`.
- `abandon_several_named_twice` (oracle) -- `UNEXPECTED op descriptions` zanshin `abandon commit commit:C and 3 more`, cli `... and 2 more`.
- `mutate::abandon_several_changes_lists_them_in_revset_order_once` -- `assertion left == right failed` at `mutate.rs:641`: left `[commit1, commit3, commit1]`, right `[commit3, commit1]`.
- `remote_add_quoted_name` (oracle) -- zanshin `add git remote up--stream`, cli `add git remote "up--stream"`.
- `remote_rename_quoted_names` (oracle) -- zanshin `rename git remote up--stream to über`, cli `rename git remote "up--stream" to "über"`.
- `remote_remove_quoted_name` (oracle) -- zanshin `remove git remote up--stream`, cli `remove git remote "up--stream"`.
- `resolve_sides_and_executable_refused` (oracle) -- `UNEXPECTED value` zanshin `The conflict at "f.txt" has 3 sides. At most 2 sides are supported.`, cli `"f.txt" has conflicts in executable bit`.
- `resolve_refusal_order_across_paths` (oracle) -- `UNEXPECTED value` zanshin `The conflict at "f1.txt" has 3 sides. …`, cli `"f2.txt" has conflicts in executable bit`.
- `bookmark_create_no_name_dirty_wc`, `bookmark_delete_no_name_dirty_wc`, `file_track_no_path_dirty_wc`, `file_untrack_no_path_dirty_wc` (oracle) -- each `UNEXPECTED ops written` zanshin `1` (`snapshot working copy`), cli `0`.
- `mutate::an_empty_argument_writes_no_operation_on_a_dirty_working_copy` -- with abandon's check moved back behind the snapshot for one run: `abandon wrote an operation` (`mutate.rs:732`); green with the check restored.
- `resolve::a_three_sided_executable_conflict_lists_the_executable_refusal` -- with `resolve_list`'s old order (`sides_refusal(..).or(refusal)`) for one run: panicked at `resolve.rs:357` with `The conflict at "c.txt" has 3 sides. At most 2 sides are supported.`; green with the order restored.
- `bookmark_create_empty_name_dirty_wc` (oracle) -- with the create pre-check narrowed to the empty list (`check_names_given`) for one run: `UNEXPECTED ops written` / `op descriptions` zanshin `snapshot working copy`, cli `<none>`; green with `validate_names` restored.

**Checks run:**
- `cargo test -p zanshin-parity --test oracle` -- 610 passed (531 scenarios, `every_scenario_has_a_test` at 531).
- `cargo test -p zanshin-jj --lib` -- 470 passed; `cargo test -p zanshin-jj --test it` -- 1615 passed, 1 ignored (pre-existing); `--test it mutate::` re-run after the final test edits -- 29 passed.
- `cargo test -p zanshin-ffi --test it repo_write_ffi:: bookmark_ops_ffi:: file_ops_ffi:: resolve_ffi:: git_ffi:: snapshot_ffi:: remote_changes_ffi:: ffi_abi_doc_sync::` -- 146 passed.
- `zanshin-mcp` calls none of the changed verbs: not run.
- `cargo clippy -p zanshin-jj -p zanshin-parity -p zanshin-ffi --all-targets -- -D warnings` -- clean (after splitting the J5 scenarios into their own list fn and naming the test's fn type).
- `cargo fmt --all --check` -- clean.
- `dart format --set-exit-if-changed packages/zanshin_core` -- 0 changed; `cargo make --allow-private test-core-analyze` -- 0 findings.
- No FFI or schema change, so no `cargo make codegen`.
- After the review fix-ups: `cargo test -p zanshin-jj --test it -- mutate:: resolve::` -- 46 passed; `cargo test -p zanshin-parity --test oracle -- bookmark_create_ abandon_several every_scenario_has_a_test` -- 13 passed (count 532); `cargo clippy -p zanshin-jj -p zanshin-parity --all-targets -- -D warnings` and `cargo fmt --all --check` -- clean; `dart format --set-exit-if-changed packages/zanshin_core` -- 0 changed.

**Checks re-run by the orchestrator (2026-12-03, final tree after the review fix-ups):**
- `cargo fmt --all --check`, `cargo clippy -p zanshin-jj -p zanshin-parity -p zanshin-ffi --all-targets -- -D warnings` -- clean.
- `dart format --set-exit-if-changed packages/zanshin_core/lib` -- 0 changed; `cargo make --allow-private test-core-analyze` -- 0 findings.
- `cargo test -p zanshin-jj --lib` -- 470 passed; `cargo test -p zanshin-jj --test it` -- 1616 passed, 1 ignored (pre-existing).
- `cargo test -p zanshin-ffi --test it -- repo_write_ffi:: bookmark_ops_ffi:: file_ops_ffi:: resolve_ffi:: git_ffi:: snapshot_ffi::` -- 122 passed.
- `cargo test -p zanshin-parity --test oracle` -- 611 passed (532 scenarios).

## Auto Run Result

Status: built

**Summary.** All four findings of R2 reproduced and are fixed in `zanshin-jj`, each with a witness seen failing first:
- J3: `abandon` orders and dedupes its targets as the evaluated revset lists them (descendants before ancestors, each once); the op description and `abandoned_change_ids` (now the abandoned changes' full ids) follow that order.
- J6: `git remote add` / `remove` / `rename` write the names through `RemoteName::as_symbol()`, quoted as the CLI quotes them.
- J7: `resolve` refuses in the v0.47.1 order: every path's not-normal-file and executable-bit checks first, then the number of sides; `resolve_list`'s per-file `unresolvable` follows the same per-file order.
- J5: `bookmark_create`, `bookmark_delete`, `file_track`, `file_untrack` and `abandon(&[])` refuse a missing argument before the pre-verb snapshot (`with_checked_verb`, plus a stats-off `with_checked_verb_stats` for `file_track`); `bookmark_create` also refuses an empty name there, as clap's `parse_bookmark_name` does.

**Files changed.**
- `crates/zanshin-jj/src/mutate.rs` -- J3 ordering in `plan_abandon`, result ids, `check_abandon_args`; `MutationResult` docs.
- `crates/zanshin-jj/src/git.rs` -- J6 descriptions; `GitImportResult::mutation` doc.
- `crates/zanshin-jj/src/resolve.rs` -- J7 `check_conflict` / `sides_refusal` split; `ConflictedFile::unresolvable` doc.
- `crates/zanshin-jj/src/repo.rs` -- J5 checked wrappers for the five verbs, `with_checked_verb_stats`; docs (`git_import` too).
- `crates/zanshin-jj/src/bookmark_ops.rs`, `wc_ops.rs` -- J5 `check_delete_args`, `check_paths_given`.
- `crates/zanshin-jj/tests/it/mutate.rs`, `resolve.rs` -- witnesses (revset-order abandon, empty argument on a dirty working copy, `resolve_list` order) and one rename.
- `crates/zanshin-parity/tests/oracle/{scenarios,git_scenarios,main}.rs` -- 12 scenarios; count 532.
- `packages/zanshin_core/lib/src/ffi/mutation_result.dart`, `packages/zanshin_core/lib/src/worker/repo_handle.dart` -- doc wording.

**Review.** 23 findings (thorough: blind, edge-case, verification-gap, intent-alignment): 0 high, 3 medium (one grouped entry), 19 low, 1 false. Patched: the medium entry (the `resolve_list` order had no witness: test added) and 7 low rows (an empty-name oracle witness, a test rename, doc wording on "caller echo", abandon's own refusal and "newest first"). Deferred: none. Rejected 12, each with its reason in the Review Triage Log: the J3 test arrangement, the prefix-to-full-id result, AC2's literal example (false), not-normal vs sides across paths, first-line comparison of J7's value, the `envelope.fbs` wording (schema left untouched), moved refusal texts, `plan_abandon`'s second commit load, caller docs restating the result shape, `check_paths_given` duplication (14.11), `check_create_args` style, and the remote scenarios' read-back.

**Follow-up review recommendation:** false -- patched: 1 medium entry, 7 low; no high and fewer than two medium.

**Verification.** See `## Verification` (Witnesses, the implementer's checks, and the orchestrator's re-run on the final tree). The full gate was not run (gate rule of this run).

**Residual risks.**
- `abandoned_change_ids` for `abandon` now holds full change ids in revset order, not the caller's text; a caller passing a prefix gets the full id back. Every caller in the repo passes full ids.
- `schemas/envelope.fbs`'s `GitImportResult` comment still says `MutationResult.abandoned_change_ids` "echoes" for `zanshin_abandon` (rejected as low; the schema was left untouched).
- The `packages/zanshin_core` Dart test suite was not run (doc-only Dart change; analyze and format clean).
