---
title: "A fetch from the Push window does not replace the push's failure in the leave sheet"
type: bugfix
ticket: 75
created: '2026-12-10'
status: built
baseline_revision: '223f5eb5dba7ccec6875cc8892e96ff79d0affaa'
route: oneshot
route_source: auto
risk: medium
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - _bmad-output/project-context.md
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-a-fetch-from-the-push-window-does-not-replace-the-push-s-fai.md
warnings: []
deferred: []
---

<intent-contract>

## Intent

**Traces:** R3

**Problem:** While the leave sheet shows a failure ("The push failed. Close anyway?"), an operation that starts meanwhile (a fetch from the Push window's stop note) replaces the failure and the sheet goes back to asking; the fetch's end then leaves although the user never chose Close Anyway.

**Approach:** In `LeaveSheetModel`, an operation that starts while the sheet shows a failure is not taken in: the failure and its three buttons stay, the started operation is not watched (its own failure goes to the notifications only). Close Anyway first looks for an operation the ask covers that still runs: if one runs, the sheet turns to asking about it (Story 14.71's sheet); else it leaves as today.

## Boundaries & Constraints

**Always:**

- The ticket's criteria 1–5 hold (R3). Retry, the sheet's wording, and a sheet that asks or waits (it still takes in an operation that starts meanwhile) stay as they are. The same rule holds for every failure the sheet shows (fetch, push, clone), not only the push's.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**

- Any change in `crates/` or `packages/`; new texts; publishing to claude.ai.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

</intent-contract>

## Tasks & Acceptance

**Execution:**

- [x] `app/test/features/sync/leave_sheet_host_test.dart` -- widget tests first, seen red: a push without the window fails while the sheet waits, then a fetch starts; (a) the sheet still shows "The push failed. Close anyway?" with Keep Open · Retry · Close Anyway, the fetch's end closes nothing, then Close Anyway closes (criteria 1, 4); (b) Close Anyway while the fetch runs shows "Close while the fetch runs?" and nothing closes until that sheet is answered (3); (c) Keep Open by click, ↩ and Esc keeps the project open and the fetch runs on (2); (d) a fetch that fails meanwhile toasts its failure and the sheet keeps only the push's failure (5).
- [x] `app/test/features/sync/leave_sheet_model_test.dart` -- the test "an operation that starts while the sheet shows is watched too: the sheet asks about it again" pins the old behaviour: rewrite it to the new rule (the Push window's push fails, a fetch starts: the failure stays, the fetch is not watched).
- [x] `app/lib/src/features/sync/leave_sheet_model.dart` -- `_takeInStarted` takes nothing in while the phase is failed; `leaveAnyway` asks about the covered operations that still run (watched, phase asking) and else settles true; class and method docs follow.

**Acceptance Criteria:**

- R3: WHILE the sheet shows a failure, WHEN another operation the ask covers starts or ends, the sheet shall keep showing that failure and its three buttons, and nothing shall close, switch or quit.
- R3: WHEN the user picks Close Anyway while such an operation still runs, the sheet shall ask about it; WHEN none runs, the leave shall go.

## Implementation Notes

Oneshot: the fix is about 20 lines in one model, plus widget tests; the code paths are known from Story 14.71's plan.

**Decisions**

- `_takeInStarted` returns at once in the failed phase. An operation that starts then is not watched, so its own failure goes only to the project's notifications (a fetch's failure toast never depended on `watched`).
- `leaveAnyway` reads the covered operations that still run (`_running`). With none it settles true as before. Otherwise they become the sheet's operations, watched, in the asking phase: Story 14.71's sheet with its own Wait, Stop and Cancel. The rule is generic, so it also holds for a fetch's or a clone's failure.
- Retry is unchanged: it moves to waiting, and the take-in then adds an operation that started meanwhile, as the ticket's boundary asks.

**Files touched**

- `app/lib/src/features/sync/leave_sheet_model.dart`
- `app/test/features/sync/leave_sheet_host_test.dart`: new helper `failPushThenFetch` and six widget tests.
- `app/test/features/sync/leave_sheet_model_test.dart`: the test that pinned the old take-in is rewritten to the new rule.

**Surprises**

- None.

## Plan Change Log

## Review Triage Log

### 2026-12-10 — Review pass

- verdicts: 17 findings — high 0, medium 3, low 11, false 3, maybe-false 0
- findings:
  - `[false]` `[reject]` Blind: a Push window push that starts during the failure sheet is not watched, so its failure shows in the window only and Close Anyway then leaves — without a sheet that push's failure shows in the window only too (`sync_model.dart:931` toasts only while watched); criterion 5 asks "as without the sheet", and criterion 4 asks Close Anyway to leave once the operation that started meanwhile has ended.
  - `[medium]` `[patch]` Blind: Retry with an operation that started meanwhile is now reachable and has no test — added "Retry on a failure waits for an operation that started meanwhile too" in `leave_sheet_model_test.dart`.
  - `[low]` `[patch]` Blind: the general rule (a fetch's or a clone's failure, the `_coversWork` branch of `leaveAnyway`) lost its test when the old model test was rewritten — added "a quit sheet keeps a fetch's failure while a clone starts; Quit Anyway asks about the clone", red on the old code.
  - `[false]` `[reject]` Blind: `leaveAnyway` checks no phase, so a call while waiting resets the sheet to asking — its only caller is the failed sheet's confirm button (`leave_sheet.dart:75`, the failed branch); no path calls it in another phase.
  - `[low]` `[reject]` Blind: `leaveAnyway` keeps `_window` when it turns into a new ask — the old take-in kept the window the same way; the sheet stays answerable where it shows, and recomputing it with `_windowFor` would move an Open sheet off the Projects window, where `askProjectsOpen` puts it on purpose.
  - `[low]` `[reject]` Blind: the follow-up sheet's test checks only Wait and Close, not Cancel, Stop or the Switch and Quit verbs — after Close Anyway the sheet is Story 14.71's asking sheet with the kind unchanged; its answers and verbs are pinned by that story's tests.
  - `[low]` `[patch]` Blind: the test of a fetch that fails meanwhile does not press Close Anyway afterwards — the test now clicks Close Anyway and sees the leave go.
  - `[low]` `[patch]` Blind: the class doc says the operation "leaves the failure alone", while "leave" means closing elsewhere — reworded to "does not replace the failure".
  - `[low]` `[reject]` Edge: Retry while the operation that started meanwhile runs can be declined (`pushNow` refuses while a fetch runs; the window push cannot plan while fetching) — nothing closes: the refusal's toast says why, or the sheet waits for the fetch and shows the push's failure again; Retry works once the fetch ended. Rare, and a fix adds a branch to Retry, which the ticket keeps unchanged.
  - `[low]` `[reject]` Edge: Retry of a failed fetch while another fetch from the Push window runs adopts that running fetch as its retry — needs a fetch failure, a second fetch from the stop note and Retry while it runs; the sheet then waits for that fetch, which the boundary asks Retry to wait for anyway. The fix adds guards to `retryOperation`.
  - `[low]` `[reject]` Edge: `leaveAnyway` does not recompute the window — same claim as the Blind row above.
  - `[medium]` `[patch]` Verification gap: Retry on a failure while an unwatched fetch runs has no test showing the sheet waits for that fetch — same entry as the Blind Retry row; the new test checks the fetch is in `operations`, watched, and that nothing leaves while it runs.
  - `[low]` `[reject]` Intent: the tests start the fetch with `SyncModel.fetch` and not through the Push window's stop note — the stop note calls `SyncModel.fetch(remotes)` (`push_sheet_model.dart`), and the fix sits in `_changed`, which every source passes through.
  - `[low]` `[patch]` Intent: the Boundaries' general cases (a fetch's or a clone's failure, Quit) have no test — same entry as the Blind general-rule row; the clone test covers a fetch's failure, a clone and Quit Anyway.
  - `[medium]` `[patch]` Intent: Retry with an operation that started meanwhile is not tested — same entry as the Blind Retry row.
  - `[false]` `[reject]` Intent: `leaveAnyway` checks only `_answer` — same refutation as the Blind row: no caller outside the failed phase.
  - `[low]` `[reject]` Intent: the window is not recomputed when Close Anyway asks again — same claim as the Blind row above.

## Verification

**Commands:**

- `cargo make test-app test/features/sync test/features/projects test/app` -- expected: green
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `dart format --set-exit-if-changed lib test` in `app/` -- expected: unchanged

### Verification notes

Checks run (2026-12-10):

- `cargo make test-app test/features/sync/leave_sheet_host_test.dart test/features/sync/leave_sheet_model_test.dart`: 62 passed.
- `cargo make test-app test/features/sync test/features/projects test/app`: 951 passed.
- `cargo make --allow-private test-dart-analyze`: 0 findings after one fix (`prefer_single_quotes` in the rewritten model test's name).
- `dart format --set-exit-if-changed lib test` in `app/`: 0 changed.

Witnesses (each run against the code before the change):

- `leave_sheet_host_test.dart` "a fetch that starts while the sheet shows a push's failure leaves the failure; its end closes nothing": `Found 0 widgets with text "The push failed. Close anyway?"`.
- `leave_sheet_host_test.dart` "Close Anyway while that fetch runs asks about it; nothing closes until that sheet is answered": the tap found no `ZsButton` "Close Anyway", because the sheet had gone back to asking.
- `leave_sheet_host_test.dart` "a click on Keep Open / ↩ / Esc on a push's failure keeps the project open; the fetch that started meanwhile runs on" (three tests): `Found 0 widgets with text "The push failed. Close anyway?"`.
- `leave_sheet_host_test.dart` "a fetch that fails meanwhile shows in the notifications; the sheet keeps only the push's failure": `Found 0 widgets with text "The push failed. Close anyway?"`.
- `leave_sheet_model_test.dart` "an operation that starts while the sheet shows a failure is not watched; Close Anyway asks about it" (the change taken back with `git stash` for one run): `Expected: LeavePhase.failed, Actual: LeavePhase.asking`.
- `leave_sheet_model_test.dart` "a quit sheet keeps a fetch's failure while a clone starts; Quit Anyway asks about the clone" (added at review; the change taken back for one run): `Expected: LeavePhase.failed, Actual: LeavePhase.asking`.
- `leave_sheet_model_test.dart` "Retry on a failure waits for an operation that started meanwhile too" (added at review) pins Retry, which this story does not change. It is red on the old code only because the state it starts from (a failure with a fetch running) did not exist there: `Expected: LeavePhase.waiting, Actual: LeavePhase.asking` at `rig.sheet.retry()`.

After the review patches (2026-12-10):

- `cargo make test-app test/features/sync/leave_sheet_host_test.dart test/features/sync/leave_sheet_model_test.dart`: 64 passed.
- `cargo make test-app test/features/sync test/features/projects test/app`: 953 passed.
- `cargo make --allow-private test-dart-analyze`: 0 findings.
- `dart format --set-exit-if-changed lib test` in `app/`: 0 changed.

## Auto Run Result

Status: built

**Summary.** While the leave sheet shows a failure, an operation that starts meanwhile (a fetch from the Push window's stop note, or any push, fetch, clone or creation the ask covers) no longer replaces the failure. The sheet keeps the failure with Keep Open · Retry · Close Anyway, and the operation's end closes nothing. Close Anyway asks about an operation that still runs, using Story 14.71's asking sheet, and leaves at once when none runs. Keep Open, Esc and ↩ keep the project open, and the operation runs on. A fetch that fails meanwhile shows only in the notifications. Retry is unchanged: it waits, and also takes in what started meanwhile.

**Files changed**

- `app/lib/src/features/sync/leave_sheet_model.dart`: `_takeInStarted` takes nothing in during the failed phase; `leaveAnyway` asks about the covered operations that still run; the docs say so.
- `app/test/features/sync/leave_sheet_host_test.dart`: helper `failPushThenFetch` and six widget tests for criteria 1–5.
- `app/test/features/sync/leave_sheet_model_test.dart`: the test that pinned the old take-in is rewritten; there are new tests for Retry with a fetch that started meanwhile, and for a fetch's failure with a clone under Quit.

**Review findings.** 17 findings: high 0, medium 3, low 11, false 3.

- **Patched:** 2 entries.
  - Retry with an operation that started meanwhile had no test (medium; Blind, Verification gap and Intent rows).
  - The general rule had no test (low; Blind and Intent rows).
  - Two direct low corrections: a failed-fetch host test now presses Close Anyway, and the class doc was reworded.
- **Deferred:** none.
- **Rejected:**
  - false: a window push that starts during the failure toasts nothing (as without the sheet); `leaveAnyway` has no phase guard (its only caller is the failed sheet), counted twice.
  - low: the window is not recomputed when Close Anyway asks again (the old take-in kept it too, and recomputing would move an Open sheet off the Projects window), counted three times; the follow-up sheet's Cancel, Stop and verbs are pinned by Story 14.71's tests; Retry declined while the fetch runs closes nothing and works once the fetch ended; a fetch Retry adopting a running fetch is rare and the sheet waits for it as the boundary asks; the tests start the fetch through `SyncModel.fetch`, which is what the stop note calls.

**Follow-up review recommendation:** false. One medium entry and no high entry were patched; the patches add tests and reword one doc line.

**Verification.** See Verification notes: targeted `cargo make test-app` runs (64 and 953 passed), the analyze step (0 findings), `dart format` (0 changed), and the witness runs listed there. No full gate, as the gate rule for this run says.

**Residual risks**

- No check in the running app or the catalogue. No widget or text changed: the sheet shows its existing states, and only the model's transitions between them changed.
- A clone's failure with a later clone, and the Switch and Quit verbs after Close Anyway, rest on the generic code path. The test for a fetch's failure with a clone covers the `_coversWork` branch.
