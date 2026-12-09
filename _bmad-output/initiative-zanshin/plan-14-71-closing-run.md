---
title: 'Story 14.71 closing run: a refused leave and the Push window''s cancelled dry runs'
type: bugfix
ticket: ''
created: '2026-12-09'
status: built
baseline_revision: '7a354ac18ae4659ab9c76732c83e4dabe9d40b57'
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
      Leaving cancels the Push window's dry runs (cancelDryRuns), but a dry run has no cancel checkpoint, so the cancel changes nothing while the docs say leaving stops the plans.
    evidence: |-
      Pre-existing. The bridge's dry run returns its plan before push_remotes, the only code that reads the token (crates/zanshin-jj/src/push.rs git_push). The docs of PushSheetModel (class doc, cancelDryRuns) and SyncModel (class doc, _cancelChecks) claim an effect. Keep, drop or reword is Ralph's call (CLAUDE.md: mention dead code, do not delete it).
    location: >-
      app/lib/src/features/sync/push_sheet_model.dart:647, app/lib/src/features/sync/sync_model.dart:845
    severity: low
---

<intent-contract>

## Intent

**Problem:** Item 1 (deferred by Story 14.71): the leaving signal fires before the leave guards and cancels the open Push window's dry runs (`SyncModel._cancelChecks` → `PushSheetModel.cancelDryRuns`). The item says a refused leave (Cancel, a close guard, or no workspace) may then leave the dry run cancelled, so Push stays disabled until the next replan.

**Approach:** Verify the item against the code and the bridge first. Fix it only if a cancelled dry run can end with anything but its plan; otherwise reject it with the evidence.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Also never: change Story 14.71's code beyond what a real item needs.

</intent-contract>

## Implementation Notes

Oneshot: verification of one item; the expected change is none (rejection) or a few lines in `sync_model.dart`.

Investigation (done at planning):

- The cancel can only reach a dry run through its token. The bridge's dry run has no cancel checkpoint: `crates/zanshin-jj/src/push.rs` `git_push` returns the plan in its `if args.dry_run` branch before `push_remotes`, the only code that reads the token (`checkpoint`, `git_subprocess_options`, `watch_store`). A dry run spawns no git either (`packages/zanshin_core/test/worker/push_test.dart` "a dry run plans the push without touching the network"), so the cancel's kill poller finds nothing to kill.
- Cancelled before it starts (a dry run queued behind a held handle starts with a cancelled token, `_NetworkScheduler.run`): pinned against the real verb by `crates/zanshin-jj/tests/it/network_cancel.rs` `a_dry_run_cancelled_before_it_starts_answers_its_plan` — no failure, the plan's refs, nothing recorded.
- So `cancelDryRuns` never changes what a dry run answers: `_recheck` still sets `_checked` to the passed dry run with no `_checkError`, `_replan` still applies the plans, and `canPush` comes back as without the leave. The fake follows the bridge (`app/test/helpers/fake_remote_sync.dart:258`, "a dry run has no cancel checkpoint and answers its plan"), and `sync_model_test.dart` "stops the open sheet's dry runs; its push runs on" pushes from the sheet after a leave cancelled its plans.

Outcome: item 1 is rejected; no production code change.

- All three refusals the item names (Cancel, a close guard, no workspace) look the same to the sheet: `leaving` fires before the guards and `_detect`, and a refused leave only means the model is not disposed afterwards. The `sync_model_test.dart` test fires `leaving` without a dispose, which is that state.
- The Dart worker's reply path ignores the token too (`zanshin_worker.dart` `_runOnHelper`: `reply: (bytes, _) => _reply(commandId, bytes)`), and `zanshin_git_push` only attaches it.

Review patch: `app/test/features/sync/sync_model_test.dart` "stops the open sheet's dry runs; its push runs on" now reads `canPush`, `checkError` and `planError` after the leave (a guard, not a witness: no behaviour changed).

## Verification

**Commands:**
- `cargo test -p zanshin-jj --test it network_cancel::a_dry_run_cancelled_before_it_starts_answers_its_plan` -- expected: pass
- `cargo make test-app test/features/sync/sync_model_test.dart test/features/sync/push_sheet_model_test.dart` -- expected: pass

**Verification notes (checks run):**
- `cargo test -p zanshin-jj --test it network_cancel::a_dry_run_cancelled_before_it_starts_answers_its_plan` -- 1 passed.
- `cargo make test-app test/features/sync/sync_model_test.dart test/features/sync/push_sheet_model_test.dart` -- all passed (152).
- After the review patch: `cargo make test-app test/features/sync/sync_model_test.dart test/features/sync/push_sheet_model_test.dart test/features/sync/leave_sheet_model_test.dart test/features/sync/leave_sheet_host_test.dart` -- 192 passed; `cargo make --allow-private test-dart-analyze` -- 0 findings; `dart format --set-exit-if-changed` on the touched test -- 0 changed.

