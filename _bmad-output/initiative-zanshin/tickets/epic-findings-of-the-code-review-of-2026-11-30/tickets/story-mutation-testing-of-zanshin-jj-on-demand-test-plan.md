---
title: 'Mutation testing of zanshin-jj, on demand'
type: chore
ticket: '23'
created: '2026-12-02'
status: built
baseline_revision: 'b210349d2d2ef1ef54f887c6aa0ee88dfe3ac215'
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
deferred:
  - summary: >-
      The default copy mode of `cargo make mutants` has never finished a run; every sample run used `--in-place` because the disk had under 4 GB free.
    evidence: |-
      The one copy run built until `No space left on device` (jj-lib in $TMPDIR, about 7 GB). Settle it by running `cargo make mutants parallelize` (4 mutants, about 30 min plus a cold build) on a machine with at least 10 GB free, before the full run.
    location: >-
      Makefile.toml [tasks.mutants]
    severity: medium (unverified)
  - summary: >-
      The full mutation run of `zanshin-jj` (2918 mutants, about 5 days at the sample's mix, 13 to 14 days at most) is Ralph's, later; its findings become a story of their own.
    evidence: |-
      Requirement 6 and the decision of 2026-12-02 on the ticket; the sample (revert, duplicate, parallelize) missed nothing, and its mix of inline-caught mutants may be lower elsewhere.
    location: >-
      docs/mutation-testing.md
  - summary: >-
      `_bmad-output/project-context.md` does not mention `cargo make mutants` or how to treat a missed mutant.
    evidence: |-
      The canonical ruleset for agents names the gate and coverage, not the on-demand mutation task; an agent following it alone does not learn that the tool exists. The fix edits an agent-context file, so it is Ralph's call.
    location: >-
      _bmad-output/project-context.md, Testing Rules
    severity: low
---

<intent-contract>

## Intent

**Problem:** No one knows what the ~80,000 lines of Rust tests of `zanshin-jj` miss: a green test does not prove the argument it is named for. There is no repeatable way to ask.

**Approach:** A `cargo make mutants` task runs `cargo-mutants` on `zanshin-jj` (or one module), with its settings in `.cargo/mutants.toml`, never from the gate. Run it on three small verb modules, close what it finds with tests, measure the cost, and write it down in `docs/mutation-testing.md`.

## Boundaries & Constraints

**Always:** Only tests, test helpers and tooling change; production code of `zanshin-jj` stays as it is. Each test added for a missed mutant is seen red with the mutant applied (witness rule). A run's results stay under the git-ignored `target/`. Tests against the real worker use arguments that differ from jj's defaults.

**Never:** The full run of `zanshin-jj` (Ralph's, later). A threshold in the gate. `zanshin-ffi`, `xtask` mutation, Dart packages. Installing tools. Mutating `crates/zanshin-jj/src/cancel.rs` (libc signals to child processes). The full gate (`cargo make test`, `test-full`, `coverage`) in this run. The later refactorings 14.10 and 14.11.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Whole crate | `cargo make mutants` | mutates every `zanshin-jj` file but `cancel.rs`; ends with missed, timeout, caught, unviable listed by file | non-zero when a mutant is missed or timed out, lists still print |
| One module | `cargo make mutants revert` | only `crates/zanshin-jj/src/revert.rs` | — |
| A path or glob | `cargo make mutants crates/zanshin-jj/src/revert.rs` | that file only | — |
| Unknown module | `cargo make mutants nosuch` | nothing runs | exits 1 naming the missing file |
| Extra arguments | `cargo make mutants revert --in-place` | passed to `cargo mutants` | — |
| `--list` | `cargo make mutants revert --list` | the list only, no stale result lists | — |
| Tool missing | no `cargo-mutants` | nothing runs | exits non-zero naming `cargo install --locked cargo-mutants` |
| Settings changed alone | `.cargo/mutants.toml` | gate plan names no step | — |

</intent-contract>

## Code Map

- `Makefile.toml` -- new `[tasks.mutants]` (section "mutation testing", before "clean"); never a dependency of `[tasks.test]`. The tool check uses cargo's own lookup (`cargo mutants --version`): cargo-make puts `$CARGO_HOME/bin` on `PATH`. Argument handling mirrors `test-flutter` (`CARGO_MAKE_TASK_ARGS`, joined by `;`).
- `.cargo/mutants.toml` -- cargo-mutants' default settings file: `timeout_multiplier`, `minimum_test_timeout`, `exclude_globs` (cancel.rs), `output = "target/mutants"`.
- `crates/xtask/src/tasks/gate_plan.rs` -- `RULES`: `.cargo/mutants.toml` → `Need::Nothing`, placed before the `.cargo/` prefix rule (first match wins); test `the_mutants_settings_plan_no_step_and_the_gate_never_runs_mutants`.
- `docs/development-setup.md` -- add `cargo-mutants` with its install command, like `cargo-sweep`.
- `docs/mutation-testing.md` -- new page: run (all / one module / extra args), the cost, how to read the result.
- Sample modules and their tests: `crates/zanshin-jj/src/revert.rs` (19 mutants) with `crates/zanshin-jj/tests/it/revert.rs`; `crates/zanshin-jj/src/duplicate.rs` (13) with `tests/it/duplicate.rs`; `crates/zanshin-jj/src/parallelize.rs` (4) with `tests/it/parallelize_arrange.rs`. Unit tests for private items go inline at the bottom of the module (project-context.md, Testing Rules); integration tests in `tests/it/<name>.rs`, `test_helpers::pin_test_env()` first.

## Tasks & Acceptance

**Execution:**
- [x] `crates/xtask/src/tasks/gate_plan.rs` -- rule and test above, test seen red first -- requirement 4.
- [x] `Makefile.toml`, `.cargo/mutants.toml` -- the task and its settings -- requirements 1–3.
- [x] Run `cargo make mutants revert --in-place`, then `duplicate`, then `parallelize`; keep each run's summary and `target/mutants/mutants.out/outcomes.json` durations in Implementation Notes -- requirements 5, 6.
- [x] `crates/zanshin-jj/tests/it/*.rs` or inline tests -- one test per missed mutant that changes what a verb writes, refuses or returns, seen red with the mutant applied by hand; one line in Implementation Notes for every other missed mutant -- requirement 5. (No mutant was missed; nothing to add.)
- [x] Remove one assertion from a test that caught a sample mutant, run `cargo make mutants <module> --in-place --re '<that mutant>'`, see it missed, restore the assertion -- requirement 7.
- [x] `docs/mutation-testing.md`, `docs/development-setup.md` -- requirements 3, 8.

**Acceptance Criteria:**
- Given `cargo-mutants` installed, when `cargo make mutants <module>` runs twice in a row, then both runs end with the outcome lists by file and the second needs no step in between.
- Given the three sample runs, when the story is done, then the plan holds each module's duration, the mutant count of a full run (2918) and its estimated duration, and `docs/mutation-testing.md` says the same.
- Given a caught sample mutant, when one assertion of its catching test is removed and the task reruns on it, then it is reported missed, and the plan says so.

## Implementation Notes

- Planning ran ahead into the tooling while measuring the cost: the first two Execution tasks are in the working tree (uncommitted) — `[tasks.mutants]` in `Makefile.toml`, `.cargo/mutants.toml`, and the `gate_plan.rs` rule with its test. Checked so far: `cargo test -p xtask` 52 passed; clippy on xtask clean; `cargo fmt --all --check` clean; `cargo make mutants revert --list` lists 19 mutants and prints no stale lists; `cargo make mutants nosuchmodule` exits 1 naming the missing file; with a `CARGO_HOME` whose `bin` lacks `cargo-mutants`, `cargo make mutants` exits non-zero with "cargo-mutants not installed — 'cargo install --locked cargo-mutants'".
- Witness: `the_mutants_settings_plan_no_step_and_the_gate_never_runs_mutants` failed before the rule with `left: Full(".cargo/mutants.toml changed (cargo config)")`, then on "the on-demand task exists" until `[tasks.mutants]` landed.
- A copy-mode run started during the check above filled the disk (`No space left on device` building `jj-lib` in `/var/folders/.../cargo-mutants-Zanshin-*.tmp`); its leftover 7 GB copy was removed. Hence `--in-place` for the sample runs.
- **Run 1, `cargo make mutants revert --in-place`** (2026-12-02 22:45–23:23): "19 mutants tested in 38m: 14 caught, 5 unviable", 0 missed, 0 timeout, exit 0; wall 38 min 04 s. Baseline: build 1 s + test 396 s; auto timeout 1190 s. Durations (`outcomes.json`, build + test): the nine `check_revert_args` and two `op_description` mutants 4 s + 23–25 s each (an inline test fails; cargo stops before the `it` binary); `plan_revert` → `Ok(None)` 6 + 391 s, `write_reverse_commits` → `Ok((vec![], vec![]))` 6 + 393 s, `rebase_new_children` → `Ok(())` 7 + 398 s, `delete !` at 202:24 8 + 378 s (caught only in the `it` binary, which runs to its end); the five unviable 1–2 s build. `git status` afterwards: no change under `crates/zanshin-jj/src/`.
- **Run 2, `cargo make mutants duplicate --in-place`** (2026-12-02 23:23 – 2026-12-03 00:11): "13 mutants tested in 48m: 10 caught, 3 unviable", 0 missed, 0 timeout, exit 0; wall 47 min 49 s. Baseline: build 5 s + test 385 s; auto timeout 1156 s. Durations: the three `plan_duplicate_ids` mutants (106:28 `==`→`!=`, 109:24 `delete !`, 109:50 `||`→`&&`) and `warn_self_placement` → `Ok(())` 4–8 s + 23–24 s (inline tests); the six `check_duplicate_args` mutants 4–7 s + 379–394 s (only the `it` binary catches them: `arg_refusals::a_metaedit_or_duplicate_clap_refusal_on_a_dirty_working_copy_snapshots_nothing` alone for `→ Ok(())` and `||`→`&&` at 126:52, the `duplicate::*` location tests too for the others); three unviable 1–2 s build. `git status` afterwards: no change under `crates/zanshin-jj/src/`.
- **Run 3, `cargo make mutants parallelize --in-place`** (2026-12-03 00:12–00:40): "4 mutants tested in 28m: 3 caught, 1 unviable", 0 missed, 0 timeout, exit 0; wall 27 min 52 s. Baseline: build 4 s + test 406 s; auto timeout 1220 s. Durations: the three `delete !` mutants (86:20, 91:12, 125:8) 6–15 s + 396–421 s (caught in `parallelize_arrange::*`); `parallelize` → `Ok(Default::default())` unviable, 3 s build. `git status` afterwards: no change under `crates/zanshin-jj/src/`.
- **No missed mutant in the sample, so no test was added**: the Execution task "one test per missed mutant" had nothing to close, and no mutant needed a note.
- **Cost.** The sample: 36 mutants in 114 min wall, three baselines (385–406 s each) included. Per mutant by outcome: unviable 1–3 s (9 of 36); caught by an inline test 27–32 s (15), since cargo stops before the `it` binary; caught only by the `it` binary, or missed, about 6.5–7 min (12), since the `it` binary runs to its end. Without the baselines 94 min / 36 = 2.6 min per mutant. A full run (2918 mutants, `cancel.rs` excluded): about 2918 × 2.6 min ≈ 127 h ≈ 5.3 days at one job if the rest of the crate has the sample's mix, 13 to 14 days (2918 × 6.5–7 min) if every mutant runs the whole suite. The 2.6 min leave the baselines out; with them the sample took 114 min / 36 = 3.2 min per mutant. The count re-checked after the runs: `cargo make mutants --list` lists 2918 mutants, none in `cancel.rs`.
- **Witness, an assertion removed (requirement 7):** `duplicate.rs:126:5: replace check_duplicate_args -> Result<(), MutateError> with Ok(())` was caught in run 2 by `arg_refusals::a_metaedit_or_duplicate_clap_refusal_on_a_dirty_working_copy_snapshots_nothing` alone. With that test's `duplicate` `assert_clap_refusal(…)` removed, `cargo make mutants duplicate --in-place --re 'replace check_duplicate_args -> Result'` reported "MISSED … in 6s build + 399s test", "1 mutant tested in 13m: 1 missed", the lists `missed: 1` under `crates/zanshin-jj/src/duplicate.rs`, and exited non-zero (cargo-make: exit code 2). The assertion was restored with `git restore crates/zanshin-jj/tests/it/arg_refusals.rs`.
- **Runs in a row:** the four runs above (revert, duplicate, parallelize, the rerun) followed one another with no step in between; each ended with its lists by file, and cargo-mutants moved the previous result to `target/mutants/mutants.out.old` itself.
- **Witness, a failed baseline (review fix):** `cargo make mutants parallelize --in-place --cargo-test-arg=--no-such-flag`. Red, before the fix: "FAILED Unmutated baseline in 6s build + 0s test", "ERROR cargo test failed in an unmutated tree, so no mutants were tested", then `missed: 0`, `timeout: 0`, `caught: 0`, `unviable: 0` and "exit code: 4". Green, after: the same two lines, then "mutants: the unmutated baseline failed — see target/mutants/mutants.out/log/" on stderr, no lists, "exit code: 4". `git status` afterwards: no change under `crates/zanshin-jj/`.
- **Witness, the rewritten gate check (review fix):** with `run_task = { name = ["test-fmt", "mutants"] }` in the `gate-test-fmt` wrapper, `cargo test -p xtask the_mutants_settings` failed with "a task depends on or runs mutants"; restored, `cargo test -p xtask gate_plan` 33 passed.

## Plan Change Log

## Review Triage Log

### 2026-12-03 — Review pass
- verdicts: 25 findings — high 0, medium 3, low 15, false 4, maybe-false 3
- findings:
  - `[low]` `[patch]` (verification-gap) the "gate never runs mutants" check reads only the text of `[tasks.test]`, whose entries are `gate-*` wrappers — the test now checks that no task names `"mutants"` and that `cargo mutants` appears only in `[tasks.mutants]`.
  - `[false]` `[reject]` (intent) the sample is the smallest verb modules, not revert/squash-split/tag — the intent names those "for example" and asks for three to five verb modules; `revert` is in, and `duplicate` and `parallelize` are verbs.
  - `[maybe-false]` `[defer]` (intent) the default copy mode never completed a run — it built until the disk filled (`No space left on device`), so the mechanism starts; a full copy run on a machine with about 10 GB free would settle whether anything outside the copied tree is missing.
  - `[low]` `[patch]` (intent) "the gate does not run it" is a text check on one section — same root as the first row; fixed there.
  - `[false]` `[reject]` (intent) the task's output and refusals are verified only by hand — no harness runs cargo-make scripts in this repo; the hand checks are in the notes with their outputs, and an automated harness would add a new test mechanism for one script.
  - `[false]` `[reject]` (intent) `crates/xtask` changed although the boundary excludes xtask — the intent's own Notes require the gate rule before the `.cargo/` prefix; the boundary excludes xtask from mutation, not from change.
  - `[false]` `[reject]` (intent) `exclude_globs` may not apply with `--file` — cargo-mutants matches `--file` first, then the excludes (`cargo mutants --help`); `cargo make mutants --list` lists 2918 mutants with none in `cancel.rs`.
  - `[maybe-false]` `[patch]` (blind) copy mode has no free-space check and a killed copy run leaves its temp tree — seen here: the stopped run left 7 GB in `$TMPDIR`; the doc now says to check about 7 GB free and to delete a leftover `cargo-mutants-Zanshin-*.tmp`; a free-space guard in the script is not added (cargo-mutants fails loudly on a full disk).
  - `[medium]` `[patch]` (blind) the in-place recovery advice `git restore` discards edits the user had before the run — the doc now says to commit or stash first.
  - `[low]` `[patch]` (blind) rerunning one mutant pays the full baseline — the doc now names `--baseline=skip --timeout 1200` for a rerun.
  - `[low]` `[reject]` (blind) a mistyped path or glob is not checked like a module name — the run then finds no mutants and says so; a check adds a branch for a typo the output already shows.
  - `[low]` `[patch]` (blind) an unquoted glob is expanded by the shell, paths are taken from the repository root — documented in "Run it".
  - `[low]` `[patch]` (blind) an argument with `;` is split by cargo-make — documented in "Run it".
  - `[medium]` `[patch]` (blind) a failed baseline exits 4 but prints four lists of 0 that read like a clean run — seen in the disk-full run; the task now stops at status 4 with a message naming `log/`, and the doc lists exit 4.
  - `[low]` `[patch]` (blind) the gate test copies the flow-extraction code — the rewritten check no longer extracts the flow.
  - `[low]` `[patch]` (blind) the settings comment calls `cancel.rs` "the FFI of the cancel module" — reworded to what it does: lists and signals child processes through libc.
  - `[low]` `[reject]` (blind) exclude only the libc functions of `cancel.rs` with `exclude_re` — the intent asks for excluded paths; the whole file is the safe unit.
  - `[low]` `[patch]` (blind) "2.6 minutes per mutant" does not match the table's 114 min / 36 — the doc now says the average leaves the baselines out.
  - `[low]` `[patch]` (blind) the last paragraph of "Sample runs" names one long test that will go stale — reduced to the general lesson; the details stay in these notes.
  - `[low]` `[patch]` (blind) `docs/coverage.md` does not link the new page — one line added.
  - `[maybe-false]` `[reject]` (edge) a path matching no file or the module `cancel` ends with zero mutants and zero lists — cargo-mutants reports that it found no mutants; same root as the rejected path-check row.
  - `[medium]` `[patch]` (edge) a failed baseline prints zero lists that look clean — same root as the blind exit-4 row; patched there.
  - `[low]` `[patch]` (edge) `;` in an argument — same root as the blind row; documented.
  - `[low]` `[patch]` (edge) the gate test misses a wrapper or `test-full` — same root as the first row; patched there.
  - `[low]` `[patch]` (edge) "at most about 13.5 days" understates 2918 × 6.5–7 min — now "13 to 14 days" in doc and notes.

### 2026-12-03 — Review pass (follow-up: Witnesses entries against their tests)
- verdicts: 21 findings — high 0, medium 0, low 15, false 4, maybe-false 2
- findings:
  - `[low]` `[reject]` (blind) a wrong path, a glob matching nothing, or `cancel` gives zero mutants and four lists of 0 — carried: cargo-mutants reports that it found no mutants; a path check adds a branch for a typo the output already shows.
  - `[low]` `[patch]` (blind) the "gate never runs mutants" check misses `'mutants'` in single quotes and a script calling `cargo make mutants` — real: other scripts do call `cargo make <task>` (`codegen-check` runs `cargo make codegen`). The test now counts every `mutants` in `Makefile.toml` against its own section. Red with `cargo make mutants` added after `cargo make codegen` (left 23, right 22; the old test passed on the same file) and with `run_task = { name = ['test-fmt', 'mutants'] }` in `gate-test-fmt` (23 vs 22); green restored.
  - `[low]` `[patch]` (blind) the in-place section does not warn against running cargo in the checkout during a run — `docs/mutation-testing.md` now says it shares `target/`, so `cargo make test` waits on the build lock or tests the current mutant.
  - `[false]` `[reject]` (blind) the script's argument parsing, stale-list check, exit-4 branch and formatter have no test — carried: no harness runs cargo-make scripts here; the by-hand witnesses are in the notes.
  - `[low]` `[defer]` (blind) `project-context.md` does not mention the task or how to treat a missed mutant — the fix edits an agent-context file; added to `deferred`.
  - `[low]` `[patch]` (blind) the closing sentence of "Sample runs" is a tautology that does not say what was checked — now states the check: the only assertion catching `check_duplicate_args` → `Ok(())` removed, the rerun reported it missed and exited non-zero.
  - `[low]` `[patch]` (blind) one line in "What it costs" runs past the wrap column — rewrapped; no line of the page exceeds 100 columns.
  - `[maybe-false]` `[reject]` (edge) a path or glob matching no file ends with zero mutants and exit 0 — carried: same root as the rejected path-check row.
  - `[maybe-false]` `[reject]` (edge) `cargo make mutants cancel` passes the module check, then the exclusion leaves zero mutants — carried: cargo-mutants applies `exclude_globs` after `--file` and says it found no mutants.
  - `[low]` `[patch]` (edge) another task's script running `cargo make mutants` passes the gate check — same root as the blind quoting row; patched there.
  - `[low]` `[patch]` (verification-gap) the gate check does not catch `cargo make mutants` in a script — same root as the blind quoting row; patched there.
  - `[false]` `[reject]` (intent) the matrix rows are checked only by hand — carried: no harness runs cargo-make scripts here.
  - `[low]` `[patch]` (intent) the "path or glob" row has no witness — run now: `cargo make mutants crates/zanshin-jj/src/revert.rs --list` lists the 19 `revert.rs` mutants only; `cargo make mutants 'crates/zanshin-jj/src/re*.rs' --list` lists `rebase`, `remote_changes`, `remotes`, `repo`, `resolve`, `restore_tree`, `revert`, `revset`, `revset_search`. Added to Witnesses.
  - `[low]` `[patch]` (intent) "about 7 GB" for copy mode comes from a run that died at 7 GB, so it is a lower bound — the doc now says "at least 7 GB" and why; whether a copy run completes stays in the existing deferral.
  - `[false]` `[reject]` (intent) the witness rule and the real-worker-arguments rule were not applied — both apply to tests added for missed mutants; the sample missed none, so no test was added (Implementation Notes).
  - `[low]` `[patch]` (intent) the gate check is a text heuristic that a script calling `cargo make mutants` passes — same root as the blind quoting row; patched there.
  - `[low]` `[reject]` (intent) the unknown-module guard covers bare names only — carried: same root as the rejected path-check row.
  - `[false]` `[reject]` (intent) the tool check runs before the argument check, so an unknown module without the tool reports the missing tool — nothing can run without the tool either way; the message names the blocker and the exit is non-zero.
  - `[low]` `[reject]` (intent) `--no-config` drops the `cancel.rs` exclusion — an explicit opt-out of the settings file the doc names as holding the exclusion; a guard adds a branch for a flag nobody passes by accident. The `--file` half is carried false (`--list` shows none in `cancel.rs`).
  - `[low]` `[patch]` (dispatch focus) the `--list` "no stale lists" check could not fail: it ran before any run had left results — witnessed now, with results of earlier runs in `target/mutants/mutants.out/`: with the `-nt run-started` guard removed, `cargo make mutants revert --list` printed the 19 mutants and then the old lists (`missed: 0` … `unviable: 0`); restored, it prints the 19 mutants only.
  - `[low]` `[patch]` (dispatch focus) the unknown-module refusal and the path or glob row had no Witnesses entry — both added under Witnesses.

## Design Notes

- **Copy is the default, `--in-place` an option.** cargo-mutants copies the tree and builds a fresh `target/` (about 7 GB for `zanshin-jj`), so the working tree stays editable during a run of hours. `--in-place` reuses the warm `target/` and needs no space, but mutates the checkout: editing it during a run loses the edit. This machine has under 4 GB free, so the sample runs use `--in-place`. Parallel jobs (`CARGO_MUTANTS_JOBS`) gain little: one `zanshin-jj` test run already keeps 14 cores busy.
- **Cost measured before planning:** `cargo test -p zanshin-jj`, warm: 6 min 46 s wall (the `it` binary 375 s); `cargo nextest run -p zanshin-jj`: 407 s, no faster, so the default `cargo test` stays. 2918 mutants without `cancel.rs` → about 6.5 min each, about 13 days for a full run at one job.
- **Sample choice:** the three smallest verb modules keep the sample at about 4 hours; `squash_split` (67) and `tag_ops` (33) would add about 11.
- **Running long commands here:** a Bash call is moved to the background after 180 s; read its output file to follow it, and never start a second run while one runs (in-place runs share the checkout and `target/`). After every in-place run, `git status` must show no source change.

## Verification

**Commands:**
- `cargo test -p xtask gate_plan` -- expected: all pass.
- `cargo clippy -p xtask --all-targets -- -D warnings` and `cargo clippy -p zanshin-jj --all-targets -- -D warnings` -- expected: clean.
- `cargo fmt --all --check` -- expected: clean.
- `cargo test -p zanshin-jj --test it <module>::` for each test file touched, and `cargo test -p zanshin-jj --lib <module>::` for inline tests -- expected: all pass.
- `cargo make mutants <module> --in-place` for each sample module after its tests landed -- expected: no missed mutant except those the notes explain.

**Manual checks (if no CLI):**
- `git status` after each in-place run shows no change under `crates/zanshin-jj/src/`.

**Checks run (2026-12-03, after the review patches):** `cargo test -p xtask gate_plan` 33 passed; `cargo clippy -p xtask --all-targets -- -D warnings` clean; `cargo clippy -p zanshin-jj --all-targets -- -D warnings` clean (implementing run; no `zanshin-jj` file changed); `cargo fmt --all --check` clean; the three sample runs and the rerun as in Implementation Notes; `git status` shows no change under `crates/zanshin-jj/`. No `zanshin-jj` test was touched, so no `cargo test -p zanshin-jj` selection applies. Full gate not run (story-loop gate rule).

**Checks run (2026-12-03, follow-up review pass):** `cargo test -p xtask gate_plan` 33 passed; `cargo clippy -p xtask --all-targets -- -D warnings` clean; `cargo fmt --all --check` clean; no line of `docs/mutation-testing.md` over 100 columns; the by-hand task runs under Witnesses (all `--list` or refusals, no mutant run, no copy-mode run). No `zanshin-jj` file changed. Full gate not run (story-loop gate rule).

**Witnesses:**
- `the_mutants_settings_plan_no_step_and_the_gate_never_runs_mutants` — before the rule: `left: Full(".cargo/mutants.toml changed (cargo config)")`. After the follow-up rewrite (every `mutants` in `Makefile.toml` must sit in `[tasks.mutants]`): red with `cargo make mutants` added to the `codegen-check` script (left 23, right 22; the previous version of the test passed on that same file) and red with `run_task = { name = ['test-fmt', 'mutants'] }` in `gate-test-fmt`; green after `git restore Makefile.toml`.
- `cargo make mutants revert --list` (by hand) — with results of earlier runs in `target/mutants/mutants.out/` and the `-nt run-started` guard removed, it printed the 19 mutants and then the old lists (`missed: 0` … `unviable: 0`); with the guard, the 19 mutants only.
- `cargo make mutants nosuchmodule` (by hand) — "mutants: no module crates/zanshin-jj/src/nosuchmodule.rs", exit code 1.
- `cargo make mutants crates/zanshin-jj/src/revert.rs --list` and `cargo make mutants 'crates/zanshin-jj/src/re*.rs' --list` (by hand) — the first lists the 19 `revert.rs` mutants only; the glob lists the nine `re*.rs` files (`rebase` … `revset_search`).
- `cargo make mutants parallelize --in-place --cargo-test-arg=--no-such-flag` (task script, by hand) — before the patch: four lists of `0` after "FAILED Unmutated baseline"; after: "mutants: the unmutated baseline failed — see target/mutants/mutants.out/log/", no lists, exit 4.
- `cargo make mutants` with a `CARGO_HOME` whose `bin` lacks `cargo-mutants` (by hand) — exits non-zero with "cargo-mutants not installed — 'cargo install --locked cargo-mutants'".
- Requirement 7: with the `duplicate` clap-refusal assertion removed from `arg_refusals::a_metaedit_or_duplicate_clap_refusal_on_a_dirty_working_copy_snapshots_nothing`, the rerun reported `check_duplicate_args → Ok(())` missed; the assertion was restored.

## Auto Run Result

Status: built

**Summary:** `cargo make mutants` runs cargo-mutants on `zanshin-jj` (or one module, path or glob; further arguments pass through), with the time limit, the `cancel.rs` exclusion and the output folder in `.cargo/mutants.toml`. A missing tool stops it with the install command; a failed baseline stops it with exit 4 and no misleading lists. The gate never runs it, and a change of the settings file alone plans no step. Sample runs (`--in-place`, the disk had under 4 GB free): `revert` 19 mutants in 38 min, `duplicate` 13 in 48 min, `parallelize` 4 in 28 min; none missed, so no test was added. A full run: 2918 mutants, about 5 days at the sample's mix, 13 to 14 days at most.

**Files changed:**
- `Makefile.toml` — the `[tasks.mutants]` task.
- `.cargo/mutants.toml` — its settings.
- `crates/xtask/src/tasks/gate_plan.rs` — `.cargo/mutants.toml` plans no step; test that it does and that no task runs `mutants`.
- `docs/mutation-testing.md` — how to run and read it, the cost, the sample.
- `docs/development-setup.md` — the tool and its install command.
- `docs/coverage.md` — a link to the new page.

**Review findings:** 25 findings (medium 3, low 15, false 4, maybe-false 3). Patched: 16 rows in 11 fixes (2 medium entries: the exit-4 lists, the `git restore` advice; the rest low doc and test fixes). Deferred: the copy mode never completed a run (medium, unverified), plus the full run as a result for later. Rejected: sample choice (false: the intent names its modules as examples), hand-only checks of the script (false: no harness runs cargo-make scripts here), the xtask boundary (false: the intent's Notes require the rule), `exclude_globs` with `--file` (false: `--list` shows none in `cancel.rs`), path/glob not checked and zero-mutant parts (low/maybe-false: cargo-mutants already reports no mutants; a guard adds a branch), `exclude_re` per function (low: the intent asks for paths).

**Follow-up review pass (2026-12-03, Witnesses against their tests):** 21 findings (low 15, false 4, maybe-false 2). Patched: 6 low fixes — the gate check now counts every `mutants` in `Makefile.toml` against its section (it missed a script calling `cargo make mutants` and single quotes); witnesses added for the `--list` stale-list guard (the earlier check could not fail), the unknown-module refusal and the path or glob row; doc: no cargo in the checkout during an in-place run, "at least 7 GB", the closing sentence of "Sample runs" states its check, one line rewrapped. Deferred: `project-context.md` does not mention the task (agent-context file). Rejected: zero-mutant parts and unchecked paths (carried), script logic without a harness (carried false), matrix rows by hand (carried false), witness rule vacuous with no missed mutant (false), tool check before argument check (false), `--no-config` dropping the exclusion (low: an explicit opt-out).

**Follow-up review recommended:** false — this follow-up pass patched no high finding (patched: low 6).

**Verification:** see Verification above.

**Residual risks:** the full-run estimate extrapolates from three small modules with many inline-caught mutants; copy mode needs at least 7 GB free and has never finished a run; in-place runs must not overlap edits of the checkout or other cargo runs in it; the gate check fails on any new mention of `mutants` outside its section, a comment included.
