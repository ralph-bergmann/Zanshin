---
title: 'Story 14.61 closing run: a failing view-controls test ends with its failure'
type: bugfix
ticket: ''
created: '2026-12-08'
status: built
baseline_revision: '027eb11ffa1737e1eb87967ff1baa306db08bb38'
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

**Problem:** Item 1 of Story 14.61's deferrals: after a failing test, `app/test/features/graph/graph_view_controls_test.dart` hangs in the next widget test instead of ending with the failure. `_testWidgets` disposes the rigs and settles their settings writes only after a body that succeeded, so the failed test's rig stays in the file-wide `_rigs` list and the next test waits for its store.

**Approach:** Each rig registers its own cleanup with `addTearDown`, which also runs after a failure. The cleanup still runs before the store's folder is deleted. `_rigs` and the `_testWidgets` wrapper go away. Test code only; the app does not change.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Work off only item 1. Story 14.61's finished plan is not resumed or reviewed.

</intent-contract>

## Implementation Notes

Oneshot: one test file, fewer than 100 changed lines, most of them `_testWidgets` renamed to `testWidgets`.

- Verified against the current code: the item is real. With a temporary `fail()` at the end of "Layout: one request, mode compact, re-centred on @, stored", the next test, "Group stacks: …", never ended; the run was stopped after 150 s.
- Cause confirmed by reading `settleSettingsWrites`: it pumps the running test's fake zone until the store's queue is done. The failed test's write waits in that test's own fake zone, which nothing advances any more.
- The cleanup sits in the `_Rig` constructor, not in a wrapper around the body: a teardown registered before the body would run after the folder's deletion. A `try`/`finally` around the body was the smaller diff, but a cleanup that throws there would still leave its rig to the next test.
- A model's minute timer may now live until the teardown: the binding checks for pending timers in `postTest`, after the test's teardowns.

## Plan Change Log

## Review Triage Log

### 2026-12-08 — Review pass
- verdicts: 20 findings — high 0, medium 0, low 13, false 7, maybe-false 0
- findings:
  - `[low]` `[patch]` (blind) One teardown does three steps, so a throw in the unmount or in `dispose` skips the settle. — True. Now three teardowns; each runs whatever the others do.
  - `[low]` `[reject]` (blind) `settleSettingsWrites` still waits without a limit. — True and older. The intent excludes it ("exactly these items, nothing else"), and after this change no file passes it a store of another test. Listed under residual risks.
  - `[low]` `[reject]` (blind) No regression test stays in the suite. — True. It would need a failing fixture file run by a child `flutter test`, too much for the cleanup of one test file. The shared list that carried a rig into the next test is gone.
  - `[false]` `[reject]` (blind) Only a failure at the end of a body was tried; one in mid-body could behave differently. — It does not: a run with three mid-body failures (a tap not yet pumped, the popover leaving, an action held by its gate) ended and reported exactly these three.
  - `[low]` `[reject]` (blind) `graph_search_field_test.dart` has the same wrapper. — True and older; no settle there, so no such hang. The intent excludes it. Listed under residual risks.
  - `[low]` `[reject]` (blind) Three real-worker test files settle and clean up only after success. — True and older; their stores belong to one test, so no later test waits for them. The intent excludes it. Listed under residual risks.
  - `[low]` `[reject]` (blind) Two tests in this file dispose their semantics handle in the body, so a failure before it leaks the handle. — True and older; it causes no hang. The intent excludes it. Listed under residual risks.
  - `[low]` `[patch]` (blind) The new comment no longer says why the tree is unmounted and the rig disposed. — The comment names both reasons now.
  - `[low]` `[patch]` (blind) The comment's `WHY:` prefix and its last sentence are unclear. — Reworded; the prefix is gone.
  - `[low]` `[reject]` (blind) The teardowns are registered after `GraphPreferences.init`; if that throws, there are none. — True, but then every widget test of the file fails with that error, and nothing carries over into the next test.
  - `[false]` `[reject]` (blind) The constructor's side effect is not documented, and a caller could dispose twice. — The comment at the teardowns says what they do; no test calls `dispose()`.
  - `[false]` `[reject]` (blind) The plan's review fields run ahead of its triage log. — The workflow writes them in this order.
  - `[low]` `[reject]` (edge-case) `app/pubspec.yaml` allows Flutter versions from before 2026-10-02 (commit 61407e99b5d), whose pending-timer check runs before the teardowns; there, passing tests of this file would fail. — True, read in the Flutter history. Zanshin is built on a current `main` (2026-12-01 here), and an old version would fail loudly. Raising the constraint is outside the intent. Listed under residual risks.
  - `[low]` `[patch]` (edge-case) A throw in the unmount or in `dispose` skips the settle. — Same as the first finding, same fix.
  - `[low]` `[reject]` (intent-alignment) The witness does not last. — As for the blind finding.
  - `[false]` `[reject]` (intent-alignment) One failure shape was witnessed. — As for the blind finding; three more were run.
  - `[false]` `[reject]` (intent-alignment) The cleanup after a passing test moved as well, from the body to the teardown. — No bad outcome: the 45 tests pass, and the binding checks for pending timers after the teardowns.
  - `[low]` `[reject]` (intent-alignment) `graph_search_field_test.dart` keeps the wrapper. — As for the blind finding.
  - `[false]` `[reject]` (intent-alignment) The plan has no `## Auto Run Result`. — Written at Finalize, as the workflow orders.
  - `[false]` `[reject]` (intent-alignment) The "Witnesses" entry uses both branches of the witness rule. — Both are true: the app does not change, the test file's cleanup does. No defect in the code.

