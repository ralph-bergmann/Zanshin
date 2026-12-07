---
title: "A Dart test run never writes into the developer's jj config [test]"
type: chore
ticket: '59'
created: '2026-12-07'
status: built
baseline_revision: '9120b39344cb4bc5f531af511a0cb78f97bea362'
route: full
route_source: auto
risk: low
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - _bmad-output/project-context.md
warnings: [oversized]
deferred:
  - summary: >-
      The header comments of nine worker tests in packages/zanshin_core name the wrong cargo-make task for the pinned environment.
    evidence: |-
      They say JJ_CONFIG / GIT_CONFIG_GLOBAL are pinned by `[tasks.test-flutter]`, which runs `app`. For this package it is `test-core` and `coverage`. Files: git, change, file_ops, status, bookmark_ops, zanshin_worker, tags, mutate and op_log (`rg test-flutter packages/zanshin_core/test`).
    location: >-
      packages/zanshin_core/test/worker/git_test.dart:19
    severity: low
    resolved: >-
      2026-12-07 — fixed (plan-14-59-closing-run, commit d322f200): the nine header comments name test-core and coverage.
---

<intent-contract>

## Intent

**Traces:** R22

**Problem:** A plain `flutter test` / `dart test` (without `cargo make`) leaves `XDG_CONFIG_HOME` unpinned, so tests that start a real worker write repository config into the developer's `~/.config/jj/repos` and read the developer's own jj config. Some tests check the pin, each in its own way; most do not.

**Approach:** One shared helper per package starts a real worker and fails first when the pin is missing. Every test uses it, a guard test per package names any file that goes around it, and `cargo make test-core <path>` runs a single file of `packages/zanshin_core` with the pin.

"Pinned" means: `XDG_CONFIG_HOME` is the gate's `target/test-xdg-config`. "Plain" means: `flutter test` or `dart test` without `cargo make`.

## Boundaries & Constraints

