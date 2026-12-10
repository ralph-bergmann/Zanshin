---
title: 'Story 14.73 closing run: the Push window no longer cancels its dry runs'
type: bugfix
ticket: ''
created: '2026-12-10'
status: built
baseline_revision: 'e59ae46bda861b0727362c9b45a5cbbedef534ff'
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
      A stale Push window check can land after the command changed back to the checked one, leaving Push disabled with "checking" until the next edit.
    evidence: |-
      Pre-existing. `_recheck` returns early when `dry == _checked` without bumping `_checkSerial`. With A checked, a change to B starts check n; a change back to A returns early; check B then answers with serial n, sets `_checked = B`, and `canPush` (`_checked == _dryRun`) stays false while no check is out.
    location: >-
      app/lib/src/features/sync/push_sheet_model.dart _recheck
    severity: medium
---

<intent-contract>

## Intent

**Problem:** Item 1 (deferred by Story 14.73): the Push window model's docs (`PushSheetModel.cancelRunning`, the `_running` field, the `SyncModel` class doc's Dispose line) and the test "cancels the dry runs still out and plans nothing more" say dispose and the user's Stop cancel the dry runs in flight. A cancelled dry run answers its plan anyway (the bridge's dry run has no cancel checkpoint; `network_cancel::a_dry_run_cancelled_before_it_starts_answers_its_plan`), so that cancel changes nothing; on dispose only the `_disposed` guard drops the plans.

**Approach:** Do as Story 14.73 did for leaving: stop sending the cancel. The dry runs no longer go into `_running` (only the push does), so `cancelRunning` cancels only the push; dispose keeps dropping the plans through `_disposed`. Reword the three docs and turn the test into "drops the dry runs still out and plans nothing more", which checks that nothing goes out after dispose — no cancel, no further plan.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Also never: change Story 14.73's code beyond what item 1 needs; change the fake's dry-run behaviour (it already follows the bridge: no cancel checkpoint, answers its plan).

</intent-contract>

## Implementation Notes

Oneshot: one item, about 15 changed lines in `app/lib/src/features/sync/push_sheet_model.dart`, one doc line in `app/lib/src/features/sync/sync_model.dart` and one test in `app/test/features/sync/push_sheet_model_test.dart`.

Investigation (done at planning):

