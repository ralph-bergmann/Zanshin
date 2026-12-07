---
title: 'The parity oracle compares what its scenarios claim'
type: bugfix
ticket: '21'
created: '2026-12-02'
status: done
baseline_revision: '30953c2862008c43bece770842ea919cfb477092'
route: full
route_source: auto
risk: medium
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/project-context.md'
warnings: [oversized]
deferred:
  - summary: >-
      Proposal (story Boundaries): compare commit predecessors, signatures, the operation's hostname and username, the kind of a refusal beyond the expected outcome, the executable bit in every scenario (T25), and add scenarios for the verbs and options that have none.
    evidence: |-
      Out of this story's scope. Cost data from criterion 1: the five aspects this story added (remote bookmarks, remote tags, local tags, conflict labels, working-copy operation) needed 0 ledger entries over all 513 scenarios, so further aspects are likely cheap. Hostname and username are pinned by `TEST_ENV` on both sides; predecessors and signatures need a label scheme of their own.
    location: >-
      crates/zanshin-parity/tests/oracle/state.rs (STATE_ASPECTS)
    severity: low
    resolved: >-
      2026-12-07 — handed on: Story 14.30.
  - summary: >-
      The conflict labels `squash_split.rs` sets by hand for a path selection never reach a result, so `squash_conflict` and `split_conflict` compare jj-lib's and the parents' labels, not those.
    evidence: |-
      Witness run: changing the hand labels at `squash_split.rs:311-313` and `:851-860` left both scenarios green. `restore_tree` (`lib/src/rewrite.rs:67-122` @ v0.47.1) merges the destination, the base and the source; for a path selection the destination and base terms cancel, and jj-lib's own comment says the labels of resolved inputs are dropped on simplification. The parallel split's own labels survive only when merging the selection out of the revision conflicts, which a path selection never does; it needs a `--tool` selection built for it (unverified which hunk shape does it), and no tool scenario builds one.
    location: >-
      crates/zanshin-parity/tests/oracle/scenarios.rs (conflict_result_scenarios)
    severity: low
    resolved: >-
      2026-12-02 — fixed in part (plan-14-21-closing-run, commits 184e8149, 03c51593): new scenario `split_parallel_tool_conflict` compares the parallel split's hand labels; rejected for the squash and path-split labels, which jj-lib drops on simplification so no selection can show them.
  - summary: >-
      The `working-copy operation` aspect covers only the workspace at the repo root, not a second workspace (`../ws2`) a scenario acts on.
    evidence: |-
      `state.rs::working_copy_operation` loads only the workspace at `root`. Scenarios on `../ws2` (`workspace_add_*`, `update_stale_*`, the colocation child scenarios, `redo_cross_workspace*`) never compare that workspace's recorded operation; `working copies (all workspaces)` compares only the commits. The story's "the working copy" allows the narrow reading (review pass, edge-case and blind lenses).
    location: >-
      crates/zanshin-parity/tests/oracle/state.rs (working_copy_operation)
    severity: low
    resolved: >-
      2026-12-02 — fixed (plan-14-21-closing-run, commits 184e8149, 03c51593): the aspect now lists default, ws2 and ws3 when their repo pointer leads back to this repo.
  - summary: >-
      A stale doc comment in zanshin-jj says the CLI refuses a root merge at its commit write.
    evidence: |-
      `crates/zanshin-jj/tests/it/new_insert.rs:500-503` (`a_broken_template_refuses_a_root_merge_before_the_git_backend`) cites `new.rs` @ v0.46.0 for a Git-backend refusal that jj 0.47.1 no longer has (`jj-git-backend` `git_backend.rs:1344-1347` drops the root parent; `refusal_order.rs::a_merge_with_the_root_succeeds_on_both_sides`). Pre-existing, outside this story's files (review pass, verification-gap lens).
    location: >-
      crates/zanshin-jj/tests/it/new_insert.rs:500
    severity: low
    resolved: >-
      2026-12-02 — fixed (plan-14-21-closing-run, commits eb0ad925, 03c51593): the comment cites v0.47.1; the test is renamed `a_broken_template_refuses_a_root_merge`.
---

<intent-contract>

## Intent

**Problem:** The parity oracle (`crates/zanshin-parity/tests/oracle/`) captures no remote refs, local tags, conflict labels of non-`@` commits, or the operation the working copy is recorded at, and no scenario states its expected outcome; so scenarios named for those effects (or `_refused` / `_noop`) cannot fail on them (findings D35–D43, T20–T24 of the 2026-11-30 review, §10.6 and §11.5).

