---
title: 'Leaving a project while a push or a fetch runs asks whether to wait or stop'
type: feature
ticket: 71
created: '2026-12-09'
status: done
baseline_revision: '7e574dc84d40a722388f4a616d7051e800bb2d20'
route: full
route_source: auto
risk: high
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment, witness-audit]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - _bmad-output/project-context.md
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-leaving-a-project-while-a-push-or-a-fetch-runs-asks-whether.md
  - _bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/controls/ProgressBar.prompt.md
warnings: [oversized]
deferred:
  - summary: >-
      A refused leave (Cancel, a close guard, or no workspace) may leave the open Push window's dry run cancelled, so Push stays disabled until the next replan.
    evidence: |-
      The leaving signal fires before the guards and cancels the Push window's dry runs (cancelDryRuns); nothing rechecks after a refused leave. The cancel on leaving was there before this change. Unverified: refuse a switch with the Push window open and read canPush afterwards.
    location: >-
      app/lib/src/features/sync/sync_model.dart (_cancelChecks), app/lib/src/features/sync/push_sheet_model.dart (cancelDryRuns)
    severity: medium (unverified)
    resolved: >-
      2026-12-09 — rejected (plan-14-71-closing-run): a cancelled dry run still answers its plan (push.rs reads the
      cancel token only in push_remotes), so canPush comes back after a refused leave; a test now pins it.
---

<intent-contract>

## Intent

**Traces:** R3

