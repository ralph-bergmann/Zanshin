---
title: "A stale check no longer leaves the Push window's Push disabled"
type: bugfix
ticket: '79'
created: '2026-12-12'
status: built
baseline_revision: 306f4d17b5822c8097108ea2fab01c0f6427c71f
route: oneshot
route_source: auto
risk: medium
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context: []
warnings: []
deferred:
  - summary: >-
      Reload can miss its "Stop checking the remotes" while the Push window's dry run of an earlier command still waits behind the remote check.
    evidence: |-
      Found by reading, not reproduced; the same before Story 14.79. `SyncModel._readsWaitForCheck` takes `PushSheetModel.checking` for "a dry run of the sheet is queued behind the remote check". With a remote check running, command A checked, a change to B and back to A, `checking` is false while B's dry run is still queued. A Reload's reads then wait behind the remote check, but `waitsForRemotes` stays false, so the island offers no Stop until the check ends. The test for this in `sync_island_test.dart` covers only a dry run of the current command.
    location: >-
      app/lib/src/features/sync/sync_model.dart:323
    severity: low
    resolved: >-
      2026-12-12 — fixed (plan-14-79-closing-run, commit 2382fdfb): Reload offers its stop for every dry run of the Push window that waits behind the check.
---

<intent-contract>

## Intent

**Traces:** R3 (epic constraints C1, C2)

**Problem:** The Push window dry-runs the command it would run. With command A checked, a change to B starts B's check; a change back to A starts none. B's check then answers as if it were the current one, so Push stays disabled and the window says "Checking…" with no check running, until the next edit.

**Approach:** Reproduce it in widget tests that use the window's controls. Then make every change of the command retire the check that is still out, also when the command is the one already checked, so only the current command's check counts.

**Acceptance Criteria:**

- R3: WHEN B's check answers after the user changed the command from a checked A to B and back to A, the plan shall record what Push and the check line show before the fix.
- R3: WHEN the user changes back to A, which was checked without an error, while B's check still runs, the window shall enable Push at once and keep it enabled when B's check answers, with or without an error.
- R3: WHEN the user changes back to A, whose check found an error, and B's check answers without an error, the window shall show A's error and keep Push disabled.
- R3: WHEN B's check answers while B is the current command, Push shall follow B's check (as today).

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour
gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then
make the change. Where a test comes after its change, take the change back for one run of that test and put
it back. The test runs at the level of the defect: a widget test taps or types into the control and reads
the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with
arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in
for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests
under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no
behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Change what a check or a push sends to jj, or the check's wording. Stop a dry run that is no longer needed (non-goal).

Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`,
`cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This
overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this
run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or
`--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run
`--test it <module>::` to select one former test file) for every touched crate and its dependents'
affected tests, `cargo clippy -p <crate>
--all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema
changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a
jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each
touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for
`packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test
that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for
`app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on
every finding.
Coverage is not measured here: still add the tests a new or changed line needs. Record every
check you ran and its outcome under the plan's verification notes.

</intent-contract>

## Implementation Notes

- Oneshot: the fix moves one line in `PushSheetModel._recheck` (`app/lib/src/features/sync/push_sheet_model.dart`); the rest is one group of widget tests in `app/test/features/sync/push_sheet_test.dart`. `FakeRemoteSync` already holds a dry run (`dryRunGate`), runs the calls one at a time and lets no cancel reach a dry run, as the worker does.
- Reproduced (criterion 1): command `--bookmark main --bookmark fresh` checked, `fresh` unticked with its check held, `fresh` ticked again. Push is on until the held check answers; then Push is off and the line says "Checking…", although no check runs. With an error in the first command's check, the error also disappears from the window.
- Cause: `_recheck` returned early for the command already checked and left `_checkSerial` as it was, so the older check still passed for the current one.
- Fix: `_recheck` counts `_checkSerial` up before it returns for a command already checked. While the sheet is busy or nothing is selected it returns before that, as it did. No request changes.

## Plan Change Log

## Review Triage Log

### 2026-12-12 — Review pass

