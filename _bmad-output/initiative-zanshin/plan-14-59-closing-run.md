---
title: 'Story 14.59 closing run: the worker tests name the tasks that pin their environment'
type: chore
ticket: ''
created: '2026-12-07'
status: built
baseline_revision: '3c5b8608bf7b4167f4bd57c9416e92af9f1d4e5a'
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

**Problem:** Item 1 of Story 14.59's deferrals: the header comments of nine worker tests in `packages/zanshin_core/test/worker/` say that `[tasks.test-flutter]` pins `JJ_CONFIG` and `GIT_CONFIG_GLOBAL`. That task runs `app`. This package's suite runs through `test-core` and `coverage`, so the comments send a reader to the wrong task.

**Approach:** The nine comments (`git`, `change`, `file_ops`, `status`, `bookmark_ops`, `zanshin_worker`, `tags`, `mutate`, `op_log`) name `[tasks.test-core]` and `[tasks.coverage]`. No code changes.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Work off only item 1. Story 14.59's finished plan is not resumed or reviewed.

</intent-contract>

## Implementation Notes

Oneshot: 17 comment lines in nine test files, one mechanical change.

- Verified against the current code: the item is real. `[tasks.test-flutter]` runs `flutter test` with `cwd = "app"`. `[tasks.test-core]` sets both variables to `""` in its `env`, and `[tasks.coverage]` sets them on its `dart test` line. `rg test-flutter packages/zanshin_core` found exactly the nine files.
- The other worker tests with this comment name only `[tasks.test-core]`. That is right, so they stay. The nine name both tasks, as the item asks.

## Plan Change Log

## Review Triage Log

### 2026-12-07 — Review pass
- verdicts: 11 findings — high 0, medium 0, low 5, false 6, maybe-false 0
- findings:
  - `[low]` `[reject]` (blind) The note in `zanshin_worker_test.dart` says that `make_settings()` in `zanshin-jj` supplies the identity, not the environment. — True and older than this change: the only `make_settings` is in `crates/xtask`, and `JJ_USER` / `JJ_EMAIL` supply the identity. The intent excludes it ("exactly these items, nothing else"). Listed under residual risks.
  - `[false]` `[reject]` (blind) The comments leave out `XDG_CONFIG_HOME`. — They do not claim to list every pinned variable. `startTestWorker` documents `XDG_CONFIG_HOME` and fails with its name when it is not pinned.
  - `[false]` `[reject]` (blind) The comments do not say how to run the file. — A wrong run already says it: `startTestWorker` fails with "run `cargo make test-core <path>`".
  - `[low]` `[reject]` (blind) `zanshin_worker_test.dart:9-13` says `flutter test` builds the native asset. — True and older: this package runs `dart test`. It is not the task that pins the environment, so the intent excludes it. Listed under residual risks.
  - `[low]` `[reject]` (blind) `change_test.dart:8` points to `app/test/worker/status_test.dart`, which is gone. — True and older; the intent excludes it. Listed under residual risks.
  - `[false]` `[reject]` (blind) The nine now word the fact differently from the siblings, which name only `[tasks.test-core]`. — Both wordings are right, and the folder already had several. The item names both tasks.
  - `[false]` `[reject]` (blind) The new lines are not wrapped at 80 columns. — The page width is 120, and the longest new line has about 100. `graph_layout_test.dart` has the same comment at more than 90.
  - `[false]` `[reject]` (intent-alignment) No test exercises the comments. — There is no behaviour to test; the search and `Makefile.toml` are the evidence.
  - `[low]` `[reject]` (intent-alignment) The nine name two tasks, the siblings one. — As for the blind finding; a change to the siblings is outside the intent.
  - `[low]` `[reject]` (intent-alignment) `zanshin_worker_test.dart:10` and `test/ffi/diagnostics_test.dart:14` still name `flutter test`. — As for the blind finding.
  - `[false]` `[reject]` (intent-alignment) The plan has no check outcomes, no "no behaviour" line and no `## Auto Run Result`. — Written at Finalize, as the workflow orders.

## Verification

**Commands:**
- `rg test-flutter packages/zanshin_core` -- expected: no match
- `cargo make test-core <the nine files>` -- expected: passes
- `cargo make --allow-private test-core-analyze` -- expected: no finding
- `cargo make --allow-private test-core-format` -- expected: no file changed

**Checks run:**
- `rg test-flutter packages/zanshin_core` -- nine files before the change, no match after
- `cargo make test-core test/worker/{git,change,file_ops,status,bookmark_ops,zanshin_worker,tags,mutate,op_log}_test.dart` -- 118 passed
- `cargo make --allow-private test-core-analyze` -- 0 findings
- `cargo make --allow-private test-core-format` -- 180 files, 0 changed
- No Rust file changed, so no cargo check applies. The full gate was not run (gate rule).

**Witnesses:** none; this run changes only comments, no behaviour.

## Auto Run Result

Status: built

**Items:**
1. Fixed (d322f200b8db583c4d61d4801ff44177ae21aa20). The item was real in all nine files.

**Summary:** The header comments of the nine worker tests name `[tasks.test-core]` and `[tasks.coverage]`, the two tasks that pin `JJ_CONFIG` and `GIT_CONFIG_GLOBAL` for this package.

**Files changed** (under `packages/zanshin_core/test/worker/`):
- `git_test.dart`, `change_test.dart`, `file_ops_test.dart`, `status_test.dart`, `bookmark_ops_test.dart`, `zanshin_worker_test.dart`, `tags_test.dart`, `mutate_test.dart`, `op_log_test.dart` -- the header comment

**Review findings:** 11 findings from four lenses; two lenses reported none. Nothing patched, nothing deferred. 5 low and 6 false findings rejected, with the reasons in the triage log. Patched by verdict: high 0, medium 0, low 0.

**Follow-up review recommended:** false. Nothing was patched.

**Verification:** see "Checks run" above. The full gate is left to the story loop.

**Residual risks:** none from this change. Older comments in `packages/zanshin_core/test/` are still wrong, outside this item:
- `worker/zanshin_worker_test.dart:20-21`: the identity comes from `JJ_USER` / `JJ_EMAIL`, not from a `make_settings()` in `zanshin-jj`.
- `worker/zanshin_worker_test.dart:9-13` and `ffi/diagnostics_test.dart:14`: this package's suite runs with `dart test`, not `flutter test`.
- `worker/change_test.dart:8`, `ffi/change_test.dart:7` and `ffi/status_test.dart:7`: they point into `app/test/worker/` and `app/test/ffi/`, which no longer exist.