**Always:**
- Without the pin a test that would start a real worker fails before the worker starts. It never skips (Ralph, 2026-12-07).
- What each test checks stays the same. Under the pin the same tests run as before, plus the new ones.
- Files are changed with Edit/Write, never with sed, perl, python or heredocs through Bash (the project settings deny those). Every command runs in the foreground.
- Comments explain why and name no story, epic or ticket. Untouched comments stay as they are.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**
- No change to product code (`lib/` trees, Rust crates), to Rust tests, or to `.claude/skills/story-loop/SKILL.md` (the loop's orchestrator changes it later).
- Never run a worker test plain against the developer's real `~/.config/jj`: a run without the pin uses a throwaway `XDG_CONFIG_HOME`.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R22 | Pinned start | `XDG_CONFIG_HOME` ends with `/target/test-xdg-config` | The helper starts and returns a real worker | No error expected |
| R22 | Plain start | `XDG_CONFIG_HOME` unset | No worker starts | `TestFailure` whose message names `cargo make test-app <path>` (app) or `cargo make test-core <path>` (core) |
| R22 | Other folder | `XDG_CONFIG_HOME` set to any other folder | No worker starts | The same `TestFailure` |
| R22 | Bypass | A test file calls `ZanshinWorker.start` (call or tear-off), or the dot shorthand `await .start()`; in `app` also `loadBootValues(` without `startWorker:`, whose default is `ZanshinWorker.start` | The package's guard test fails and names the file | -- |
| R22 | Look-alike | `stopwatch.start()`, `timer?.start()`, `x..start()`, `textAlign: .start`, a commented-out `ZanshinWorker.start()` line | The guard does not report it | -- |

</intent-contract>

## Code Map

- `app/test/helpers/pinned_jj_config.dart` -- `jjConfigPinned` and `unpinnedJjConfigSkip`; both go away. No user outside `app/test`.
- `app/test/helpers/test_component.dart:185` -- `setUpTestWorker()` starts the worker for six widget-test files; it must go through the helper.
- `app/lib/src/app/boot/boot_module.dart:27` -- `loadBootValues(..., startWorker = ZanshinWorker.start)`, read-only. Tests already pass `startWorker:` in every call.
- `app/test`, files with `ZanshinWorker.start` (16 plus `test_component.dart`) -- list them with `rg -l 'ZanshinWorker\s*\.\s*start' app/test`.
- `app/test`, old checks -- `unpinnedJjConfigSkip` in `conformance/{remote_sync,projects_environment,immutable_refusal}_conformance_test.dart` and `features/{sync/remote_sync,graph/graph_real_repo,graph/real_shapes_layout,graph/graph_error_real_worker,graph/graph_actions,projects/worker_project_repos}_test.dart`; inline `xdg == null || !xdg.endsWith(...)` + `fail` in `remote_sync_test.dart:147`, `graph_actions_test.dart:747`, `worker_project_repos_test.dart:514` and `:604`. The header comments of `remote_sync_test.dart` and `worker_project_repos_test.dart` describe the old checks.
- `packages/zanshin_core/test/worker/*.dart` -- 48 files with `ZanshinWorker.start`. `events_test.dart` also passes `failBeforeHandshake: true` and `throwAsyncErrorAfterHandshake: true`.
- `packages/zanshin_core/test/worker/`, old checks -- `Platform.environment['XDG_CONFIG_HOME'] ?? fail(...)` in creation, remote_changes, tags, graph_tracked, snapshot, workspace, bookmarks, secure_config, bookmark_ops, warnings, network_operation, file_ops, error_reports and config. `config_test.dart` also uses the value (`xdg`).
- `packages/zanshin_core/test/ffi/` -- decodes bytes and calls adapters without a repository; starts no worker.
- `app/test/process_spawn_guard_test.dart` -- the house pattern of a guard that reads sources: matcher cases first, then the scan, with `scanned > 0`.
- `Makefile.toml:118` `test-app` / `test-flutter` -- the pinned app run that takes paths. `Makefile.toml:203` `test-core` -- private, `dart test` without arguments, pinned through `env`.
- `README.md:205-220` -- the section on the gate.
- `_bmad-output/project-context.md` § "Property of every test suite" and § "Build commands" -- where the new rule and `test-app` / `test-core <path>` belong.

## Tasks & Acceptance

**Execution:**
- [x] `app/test/helpers/test_worker.dart` -- new, replaces `pinned_jj_config.dart` (delete it): `startTestWorker({Map<String, String>? environment})`, default `Platform.environment`; fails as in the matrix, else returns `ZanshinWorker.start()`.
- [x] `packages/zanshin_core/test/support/test_worker.dart` -- new: the same for this package, passing `failBeforeHandshake` and `throwAsyncErrorAfterHandshake` through.
- [x] `app/test/test_worker_guard_test.dart`, `packages/zanshin_core/test/test_worker_guard_test.dart` -- new: the helper's refusals, the matcher's cases from the matrix, and the scan of the package's own `test/` folder. The scan skips only the helper and the guard itself. Write them before the migration and record the red run, which names every file not migrated yet.
- [x] `app/test/**`, `packages/zanshin_core/test/worker/*.dart` -- start every real worker through `startTestWorker`; delete the old checks, their comments, the `setUpAll` blocks and the imports they leave empty. In `config_test.dart` read `xdg` in `setUp` after the worker has started.
- [x] `Makefile.toml` -- `test-core` is public, takes paths, and without one runs the whole suite; describe it as `test-app` is described. `"${@}"` in `args` is cargo-make's way to pass arguments through: check that it adds no empty argument when there is none.
- [x] `README.md`, `_bmad-output/project-context.md` -- short: run single test files with `cargo make test-app <path>` / `cargo make test-core <path>` (paths relative to the package); a Dart test starts a real worker only through `startTestWorker`.

**Acceptance Criteria:**
- R22: WHEN the story reproduces the defect, the plan shall list the new config folders per test file that starts a real worker, measured with a throwaway `XDG_CONFIG_HOME` (Design Notes).
- R22: WHEN either suite runs plain, the run shall add no folder to the jj config store, and every test that would start a real worker shall fail, not skip, with the pinned command in its message.
- R22: WHEN either suite runs plain, a test that starts no real worker shall run as before.
- R22: WHEN a test file starts a real worker without the helper, the package's guard test shall fail and name the file.
- R22: WHEN the developer runs `cargo make test-core <path>`, only that path shall run, with the gate's pinned environment.
- R22: WHEN the developer runs `cargo make test-core` without a path, the whole suite shall run.
- R22: WHEN both suites run pinned, every test of the baseline (app 3665, core 1260, none skipped; names in `app-before.json` and `core-before.json`, see Verification) shall run and pass, plus the new ones.

## Implementation Notes

- `events_test.dart`: the pre-handshake test expected any error (`isA<Object>()`), so the helper's own refusal satisfied it and it passed plain. It now expects the `StateError` the worker's early death gives.
- The helper also refuses a relative `XDG_CONFIG_HOME`: jj ignores one and uses `~/.config`.
- The app's guard also wants `adoptShellEnvironment:` in every `loadBootValues(`. Its default replaces the cdylib's environment by the login shell's, which can undo the pin after the helper has checked it.
- The guards' dot-shorthand pattern is wider than the one in the Design Notes: it also finds `fresh ? .start() : other`, `[.start()]` and `{.start()}`.
- Every `setUp` and `setUpAll` in `packages/zanshin_core/test/worker/` starts the worker first. Before, a plain run created the temp folder, was refused, and the `tearDown` threw on the unset worker before it deleted the folder. The shutdown test in `events_test.dart` keeps its order: it registers the deletion before it starts the worker, so it leaves nothing.
- 15 tests need no worker but sat behind a `setUpAll` that starts one, so a plain run no longer ran them. They run plain again, with the same full names:
  - `graph_actions_test.dart` starts its worker on first use; its 8 command tests never do.
  - `requests that differ only in their track lists are not equal` moved from `remote_sync_test.dart` to `sync_model_test.dart`.
  - The 4 golden-record tests of `graph_layout_test.dart` are declared outside the group that starts the worker.
  - `a broken layout-input rule is the model's ffi.unknown, the rule first` and `a CRLF description's subject drops the \r, as jj's first_line() does` moved from `repo_graph_source_test.dart` to the new `graph_source_test.dart`.
- Where a `setUpAll` starts the worker, a plain run reports one failed `(setUpAll)` with the pinned command and does not list the tests behind it. That is how `package:test` works. The `(tearDownAll)` then also fails with a `LateInitializationError`.
- 24 widget tests start the worker inside `tester.runAsync`. Their error text is "Test failed. See exception logs above."; the pinned command is in the printed log.

## Plan Change Log

## Review Triage Log

### 2026-12-07 — Review pass
- verdicts: 41 findings — high 0, medium 7, low 26, false 8, maybe-false 0
- findings (blind-hunter):
  - `[medium]` `[patch]` A refused test leaks its temp folder and adds a second error — two plain runs left 916 `zanshin_*` folders. Every `setUp`/`setUpAll` of the core worker tests now starts the worker first; a plain core run leaves none. The second error from `tearDown` stays.
  - `[medium]` `[patch]` Some files run `git` or `tar` before they refuse — the same order fix.
  - `[medium]` `[patch]` Two tests of `repo_graph_source_test.dart` need no worker but do not run plain — moved to `graph_source_test.dart` under the same names.
  - `[low]` `[reject]` `startTestWorker(environment: …)` can itself go around the pin — only by passing a false pinned path on purpose; the fix splits the helper.
  - `[low]` `[reject]` Only `XDG_CONFIG_HOME` is checked — the ticket defines "pinned" as this variable, and the message names the command that pins all of them.
  - `[low]` `[reject]` `loadBootValues` is counted per file, and a tear-off is not seen — nobody uses it that way; the fix needs an argument parser.
  - `[low]` `[patch]` The source cleaning is weak and the shorthand pattern misses `? .start()`, `[.start()]`, `{.start()}` — the pattern now finds them. A trailing comment or a string that names `ZanshinWorker.start` fails loudly and names the file; not worth a tokenizer.
  - `[low]` `[reject]` A test that calls the FFI adapters directly is not seen — the ticket's guard is about worker starts, and today's direct calls write nothing (plain core run: no `jj` folder).
  - `[low]` `[reject]` `benchmark/` and `app/integration_test/` are not scanned — the ticket names `app/test` and `packages/zanshin_core/test`.
  - `[false]` `[reject]` The guard exists twice — decided: the guard fails "when the package's tests run", one helper per package plus a guard test.
  - `[low]` `[reject]` The lazy worker in `graph_actions_test.dart` could start twice — its callers run one after another; the file has no `Future.wait`.
  - `[low]` `[defer]` Header comments of nine core tests say `[tasks.test-flutter]` pins their environment — older than this change.
  - `[low]` `[patch]` `test-core` lost its `description` — it is back and names the optional paths.
  - `[low]` `[reject]` The suffix rule has no test for `…-old`, a trailing slash or another checkout — the first two are refused by `endsWith`; another checkout's folder is a throwaway folder too.
  - `[low]` `[patch]` The moved golden-record test's name is not explained — the comment now says it keeps the full name.
  - `[low]` `[patch]` The README promises that every test fails — it now says the run fails and its output names the command.
  - `[false]` `[reject]` The story loop still asks for `flutter test` — the ticket leaves this edit to the loop's orchestrator.
- findings (edge-case-hunter):
  - `[low]` `[patch]` A relative `XDG_CONFIG_HOME` passes the check, but jj ignores it — both helpers refuse it, with a test in both packages.
  - `[low]` `[reject]` `JJ_CONFIG` may be unset under a hand-set pin — as above: the ticket's definition of "pinned".
  - `[medium]` `[patch]` `setUp`/`tearDown` pairs leak the temp folder — the order fix above.
  - `[low]` `[reject]` A `loadBootValues` tear-off is not seen — as above.
  - `[low]` `[reject]` An unrelated `startWorker:` offsets a bare boot — as above.
  - `[low]` `[patch]` The dot shorthand in a ternary is missed — the pattern fix above.
  - `[low]` `[reject]` `ZanshinWorker.start` in a trailing or block comment fails the guard — as above.
  - `[medium]` `[patch]` `a broken layout-input rule …` does not run plain — moved, as above.
  - `[low]` `[reject]` Behind a failed `setUpAll` the tests are missing from the report instead of failing — `package:test` works this way; the run is red and names the command.
- findings (verification-gap):
  - `[medium]` `[patch]` The guard accepts a `loadBootValues` without `adoptShellEnvironment:`, whose default can undo the pin — the guard now wants both arguments.
  - `[medium]` `[patch]` A plain `dart test` leaves temp folders behind — the order fix above.
- findings (intent-alignment, descriptive):
  - `[false]` `[reject]` No committed test looks at the file system in a plain run — the plain runs under Verification are that witness, as the ticket asks.
  - `[false]` `[reject]` The scan naming a file was seen by hand only — that is the ticket's witness for the guard, and the red run is recorded.
  - `[low]` `[reject]` `cargo make test-core <path>` has only manual runs — a lost pin fails the worker tests, and an ignored path visibly runs the whole suite.
  - `[false]` `[reject]` The full gate did not run — the gate rule of this run.
  - `[low]` `[reject]` The guard watches worker starts, not all jj access — as above.
  - `[false]` `[reject]` The guard detects, it does not prevent — criterion 4 asks for exactly this.
  - `[low]` `[patch]` The guard is textual: a tear-off of `loadBootValues` and a ternary shorthand do not match — the ternary is fixed, the tear-off rejected as above.
  - `[low]` `[reject]` Three `benchmark/` files start a worker directly — outside the ticket's scope, as above.
  - `[low]` `[reject]` Only `XDG_CONFIG_HOME` is checked, by its ending — as above.
  - `[low]` `[reject]` Not every affected test is reported as failed — as above, `setUpAll`.
  - `[low]` `[reject]` 24 widget tests name the command only in the printed log — it stands right above the failure; a fix would change each test's `runAsync`.
  - `[false]` `[reject]` Tests that never wrote now fail plain too — criterion 2 asks for it.
  - `[false]` `[reject]` `events_test.dart` expects a `StateError` instead of any error — stricter, and needed: the helper's refusal would satisfy the old one.

## Design Notes

**Measured 2026-12-07, before the change.** Each file ran once by itself, without the pinned variables, with a fresh throwaway `XDG_CONFIG_HOME`. `~/.config/jj/repos` had 18 folders before and after. Numbers are new folders in `jj/repos`.

| File (`packages/zanshin_core/test/worker/`) | New | Old check |
|---|---|---|
| `network_operation_test.dart` | 13 | all tests |
| `metaedit_duplicate_fix_test.dart` | 8 | none |
| `warnings_test.dart` | 7 | all tests |
| `remote_changes_test.dart` | 4 | all tests |
| `error_reports_test.dart` | 3 | all tests |
| `change_id_look_test.dart` | 2 | none |
| `file_ops_test.dart` | 2 | one group |
| `secure_config_test.dart` | 2 | all tests |
| `select_tree_test.dart` | 2 | none |
| `bookmark_ops_test.dart`, `bookmarks_test.dart`, `tags_test.dart`, `workspace_test.dart` | 1 each | one test each |
| `config_test.dart`, `creation_test.dart`, `graph_tracked_test.dart` | 1 each | all tests |
| `snapshot_test.dart` | 1 | one group |
| `movement_test.dart`, `mutate_test.dart` | 1 each | none |
| the other 29 files | 0 | none |

The old core check accepts any `XDG_CONFIG_HOME`, so the throwaway folder passes it: a file with a check writes only when the variable is set to a folder that is not the pin.

| File (`app/test/features/`) | New | Old check |
|---|---|---|
| `settings/settings_real_worker_test.dart` | 2 | none |
| `projects/worker_project_repos_test.dart` | 2 | 5 tests skip |
| `settings/repo_settings_reads_test.dart` | 1 | none |
| the other 19 of the 22 files that start a worker (16 directly, 6 through `setUpTestWorker`), in all of `app/test/` | 0 | some skip |

`change_id_look_test.dart` is new against the ticket's list.

**One helper per package, not one shared library.** A helper in `zanshin_core/lib` would put `package:test` into product code. Two files of about ten lines cost less.

**The guard is a regular expression over the source**, with whole-line comments removed. The dot shorthand needs its own pattern, because `worker = await .start()` is valid Dart:

```dart
RegExp(r'\bZanshinWorker\s*\.\s*start\b|(?:\bawait|\breturn|[=(,:>]|\?\?)\s*\.\s*start\s*\(')
```

For `loadBootValues` it is enough that a file has at least as many `startWorker:` as `loadBootValues(`.

## Verification

**Commands:**
- `cargo make test-app --file-reporter=json:<scratch>/app-after.json` -- expected: every test name of `/private/tmp/claude-502/s/988917562359/scratchpad/app-before.json` is there, all pass, none skipped
- `cargo make test-core --file-reporter=json:<scratch>/core-after.json` -- expected: the same against `core-before.json` in that folder
- `cargo make test-core test/worker/tags_test.dart` -- expected: only this file runs, and it passes
- a plain `flutter test` in `app` and a plain `dart test` in `packages/zanshin_core`, both with a throwaway `XDG_CONFIG_HOME` (for `flutter`, with a copy of `~/.config/flutter/{settings,tool_state}` in it) and `ZANSHIN_LOG_DIR` -- expected: no `jj/repos` folder; only tests that start a worker fail
- `cargo make --allow-private test-dart-analyze`, `cargo make --allow-private test-core-analyze` -- expected: no finding
- `dart format --output=none --set-exit-if-changed .` in `app` and in `packages/zanshin_core` -- expected: no change
- `cargo test -p xtask gate_plan` -- expected: pass (its tests read `Makefile.toml`)

**Results (2026-12-07, after the review fixes):**
- `cargo make test-app`: 3672 passed, none skipped. Every baseline name is there (three in another file, see Implementation Notes), plus 7 new tests.
- `cargo make test-core` without a path: 1267 passed, none skipped. Every baseline name is there, plus 7 new tests. cargo-make runs `"dart" "test"`, with no empty argument.
- `cargo make test-core test/worker/tags_test.dart`: only this file ran, 5 passed.
- Plain `flutter test` with a throwaway `XDG_CONFIG_HOME`: no `jj` folder, none skipped. 3393 passed, 97 failed, 182 not run because their `setUpAll` failed. Each failed test and each failed `(setUpAll)` names `cargo make test-app <path>`, 24 of them only in the printed log.
- Plain `dart test` with a throwaway `XDG_CONFIG_HOME`: no `jj` folder, none skipped. 818 passed, 441 failed, 8 not run because their `setUpAll` failed. Each failed test and each failed `(setUpAll)` names `cargo make test-core <path>`. With a throwaway `TMPDIR` it left no folder there.
- The five files behind `setUpTestWorker` as a whole file, run once without its worker: no test passed, so each of them needs it.
- `~/.config/jj/repos`: 18 folders before and after.
- `test-dart-analyze`, `test-core-analyze`: 0 findings each.
- `dart format --output=none --set-exit-if-changed .`: no change in `app` (411 files) and `packages/zanshin_core` (180 files).
- `cargo test -p xtask gate_plan`: 33 passed.
- The full gate did not run, as the gate rule asks.

**Witnesses:**
- `startTestWorker fails and names the pinned command when XDG_CONFIG_HOME is not set` and `… is another folder` (both packages), against a helper without the check: `Expected: throws <Instance of 'TestFailure'> with message: contains 'cargo make test-app <path>'` (core: `test-core`), `Which: emitted <Instance of 'ZanshinWorker'>`.
- `every test file starts a real worker through startTestWorker` (both packages), before the migration: `Expected: empty`, naming 17 files in `app` and 48 in `packages/zanshin_core`.
- `pre-handshake failure completes start() with an error, not a hang (AC 15a)`, run plain: passed with `isA<Object>()`; with `isA<StateError>()` it fails: `Which: threw TestFailure:<XDG_CONFIG_HOME is not pinned to target/test-xdg-config …>`.
- The 13 tests that need no worker: absent from the plain run before they were separated from the worker start, passed in the one after.
- `a broken layout-input rule …` and `a CRLF description's subject …`: not run plain while they were in `repo_graph_source_test.dart`; they pass plain in `graph_source_test.dart`.
- `startTestWorker fails and names the pinned command when XDG_CONFIG_HOME is a relative path` (both packages), against the helper without the `/` check: `Which: emitted <Instance of 'ZanshinWorker'>`.
- `the bypass matcher flags a call, a tear-off …` (both packages), with the old pattern: `Expected: true, Actual: <false>` for `worker = await (fresh ? .start() : other);`. The loop stops at its first failure, so a scratch test ran each new source alone against the old patterns. `[.start()]`, `{.start()}` and `loadBootValues(progress, startWorker: fake)` failed the same way.
- The set-up order has no automated test. `movement_test.dart` run plain with the old order left 2 `zanshin_movement_test_*` folders in a throwaway `TMPDIR`. All of `test/worker` run plain with the new order left none.
- `cargo make test-core test/worker/tags_test.dart` before the `Makefile.toml` change: `ERROR - Task test-core is private`. No automated test covers this.

## Auto Run Result

Status: built

**Summary:** A Dart test starts a real worker only through `startTestWorker`, one helper per package. Without the gate's `XDG_CONFIG_HOME` it fails before the worker starts and names the pinned command. A guard test per package names every file that goes around the helper. `cargo make test-core <path>` runs single files of `packages/zanshin_core` with the pin. 19 core files and 3 app files wrote config folders without the pin before the change (Design Notes); now none does.

**Files changed:**
- `app/test/helpers/test_worker.dart`, `packages/zanshin_core/test/support/test_worker.dart` — the helpers (new); `app/test/helpers/pinned_jj_config.dart` is gone.
- `app/test/test_worker_guard_test.dart`, `packages/zanshin_core/test/test_worker_guard_test.dart` — the guards (new).
- 17 files in `app/test`, 48 in `packages/zanshin_core/test/worker` — use the helper; the old checks and skips are gone.
- `app/test/features/graph/graph_source_test.dart` (new), `app/test/features/sync/sync_model_test.dart` — three moved tests that need no worker.
- `Makefile.toml` — `test-core` is public and takes paths.
- `README.md`, `_bmad-output/project-context.md` — the two commands and the rule.

**Review:** 41 findings. Patched: 3 medium entries (worker first in every `setUp`; two worker-free tests behind a `setUpAll`; `adoptShellEnvironment:` in the guard) and 5 low ones (relative path, shorthand pattern, `description`, a comment, README wording). Deferred: 1 low (header comments). The rejected ones and their reasons are in the Review Triage Log.

**Follow-up review:** false. Two or more medium entries were patched, but no unverified risk is left to name: both suites ran again pinned and plain after the fixes.

**Verification:** see Verification, Results and Witnesses. The full gate did not run; the story loop runs it at its end.

**Residual risks:**
- A plain `flutter test` in `app` and a plain `dart test` in `packages/zanshin_core` are now red by design. The story loop's gate rule (`.claude/skills/story-loop/SKILL.md`) still names `flutter test`; the orchestrator must change it to `cargo make test-app <path>` / `cargo make test-core <path>` before the next story run.
- The guard reads source text. It does not see a direct call of an FFI adapter or a tear-off of `loadBootValues`.
- The plain runs of this story left more than 900 `zanshin_*` folders in the system temp folder. They were not deleted, because other `zanshin_*` folders lie there too.
