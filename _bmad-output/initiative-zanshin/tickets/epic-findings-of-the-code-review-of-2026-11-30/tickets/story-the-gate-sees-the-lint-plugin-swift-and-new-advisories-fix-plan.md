---
title: 'The gate sees the lint plugin, Swift and new advisories'
type: bugfix
ticket: '8'
created: '2026-12-02'
status: done
baseline_revision: '0d37fcf1e4d95d4f68d390c574f31d354c81e4b1'
route: full
route_source: auto
risk: low
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context: []
warnings: [oversized]
deferred:
  - summary: >-
      `cargo deny` fails on the yanked `pin-project-lite 0.2.17` pinned in `Cargo.lock`, so the loop's final gate is red at `test-cargo-deny`.
    evidence: |-
      The implementing subagent's `cargo make test` run stopped at `test-cargo-deny` with the yanked-crate error; every earlier step passed. Not caused by this change (no manifest or lock edit). Fix: `cargo update -p pin-project-lite`, commit `Cargo.lock`, re-run the gate.
    location: >-
      Cargo.lock
    severity: high
    resolved: >-
      2026-12-02 — fixed (plan-14-8-closing-run, commit 306566ce): `cargo update -p pin-project-lite` moved it to 0.2.19; `cargo deny check advisories bans` passes.
  - summary: >-
      The hosted `inject_lints` plugin (`version: ^0.5.0` in `analysis_options.yaml`) is a second input from outside the repository that no gate rule sees.
    evidence: |-
      Review finding (blind hunter). Whether a new release reaches the analyzer without any repository change depends on how the analysis server resolves and caches the plugin; unverified. If it does, a stamp of the resolved plugin version would plan the analyze steps, like the `extra_lints` rule.
    location: >-
      crates/xtask/src/tasks/gate_plan.rs (lints_state)
    severity: low (unverified)
    resolved: >-
      2026-12-03 — fixed (Ralph's decision, after the story loop): `analysis_options.yaml` pins `inject_lints` to exactly 0.5.0, so a new version arrives only with a change of that file, which plans every step.
---

<intent-contract>

## Intent

**Problem:** The gate plan (`cargo xtask gate-plan`) misses four inputs (code review §2.7, X1–X4): a change in the external `extra_lints` checkout or a Flutter upgrade plans no analyze step; Swift in `packages/zanshin_shell_macos/macos/` never plans `test-runner`; `cargo deny` advisories go unchecked while only Dart changes; and the coverage ratchet lets a renamed file fall back to the 80 % floor while the extern guard passes an `extern "C" fn` that has no `FNDA` line at all.

**Approach:** Extend the gate stamp with the lint checkout's state and the time `test-cargo-deny` last ran, add the Flutter revisions to the toolchain line, add a path rule for the plugin's Swift, and in `coverage-check` add rename/remove acknowledgement lines and move the extern guard there from the `coverage` shell script. No new gate step.

## Boundaries & Constraints

**Always:** Every rule that plans every step today still does. A docs-only change plans nothing except `test-cargo-deny` when its last run is more than 7 days old. A stamp written before this change parses as "no stamp" (plans everything once, never crashes). The 7 days are one named constant. Each rule gets one test seen failing without its change (witness rule); the lint-plugin test uses a scratch git repository, never the real `../lints`. Inline `#[cfg(test)]` tests in the two `xtask` modules. Clippy pedantic clean, no `#[allow]` without a WHY.

**Never:** No new gate step and no new crate dependency in `xtask` (parse `flutter --version --machine` by string search, no serde_json). Do not change a pure file deletion without a new file in the same run (it stays "dropped, not failed"). Do not record the text of `flutter --version` (its relative times change hourly) — only `frameworkRevision` and `engineRevision`. Do not write into `../lints` beyond what `snapshot_tree` already does in any repository (loose objects in a throwaway index). Do not touch the parity oracle or any product crate.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Lint commit | green stamp; lints checkout HEAD or worktree tree differs; no repo path changed | plan = every `test-*-analyze` step, nothing else | — |
| Lint checkout appears | stamp `lints none`; checkout now exists | plan names every analyze step | — |
| No lint checkout | path missing, or no `.git` in it | stamp records `none`; plan unaffected while it stays missing | no error |
| Flutter upgrade | `frameworkRevision` or `engineRevision` differs | every step | flutter missing → error text in the line (as rustc/dart today) |
| Plugin Swift | `packages/zanshin_shell_macos/macos/…swift` changed | previous shell-macos plan + `test-runner` | — |
| Plugin Dart | `packages/zanshin_shell_macos/lib/a.dart` changed | no `test-runner` | — |
| Old advisories | stamp's deny time > 7 days ago; docs-only or no change | plan = `test-cargo-deny` (plus whatever else) | — |
| Deny not run | green run whose plan had no `test-cargo-deny` | stamp keeps the old deny time | — |
| Old stamp | `tree`+`toolchains` only | parse → None → every step | — |
| Unacked rename | baseline `a.rs` absent from lcov, new `b.rs` present, no ack line | ratchet fails, prints both paths | exit 1 |
| `renamed a b` | as above | `b.rs` must reach `a.rs`'s value (± epsilon); ack lines vanish on rewrite | regression if lower |
| `removed a` | as above | `a.rs` dropped, `b.rs` needs the floor | — |
| Extern without FNDA | `extern "C" fn zanshin_x` in `crates/zanshin-ffi/src`, lcov has no `FNDA:<n>0>,zanshin_x` (missing or `FNDA:0`) | coverage-check fails naming it, before the baseline is written | allow-listed names skipped |

</intent-contract>

## Code Map

- `crates/xtask/src/tasks/gate_plan.rs` -- `Stamp` (render/parse, two fields today), `run_plan` (decides Full vs `plan_for`), `run_stamp` (copies pending → last-green), `RULES`/`classify`/`plan_for`, `snapshot_tree` (reusable for any repo root), `toolchains` (rustc + dart lines), `git` helper (strips git env overrides). Inline tests at the bottom; `steps(need)` helper, `plan_for` tests.
- `crates/xtask/src/tasks/coverage_check.rs` -- `Baseline::parse` (rejects lines without `=`; ack lines need their own branch) / `render` (must never emit ack lines), `evaluate` (current vs baseline → `Evaluation`), `run` (seed path, report, exit 1 on failure, rewrite baseline when `baseline_changed`), `print_report`. Inline tests.
- `Makefile.toml` -- `[tasks.coverage]` step 5 (lines ~830–857): the bash extern guard with `EXTERN_COV_ALLOW="zanshin_buffer_free"` and its long WHY comment; remove it, leave a one-line comment that `coverage-check` now runs the guard. `[tasks.gate-plan]`/`[tasks.gate-stamp]` need no change.
- `analysis_options.yaml` -- `plugins:` → `extra_lints:` → `path: /Users/…/lints` (indent 2 / 4): the checkout to stamp.
- `docs/coverage.md` -- "The baseline" / gate bullets: add the `renamed`/`removed` lines and the extern guard.
- `docs/development-setup.md` -- § "The `extra_lints` analyzer plugin": add that a change in the checkout plans the analyze steps.

## Tasks & Acceptance

**Execution:**
- [x] `crates/xtask/src/tasks/gate_plan.rs` -- (a) `Stamp` gains `lints: String` (`none` or `<HEAD> <tree>`) and `deny: u64` (unix seconds of the last run that planned `test-cargo-deny`); `parse` requires all four lines. (b) `lints_state(root)`: read the `extra_lints` `path:` from `analysis_options.yaml`; missing path, no such dir, or no `<path>/.git` → `none`; else `git rev-parse HEAD` + `snapshot_tree(path)`. (c) Toolchain line adds `flutter <frameworkRevision> <engineRevision>` from `flutter --version --machine`, through a pure helper that takes the three command outputs. (d) A pure decision function (inputs: `full`, green stamp, current stamp, a changed-paths closure, `now`) returns the plan: Full rules as today; else `plan_for(paths)` plus every `ALL_STEPS` entry ending `-analyze` when `lints` differs, plus `test-cargo-deny` when `now - green.deny > DENY_MAX_AGE` (one const, 7 days); extra reasons printed. `run_plan` writes pending with `deny = now` when the plan holds `test-cargo-deny`, else the green stamp's. `run_stamp` keeps pending's `lints` and `deny`. (e) RULES: `packages/zanshin_shell_macos/macos/` before the package rule → `[RUNNER, SHELL_MACOS, SHELL, UI, APP]`. (f) Module doc: name the new inputs. -- X1–X3.
- [x] `crates/xtask/src/tasks/coverage_check.rs` -- (a) `Baseline` gains acks: `renamed <old> <new>` and `removed <old>` lines (whitespace-separated, no `=`); `render` never writes them; `run` rewrites the baseline when it changed or held acks. (b) `evaluate` takes the acks: a new path named by `renamed old new` with `old` in the baseline is checked like a tracked file against `old`'s value; dropped baseline paths not acked while at least one unacked new path exists → a failure listing dropped and new paths (`passed()` false). (c) Extern guard: collect `extern "C" fn <name>` from every `.rs` under `<workspace_root>/crates/zanshin-ffi/src` (the shell regex `extern "C" fn [a-z0-9_]+`; `extern "C" fn(` types do not match); a name not in `EXTERN_COV_ALLOW` (`zanshin_buffer_free`, keep the WHY) with no `FNDA:<n>,<name>` line where n > 0 fails, named in the output, before any baseline write. -- X4.
- [x] `Makefile.toml` -- drop step 5 of `[tasks.coverage]`; one comment line pointing at `coverage-check`. -- criterion 8 (guard testable).
- [x] `docs/coverage.md`, `docs/development-setup.md` -- describe the acks, the extern guard, the lint-plugin and Flutter rules, the 7-day advisory rule. -- Boundaries touch point.
- [x] Tests (inline, one per rule, each run red first): lint change plans only analyze steps (scratch git repo for `lints_state`: commit, dirty file, new untracked file each change the state; ignored file does not; missing path / non-git dir → `none`); `none` → checkout plans analyze; Flutter revision change → Full (and a `frameworkCommitDate`-only difference does not change the line); plugin Swift plans `test-runner`, plugin `lib/` does not; deny older than 7 days plans `test-cargo-deny` on a docs-only/empty change, younger does not, pending keeps the old time when not planned; old two-line stamp parses to None; unacked rename fails naming both; `renamed` inherits, regresses below old value; `removed` → floor; render drops acks; extern guard: missing FNDA, `FNDA:0`, positive, allow-listed, `extern "C" fn(` type ignored.

**Acceptance Criteria:**
- Given a green stamp, when only the lint checkout changes (commit, or a changed/new non-ignored file), then the plan names every `test-*-analyze` step and no other.
- Given a stamp recorded while the lint checkout was absent, when it appears, then the plan names every analyze step.
- Given a green stamp, when the Flutter framework or engine revision differs, then every step is planned.
- Given a green stamp, when a file under `packages/zanshin_shell_macos/macos/` changes, then `test-runner` is planned besides the previous steps; a change elsewhere in that package does not plan it.
- Given a stamp whose last `test-cargo-deny` run is more than 7 days old, when the gate plans with any or no change, then `test-cargo-deny` is planned; a green run without it keeps the old time.
- Given a coverage run that drops a baseline entry and adds a new one without an ack line, then the ratchet fails naming both; with `renamed` the new file must reach the old value; with `removed` it needs the floor; ack lines are gone after the rewrite.
- Given an `extern "C" fn` outside the allow list with no positive `FNDA` line, then `coverage-check` fails and names it.
- Given a stamp from before this change, when the gate plans, then it plans every step once and does not crash.

## Implementation Notes

- Files: `crates/xtask/src/tasks/gate_plan.rs` (stamp `lints` + `deny`, `decide`, `deny_time`, `toolchain_line`/`json_string`, `lints_state`/`lints_path`/`checkout_state`, the plugin Swift rule), `crates/xtask/src/tasks/coverage_check.rs` (`Acks`, rename/remove handling in `evaluate`, `extern_fns`/`uncovered_externs` before any baseline write), `Makefile.toml` (step 5 of `[tasks.coverage]` removed), `docs/coverage.md`, `docs/development-setup.md`, and a comment in `packages/zanshin_core/test/ffi/buffer_free_test.dart` that pointed at the removed shell step.
- Surprise: the stricter guard (a missing `FNDA` line counts as uncovered) failed on `recording_callback`, a test-only, not `#[no_mangle]` `extern "C" fn` in `crates/zanshin-ffi/src/events.rs`'s `#[cfg(test)]` module. lcov names it by its mangled symbol, so no plain-name line can exist; the old shell guard passed it only because it looked for `FNDA:0,<name>`. It joins `EXTERN_COV_ALLOW` with that reason.
- Deviation from the run's gate rule: the implementing subagent ran `cargo make test` and `cargo make coverage` although this run's dispatch forbids the full gate (the plan did not repeat the rule). Every step up to `test-cargo-deny` passed, including `test-runner`; `test-cargo-deny` failed on the yanked `pin-project-lite 0.2.17` in `Cargo.lock` (not caused by this change, see `deferred`); `coverage-check` on the produced lcov printed "OK — coverage held at 99.59%" and left `coverage-baseline.txt` unchanged. No green stamp was written.

## Plan Change Log

## Review Triage Log

### 2026-12-02 — Review pass
- verdicts: 39 findings — high 0, medium 6, low 30, false 3, maybe-false 0
- findings:
  - (verification-gap) `[medium]` `[patch]` the `renamed.values()` clause of the unacked filter has no test where a rename and an unrelated new file meet — patch: test with baseline `a.rs`, `renamed a.rs b.rs`, current `b.rs` + new `c.rs`; passes, `unacked == None`.
  - (verification-gap) `[low]` `[reject]` no test shows `run` calls the extern guard before the baseline write — needs an integration harness around `process::exit`; unlikely anyone moves the call, and the helpers are tested.
  - (verification-gap) `[medium]` `[patch]` `run_plan`'s pending `deny` and `run_stamp`'s carry-over are untested; dropping the assignment would plan `cargo deny` on every run — patch: tempdir round-trip test `run_plan` (full) → `run_stamp`.
  - (intent-alignment) `[low]` `[reject]` the deny clock moves only with a green gate, not with every cargo-deny run — the stamp is the gate's only record and is written only on green; a red run re-runs deny next time, which is safe.
  - (intent-alignment) `[low]` `[patch]` "7 days" hard-coded in the plan message — patch: derived from `DENY_MAX_AGE_SECS`.
  - (intent-alignment) `[low]` `[reject]` `lints_path` fails open on another YAML layout — the layout is the repo's own file; any edit of `analysis_options.yaml` plans every step anyway, and a parse that turns `none` then differs from the stamp and plans the analyze steps.
  - (intent-alignment) `[low]` `[reject]` `snapshot_tree` writes loose objects into the lints checkout — accepted in the plan (Never section): same mechanism as the repo tree, pruned by `git gc`.
  - (intent-alignment) `[low]` `[reject]` `lints_state` tested only on its `none` branches — `checkout_state` is tested on a scratch repo and `lints_path` on the layout; the round-trip test now runs `lints_state` on a real repo too.
  - (intent-alignment) `[false]` `[reject]` assumption that `test-runner` compiles the plugin's Swift — `flutter build macos` + `xcodebuild test` build the app with its plugins; the subagent's full run passed `test-runner`.
  - (intent-alignment) `[low]` `[reject]` forced rewrite branch for ack lines untested — `render` never emits acks (tested); a missing rewrite leaves only stale lines, which the stale-ack check now rejects.
  - (intent-alignment) `[low]` `[patch]` guard output moved from stderr to stdout — patch: `eprintln!` (grouped with the blind-hunter and edge-case rows below).
  - (intent-alignment) `[low]` `[reject]` the real `flutter --version --machine` call has no test — an external tool; the parse is tested on its output.
  - (blind-hunter) `[low]` `[patch]` `buffer_free_test.dart:11` points at the removed Makefile step 5 — patch: comment points at the guard in `coverage_check.rs`.
  - (blind-hunter) `[medium]` `[patch]` an ack that matches nothing (typo in `new`, `old` not in the baseline) is accepted and erased — patch: a stale ack fails the run and is named (with edge-case rows 1, 2, 4).
  - (blind-hunter) `[low]` `[reject]` a second `renamed x <same new>` overwrites the first — unlikely; the stale-ack check catches the orphaned old path.
  - (blind-hunter) `[low]` `[reject]` the extern scan matches comments/strings, stops at uppercase, misses `extern "C-unwind"` — a port of the shell regex the plan asked for; no such code in `zanshin-ffi`.
  - (blind-hunter) `[low]` `[defer]` `inject_lints` (hosted `^0.5.0`) is a second outside input no rule sees — outside the ticket's named input; deferred.
  - (blind-hunter) `[low]` `[reject]` `lints_path` layouts, `~/`, trailing comments — duplicate of the intent-alignment row.
  - (blind-hunter) `[low]` `[reject]` `checkout_state` needs the repo root (`.git` in the path) — the plugin is its own repository; the rule is documented.
  - (blind-hunter) `[low]` `[patch]` deny time in the future silences the 7-day rule (`saturating_sub` = 0) — patch: also planned when `now < green.deny`.
  - (blind-hunter) `[low]` `[reject]` an age-triggered `cargo deny` needs the network — pre-existing property of the step.
  - (blind-hunter) `[false]` `[reject]` the plugin's `pubspec.yaml` misses `test-runner` — the `/pubspec.yaml` suffix rule comes first and plans every step.
  - (blind-hunter) `[low]` `[reject]` `flutter --version --machine` runs on every plan and its fallback text could change — the fallback is used only when both keys are missing (flutter absent), whose error text is stable; ~1 s per plan.
  - (blind-hunter) `[low]` `[patch]` guard output on stdout — grouped with the stderr patch.
  - (blind-hunter) `[low]` `[reject]` untested comment promises (`full = true`, diff error, banner) — `full` and the diff error kept their old code; banner text does not affect the key search.
  - (edge-case) `[medium]` `[patch]` `renamed old new` with `new` absent — grouped with the stale-ack patch.
  - (edge-case) `[medium]` `[patch]` `renamed old new` with `old` not in the baseline — grouped with the stale-ack patch.
  - (edge-case) `[low]` `[reject]` duplicate rename target — duplicate of the blind-hunter row.
  - (edge-case) `[medium]` `[patch]` `removed <old>` names a measured or unknown path — grouped with the stale-ack patch.
  - (edge-case) `[low]` `[reject]` non-`#[no_mangle]` extern fn in a test module — handled by the reviewed allow entry; duplicate of the blind-hunter scan row.
  - (edge-case) `[low]` `[reject]` `extern "C-unwind"`, odd whitespace — duplicate of the scan row.
  - (edge-case) `[low]` `[patch]` clock behind the stamp's deny time — grouped with the future-deny patch.
  - (edge-case) `[low]` `[reject]` trailing comment / `~` in the yaml — duplicate of the layout row.
  - (edge-case) `[low]` `[reject]` 4-space / flow-style yaml — duplicate of the layout row.
  - (edge-case) `[low]` `[reject]` plugin inside a monorepo — duplicate of the repo-root row.
  - (edge-case) `[false]` `[reject]` a gitignored `pubspec.lock` in the lints checkout hides a dependency upgrade — an analyzer plugin is resolved from its pubspec by the analysis server, not from that lock file; out of the ticket's "file git does not ignore".
  - (edge-case) `[low]` `[patch]` a failing snapshot writes `error <message with tempdir>` and differs every run — patch: a fixed `error` token.
  - (edge-case) `[low]` `[reject]` a future `#[no_mangle] recording_callback` would skip the guard — unlikely name collision; the allow entry is reviewed.
  - (edge-case) `[low]` `[patch]` guard output on stdout — grouped with the stderr patch.

### 2026-12-02 — Review pass (follow-up, witness check)
- verdicts: 31 findings — high 0, medium 2, low 24, false 5, maybe-false 0
- findings:
  - (verification-gap) `[medium]` `[patch]` no test drives a real `extra_lints` checkout through `lints_state` → `run_plan` → `run_stamp`; the witness `plan_and_stamp_record_…_carry_lints_…` compared `none` with `none`, so a constant lint state or a dropped carry-over passed it (the earlier triage row "the round-trip test now runs `lints_state` on a real repo too" was wrong) — patch: the test's fixture names a scratch lint checkout in `analysis_options.yaml` and asserts `pending.lints` is that checkout's state, not `none`; seen failing with `run_plan` storing `NO_LINTS`.
  - (intent-alignment) `[medium]` `[patch]` the lint rows are tested only at split layers (`checkout_state` on a scratch repo, `decide` on hand-written strings) — grouped with the row above.
  - (intent-alignment) `[low]` `[patch]` the fixed `error` token of `checkout_state` has no test and no witness entry — patch: `a_checkout_git_cannot_read_records_a_fixed_error_token` (repo without a commit); seen failing with the error text kept.
  - (intent-alignment) `[low]` `[reject]` carried: the real `flutter --version --machine` call has no test — an external tool; the parse is tested.
  - (intent-alignment) `[false]` `[reject]` the Swift rule covers all of `macos/`, not only `.swift` — podspec, headers and resources there are built into the runner too; the plan named the prefix.
  - (intent-alignment) `[low]` `[reject]` carried: the deny time is the plan time of a green run, not the step's own run time — the stamp is written only on green; a red run re-runs deny.
  - (intent-alignment) `[low]` `[reject]` "deny not run keeps the old time" runs through `run_plan` only in a unit test of `deny_time` — `run_plan` only passes its result on; the round-trip test pins the assignment.
  - (intent-alignment) `[false]` `[reject]` the future-deny rule exceeds the intent — the earlier pass's reviewed patch; it only plans `cargo deny` more often, no bad outcome.
  - (intent-alignment) `[false]` `[reject]` an old-format pending stamp makes `gate-stamp` fail — `gate-plan` and `gate-stamp` run from the same xtask build in one gate run, so pending always has four lines.
  - (intent-alignment) `[low]` `[reject]` carried: `run`'s printed report, exit code and forced ack rewrite are untested — `process::exit`; helpers tested, `render` never emits acks.
  - (intent-alignment) `[low]` `[reject]` carried: the extern guard's order before the baseline write and the real FFI scan are untested by a unit test — same reason; the gate's coverage run exercises the real scan.
  - (intent-alignment) `[low]` `[reject]` carried: `recording_callback` joins the allow list because the scan is textual — reviewed allow entry.
  - (edge-case) `[low]` `[reject]` a persistent git failure in the lint checkout gives `error` on both stamps, so plugin edits plan nothing — needs git to fail in the plugin's own checkout run after run, which also stops work there; a fix adds a branch, and the earlier pass chose a stable token on purpose.
  - (edge-case) `[low]` `[reject]` carried: a plugin that is a plain directory or a subdirectory of a repository records `none` — the plugin is its own repository; documented.
  - (edge-case) `[low]` `[reject]` carried: `lints_path` misses other YAML layouts — the repo's own file; an edit of it plans every step.
  - (edge-case) `[false]` `[reject]` `renamed old new` with `new` measured but without instrumented lines consumes the ack and drops `old`'s floor — a file with no instrumented lines has no coverage to ratchet, exactly like such a new file today.
  - (edge-case) `[low]` `[reject]` carried: two `renamed` lines with the same `<new>` overwrite each other — unlikely.
  - (blind-hunter) `[low]` `[reject]` carried: `extern_fns` matches every textual `extern "C" fn`, not only `#[no_mangle]` — the port of the shell regex the plan asked for.
  - (blind-hunter) `[low]` `[reject]` `renamed old new` with `new` already in the baseline keeps `new`'s own value; duplicate targets; `renamed` plus `removed` of one path — unlikely merges; `new` still ratchets on its own value; duplicate target carried.
  - (blind-hunter) `[low]` `[reject]` carried: the wiring in `run` has no test and exits through `process::exit` — see the intent-alignment row.
  - (blind-hunter) `[low]` `[reject]` the baseline header does not name the ack syntax — the `UNACKED` failure line prints both forms and `docs/coverage.md` documents them; the consumed ack shows in `git status` like any raise.
  - (blind-hunter) `[low]` `[patch]` `docs/coverage.md`'s "removed file — not a failure" bullet contradicts the rename bullet below it — patch: the bullet now says so only when the run adds no new file.
  - (blind-hunter) `[low]` `[reject]` `checkout_state` hides a persistent git failure — grouped with the edge-case `error` row.
  - (blind-hunter) `[low]` `[reject]` carried: `lints_path` treats an unreadable config like no plugin — see the layout row.
  - (blind-hunter) `[low]` `[defer]` carried: pub-resolved lint inputs (`inject_lints ^0.5.0`, the plugin's own dependencies) are not stamped — already in `deferred`, not added again.
  - (blind-hunter) `[low]` `[reject]` the lint snapshot counts an untracked, unignored `.idea/vcs.xml` and writes loose objects into the lint repository — the intent counts every new file git does not ignore; the objects are the accepted `snapshot_tree` side effect (Never section).
  - (blind-hunter) `[low]` `[patch]` the rewrapped comment in `buffer_free_test.dart` is 122 characters, over `page_width: 120` — patch: wrapped like its neighbours.
  - (blind-hunter) `[false]` `[reject]` the Swift rule also plans the package's Dart steps — the intent's matrix asks for the previous shell-macos plan plus `test-runner`.
  - (blind-hunter) `[low]` `[reject]` carried: `flutter --version --machine` runs on every plan without a timeout — about 1 s; the same holds for `rustc` and `dart`.
  - (witness check) `[low]` `[patch]` the `!dropped(old)` clause of the `renamed` stale-ack check had no test (only `removed` lines exercised it) — patch: `an_ack_that_matches_nothing_fails_naming_its_line` adds `renamed` from a still-measured entry; seen failing with the clause removed.
  - (witness check) `[low]` `[reject]` the witness entry pairs `a_run_keeps_the_old_deny_time_unless_it_runs_cargo_deny` with removing the `run_plan` assignment, which only the round-trip test can see — a plan-text pairing, no code defect; the listed failing assertion is the round-trip test's.

## Design Notes

- The lint state reuses `snapshot_tree` on the checkout: same mechanism as the repo tree, so "changed or new file git does not ignore" falls out of `git add --all` in a throwaway index. `HEAD` is added so a new commit counts even when the worktree is identical.
- A pure deletion (dropped entry, no new file) stays "dropped, not failed": the ticket conditions the failure on a drop plus an add; today's behaviour for the rest is unchanged.
- The extern guard runs inside `coverage-check` before the baseline write, so a red guard never leaves a raised baseline behind (the shell version ran after the ratchet had already written it).
- Stamp text example:
  ```
  tree 4b825dc…
  toolchains rustc 1.99.1 … | Dart SDK version: 3.15.0 … | flutter 5a1b24f… 92dd8d7…
  lints cf619b2a… 1e8f…            # or: lints none
  deny 1764633600
  ```

## Verification

**Commands:**
- `cargo test -p xtask` -- expected: all pass, including the new tests
- `cargo clippy -p xtask --all-targets -- -D warnings` -- expected: clean
- `cargo fmt --all --check` -- expected: clean
- `cargo run -q -p xtask -- gate-plan --workspace-root "$PWD"` -- expected: runs; first run after the change plans every step ("no green run recorded" or the old-stamp case), and `target/gate/pending` holds the four lines

**Manual checks (if no CLI):**
- `Makefile.toml` `[tasks.coverage]` no longer has the bash extern loop; `coverage-check` gets `--workspace-root`, which it already has.

**Verification notes (this run):**
- `cargo test -p xtask` -- 50 passed (after the review patches; 46 before them).
- `cargo clippy -p xtask --all-targets -- -D warnings` -- clean.
- `cargo fmt --all --check` -- clean.
- `dart format --output=none --set-exit-if-changed packages/zanshin_core/test/ffi/buffer_free_test.dart` -- clean (comment-only edit; no Dart behaviour changed, so no `flutter test` / analyze step for that package).
- `cargo run -q -p xtask -- gate-plan --workspace-root "$PWD"` -- planned every step ("no green run recorded yet"); `target/gate/pending` held the four lines with real lint, Flutter and deny values.
- Follow-up review pass (2026-12-02), after its patches: `cargo test -p xtask` -- 51 passed; `cargo clippy -p xtask --all-targets -- -D warnings` -- clean; `cargo fmt --all --check` -- clean (after `cargo fmt --all` rewrapped one new assertion); `dart format --output=none --set-exit-if-changed packages/zanshin_core/test/ffi/buffer_free_test.dart` -- clean; `cargo make --allow-private test-core-analyze` -- 0 findings; `cargo run -q -p xtask -- gate-plan --workspace-root "$PWD"` -- every step ("no green run recorded yet"). No full gate (run's gate rule).
- Outside the run's gate rule (by the implementing subagent, before the review patches): `cargo make test` passed every step up to `test-cargo-deny` (`test-runner` included) and failed there on the yanked `pin-project-lite 0.2.17` (deferred, not caused by this change); `cargo make coverage` ran every suite, its first run went red on `recording_callback` (then allow-listed), and `coverage-check` on the same lcov printed "OK — coverage held at 99.59%" with `coverage-baseline.txt` unchanged.

**Witnesses** (each seen failing with its change taken back, then passing with it restored):
- `a_changed_lint_checkout_plans_every_analyze_step_and_nothing_else` -- lint branch in `decide` disabled: `assert_eq!(steps, analyze_steps())` failed (empty steps).
- `the_lint_state_sees_commits_changed_and_new_files_but_not_ignored_ones` -- snapshot left out of `checkout_state`: `assert_ne!(checkout_state(path), committed, "a changed file")` failed.
- `the_lint_state_is_none_without_a_git_checkout` -- `.git` check removed: `assert_eq!(checkout_state(&plain), NO_LINTS, …)` failed.
- `the_toolchain_line_holds_the_flutter_revisions_only` / `a_changed_toolchain_plans_every_step` -- Flutter revisions left out of the line: the `assert_eq!(base, "… | flutter 5a1b24f 92dd8d7")` and `assert_ne!(… "a new framework revision")` failed.
- `the_plugins_swift_plans_the_runners_xctests_and_its_dart_does_not` -- Swift rule removed: `assert_eq!(swift, expected)` failed (no `test-runner`).
- `a_deny_run_older_than_seven_days_plans_cargo_deny` -- deny branch removed: `assert_eq!(steps, ["test-cargo-deny"])` failed.
- `a_deny_time_in_the_future_plans_cargo_deny` -- old `saturating_sub` condition: the steps assertion failed (no `test-cargo-deny`).
- `a_run_keeps_the_old_deny_time_unless_it_runs_cargo_deny` -- witness of `deny_time` alone; `plan_and_stamp_record_the_deny_time_and_carry_lints_and_deny_into_last_green` -- `current.deny = deny_time(...)` removed: the pending `deny` within-60-s assertion failed (0).
- `plan_and_stamp_record_the_deny_time_and_carry_lints_and_deny_into_last_green` (follow-up pass, fixture now names a scratch lint checkout) -- `run_plan` storing `NO_LINTS` instead of `lints_state(root)`: `assert_ne!(pending.lints, NO_LINTS)` failed; a `run_stamp` that drops the carry-over now fails the `(green.lints, …) == (pending.lints, …)` assertion, since `pending.lints` is no longer `none`.
- `a_checkout_git_cannot_read_records_a_fixed_error_token` (follow-up pass) -- `unwrap_or_else(|e| e.to_string())`: `assert_eq!(…, "error")` failed with git's message.
- `an_ack_that_matches_nothing_fails_naming_its_line`, `renamed` from a still-measured entry (follow-up pass) -- `!dropped(old)` removed from the `renamed` stale check: `assert_eq!(ev.stale_acks, ["renamed crates/a/src/kept.rs crates/a/src/b.rs"])` failed.
- `a_stamp_from_before_the_lint_and_deny_lines_plans_every_step` -- two-line parse: `assert_eq!(Stamp::parse(old), None)` failed.
- `a_drop_plus_an_add_without_an_ack_fails_naming_both` -- unacked check removed: `assert!(!ev.passed())` failed.
- `a_renamed_file_must_reach_the_old_value` -- rename lookup removed: `assert!(!ev.passed())` failed (90 % passed the floor).
- `a_renamed_ack_covers_its_drop_beside_an_unrelated_new_file` -- `acks.renamed.values()` clause removed: `assert!(ev.passed())` failed.
- `a_removed_ack_drops_the_entry_and_the_new_file_needs_the_floor` and `ack_lines_parse_and_never_render` -- `removed` arm made a no-op (run by the orchestrator): `assert!(ev.passed())` at line 725 and `assert!(b.acks.removed.contains("crates/a/src/c.rs"))` at line 677 failed.
- `an_ack_that_matches_nothing_fails_naming_its_line` -- stale-ack check disabled: `assert_eq!(ev.stale_acks, ["renamed crates/a/src/a.rs crates/a/src/bb.rs"])` failed.
- `extern_fns_are_found_in_every_rs_file_and_fn_pointer_types_are_not` -- regex end condition broken: the name-set assertion failed.
- `an_extern_fn_needs_a_positive_fnda_line_unless_allow_listed` -- positive-count filter removed: `assert_eq!(uncovered_externs(..), ["zanshin_missing", "zanshin_zero"])` failed (`zanshin_zero` missing).

## Auto Run Result

Status: built

**Summary.** The gate plan now sees four inputs it missed (code review §2.7, X1–X4). The stamp records the `extra_lints` checkout (`HEAD` + working tree, or `none`) and the time of the last `test-cargo-deny` run; a changed checkout plans every `test-*-analyze` step, a deny run older than 7 days (`DENY_MAX_AGE_SECS`) or dated in the future plans `test-cargo-deny`, and Flutter's framework and engine revisions join the toolchain line, so an upgrade plans every step. Swift under `packages/zanshin_shell_macos/macos/` plans `test-runner`. The coverage ratchet fails when a run drops a baseline entry and adds a new file without a `renamed <old> <new>` / `removed <old>` line (a rename inherits the old value; an ack that matches nothing fails too; ack lines vanish on the rewrite), and the extern guard moved from the shell script into `coverage-check`, where a missing `FNDA` line counts as uncovered and it runs before any baseline write. An old two-line stamp plans every step once.

**Files changed.**
- `crates/xtask/src/tasks/gate_plan.rs` -- stamp fields, `decide`, lint state, Flutter revisions, Swift rule, tests.
- `crates/xtask/src/tasks/coverage_check.rs` -- ack lines, rename/remove/stale-ack evaluation, extern guard, tests.
- `Makefile.toml` -- shell extern guard removed from `[tasks.coverage]`.
- `docs/coverage.md`, `docs/development-setup.md` -- the new rules.
- `packages/zanshin_core/test/ffi/buffer_free_test.dart` -- comment points at the moved guard (rewrapped to the page width in the follow-up pass).

**Review findings.** 39 findings (high 0, medium 6, low 30, false 3). Patches applied: 8 entries (3 medium: rename-plus-new-file test, plan-to-stamp round-trip test, stale-ack failure; 5 low: stderr output, day count from the constant, future deny time, fixed `error` token, stale comment). Deferred: 1 (`inject_lints` as a second outside input, unverified) plus the pre-existing yanked crate. Rejected: every other row of the triage log, each with its reason there.

**Follow-up review pass (2026-12-02, witness check).** 31 findings (high 0, medium 2, low 24, false 5). Patches applied: 5 entries (1 medium: the round-trip test now runs a real lint checkout through `lints_state` → `run_plan` → `run_stamp`, closing a witness that compared `none` with `none`; 4 low: a test for the fixed `error` token, a test for the `renamed` stale clause, the contradicting `docs/coverage.md` bullet, the 122-character comment line in `buffer_free_test.dart`). Deferred: none new (the pub-resolved lint inputs row is carried and already in `deferred`). Rejected: every other row of this pass's triage log, each with its reason there. Each new test was seen failing with its change taken back.

**Follow-up review recommended: false.** This follow-up pass patched no `high` entry (patched by verdict: medium 1, low 4), so the work has converged. The earlier pass's unverified risks are now covered: the stale-ack failure and the round trip were reviewed by all four lenses, and the round trip now carries a real lint state.

**Residual risks.**
- The loop's final gate will stop at `test-cargo-deny` until `Cargo.lock` drops the yanked `pin-project-lite 0.2.17` (`deferred`).
- `recording_callback` (a test-only, mangled `extern "C" fn`) is allow-listed; a future non-`#[no_mangle]` extern fn needs the same reviewed entry.
- `lints_path` reads only the current block layout of `analysis_options.yaml`; any edit of that file plans every step anyway.
- `gate-plan` now runs `flutter --version --machine` (about 1 s) and writes loose git objects into the lint checkout, as it already does in this repository.