**Approach:** Add the missing aspects to the captured state, an expected outcome (done / no-op / refused) per scenario, a compared return value for the five read scenarios, two conflict-ending scenarios, fixed timestamps for the timestamp scenarios, and the harness self-guards; pin every `jj-*` crate exactly. Fix every new divergence the added aspects show, or ledger it with a reason.

## Boundaries & Constraints

**Always:**
- Reproduce each finding first (C1). A finding that does not reproduce gets no fix; record it with its reason in `## Auto Run Result`.
- Every witness of criteria 1, 2, 4, 5 and 7 is seen failing once against a temporary break (or the missing change) and then put back; the break never stays in the tree. Record name + failure line under `## Verification` → "Witnesses".
- A new divergence the added aspects show is fixed in `zanshin-jj` to match the CLI when the cause is a contained difference (CLI parity is decided, C3), else ledgered in `ledger.rs` with reason and reference AND added to frontmatter `deferred:`.
- The oracle still runs the stock CLI at the `jj-cli` pin. A scenario that passes today and whose name matches its outcome still passes.
- Edit with Edit/Write only; the large `main.rs` id list is rewritten with Write.

**Never:**
- No full gate (`cargo make test` / `test-full` / `coverage`) — the story loop runs it.
- Not in this story (story Boundaries): commit predecessors, signatures, operation hostname/username, the kind of a refusal beyond the expected outcome, the executable bit in every scenario (T25), scenarios for verbs and options that have none. List them as a proposal in `deferred:` with the ledger-entry count criterion 1 cost.
- Do not lower a ledger value to make a scenario pass without a reason; do not delete the three root-merge rows (decision D38: rewrite them).
- No new crate dependency besides the `jj-*` pins.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Remote ref differs | `op_revert --what remote-tracking` broken to leave `b-mark@origin` | `op_revert_what_remote_tracking` fails on a remote-bookmark aspect | panic message names the aspect |
| Label differs | `revert.rs` label text changed | `revert_conflict` fails on the conflict-labels aspect | — |
| WC op stale | `check_out` skipped after a describe | `describe_gui_text` fails on the working-copy-operation aspect | — |
| Wrong expectation | `revert_root_merge_*` expected `Refused` | fails: both sides succeed | panic names expected vs observed |
| Sides disagree on outcome | Zanshin refuses, CLI succeeds | the existing `outcome` / `ops written` divergence reports it; the expected-outcome check stays silent | ledger handles it |
| Creation scenario | `git init` / `clone` | outcome is `Refused` or `Done` (a creation always writes) | — |
| Duplicate scenario id | two table entries with one id | `every_scenario_has_a_test` fails on the length check | — |

</intent-contract>

## Code Map