- The dry runs reach `_running` through `_push` at three sites: `_planModes` (the four modes), `_planChange` (the change row) and `_recheck` (the command's check). They call `_sync.push(...)` directly instead; `_push` stays for the push itself.
- `cancelRunning` is reached from dispose, the user's Stop (`cancel()` while pushing) and `SyncModel._cancelRunning`. A dry run ends the same with or without the cancel: the fake (`app/test/helpers/fake_remote_sync.dart` `push`, "a dry run has no cancel checkpoint and answers its plan") follows the bridge, and after dispose the plans are dropped by the `_disposed` checks in `_replan` / `_recheck` / `_endsRead`.
- Tests that read push cancels (`'cancel jj git push…'` in `push_sheet_model_test.dart`, `push_sheet_test.dart`, `push_window_test.dart`, `leave_sheet_model_test.dart`, `sync_model_test.dart`, `sync_island_test.dart`) name pushes, not dry runs (dry runs end in `--dry-run`), so they stay valid.

Implementation:

- `app/lib/src/features/sync/push_sheet_model.dart` -- the three dry-run sites call `_sync.push` directly; `_running` and `cancelRunning` docs say only the push is cancelled and the dry runs answer their plans, dropped after dispose. `dart format` re-wrapped the `_planChange` call.
- `app/lib/src/features/sync/sync_model.dart` -- the class doc's Dispose line names what dispose cancels and that the disposed sheet drops its dry runs' plans.
- `app/test/features/sync/push_sheet_model_test.dart` -- "cancels the dry runs still out and plans nothing more" became "drops the dry runs still out and plans nothing more": nothing goes out after dispose.
- The user's Stop acts only while the push runs (`cancel()` in `PushSheetPhase.pushing`). A stale check can still be out then (review finding: a check started for B, then the command changed back to the checked A), so Stop sent it a cancel too before this change. Stop and dispose share `cancelRunning`, so the dispose tests cover both.
- Review patch: two more dispose tests, one per remaining dry-run site ("drops the change row's dry run still out", "drops the command's check still out"); the first test now also reads `phase` after dispose and its comment names the sheet, not the bridge, as why no cancel goes out.

## Verification

**Commands:**
- `cargo make test-app test/features/sync/push_sheet_model_test.dart` -- expected: the changed test red before the code change, all green after
- `cargo make test-app test/features/sync/` -- expected: pass
- `cargo make --allow-private test-dart-analyze` -- expected: 0 findings
- `dart format --set-exit-if-changed` on the touched Dart files -- expected: 0 changed

**Verification notes (checks run):**
- `cargo make test-app test/features/sync/push_sheet_model_test.dart --plain-name "drops the dry runs still out"` before the code change -- 1 failed (the witness below).
- `cargo make test-app test/features/sync/` -- 400 passed.
- `cargo make --allow-private test-dart-analyze` -- 0 findings.
- `dart format --set-exit-if-changed` on the three touched files -- first run re-wrapped `_planChange` in `push_sheet_model.dart`; second run 0 changed.
- After the review patch: `cargo make test-app test/features/sync/push_sheet_model_test.dart --plain-name "drops the"` -- 3 passed; with `_planChange` and `_recheck` put back to `_push(...)` -- 2 failed (witnesses below), then restored. `cargo make test-app test/features/sync/` -- 402 passed. `cargo make --allow-private test-dart-analyze` -- 0 findings. `dart format --set-exit-if-changed` on the three files -- 0 changed.

**Witnesses:**
- `push_sheet_model_test.dart` "dispose (the project closed or switched) drops the dry runs still out and plans nothing more" -- without the change: `Expected: empty  Actual: ['cancel jj git push --dry-run', 'cancel jj git push --tracked --dry-run', 'cancel jj git push --all --dry-run', 'cancel jj git push --deleted --dry-run']` at `expect(sync.log.skip(out.length), isEmpty)`.
- "dispose (the project closed or switched) drops the change row's dry run still out" -- with `_planChange` on `_push`: `Expected: empty  Actual: ['cancel jj git push --change @ --dry-run']` at `expect(sync.log.skip(out), isEmpty)`.
- "dispose (the project closed or switched) drops the command's check still out" -- with `_recheck` on `_push`: `Expected: empty  Actual: ['cancel jj git push --tracked --dry-run']` at `expect(sync.log.skip(out), isEmpty)`.

## Review Triage Log

### 2026-12-10 — Review pass
- verdicts: 9 findings — high 0, medium 1, low 6, false 2, maybe-false 0
- findings:
  - `[low]` `[patch]` (verification-gap G1) only the four mode dry runs are witnessed; `_planChange` and `_recheck` could go back to `_push` with every test green — added "drops the change row's dry run still out" and "drops the command's check still out"; each failed with its site reverted.
  - `[low]` `[patch]` (verification-gap other 1) the test comment names the bridge as why no cancel goes out — same root as blind-hunter 3, patched there.
  - `[low]` `[reject]` (verification-gap other 2) `_running` is a set that holds one push — a single field is a refactor beyond item 1 (change Story 14.73's code only as far as the item needs); the set is correct as it is.
  - `[low]` `[patch]` (blind-hunter 1) two of three sites untested — same root as G1, patched there.
  - `[low]` `[patch]` (blind-hunter 2) "drops" is not asserted — the first test now reads `expect(model.phase, PushSheetPhase.loading)` after dispose (a guard on the existing `_disposed` check, not a witness).
  - `[low]` `[patch]` (blind-hunter 3) the comment states the cause the wrong way round — reworded: the sheet sends no cancel; the bridge's missing checkpoint is why none is needed.
  - `[false]` `[reject]` (blind-hunter 4) `_running` / `_push` oversized — same claim as verification-gap other 2; rejected there.
  - `[false]` `[reject]` (blind-hunter 5) the 14.73 ticket's deferral is not closed, and `type` should be `refactor` — closing the deferrals is the story loop's step, not this run's; the run changes what goes to the bridge (no more cancels), so `bugfix` is not wrong.
  - `[medium]` `[defer]` (blind-hunter 6) a stale check can land after the command changed back to the checked one: `_recheck` returns early on `dry == _checked` without bumping `_checkSerial`, so the older check sets `_checked` to the other command and Push stays disabled with "checking" until the next edit — verified at `push_sheet_model.dart` `_recheck`; pre-existing, outside item 1. The plan's note about Stop was corrected (a stale check can be out during the push).
- edge-case-hunter: no findings.
- intent-alignment: descriptive; it reports the diff implements the "remove the cancel, as e59ae46b did for leaving" reading, notes the Stop path and the dropping of plans were not witnessed (covered by the patches above) and that `## Auto Run Result` was still to be written at Finalize.

## Auto Run Result

Status: built

**Items:**
1. Fixed (fc1ed2806d37c11b20bf6a61e9e9f723e0af1803). The item holds: dispose and the user's Stop sent a cancel to every dry run in flight, which changed nothing (the bridge's dry run has no cancel checkpoint). As Story 14.73 did for leaving, the cancel is gone: the plans, the change row's dry run and the check call the sync directly, so `cancelRunning` cancels only the push; after dispose the `_disposed` checks still drop the plans. The `_running`, `cancelRunning` and `SyncModel` Dispose docs say so, and the test became "drops the dry runs still out and plans nothing more".

**Files changed:**
- `app/lib/src/features/sync/push_sheet_model.dart` -- dry runs no longer go into `_running`; `_running` and `cancelRunning` docs.
- `app/lib/src/features/sync/sync_model.dart` -- the class doc's Dispose line.
- `app/test/features/sync/push_sheet_model_test.dart` -- the renamed dispose test plus two new ones, one per dry-run site.
- `_bmad-output/initiative-zanshin/plan-14-73-closing-run.md` -- this plan.

**Review:** 9 findings. Patched 3 entries (all low: the two untested dry-run sites, the unasserted "drops", the test comment's cause). Deferred 1 (medium, pre-existing: a stale check can land after the command changed back to the checked one and leave Push disabled). Rejected 3: `_running` as a set of one is a refactor beyond item 1 (twice reported); closing the 14.73 ticket's deferral is the story loop's step, and `bugfix` fits a change in what goes to the bridge.

**Follow-up review recommended:** false. Patched: high 0, medium 0, low 3.

**Verification:** see Verification notes: three witnesses seen red, the sync app tests (402 passed), `test-dart-analyze` 0 findings, `dart format` clean. Full gate not run (gate rule).

**Residual risks:** the deferred stale-check race in `_recheck` (pre-existing, for Ralph or a later story).
