---
title: 'Story 14.21 closing run: the oracle sees the split labels and the second workspace'
type: chore
ticket: ''
created: '2026-12-02'
status: built
baseline_revision: '65d2630203b813ea4504f81dc743115432d7c79e'
route: oneshot
route_source: auto
risk: low
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context: []
warnings: []
deferred: []
---

<intent-contract>

## Intent

**Problem:** Three items Story 14.21 deferred. (1) No oracle scenario lets the conflict labels `squash_split.rs` sets by hand reach a result, so a wrong label there stays green. (2) The `working-copy operation` aspect reads only the workspace at the repo root, so a scenario's `../ws2` working copy is never compared. (3) A doc comment in `new_insert.rs` cites a v0.46.0 Git-backend refusal of a root merge that jj 0.47.1 no longer has.

**Approach:** (1) Add a parallel-split scenario with a `--tool` selection on a conflicted, executable file: the tool keeps the left text with the right's `+x` (Zanshin: `FileChoice::ModeAndHunks(vec![])`), so the remaining commit is a five-term conflict that keeps the split's hand labels (verified with jj 0.47.1). The squash's hand labels are only used by a path selection, where `restore_tree` drops them; no selection makes them observable, so that half is rejected. (2) The aspect lists the default workspace and, when it exists, `../ws2`. (3) Correct the comment.

</intent-contract>

## Tasks & Acceptance