- verdicts: 14 findings — high 0, medium 0, low 13, false 1, maybe-false 0
- findings:
  - `[low]` `[patch]` blind-hunter 1: the new comment says a check still out is of another command, but `_recheck` also runs for an unchanged command — true for the first version. The comment now speaks of a command already checked only, where it holds: that command starts no check. The repeated dry run for an unchanged command whose check is still out is older than this change.
  - `[low]` `[patch]` blind-hunter 2: the empty selection changes behaviour without a test — true: a check that answered while nothing was ticked was dropped and ran again later. The serial now counts up only after the empty and busy return, so both are as before.
  - `[low]` `[reject]` blind-hunter 3: no test presses Push while the retired check is still out — true, but the check is retired when the command changes back, before Push can be pressed, so the order of the press changes nothing the tests do not cover.
  - `[low]` `[patch]` blind-hunter 4: Push and the check line are not asserted before the late answer — true; both tests now assert them before and after it.
  - `[low]` `[reject]` blind-hunter 5: the overwritten `_checkResult` (sign plan, empty remotes) has no test — the same guard skips `_checked`, `_checkResult` and `_checkError` together; a two-remote fixture would show the same line again.
  - `[low]` `[defer]` blind-hunter 6: `SyncModel._readsWaitForCheck` reads `checking`, which is false while a dry run of another command is still queued — verified in `sync_model.dart`; it was the same before this change. Its remark on the `_checkRun` comment has no effect: `replanFailed` awaits it only after a new plan, which starts a new check.
  - `[low]` `[defer]` verification-gap, other finding 1: the same `_readsWaitForCheck` gap.
  - `[low]` `[patch]` verification-gap, other finding 2: an extra dry run after an empty selection — fixed with blind-hunter 2.
  - `[false]` `[reject]` intent-alignment 1: the tests mount `PushSheet` in a stand-in for the Push window — no bad outcome: the window's controller has no part in the check, and the sheet with its controls is the real one.
  - `[low]` `[patch]` intent-alignment 2: the empty selection goes beyond the ticket — fixed with blind-hunter 2.
  - `[low]` `[reject]` intent-alignment 3: A, B, A, then B again after B's check answered runs B's dry run a second time — it follows from the ticket (B's late answer must not count); the request is the same, and a result per command would be a cache nobody asked for.
  - `[low]` `[reject]` intent-alignment 4: only a row's checkbox changes the command in the tests — every edit goes through the same `_changed`; more kinds would repeat the same path.
  - `[low]` `[reject]` intent-alignment 5: only a thrown error is tested, not a result with a failure or the name field's error — both land in the same `_checkError`, and existing tests cover the two places that show it.
  - `[low]` `[reject]` intent-alignment 6: Push is pressed only after the late answer — same as blind-hunter 3.

## Verification

**Commands:**
- `cargo make test-app test/features/sync` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `dart format --output=none --set-exit-if-changed app/lib/src/features/sync app/test/features/sync` -- expected: 0 changed

**Manual checks:**
- Catalogue, `Sync / Push sheet`: change the command and change it back; Push is enabled.

**Witnesses** (`app/test/features/sync/push_sheet_test.dart`, group "Allow, rename and keys a check that answers late"; seen failing before the change):

- "the command changed back meanwhile: Push is on and stays on (the late check fails: false)" — `Expected: (checking: false, push: true)`, `Actual: (checking: true, push: false)`
- the same with "(the late check fails: true)" — the same failure
- "the command changed back to a refused one meanwhile: jj's error stays and Push is off" — `Expected: exactly one matching candidate`, `Actual: Found 0 widgets with text "both refused"`
- "the command is still the one it checks: Push follows it (it fails: false)" and "(it fails: true)" pin criterion 4 and passed before the change, as the ticket says.

**Outcomes:**

- `cargo make test-app test/features/sync`: 419 passed.
- `cargo make --allow-private test-dart-analyze`: 0 findings.
- `dart format --output=none --set-exit-if-changed app/lib/src/features/sync app/test/features/sync`: 0 changed.
- Catalogue on macOS with Marionette, `sync/push-sheet/preselection`: Tracked, then As jj git push; Push is on and the line says "Checked with --dry-run". The catalogue answers every dry run at once, so it cannot show a held check; the widget tests do. This ran before the review patches, which changed only the busy and empty paths back; it was not repeated.
- After the review patches: the three witnesses seen red again with the serial counted up after the return (103 passed, 3 failed, the failures above), then with the fix `test/features/sync` 419 passed, analyze 0 findings, format 0 changed.
- The other tests that use the sheet: `test/features/home/project_graph_host_test.dart` 14, `test/app/menu/app_menu_model_test.dart` 35, `test/conformance/remote_sync_conformance_test.dart` 40, all passed.
- Not run, by the gate rule: the full gate and coverage. No Rust, FFI or schema file changed.

## Auto Run Result

Status: built

**Summary:** The Push window no longer takes a late check of another command for the current one. After a change to B and back to the checked A, Push is on at once and stays on when B's check answers, and an error of A's check stays shown.

**Files changed:**

- `app/lib/src/features/sync/push_sheet_model.dart`: `_recheck` retires the check still out also when the command is the one already checked.
- `app/test/features/sync/push_sheet_test.dart`: five widget tests in the group "a check that answers late".

**Review findings:** 14 (low 13, false 1). Patched 3 entries, all low: the comment's claim, the changed empty-selection path (taken back), the missing assertions before the late answer. Deferred 1, low and older than this change: Reload can miss its "Stop checking the remotes" (frontmatter `deferred:`). Rejected, each with its reason in the triage log: Push pressed while the retired check is out (twice), the sign plan and empty remotes of the overwritten check, the stand-in for the window, the second dry run after A, B, A, B, other kinds of edits, other kinds of errors.

**Follow-up review recommended:** false (patched: high 0, medium 0, low 3).

**Verification:** see "Witnesses" and "Outcomes" above; every check that ran is green.

**Residual risks:** none known beyond the deferred item. The full gate runs once at the end of the story loop.