## Verification

**Commands:**
- `cargo make test-app test/features/graph/graph_view_controls_test.dart` with a temporary `fail()` -- expected: the run ends, that test is the only failure
- the same without it -- expected: passes
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `dart format --set-exit-if-changed app/test/features/graph/graph_view_controls_test.dart` -- expected: no change

**Checks run:**
- `cargo make test-app test/features/graph/graph_view_controls_test.dart` with the temporary `fail()`, without the change -- hung in the next test, stopped after 150 s
- the same with the change -- ended after 2 s: 44 passed, 1 failed (the test with the `fail()`)
- the same with the change and without the `fail()` -- 45 passed
- after the review patches, with three temporary `fail()` in mid-body ("holds calm while open, …", "Layout: …", "disabled while an action runs") -- ended after 2 s: 42 passed, these 3 failed
- after the review patches, without any `fail()` -- 45 passed
- `cargo make --allow-private test-dart-analyze` -- 0 findings, before and after the review patches
- `dart format --set-exit-if-changed app/test/features/graph/graph_view_controls_test.dart` -- 0 changed, before and after the review patches
- No Rust file changed, so no cargo check applies. The full gate was not run (gate rule).

**Witnesses:** no app behaviour changes. The change is in the test file's cleanup after a failed test, so its witness is a failing test, which cannot stay in the suite: a temporary `fail()` at the end of "Layout: one request, mode compact, re-centred on @, stored". Without the change the run stood still at `+25 -1: the View options popover Group stacks: one request with stacks off, no re-centre, stored`; with it the run ended with `+44 -1: Some tests failed.`

## Auto Run Result

Status: built

**Items:**
1. Fixed (2aef20702b33ca030567097c354a575cec405a95). The item was real, and the suspected cause was right.

**Summary:** A failing test in `graph_view_controls_test.dart` no longer makes the next test hang. Each rig registers teardowns that unmount the tree, dispose the rig and settle its settings writes. They also run after a failure. The file-wide `_rigs` list and the `_testWidgets` wrapper are gone.

**Files changed:**
- `app/test/features/graph/graph_view_controls_test.dart` -- the cleanup moves into teardowns of `_Rig`; the tests call `testWidgets`

**Review findings:** 20 findings from four lenses; the verification-gap lens reported none. Patched by verdict: high 0, medium 0, low 2 entries (4 findings): the cleanup is three teardowns instead of one, and its comment gives the reasons. Nothing deferred. 9 low and 7 false findings rejected, with the reasons in the triage log.

**Follow-up review recommended:** false. Only low findings were patched.

**Verification:** see "Checks run" above. The full gate is left to the story loop.

**Residual risks:** no committed test covers the cleanup after a failure. Older points, outside this item:
- `app/test/features/graph/graph_search_field_test.dart:1689`: the same wrapper; a failed test's rigs are disposed in the next test. It settles no store, so this hang cannot occur there.
- `graph_error_real_worker_test.dart`, `graph_real_repo_test.dart` and `revset_configs/revset_configs_real_worker_test.dart` in `app/test/features/graph/` clean up only after success.
- Two tests in `graph_view_controls_test.dart` leak their semantics handle when they fail before its `dispose()`.
- `settleSettingsWrites` waits without a limit.
- `app/pubspec.yaml` allows Flutter versions from before 2026-10-02, on which this file's passing tests would fail the pending-timer check.