**Witnesses:** none — this run changes no behaviour (item 1 rejected; the only code change is a guard assertion in a test).

## Review Triage Log

### 2026-12-09 — Review pass
- verdicts: 9 findings — high 0, medium 0, low 4, false 5, maybe-false 0
- findings:
  - `[low]` `[reject]` (blind-hunter 1) the real-bridge evidence stops at the verb; no real-worker test cancels a dry run — the layers above the verb never read the token for the answer (`zanshin_git_push` only attaches it; the worker's `_runOnHelper` reply drops it), and a worker test cannot make the cancel land before the call ends deterministically; no user meets a defect here.
  - `[false]` `[reject]` (blind-hunter 2) only "cancelled before it starts" is pinned, not a dry run cancelled in flight — in that Rust test the token is cancelled for the whole call, so a checkpoint anywhere in the verb would refuse there; the in-flight case is covered by it.
  - `[low]` `[patch]` (blind-hunter 3) the refused leave is never exercised and `canPush` never read — added `expect((sheet.canPush, sheet.checkError, sheet.planError), (true, null, null))` after the leave in `sync_model_test.dart`; the plan notes why all three refusals look the same to the sheet.
  - `[low]` `[defer]` (blind-hunter 4) `cancelDryRuns` changes nothing a dry run answers, but its docs and `_cancelChecks`'s say leaving stops the plans — pre-existing; mentioned, not deleted (CLAUDE.md, dead code).
  - `[low]` `[patch]` (blind-hunter 5) the checks run miss the refused-leave tests — ran `leave_sheet_model_test.dart` and `leave_sheet_host_test.dart` too (192 passed).
  - `[false]` `[reject]` (blind-hunter 6) no review log, no Auto Run Result, no write-back to Story 14.71's deferrals — both sections are written at review and Finalize; closing the deferrals is the story loop's step 7 (`.claude/skills/story-loop/SKILL.md`).
  - `[false]` `[reject]` (intent-alignment D) SyncModel's own check after a refused leave is not addressed — item 1 is about the Push window's dry runs and `canPush` only; the run works off exactly the listed items.
  - `[false]` `[reject]` (intent-alignment E) `## Auto Run Result` missing — written at Finalize.
  - `[false]` `[reject]` (intent-alignment surface) the evidence does not read `canPush` after a refused leave — same root as blind-hunter 3, now read; the guards themselves add nothing for the sheet, since `leaving` fires before them.
- edge-case-hunter: no findings. verification-gap: no findings.

## Auto Run Result

Status: built

**Items:**
1. Rejected. A cancelled dry run still answers its plan: the bridge's dry run has no cancel checkpoint (`crates/zanshin-jj/src/push.rs` `git_push` returns the plan before `push_remotes`, the only code that reads the token), it spawns no git for the kill poller to find, and neither `zanshin_git_push` nor the Dart worker's reply path reads the token. So after a refused leave the sheet's `_recheck` / `_replan` land as without the leave and `canPush` comes back. Pinned against the real verb by `network_cancel::a_dry_run_cancelled_before_it_starts_answers_its_plan`; at the model by the guard added to `sync_model_test.dart`.

**Files changed:**
- `app/test/features/sync/sync_model_test.dart` -- guard: `canPush` true, no check or plan error after leaving cancelled the sheet's dry runs.
- `_bmad-output/initiative-zanshin/plan-14-71-closing-run.md` -- this plan.

**Review:** 9 findings. Patched 2 (low: `canPush` read after the leave; refused-leave tests run). Deferred 1 (low: `cancelDryRuns` is in effect a no-op but documented as stopping the plans). Rejected 6 with reasons above (real-worker cancel test not deterministic and the layers do not read the token; in-flight case covered by the cancelled-throughout token; review sections written at Finalize; deferral write-back is the loop's; SyncModel's own check outside item 1; same root as the patched `canPush` read).

**Follow-up review recommended:** false. Patched: high 0, medium 0, low 2.

**Verification:** see Verification notes: the Rust dry-run cancel test, the sync / push sheet / leave sheet app tests (192 passed), `test-dart-analyze` 0 findings, `dart format` clean. Full gate not run (gate rule).

**Residual risks:** `cancelDryRuns` and the leave docs in `sync_model.dart` / `push_sheet_model.dart` claim leaving stops the Push window's plans, while a dry run ignores the cancel (deferred, for Ralph).
