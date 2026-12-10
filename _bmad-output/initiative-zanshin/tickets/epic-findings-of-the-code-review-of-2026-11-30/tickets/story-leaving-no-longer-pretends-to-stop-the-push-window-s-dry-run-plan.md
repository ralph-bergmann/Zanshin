---
title: "Leaving no longer pretends to stop the Push window's dry runs [refactor]"
type: refactor
ticket: 73
created: '2026-12-10'
status: built
baseline_revision: '79f4aa020c80a364615b0bb80a0fdc48cc43f4a6'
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
deferred:
  - summary: >-
      The Push window model's docs and one test still say dispose and the user's Stop cancel the dry runs in flight,
      though a cancelled dry run answers its plan anyway.
    evidence: |-
      `PushSheetModel.cancelRunning` ("Cancels the push ... and the dry runs in flight"), the `_running` field doc,
      the `SyncModel` class doc's Dispose line, and `push_sheet_model_test.dart` "cancels the dry runs still out and
      plans nothing more". On dispose the `_disposed` guard drops the plan; the cancel itself changes nothing
      (`network_cancel::a_dry_run_cancelled_before_it_starts_answers_its_plan`). Pre-existing; outside this story's
      leave path, and C5 forbids changing that test here.
    location: >-
      app/lib/src/features/sync/push_sheet_model.dart (cancelRunning, _running)
    severity: low
    resolved: >-
      2026-12-10 — fixed (plan-14-73-closing-run, commit fc1ed280): dispose and Stop no longer send a cancel to the
      dry runs; the docs and the renamed test say the plans are dropped.
---

<intent-contract>

## Intent

**Traces:** R3

**Problem:** Leaving a project calls `PushSheetModel.cancelDryRuns()` from `SyncModel._cancelChecks`, and the class docs of both models say leaving stops the Push window's dry runs. It does not: the bridge reads a push's cancel only after the dry run returned, so a cancelled dry run still answers its plan (pinned by the Rust test `network_cancel::a_dry_run_cancelled_before_it_starts_answers_its_plan`).

**Approach:** Remove `cancelDryRuns` and its call, remove `_pushRun` (only `cancelDryRuns` read it), and make the docs of both models say that leaving does nothing to a dry run and its plan arrives as usual. Rename the sync model test "stops the open sheet's dry runs; its push runs on" so its name says the dry runs run on, and make it check that no cancel goes out. What the user sees does not change.

## Boundaries & Constraints

**Always:**
- Leaving still cancels the read-only check in flight (`_check`), as today; a fetch or push still runs on; dispose still cancels everything (`cancelRunning`).
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**
- Change what leaving does to the read-only checks, a fetch or a push, or the leave sheet of Story 14.71. Make a dry run cancellable. Change other tests than the one named above (epic C5).
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

</intent-contract>

## Tasks & Acceptance

**Execution:**
- [x] `app/test/features/sync/sync_model_test.dart` -- rename "stops the open sheet's dry runs; its push runs on" to say the dry runs run on; assert no `cancel ` entry in the fake's log after leaving with the dry runs held; keep the rest (plan answers, Push enabled, the window's push runs on) -- the story's one test change (C5); run it red before the code change
- [x] `app/lib/src/features/sync/sync_model.dart` -- drop `_push?.cancelDryRuns()` from `_cancelChecks`; reword its doc and the class doc's **Leaving** bullet -- the cancel stopped nothing
- [x] `app/lib/src/features/sync/push_sheet_model.dart` -- remove `cancelDryRuns` and the now unused `_pushRun`; reword the class doc's **Leaving** bullet -- same

**Acceptance Criteria:**
- R3: WHEN the project is about to be left with the Push window's dry runs waiting for the remote, the app shall send no cancel to any of them, and the read-only check in flight stops as today.
- R3: WHEN the leave was refused and the dry runs answer, the Push window shall have Push enabled with no check error and no plan error.
- R3: WHEN the project is about to be left while a push from the Push window runs, the app shall send no cancel to it, and it ends with its result.
- R3: The class docs of `SyncModel` and `PushSheetModel` shall say that leaving does nothing to a dry run and its plan arrives as usual, and no doc shall name a call that cancels the dry runs on leaving.

## Implementation Notes

Oneshot: about 30 changed lines in three files of one feature folder, no design choice left open.

- Files touched: `app/lib/src/features/sync/sync_model.dart` (call and docs), `app/lib/src/features/sync/push_sheet_model.dart` (`cancelDryRuns`, `_pushRun`, class doc), `app/test/features/sync/sync_model_test.dart` (the renamed test).
- The renamed test also asserts, before leaving, that a dry run is in the fake's log, so "no cancel" cannot pass with no dry run in flight.
- No other doc names the cancel: `docs/`, the design system and `project-context.md` hold no claim about leaving and dry runs. The comment in `app/test/conformance/remote_sync_conformance_test.dart` on the bridge's rule stays true.
- The deferred item of Story 14.71 (a refused leave leaves the dry run cancelled and Push disabled) is moot: no cancel goes out any more.

## Plan Change Log

## Review Triage Log