- [x] `crates/zanshin-parity/tests/oracle/main.rs` -- add a self-test: two CLI-built repos with `../ws2`, one with `jj util snapshot` run in `ws2` (moves only ws2's working-copy operation), must differ in exactly `working-copy operation`; register the new scenario id.
- [x] `crates/zanshin-parity/tests/oracle/state.rs` -- `working_copy_operation` covers `../ws2` too.
- [x] `crates/zanshin-parity/tests/oracle/scenarios.rs` -- scenario `split_parallel_tool_conflict` in `conflict_result_scenarios`; update that function's doc comment.
- [x] `crates/zanshin-jj/tests/it/new_insert.rs` -- correct the stale comment (and the test name that repeats it).

**Acceptance Criteria:**
- Given the two repos of the self-test, when both are captured, then `compare` reports exactly `working-copy operation`.
- Given the hand labels of the parallel split (`squash_split.rs` `split_builders`) changed, when `split_parallel_tool_conflict` runs, then it fails on `conflict labels`; with them restored it passes.
- Given the whole oracle, when it runs after the change, then every scenario passes (or a new divergence is fixed or ledgered).

## Implementation Notes

Oneshot: test-only changes in the oracle plus one comment, well under 100 lines.

- Item 1 verified: the squash's hand labels (`squash_split.rs` `plan_squash`, the `labels` passed to `SelectedTree::from_paths`) are used only for a path selection, where `restore_tree` (`lib/src/rewrite.rs:67-122` @ v0.47.1) drops them; a tool selection goes through `SelectedTree::from_tree_id` and ignores them. No scenario can make them observable, so that half is rejected. The split's hand labels (`split_builders`, parallel) survive when the selection differs from both the parent and the conflicted target at a path: checked first with the stock jj 0.47.1 (`jj split -r D --parallel --tool zs`, the tool writing the left text and keeping `+x`) — the remaining commit became a five-term conflict labelled `(parents of split revision)`.
- New scenario `split_parallel_tool_conflict` (setup `CONFLICTED_MODE_TOOL`); Zanshin selects with `FileChoice::ModeAndHunks(vec![])` through a new `select_f_txt_of` (revision-aware form of `select_f_txt`). `every_scenario_has_a_test`'s pinned count moved 513 → 514.
- Item 2: `state.rs::working_copy_operations` lists `default=<op>` and, when `../ws2/.jj` exists, `ws2=<op>`. The full oracle ran with it: no scenario on `../ws2` diverged, so Zanshin already matches there.
- Item 3: comment and test name of `a_broken_template_refuses_a_root_merge` (was `..._before_the_git_backend`) corrected to v0.47.1 (`new.rs:217-221`: the template is parsed before the commit write at `:237`).
- Review patches (commit `03c51593`): the aspect also lists `../ws3` (used by `ADD_WS2_WS3`), and reads `../ws2`/`../ws3` only when their `.jj/repo` pointer canonicalizes to this repo's `.jj/repo` — beside a creation target `..` is the shared temp dir, and a broken pointer is skipped instead of panicking. Self-tests now pin the values (`snapshot_one_workspace`, `divergence_values`): ws2, the default workspace, ws3, and a foreign repo at `../ws2`. Doc comments name `split_builders`/`plan_squash`, give the `labels_by_term` reason, and `ws2_read_back`'s no longer claims the aspects miss ws2's operation. The ws3 self-test describes ws3 (`-m W3`): with two undescribed `@`s on one parent the `(empty)#3`/`#4` labels swap between repos (seen once in a witness run).

## Plan Change Log

## Review Triage Log

### 2026-12-02 — Review pass
- verdicts: 22 findings — high 0, medium 0, low 16, false 6, maybe-false 0
- findings:
  - `[low]` `[patch]` (blind-hunter) the aspect hard-codes `../ws2` and misses `../ws3` of `ADD_WS2_WS3` — added `ws3`; witness `a_third_workspace_s_working_copy_operation_shows`.
  - `[low]` `[patch]` (blind-hunter) a `../ws2/.jj` that cannot be loaded makes every capture panic — the pointer check skips a directory whose `.jj/repo` does not lead to this repo.
  - `[low]` `[patch]` (blind-hunter) the entries are directory labels, the doc said workspaces — doc now says "each workspace directory ... labelled by the directory".
  - `[low]` `[patch]` (blind-hunter) `ws2_read_back`'s doc claims the aspects do not cover ws2's operation — reworded.
  - `[low]` `[patch]` (blind-hunter) the self-test checks only which aspect differs — it now asserts both values; three sibling self-tests added.
  - `[false]` `[reject]` (blind-hunter) the self-test drops the snapshot's result — `driver::jj(...).ok()` is `CliRun::ok`, which asserts success with the CLI's stderr (`driver.rs:18-24`).
  - `[low]` `[patch]` (blind-hunter) "wins" lacks its competitor and the root-merge claim lacks a cite — comment names the unresolvable alias, cites `git_backend.rs:1344-1347` and the sibling test, and `new.rs:237`.
  - `[low]` `[patch]` (blind-hunter) "it" in the `conflict_result_scenarios` doc refers to two things — doc names `split_builders` and `plan_squash`/`split`.
  - `[low]` `[patch]` (blind-hunter) nothing marks the new scenario as the only guard of `split_builders`' labels — doc says "the only scenario whose result does".
  - `[low]` `[patch]` (edge-case) beside a creation target (`target ""`) `../ws2` is `$TMPDIR/ws2` — pointer check; witness `a_foreign_ws2_beside_the_repo_is_not_read`.
  - `[low]` `[patch]` (edge-case) a broken or foreign `.jj/repo` pointer panics the capture — same pointer check as above.
  - `[low]` `[reject]` (edge-case) two different off-chain operations both render `op:?` — the naming scheme predates this change and applied to the default entry already; it needs both sides recorded at different operations that are neither new nor on the `before` first-parent chain, and a content-derived name adds a naming scheme for it.
  - `[low]` `[patch]` (verification-gap) no self-test guards the default workspace's entry — added `the_default_workspace_s_working_copy_operation_shows` (only the default entry differs: `default=op:before~3` vs `default=head`).
  - `[false]` `[reject]` (intent-alignment) `squash_conflict`/`split_conflict` were left unchanged — the defect was that no scenario's result keeps the hand labels; the added scenario is that scenario, and the two keep covering what their doc says.
  - `[false]` `[reject]` (intent-alignment) the squash rejection is reasoned, not shown, for conflicted inputs — `MergedTree::labels_by_term` (`jj-core` `merged_tree.rs:148-166`) uses the passed label only for a resolved tree; a conflicted input keeps its own labels. A conflict in the result needs a conflicted input at a path; at a matched path the destination and base terms are equal, so `resolve()`'s `simplify_with` cancels them; at an unmatched path base and source are absent. So the hand labels never reach a result, conflicted inputs included.
  - `[low]` `[patch]` (intent-alignment) the split's own path-selection labels (`squash_split.rs:745-751`) go unmentioned — doc now covers `plan_squash` and `split`.
  - `[low]` `[reject]` (intent-alignment) only `"parents of split revision"` was witnessed — `"selected changes for split"` is now witnessed too (see Witnesses). The target label `"split revision (…)"` applies only to a resolved target (`labels_by_term`); keeping it needs a resolved target over a conflicted parent with a tool selection different from both, and that file's left side materializes conflict markers that carry commit ids, so no fixed tool output equals a Zanshin section selection in both repos. Not buildable without a new mechanism.
  - `[low]` `[patch]` (intent-alignment) the scope is hard-coded to `../ws2` — `../ws3` added; no scenario uses another workspace path.
  - `[low]` `[reject]` (intent-alignment) old operations collapse to `op:?` — same as the edge-case row above.
  - `[false]` `[reject]` (intent-alignment) every scenario's value changes from `head` to `default=head` — both sides get the same form, the full oracle passed (593).
  - `[false]` `[reject]` (intent-alignment) the test rename goes past the comment — the old name repeated the same stale claim; the plan's task names it.
  - `[false]` `[reject]` (intent-alignment) `## Auto Run Result` missing — written at Finalize, as the workflow orders.

## Verification

**Commands:**
- `cargo test -p zanshin-parity --test oracle` -- expected: all pass.
- `cargo test -p zanshin-jj --test it new_insert::` -- expected: all pass.
- `cargo clippy -p zanshin-parity --all-targets -- -D warnings`, `cargo clippy -p zanshin-jj --all-targets -- -D warnings`, `cargo fmt --all --check` -- expected: clean.

**Verification notes:**
- `cargo test -p zanshin-parity --test oracle` (whole oracle): 589 passed, 1 failed — `every_scenario_has_a_test` on the pinned count (514 vs 513); count updated, then `every_scenario_has_a_test`, `a_second_workspace_s_working_copy_operation_shows`, `every_captured_aspect_is_listed`, `identical_cli_built_repos_capture_equal` re-run: all pass. `split_parallel_tool_conflict`, `split_conflict`, `squash_conflict` and every `../ws2` scenario passed in the full run.
- `cargo test -p zanshin-jj --test it new_insert::`: 23 passed.
- `cargo clippy -p zanshin-parity --all-targets -- -D warnings`, `cargo clippy -p zanshin-jj --all-targets -- -D warnings`: clean.
- `cargo fmt --all --check`: clean (after one `cargo fmt --all`).
- After the review patches: `cargo test -p zanshin-parity --test oracle` (whole oracle): 593 passed, 0 failed; the four `working-copy operation` self-tests run three times in a row: all green; `cargo test -p zanshin-jj --test it new_insert::`: 23 passed; both clippy runs and `cargo fmt --all --check`: clean.
- Full gate not run, per the loop's gate rule.

**Witnesses:**
- `a_third_workspace_s_working_copy_operation_shows`, with the list back to `["ws2"]`: `left: []`, `right: [("working-copy operation", "default=head  ws2=op:before~3  ws3=op:before~1", "default=head  ws2=op:before~3  ws3=head")]`.
- `a_foreign_ws2_beside_the_repo_is_not_read`, with the old `.jj`-exists filter: `left: "default=head  ws2=op:?"`, `right: "default=head"`.
- `split_parallel_tool_conflict`, with `"selected changes for split"` changed to `"... WITNESS"`: `UNEXPECTED conflict labels` (zanshin `"selected changes for split WITNESS (from change:F commit:F \"F\")"`). Restored afterwards.
- `the_default_workspace_s_working_copy_operation_shows` guards the default entry the change kept; it passes on the old code too (no behaviour change to witness).
- `a_second_workspace_s_working_copy_operation_shows`, before the `state.rs` change: `assertion left == right failed` — `left: []`, `right: ["working-copy operation"]`.
- `split_parallel_tool_conflict`, with `split_builders`' label `"parents of split revision"` changed to `"parents of split revision WITNESS"`: `UNEXPECTED conflict labels` (zanshin `... "change:E commit:E \"E\" (parents of split revision WITNESS)"` vs cli `... (parents of split revision)`); `split_conflict` and `squash_conflict` stayed green under the same change. Label restored afterwards.
- Item 3 changes no behaviour (a comment and a test name).

## Auto Run Result

Status: built

**Items:**
1. Fixed in part (`184e8149d08f9ecf87f6946bb4fd34d05b78bdd1`, review fixes `03c51593e12e5e434bc427d647df84bc94514000`), rejected in part. The parallel split's hand labels (`split_builders`) now reach a compared result: new scenario `split_parallel_tool_conflict` (a `--tool` selection that keeps only the `+x` of a conflicted file, so the remaining commit is a five-sided conflict); changing `"parents of split revision"` or `"selected changes for split"` turns it red. Rejected: the hand labels `plan_squash` and `split` pass to `SelectedTree::from_paths` for a path selection cannot reach any result — `restore_tree` gives them only to resolved inputs (`MergedTree::labels_by_term`), and those terms cancel on simplification; a tool selection never uses them. Also rejected: the target label `"split revision (…)"` needs a resolved target over a conflicted parent, where the tool's view of the parent carries commit ids, so no selection is identical in both repos.
2. Fixed (`184e8149d08f9ecf87f6946bb4fd34d05b78bdd1`, review fixes `03c51593e12e5e434bc427d647df84bc94514000`): the `working-copy operation` aspect lists `default=…`, and `ws2=…`/`ws3=…` for `../ws2`/`../ws3` when their `.jj/repo` leads back to this repo. The full oracle (593) passes with it, so Zanshin already matched on the second workspaces.
3. Fixed (`eb0ad925fce0ca6638c8c0eb74a6bb234ee86db8`, cite added in `03c51593e12e5e434bc427d647df84bc94514000`): the comment now cites v0.47.1 (`new.rs:217-221` before the write at `:237`; the Git backend drops the root parent); the test is renamed `a_broken_template_refuses_a_root_merge`.

**Files changed:**
- `crates/zanshin-parity/tests/oracle/state.rs` -- `working_copy_operations`: the default workspace plus `../ws2`/`../ws3` of this repo.
- `crates/zanshin-parity/tests/oracle/scenarios.rs` -- `CONFLICTED_MODE_TOOL`, `split_parallel_tool_conflict`, `select_f_txt_of`; doc comments.
- `crates/zanshin-parity/tests/oracle/main.rs` -- scenario registered (count 514), four `working-copy operation` self-tests.
- `crates/zanshin-jj/tests/it/new_insert.rs` -- comment and test name.

**Review:** four lenses, 22 findings — 16 low, 6 false. Patched 12 low (ws3, the `.jj/repo` pointer check, value-asserting self-tests and the default-entry guard, doc comments, the `new_insert` cite). Rejected 4 low: the `op:?` collapse for off-chain operations (two rows; predates this change, a new naming scheme for a rare case) and the unbuildable `"split revision (…)"` witness, plus the squash path-selection labels (`false`, proven above). Rejected 6 false (reasons in the Review Triage Log). Nothing deferred. Follow-up review recommended: false (patched: high 0, medium 0, low 12).

**Verification:** whole parity oracle 593 passed; `new_insert::` 23 passed; clippy for `zanshin-parity` and `zanshin-jj` and `cargo fmt --all --check` clean. Witnesses listed under Verification. Full gate not run, per the loop's gate rule.

**Residual risk:** `op:?` still names every operation that is neither new nor on the `before` first-parent chain, for every workspace entry; a workspace directory other than `ws2`/`ws3` is not compared (no scenario uses one).
