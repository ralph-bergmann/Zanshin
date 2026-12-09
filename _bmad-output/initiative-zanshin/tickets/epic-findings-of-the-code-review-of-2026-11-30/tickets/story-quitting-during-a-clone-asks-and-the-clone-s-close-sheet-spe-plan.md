---
title: "Quitting during a clone asks, and the clone's close sheet speaks as Story 14.71's sheet"
type: feature
ticket: 26
created: '2026-12-09'
status: done
baseline_revision: 'e678ce5868387bc548b09bef39bce32b6ef0b3ef'
route: full
route_source: auto
risk: high
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - _bmad-output/project-context.md
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-quitting-during-a-clone-asks-and-the-clone-s-close-sheet-spe.md
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-leaving-a-project-while-a-push-or-a-fetch-runs-asks-whether-plan.md
  - _bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/window/window.card.html
warnings: [oversized]
deferred:
  - summary: >-
      Check in the running app (Marionette) that ⌘Q during a clone shows the quit sheet; only the catalogue was checked.
    evidence: |-
      The ticket's note asks for this check. The run checked the catalogue use cases "Quit prompt" and "quitting during a clone and a push" with Marionette, and the widget tests run ⌘Q through answerExitRequest with the real AppWindows.mayClose. A real clone of a slow remote in the running app was not tried.
    location: >-
      app/lib/src/features/sync/leave_sheet_model.dart, app/lib/src/features/projects/projects_window.dart
    severity: low
    resolved: >-
      2026-12-09 — checked (Claude, Marionette, debug app): a clone over HTTP held 90 s, then a native quit request
      (AppleScript quit, the ⌘Q path); the Projects window showed "Quit while the clone runs?" with Cancel, Stop and
      Quit, Wait and Quit. Cancel kept the clone and the app; Stop and Quit quit and left no clone folder. Wait and
      Quit (a second clone, held 20 s per object) quit once the clone was done and left a complete clone. The
      covering of sheets by floating windows went to Story 14.77.
---

<intent-contract>

## Intent

**Traces:** R3