### 2026-12-10 — Review pass
- verdicts: 11 findings — high 0, medium 0, low 9, false 2, maybe-false 0
- findings:
  - `[low]` `[defer]` Blind: `cancelRunning`'s doc and `_running`'s doc in `push_sheet_model.dart` still say the dry runs in flight get cancelled — pre-existing; they describe dispose and the user's Stop, which still send the cancel; outside this story's leave path. Deferred.
  - `[low]` `[defer]` Blind: the `SyncModel` **Dispose** line and `push_sheet_model_test.dart` "cancels the dry runs still out and plans nothing more" pin a cancel that changes nothing on dispose (the `_disposed` guard drops the plan) — same root as the row above, pre-existing; C5 forbids changing that test here. Deferred with it.
  - `[low]` `[reject]` Blind: the test's push half does not assert how the push ended — that half is unchanged from before this story and C5 allows test changes only where the removed cancel is named; the leave tests of Story 14.71 check a push that runs on and ends with its result.
  - `[low]` `[patch]` Blind: the no-cancel check ran only right after the leave — moved after the gate opens and the plans answered, so it covers the whole window; seen red against the old code at `sync_model_test.dart:1730`.
  - `[low]` `[patch]` Blind: the rule was written three times, the `_cancelChecks` doc described dry runs it no longer touches — `_cancelChecks` doc now says only what it stops; the two class docs keep the rule.
  - `[low]` `[patch]` Blind: the test comment read as if the test refused a leave — reworded: after leaving the plans answer, so Push is enabled in a sheet a refused leave keeps.
  - `[low]` `[patch]` Alignment: "as a dry run cannot be stopped" in the `_cancelChecks` doc claimed more than the intent (the cancel arrives too late) — removed with the patch above (same root).
  - `[low]` `[reject]` Alignment: the added precondition (a dry run is in the log before leaving) goes beyond C5 — it is in the named test and keeps "no cancel goes out" from passing with no dry run in flight; it replaces the removed `everyElement(endsWith('--dry-run'))`.
  - `[false]` `[reject]` Alignment: R1's "the read-only checks stop as today" is not exercised by the changed test — the code is unchanged and existing tests assert `cancel changes origin` on leaving (`sync_model_test.dart` around lines 1619 and 1679).
  - `[false]` `[reject]` Alignment: R2/R3 checked at the model, not the Push window — the story's notes set "no witnesses beyond the changed test" (epic C5) and nothing the user sees changes.
  - `[false]` `[reject]` Alignment: planning files still name `cancelDryRuns` — R4 is about the docs of the sync model and the Push window; tickets and plans are historical records.

## Verification

**Commands:**
- `cargo make test-app test/features/sync/sync_model_test.dart` -- expected: all pass (the renamed test red before the code change)
- `cargo make test-app test/features/sync/push_sheet_model_test.dart test/features/sync/push_sheet_test.dart` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` -- expected: no findings
- `dart format --set-exit-if-changed app/lib/src/features/sync app/test/features/sync` -- expected: no change

### Verification notes

Witnesses: the story changes no behaviour the user sees (epic C5). The one changed test was still run red first:
- `sync_model_test.dart`, "leaving (the project is about to close or switch) the open sheet's dry runs and its push run on" — before the code change it failed at `sync_model_test.dart:1725`, `expect(rig.sync.log.where((entry) => entry.startsWith('cancel ')), isEmpty, reason: 'the plans run on')` (the log held the `cancel … --dry-run` entries). After the review moved that check behind the gate, it failed again against the old code (lib files stashed for one run) at `sync_model_test.dart:1730`, same assertion.

Checks run (2026-12-10):
- `cargo make test-app test/features/sync/sync_model_test.dart --plain-name "the open sheet's dry runs and its push run on"` before the change — red as above.
- `cargo make test-app test/features/sync/sync_model_test.dart test/features/sync/push_sheet_model_test.dart test/features/sync/push_sheet_test.dart` — +253, all passed.
- `cargo make test-app test/features/sync test/app/app_window_coordinator_test.dart test/app/menu/app_menu_model_test.dart test/features/graph/graph_toasts_test.dart test/features/projects/projects_window_test.dart test/features/settings/settings_remotes_group_test.dart` (every test file that builds `SyncModel` or `PushSheetModel`) — +724, all passed.
- `cargo make --allow-private test-dart-analyze` — 0 findings.
- `dart format --set-exit-if-changed app/lib/src/features/sync app/test/features/sync` — 0 changed.
- After the review patches: the same `test-app` run (+724, all passed), `test-dart-analyze` (0 findings) and `dart format` (0 changed).

## Auto Run Result

Status: built

**Summary.** Leaving a project no longer sends a cancel to the Push window's dry runs: `PushSheetModel.cancelDryRuns` and its call in `SyncModel._cancelChecks` are gone, with the field `_pushRun` that only it read. The class docs of both models say leaving does nothing to a dry run and its plan arrives as usual. The read-only checks still stop on leaving; a fetch or push still runs on. Nothing the user sees changes.

**Files changed.**
- `app/lib/src/features/sync/sync_model.dart` — the call removed; class doc and `_cancelChecks` doc reworded.
- `app/lib/src/features/sync/push_sheet_model.dart` — `cancelDryRuns` and `_pushRun` removed; class doc reworded.
- `app/test/features/sync/sync_model_test.dart` — the test renamed to "the open sheet's dry runs and its push run on"; it checks that a dry run is in flight, then that no cancel goes out up to the plans' answer.

**Review findings.** 11 findings (low 9, false 2). Patched 4 low (no-cancel check over the whole window, `_cancelChecks` doc trimmed, its overclaim removed, test comment). Deferred 2 low of one root (dispose and Stop docs and one test still claim a dry-run cancel; pre-existing). Rejected: the push half's outcome assertion (unchanged part, C5), the added precondition (keeps the check from passing vacuously), and 3 false (R1 covered by unchanged tests, model-level check prescribed by the story, planning files out of R4's scope).

**Follow-up review recommended:** false (no high or medium patched).

**Verification.** See Verification notes: the changed test red before the change (twice), the sync, app-window, menu, graph-toast, projects and settings-remotes tests green (+724), analyze 0 findings, format clean. No full gate (gate rule of this run).

**Residual risks.** None beyond the deferred docs item.