- `crates/zanshin-parity/tests/oracle/state.rs` -- `STATE_ASPECTS`, `capture_async`, `commit_aspects`, `view_aspects`, `operation_aspects`, `id_names`, `normalize_short_ids`. Add the new aspects here. jj-lib 0.47.1 view APIs: `all_remote_bookmarks()`, `all_remote_tags()` (yield `(RemoteRefSymbol, &RemoteRef)` with `.target` and `.state`), `local_tags()`; tree labels: `commit.tree().labels().as_slice()` (see `zanshin-jj/src/select_tree.rs:221`). Working-copy op: load the workspace as `scenarios.rs::load_workspace` / `wc_op_label` do (`workspace.working_copy().operation_id()`).
- `crates/zanshin-parity/tests/oracle/compare.rs` -- `Outcome` (5 literals: here and `git_scenarios.rs:418`), `OUTCOME_ASPECTS`, `cli_outcome`.
- `crates/zanshin-parity/tests/oracle/harness.rs` -- `run_scenario`, `run_creation`: where outcome aspects, `extra` and the new expected-outcome check and `value` aspect go.
- `crates/zanshin-parity/tests/oracle/main.rs` -- `parity!` macro + the 511-id list, `SCENARIO_IDS`, `defined_ids`, `every_scenario_has_a_test` (asserts 511), `pinned_jj_command_carries_the_hermetic_env`.
- `crates/zanshin-parity/tests/oracle/scenarios.rs` -- `Scenario` struct (`:78`), `simple`, `colocation_outcome` (`:5568`), colocation scenarios (`:5624`), interdiff short-prefix scenarios (`:3296`, `:3329`), `author_timestamps` (`:4326`), metaedit timestamp scenarios (`:4423`, `:4458`), `describe_environment_trailers` (`:2924`, describes `@-`), `ENVIRONMENT_TRAILERS` (`:541`), `revert_root_merge_refused`, `revert_conflict`, squash/split scenario groups (for T23).
- `crates/zanshin-parity/tests/oracle/git_scenarios.rs` -- `creation_read_back` (`:367`, `bookmarks` not `.ok()`ed), `push_outcome` (`:416`), `push` helper, `push_dry_run` (`:557`).
- `crates/zanshin-parity/tests/oracle/refusal_order.rs` -- header (`:7-10`) and the three root-merge rows (`:167-168`, `:191-192`, `:215-216`).
- `crates/zanshin-parity/tests/oracle/driver.rs` -- `command` (`:42`).
- `crates/zanshin-parity/tests/oracle/ledger.rs` -- `LEDGER`; new entries for divergences not fixed.
- `crates/test-helpers/src/lib.rs` -- `TEST_ENV` (`:76`), `pin_test_env` (`:115`), `ref_target` (`:739`). jj builds a conflicted ref without removes: `RefTarget::from_legacy_form([], [c1, c2])` (`core/src/refs.rs:324` @ v0.47.1).
- `crates/zanshin-jj/src/revert.rs:155-183`, `squash_split.rs:311-313,747-751,851-860`, `select_tree.rs` -- the hand-set conflict labels; witness/fix targets only.
- `crates/zanshin-jj/src/op_log.rs:325-345` -- restore/revert `what`; witness target for criterion 1. `crates/zanshin-jj/src/mutate.rs:946-964` (`finish_transaction`'s `check_out`) -- witness target for criterion 4. `crates/zanshin-jj/src/metaedit.rs:203` -- witness target for criterion 7.
- `Cargo.toml` `[workspace.dependencies]`, `crates/zanshin-parity/Cargo.toml` `[dependencies]` -- jj pins. `Cargo.lock` holds 9 jj crates at 0.47.1: jj-cli, jj-core, jj-core-proc-macros, jj-default-index, jj-dsl, jj-frontend, jj-git-backend, jj-lib, jj-local-util.
- `_bmad-output/project-context.md:229-235` -- pin-bump step (1).

## Tasks & Acceptance

**Execution:**
- [x] `crates/test-helpers/src/lib.rs` -- add `pub const UNSET_ENV: [&str; 4] = ["JJ_EDITOR", "JJ_TIMESTAMP", "JJ_OP_TIMESTAMP", "JJ_RANDOMNESS_SEED"]`; `pin_test_env` removes them; `ref_target` builds a conflict with no removes; fix the doc comment at `:69-75` -- D42, D40.
- [x] `crates/zanshin-parity/tests/oracle/driver.rs` -- `command` calls `env_remove` for each `UNSET_ENV` name; extend `pinned_jj_command_carries_the_hermetic_env` (main.rs) to assert each is removed (seen red first) -- D42.
- [x] `crates/zanshin-parity/tests/oracle/state.rs` -- new aspects: `remote bookmarks` and `remote tags` (`name@remote=<targets> <tracked|new>`), `local tags`, `conflict labels` (every conflicted non-root commit, labels with 8-char ids named through before- and after-labels, unknown ones as `commit:?` / `change:?`), `working-copy operation` (`head`, else the op's name from `id_names`, else `op:?`); expose whether a side wrote a non-snapshot operation for the expected-outcome check -- D35, D36, T20.
- [x] `crates/zanshin-parity/tests/oracle/compare.rs`, `harness.rs`, `main.rs` -- `enum Expect { Done, NoOp, Refused }`; the `parity!` list carries one per id (`describe_gui_text => Done,`); the harness fails with "both sides <observed>, the scenario expects <expected>" when the sides agree on another outcome; fill all entries from today's runs (temporary print, then remove it) -- T21.
- [x] `compare.rs`, `scenarios.rs`, `git_scenarios.rs`, `harness.rs` -- `Outcome.value: Option<String>`, `Scenario.cli_value: Option<fn(&CliRun) -> String>`, aspect `value` (in `OUTCOME_ASPECTS`) compared when `cli_value` is set; set it for both colocation-status scenarios, both short-prefix interdiff scenarios (CLI argv may add `--summary`; Zanshin renders the same lines), and `push_dry_run` as the fifth (the plan the CLI prints vs `GitPushOutcome`) -- T22. If push_dry_run does not fit, name another or say why none fits in Implementation Notes.
- [x] `scenarios.rs` -- metaedit timestamp scenarios get a setup step that sets `@`'s author timestamp to a fixed time before 2001-09-09; `describe_environment_trailers` describes `@` (CLI `describe -m T`); add a squash and a split scenario whose result is conflicted, through the paths that set labels by hand (`squash_split.rs`); rename `revert_root_merge_refused` to say both sides succeed (e.g. `revert_root_merge_succeeds`) -- D37, T24, T23, D38.
- [x] `refusal_order.rs` -- drop the three root-merge rows from the refusal tables and add one test that a merge with the root commit succeeds on both sides for `revert`, `duplicate` and `new` on a plain BASE repo; header says jj 0.47.1 no longer refuses it (the Git backend drops the root from the parents, `jj-git-backend` `git_backend.rs:1344-1347` @ 0.47.1) -- D38.
- [x] `compare.rs` / `main.rs` -- small `#[test]`s for the I/O matrix rows that the witnesses do not leave standing: the expected-outcome check as a pure function (agree on another outcome → a problem; sides disagree → none; agree on the expected → none), the creation rule (`Refused` / `Done`), and the duplicate-id length check over an id list with a duplicate -- matrix coverage.
- [x] `main.rs` -- `every_scenario_has_a_test` also asserts `scenarios().len() + CREATION_SCENARIOS.len() == SCENARIO_IDS.len()`; update 511 to the new count -- D39.
- [x] `git_scenarios.rs` -- `creation_read_back` `.ok()`s the bookmark list -- D43.
- [x] `Cargo.toml`, `crates/zanshin-parity/Cargo.toml`, `main.rs` -- exact `=0.47.1` pins for the seven other jj crates in `[workspace.dependencies]` and as `{ workspace = true }` in zanshin-parity `[dependencies]` with a `# WHY:`; a test that reads `Cargo.lock` and both manifests and fails when a `jj-*` crate in the lock lacks either -- D41.
- [x] `_bmad-output/project-context.md` -- pin-bump step (1) names all nine crates -- D41.
- [x] `ledger.rs` / `zanshin-jj` -- triage every new divergence of the full oracle run (fix or ledger + `deferred:`).
- [x] this plan -- the scenarios whose name and expected outcome disagree, listed for Ralph in Implementation Notes; the Boundaries proposal in `deferred:`.

**Acceptance Criteria:**
- Given op_revert's remote-tracking restore temporarily broken to leave `b-mark@origin` different, when `op_revert_what_remote_tracking` runs, then it fails on a remote-ref aspect.
- Given `revert.rs`'s label text temporarily changed, when `revert_conflict` runs, then it fails on `conflict labels`; and the new squash and split conflict scenarios compare labels on both sides.
- Given `check_out` temporarily skipped after describe, when `describe_gui_text` runs, then it fails on `working-copy operation`.
- Given `revert_root_merge_*` expected `Refused`, when it runs, then it fails because both sides succeed.
- Given Zanshin's author-timestamp update temporarily dropped, when `metaedit_update_author_timestamp` runs, then it fails.
- Given the five value scenarios, when the returned value differs, then the `value` aspect differs.
- Given every scenario, when `cargo test -p zanshin-parity --test oracle` runs, then all pass, with each new divergence fixed or ledgered.
- Given `Cargo.lock`, when the pin test runs, then every `jj-*` crate there is pinned `=0.47.1` and a direct dependency.

## Implementation Notes

- New aspects found no new divergence: the full oracle run with them (and the expected-outcome check off, printing each side's observed outcome) passed all 588 tests, and both sides agreed on the outcome in all 513 scenarios. No `zanshin-jj` fix and no ledger entry was needed.
- Expected outcomes were filled from that run (502 in-process scenarios through a temporary print in `harness::run`, the 11 `own_process` ones by running each child directly); the print is removed. Counts: 333 `Done`, 63 `NoOp`, 106 `Refused` in-process; own-process 4 `Done`, 7 `Refused`.
- For Ralph — scenarios whose name and expected outcome disagree:
  - `bookmark_set_noop` → `Done`: both sides write `point bookmark b-mark to commit …` although `b-mark` already points at B (checked by hand with the pinned `jj`). Rename (e.g. `bookmark_set_same_target`) or keep?
  - `undo_no_change` → `Done`: the undo itself writes nothing, but the start-up import writes `import git head` (Git HEAD made unborn in the setup), which the `Done` rule counts. Rename, or should the rule ignore the start-up import?
  - `file_list_without_working_copy` and `commit_without_working_copy` → `Done` (found in review): after `workspace forget` in the colocated BASE repo, the start-up `import git head` gives `default` a new working-copy commit, so the read lists a.txt/b.txt/c.txt and nothing runs "without a working copy" (checked by hand with the pinned `jj`). The scenario comment claimed a refusal; it is corrected. Rename, or build the scenarios on a non-colocated repo so they test what the name says?
  - Names that describe the input, not the outcome (`commit_unchanged_path`, `split_none_selected`, `squash_plan_edited_unchanged`, `split_edited_unchanged`, `file_chmod_unmatched`, `push_unmatched_remote`, `fetch_unmatched_remote`) are `Done` and are left as they are.
- Value scenarios: both colocation-status scenarios (stdout vs `GitColocationStatus` rendered as the CLI prints it), both short-prefix interdiff scenarios (CLI argv gains `--summary`; Zanshin renders `<A|M|D> <path>` lines), and `push_dry_run` (the CLI's "Changes to push to …" plan lines on stderr vs `GitPushOutcome`'s pushed refs). The harness cuts full 40-hex ids in a value to 12 characters, which the state's normalization names by label.
- `squash_conflict` / `split_conflict` live in `conflict_result_scenarios()` (`revert_scenarios()` grew past clippy's 100 lines). Both results are conflicted and their labels are compared, but the labels set by hand in `squash_split.rs` do not reach the results (see `deferred`). Story criterion 2's third clause, checked by reading at v0.47.1 (review pass): `squash_split.rs:851-860` uses the CLI's strings verbatim (`"parents of split revision"`, `"selected changes for split"`, `"split revision"`, `format!("split revision ({})", …)`, `cli/src/commands/split.rs:330-339`); `:311-313` and `:747-749` call `parents_conflict_label()` / `conflict_label()` as the CLI's `squash.rs:519-520` and `split.rs:574-575` do; `select_tree.rs` sets no label text of its own (it carries each tree's `labels()` through).
- Findings reproduced (C1), from the witnesses below: D36 and T20 diverged ONLY on the new aspect, so the old oracle could not see them; T22 likewise only on `value`; T21 by construction (`revert_root_merge_refused` passed while both sides succeeded). D35: in `op_revert_what_remote_tracking` (colocated) the old `git refs (jj view)` and `ops written` aspects also diverged under the break, so this scenario was covered by accident; the remote-ref state (`tracked`/`new`), remote tags and non-colocated repos were not. D37: the dropped assignment also stops metaedit's write (`ops written` 0 vs 1), which the old oracle saw too; with the fixed setup the timestamp itself now shows in `extra`. D38: `a_merge_with_the_root_succeeds_on_both_sides` passes for `revert`, `duplicate` and `new`. D39: witnessed by `a_scenario_id_defined_twice_fails`. D40, D43, T24: no failing run (the fixture form, a read-back that never failed today, and the `@` describe that `@-` could not cover); fixed as planned.
- `ref_target` now builds `RefTarget::from_legacy_form([], adds)`. One `zanshin-jj` test had pinned the old stand-in's shape: `op_show_diff::op_show_reports_the_ref_sections` expected `removes: [c1]` for a conflicted bookmark and failed with `removes: []`; its expectation now follows jj's shape (no present removes). Run results: oracle 588 passed (341 s), `driver_pins_env` 1, `test-helpers` 5, `zanshin-jj --test it` 1604 passed (1603 + the corrected test, re-run alone), `zanshin-ffi --test it` 417; clippy (`zanshin-parity`, `test-helpers`, `zanshin-jj`, all targets, `-D warnings`) and `cargo fmt --all --check` clean; `cargo deny check advisories bans` ok (`licenses` fails on many existing crates, unchanged by this story, a deferred gate).

## Plan Change Log

## Review Triage Log

### 2026-12-02 — Review pass
- verdicts: 37 findings — high 0, medium 1, low 26, false 10, maybe-false 0
- findings:
  - `[low]` `[patch]` (blind) `file_list_without_working_copy`'s comment claims a refusal while the expectation is `Done` — confirmed by hand with the pinned jj: the colocated start-up `import git head` recreates `@`; comment corrected, scenario added to the Ralph list.
  - `[low]` `[defer]` (blind) T23 scenarios do not reach the labels `squash_split.rs` sets by hand — pre-existing reachability gap, already in `deferred`; the strings themselves were checked against the CLI by reading (Implementation Notes).
  - `[low]` `[patch]` (blind) witness labels use the plan's numbering, not the story's — relabelled "Story criterion N" in Verification.
  - `[low]` `[reject]` (blind) `UNSET_ENV` lacks `JJ_TZ_OFFSET_MINS` — the story names exactly four variables, and a developer who sets the offset is unlikely; both sides inherit it alike.
  - `[low]` `[reject]` (blind) `describe_environment_trailers` lost the `Wc: n` case — the story asks for a target that is immutable or the working copy; the old `@-` target was exactly the finding T24.
  - `[low]` `[reject]` (blind) duplicate's root merge has no state comparison — criterion 8 asks that the merge succeeds on both sides, which the new test checks.
  - `[low]` `[reject]` (blind) pin test not scoped to manifest sections / checks the locked version, not jj-lib's — a mismatched jj crate set fails cargo resolution first; fix adds parsing complexity.
  - `[false]` `[reject]` (blind) `name_label_ids` rewrites 8-char subject words — the rewrite is deterministic on both sides (same subject text), so it cannot create a divergence; a coincidental id-prefix match is ~16⁻⁸ per commit.
  - `[low]` `[reject]` (blind) HashMap order on a shared 8-char prefix — two visible ids sharing 8 hex chars is ~16⁻⁸ per pair; fix adds ambiguity handling.
  - `[low]` `[reject]` (blind) `cli_push_plan` keeps every two-space stderr line — `push_dry_run` prints none today (scenario green); filtering by header needs state.
  - `[low]` `[reject]` (blind) `push_plan`'s `<no action>` fallback — cosmetic; a `None` still shows as a `value` divergence.
  - `[low]` `[reject]` (blind) colocation status prints the workspace name raw — `default` needs no quoting; no scenario uses another name.
  - `[false]` `[reject]` (blind) `cargo deny check licenses` failure untracked — Cargo.lock gained no package, only dependency edges, so the license set is unchanged.
  - `[false]` `[reject]` (blind) expectations copy today's behaviour — the story says "filled … from what they do today"; mismatches are listed for Ralph.
  - `[low]` `[defer]` (blind) `working-copy operation` covers only the root workspace — `deferred` entry added.
  - `[low]` `[reject]` (blind) `@git` remote bookmarks overlap `git refs (jj view)` — a double report of one divergence, no false pass; ledger cost only.
  - `[low]` `[reject]` (blind) interdiff `R`/`C` arms render unlike the CLI — `InterdiffView` never holds renames or copies (`commit_views.rs:136-137`); the arms exist for the exhaustive match.
  - `[low]` `[reject]` (blind) the value check on a refused call — no value scenario refuses; a future one would fail loudly at once, which shows the scenario author.
  - `[medium]` `[patch]` (verification-gap) `pin_test_env`'s removal of `UNSET_ENV` had no test — added `test_helpers::tests::pin_test_env_removes_the_unset_names`, seen red (`JJ_EDITOR is removed`) with the loop disabled.
  - `[low]` `[defer]` (verification-gap) stale root-merge doc comment in `zanshin-jj/tests/it/new_insert.rs:500-503` — pre-existing; `deferred` entry added.
  - `[false]` `[reject]` (verification-gap) the root-merge rows were deleted, not rewritten — the same three commands now run in `a_merge_with_the_root_succeeds_on_both_sides`, checking the success decision D38 asks for; they cannot stay in a table that asserts a refusal class.
  - `[low]` `[reject]` (edge) value check on a refused side — duplicate of the blind row above.
  - `[low]` `[defer]` (edge) second workspace's working-copy operation — duplicate of the blind row; same `deferred` entry.
  - `[low]` `[reject]` (edge) push plan order of tags and bookmarks — `push_dry_run` pushes one bookmark.
  - `[low]` `[reject]` (edge) names that need `as_symbol()` quoting — no scenario uses such a name.
  - `[low]` `[reject]` (edge) indented non-plan stderr lines — duplicate of the blind row.
  - `[low]` `[reject]` (edge) `wrote_non_snapshot` after `op abandon` walks the whole history — such a call rewrote the log, so `Done` is its outcome; `op_abandon_nothing` keeps the head and stops at it.
  - `[low]` `[reject]` (edge) pin test section scope — duplicate of the blind row.
  - `[false]` `[reject]` (edge) `ref_target` without removes models only concurrent creation — the story requires "without removes, as jj does" (criterion 9).
  - `[false]` `[reject]` (intent) criterion 2's label strings unchecked — checked by reading at v0.47.1: `squash_split.rs` uses the CLI's strings and calls; `select_tree.rs` sets no label text (Implementation Notes).
  - `[low]` `[defer]` (intent) criterion 3 does not reach the hand-set labels — same root cause as the blind T23 row.
  - `[false]` `[reject]` (intent) criterion 8 rows deleted — see the verification-gap row.
  - `[low]` `[reject]` (intent) `Imm` still reads `n` — the story's "immutable or the working copy" allows `@`; an immutable target is refused by describe.
  - `[low]` `[patch]` (intent) witness numbering — same fix as the blind row.
  - `[false]` `[reject]` (intent) multi-workspace scope — the intent's singular reading; recorded in `deferred` anyway.
  - `[false]` `[reject]` (intent) borderline names (`redo_nothing`, `git_colocation_enable_empty`, `file_edit_unchanged`) — their outcomes match their names (nothing to redo refuses; empty/unchanged write nothing).
  - `[false]` `[reject]` (intent) fifth value scenario unverified, criterion 10 section scope, risk metadata — the story lets the plan choose the fifth; the rest names no defect.

## Design Notes

- Expected outcome: `Refused` = the call refused; `Done` = it succeeded and wrote at least one operation that is not a snapshot; `NoOp` = it succeeded and wrote none (read verbs included). A creation is `Refused` or `Done`. The check runs only when both sides agree, so it never doubles a divergence the ledger already holds.
- The expectation lives in the `parity!` id list (`id => Done,`), which already names each scenario once: no 511 struct-literal edits, and the macro emits the table the harness reads.
- The value aspect is opt-in per scenario through `cli_value`, so the other scenarios and the ledger stay untouched.
- Conflict-label ids are 8-char prefixes (`conflict_label_short`, `core/src/commit.rs:247` @ v0.47.1) and may name a commit rewritten away; naming them through before- and after-labels keeps both sides comparable.

## Verification

**Commands:**
- `cargo test -p zanshin-parity --test oracle` -- expected: all pass (run once per witness with its break, red, then green).
- `cargo test -p zanshin-parity --test driver_pins_env` -- expected: pass.
- `cargo test -p test-helpers` -- expected: pass.
- `cargo test -p zanshin-jj --test it` and `cargo test -p zanshin-ffi --test it` -- expected: pass (the `ref_target` form change; any zanshin-jj fix).
- `cargo test -p zanshin-jj --lib` -- expected: pass when zanshin-jj changed.
- `cargo clippy -p zanshin-parity -p test-helpers -p zanshin-jj --all-targets -- -D warnings` -- expected: clean.
- `cargo fmt --all --check` -- expected: clean.
- `cargo deny check` -- expected: pass (manifests changed).

**Witnesses:** (filled in during implementation: test name and the failure line seen)

Each break was made, the test run red, and the break taken back (`git checkout` of the file); none stays in the tree. "Story criterion N" is the numbering of the story file; the must-witness set 1, 2, 4, 5 and 7 is covered below (7: its metaedit half; its trailer half changes a scenario, no behaviour).

- Story criterion 1 — `op_log.rs` `view_with_desired_portions_restored` never takes `remote_views` from the restored view: `op_revert_what_remote_tracking` → `UNEXPECTED remote bookmarks  zanshin: b-mark@git=B tracked  b-mark@origin=B tracked  cli: b-mark@git=B tracked` (also `git refs (jj view)`, `ops written`, `extra`).
- Story criterion 2 — `revert.rs` label `(revert destination)` → `(revert dest)`: `revert_conflict` → `UNEXPECTED conflict labels  zanshin: Revert "B"=["change:D commit:D \"D\" (revert dest)", …]  cli: …(revert destination)…` (the only divergence).
- Story criterion 4 — `mutate.rs` `finish_transaction` skips `check_out` for a `describe` operation: `describe_gui_text` → `UNEXPECTED working-copy operation  zanshin: op:before~0  cli: head` (the only divergence).
- Story criterion 5 — `revert_root_merge_succeeds => Refused`: `parity oracle, scenario revert_root_merge_succeeds: both sides Done, the scenario expects Refused`.
- Story criterion 7 — `metaedit.rs` author-timestamp update dropped (`update_author_timestamp && force_rewrite`): `metaedit_update_author_timestamp` → `UNEXPECTED extra  zanshin: A=recent  B=recent  C=949550706000+0  cli: … C=recent` (plus `ops written` 0 vs 1).
- Story criterion 6 — the three Zanshin renderers broken (`A` → `X`, `colocated` → `co-located`, `push to` → `push at`): `interdiff_from_short_commit_prefix` / `interdiff_from_short_change_prefix` → `UNEXPECTED value  zanshin: X c.txt  cli: A c.txt`; `git_colocation_status_colocated` / `_not_colocated` → `UNEXPECTED value  zanshin: Workspace 'default' is currently [not ]co-located with Git.`; `push_dry_run` → `UNEXPECTED value  zanshin: Changes to push at origin:`.
- Story criterion 10 — `jj-dsl = "0.47.1"` (caret) in the root manifest: `every_jj_crate_in_the_lock_is_pinned_exactly` → `jj-dsl is not pinned "=0.47.1" in [workspace.dependencies]`; `jj-local-util` dropped from `crates/zanshin-parity/Cargo.toml` → `jj-local-util is not a direct dependency of zanshin-parity`.
- D42 — `driver::command` removes none of `UNSET_ENV`: `pinned_jj_command_carries_the_hermetic_env` → `assertion left == right failed: JJ_EDITOR is removed  left: None  right: Some(None)`.
- D42, in-process half (review pass) — `pin_test_env`'s removal loop disabled (`UNSET_ENV.iter().skip(4)`): `test_helpers::tests::pin_test_env_removes_the_unset_names` → `panicked at crates/test-helpers/src/lib.rs:828:13: JJ_EDITOR is removed`.
- T23 (not a must-witness) — the hand labels in `squash_split.rs:311-313` and `:851-860` changed: `squash_conflict` and `split_conflict` stayed green (see `deferred`).

## Auto Run Result

Status: built

**Summary.** The parity oracle now captures remote bookmarks, remote tags (both with tracking state), local tags, the conflict labels of every conflicted commit and the operation the working copy is recorded at. Every scenario states its expected outcome (`Done` / `NoOp` / `Refused`) in the `parity!` list; a scenario fails when both sides agree on another one. Five read scenarios compare their returned value. The timestamp, trailer and root-merge scenarios can now fail on what their names say; two conflict-ending scenarios (`squash_conflict`, `split_conflict`) were added; the harness guards against duplicate ids, a failed bookmark read-back and leaked `JJ_*` variables; all nine jj crates are pinned exactly. The added aspects found no new divergence: no `zanshin-jj` fix and no ledger entry was needed.

**Files changed.**
- `crates/zanshin-parity/tests/oracle/state.rs` — the five new aspects; `wrote_non_snapshot`.
- `crates/zanshin-parity/tests/oracle/compare.rs` — `Expect`, `expectation_problem`, `Outcome.value`, aspect `value`, unit tests.
- `crates/zanshin-parity/tests/oracle/harness.rs` — the expected-outcome check, the `value` aspect, `shorten_commit_ids`.
- `crates/zanshin-parity/tests/oracle/main.rs` — `id => Expect` for 513 scenarios, duplicate-id check, pin test, env-removal assertion.
- `crates/zanshin-parity/tests/oracle/scenarios.rs` — `cli_value`, value renderers, fixed author timestamp, `describe_environment_trailers` on `@`, `revert_root_merge_succeeds`, `conflict_result_scenarios`, corrected `file_list_without_working_copy` comment.
- `crates/zanshin-parity/tests/oracle/git_scenarios.rs` — `push_dry_run` value, `.ok()` bookmark read-back.
- `crates/zanshin-parity/tests/oracle/refusal_order.rs` — root-merge rows replaced by `a_merge_with_the_root_succeeds_on_both_sides`; header corrected.
- `crates/zanshin-parity/tests/oracle/driver.rs` — removes `UNSET_ENV`.
- `crates/test-helpers/src/lib.rs` — `UNSET_ENV` removed by `pin_test_env` (with a test); `ref_target` builds conflicts without removes.
- `crates/zanshin-jj/tests/it/op_show_diff.rs` — expectation follows jj's conflicted-ref shape.
- `Cargo.toml`, `crates/zanshin-parity/Cargo.toml`, `Cargo.lock` — exact pins and direct dependencies for the seven other jj crates (no new package in the lock).
- `_bmad-output/project-context.md` — pin-bump step (1) names all nine crates.

**Findings that did not reproduce (C1):** D40, D43 and T24 had no failing run before the change (the fixture form, a read-back that never failed, and a target that could not show `Wc: y`); they were fixed as the story asks. D35 and D37 reproduced only in part: the old oracle saw the witness breaks through other aspects (`git refs (jj view)`, `ops written`), not through the effect the scenarios are named for. Details in Implementation Notes.

**Review.** 37 findings: 3 patches applied (the `pin_test_env` removal test — medium; the stale `file_list_without_working_copy` comment; witness relabelling to the story's numbering), 5 deferred (2 new `deferred:` entries; 3 rows share the existing squash-label entry or the second-workspace entry), 29 rejected with their reasons in the Review Triage Log.

**Follow-up review recommendation:** false — one `medium` patched (a test addition), no `high`.

**Verification (targeted; the full gate is the story loop's).** `cargo test -p zanshin-parity --test oracle` 588 passed (after the review patches too); `cargo test -p test-helpers` 3 + 2 + 1 passed; `cargo test -p zanshin-parity --test driver_pins_env` passed; `cargo test -p zanshin-jj --test it` 1604 passed (1 ignored); `cargo test -p zanshin-ffi --test it` 417 passed; clippy (`zanshin-parity`, `test-helpers`, `zanshin-jj`, all targets, `-D warnings`) and `cargo fmt --all --check` clean; `cargo deny check advisories bans` ok — `licenses` fails on existing crates, unchanged here (the lock gained no package). `zanshin-jj --lib` not run: no `zanshin-jj/src` change.

**Questions for Ralph** (Implementation Notes): rename `bookmark_set_noop`, `undo_no_change`, `file_list_without_working_copy` and `commit_without_working_copy`, whose names and expected outcomes disagree, or change their setups.

**Residual risks.** The conflict labels `squash_split.rs` sets by hand are still reached by no scenario (they match the CLI's strings by reading). The working-copy operation of a second workspace is not compared. The value renderers cover the shapes today's scenarios produce (one bookmark in the dry-run plan, the `default` workspace name).
