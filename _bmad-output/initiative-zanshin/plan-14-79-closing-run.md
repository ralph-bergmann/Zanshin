---
title: "Story 14.79 closing run: Reload offers its stop for every dry run of the Push window that waits"
type: bugfix
ticket: ''
created: '2026-12-12'
status: built
baseline_revision: '9bce86a60e3096be89af83fcdbaf0ece7af7be0c'
route: oneshot
route_source: auto
risk: low
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - _bmad-output/project-context.md
warnings: []
deferred:
  - summary: >-
      Reload offers no "Stop checking the remotes" while a real push waits behind the remote check.
    evidence: |-
      Reproduced with a temporary widget test over FakeRemoteSync, removed again: a check runs, `pushNow` sends a push, Reload is pressed. Reload is busy and its label stays "Reload". The worker runs the push only after the check, and Reload's reads only after the push (the order of calls is checked against the real worker in remote_sync_conformance_test.dart). By reading, the same holds for the Push window's own push, also after its stop, since a cancelled call keeps its turn. Older than this run. Counting these pushes as `SyncModel._sheetDryRuns` counts the dry runs would close it.
    location: >-
      app/lib/src/features/sync/sync_model.dart:326
    severity: low
    resolved: >-
      2026-12-12 — handed on: Story 14.97, item 2
---

<intent-contract>

## Intent

**Problem:** Story 14.79 deferred one item. (1) Reload can miss its "Stop checking the remotes" while the Push window's dry run of an earlier command still waits behind the remote check. Reload's own reads wait behind that dry run, so Reload stays busy without a stop until the check ends, which a login dialog can hold up for long.

**Approach:** (1) `SyncModel` counts the Push window's dry runs that are still out, instead of deriving them from the window's current command. While a check runs and one is out, Reload offers its stop.

## Boundaries & Constraints

**Always:**
- Work off only this item. Change Story 14.79's code only as far as the item needs.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**
- Change what the Push window shows or when its Push is on.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

</intent-contract>

## Implementation Notes

- **Route:** oneshot, because the change is a counter in `SyncModel`, one callback in `PushSheetModel` and a widget test.
- **The item is real, read from the code:** `SyncModel._readsWaitForCheck` asks `PushSheetModel.checking`, which is about the current command only. `_recheck` leaves the earlier command's dry run in the worker's queue, and the worker runs no read before a call that waits (`app/test/conformance/remote_sync_conformance_test.dart`, "a read runs beside a check, but not once a dry run waits behind that check").
- **Same cause:** a window closed while its dry run waits leaves the dry run in the queue too, and `_push` is null then. A flag on the sheet would miss it, so the count sits in `SyncModel`.
- **Change:** `PushSheetModel` sends every dry run through `_sendDryRun`, which tells the new optional `onDryRun`. `SyncModel` counts them until jj answers; `_readsWaitForCheck` asks that count instead of the sheet's `phase` and `checking`. `_sheetChanged` no longer notifies for every change of the sheet during a Reload, because the count does.
- **Consequence:** a window that only reads its remotes no longer counts as waiting; those reads run beside the check. Its dry runs count as soon as they are sent.
- **Files:** `app/lib/src/features/sync/sync_model.dart`, `app/lib/src/features/sync/push_sheet_model.dart`, `app/test/features/sync/sync_island_test.dart`. The stand-in `FakeRemoteSync` already follows the worker's order of calls (conformance test), so it did not change.

## Plan Change Log

## Review Triage Log

### 2026-12-12 — Review pass
- verdicts: 23 findings — high 0, medium 0, low 17, false 6, maybe-false 0
- findings:
  - `[low]` `[patch]` (blind-hunter) The new cases do not check that a dry run was sent — the table now expects the last logged call to end in `--dry-run`.
  - `[low]` `[defer]` (blind-hunter) A real push that waits behind the check leaves Reload without its stop too — reproduced with a temporary test; older than this run, and the run's intent allows only its one item.
  - `[low]` `[reject]` (blind-hunter) The count also includes a dry run that runs ahead of the check — true, as with the old rule; a dry run asks no remote and ends at once, and telling the two apart needs the worker's queue.
  - `[low]` `[patch]` (blind-hunter) No test shows the count going down after a refusal — added "after a refused dry run …"; after a success the test at a new operation already shows it.
  - `[low]` `[patch]` (blind-hunter) A window that only reads its remotes has no test — added "Reload offers no stop while the Push window only reads the remotes …".
  - `[low]` `[reject]` (blind-hunter) The model notifies for each dry run, not only when the answer changes — about ten notifications during a Reload, where every change of the sheet notified before; a check for the transition adds a branch for nothing visible.
  - `[low]` `[patch]` (blind-hunter) Not every sender of a dry run is tested, the change row's is not — added "… only the dry run of the Push window's change …"; the modes' and the command's were covered.
  - `[low]` `[patch]` (blind-hunter) The doc comments of `onDryRun` and the count are hard to follow — reworded.
  - `[low]` `[reject]` (blind-hunter) The test table is heavier than needed — four cases share one body; splitting it repeats that body.
  - `[false]` `[reject]` (blind-hunter) The cases change the command through the model, and the plan lists no witnesses — the defect is in the Reload button, which the test clicks and reads; the window is a separate one and only sets the state. The witnesses are listed below.
  - `[low]` `[defer]` (edge-case-hunter) The window's push behind the check — the same entry as the real push above.
  - `[low]` `[defer]` (edge-case-hunter) The window's push, stopped or closed while it waits — the same entry.
  - `[low]` `[defer]` (edge-case-hunter) `pushNow`'s push behind the check — the same entry.
  - `[false]` `[reject]` (edge-case-hunter) With a fetch behind the check Reload offers no stop — by design Reload takes no check then, so it has none to stop; Fetch's Stop beside it ends the fetch and the check (`stopFetch`).
  - `[low]` `[patch]` (verification-gap) No test covers the change row's dry run being counted — the same entry as the senders above.
  - `[low]` `[patch]` (verification-gap) No test covers a refused dry run leaving the count — the same entry as the refusal above.
  - `[low]` `[defer]` (verification-gap) A real push behind the check — the same entry as above.
  - `[false]` `[reject]` (verification-gap) The plan has no witnesses and no check results — it names no defect in the code; both are recorded below.
  - `[low]` `[patch]` (intent-alignment) No test asserts that the stop is absent while the window only reads its remotes — the same entry as above.
  - `[low]` `[reject]` (intent-alignment) "Not answered" is wider than "queued behind this check" — the same as the dry run ahead of the check above.
  - `[false]` `[reject]` (intent-alignment) The Push window's state is set through the model — the same as the blind hunter's point above.
  - `[false]` `[reject]` (intent-alignment) The run adds no real-worker test of the queue's order — the conformance test already runs that rule against the real worker, and this run changes nothing about it.
  - `[false]` `[reject]` (intent-alignment) Witnesses, check results and the run result are missing in the plan — recorded below.

