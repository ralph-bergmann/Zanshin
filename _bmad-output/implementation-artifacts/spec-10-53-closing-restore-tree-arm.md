---
title: 'Story 10.53 closing run — a partial Discard is a real `jj restore -i` (restore tree arm)'
type: 'bugfix'
created: '2026-11-27'
status: 'done'
baseline_revision: '2923b75cc99a005ff0764400f1af7e1705fa9a36'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/project-context.md'
warnings: ['oversized']
deferred: []
---

<intent-contract>

## Intent

**Problem:** Story 10.53 deferred item 1 (decided by Ralph 2026-10-23: behave like the CLI). A partial Discard is presented as `jj restore [-c <id>] -i`, but `RepoGraphActions._restoreTree` writes it with `handle.diffedit` and `SelectTreeVerb.diffedit`: its op-log entry reads `edit commit <hex>` instead of the CLI's `restore into commit <hex>`, and its selection resolves config (`--when.commands`) for `diffedit` instead of `restore`. The bridge has no restore tree arm and `SelectTreeVerb` has no `restore`.

**Approach:** Add a tree arm to `jj restore` through the whole bridge: `zanshin_jj::Repo::restore_tree(&RestoreTreeOptions)` (the CLI's `cmd_restore` with the GUI as its builtin diff editor), `SelectTreeVerb::Restore`, the wire fields `RestoreRequest.tree` / `.right` and `SelectTreeVerb.Restore` (appended), codegen, `docs/ffi-abi.md`, and `RepoHandle.restore(tree:, right:)` / `SelectTreeVerb.restore` in `zanshin_core`. Then `_restoreTree` calls `handle.restore(changesIn:, tree:, right:)` with a selection made for `SelectTreeVerb.restore`.

## Boundaries & Constraints

**Always:**
- The tree arm ports `cmd_restore` (`cli/src/commands/restore.rs` @ v0.47.0): `into`/`from` (or `changes_in`) resolve with the same defaults as the paths arm; the rewritability guard runs on the destination before any tree check; a tree equal to the destination's writes no operation ("Nothing changed."); descendants rebase, or reparent with `restore_descendants`; the operation is `restore into commit <full hex>`; the verb runs under `cli_command::RESTORE`.
- Staleness as diffedit: `tree.left` must equal the restore's source tree (the destination's parent tree in the `changes_in`/default form, `from`'s own tree in the `from`/`into` form) and `right` must equal the destination's tree ids (restore replaces the whole tree) — else `MutateError::StaleSelection` / `jj.stale_selection`, nothing written beyond the pre-verb snapshot.
- Argument refusals before the snapshot (`jj.invalid_input`): `changes_in` with `from`/`into`, a malformed tree or `left`, an empty or malformed `right`; on the wire, `tree` together with a non-empty `paths`.
- Wire changes are APPEND-only (new table fields at the end, the new enum member last); old buffers keep their meaning (no `tree` = the paths arm).
- The selection orientation is Story 10.53's (confirmed there): `left` = the destination's parent tree, `files` = the complement of the pick; the resulting tree equals what the CLI's `restore -i` writes for the same choice.
- `cargo make codegen` output committed; `docs/ffi-abi.md` describes the new fields and verb (its doc-sync test passes).

**Never:** a `paths` matcher inside the tree arm (the tree already holds the selection, as diffedit's arm); changing the paths arm's behaviour or `Repo::restore`'s signature; any UI, string, toast or command-line change in the app (they already read `jj restore -i`); touching `design/` or `design_system/`.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Hunk on @ | `restore_tree` default form, complement keeps sections 1 and 3 of 3 | @ gets `A b c d E`; op `restore into commit <@ hex>`; same tree and op as `jj restore --tool zs` | — |
| Hunk below @ | `changes_in: D`, child E on D | D gets the tree; E rebased (or keeps its content with `restore_descendants`) | — |
| `from`/`into` form | `from: L`, `into: R`, `left` = L's own tree | R gets the selected tree | — |
| Nothing changed | tree equals the destination's | no operation, `new_op_id` = pre-call head | — |
| Destination edited after selection | disk edit to @ before the call | nothing written beyond the snapshot | `StaleSelection` (`jj.stale_selection`) |
| Wrong left | left ≠ source tree | nothing written | `StaleSelection` |
| Immutable destination | destination in immutable set | nothing written | `Immutable` |
| Bad args | `changes_in`+`from`; empty/odd/non-hex `right`; wire `tree`+`paths` | refused before the snapshot | `InvalidInput` |
| App partial Discard | `GraphRestore` with `keep` | op-log head description starts `restore into commit` | stale refusal unchanged |

</intent-contract>

## Code Map

- `crates/zanshin-jj/src/mutate.rs:1895-1936` -- `plan_restore`: endpoint resolution (`from`/`into` vs `changes_in`, `from_tree`, `from_commits`) to extract into a shared helper the tree arm reuses; `check_restore_args` (:1945); `restore` (:2004) as the op-description and descendant-pass model.
- `crates/zanshin-jj/src/diffedit.rs` -- the tree-arm model to mirror: `check_diffedit_args`, `check_left` + `right` staleness, `SelectedTree::from_tree_id`, no-op, rewrite, descendants, `finish_verb`; `STALE_RIGHT` (:37) to share (make `pub(crate)`).
- `crates/zanshin-jj/src/select_tree.rs:149-171` -- `SelectTreeVerb` + `command()`; add `Restore` → `cli_command::RESTORE`. `check_left` (:282), `check_tree_selection` (:269), `parse_tree_ids` (:247).
- `crates/zanshin-jj/src/repo.rs:3711` (`Repo::restore`, doc) and `:4889` (`Repo::diffedit`, `with_checked_verb` pattern) -- add `Repo::restore_tree` beside `restore`.
- `crates/zanshin-jj/src/lib.rs:46,108` -- module and `pub use` for the new options type.
- `crates/zanshin-jj/tests/it/diffedit.rs` -- test pattern (`history`, `select`, `assert_op`, `no_op`, `refused`, `head_op`) for a new `tests/it/restore_tree.rs` (declared in `tests/it/main.rs`); `tests/it/api_stability.rs:624,2004-2080` -- surface pins to extend.
- `schemas/envelope.fbs:278` (`RestoreRequest`), `:330` (`enum SelectTreeVerb`) -- append `tree: TreeSelection; right: [string];` and `Restore`.
- `crates/zanshin-ffi/src/repo.rs:324-367,1657-1726` -- `RestoreRequestOwned`, `read_restore_request`, `zanshin_restore` (dispatch: tree → `restore_tree`, `tree`+`paths` → `jj.invalid_input`, doc errors gain `jj.stale_selection`); `crates/zanshin-ffi/src/select_tree.rs:117-128,343-362` -- verb mapping + its test; `crates/zanshin-ffi/src/diffedit.rs:36-52` -- tree/right read pattern (`tree_selection`, `strings`).
- `crates/zanshin-ffi/tests/it/repo_write_ffi.rs:136,1243-1530` -- `restore_request_bytes` and restore FFI tests to extend with a tree round trip and the `tree`+`paths` refusal.
- `crates/zanshin-parity/tests/oracle/scenarios.rs:620-640,6250-6420` -- `SECTIONS_TOOL`, `DIFFEDIT_CHILD_TOOL`, `UNCHANGED_TOOL`, `diffedit_outcome`, `diffedit_scenarios` (chained at :3136): add `restore_tree` scenarios against `jj restore --tool zs` (default, `-c D`, nothing changed).
- `docs/ffi-abi.md:669,2322,2379` -- `zanshin_restore` row (error codes), the `SelectTreeVerb` list, a `RestoreRequest` tree-arm note.
- `packages/zanshin_core/lib/src/ffi/select_tree.dart:94-112` -- Dart `SelectTreeVerb` + `_wire`; `ffi/mutate.dart:139-160` `zanshinRestore` (add `tree`, `right`, NUL checks via `rejectTreeSelectionNuls`); `worker/commands.dart:837` `RestoreCommand`; `worker/isolate.dart:1456-1490,4415-4430` send + dispatch; `worker/handle.dart:947-993` `RepoHandle.restore`.
- `packages/zanshin_core/test/worker/diffedit_test.dart`, `test/worker/mutate_test.dart` -- Dart-level tree-arm test pattern; `test/worker/select_tree_test.dart:107-119` iterates `SelectTreeVerb.values` (covers `restore` automatically).
- `app/lib/src/features/graph/graph_actions.dart:985-993` -- `_restoreTree`: switch to `handle.restore(changesIn:, tree: await _tree(..., SelectTreeVerb.restore), right:)`; update its doc comment.
- `app/test/features/graph/graph_actions_test.dart:1136-1209` -- partial-discard real-repo tests: assert the op-log head description (`repo.handle.opLog(limit: 1)`) starts with `restore into commit`.

## Tasks & Acceptance

**Execution:**
- `crates/zanshin-jj/src/select_tree.rs`, `mutate.rs`, new `restore_tree.rs`, `diffedit.rs`, `repo.rs`, `lib.rs` -- `SelectTreeVerb::Restore`; the shared endpoint helper; `RestoreTreeOptions { from, into, changes_in, tree, right, restore_descendants }` + `check_restore_tree_args` + `restore_tree`; `Repo::restore_tree` (documented like `restore`/`diffedit`) -- the Rust tree arm.
- `crates/zanshin-jj/tests/it/restore_tree.rs` (+ `main.rs`), `api_stability.rs` -- one witness per Rust matrix row (op description, rebase vs reparent, from/into, no-op, stale right and left, immutable, bad args before the snapshot); surface pins.
- `schemas/envelope.fbs`, then `cargo make codegen` -- append the fields and the verb; commit the generated Rust/Dart/C/bindings output.
- `crates/zanshin-ffi/src/repo.rs`, `select_tree.rs`, `tests/it/repo_write_ffi.rs` -- read `tree`/`right`, dispatch, refusal, verb mapping; FFI tests for a tree round trip and `tree`+`paths`.
- `crates/zanshin-parity/tests/oracle/scenarios.rs` -- `restore_tree` scenarios vs `jj restore --tool zs` (@, `-c D` with E rebased, nothing changed).
- `docs/ffi-abi.md` -- the new fields, verb and error code.
- `packages/zanshin_core/lib/...` (select_tree, ffi/mutate, commands, isolate, handle) + a test in `test/worker/` -- `RepoHandle.restore(tree:, right:)` and `SelectTreeVerb.restore` across the worker; a real-cdylib test that a partial restore writes `restore into commit …` and a stale `right` refuses.
- `app/lib/src/features/graph/graph_actions.dart`, `app/test/features/graph/graph_actions_test.dart` -- switch `_restoreTree`; assert the op description in the partial-discard tests.

**Acceptance Criteria:**
- Given a partial Discard in the inspector (on @ or below @), when it succeeds, then the op log's head entry reads `restore into commit <hex>`, exactly as `jj restore -i` writes it, and the change's tree is unchanged from Story 10.53's result.
- Given the parity oracle, when the new `restore_tree` scenarios run, then Zanshin's outcome (tree, op description, rebased descendants, no-op) matches `jj restore --tool zs` at v0.47.0.
- Given an old `RestoreRequest` buffer without `tree`, when `zanshin_restore` runs, then it behaves exactly as before (paths arm).

## Spec Change Log

## Review Triage Log

### 2026-11-27 — Review pass
- verdicts: 20 findings — high 0, medium 0, low 15, false 5, maybe-false 0
- findings:
  - `[low]` `[reject]` (blind) The `tree`+`paths` refusal sits in the FFI reader with a literal text instead of `select_tree::PATHS_WITH_TREE`, and runs before the handle check — `RestoreTreeOptions` has no `paths`, so only the wire can combine them; reading the request before the handle is the existing pattern of every request reader (`read_diffedit_request`); sharing the constant would add public surface to `zanshin-jj`.
  - `[low]` `[reject]` (blind) A `right` without a `tree` is silently dropped and the paths arm runs — only a caller that builds a tree arm and forgets the tree meets it; the app always passes both; the fix is a new guard on both sides.
  - `[low]` `[patch]` (blind) `restore_tree`'s write tail copies `mutate::restore` without its "descendant pass MUST precede the commit" comment — added the one-line WHY comment.
  - `[low]` `[patch]` (blind) `Repo::restore` / `mutate::restore` docs still say whole-file only, "NO interactive/hunk selection" — both now point to the tree arm, `restore_tree`.
  - `[low]` `[reject]` (blind) `plan_restore` still cites `restore.rs` @ v0.46.0 — the citation is pre-existing and the file's other `restore` citations use the same pin; updating them is adjacent cleanup.
  - `[low]` `[reject]` (blind) The oracle has no `--from`/`--into` or `--restore-descendants` restore scenario — no caller uses the from/into form; the Rust suite covers both (`restore_tree_from_into_restores_from_froms_own_tree`, both descendant modes), and the descendant pass is the paths arm's and diffedit's parity-tested code.
  - `[low]` `[reject]` (blind) The documented `Backend` error for an unknown tree id has no test — the error comes from `SelectedTree::from_tree_id`, shared with diffedit's arm; a test adds no new path.
  - `[low]` `[reject]` (blind) `right` is parsed twice — diffedit's arm does the same; harmless, and the `?` on the second parse cannot fire.
  - `[low]` `[patch]` (blind) `RestoreCommand.tree` / `.right` are optional while every sibling is `required`, so a new construction site could drop the tree arm — made both `required`; the one call site already passed them.
  - `[false]` `[reject]` (blind) The app does not test a stale `right` on the new path — `Story 10.53: a change edited after the pick refuses the partial discard as jj.stale_selection` runs `GraphRestore` with `keep` through `_restoreTree`, which now calls `handle.restore`, and it passed.
  - `[false]` `[reject]` (blind) `take_precondition().is_none()` does not prove nothing was written — `refused` (rebase.rs:174) already asserts the op-log head is unchanged; the precondition check is the extra "no snapshot ran" witness diffedit's test uses.
  - `[low]` `[reject]` (edge) A non-empty `right` without `tree` reaches the paths arm with no staleness check — same as the blind row above.
  - `[low]` `[reject]` (edge) Dart drops `right` when `tree` is null — same root cause as the blind row.
  - `[low]` `[reject]` (edge) `tree` with `paths: ['']` (all paths) is refused — a meaningless combination for the tree arm, which takes no paths; the fix adds a special case.
  - `[low]` `[patch]` (edge) The `restore_tree` docs say to select with `from` = `from`, wrong when only `into` is given (the source is `@`) — `Repo::restore_tree`, `RestoreTreeOptions::tree` and `RepoHandle.restore` now say `from`, or `@`'s change id when only `into` is given, as `DiffeditOptions::tree` does.
  - `[low]` `[patch]` (verification-gap) The Dart `SelectTreeVerb.restore` wire arm is observed by no test — added `a_restore_scope_reaches_select_tree_for_the_restore_verb_only` (a restore-scoped broken `immutable_heads()` fails `selectTree(verb: restore)`, while `diffedit` and no verb succeed).
  - `[low]` `[patch]` (intent) The config-scope half of the item is shown only by the Rust command-map test — same root cause and fix as the verification-gap row.
  - `[false]` `[reject]` (intent) The oracle may not compare op descriptions — `STATE_ASPECTS` (`oracle/state.rs:37-56`) includes "op descriptions"; the three scenarios passed.
  - `[false]` `[reject]` (intent) The from/into form has no app caller or parity scenario — descriptive: the tree arm belongs to `restore` itself (the ledger's wording); Rust and FFI tests cover it.
  - `[false]` `[reject]` (intent) No `## Auto Run Result` and no `deferred-work.md` change yet — written at finalize; this pass adds no deferral, so `deferred-work.md` stays unchanged.

## Design Notes

The CLI's editor diffs `(to_tree, from_tree)` and the chosen hunks take the source side; Zanshin's `select_tree` diffs `(from_tree, to_tree)` and the listed sections take the destination side. Listing the complement of the pick against `left = from_tree` writes the same tree (Story 10.53's confirmed note), so the arm's `left` is the restore's source tree and only the orientation of the GUI choice differs — not the written tree, the op or the config scope.

`Repo::restore_tree` is a sibling of `Repo::restore` rather than a new parameter, so the paths arm's positional signature (about 30 callers, the oracle included) stays untouched; on the wire and in Dart it is one verb, `restore`, with an optional `tree`.

## Verification

**Commands (gate rule for this run, Ralph 2026-10-20: targeted checks only — no `cargo make test`, `test-full` or `coverage`):**
- `cargo test -p zanshin-jj --test it restore_tree::` and `--test it api_stability::`, `--test it content_ops::` -- expected: pass.
- `cargo test -p zanshin-jj --lib select_tree` / `diffedit` / `restore_tree` -- expected: pass.
- `cargo make codegen` -- expected: generated files updated and committed.
- `cargo test -p zanshin-ffi --lib select_tree` and `--test it repo_write_ffi::` / `select_tree_ffi::` / `ffi_abi_doc_sync::` -- expected: pass.
- `cargo test -p zanshin-parity --test oracle` -- expected: pass, new scenarios included.
- `cargo clippy -p zanshin-jj -p zanshin-ffi -p zanshin-parity --all-targets -- -D warnings`; `cargo fmt --all --check` -- expected: clean.
- `zanshin_core`: its worker tests for restore/select_tree/diffedit (pinned-env runner), `cargo make --allow-private test-core-analyze`, `dart format --set-exit-if-changed` -- expected: pass/clean.
- `app`: `cargo make test-app test/features/graph/graph_actions_test.dart`, `cargo make --allow-private test-dart-analyze`, `dart format --set-exit-if-changed lib test` -- expected: pass/clean.

**Checks run (2026-11-27) and outcomes:**
- `cargo test -p zanshin-jj --test it -- restore_tree:: api_stability:: content_ops:: diffedit::` -- 92 passed (before review); `restore_tree:: api_stability:: content_ops::` -- 82 passed after the review patches.
- `cargo test -p zanshin-jj --lib -- select_tree diffedit restore_tree repo::tests` -- 21 passed, before and after the patches.
- `cargo make codegen` (implementation run) -- `zanshin_ffi.h`, `bindings.dart`, `envelope_generated.rs`, `envelope_zanshin.ffi_generated.dart` regenerated and committed; `cargo make verify-codegen` after the commit -- no drift.
- `cargo test -p zanshin-ffi --test it -- repo_write_ffi:: select_tree_ffi:: ffi_abi_doc_sync::` -- 70 passed, before and after; `cargo test -p zanshin-ffi --lib -- select_tree` -- 3 passed.
- `cargo test -p zanshin-parity --test oracle` -- 573 passed (full run, before the patches); after the patches `-- restore_tree every_scenario` -- 4 passed.
- `cargo clippy -p zanshin-jj -p zanshin-ffi -p zanshin-parity --all-targets -- -D warnings` and `cargo fmt --all --check` -- clean, before and after.
- `zanshin_core`: `dart test test/worker/restore_tree_test.dart test/worker/select_tree_test.dart test/worker/diffedit_test.dart test/worker/mutate_test.dart` with the `test-core` pinned env -- 54 passed before, 55 after (the new restore-scope test); `dart format --set-exit-if-changed lib test` -- 0 changed; `cargo make --allow-private test-core-analyze` -- 0 findings in changed code.
- `app`: `cargo make test-app test/features/graph/graph_actions_test.dart` -- 64 passed, before and after; `cargo make --allow-private test-dart-analyze` -- 0 findings in changed code; `dart format --set-exit-if-changed lib test` -- 0 changed.
- Not run, per the run's gate rule: `cargo make test` / `test-full` / `coverage`. The new `restore_tree.rs` must reach the 80% floor at the loop's final gate; the Rust, FFI and Dart tests exercise its lines.

## Auto Run Result

Status: done

**Items.**
1. A partial Discard was written by diffedit (op-log `edit commit …`, config resolved for `diffedit`) — **fixed** (`664312ce6a674c53c07cb7e50ee9fc2bd03cff21`). Verified real: `_restoreTree` called `handle.diffedit` with `SelectTreeVerb.diffedit`, and the bridge had no restore tree arm. `jj restore` now has a tree arm through the whole bridge, and the inspector's partial Discard writes `restore into commit <hex>` with its selection resolved for `restore`, as `jj restore -i` does (parity-checked against `jj restore --tool zs`).

**Summary.** `zanshin_jj::Repo::restore_tree(&RestoreTreeOptions)` ports `cmd_restore` @ v0.47.0 with the GUI as its builtin diff editor: the paths arm's endpoint defaults (shared `restore_endpoints`), the rewritability guard, then stale `left` and stale `right` (`jj.stale_selection`), "Nothing changed." with no operation, descendants rebased or reparented, op `restore into commit <hex>`, under `cli_command::RESTORE`. `SelectTreeVerb::Restore` maps to `restore`. The wire appends `RestoreRequest.tree` / `.right` and `SelectTreeVerb.Restore`; `zanshin_restore` dispatches on `tree` and refuses `tree` with `paths`. `zanshin_core` gets `RepoHandle.restore(tree:, right:)` and `SelectTreeVerb.restore`; the app's `_restoreTree` uses them. No UI change.

**Files changed.**
- `crates/zanshin-jj/src/restore_tree.rs` (new) -- `RestoreTreeOptions`, argument check, the tree arm.
- `crates/zanshin-jj/src/mutate.rs` -- `restore_endpoints` shared by both arms; docs point to the tree arm.
- `crates/zanshin-jj/src/repo.rs`, `lib.rs`, `select_tree.rs`, `diffedit.rs` -- `Repo::restore_tree`, export, `SelectTreeVerb::Restore`, shared `STALE_RIGHT`.
- `schemas/envelope.fbs` + generated `zanshin_ffi.h`, `envelope_generated.rs`, `bindings.dart`, `envelope_zanshin.ffi_generated.dart` -- the appended fields and verb.
- `crates/zanshin-ffi/src/repo.rs`, `select_tree.rs` -- dispatch, refusal, verb mapping.
- `docs/ffi-abi.md`, `docs/rust-error-codes.md` -- the tree arm, verb and error code.
- `packages/zanshin_core/lib/src/ffi/mutate.dart`, `ffi/select_tree.dart`, `worker/commands.dart`, `worker/isolate.dart`, `worker/handle.dart` -- the arm across the worker.
- `app/lib/src/features/graph/graph_actions.dart` -- `_restoreTree` calls `handle.restore`.
- Tests: `crates/zanshin-jj/tests/it/restore_tree.rs` (new, 7), `api_stability.rs`, `repo.rs` unit tables, `restore_tree.rs` unit test; `crates/zanshin-ffi/tests/it/repo_write_ffi.rs` (tree round trip, `tree`+`paths`); `crates/zanshin-parity/tests/oracle/scenarios.rs` + `main.rs` (3 scenarios, count 508); `packages/zanshin_core/test/worker/restore_tree_test.dart` (new), `select_tree_test.dart` (restore scope); `app/test/features/graph/graph_actions_test.dart` (op description).

**Review findings.** 20 findings (high 0, medium 0, low 15, false 5). Patched 7 rows in 5 entries (all low): the descendant-pass comment, stale "whole-file only" docs, the into-only selection docs, required `RestoreCommand` fields, a Dart restore-scope test. Deferred: none, so `deferred-work.md` is unchanged. Rejected 13, each with its reason in the triage log (5 false; 8 low: FFI-side refusal text, `right` without `tree` twice, `paths: ['']`, the v0.46.0 citation, oracle from/into, the unknown-tree test, the double parse).

**Follow-up review recommendation:** false. Patched by entry verdict: low 5; no high, no medium.

**Verification.** See Verification › Checks run.

**Residual risks.**
- A `right` sent without `tree` is ignored and the paths arm runs (rejected: no caller does it).
- The stale-`right` message says "target's tree" (shared with diffedit) where restore means the destination.
- `restore_tree.rs` is a new file; its coverage is first measured at the loop's final gate.