**Problem:** ⌘Q (or the system's exit request) while a clone or a creation (init, convert) runs in the Projects window cuts it off without asking; only the Projects window's red button and ⌘W ask, with the old buttons "Stop Clone", "Close When Done" and "Keep Open", which do not say whether the window closes.

**Approach:** The leave sheet of Story 14.71 becomes one app-wide question. `LeaveSheetModel` turns from a per-project object into an app singleton that watches the open project's push and fetch (attached by the project scope) and the Projects window's clone or creation (handed in by its controller). Quitting asks about all of them in one sheet, on the front window of the two; closing the Projects window asks about its clone or creation in the same sheet with Close verbs, replacing the old close sheet.

## Boundaries & Constraints

**Always:**

- The ticket's criteria 1–8 hold with their texts verbatim (R3); words the ticket leaves open are in Design Notes.
- Story 14.71's behaviour for a push or fetch alone stays as it is (titles, bodies, buttons, close guards first, refusal of a second ask while a sheet asks, the project window to the front, Retry, the stop toasts). Its tests stay green; they change only where a constructor or a host parameter changes.
- Quitting, closing the Projects window and closing or switching the project with nothing running act as today, with no sheet. What a clone or creation sends to jj does not change.
- Return and Space follow Story 14.27's rule, as in Story 14.71's sheet (ZsConfirmDialog already does it).
- All user-facing text goes through `app/lib/l10n/app_en.arb` (then `flutter gen-l10n` in `app/`); ARB keys that become unused are removed. Comments name no story or ticket.
- DI code is regenerated with the repo's generator (`main.inject.dart`, `test/helpers/test_component.inject.dart`); never edited by hand.
- Design-system changes go to the repo files under `_bmad-output/implementation-artifacts/design_system/` only.
- Files are edited with Edit/Write, never through sed, perl, python or heredocs in Bash.
- Checks and subagents run in the foreground, in the same turn (raise the timeout); only the catalogue or the app runs in the background, and it is stopped at the end. The implementer does not commit: the workflow commits at its end, on `main`.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**

- Any change in `crates/` or `packages/zanshin_core`; stopping a creation; a sheet for the read-only checks; publishing to claude.ai.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R3 | Quit during a clone | clone of `https://example.com/repo.git` into `~/repo` runs; no project open, or one with nothing running; ⌘Q | Projects window to the front; sheet "Quit while the clone runs?", body "https://example.com/repo.git into ~/repo" (mono parts); Cancel · Stop and Quit · Wait and Quit (default, focused) | the app does not quit yet |
| R3 | Cancel / Esc | asking or waiting | sheet goes; quit cancelled; the clone runs on | – |
| R3 | Stop and Quit | asking or waiting, clone | the clone stops as the form's Cancel stops it (`CloneTicket.cancel`), then the app quits | a stop too late: quits once it ended |
| R3 | Wait and Quit | clone | "Waiting for the clone into ~/repo…" over the clone's progress; the app quits once the clone ended without failure | – |
| R3 | Creation | init or convert of `~/new` runs; ⌘Q | "Quit while the project is created?", body `~/new`; only Cancel and Wait and Quit | – |
| R3 | Creation plus clone, push or fetch | ⌘Q | one sheet "Quit while 2 operations run?", no Stop and Quit | – |
| R3 | Clone plus a push of the open project | ⌘Q | one sheet naming both (one line each), on the key window of the two (project window when neither is key); its answer applies to both | a second ⌘Q while it shows: refused, sheet stays |
| R3 | Failure while waiting or asking | the clone or creation fails (jj error, or destination not empty) | same sheet: "The clone failed. Quit anyway?" / "Creating the project failed. Quit anyway?", the reason in mono (no "jj recorded nothing." line); Keep Open (default, ↩, Esc) · Retry · Quit Anyway; the Projects window's notice shows the failure as today | the app keeps running |
| R3 | Retry | failed clone or creation | runs again with the same URL, destination and group (creation: same path and placement); back to waiting | – |
| R3 | Projects close during a clone | red button or ⌘W | "Close while the clone runs?"; Cancel · Stop and Close · Wait and Close (default); Wait and Close closes the window once the clone ended without failure; failure: Keep Open · Retry · Close Anyway | Cancel: window stays, clone runs on |
| R3 | Projects close during a creation | red button or ⌘W | "Close while the project is created?"; only Cancel and Wait and Close | – |
| R3 | Ends while asking | the clone succeeds before any button | the sheet goes and the leave goes on (window closes / app quits), as Story 14.71 | it fails: failed state |
| R3 | Nothing runs | quit, Projects close | as today, no sheet | – |

</intent-contract>

## Code Map

Story 14.71's leave sheet (read its plan in `context:` for the rules it set):

- `app/lib/src/features/sync/leave_sheet_model.dart` -- `LeaveSheetModel({sync, windows})`: `ask(LeaveKind)` (the leave guard, `windows.addLeaveGuard`), `cancel`, `wait`, `stop`, `retry`, `leaveAnyway`, `closed`, `phase`, `kind`, `operations`, `shown`, `closing`; `_changed` (settle once all ended), `_takeInStarted`, `_settle` (resets `watched`); `ask` raises `mainWindowKey` and refuses a second ask. Becomes the app-wide model (Design Notes).
- `app/lib/src/features/sync/leave_sheet.dart` -- the view `LeaveSheet` over `List<SyncOperation>`: `_Running`, `_Waiting`, `_Failures`; ICU strings `leaveTitle`, `leaveFailedTitle`, `leavePushing`, `leaveFetching`, `leaveWaiting`, `leaveStop`, `leaveWait`, `leaveAnyway`, `leaveCancel`, `leaveKeepOpen`, `leaveRetry`, `leaveNothingRecorded` (`app/lib/l10n/app_en.arb:2920-2970`).
- `app/lib/src/features/sync/leave_sheet_host.dart` -- `LeaveSheetHost(model:)`, an `OverlayPortal` on the project window; mounted from `app/lib/src/features/home/project_graph_host.dart:156` with `scope.leave`.
- `app/lib/src/features/sync/sync_model.dart:1319-1400` -- `SyncOperationKind`, `SyncFailure` (`({String reason, bool recorded})`), `SyncOperation` (kind, remotes, progress, failure, ended, `watched`); `SyncModel.operations`, `stopOperation`, `retryOperation`.
- `app/lib/src/features/home/project_scope.dart` -- `ProjectScope.leave` (:128), dispose order (:186 `leave.dispose()` before `sync.dispose()`), `ProjectModule.leaveSheet` provider (:359-364).
- `app/lib/src/features/window/app_windows.dart` -- `LeaveKind` (:666), `addLeaveGuard` (:335), `mayClose({kind})` (:342), `raise` (:288), `keyOfView` (:299), `projectsWindowKey`, `mainWindowKey`.
- `app/lib/src/features/window/active_window_tracker.dart` -- `ActiveWindowTracker` (app singleton): `keyView`, the key window's Flutter view.
- `app/lib/src/app/app_exit_handler.dart` -- ⌘Q: `answerExitRequest(mayQuit: () => _windows.mayClose(kind: LeaveKind.quit), …)`; unchanged except docs.

The Projects window (`app/lib/src/features/projects/projects_window.dart`):

- Class doc **Closing** (:77-80) and `_ClosePromptSheet` doc (:1718-1720) describe the old sheet.
- Old close sheet, all to be replaced: `_CloseChoice`, `_ClosePrompt` (:175-186), `_closePrompt`, `_closeWhenDone` (:306-310), `_closeRequested` (:795), `_whileRunning` (:808), `_answerClose`, `_closePromptClosed` (:818-847), `_workEnded` (:853-868, called from `_ask` :1039 and `_submitClone` :1238), `_ClosePromptSheet` (:1721-1757), the `Positioned.fill` for it in `_Content` (:1294-1297), identifier `projects-close-prompt`.
- The work: clone `_submitClone` (:1214-1239; `CloneTicket` `_cloneTicket` with `progress` and `cancel()`, `_destination`, `_targetGroup`); creation `_confirm(offer)` (:1045-1062; `_session.convert`/`initRepo` with `offer.path`, `offer.placement`) and `_ask(offer)` (:1031-1043, runs `_handle`). Failures reach `_handle` as `ProjectOpenFailed` (`_noteFailed` builds the reason lines) or `ProjectRefused(message)`; a cancelled clone or a refused leave ends as `ProjectSwitchCancelled`; a refused switch after the clone as `ProjectAdded`.
- `ProjectsWindow` is `@assistedInject` (:95): add the model as an injected dependency.
- `app/lib/src/features/projects/project_session.dart:403-478` -- `_create` and `_clone` ask `_mayLeaveFor(null)` (→ `mayClose(kind: switchProject)`) before they start, and `_clone` again before its switch: that switch ask reaches the model while a Projects or quit sheet waits for the clone.
- `app/lib/src/features/projects/project_repos.dart:37` -- `CloneTicket`.

Tests, catalogue, DS:

- `app/test/features/projects/projects_window_test.dart:2538-2790` -- group "closing the window" (`startClone`, `choose`, `rig.windows.redButton`, `rig.repos.cloneGate`): pins the old buttons; it changes.
- `app/test/features/sync/leave_sheet_model_test.dart`, `leave_sheet_host_test.dart`, `app/test/app/app_window_coordinator_test.dart` (⌘Q via `answerExitRequest` with the real `mayClose`), `app/test/app/app_exit_handler_test.dart`, `app/test/features/window/app_windows_test.dart`.
- `app/widgetbook/folders/projects.dart:82` (`_closeDuringClone`), `app/widgetbook/folders/controls.dart:1741` (the old three-button clone example), `app/widgetbook/folders/sync.dart` (leave sheet use cases).
- DS: `components/controls/ConfirmDialog.prompt.md:22-25` (the old clone variant) and :29-38 (the leave states); `components/window/window.card.html:57-90` (closing Projects during a clone); `readme.md` (dated lines).

## Tasks & Acceptance

**Execution:**

- [x] baseline -- run `cargo make test-app test/features/projects test/features/sync test/features/home test/features/window test/app` before any change and note failing tests by name; no further test there may fail at the end.
- [x] `app/lib/src/features/sync/leave_sheet_model.dart` + `leave_sheet_model_test.dart` -- the app-wide model (Design Notes: operations, sources, `ask`, `askProjectsClose`, `window`, `canStop`, attach and detach); 14.71's tests keep passing with the constructor's `sync:` attaching at once.
- [x] `app/lib/src/features/sync/sync_model.dart` -- `SyncOperation` gets the shared operation base (Design Notes); nothing else changes.
- [x] DI: the model as an app singleton; `ProjectModule.leaveSheet` goes; `ProjectScope` attaches its `SyncModel` at construction and detaches it in `dispose` where `leave.dispose()` was; regenerate the inject files.
- [x] `app/lib/src/features/sync/leave_sheet.dart`, `leave_sheet_host.dart` + `leave_sheet_host_test.dart` -- the view shows clone and creation operations and leaves Stop out unless every operation can stop; the project window's host shows the sheet only when the model's window is the project window.
- [x] `app/lib/src/features/projects/projects_window.dart` + `projects_window_test.dart` -- the old close sheet goes; the controller hands its clone or creation to the model (start, progress, end with failure, stop, retry) and drops them on dispose; the red button and ⌘W ask `askProjectsClose()` and close the window when it answers true; the content shows `LeaveSheet` over the model when its window is the Projects window. Rewrite the "closing the window" group for the new buttons; keep its cases (focus and Esc, stop, wait and close after open / after only listed / after the form's Cancel, failure keeps it open, creation without Stop, conversion without Stop) and add the failed state's Retry and Close Anyway.
- [x] `app/lib/l10n/app_en.arb` -- the new select branches and strings (Design Notes › Words); remove the keys the old sheet used that are now unused; `flutter gen-l10n`.
- [x] quit witnesses -- a test that runs ⌘Q (`answerExitRequest` with the real `AppWindows.mayClose(kind: quit)`) while a held clone runs in a mounted Projects window: the sheet shows on the Projects window, Cancel answers cancel and the clone runs on, a second ⌘Q with Wait and Quit answers exit once the clone ends; with a held push of the open project as well, one sheet names both and Wait and Quit waits for both; a clone that fails while it waits answers nothing, shows the reason and Keep Open · Retry · Quit Anyway, and Retry clones again. Put it where both windows can run (`app_window_coordinator_test.dart` or `projects_window_test.dart`); a fake `AppWindows` it leans on must ask close guards, then leave guards, as the real one does.
- [x] `app/widgetbook/folders/projects.dart`, `controls.dart`, `sync.dart` -- the Projects close sheet during a clone and a creation (asking, waiting, failed), the quit sheet during a clone, and clone plus push.
- [x] design system -- `ConfirmDialog.prompt.md`: replace the old clone variant (:22-25) by the leave sheet's clone and creation forms (quit and close); `window.card.html`: the Projects close sheet with Cancel · Stop and Close · Wait and Close, and the quit sheet during a clone; one dated line in `readme.md`.
- [ ] manual check -- the running app (Marionette, best effort): ⌘Q during a clone shows the sheet. (Done in the catalogue, not the app: see Verification.)

**Acceptance Criteria:**

- R3: WHEN the user quits while a clone or creation runs, or the Projects close sheet waits for one, the system shall show the leave sheet with Quit verbs and shall not quit before an answer.
- R3: WHILE the quit sheet asks or waits, Cancel and Esc shall remove the sheet, cancel the quit and leave the clone or creation running.
- R3: WHEN the user picks Stop and Quit, the system shall cancel the clone through its `CloneTicket` and quit once it ended.
- R3: WHERE a creation is among the running operations, the sheet shall offer no Stop button.
- R3: WHEN a clone or creation and a push or fetch run together and the user quits, the system shall ask once in one sheet naming all of them and apply the answer to all of them.
- R3: IF a watched clone or creation fails, THEN the sheet shall show the failure with Keep Open, Retry and Quit Anyway (Close Anyway in the Projects close sheet), and the app or window shall stay open until Quit Anyway or Close Anyway.
- R3: WHEN the user picks Retry, the system shall run the clone or creation again with the same input and the sheet shall wait again.
- R3: WHEN the user closes the Projects window while a clone runs, the sheet shall offer Cancel, Stop and Close and Wait and Close, ↩ shall choose Wait and Close, and the strings "Stop Clone", "Close When Done" and "Keep Open" as close-sheet buttons shall be gone (Keep Open stays only in the failed state).
- R3: IF nothing runs, THEN quitting and closing the Projects window shall show no sheet.
- R3: The DS card of the Projects window and `ConfirmDialog.prompt.md` shall show the quit sheet and the close sheet during a clone.

## Implementation Notes

- `LeaveSheetModel` (`features/sync/leave_sheet_model.dart`) is the app singleton (`AppModule.leaveSheet`, with the `ActiveWindowTracker`); `AppModule.projectsWork` hands it to the Projects window as `ProjectsWork`. `ProjectScope` attaches its `SyncModel` in its constructor and calls the returned detach in `dispose`; `ProjectModule.leaveSheet` is gone.
- `ask(kind)` covers push and fetch, and for a quit also the clone or creation; `askProjectsClose()` covers only the clone or creation. While a sheet shows, an ask returns true when nothing it covers runs and none of its operations failed (the clone's own switch after Wait), else it raises the shown window and returns false; a quit takes over the Projects window's close sheet (below).
- The Projects window: `_closeRequested` asks `askProjectsClose()` and closes on true. A clone reports through `_startClone` (start, ticket progress via `workChanged`, end with `_leaveFailure(outcome)`; stop = `CloneTicket.cancel`; retry = the same URL, destination and group unless a clone runs). A creation reports from `_confirm` and ends after `_handle` in `_ask` (after its offer sheet left); its retry runs `_createFor` with the same path and placement, without the offer sheet. `dispose` drops the work.
- The view (`leave_sheet.dart`) lists `LeaveOperation`s; Stop shows only when every operation can stop; "jj recorded nothing." only for a push or fetch.
- Catalogue: `sync.dart` Leave sheet gets eight use cases (Projects close during a clone or creation, asking, waiting, failed; quit during a clone; quit during a clone and a push); `projects.dart` gets "Quit prompt" beside "Close prompt" (both now the leave sheet over the demo Projects window); `controls.dart`'s three-button example reads Cancel · Stop and Close · Wait and Close.

## Plan Change Log

- `LeaveOperation` and `SyncFailure` live in `features/window/leave_operation.dart`, not `features/sync/`: the layer test forbids `projects` importing `sync` (sync already depends on graph, graph on projects).
- `ProjectsOperation` and the interface `ProjectsWork` (start, change, end, drop, `askProjectsClose`) live in `features/projects/projects_work.dart`; `LeaveSheetModel` implements `ProjectsWork`, so the Projects window never imports `sync`. `ProjectsOperation` has a settable `progress` and a public `end()`.
- The Projects window's sheet is a second `LeaveSheetHost(window: projectsWindowKey)` that `AppModule` wraps around the Projects content, instead of a `Positioned.fill` in `_Content` (that would need `projects` to import `sync`). The host gained a `window` parameter (default the project window).
- A quit while the Projects window's close sheet shows (asking or waiting) takes that sheet over: the close is answered false and the quit asks with Quit verbs. This is AC1's "or the Projects close sheet waits for one"; any other second ask is still refused.
- While a sheet shows, an ask also passes when nothing it covers runs and none of its covered operations failed (Design Notes said "with none of its operations running"): a failed push sheet keeps refusing ⌘Q.
- Tests where `operations` became `List<LeaveOperation>` (coordinator, model test) match with `isA<SyncOperation>()`; `zanshin_app_test` / `zanshin_application_test` read the Projects content through its `LeaveSheetHost`; `broken_config_repair.dart` and the catalogue's demo window pass a `work`.
- A creation's operation ends only after its offer sheet left (that is when `_ask` runs `_handle`), so a close or quit waiting for a creation goes a moment later than the creation itself.
- Review fixes: `ProjectsWork.dropWork` became `projectsWindowGone()`. A clone or creation still running when the Projects window goes stays watched until it ends: the controller reports `endWork` even after `dispose`, and its retries answer null once disposed. A later sheet about that work shows on the project window. A sheet already shown on the Projects window moves to the project window, raised, after the frame that takes the window down. The model notifies in a microtask, because notifying during the unmount trips `OverlayPortal`.
- The DS card `window.card.html` grows a third panel (⌘Q during a clone); its viewport went from 1500×1720 to 1500×2130 (estimated, not rendered).

## Review Triage Log

### 2026-12-09 — Review pass

- verdicts: 32 findings — high 0, medium 4, low 25, false 3, maybe-false 0 (the intent audit's descriptive readings are listed last, without a verdict)
- findings:
  - `[medium]` `[patch]` Verification gap: no test closes the Projects window while a clone runs, so `dropWork()` in `dispose` goes unnoticed — grouped with Edge #2 and Blind #8; fixed (below) with the test "quitting a clone that outlives the Projects window still asks on ⌘Q, on the project window, until it ends".
  - `[low]` `[patch]` Verification gap: Retry after a failed conversion is untested (only init) — the creation Retry test now runs for init and convert; red with Retry forced to init.
  - `[low]` `[reject]` Intent: the quit tests call `answerExitRequest` with the real `mayClose`, not `AppExitHandler` — `AppExitHandler.start` passes exactly that closure (`app_exit_handler.dart:49`); nothing between them to test.
  - `[low]` `[defer]` Intent: no check in the running app with Marionette that ⌘Q during a clone shows the sheet — only the catalogue was checked; deferred (see `deferred:`).
  - `[low]` `[reject]` Intent: the key-window choice is tested with fakes only; the widget test checks the fallback — the model test pins the choice through `keyOfView`; a real key window needs two native windows.
  - `[low]` `[reject]` Intent: the push source in the widget test is a standalone `SyncModel`, not a `ProjectScope` — `ProjectScope` only calls `attach`/detach, pinned by "a project's sync that goes takes its operations off the sheet".
  - `[low]` `[reject]` Intent: no test asserts that `ProjectScope.leave` and the Projects window's `work` are one instance — both come from the one `@singleton` provider in `AppModule`; `zanshin_app_test` checks the Projects host against the graph's model.
  - `[low]` `[reject]` Intent: "front window" read as the key window; with neither key the project window — the app has no record of window order besides the key window (`ActiveWindowTracker`); the docs now say so.
  - `[false]` `[reject]` Intent: a failure while asking already shows the failed sheet, beyond R6's "while waiting" — R6 says "as Story 14.71 does", and 14.71 turns the sheet to its failure while asking too.
  - `[false]` `[reject]` Intent: `_handle` uses the group captured at the clone's start — the clone's registry group was always the start's `_targetGroup` (passed to `session.clone`); `_handle` uses the placement only for the notice's repair, which now matches it.
  - `[low]` `[patch]` Intent: the `confirmLabel={null}` line in `ConfirmDialog.prompt.md` names the leave sheet as its user — grouped with Blind #2; fixed: the line says that variant has no user in the app now.
  - `[medium]` `[patch]` Edge: a sheet shown on the Projects window stays bound to it after that window goes; a later failure is invisible and every ⌘Q or close is refused — fixed: `projectsWindowGone()` moves a shown sheet to the project window and raises it; model test "the Projects window going moves a sheet shown there to the project window; its clone stays watched", red with the move taken back.
  - `[medium]` `[patch]` Edge: opening another project during a clone closes Projects (`_afterOpenInProjects`); `dispose` drops the clone and a later ⌘Q quits mid-clone — fixed: a running clone or creation stays watched until it ends, its end is reported after `dispose`, its Retry answers null once the window is gone; test above, red with each of three take-backs.
  - `[low]` `[reject]` Edge: a quit over a failed Projects close sheet drops the clone's failure — the clone has already ended, so quitting loses nothing; its failure stays in the Projects notice.
  - `[low]` `[reject]` Edge: `LeaveSheetHost.didUpdateWidget` ignores a new `window` — both hosts are built with a fixed window; nothing rebuilds one with another.
  - `[low]` `[patch]` Edge: DS docs say a quit with a push and a clone asks on the project window, the code picks the key window — grouped with Blind #1; fixed in `ConfirmDialog.prompt.md` and `readme.md`.
  - `[low]` `[reject]` Edge: the "wait and close after the form's Cancel" case now injects a `jj.cancelled` failure — the form's Cancel ends the clone through the same `jj.cancelled` → `ProjectSwitchCancelled` path; "Cancel after Wait and Close keeps the window open when the form's Cancel then stops the clone" presses the real Cancel.
  - `[low]` `[patch]` Blind: the DS docs contradict `_windowFor` — same entry as the Edge row; fixed.
  - `[low]` `[patch]` Blind: `confirmLabel={null}` doc names the wrong user — same entry as the Intent row; fixed. The `confirmLabel == null` branches in `zs_confirm_dialog.dart` lost their only app user; left in place (pre-existing package API, mentioned only).
  - `[low]` `[patch]` Blind: the ARB descriptions of `leaveCancel`, `leaveStop`, `leaveWait`, `leaveKeepOpen`, `leaveAnyway`, `leaveProgress` speak only of a push or fetch — fixed; `flutter gen-l10n` re-run.
  - `[low]` `[reject]` Blind: `projectsCloseCloneBody` keeps a name of the gone close sheet — its description was rewritten for its use; a rename only churns generated l10n.
  - `[low]` `[reject]` Blind: `SyncFailure` keeps its sync name and a `recorded` field that means nothing for a clone — a rename across sync code; the view limits "jj recorded nothing." to push and fetch.
  - `[low]` `[reject]` Blind: `stop()` ignores `canStop`; a creation taken in after Stop has its failure swallowed — needs Stop and Quit on the project window and then a new creation started in Projects; quitting then loses nothing.
  - `[low]` `[reject]` Blind: a creation's Retry has no busy state in the Projects window, so the user could create the same folder again — needs a Retry from the quit sheet and then the same folder added again; jj refuses a second init of one workspace.
  - `[medium]` `[patch]` Blind: closing Projects by another path drops a running clone from ⌘Q — same entry as Edge #2; fixed.
  - `[low]` `[reject]` Blind: a quit that takes over the Projects close sheet forgets the earlier Wait and Close — the user then cancelled a quit; closing Projects again is one click; the takeover is logged in the change log.
  - `[low]` `[reject]` Blind: the takeover may move the sheet to the other window without its exit animation — cosmetic, only with a push and a clone and the project window key.
  - `[low]` `[reject]` Blind: `LeaveOperation` subtypes are told apart by type switches with silent fallbacks — there are two subtypes and every switch covers both; the fallbacks are unreachable.
  - `[false]` `[reject]` Blind: the clone ticket's listener is never removed and keeps writing after the end — `CloneTicket` notifies only on progress events and on `cancel()`; after the clone ends neither comes.
  - `[low]` `[reject]` Blind: a throw in `_handle` before `endWork` leaves the sheet waiting — `_handle` throws only on a bug; Cancel still leaves the sheet.
  - `[low]` `[patch]` Blind: no test of a `ProjectRefused` reason in the sheet — added "a clone refused for a destination that is not empty shows jj's text in the failed sheet", red without the refusal branch of `_leaveFailure`.
  - `[low]` `[patch]` Blind: `app_module.dart:32` doc line is 150 characters and keeps "(Story 10.22)" — rewrapped; the reference left the rewritten line.
  - Intent audit, descriptive points (no defect claimed): readings A–E; the diff implements A, C1, D2, E1; the remaining divergence points are the rows above.

### 2026-12-09 — Review pass (follow-up: witnesses against their tests)

- verdicts: 38 findings — high 0, medium 8, low 29, false 1, maybe-false 0
- findings:
  - `[medium]` `[patch]` Blind: `_projectsGone` stays set after the Projects window went; a reopened Projects window's ⌘Q sheet goes to the project window, which may have no host when no project is open — the quit then hangs with no sheet. Grouped with Edge #1, Edge #11, Verification gap #6 and Intent "a host that may not exist". Fixed: `_windowFor` treats the window as gone only while `AppWindows.isOpen(projectsWindowKey)` is false. Test "after the Projects window went, a reopened one, its close and its new clone show the sheet there again"; red before the fix.
  - `[low]` `[reject]` Blind: `projectsWindowGone` moves a pending Projects close question to the project window — needs the Projects window to go while its own close sheet covers it (an open from elsewhere at that moment); the moved sheet still answers correctly, and the fix adds a branch.
  - `[medium]` `[patch]` Blind: a creation whose Projects window goes while its offer sheet plays its exit never ends on the leave sheet; every later ⌘Q asks and Wait never ends. Grouped with Edge #3. Fixed: `dispose` ends an offer's finished creation (in a microtask, as the sheet's overlay must not be notified during the unmount). Test "a creation through while its offer sheet still leaves ends when the Projects window goes then"; red before the fix (`Expected: AppExitResponse.exit  Actual: <null>`).
  - `[low]` `[reject]` Blind: Retry does nothing once the Projects window is gone — the failed sheet stays with Keep Open and Quit Anyway; hiding Retry needs a new `canRetry` on `LeaveOperation`; a clone failing after its window went is rare.
  - `[low]` `[reject]` Blind: a retried creation runs with no trace in the Projects window — carried: the first pass rejected it (jj refuses a second init of one workspace).
  - `[low]` `[reject]` Blind: `_leaveFailure` drifted from `_noteFailed` (bare code, no warnings, Retry for a config fault) — the code as the reason is deliberate (a failed sheet needs a reason); warnings are not the failure; a config fault's Retry fails visibly again and Keep Open leaves the notice with its repair.
  - `[low]` `[reject]` Blind: `SyncFailure` keeps its sync name; `projectsCloseCloneBody` names the gone sheet — carried: rejected in the first pass (rename churn only).
  - `[low]` `[patch]` Blind: the `AppWindows` class doc still says only the open project's push or fetch asks in the leave guards — fixed: the doc names the app's leave sheet and the quit's clone or creation.
  - `[false]` `[reject]` Blind: the clone ticket's listener is never removed — carried: `CloneTicket` notifies only on progress and on `cancel()`, neither comes after the clone ended.
  - `[low]` `[patch]` Blind: tests miss clone progress in the sheet, a reopened Projects window, a creation whose window went, the no-project case — the first three got tests in this pass (rows below); the no-project case is covered by the `isOpen` fix's test.
  - `[low]` `[reject]` Blind: a refused project close points at the Projects window's clone sheet — 14.71's refusal of a second ask; needs a push and a Projects close sheet at once; the fix adds rules to `_ask`.
  - `[low]` `[reject]` Blind: `_LeavePortal` captures `window` once — carried: rejected in the first pass (both hosts are built with a fixed window).
  - `[low]` `[reject]` Blind: DS docs stop short (the `confirmLabel == null` path, the move to the project window, no catalogue case for a creation and a push) — the dead path was mentioned in the first pass; the move is an edge the readme need not list; the widget test "⌘Q with a creation and a push asks once in one sheet without Stop" pins that case.
  - `[medium]` `[patch]` Edge: `_windowFor` sends a reopened Projects window's quit sheet to a main window that may not be open — same entry as Blind #1; fixed.
  - `[low]` `[reject]` Edge: while the Projects close sheet shows and a push runs, the clone's own switch (or its Retry's leave ask) is refused — needs a push of the open project in flight while the Projects close sheet waits; changing the refusal rule is more than a direct correction.
  - `[medium]` `[patch]` Edge: a creation's `endWork` is lost when the window goes between `_confirm` and the offer sheet's `_closed` — same entry as Blind #3; fixed.
  - `[low]` `[reject]` Edge: a reopened Projects window's close asks about the clone of the window that went — a spurious but correct question (the clone runs); tagging operations by window adds state.
  - `[low]` `[reject]` Edge: Retry is a silent no-op after the window went — same as Blind #4; rejected.
  - `[low]` `[reject]` Edge: `_closing` stays true when the window is destroyed during the sheet's exit — the next ask resets it; a later host mounting with `closing` plays an exit from a closed sheet; the fix needs a model call during unmount, which trips the overlay.
  - `[low]` `[reject]` Edge: an empty `context` string gives a blank reason line — jj's errors carry text or none (null); the fix adds a condition for a case not seen.
  - `[low]` `[reject]` Edge: a push that starts while a quit sheet about a clone shows is listed after the clone — order only; rare; a re-sort adds code.
  - `[low]` `[patch]` Edge: `feedback.card.html` still shows "Stop Clone" · "Close When Done" · "Keep Open" — fixed: the three-button example reads Cancel · Stop and Close · Wait and Close (tone default); the readme's dated line names the card.
  - `[low]` `[reject]` Edge: the plan's task says the controller "drops them on dispose" — the plan's own change log records the review fix (`projectsWindowGone`); no code defect.
  - `[low]` `[reject]` Edge: Retry claim versus the silent no-op — same as Blind #4; rejected.
  - `[medium]` `[patch]` Verification gap: `ProjectScope`'s attach and detach of its sync has no test — added "a scope's fetch holds the app's leave until the scope is disposed" (`project_graph_host_test.dart`); red with the attach taken back (`Actual: []`, line 444) and with the detach taken back (`Actual: <null>`, line 448).
  - `[medium]` `[patch]` Verification gap: the refusal of a second leave while the sheet shows a failure is unpinned — added "while the sheet shows a failure, a second leave is refused and the failure stays"; red with the failure clause of `_ask` taken back (`Actual: <true>`, line 665).
  - `[low]` `[patch]` Verification gap: `_takeInStarted` limited to the ask's sources is untested — added "an operation that starts while a sheet shows joins it only when that sheet's ask covers it"; red with `_running(sync: true, work: true)` (`Actual: [Instance of 'ProjectsOperation', Instance of 'SyncOperation']`, line 678).
  - `[low]` `[patch]` Verification gap: the clone's progress in the waiting sheet is untested — added "closing the window the waiting sheet shows the clone's progress"; red without the progress copy in the ticket listener (`Actual: <null>`, line 2623).
  - `[low]` `[patch]` Verification gap: a creation still running when the Projects window goes is never shown to end — added "quitting a creation that outlives the Projects window still asks on ⌘Q, until it ends"; red without `_confirm`'s disposed branch (`Actual: <null>`, line 3116).
  - `[low]` `[patch]` Verification gap: the `_projectsGone` resets in `startWork` and `askProjectsClose` are untested — same entry as Blind #1; the reopen test is red with each reset taken back (lines 723 and 719).
  - `[low]` `[reject]` Intent: the real ⌘Q path and `raise` are not exercised — carried: `AppExitHandler.start` passes exactly the closure the tests call.
  - `[low]` `[reject]` Intent: the key-window choice is covered only with fakes — carried: a real key window needs two native windows.
  - `[low]` `[reject]` Intent: "one sheet" is checked with both hosts in one tree — the host's window filter is what decides it; two native windows are out of reach of widget tests.
  - `[medium]` `[patch]` Intent: the main window's host may not exist when a clone outlived the Projects window and no project is open — same entry as Blind #1; with a Projects window open the sheet now shows there. With neither window open the quit has no host (residual risk).
  - `[low]` `[reject]` Intent: Esc for the quit sheet, "ends while asking" for a quit, creation plus clone, the creation Retry's placement and the mono styling are tested less directly — each path runs the same code the close tests and the model tests pin.
  - `[low]` `[reject]` Intent: the DS artifact on claude.ai is not updated — publishing is a Never of this plan; the DS card is the repo file.
  - `[low]` `[reject]` Intent: scope beyond the intent (takeover, move, detach) — descriptive; each follows from the one-sheet design and is in the change log.

## Design Notes

**One question for the app.** `LeaveSheetModel` becomes an app singleton (one guard, registered once in its constructor). It holds at most one `SyncModel` (`attach(SyncModel) → VoidCallback detach`; a detach that is not the current one does nothing, so a switch's new scope may attach before the old one detaches) and the Projects window's running work. The constructor keeps an optional `sync:` that attaches at once, so 14.71's tests stay as they are; it also takes an optional `ActiveWindowTracker`. Detaching drops that source's operations from a shown sheet; when none are left the pending leave goes (as 14.71's dispose did). `dispose` removes the guard and lets a pending leave go.

**Operations.** A shared abstract base `LeaveOperation` (own small file in `features/sync/`): `progress`, `failure` (`SyncFailure`), `ended`, `canStop`. `SyncOperation` extends it (`canStop` true). `ProjectsOperation` extends it: kind clone or creation, `url` (clone only), `folder` as shown (`displayPath` with the home folder, set by the controller), a `stop` callback (null for a creation) and a `retry` callback that starts the same work again and returns its new operation. The model dispatches stop and retry by type: a `SyncOperation` through `SyncModel.stopOperation`/`retryOperation`, a `ProjectsOperation` through its callbacks. The controller reports through the model: `startWork(op)`, `workChanged()` (clone progress from the ticket), `endWork(op, {failure})`. Failure: `ProjectOpenFailed` → its context (or code) and hints, the lines `_noteFailed` shows; `ProjectRefused` → its message. `ProjectOpened`, `ProjectAdded` and `ProjectSwitchCancelled` end without failure. The Projects notice keeps showing the failure as today.

**Which operations, which window.**

| ask | operations | sheet on |
|---|---|---|
| `ask(close)`, `ask(switchProject)` (guard) | the project's push and fetch | project window |
| `ask(quit)` (guard) | push and fetch, plus clone and creation | Projects window when only clone or creation runs; else the key window of the two (`tracker.keyView` → `windows.keyOfView`), the project window when neither is key |
| `askProjectsClose()` (red button, ⌘W of Projects) | clone and creation | Projects window, verb Close |

The model exposes `window` (the key); `ask` raises that window. Order in `ask`: with none of its operations running, true at once, even while a sheet shows (so the clone's own switch ask after Wait and Close or Wait and Quit opens the clone when no push runs); else a second ask while a sheet shows is refused and raises the shown sheet's window (14.71's rule). `_takeInStarted` takes in only the operations the shown ask covers.

**Words** (ARB; the verb follows the kind as in 14.71):

- `leaveTitle` / `leaveFailedTitle`: new operation values `clone` ("the clone runs" / "The clone failed.") and `creation` ("the project is created" / "Creating the project failed.").
- Asking body: clone → "‹url› into ‹folder›" (reuse the existing `projectsCloseCloneBody`, both parts mono); creation → the folder in mono. With several, one line each, pushes first, then fetch, then clone and creation.
- Waiting: a new `leaveWaitingWork` with `operation` and `folder`: "Waiting for the clone into ‹folder›…", "Waiting for ‹folder› to be created…"; several stay "Waiting for N operations…".
- Failed: the reason in mono; "jj recorded nothing." only for a push or fetch.
- Stop and … shows only when every operation can stop.
- Remove `projectsCloseCloneTitle`, `projectsCloseCreationTitle`, `projectsCloseStopClone`, `projectsCloseWhenDone`, `projectsCloseKeepOpen` once unused.

**Hosts.** The project window keeps `LeaveSheetHost`, showing only while `model.window == mainWindowKey`. The Projects window's `_Content` adds a `Positioned.fill` `LeaveSheet` over the model while it shows there, like its other sheets.

## Verification

**Commands:**

- `cargo make test-app test/features/projects test/features/sync test/features/home test/features/window test/app test/widgetbook test/l10n test/architecture` -- expected: green, but for failures the baseline already had
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `dart format --set-exit-if-changed lib test widgetbook` (from `app/`) -- expected: unchanged

**Manual checks:**

- The catalogue (`flutter run -d macos -t widgetbook/main.dart` from `app/`, Marionette `zanshinCatalogue.open`): the new use cases against the DS ConfirmDialog card and the Window card. Best effort: the running app, a clone of a large remote, ⌘Q shows the sheet.

**Run notes (2026-12-09):**

- Baseline before the change: `cargo make test-app test/features/projects test/features/sync test/features/home test/features/window test/app` — +1058, all passed.
- `cargo make test-app test/features/projects test/features/sync test/features/home test/features/window test/features/settings test/app test/widgetbook test/l10n test/architecture test/helpers` — +1914, all passed.
- `cargo make test-app test/features/projects/broken_project_config_real_worker_test.dart test/features/projects/broken_user_config_real_worker_test.dart test/features/sync` (after the last helper fix) — +399, all passed.
- `cargo make --allow-private test-dart-analyze` — 0 findings.
- `dart format --set-exit-if-changed lib test widgetbook` — 0 changed.
- After the review fixes: `cargo make test-app test/features/projects/projects_window_test.dart test/features/sync/leave_sheet_model_test.dart test/features/sync/leave_sheet_host_test.dart test/app/zanshin_app_test.dart test/l10n` — +221, all passed; `cargo make --allow-private test-dart-analyze` — 0 findings; `dart format --set-exit-if-changed lib test widgetbook` — 0 changed.
- After adding the two matrix-row tests ("a clone that opens while the sheet still asks …", "⌘Q with a creation and a push asks once in one sheet without Stop"): `cargo make test-app test/features/projects test/features/sync` — +726, all passed; `cargo make --allow-private test-dart-analyze` — 0 findings; `dart format --set-exit-if-changed lib test widgetbook` — 0 changed.
- Workflow verification on the final patched tree: `cargo make test-app test/features/projects test/features/sync test/features/home test/features/window test/app test/widgetbook test/l10n test/architecture` — +1737, all passed; `cargo make --allow-private test-dart-analyze` — 0 findings; `dart format --set-exit-if-changed lib test widgetbook` — 431 files, 0 changed.
- Follow-up review pass (targeted checks, no full gate): `cargo make test-app test/features/projects test/features/sync test/features/home test/features/window test/app test/widgetbook test/l10n test/architecture` — +1744, all passed; `cargo make --allow-private test-dart-analyze` — 0 findings; `dart format --set-exit-if-changed lib test widgetbook` — first run reformatted `leave_sheet_model_test.dart`, second run 431 files, 0 changed.
- Catalogue (Marionette): `projects/projects-window/quit-prompt` (night) shows "Quit while the clone runs?", the URL and `~/jj` in mono, Cancel · Stop and Quit · Wait and Quit (focused) over the Projects window; `sync/leave-sheet/quitting-during-a-clone-and-a-push` (paper) shows "Quit while 2 operations run?" with the push line and the clone line. The running app with a real clone was not tried. The catalogue was stopped.

**Witnesses** (each change taken back for one run; the tests were written after the change):

- `_closeRequested` closing at once instead of asking → 11 of the "closing the window" tests failed, among them "Retry clones again with the same URL, destination and group, waits, then closes the window" and "Stop and Close stops the clone as the form's Cancel does, then closes the window".
- `LeaveSheetHost.showsOn` without the window check → "the Projects window's host shows nothing of a sheet on the project window, and its own sheet" failed (`find.byType(ZsConfirmDialog)`, findsNothing).
- `ask` not covering the clone for a quit (`work: false`) → all six ⌘Q tests of `projects_window_test.dart` "quitting" failed, and in `leave_sheet_model_test.dart` "a project's close and a switch leave the clone alone; a quit asks about it", "a quit about a fetch and a clone lists the fetch first …", "a quit takes over the Projects window's close sheet …", "while the quit sheet waits for a clone, the clone's own switch goes …".
- No takeover of the Projects close sheet → "⌘Q while the close sheet waits for a clone asks with Quit verbs" and "a quit takes over the Projects window's close sheet; that close is refused" failed.
- `_leaveFailure` returning null → "a clone that fails while the sheet waits …", "a clone that fails while the sheet still asks …", "Close Anyway closes the window after a failed clone", "a creation that fails shows its reason; Retry …" and the quit test "a clone that fails while the quit sheet waits …" failed.
- The clone's retry returning null → "Retry clones again with the same URL, destination and group …" and "a clone that fails while the quit sheet waits keeps the app; Retry clones again …" failed.
- Matrix row "Creation plus clone, push or fetch": `LeaveSheet` showing Stop whenever an operation runs (`canStop = operations.isNotEmpty`) → "quitting ⌘Q with a creation and a push asks once in one sheet without Stop" failed: `Expected: ['Cancel', 'Wait and Quit']  Actual: ['Cancel', 'Stop and Quit', 'Wait and Quit']`.
- Review fixes: a clone that outlives the Projects window. Test: "quitting a clone that outlives the Projects window still asks on ⌘Q, on the project window, until it ends".
  - Clearing the work when the window goes (as the old `dropWork` did) → `Found 0 widgets with text "Quit while the clone runs?"` (line 3069).
  - The disposed `_clone` not reporting `endWork` → `Expected: AppExitResponse.exit  Actual: <null>` (line 3079).
  - `_windowFor` without the gone-window check → the same "Quit while the clone runs?" finder failure (line 3069).
- Review fixes: the move of a sheet shown on the gone Projects window. Test: "the Projects window going moves a sheet shown there to the project window; its clone stays watched". With the move taken back, it failed with `Expected: (main, 1, null)  Actual: (projects, 0, null)`.
- Review fixes: a failed conversion's Retry. Test: "closing the window a failed convert shows its reason; Retry runs the same convert again and waits". `_createAgain` running an init failed at the log check: `at location [0] is 'init …'`.
- Review fixes: a clone refused for a non-empty destination. Test: "closing the window a clone refused for a destination that is not empty shows jj's text in the failed sheet". `_leaveFailure` without its `ProjectRefused` branch never showed the failed sheet: the settle timed out, `Expected: true  Actual: <false>`.
- Follow-up pass, audit of the entries above: each listed test fails on the change it is listed for. Six changes of behaviour had no entry; they have one now (below), and two of them were defects, fixed test-first.
- Follow-up fix: a reopened Projects window shows the sheet about the clone of the one that went. Test "after the Projects window went, a reopened one, its close and its new clone show the sheet there again" (`leave_sheet_model_test.dart`), written before the fix: `Expected: 'projects'  Actual: 'main'` (line 717, "it opened again"). With the reset in `askProjectsClose` taken back: the same failure at line 719; with the reset in `startWork` taken back: line 723.
- Follow-up fix: a creation through while its offer sheet leaves ends when the Projects window goes then. Test "quitting a creation through while its offer sheet still leaves ends when the Projects window goes then", written before the fix: `Expected: AppExitResponse.exit  Actual: <null>` (line 3133).
- Follow-up witness: `_confirm` ending a creation whose window went. Test "quitting a creation that outlives the Projects window still asks on ⌘Q, until it ends"; with that branch taken back: `Actual: <null>` (line 3116).
- Follow-up witness: `ProjectScope` attaching its sync to the app's leave sheet and detaching it in `dispose`. Test "a scope's fetch holds the app's leave until the scope is disposed" (`project_graph_host_test.dart`); attach taken back: `Actual: []` (line 444); detach taken back: `Actual: <null>` (line 448).
- Follow-up witness: a second leave refused while the sheet shows a failure. Test "while the sheet shows a failure, a second leave is refused and the failure stays"; the failure clause of `_ask` taken back: `Actual: <true>` (line 665).
- Follow-up witness: only operations the shown ask covers join the sheet. Test "an operation that starts while a sheet shows joins it only when that sheet's ask covers it"; `_takeInStarted` over every source: `Actual: [Instance of 'ProjectsOperation', Instance of 'SyncOperation']` (line 678).
- Follow-up witness: the clone's progress in the waiting sheet. Test "closing the window the waiting sheet shows the clone's progress"; the listener without `operation.progress = ticket.progress`: `Actual: <null>` (line 2623).
- Follow-up, no behaviour change: the `AppWindows` class doc, the DS `feedback.card.html` three-button example and the DS readme line.
- Matrix row "Ends while asking": `_changed` settling only outside the asking phase (`if (failed.isEmpty && _phase != LeavePhase.asking)`) → "closing the window a clone that opens while the sheet still asks takes the sheet away and closes the window" failed: the wait for `rig.windows.closed.isNotEmpty` timed out (`Expected: true  Actual: <false>`).

## Auto Run Result

Status: built

**Summary.** ⌘Q (and the system's exit request) during a clone or a creation now asks in Story 14.71's leave sheet: "Quit while the clone runs?" with "‹url› into ‹folder›", Cancel · Stop and Quit · Wait and Quit (default). A creation, alone or with anything else, offers no Stop. A clone or creation running with a push or fetch gives one sheet naming all of them, on the key window of the two (the project window when neither is key). A failure while it asks or waits keeps the app running and shows Keep Open · Retry · Quit Anyway; Retry runs the same clone or creation again. The Projects window's red button and ⌘W use the same sheet with Close verbs, replacing "Stop Clone", "Close When Done" and "Keep Open". `LeaveSheetModel` is now one app singleton over the open project's push and fetch and the Projects window's clone or creation.

**Files changed**

- `app/lib/src/features/sync/leave_sheet_model.dart`: the app-wide sheet (`attach`, `ask`, `askProjectsClose`, `window`, the Projects work, the quit takeover of the Projects close sheet, the move off a gone Projects window).
- `app/lib/src/features/window/leave_operation.dart` (new): `LeaveOperation` and `SyncFailure`.
- `app/lib/src/features/projects/projects_work.dart` (new): `ProjectsWork` and `ProjectsOperation`.
- `app/lib/src/features/projects/projects_window.dart`: the old close sheet is gone; the clone and creation report to the sheet; close asks the sheet.
- `app/lib/src/features/sync/leave_sheet.dart`, `leave_sheet_host.dart`: clone and creation lines, Stop only when all can stop, a host per window.
- `app/lib/src/features/sync/sync_model.dart`: `SyncOperation` extends `LeaveOperation`.
- `app/lib/src/app/app_module.dart`, `app/lib/src/features/home/project_scope.dart`: DI (app singleton, attach and detach), the Projects window's host; `main.inject.dart` and `test_component.inject.dart` regenerated.
- `app/lib/l10n/app_en.arb` + generated l10n: clone and creation texts, `leaveWaitingWork`, updated descriptions, five old keys removed.
- `app/widgetbook/…`: the leave sheet's clone, creation and quit states; the Projects close and quit prompts.
- Design system: `ConfirmDialog.prompt.md`, `window.card.html` (a ⌘Q-during-a-clone panel), `readme.md` dated line.
- Tests: `projects_window_test.dart` ("closing the window" rewritten, new "quitting" group), `leave_sheet_model_test.dart`, `leave_sheet_host_test.dart`, small updates in the app, coordinator and sync tests and the repair helper.

**Review findings.** 32 findings: high 0, medium 4, low 25, false 3.

- Patched: 3 medium entries (a clone that outlives the Projects window was dropped from ⌘Q, found by three lenses; a sheet left on a gone Projects window; the gap test for it) and 6 low entries (DS docs on the window choice and on `confirmLabel={null}`, ARB descriptions, the `app_module.dart` doc line, a convert Retry test, a refused-clone test). Before the review, two matrix rows without a test got one (creation plus push without Stop; a clone that ends while the close sheet asks).
- Deferred: the check in the running app (Marionette) that ⌘Q during a clone shows the sheet.
- Rejected: 3 false and 16 low findings, each with its reason in the triage log.

**Follow-up review pass (2026-12-09, witnesses against their tests).** 38 findings: high 0, medium 8, low 29, false 1. Every listed witness fails on its change. Six changes of behaviour had no witness; each has one now:

- `ProjectScope` attaching and detaching its sync.
- The refusal of a second leave while the sheet shows a failure.
- Only operations of the shown ask's sources joining the sheet.
- The clone's progress in the waiting sheet.
- A creation's end after its Projects window went.
- The gone-window resets.

Two defects were fixed test-first:

- A Projects window opened again after one went sent the quit sheet to the project window, which has no host without an open project. `_windowFor` now asks `AppWindows.isOpen(projectsWindowKey)`.
- A creation that finished while its offer sheet played its exit never ended on the sheet when the window went then, so every later ⌘Q asked and waited forever. `dispose` now ends it.

Doc fixes: the `AppWindows` class doc, and the DS `feedback.card.html` three-button example (it still showed Stop Clone · Close When Done · Keep Open). Patched entries: 4 medium (the gone-window flag, the creation's end, the scope witness, the failed-phase refusal witness) and 6 low. Nothing was deferred. The 23 rejected findings are in the triage log with reasons, 6 of them carried from the first pass.

Files changed in the follow-up: `app/lib/src/features/sync/leave_sheet_model.dart` (`_windowFor`), `app/lib/src/features/projects/projects_window.dart` (`dispose`), `app/lib/src/features/window/app_windows.dart` (doc), `app/test/features/sync/leave_sheet_model_test.dart`, `app/test/features/projects/projects_window_test.dart`, `app/test/features/home/project_graph_host_test.dart`, `_bmad-output/implementation-artifacts/design_system/components/controls/feedback.card.html`, `_bmad-output/implementation-artifacts/design_system/readme.md`.

**Follow-up review recommended: false.** This follow-up pass patched no high entry.

**Verification.** Baseline +1058 passed. Final: `cargo make test-app test/features/projects test/features/sync test/features/home test/features/window test/app test/widgetbook test/l10n test/architecture` +1737 passed; `cargo make --allow-private test-dart-analyze` 0 findings; `dart format --set-exit-if-changed` 0 changed. Witnesses for every change are listed above. The catalogue was checked with Marionette. The full gate is left to the story loop.

**Residual risks**

- The running app was not checked with a real clone and ⌘Q (unticked manual task; deferred).
- A clone that outlived its Projects window, with neither a project window nor a Projects window open, has no window to show its quit sheet on. Since the follow-up pass a reopened Projects window shows it.
- A Projects window opened again closes with a question about the clone of the one that went. A Retry on a failed sheet after the Projects window went does nothing. Both are rare; the triage log has the reasons.
- With a push and a clone, the front window is the key window. When neither is key (Settings in front, app inactive), the sheet shows on the project window.
- A quit that takes over a Projects close sheet answers that close with no. A Cancel of the quit then leaves the Projects window open.
- The DS Window card's viewport (1500×2130) is estimated, not rendered.