## Verification

**Commands:**
- `cargo make test-app test/features/sync` -- expected: all pass
- `cargo make test-app test/conformance/remote_sync_conformance_test.dart` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` -- expected: 0 findings
- `dart format --output=none --set-exit-if-changed .` in `app` -- expected: 0 changed

**Checks run (2026-12-12), on the final code:**
- `cargo make test-app` with `test/features/sync`, `test/conformance/remote_sync_conformance_test.dart`, `test/app`, `test/features/window`, `test/features/home`, `test/features/projects`, `test/features/settings/settings_remotes_group_test.dart` and `test/features/graph/graph_toasts_test.dart` (every test that uses `SyncModel` or `PushSheetModel`): 1307 passed
- `cargo make --allow-private test-dart-analyze`: 0 findings
- `dart format --output=none --set-exit-if-changed .` in `app`: 0 changed
- Not run: the full gate and coverage (gate rule), the Rust checks and the parity oracle (no Rust and no jj verb changed), the running app

**Witnesses** (all in `app/test/features/sync/sync_island_test.dart`):
- "Reload can be stopped too while a dry run of the Push window waits behind the check in the background: the command changed and changed back": red before the change at `expect(rig.heard('graph.reload'), ('Stop checking the remotes', _asking))`; the button was "Reload".
- The same, "the command changed, then the window closed": red before the change at the same line, with the same label.
- "Reload offers no stop while the Push window only reads the remotes: no read waits behind the check": written after the change; with the old rule put back it failed at `expect((rig.button('graph.reload').busy, rig.heard('graph.reload')), (true, idle))`; the button was "Stop checking the remotes".
- "Reload can be stopped too while only the dry run of the Push window's change waits behind the check": guards the count, the old rule passes it. With that dry run sent past `_sendDryRun` it failed at the label; the button was "Reload".
- "after a refused dry run of the Push window a second press during Reload's own reads stops nothing": guards the count, the old rule passes it. With `then` in place of `whenComplete` it failed at `(true, idle)`; the button was "Stop checking the remotes".

## Auto Run Result

Status: built

**Items**
1. Fixed (2382fdfb). Reload now offers "Stop checking the remotes" whenever a dry run of the Push window waits behind the check: also one of an earlier command, and one whose window was closed meanwhile.

**Files changed**
- `app/lib/src/features/sync/sync_model.dart` -- counts the Push window's dry runs until jj answers, and asks that count
- `app/lib/src/features/sync/push_sheet_model.dart` -- reports each dry run it sends through the optional `onDryRun`
- `app/test/features/sync/sync_island_test.dart` -- five new cases; the rig now gives the Push window a change, as the app does

**Review:** 23 findings from four lenses. Five entries patched, all `low`: four in the tests, one in doc comments. One entry deferred (five findings): a real push that waits behind the check leaves Reload without its stop too. Ten findings rejected:
- A dry run that runs ahead of the check counts too (two findings): as before, and it ends at once.
- A notification per dry run: nothing visible.
- The test table's form: splitting it repeats its body.
- The Push window's state is set through the model (two findings): the control under test is Reload.
- No stop while a fetch waits: Fetch's Stop ends both.
- No new real-worker test: the conformance test covers the order of calls.
- Missing witnesses and results in the plan (two findings): recorded now.

**Follow-up review:** not recommended (patched: high 0, medium 0, low 5).

**Verification:** the targeted checks above, all passed.

**Residual risks:** a new dry run in `PushSheetModel` must go through `_sendDryRun`, else Reload misses it. The change was not looked at in the running app.