**Problem:** Closing the project, switching to another one and quitting stop a running push or fetch without a word (the session's `leaving` signal cancels it). For a push that matters: the server may already have taken some refs.

**Approach:** Leaving no longer cancels a push or fetch. After the existing close guards, a new leave guard of the open project asks in a sheet on the project window (ZsConfirmDialog, three states: asking, waiting, failed): wait for the operation, stop it, or keep the project open; a failure while it waits keeps the project open and shows in the same sheet.

## Boundaries & Constraints

**Always:**

- The ticket's criteria 1–11 hold with their texts verbatim (R3); words the ticket leaves open are in Design Notes.
- The close guards (Settings' "Discard changes?", jj log Configurations) are asked first, in their order; the leave guard comes after them and only when they all agreed.
- Leaving with no push or fetch running closes, switches and quits as today; the read-only checks (Reload's, the background's) show no sheet and stop as today.
- Story 14.68's stop (Push window Stop, island stop) and its messages stay as they are; what a push or fetch sends to jj does not change.
- All user-facing text goes through `app/lib/l10n/app_en.arb` (then `flutter gen-l10n` in `app/`). Comments name no story or ticket.
- Design-system changes go to the repo files under `_bmad-output/implementation-artifacts/design_system/` only.
- Files are edited with Edit/Write, never through sed, perl, python or heredocs in Bash.
- Checks and subagents run in the foreground, in the same turn (raise the timeout); only the catalogue app runs in the background, and it is stopped at the end. The implementer does not commit: the workflow commits at its end, on `main`.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**

- Any change in `crates/` or `packages/zanshin_core`; a sheet for the read-only checks; waiting without a sheet; clones and creations in the quit sheet or the Projects window's close sheet (Story 14.26 builds those); publishing to claude.ai.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R3 | Close asks | Push window push to origin runs; red button, ⌘W or Project › Close | project window to the front; sheet "Close while the push runs?", body "Pushing to origin. A stopped push may already have reached it.", Cancel · Stop and Close · Wait and Close (default, focused) | nothing closes yet |
| R3 | Switch from Projects | fetch from origin runs; a project opened in the Projects window | sheet "Switch while the fetch runs?", "Fetching from origin.", on the project window; the switch waits for the answer | Cancel: `ProjectSwitchCancelled`, project stays |
| R3 | Quit | push and fetch run; ⌘Q | one sheet "Quit while 2 operations run?" naming both; the choice applies to both | Cancel: quit cancelled |
| R3 | Wait | Wait and Close | same sheet: "Waiting for the push to origin…" + progress bar; Cancel and Stop and Close still work; on success the project closes / switches / the app quits | – |
| R3 | Ends while asking | operation succeeds before any button | sheet goes, leaving goes on | it fails: failed state |
| R3 | Fails | push fails while waiting or asking | "The push failed. Close anyway?", git's reason in mono, "jj recorded nothing."; Keep Open (default, ↩, Esc) · Retry · Close Anyway; the failure stays in the notifications | nothing closes |
| R3 | Retry | Retry | same push or fetch again; back to waiting | – |
| R3 | Stop and Close | asking or waiting | push or fetch stops as 14.68 stops it; its stop toast stands in the project's notifications; then leaves | a stop too late: leaves once it ended |
| R3 | Cancel / Esc | asking or waiting | sheet goes, project stays, operation runs on | – |
| R3 | Read-only check only | Reload's check or the poll runs; close, switch, quit | no sheet; the check stops as today | – |
| R3 | Nothing runs | close, switch, quit | as today, no sheet | – |
| R3 | Settings has edits and a push runs | close | "Discard changes?" first; Discard, then the network sheet | Settings' Cancel: no network sheet |

</intent-contract>

## Code Map

Leaving paths (all reach `AppWindows.mayClose`):

- `app/lib/src/features/window/app_windows.dart` -- `addCloseGuard` (:317), `mayClose` (:323), `CloseGuard` typedef (:639), `activate`, `controllerOf`, `mainWindowKey`. The guard list is asked in insertion order; Settings adds its guard when its window opens, so a project guard added at project open would be asked before it: the leave guard needs its own list asked last.
- `app/lib/src/app/app_window_coordinator.dart:259` `_closeProjectWindow` -- red button, ⌘W and Project › Close (`AppWindows.requestClose`); asks `mayClose()` then `session.closeProject()`. `reopen` (:178) un-minimises before `activate`.
- `app/lib/src/app/app_exit_handler.dart` -- quit: `answerExitRequest(mayQuit: _windows.mayClose, …)`.
- `app/lib/src/features/projects/projects_module.dart:28` -- `ProjectSession(mayLeave: windows.mayClose)`: the switch (opens, creations, a clone's switch).
- `app/lib/src/features/projects/project_session.dart` -- `open` (:195) fires `_leave()` before its turn, then `_serial(_open)`; `_open` asks `_mayLeaveFor` after `_detect` (:354). `refresh` (:288) queues a reading; `syncing` (:263) counts runs in `_syncing` and refreshes at their end. A reading of the open handle queues in the worker behind a running fetch or push (`_NetworkScheduler.accept`, `packages/zanshin_core/lib/src/worker/zanshin_worker.dart:5524`), so once leaving no longer cancels them a held reading would hold the switch's `_serial` turn before the sheet can ask.

Sync (`app/lib/src/features/sync/`):

- `sync_model.dart` -- `_leaving?.addListener(_cancelRunning)` (:174); `_cancelRunning` (:772) cancels checks, fetch, pushes and `_push?.cancelRunning()`; `fetch({remotes})` (:372), `stopFetch` (:423, toast `_fetchStoppedEntry`), `pushNow` (:478), `stopPush` (:523, toast `_pushStoppedEntry`), `_sheetChanged` (:1016, sees the sheet's push start and end), `_pushRefusedEntry`/`_pushFailedEntry`/`_fetchFailedEntry` (toasts), `_cancelled` (:1128), `_show` (`live: !_disposed`). Class doc (:124-153) lists the rules: update **Leaving**.
- `push_sheet_model.dart` -- `push()` (:530), `cancel()` (:589, the user's stop), `cancelRunning()` (:612, cancels the push AND the dry runs in `_running`), `_pushFailed` (ready + `pushError`), `_pushEnded` (success → `_finish`; failure → `PushSheetPhase.done` with `result`), `stopped`, `progress`, `chosen`, `reachedRemotes`. Class doc (:20-41).
- `push_sheet.dart` -- `pushStoppedText`; `shell/shell_toasts.dart` -- `toastListText` (plain "a, b and c").
- `remote_sync.dart` -- `PushRequest` (`remotes` null = default push remotes), `fetchCommand`.

UI:

- `app/lib/src/features/home/project_graph_host.dart:88` -- `RefDeleteHost(… PushSheetHost(… GraphView))`: the leave sheet's host goes beside them, in the project window.
- `app/lib/src/features/bookmarks/ref_delete_flow.dart:194-300` -- `RefDeleteHost`: the pattern (OverlayPortal at the root overlay, `ZsOverlayTapRegion`, `closing`/`onClosed` exit).
- `app/lib/src/features/home/project_scope.dart` -- `ProjectScope` (owns per-project objects, `dispose` order), `ProjectModule.syncModel` (:326). `AppWindows` is an app singleton the module can take.
- `packages/zanshin_ui/lib/src/controls/zs_confirm_dialog.dart` -- `title`, `body` (widget), `cancelLabel`, `secondaryLabel`/`onSecondary`, `confirmLabel`/`onConfirm`, `tone` (`standard`: confirm is default and focused; `destructive`: Cancel is default and focused, ⌘↩ confirms), `closing`/`onClosed`. `busy` blocks Esc and Cancel: do not use it for waiting. `ZsProgressBar(value:, label:)` (null value = indeterminate).

Tests and catalogue:

- `app/test/features/window/app_windows_test.dart`, `app/test/app/app_window_coordinator_test.dart` (close guards :459, :498), `app/test/app/app_exit_handler_test.dart`, `app/test/features/projects/project_session_test.dart` (`syncing` :921, `leaving` :371), `app/test/features/sync/sync_model_test.dart` (`_Rig`, `leaving` group :1663 pins today's cancel of fetch and push: it changes), `push_sheet_model_test.dart`, `sync_island_test.dart` (leaving at :769, :1172-1210), `app/test/helpers/fake_remote_sync.dart` (`fetchGate`, `pushGate`, `pushAnswer`, log), `app/test/features/home/project_graph_host_test.dart`, `home_page_test.dart`, `app/test/app/zanshin_app_test.dart`.
- `app/widgetbook/folders/sync.dart` (push sheet and island states); `app/widgetbook/folders/controls.dart:1743` (the clone close sheet use case).
- Design system: `components/controls/ConfirmDialog.prompt.md` (+ `.jsx`/`.d.ts` if a prop is added), `readme.md` (dated lines).

## Tasks & Acceptance

**Execution:**

- [x] baseline -- run `cargo make test-app test/features/sync test/features/projects test/features/home test/app test/features/window` before any change and note failing tests by name; no further test there may fail at the end.
- [x] `app/lib/src/features/window/app_windows.dart` + test -- `LeaveKind` (close, switch, quit), a leave guard list asked after every close guard with the kind, only when they all agreed; `mayClose({kind})`; class doc.
- [x] `app_window_coordinator.dart`, `app_exit_handler.dart`, `projects_module.dart` + tests -- pass close, quit and switch.
- [x] `project_session.dart` + test -- a reading asked while the open project syncs does not go to the worker (the run's end reads); so a switch asked for during a push or fetch reaches its question at once. Docs of `leaving` and `syncing`.
- [x] `sync_model.dart`, `push_sheet_model.dart` + tests -- leaving cancels the checks and the sheet's dry runs, no longer a fetch or a push; what runs for the leave sheet (kind, remotes, progress, end with outcome, retry); the leave's stop (each running one through its 14.68 stop, plus the stop toast for the window's push); the failure toast of the window's push while the leave watches it; `PushSheetModel.retry()` for the failed window push. Adapt the leaving tests that pinned the cancel.
- [x] `app/lib/src/features/sync/leave_sheet_model.dart` (new) + test -- the guard: `ask(LeaveKind)`, states, choices, project window to the front; registered in `ProjectScope` / `ProjectModule`, removed on dispose.
- [x] `app/lib/src/features/sync/leave_sheet.dart` (new; host + sheet) + widget test, wired in `project_graph_host.dart` -- the three states on ZsConfirmDialog; the widget tests tap and key the buttons (click, Space, ↩, Esc, VoiceOver tap) and read the sheet and what the guard answered.
- [x] `app/lib/l10n/app_en.arb` -- the texts, `flutter gen-l10n`.
- [x] a test that drives a real leaving path end to end (the coordinator's red button, or the app graph's `windows.requestClose(mainWindowKey)` in `zanshin_app_test.dart` / `project_graph_host_test.dart`) with a held `FakeRemoteSync` push and sees the sheet; Wait and Close closes after the push; ⌘Q (`answerExitRequest` with the real `mayClose`) with a running fetch asks once.
- [x] `app/widgetbook/folders/sync.dart` -- the leave sheet asking (push; push and fetch), waiting, failed.
- [x] design system -- `ConfirmDialog.prompt.md`: the sheet's three states; one dated line in `readme.md`.

**Acceptance Criteria:**

- R3: WHEN the user closes the project, switches or quits while a push or fetch they started runs, the system shall bring the project window to the front and show the leave sheet there, and nothing shall close, switch or quit before an answer.
- R3: WHILE the sheet asks or waits, Cancel and Esc shall remove the sheet and keep the project open with the operation running.
- R3: WHEN every watched operation has ended and none failed, the system shall go on leaving; WHEN one failed, the system shall show the failed state and leave only on Close Anyway.
- R3: WHEN the user picks Stop and …, the system shall stop each running operation as Story 14.68 does, leave its stop message in the project's notifications and leave once each has ended.
- R3: IF only a read-only check runs, THEN leaving shall show no sheet.
- R3: WHERE close guards exist, the system shall ask them first and ask the leave sheet only after they agreed.
- R3: WHILE the sheet is in any state, ↩ shall run its default button (Wait and … asking or waiting, Keep Open failed).

## Implementation Notes

**Decisions**

- `AppWindows.mayClose({kind})` asks the close guards, then the leave guards. `AppWindowCoordinator` keeps the bare `mayClose()`, because close is the default and the lint flags the explicit argument.
- `SyncModel.operations` lists the Push window's push, the push without the window and the fetch, each a `SyncOperation` (kind, remotes, progress, end with an optional `SyncFailure`). `stopOperation` and `retryOperation` run each through its own Stop or a new run. The window push's failure toast shows only while the leave sheet watches it (`SyncOperation.watched`), since the window shows the failure itself.
- The leaving signal (`ProjectSession.leaving`) now cancels only the checks and the open sheet's dry runs (`PushSheetModel.cancelDryRuns()`); a fetch or push runs on.
- The window push's Retry is `PushSheetModel.replanFailed()` (see the change log).
- `LeaveSheetModel` lives in `ProjectScope`, provided by `ProjectModule`. It is disposed before the `SyncModel`.
- `LeaveSheetHost` shows its `OverlayPortal` at each open, so the sheet paints above a menu opened earlier. A change while the widget builds is deferred to a post-frame callback, because `OverlayPortal` refuses show and hide during a build.

**Files touched**

- App: `app_windows.dart`, `app_exit_handler.dart`, `projects_module.dart`, `project_session.dart`, `sync_model.dart`, `push_sheet_model.dart`, `project_scope.dart`, `project_graph_host.dart`, the new `leave_sheet_model.dart`, `leave_sheet.dart` and `leave_sheet_host.dart`, `app_en.arb` with its generated files, `main.inject.dart`, and `test_component.inject.dart`.
- zanshin_ui: `zs_sheet.dart`, which refocuses on a new `initialFocus`.
- Catalogue: `widgetbook/folders/sync.dart`.
- DS: `ConfirmDialog.prompt.md` and `readme.md`.
- Tests: `app_windows_test.dart`, `app_exit_handler_test.dart`, `zanshin_app_test.dart`, `app_window_coordinator_test.dart`, `project_session_test.dart`, `sync_model_test.dart`, `sync_island_test.dart`, `home_page_test.dart`, `zs_confirm_dialog_test.dart`, and the new `leave_sheet_model_test.dart` and `leave_sheet_host_test.dart`.

**Surprises**

- `ZsSheet` kept the focus of the asking state when the sheet turned failed, so ↩ ran the wrong button. Fixed in zanshin_ui.
- In `home_page_test.dart`, a switch from the capsule menu during a fetch: a tap on Stop and Switch in the first frames after the sheet appeared did nothing. The test now waits 400 ms for the sheet's entrance and the menu's exit.

**Review fixes (2026-12-09)**

- `ProjectSession.syncing`: the reading after a sync is now bound to the project that synced. A switch whose question waited for the sync to end holds the serial queue's turn, so the reading runs after it; when that project is no longer open by then, it gets its earlier state back. The read itself moved into `_readOpen()`, shared with `refresh()`.
- `LeaveSheetModel`:
  - It watches an operation that starts while the sheet shows (from the Push window). After a failure the sheet asks about it again; after Stop it is stopped too.
  - When the sheet settles, `watched` is reset, so after Cancel or Keep Open a later failure of the window's push stays in the window.
- `LeaveSheetHost`: the portal also catches up after the first frame, so a host that mounts while the sheet already shows opens it.
- `SyncModel` docs: a fetch or push is cancelled by `dispose` only, no longer by leaving.

**Follow-up review fixes (2026-12-09)**

- `LeaveSheetModel.ask`: a second leave while the sheet shows still answers false, and now brings the project window to the front, so a switch picked in the Projects window shows why nothing happened.
- `PushSheetModel.replanFailed`: a push that jj recorded in part reports through `onPushed` (its push toast, with Undo) before the Retry's plan replaces it, as the window's Done would.
- Tests added for behaviour that had no witness: Cancel and Esc while the sheet waits, a host handed the next project's sheet, a push without the window that throws a non-jj error, closing the Push window before its Retry pushes, and a retried window push that fails again.

**Residual risks**

- The check with the real app and a slow remote was not run.
- The sheet belongs to the project's scope. On a switch, its exit animation is cut short when the scope is disposed, and a pending ask answers "leave".
- A push and a fetch cannot run together through `SyncModel` today. The two-operation state is covered only by the view and the catalogue.
- The coordinator's end-to-end tests use the real models without the widgets. The widget path is covered by the host tests.

## Plan Change Log

- 2026-12-09: the window push's retry is `PushSheetModel.replanFailed()`, not `retry()`. It leaves the done or error state, plans again and waits for the check, then answers `canPush`. `SyncModel.retryOperation` pushes when that answer is true; the leave sheet stays failed when it is false.
- 2026-12-09: the sheet's host is `app/lib/src/features/sync/leave_sheet_host.dart`, apart from the view `leave_sheet.dart`. The host shows its overlay at each open, so the sheet paints above a menu opened before it.
- 2026-12-09: `packages/zanshin_ui/lib/src/materials/zs_sheet.dart` refocuses when `initialFocus` changes while the sheet shows. Without it, the asking state's focus on Wait stays when the sheet turns failed, and ↩ would not reach Keep Open. Test: `zs_confirm_dialog_test.dart`.

## Review Triage Log

### 2026-12-09 — Review pass

- verdicts: 40 findings — high 0, medium 11, low 16, false 11, maybe-false 2
- findings:
  - `[medium]` `[patch]` Blind: Wait/Stop and Switch left the old project's registry status on syncing (the sync-end reading ran against the new project) — fixed: the reading is bound to the synced project and restores its earlier state when it is no longer open; test in `project_session_test.dart`.
  - `[medium]` `[patch]` Blind: operations started after `ask` (from the Push window) were not watched, so leaving cancelled them silently — fixed: `_changed` takes in every running operation; test added.
  - `[low]` `[reject]` Blind: a Push window push that finds `git.push` changed outside the app (`_goesElsewhere`) only reloads and counts as a success — real but needs the config changed between plan and push; the fix adds a new outcome branch.
  - `[low]` `[reject]` Blind: Retry that cannot run anything gives no feedback — the sheet stays failed with its reason and Close Anyway / Keep Open; a message needs new state and copy for a rare case.
  - `[low]` `[patch]` Blind: `SyncOperation.watched` never reset after Cancel / Keep Open, so a later window-push failure toasts twice — fixed: reset on settle; test added.
  - `[false]` `[reject]` Blind: the several-operations path is unreachable speculative code — ticket criterion 8 asks for one sheet naming every running push and fetch; the code serves that criterion.
  - `[medium]` `[patch]` Blind: `_LeavePortal` did not catch up when it mounted while the model already showed, so the leave could hang on an invisible sheet — fixed: a first-frame catch-up; host test added.
  - `[false]` `[reject]` Blind: the default button is inert while waiting — the ticket's criterion 10 keeps ↩ on Wait while waiting; a press does nothing more, by design.
  - `[false]` `[reject]` Blind: `refreshed()` reports a stale result during a sync — `refreshed()` has no caller in `app/lib` (tests only), so no Reload reaches it.
  - `[low]` `[patch]` Blind: the rewritten `syncing` doc kept a story reference — fixed: removed.
  - `[low]` `[patch]` Blind: docs of `_fetchFailed`, `_pushNowEnded`, `_cancelled` still described leaving cancelling — fixed: they now name dispose only.
  - `[low]` `[reject]` Blind: `replanFailed` clears the Push window's failure — the window shows its new plan, the leave sheet keeps the failure; keeping both needs extra state for a rare path.
  - `[low]` `[patch]` Blind: test gaps (host `follow`, too-late stop, status after Wait and Switch, home-page cancel-too-late) — added the too-late stop and the status-after-switch tests; the host handover stays covered by `home_page_test`'s switch during a fetch.
  - `[low]` `[reject]` Blind: progress bar named "Progress"; hard-coded 400 ms in tests — the sheet's body names the operation next to the bar; the test wait is local to two tests.
  - `[false]` `[reject]` Edge: Retry with a failed push and a failed fetch drops the fetch — a push and a fetch cannot both run (`_canFetch` refuses while pushing, `_pushNowDeclined` while fetching), so two failures cannot coexist.
  - `[false]` `[reject]` Edge: Retry with a failed window push and a failed fetch never pushes — same reason: at most one operation runs.
  - `[maybe-false]` `[reject]` Edge: another replan supersedes `replanFailed`'s and Retry reads `canPush` while loading — would need a graph change in the Retry window; if true the sheet stays failed and Retry works on a second press (low).
  - `[low]` `[reject]` Edge: Retry of a failed `pushNow` while the Push window is open only fronts the window — needs the user to open the Push window while the sheet shows; fixing adds a route.
  - `[medium]` `[patch]` Edge: operations started after the snapshot are not watched — same entry as the Blind finding; fixed by the take-in.
  - `[low]` `[patch]` Edge: `watched` stays true after Cancel — same entry as the Blind finding; fixed.
  - `[medium]` `[patch]` Edge: `_LeavePortal` constructor does not sync its state — same entry as the Blind finding; fixed.
  - `[maybe-false]` `[defer]` Edge: a refused leave leaves the Push window's dry run cancelled and Push disabled — the cancel on leaving was there before this change; settle by refusing a switch with the Push window open and reading `canPush`.
  - `[false]` `[reject]` Edge: "Pushing to ." with empty remotes — an empty `chosen` makes the sheet `empty`, so Push cannot run; fetch and push need loaded remotes.
  - `[false]` `[reject]` Edge: `refreshed()` stale during a sync — no production caller.
  - `[false]` `[reject]` Edge claim: the sheet settles without an answer when the operation succeeds while asking — ticket criterion 5 (decision 2026-12-09) says exactly that.
  - `[false]` `[reject]` Edge claim: Retry drops a failed op and leaves without Close Anyway — needs two failed operations at once, which cannot happen.
  - `[low]` `[reject]` Edge claim: Stop on a window-push Retry that has not started leaves no stop toast — nothing ran, so there is no stop to report.
  - `[medium]` `[patch]` Verification gap: no test that `ask` brings the project window to the front — added in `app_window_coordinator_test.dart` (minimised main window).
  - `[medium]` `[patch]` Verification gap: Stop after Wait with a too-late cancel and a failure — added in `leave_sheet_model_test.dart`.
  - `[medium]` `[patch]` Verification gap: a thrown push refusal (with and without the window) — added in `leave_sheet_model_test.dart`.
  - `[medium]` `[patch]` Verification gap: the push wording of the sheet — added a host test (asking, waiting, ↩ while waiting).
  - `[false]` `[reject]` Verification gap (other): criterion 8 cannot happen today — the ticket requires it; noted under residual risks.
  - `[medium]` `[patch]` Intent: raising the project window untested — same as the verification gap; test added.
  - `[low]` `[reject]` Intent: a switch from the Projects window is not exercised — it goes through the same `mayLeave` → `mayClose(kind: switchProject)` path, tested in `zanshin_app_test` plus the raise test.
  - `[medium]` `[patch]` Intent: push copy only in the catalogue — same as the verification gap; host test added.
  - `[low]` `[patch]` Intent: waiting buttons and ↩ while waiting untested — covered by the new push host test.
  - `[low]` `[reject]` Intent: the window push's Retry re-plans rather than repeating the identical request — the window's plan can be stale after a failure; logged in the Plan Change Log.
  - `[false]` `[reject]` Intent: criterion 8 only in Widgetbook — unreachable today, see above.
  - `[low]` `[reject]` Intent: Reload's check not tested on its own — it goes through the same `_cancelChecks` as the poll, which is tested.
  - `[low]` `[reject]` Intent: no Marionette check in the real app with a slow remote — listed under residual risks.

### 2026-12-09 — Review pass (follow-up; lenses plus the dispatch's witness audit)

- verdicts: 48 findings — high 0, medium 1, low 31, false 12, maybe-false 4
- findings:
  - `[low]` `[reject]` Intent: no single test goes from the red button or ⌘W through the visible sheet to a tap — the coordinator tests run the real models, the host tests the real widgets; listed under residual risks.
  - `[low]` `[reject]` Intent: a switch from the Projects window is not exercised — carried: same claim as the first pass's row; it goes through the same `mayClose(kind: switchProject)` path.
  - `[low]` `[reject]` Intent: Settings first is tested only with abstract guards — Settings' guard is a plain close guard; the order is pinned in `app_windows_test.dart` (witness re-run in this pass).
  - `[false]` `[reject]` Intent: "the check stops as today" vs the guard test where the check runs on — close and switch still stop it through the leaving signal (`sync_model_test.dart`, group leaving); quit fired no leaving signal before either; the guard itself must not stop it.
  - `[low]` `[reject]` Intent: the fetch's failure toast and its stop toast after Stop and … are not asserted in the leave tests — both go through the unchanged `_fetchFailedEntry` and `stopFetch`, pinned by their own tests; the leave tests pin that `stopFetch` runs.
  - `[low]` `[reject]` Intent: Esc on the failed sheet is tested only while asking — one `onCancel` serves every state; ↩ and Space are tested on the failed sheet.
  - `[low]` `[reject]` Intent: the window push's Retry re-plans instead of resending the identical request — carried: same claim as the first pass's row.
  - `[maybe-false]` `[defer]` Intent: a refused switch has cancelled the Push window's dry runs — carried: the first pass's deferred item; not deferred again.
  - `[false]` `[reject]` Intent: several adapted `home_page_test` tests close through `session.closeProject()` and skip the sheet — they test dispose's cancel, which still exists; the sheet has its own tests.
  - `[low]` `[reject]` Intent: no check with the real app — carried: same claim as the first pass's row.
  - `[medium]` `[patch]` Verification gap: Cancel and Esc while the sheet waits have no test — added "Esc and Cancel while it waits keep the project open; the fetch runs on" in `leave_sheet_host_test.dart`; red with `busy` set while waiting.
  - `[low]` `[reject]` Blind: Reload during a push or fetch reports a stale result, and the first pass's "`refreshed()` has no production caller" was wrong — `project_scope.dart` passes `session.refreshed` to `SyncModel.reload`, and `_readOpen` skips the read while the project syncs, so Reload answers the last read's outcome; the sync's end reads anyway, the stale answer matters only when that last read failed, and the fix needs a new "skipped" outcome. This corrects the evidence of the two first-pass `false` rows.
  - `[low]` `[reject]` Blind: a fetch started from the Push window while the sheet shows a push failure replaces that failure, and Wait and Close then leaves — the user answers a fresh question about the fetch they started; keeping the failure needs failures kept across the take-in, a view that hides ended ones and a Retry over mixed lists.
  - `[low]` `[reject]` Blind: Settings' Discard drops the edits even when the leave sheet is then cancelled — the intent fixes the order (close guards first, matrix row "Settings has edits and a push runs").
  - `[maybe-false]` `[defer]` Blind: a refused leave leaves the Push window's dry run cancelled, now a routine path — carried: the first pass's deferred item; not deferred again.
  - `[low]` `[reject]` Blind: a clone asks the leave sheet before it starts — the first ask before the clone was there for the close guards; with a push running it asks the same question, and Wait holds the clone until the push ends.
  - `[low]` `[patch]` Blind: a second leave while the sheet shows is refused with nothing visible — `ask` now brings the project window to the front before it refuses; test extended in `app_window_coordinator_test.dart`.
  - `[low]` `[reject]` Blind: `_cancelled` after dispose still reads through `_refresh` — the helper is unchanged; one extra read of the next project, no wrong state.
  - `[low]` `[reject]` Blind: the progress bar's accessible name is "Progress" — carried: same claim as the first pass's row.
  - `[false]` `[reject]` Blind: ICU selects fall through to `other` for quit and fetch — every value of today's enums renders its own text; a renamed value is a future change with its own tests.
  - `[false]` `[reject]` Blind: the failed body does not say which reason belongs to which of two operations — two failures cannot coexist (a push and a fetch cannot run together).
  - `[low]` `[reject]` Blind: Design Notes › Retry named `PushSheetModel.retry()` — a plan-only flaw; the code follows the change log. The Design Notes line was corrected anyway.
  - `[low]` `[reject]` Blind: `SyncOperation.watched` is a public flag written by two classes — a refactor; the reset bug it caused is fixed and tested.
  - `[low]` `[patch]` Witness: the `app_windows_test` order tests were witnessed only by "did not compile" — re-run with the leave guards asked first: Actual `['leave quit', 'close']`; recorded under the verification notes.
  - `[low]` `[reject]` Witness: the `app_exit_handler_test` quit test says "after the close guards" but registers none — it is listed for the kind only; the order is pinned in `app_windows_test.dart`.
  - `[false]` `[reject]` Witness: the second run of "with only a check of the remotes running…" is a made-up mutation — the first run witnesses the change; the second is extra evidence.
  - `[false]` `[reject]` Witness: the phase check in `wait()` has no witness — without it, Wait while waiting keeps waiting and the failed state has no Wait button; nothing observable changes.
  - `[low]` `[patch]` Witness: a non-jj error from a push without the window ending its operation with a failure had no test — added in `leave_sheet_model_test.dart`; red without the failure in `on Object catch`.
  - `[low]` `[patch]` Witness: `pushSheetClosed` ending a Retry's operation had no test — added "closing the Push window before its Retry pushes…"; red without the end.
  - `[low]` `[patch]` Witness: `_LeavePortal.follow` had no test (the first pass's row said `home_page_test` covered it; it answers only the first project's sheet) — added "a host handed the next project's leave sheet shows that one"; red with `follow` doing nothing.
  - `[low]` `[reject]` Witness: `_takeInStarted`'s stop and append branches have no test — the stop branch cannot run (while Stop waits, a push or fetch runs and blocks a new one); the append branch only during a Retry's re-plan.
  - `[low]` `[patch]` Witness: `watched = true` on a Retry's runs had no test — added "a Retry of the Push window's push that fails again…"; red without it (`times` 1 instead of 2).
  - `[low]` `[reject]` Witness: the window push's progress in the sheet has no test — cosmetic; the end of that push is pinned.
  - `[low]` `[reject]` Witness: the several-operations view and the `?? pushRemotes` default are catalogue-only — several operations cannot run together; the default only changes the remote named in the text.
  - `[false]` `[reject]` Edge: a fetch that starts while Stop waits is not stopped (`_fetch` still null) — cannot happen: while Stop waits a push or fetch still runs, and `_canFetch` refuses a fetch then.
  - `[false]` `[reject]` Edge: a `pushNow` that starts while Stop waits is not stopped — `pushNow` comes from the project window under the sheet, or from Retry in the failed state only.
  - `[false]` `[reject]` Edge: a Retry with several failures drops the ones it cannot retry — carried: two failures cannot coexist.
  - `[low]` `[reject]` Edge: an operation started in the failed state drops the earlier failure — same as the Blind row above.
  - `[low]` `[reject]` Edge: closing the Push window during a Retry's re-plan ends it without a failure and the leave goes — the user closed the window and so dropped that push; now pinned by the new test.
  - `[low]` `[reject]` Edge: a fetch that throws a non-jj error ends without a failure — such an error is a bug and still surfaces; the fix adds a catch branch.
  - `[low]` `[patch]` Edge: Retry after a push that jj recorded in part drops that push's toast and Undo (`replanFailed` clears `_result`) — `replanFailed` now reports it through `onPushed` first; test added, red before the fix.
  - `[maybe-false]` `[reject]` Edge: `_replan` or the dry run throwing leaves the Retry's operation open forever — would need a throw past the sheet's own error handling; if true low: Cancel and Stop still work, and Stop ends a Retry that has not pushed.
  - `[false]` `[reject]` Edge: the sheet counts ended operations among several — only one operation runs at a time.
  - `[maybe-false]` `[reject]` Edge: `closed()` after dispose notifies a disposed model — needs the exit to end in the frame after the scope's dispose, before the host rebuilds; if true low (a debug assertion only).
  - `[low]` `[reject]` Edge: Reload reports an old `_refreshFailed` during a sync — same as the Blind row above.
  - `[false]` `[reject]` Edge claim: "after Stop it stops too" does not hold for a fetch or `pushNow` — the case cannot happen, see the first two Edge rows.
  - `[low]` `[reject]` Edge claim: several paths leave after a failure without Close Anyway — its parts are the rows above (partial Retry false; started operation, closed window, non-jj fetch error low and rejected).
  - `[false]` `[reject]` Edge claim: the sheet settles without an answer once every operation succeeded — carried: ticket criterion 5 says exactly that.

## Design Notes

**Guard order.** `AppWindows.mayClose({LeaveKind kind = LeaveKind.close})` asks the close guards, then each leave guard (`Future<bool> Function(LeaveKind)`). A second ask while a sheet asks (⌘Q over the close sheet) answers false and leaves the shown sheet alone. Dispose of the guard answers a pending ask true: the project it guarded is gone.

**What is watched.** At ask time: the Push window's push (sheet phase pushing; remotes `chosen`), the push without the window (its request's remotes, else the default push remotes), the fetch (its remotes, else the default fetch remotes). At most one push and one fetch. Each ends as: success (also a stop made elsewhere, a cancel), or failed (a non-cancel failure, or a refusal before the network) with git's reason (`failure.message` + hint, or the error's context + hints) and whether jj recorded it. The sheet leaves the asking/waiting state once all watched ones ended: none failed → answer true; else the failed state. A recorded partial push is a failure; its sheet omits "jj recorded nothing."

**Words** (ARB, ICU where counts or the verb vary; remotes joined with `toastListText`):

- Titles: "Close while the push runs?", "Switch while the fetch runs?", "Quit while 2 operations run?". Failed: "The push failed. Close anyway?", "The fetch failed. Switch anyway?", "2 operations failed. Quit anyway?".
- Body asking: "Pushing to origin. A stopped push may already have reached it." ("them" for several remotes), "Fetching from origin."; with both, one line each, push first.
- Waiting: "Waiting for the push to origin…", "Waiting for the fetch from origin…", "Waiting for 2 operations…", over a `ZsProgressBar` (the one operation's progress; indeterminate for two or unknown). Failed body: git's reason in mono, then "jj recorded nothing." when nothing was recorded.
- Buttons asking and waiting (tone standard): Cancel · "Stop and Close" (secondary) · "Wait and Close" (confirm: default, focused; in waiting a press does nothing more). Failed (tone destructive): "Keep Open" (cancel label: default, ↩ and Esc) · "Retry" (secondary) · "Close Anyway" (confirm). Verbs follow: Switch, Quit.

**Retry** runs the failed ones again: the fetch with the same remotes, the push without the window with the same request, the window's push through `PushSheetModel.replanFailed()` and then its push (it leaves the done or error state and plans again; false when Push cannot run, and then the sheet stays failed). Back to waiting.

**Leaving signal.** `ProjectSession.leaving` still fires before a switch or close waits its turn; `SyncModel` now cancels only the checks and the open sheet's dry runs on it. Dispose still cancels everything. With no reading sent to the worker while the project syncs, the switch's question is not held behind the push.

## Verification

**Commands:**

- `cargo make test-app test/features/sync test/features/projects test/features/home test/features/window test/app test/widgetbook test/l10n test/architecture` -- expected: green, but for failures the baseline already had
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `dart format --set-exit-if-changed` over `app/lib`, `app/test`, `app/widgetbook` -- expected: unchanged

**Manual checks:**

- The catalogue (`flutter run -d macos -t widgetbook/main.dart` from `app/`, Marionette `zanshinCatalogue.open`): the leave sheet's states, compared with the DS ConfirmDialog card. Best effort: the running app with a push to a slow remote, close the project, see the sheet.

### Verification notes

Checks (2026-12-09):

- Baseline before any change: `cargo make test-app test/features/sync test/features/projects test/features/home test/app test/features/window`. Result: +999, all passed.
- `cargo make test-app test/features/sync test/features/projects test/features/home test/features/window test/app test/widgetbook test/l10n test/architecture`. Result: +1662, all passed.
- The rest of the app suite: `cargo make test-app test/features/bookmarks test/features/graph test/features/notifications test/features/settings test/features/shell test/features/undo_timeline test/conformance` plus the four top-level guard tests. Result: +2451, all passed.
- `cargo make --allow-private test-dart-analyze`. Result: 0 findings.
- `dart format --set-exit-if-changed lib test widgetbook` (from `app/`). Result: 429 files, 0 changed.
- zanshin_ui: `cargo make --allow-private test-ui-analyze` gave 0 findings. `flutter test` in `packages/zanshin_ui` gave 634 passed.
- Catalogue (manual): ran `flutter run -d macos -t widgetbook/main.dart` and opened Sync › Leave sheet with Marionette `zanshinCatalogue.open`. Checked all four use cases against the DS ConfirmDialog card:
  - Asking about a push: three buttons, Wait and Close gold and focused.
  - A push and a fetch: "Close while 2 operations run?", one line per operation, the push first.
  - Waiting: the body over the progress bar.
  - Failed: git's reason in mono, "jj recorded nothing.", Keep Open focused, Close Anyway red.

  A first `open` sometimes left the Widgetbook welcome page; a second call opened the use case. The catalogue was stopped afterwards. The best-effort check with the real app and a slow remote was not run.
- Adapted tests that pinned the old cancel-on-leaving:
  - `sync_model_test.dart`, group leaving.
  - `sync_island_test.dart`, "a fetch the stop came too late for shows its result" (its second half).
  - `home_page_test.dart`: the switch and close tests now answer the leave sheet. "a switch that does not happen…" now expects the fetch's result toast.

Witnesses (each test seen failing without its change):

- `app_windows_test.dart`, the leave guard tests (order after close guards, kind, `raise`). Without `LeaveKind`/`addLeaveGuard` they did not compile.
- `app_exit_handler_test.dart`, "⌘Q asks the leave guards as a quit…". Actual `[LeaveKind.close]`, expected quit.
- `zanshin_app_test.dart`, "a switch away from the open project asks the leave guards as a switch". Actual close, expected switchProject.
- `project_session_test.dart`, "a reading asked while the project syncs waits for the sync to end…". `asked`: Expected 1, Actual 0.
- The old `_cancelRunning` put back as the leaving listener made three tests fail:
  - `sync_model_test.dart`, "stops the poll; a fetch and a pushNow run on to their result".
  - `sync_model_test.dart`, "stops the open sheet's dry runs; its push runs on".
  - `sync_island_test.dart`, "a fetch the stop came too late for shows its result".
- `leave_sheet_model_test.dart`: with `ask` always answering true, five tests failed (every test but "with nothing running…" and "dispose lets a pending leave go…").
- `leave_sheet_host_test.dart`: with `onWait: model.stop`, the four "… on Wait and Close waits" tests (click, Space, ↩, VoiceOver tap) failed.
- `leave_sheet_host_test.dart`, "a failure shows git's reason; Keep Open has the focus…". Without the ZsSheet refocus: `hasPrimaryFocus` Expected true, Actual false.
- `zs_confirm_dialog_test.dart`, "a standard question that turns destructive while it shows moves the focus to Cancel". Red without the ZsSheet change.
- `app_window_coordinator_test.dart`: with the leave guards skipped in `mayClose` (`.take(0)`), three tests failed:
  - The red-button kind test.
  - "the red button asks the leave sheet; Wait and Close closes the project once the push ended".
  - "⌘Q with a fetch running asks once; a second ⌘Q leaves the shown sheet alone".

Matrix rows added after the test audit (2026-12-09). Each test below was seen failing with its change taken back:

- `leave_sheet_model_test.dart`, "an operation that succeeds while the sheet asks lets the leave go and the sheet plays its exit". Without the settle while asking (`_changed` settling only outside `asking`): Expected true, Actual null.
- `leave_sheet_model_test.dart`, "with only a check of the remotes running, a leave goes at once, no sheet shows and the check runs on". Two runs:
  - With a running check counted in `operations`: Expected true, Actual null.
  - With `operations` cancelling the check: Expected not contains 'cancel changes origin', Actual ['changes origin', 'cancel changes origin'].
- `leave_sheet_model_test.dart`, "the Push window's push failing while the sheet waits turns it to the failure, in the notifications too". Without the watched failure toast in `_followSheetPush`: Expected [ShellToastKind.syncPushFailed], Actual [].
- `leave_sheet_model_test.dart`, "a push without the window that fails turns the sheet to its failure, recorded by jj or not". With `_pushNowEnded` answering no failure: Expected LeavePhase.failed, Actual LeavePhase.waiting.
- `leave_sheet_host_test.dart`, 'a push that jj recorded although it failed shows its reason without "jj recorded nothing."'. With the line shown always: Expected no matching candidates, Actual found 1 "jj recorded nothing.".
- `leave_sheet_model_test.dart`, "Stop stops the Push window's push as the window's Stop does, with its stop note, then the leave goes" and "Stop stops the push without the window as its own Stop does, with its stop note, then the leave goes". Without `stopOperation` in `LeaveSheetModel.stop`, both failed: Expected length 1 of the 'cancel jj git push' entries, Actual [].
- `leave_sheet_model_test.dart`, "Retry pushes the push without the window again with the same request". Without the request branch in `retryOperation`: Expected ['jj git push --remote origin --bookmark feat'], Actual [].
- `leave_sheet_model_test.dart`, "Retry plans the Push window's push again and pushes; it stays failed when nothing can push". With `_pushAgain` skipping `replanFailed` and the push: Expected LeavePhase.waiting, Actual LeavePhase.failed (the Retry ended at once and pushed nothing).

Review fixes and gaps (2026-12-09). Each test below was seen failing with its change taken back:

- `project_session_test.dart`, "a switch that waited for the sync to end leaves the earlier project off syncing". Without the reading bound to the synced project: Expected ProjectStatus.ahead, Actual ProjectStatus.syncing.
- `leave_sheet_model_test.dart`, "an operation that starts while the sheet shows is watched too: the sheet asks about it again". Without the take-in in `_changed`: Expected LeavePhase.asking, Actual LeavePhase.failed.
- `leave_sheet_model_test.dart`, "after Cancel the Push window's push is no longer watched: its failure stays in the window". Without the reset in `_settle`: Expected empty, Actual [ShellToastKind.syncPushFailed].
- `leave_sheet_host_test.dart`, "a host that mounts while the sheet already asks shows it". Without the first-frame catch-up: Expected exactly one "Close while the fetch runs?", Actual found 0.
- `app_window_coordinator_test.dart`, "a switch with a push running brings a minimised project window back to show the sheet". Without `raise` in `ask`: Expected (isMinimized, isActivated) (false, true), Actual (true, false).
- `leave_sheet_model_test.dart`, "Stop after Wait leaves even when the operation, too late to stop, still fails". Without the `_stopping` check in `_changed`: Expected not LeavePhase.failed, Actual LeavePhase.failed.
- `leave_sheet_model_test.dart`, "a push that jj refuses turns the sheet to its failure, with or without the Push window". Two runs, both Expected LeavePhase.failed, Actual LeavePhase.waiting:
  - Without the failure from `pushNow`'s `ZanshinFfiException`.
  - Without the window's `pushError` in `_followSheetPush` (the second half).
- `leave_sheet_host_test.dart`, "it asks about a running push and waits for it; ↩ while it waits changes nothing". Two runs:
  - With the waiting body taken back: Expected one "Waiting for the push to origin…", Actual found 0.
  - With ↩ running Stop while waiting: Expected the log not to contain a 'cancel…' entry, Actual it did.

Checks after the review fixes (2026-12-09):

- `cargo make test-app test/features/projects/project_session_test.dart test/features/sync/leave_sheet_model_test.dart test/features/sync/leave_sheet_host_test.dart test/app/app_window_coordinator_test.dart test/features/sync/sync_model_test.dart`: +214, all passed.
- `cargo make --allow-private test-dart-analyze`: 0 findings.
- `dart format --set-exit-if-changed lib test widgetbook` (app): 0 changed.

Checks after these tests (2026-12-09):

- `cargo make test-app test/features/sync`: +375, all passed.
- After the analyzer fixes, `cargo make test-app test/features/sync/leave_sheet_model_test.dart test/features/sync/leave_sheet_host_test.dart`: +28, all passed.
- `cargo make --allow-private test-dart-analyze`: 0 findings.
- `cargo make --allow-private test-ui-analyze`: 0 findings. The `zs_sheet.dart` change in this round is the doc reflow only.
- `dart format --set-exit-if-changed`: app (lib, test, widgetbook) 429 files, 0 changed; zanshin_ui (lib, test) 147 files, 0 changed.

Final checks on the patched tree (2026-12-09):

- `cargo make test-app test/features/sync test/features/projects test/features/home test/features/window test/app test/widgetbook test/l10n test/architecture`: +1679, all passed.
- `cargo make test-app test/features/bookmarks test/features/graph test/features/notifications test/features/settings test/features/shell test/features/undo_timeline test/conformance`: +2427, all passed.
- `cargo make --allow-private test-dart-analyze` and `test-ui-analyze`: 0 findings each.
- `dart format --set-exit-if-changed`: app 429 files, zanshin_ui 147 files, 0 changed.

Follow-up review pass (2026-12-09): witnesses. Each test below was seen failing; the two code fixes were written after their tests ran red, the others had their change taken back for one run (all six take-backs in one run of `leave_sheet_model_test.dart`, `leave_sheet_host_test.dart` and `app_windows_test.dart`; exactly these six tests failed):

- `app_window_coordinator_test.dart`, "a switch with a push running brings a minimised project window back to show the sheet" (second half: a second switch while the sheet shows). Before the raise in `ask`'s refusal: `main.isMinimized` Expected false, Actual true.
- `leave_sheet_model_test.dart`, "a Retry after a push that jj recorded in part reports that push, as the window's Done would". Before the `onPushed` call in `replanFailed`: Actual `[null, ShellToastKind.syncPushFailed]`, one push toast short.
- `leave_sheet_host_test.dart`, "Esc and Cancel while it waits keep the project open; the fetch runs on". With `busy: phase == LeavePhase.waiting` on the asking/waiting dialog: Expected false, Actual null.
- `leave_sheet_host_test.dart`, "a host handed the next project's leave sheet shows that one". With `_LeavePortal.follow` doing nothing: Expected exactly one "Close while the fetch runs?", Actual found 0.
- `leave_sheet_model_test.dart`, "a push without the window that throws something other than a jj error turns the sheet to its failure". Without the failure in `pushNow`'s `on Object catch`: Expected LeavePhase.failed, Actual LeavePhase.waiting.
- `leave_sheet_model_test.dart`, "closing the Push window before its Retry pushes ends that Retry: nothing pushes and the leave goes". Without the end of the Retry's operation in `pushSheetClosed`: Expected true, Actual null.
- `leave_sheet_model_test.dart`, "a Retry of the Push window's push that fails again shows that failure in the notifications too". Without `watched = true` in `retry()`: `times` Expected 2, Actual 1.
- `app_windows_test.dart`, "the leave guards are asked with the kind of leaving, after every close guard and only when they agreed" (replaces the "did not compile" witness above). With the leave guards asked before the close guards: Expected `['close']`, Actual `['leave quit', 'close']`.

Checks of the follow-up pass (2026-12-09):

- `cargo make test-app test/features/sync/leave_sheet_model_test.dart test/features/sync/leave_sheet_host_test.dart test/app/app_window_coordinator_test.dart`: before the two code fixes 3 failed (the raise, the partial push, and the retried failure test, whose first expectation was wrong and was corrected: `ShellToasts` folds a repeat of one kind into `times`); after them +71, all passed.
- The witness run with six changes taken back (see above): exactly the six tests failed; the changes were put back.
- `cargo make test-app test/features/sync test/features/projects test/features/home test/features/window test/app test/widgetbook test/l10n test/architecture`: +1685, all passed.
- `cargo make --allow-private test-dart-analyze`: 0 findings.
- `dart format --set-exit-if-changed lib test widgetbook` (app): 429 files, 0 changed.
- zanshin_ui was not touched in this pass.

## Auto Run Result

Status: built

**Summary.** Closing the project, switching or quitting while a push or fetch runs now asks in a sheet on the project window (ZsConfirmDialog: asking, waiting, failed): wait, stop, or keep the project open. Leaving no longer cancels a push or fetch; only the read-only checks and the Push window's dry runs. A failure while waiting keeps the project open with git's reason; Retry runs it again, Close Anyway leaves. Close guards are asked first; the leave guards get the kind (close, switch, quit).

**Files changed**

- `app/lib/src/features/window/app_windows.dart`: `LeaveKind`, leave guards after close guards, `mayClose({kind})`, `raise`.
- `app/lib/src/app/app_exit_handler.dart`, `app/lib/src/features/projects/projects_module.dart`: pass quit and switch.
- `app/lib/src/features/projects/project_session.dart`: no reading while the project syncs; the sync-end reading bound to the synced project.
- `app/lib/src/features/sync/sync_model.dart`, `push_sheet_model.dart`: `SyncOperation`, `operations`, `stopOperation`, `retryOperation`, `replanFailed`, `cancelDryRuns`; leaving cancels only checks.
- `app/lib/src/features/sync/leave_sheet_model.dart`, `leave_sheet.dart`, `leave_sheet_host.dart` (new): the guard, the sheet and its overlay host.
- `app/lib/src/features/home/project_scope.dart`, `project_graph_host.dart`: wiring; `main.inject.dart`, `test_component.inject.dart` regenerated.
- `app/lib/l10n/app_en.arb` + generated l10n: the sheet's texts.
- `packages/zanshin_ui/lib/src/materials/zs_sheet.dart`: refocus on a new `initialFocus`.
- `app/widgetbook/folders/sync.dart`: Leave sheet use cases.
- Design system: `ConfirmDialog.prompt.md` (three states), `readme.md` dated line.
- Tests: new `leave_sheet_model_test.dart`, `leave_sheet_host_test.dart`; updates in window, app, home, projects, sync and zanshin_ui tests.

**Review findings.** 40 findings: patches applied for 11 medium and 6 low entries (sync-end status, late operations, `watched` reset, host catch-up, docs, story reference, five test gaps); 1 deferred (dry run cancelled after a refused leave, pre-existing, unverified); rejected: 11 false (refuted in the triage log) and the remaining low or maybe-false findings with their reasons in the triage log.

**Follow-up review pass (2026-12-09).** Four lenses plus a witness audit (the dispatch's question: does every witness's test fail on its change, and has every change of behaviour a witness?). 48 findings: high 0, medium 1, low 31, false 12, maybe-false 4.

- Patched: 1 medium (no test of Cancel and Esc while the sheet waits) and 7 low entries:
  - Two code fixes: a refused second leave brings the project window to the front, and a Retry after a push that jj recorded in part reports that push first.
  - Four tests for behaviour that had no witness: a non-jj push error, the Push window closed during a Retry, the host handed the next project's sheet, and a retried window push that fails again.
  - One witness re-run with a real take-back: `app_windows_test`'s order.
- Files: `app/lib/src/features/sync/leave_sheet_model.dart` (raise on a refused ask), `app/lib/src/features/sync/push_sheet_model.dart` (`replanFailed` reports a recorded partial push), and tests in `leave_sheet_model_test.dart`, `leave_sheet_host_test.dart` and `app_window_coordinator_test.dart`.
- Deferred: nothing new. The first pass's dry-run deferral was raised again by two lenses and carried.
- Rejected: 12 false and the remaining low and maybe-false findings, each with its reason in the triage log. One correction to the first pass: `ProjectSession.refreshed()` has a production caller (Reload), so during a sync Reload reports the last read's outcome. Rejected as low.

**Follow-up review recommended: false.** This pass patched no high entry (medium 1, low 7), so the work has converged.

**Verification.** See the Verification notes:
- First pass: the targeted app suites (+1679 and +2427), both analyze steps (0 findings), `dart format` (0 changed), and every witness listed there.
- Follow-up pass: the targeted app suites (+1685), the app analyze step (0 findings), `dart format` (0 changed), and the eight new witness runs.

The full gate is left to the story loop.

**Residual risks**

- The real app with a slow remote was not checked (manual best-effort check). Done 2026-12-09, see below.
- During a push or fetch, Reload reports the outcome of the project's last read, not a new one (rejected low).
- A fetch started from the Push window while the sheet shows a push failure replaces that failure in the sheet (rejected low).
- A push and a fetch cannot run together through `SyncModel`; the two-operation sheet is covered by the view and the catalogue only.
- On a switch, the sheet's exit animation is cut short by the scope dispose.
- A Push window push that finds `git.push` changed outside the app counts as a success for the sheet (rejected low).

## App check (2026-12-09)

Claude, Marionette, debug app. The test remote was a bare repo whose `pre-receive` hook holds every push 30 s and,
when asked to, refuses it. The test project was cloned from it by the app.

- **Leave sheet, Wait and Switch.** It appears in the project window, shows the waiting state, and switches once the
  push lands. The floating Push window covers the sheet: that went to Story 14.77.
- **Stop and Switch.** The project switches at once. No git process is left, and the remote's `main` stays where it was.
- **A push that fails while the sheet waits.** The sheet shows "The push failed. Switch anyway?" with the error line,
  "jj recorded nothing." and Keep Open, Retry and Switch Anyway. Retry pushes again and goes back to the waiting state.
  After the retried push lands, the project switches.
- **Quit order.** Quitting (AppleScript quit, the ⌘Q path) with an unsaved project config file and a running push
  asks the Settings question "Discard your edits to config.toml?" first. Cancel keeps the edits, the app, and the
  push. Discard edits leaves the file as it was saved and then shows "Quit while the push runs?" with Cancel, Stop
  and Quit, and Wait and Quit. Cancel there keeps the app and the push, and the push lands.
