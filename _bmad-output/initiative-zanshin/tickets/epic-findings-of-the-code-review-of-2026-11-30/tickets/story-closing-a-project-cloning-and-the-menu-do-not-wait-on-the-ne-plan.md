---
title: 'Closing a project, cloning and the menu do not wait on the network or act on the wrong window'
type: bugfix
ticket: '3'
created: '2026-12-01'
status: done
baseline_revision: '47bc9f48bee9a5df3ecd9a299957c3b501036d17'
route: full
route_source: auto
risk: high
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/project-context.md'
  - '{project-root}/_bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-closing-a-project-cloning-and-the-menu-do-not-wait-on-the-ne.md'
  - '{project-root}/_bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md'
  - '{project-root}/_bmad-output/implementation-artifacts/design_system/components/window/window.card.html'
warnings: [oversized]
deferred:
  - summary: >-
      Question for Ralph: the close prompt during a creation (init, convert) reads "Close while the project is created?" with the folder as body (the story fixes only the buttons). Keep this wording? (Recommendation: keep it; it matches the clone prompt and names the folder being created.)
    resolved: >-
      2026-12-02 — decided (Ralph): keep the wording.
  - summary: >-
      DS publish: the ConfirmDialog three-button variant and the Window card's close-prompt row are in the repo-kept design_system/ only. Publish them with the design-artifacts skill (A, then B for the canvas). The hand-edited ConfirmDialog block in _ds_bundle.js keeps its old source hash; build_ds.py may report it.
    resolved: >-
      2026-12-02 — done: published to the DS artifact (version 67) and the design canvas, with 14.18 and 14.20.
  - summary: >-
      Running-app check: in the real app, close and switch a project while a fetch to an unreachable remote runs (both return at once, the fetch is cancelled), and press ⌘⌫ with Projects key (graph unchanged). Not run unattended: it needs a hand-made repository with a remote that never answers.
    resolved: >-
      2026-12-02 — done (Claude, Marionette and Computer Use): switch and close during the fetch return at once
      with jj.cancelled; ⌘⌫ with Projects key leaves the graph and the op log unchanged. Two new findings went to
      Stories 14.28 (assertion on switch with the inspector open) and 14.29 (a remote poll at open holds the project).
  - summary: >-
      Quitting the app (⌘Q, the app's exit request) while a clone or a pending Close When Done runs neither asks nor
      waits; only the Projects window's red button and ⌘W go through the new close prompt.
    evidence: |-
      The exit path asks AppWindows.mayClose (app_exit_handler.dart) and the close guards hold no clone state; the
      clone's CloneTicket is never consulted. Pre-existing: this change did not touch the quit path. Settle by
      quitting during a clone in the running app.
    location: >-
      app/lib/src/app/app_exit_handler.dart, app/lib/src/features/projects/projects_window.dart
    severity: medium
    resolved: >-
      2026-12-02 — handed on: Story 14.26 (quitting during a clone asks; decided by Ralph).
  - summary: >-
      Question for Ralph: Edit › Undo and Redo still act on the open project while Projects (or Settings) is key; ⌘Z
      there with no text field focused runs `jj undo` on the project. Gate them by the key window as Change, Go and
      View now are? (Recommendation: yes, the same `projectKey` gate; a one-line change per item plus a menu test.)
    evidence: |-
      `_undoRedoGroup` (app_menu_model.dart) checks only `m.undoable` / `m.redoable`, not `m.projectKey`. The story's
      item list (Change, Fetch, Push…, Go, the View graph items) leaves Edit out and the plan kept Undo/Redo as they
      were, so this is pre-existing behaviour, not caused by this change.
    location: >-
      app/lib/src/app/menu/app_menu_model.dart (_undoRedoGroup)
    severity: medium
    resolved: >-
      2026-12-02 — handed on: Story 14.25 (Undo and Redo act only on a key project window; decided by Ralph).
---

<intent-contract>

## Intent

**Problem:** Closing or switching a project waits on the old repository's fetch, poll or push and cancels nothing (A1, high); a clone holds the session's queue and the Projects window closes under it (A2); uncaught async errors miss the log (A3); Change/Go/graph-View items act while another window is key (A4); a non-FFI push error leaves the push sheet pushing (A5); the "Opened" toast's Track outlives its repository (A6); the sheet's Fetch fix-it bypasses `SyncModel` (A7); "1d ago" can be older than "yesterday" (D22); an idle Projects window's "last opened" labels never refresh (D23).

**Approach:** Fix each in the code that owns it, test-first, with a witness at the level of the defect. Stand-ins the witnesses lean on (`FakeRemoteSync`, `FakeProjectRepo`) first get the real thing's rules.

## Boundaries & Constraints

**Always:** Every behaviour change has a witness seen red without the change (TDD; else revert the change for one run) — list it under Verification › Witnesses with the failure line. Widget defects: the test taps/types into the control and reads the control. New UI strings go through `app/lib/l10n/app_en.arb` (run `flutter gen-l10n` in `app/`); `zanshin_ui` strings through `zs_en.arb`. A finding that does not reproduce gets no fix and goes into `## Auto Run Result` with its reason. A UI wording choice the story leaves open goes into `deferred:` as a question for Ralph.

**Never:** The worker side of close (`_NetworkScheduler`, `CloseRepoCommand` queuing — 14.7). The clone form's own Cancel. Menu behaviour while the project window is key. What a successful fetch/poll/push does. Splitting `projects_tree.dart`, `projects_window.dart`, `push_sheet.dart` (14.13). Push-sheet Allow/rename/keys (14.18). No full gate (`cargo make test`, `test-full`, `coverage`) — targeted checks only.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|---|---|---|---|
| Close during fetch | project open, fetch held | `closeProject()` returns while fetch and `repo.close()` are held; `cancel fetch` logged; `close <path>` requested | fetch ends `jj.cancelled`, no toast after dispose |
| Switch during poll/push | poll or push held | `open(other)` returns; old call cancelled | cancelled push = `PushFailureKind.cancelled` |
| Clone runs | clone held | `open`/`closeProject`/`open(other)` complete at once | clone still switches when it ends |
| Close Projects during clone | red button / ⌘W | dialog "Close while the clone runs?", body `‹url› into ‹folder›`, Stop Clone / Close When Done / Keep Open (focus; Esc) | Stop = ticket cancel + close; Done = close on end; fail after Done = stays open with error |
| Close Projects during init/convert | red button | same dialog, no Stop | as above |
| Close Projects idle | red button | window closes at once (unchanged) | — |
| Zone error | uncaught async error | SEVERE record via `forwardLogRecord` | falls back to `dart:developer` only when FFI is down |
| Projects key | ⌘⌫, ⌘J, ⌘1 … | Change, Fetch, Push…, Go, Free/Compact/Detailed Cards/Group Stacks/Show Minimap disabled; graph unchanged | main key: enabled as before |
| Push throws non-FFI | `StateError` from push | sheet leaves `pushing`, shows error note | — |
| Switch with "Opened" toast | toast with Track, then switch/close | toast gone | — |
| Sheet Fetch fix-it | fix-it pressed | `SyncModel.fetching` true while it runs, badge cleared, dot syncing | failure = the project fetch's toast |
| Relative time | Sun 23:00 seen Tue 00:30 | "2d ago"; 30 h at 14:30 → "yesterday"; 39 h → "2d ago" | — |
| Idle Projects | clock +1 min, no model change | "last opened" labels re-read | — |

</intent-contract>

## Code Map

- `app/lib/src/features/projects/project_session.dart` -- `_switchTo` (line ~452 `await _closeRepo(old)`) and `_close` (~469) await the handle close in the `_serial` queue → make both `unawaited(_closeRepo(...))`. `clone()` (~156) wraps the whole `_clone` in `_serial`: ask `mayLeave` first, run `_repos.clone` outside the queue, then `_serial(() => _switchTo(...))`.
- `app/lib/src/features/sync/sync_model.dart` -- `fetch`, `poll`, `pushNow` start `NetworkOperation`s; `dispose` cancels nothing. Track running ops; `dispose` calls `cancel()` on each. Disposed synchronously when the session notifies: `ProjectGraphHostViewModel._sync` → `_drop` → `ProjectScope.dispose` (`project_graph_host_view_model.dart`, `project_scope.dart`).
- `app/lib/src/features/sync/push_sheet_model.dart` -- `push()` catches only `ZanshinFfiException` (A5): also catch `Object`, wrap as `ZanshinFfiException('ffi.unknown', '$error')` (existing pattern: `list_model.dart:239`). `fetchAndReplan` calls `_sync.fetch()` directly (A7): take a required `fetch` callback (`AsyncCallback`) that `SyncModel.openPush` passes as its own `fetch`. `dispose` cancels the running push and dry runs.
- `app/lib/src/features/home/home_page_view_model.dart` -- `_report` shows the "Opened" toast with Track bound to the repo at report time; dismiss shown report toasts when `_session.repo` is no longer that repo (listen to the session from `showOpenReports`, remove in `dispose`). `ShellToasts.dismiss/shows` exist.
- `app/lib/main.dart` -- zone handler (lines 89-95) only `developer.log`s. Move the handler to a small file (e.g. `app/lib/src/app/uncaught_error.dart`, top-level function taking an optional `ValueSetter<LogRecord> forward = forwardLogRecord`) that forwards a SEVERE `LogRecord` (logger `zanshin`), as `FlutterError.onError` above it does.
- `app/lib/src/app/menu/app_menu_model.dart` -- `_menuState()` / `_MenuState`: add whether the key window is `mainWindowKey` (`_keyWindow`); with another (or no) key window, `change()`, `goTo()`, Go › Selection/Working Copy, `_syncGroup` (Fetch, Push…) and the View graph items (Free, Compact, Detailed Cards, Group Stacks, Show Minimap) are null. Leave Undo/Redo, Find, Reload, Edit Configurations, Zoom and the window items as they are.
- `app/lib/src/features/projects/relative_time.dart` -- `lastOpenedLabel`: from 24 h on count calendar days (local dates, compared as `DateTime.utc(y, m, d)` so DST cannot shift the count); 1 → "yesterday", then days/weeks/months/years from that calendar-day count. Used by `projects_tree.dart:1930` and `undo_timeline_rail_item.dart:83,361`.
- `app/lib/src/features/projects/projects_window.dart` -- `_Main` passes `now: DateTime.now()` (line ~1185, D23). Controller: hold `_now` from a `Clock` (`app/lib/src/clock.dart`; default `DateTime.now`, set by the widget's new optional `@assisted Clock? clock`), refresh it with a 1-minute `Timer.periodic` that notifies; cancel in `dispose`. Same pattern as `UndoTimelineModel` (`undo_timeline_model.dart:22-27`). Item 3: inject `AppWindows windows` into `ProjectsWindow`; the controller sets `windows.setCloseHandler(projectsWindowKey, _closeRequested)` in `_attach`, clears it in `dispose`. Running work: `_cloneTicket` (clone, `_submitClone` ~979) and an `_offer` with `busy` and kind convert/init (`_confirm` ~810). Nothing running → `windows.close(projectsWindowKey)` (today's behaviour). Show the prompt as the other sheets of this window are shown (`_question`/`_offer` pattern).
- `packages/zanshin_ui/lib/src/controls/zs_confirm_dialog.dart` -- two buttons today. Add an optional secondary button (`secondaryLabel` + `onSecondary`, `ZsButtonVariant` secondary/plain) and make `confirmLabel`/`onConfirm` optional; without a confirm button focus starts on Cancel. Footer order: hint, Cancel, secondary, confirm.
- `app/lib/src/features/window/app_windows.dart` -- `setCloseHandler`, `close`, `requestClose`; `projectsWindowKey`.
- `app/test/helpers/fake_remote_sync.dart` -- `_operation` passes `cancel: () async {}` (T8). Make `cancel` log `cancel <entry>` (the call's own log entry, e.g. `cancel fetch`, `cancel changes origin`, `cancel <push request>`) and end a still-held call as the worker does: fetch/poll throw `ZanshinFfiException('jj.cancelled')`, a push answers `pushResult` with `PushFailure(kind: PushFailureKind.cancelled, …)`; a cancel after the call ended changes nothing else.
- `app/test/helpers/fake_projects.dart` -- `FakeProjectRepo.close()` answers at once and `read`/`trackBookmarks` work after it (T39): add `FakeProjectRepos.closeGate` (holds `close()`), and make `read`/`trackBookmarks` throw `ZanshinFfiException('ffi.invalid_handle')` once closed.
- `app/test/features/home/home_page_test.dart` -- `pumpHome` lacks `remoteSyncs:` (`TestModule(remoteSyncs:)` exists in `app/test/helpers/test_component.dart`). Lines ~521-538 expect Track on the old repo after a switch (T30): change to "the toast is gone".
- `app/test/app/menu/app_menu_model_test.dart` -- `_Rig.bindGraph` never focuses a window (T31): make it `focus(mainWindowKey)`; add a Projects-key test.
- `app/test/features/projects/relative_time_test.dart` -- `(39 h, '1d ago')` (T29) becomes `'2d ago'`.
- `app/test/features/projects/projects_window_test.dart` -- `_Rig.pump` builds `ProjectsWindow(...)` directly: pass an `AppWindows` subclass that records `setCloseHandler`/`close` (pattern: `_Windows` in `app/test/features/sync/push_window_test.dart:35-49`) and a settable clock.
- `app/widgetbook/demo_projects_window.dart`, `app/widgetbook/folders/projects.dart`, `app/widgetbook/folders/sync.dart:608` -- construct `ProjectsWindow`/`PushSheetModel`; follow the new parameters; add a Projects use case that shows the close prompt open (Marionette cannot open it by red button).
- Generated DI: `app/lib/main.inject.dart`, `app/test/helpers/test_component.inject.dart` -- regenerate with `dart run build_runner build --delete-conflicting-outputs` in `app/` after changing `ProjectsWindow`'s constructor; commit them.

## Tasks & Acceptance

**Execution:**
- [x] `app/test/helpers/fake_remote_sync.dart`, `app/test/helpers/fake_projects.dart` -- give the stand-ins the worker's rules (cancel, held close, closed handle) -- the A1/A6 witnesses lean on them.
- [x] `app/lib/src/features/projects/project_session.dart` (+ `app/test/features/projects/project_session_test.dart`) -- close/switch do not await the old handle's close; clone runs outside the queue -- A1, A2.
- [x] `app/lib/src/features/sync/sync_model.dart`, `push_sheet_model.dart` (+ their tests) -- dispose cancels running calls; push catches every error; Fetch fix-it through `SyncModel.fetch` -- A1, A5, A7.
- [x] `app/test/features/home/home_page_test.dart` -- end-to-end witness: open a project with a held fetch through `remoteSyncs:`, close and switch return, `cancel fetch` logged.
- [x] `app/lib/src/features/home/home_page_view_model.dart` (+ home page test) -- toast goes with its repository -- A6.
- [x] `app/lib/main.dart` + new `app/lib/src/app/uncaught_error.dart` (+ test) -- uncaught errors through the façade -- A3.
- [x] `app/lib/src/app/menu/app_menu_model.dart` (+ test) -- graph items only with the project window key -- A4.
- [x] `app/lib/src/features/projects/relative_time.dart` (+ test) -- calendar days -- D22.
- [x] `packages/zanshin_ui/lib/src/controls/zs_confirm_dialog.dart` (+ its test) -- secondary button, optional confirm.
- [x] `app/lib/src/features/projects/projects_window.dart`, `app/lib/l10n/app_en.arb` (+ projects window tests, regenerated DI and l10n) -- clock + minute tick (D23); close prompt for clone and creation (items 3, 3a).
- [x] `app/widgetbook/...` -- follow constructors; use case with the close prompt open.
- [x] DS: load the `design-artifacts` skill and follow it: the ConfirmDialog card records the three-button variant and the Projects window card shows the close prompt. If publishing to claude.ai is not possible unattended, update the repo-kept files and put the publish step in `deferred:`.
- [ ] Visual check (project-context.md, UI tooling): run the catalogue, open the new use case and the confirm dialog with `zanshinCatalogue.open`, screenshot, compare with the DS card. High-risk check: in the running app (Marionette), close and switch a project while a fetch to an unreachable remote runs; press ⌘⌫ with Projects key and see the graph unchanged. If the app cannot be run unattended, say so in Implementation Notes and add a `deferred:` item.

**Acceptance Criteria:**
- Given an open project whose fetch, poll or push never ends, when the user closes or switches the project, then the call returns without waiting, the network call is cancelled and the old handle's close is requested.
- Given a running clone, when the user opens, closes or switches a project, then that action completes at once.
- Given a running clone, when the user closes the Projects window, then the dialog "Close while the clone runs?" with "‹url› into ‹folder›" offers Stop Clone, Close When Done and Keep Open (focused; Esc); each behaves as the story's item 3 says, and a creation offers no Stop.
- Given an uncaught async error, when it happens, then a SEVERE record reaches the logging façade.
- Given Projects is key, when the user presses ⌘⌫ (or any Change, Go or graph View item), then the item is disabled and the graph unchanged; with the project window key they are enabled.
- Given the push sheet's push throws a non-FFI error, then the sheet is ready again and shows the error.
- Given an "Opened" toast with Track, when the project closes or switches, then the toast is gone.
- Given the sheet's Fetch fix-it runs, then `SyncModel` shows it fetching, the dot syncing and the badge clears.
- Given a time 24 h or more ago, then its label counts calendar days ("Sun 23:00" on "Tue 00:30" reads "2d ago").
- Given an idle Projects window, when a minute passes, then the "last opened" labels show the new time.

## Implementation Notes

- Stand-ins: `FakeRemoteSync.cancel` logs `cancel <entry>` and ends a held fetch/poll with `jj.cancelled`, a held push with `PushFailureKind.cancelled`; `dryRunGate` holds dry runs. `FakeProjectRepos.closeGate` holds `close()`, `read`/`trackBookmarks` throw `ffi.invalid_handle` once a close was asked for; `creationGate` holds `convert`/`init`.
- `ProjectSession`: switch and close request the old handle's close unawaited; `clone` asks `mayLeave`, runs the clone outside `_serial`, then switches in `_serial`, asking `mayLeave` again first (the open project may have been opened or edited while the clone ran); refused, the clone is only listed (`ProjectAdded`).
- Follow-up review: `_workEnded` also closes after Close When Done on `ProjectAdded`; a non-jj push failure is logged with its stack (`_logPushFailure`).
- `SyncModel` and `PushSheetModel` keep their `NetworkOperation`s in flight and cancel them on `dispose`; `PushSheetModel` plans no change row after dispose, wraps any push error as `ffi.unknown`, and its Fetch fix-it is the `fetch` callback (`SyncModel.fetch`).
- `HomePageViewModel` dismisses a shown "Opened" toast once `session.repo` is no longer its repository.
- `reportUncaughtError` (`app/lib/src/app/uncaught_error.dart`) is the zone handler: a SEVERE `LogRecord` (logger `zanshin`) through `forwardLogRecord`.
- Menu: `_MenuState.projectKey` (key window == `mainWindowKey`) gates `change`, `goTo`, Go › Selection / Working Copy, Change › Fetch / Push…, and the View graph items through their `preferences`.
- `lastOpenedLabel` counts calendar days (UTC dates) from 24 h on.
- `ZsConfirmDialog`: optional `secondaryLabel`/`onSecondary`, optional `confirmLabel`/`onConfirm`; with a secondary choice the ⌘↩ hint gives way and the buttons sit in a right-aligned `Wrap` (the widget tests' square test font overflowed a `Row`; the real font fits one line). Without a confirm button focus starts on Cancel and ⌘↩ does nothing.
- `ProjectsWindow` takes `AppWindows windows` (DI) and an assisted `Clock? clock`; the controller ticks each minute, registers the `projectsWindowKey` close handler, shows `_ClosePromptSheet` while a clone or a convert/init runs, and closes after Close When Done when the work opens or is cancelled. Catalogue: `controller.requestClose()`, use case Projects › Projects window › Close prompt; Controls › ConfirmDialog has a "three buttons" row and knob.
- DS (repo only): `ConfirmDialog.jsx` / `.d.ts` / `.prompt.md`, its `_ds_bundle.js` block by hand, the Window card's new "Closing Projects while a clone or creation runs" row, readme Sync line. The Window card was rendered in the Browser pane and checked; not published to the DS artifact (see `deferred:`).
- Visual check done in the catalogue (`flutter run -d macos -t widgetbook/main.dart`, Marionette `zanshinCatalogue.open`): `projects/projects-window/close-prompt` (Night) shows the title, the mono `‹url› into ‹folder›` body and Keep Open (focused) / Close When Done / Stop Clone on one line, as on the DS card; `controls/confirmdialog/state-matrix` (Paper) shows the "three buttons" row next to the old rows, unchanged. The high-risk check in the running app (close and switch during a fetch to an unreachable remote, ⌘⌫ with Projects key) was not run: it needs the real app with a real repository and a remote that never answers, set up by hand. The `home_page_test` end-to-end witness and the `app_menu_model_test` Projects-key test cover the same paths with the stand-ins; the real-app check is in `deferred:`.

## Plan Change Log

## Review Triage Log

### 2026-12-01 — Review pass
- verdicts: 34 findings — high 0, medium 7, low 20, false 7, maybe-false 0
- findings:
  - `[low]` `[reject]` Blind: `ZsConfirmDialog` does not tie `confirmLabel` to `onConfirm` — only a caller passing one without the other meets it; the only caller passes both or neither, and the fix is a new guard.
  - `[low]` `[reject]` Blind: the Fetch fix-it does nothing when `SyncModel.canFetch` is false — then the project's own Fetch is disabled too (stale, no fetch remotes, a fetch running whose end re-plans the sheet); rare, and the fix changes `fetch`'s contract.
  - `[false]` `[reject]` Blind: a poll's `remoteChanges` started after dispose runs on the closing project — the close is sent synchronously after the session's notify, and the worker answers any later handle command `ffi.invalid_handle`, which the poll swallows.
  - `[low]` `[reject]` Blind: a remounted Projects content's old `dispose` clears the new close handler — the app builds the content once per window; only a test remount reaches it, and the fix needs an ownership API on `AppWindows`.
  - `[medium]` `[patch]` Blind: the close sheet stays when the work ends unanswered (Stop cancels nothing, a failure's notice is lost after Close When Done) — fixed: `_workEnded` takes a still-open sheet away as Keep Open (an answered Close When Done still counts); test "a clone that fails while the sheet still asks takes the sheet away…".
  - `[low]` `[patch]` Blind: close-flow branches untested (form Cancel after Close When Done, convert, ⌘W, a null offer result) — added "Close When Done closes the window once the form's Cancel stopped the clone"; convert shares the init path, ⌘W is `requestClose` → the same handler, a null result cannot follow a busy offer.
  - `[low]` `[patch]` Blind: "0d ago" on a 25-hour fall-back day — fixed: a count below one calendar day reads in hours; test on a found fall-back day.
  - `[low]` `[patch]` Blind: the push catch-all logs only `ffi.unknown` — fixed: a non-jj failure logs its `runtimeType`; asserted in `push_sheet_test`.
  - `[low]` `[patch]` Blind: DS docs ahead of DS code (wrap claim, `.ask` without a rule, stale bundle hash) — the wrap claim is dropped; `.ask` is an unstyled wrapper (harmless); the hash is in `deferred:`.
  - `[false]` `[reject]` Blind: the plan file contradicts itself — names no defect in the code; the witness for the close group is a failing run (`redButton!` null), and the plan's status fields are set by this step.
  - `[medium]` `[defer]` Blind: quitting during a clone does not ask — pre-existing quit path, untouched; added to `deferred:`.
  - `[low]` `[reject]` Blind: no test that the "Opened" toast survives readings — `_repoChanged` keeps a toast whose repo is still `session.repo`; a report always comes from a switch, so its repo is set.
  - `[medium]` `[patch]` Edge: a clone that ends after another project opened leaves it without asking `mayLeave` — fixed: the switch step asks again when the open repository changed; refused → the clone is registered unopened, its handle closes, `ProjectAdded`; session test with a refusing `mayLeave`.
  - `[low]` `[reject]` Edge: init/convert of the clone's destination while it clones — needs the user to add the half-cloned folder by hand during the clone; a guard would add state.
  - `[low]` `[reject]` Edge: a non-FFI error from the now unawaited `repo.close()` escapes — it reaches the zone handler, which now logs it (A3); nothing waited for it.
  - `[medium]` `[patch]` Edge: Keep Open after an earlier Close When Done still closes the window — fixed: Keep Open clears the pending request; test "Keep Open after an earlier Close When Done keeps the window open…".
  - `[medium]` `[patch]` Edge: work fails while the sheet shows, then Close When Done closes and loses the notice — same root cause and fix as the Blind close-sheet row.
  - `[low]` `[reject]` Edge: old controller clears the new close handler on remount — same as the Blind remount row.
  - `[false]` `[reject]` Edge: `didUpdateWidget` keeps the close handler on an old `AppWindows` — `AppWindows` is a DI singleton; no caller hands a different one.
  - `[low]` `[patch]` Edge: "0d ago" on a fall-back day — same fix as the Blind row.
  - `[low]` `[reject]` Edge: `confirmLabel`/`onConfirm` given inconsistently — same as the Blind row.
  - `[low]` `[reject]` Edge: Fetch fix-it silent when `canFetch` is false — same as the Blind row.
  - `[false]` `[reject]` Edge: Track pressed, then a switch shows `ffi.invalid_handle` in the new project — the worker runs handle commands in arrival order, so the track runs before the close.
  - `[medium]` `[patch]` Verification gap: Close When Done after the work already ended is untested — the sheet now leaves when the work ends, so this sequence no longer arises; the new "takes the sheet away" test covers it.
  - `[low]` `[patch]` Verification gap: the `ProjectSwitchCancelled` branch of `_workEnded` is untested — test added (form Cancel after Close When Done closes the window).
  - `[low]` `[reject]` Verification gap (other): Fetch fix-it while `canFetch` is false — same as the Blind row.
  - `[false]` `[reject]` Verification gap (other): `didUpdateWidget` ignores `windows` — same as the Edge row.
  - `[low]` `[reject]` Intent: poll and push cancellation on close is shown at model level only — `SyncModel.dispose` is the one path, and the end-to-end fetch test shows the session-driven teardown reaches it.
  - `[low]` `[reject]` Intent: the close tests call the stored handler rather than the native red button — the handler is what `AppWindows` runs for both; `AppWindows`' own tests cover that routing.
  - `[medium]` `[patch]` Intent: the ConfirmDialog card (`feedback.card.html`) did not record the three-button variant — added the "Three buttons — closing Projects while a clone runs" example.
  - `[low]` `[reject]` Intent: no test that `main.dart` installs the handler — a one-line wiring visible in review; the function itself has its witness.
  - `[low]` `[reject]` Intent: graph items are grey before the first focus event (no key window) — only between launch and the first focus, when the menu is not usable anyway.
  - `[false]` `[reject]` Intent: a failed fix-it fetch now shows in the project toast, not the row — the story asks the fix-it to run "as the project's fetch does", which toasts its failure.
  - `[false]` `[reject]` Intent: the broad calendar-day reading also moves week/month/year boundaries — item 9 asks the label to count calendar days from 24 h on; that is the reading.

### 2026-12-02 — Review pass (follow-up)
- verdicts: 44 findings — high 0, medium 4, low 34, false 6, maybe-false 0
- findings:
  - `[medium]` `[defer]` Blind: Edit › Undo/Redo is not gated by `projectKey`, so ⌘Z in Projects undoes the project's operation — real (`_undoRedoGroup` checks only `undoable`), but pre-existing and outside the story's item list; the plan kept Undo/Redo as they were. Added to `deferred:` as a question for Ralph.
  - `[low]` `[patch]` Blind: Keep Open cannot keep the window open after a successful clone (the window coordinator closes Projects on every open), and the test "Keep Open after an earlier Close When Done keeps the window open when the clone opens" asserts what the app does not do — the test now ends the clone with the form's Cancel, where Keep Open and Close When Done really differ; red with the Keep Open reset removed: `Expected: empty Actual: ['projects']`.
  - `[false]` `[reject]` Blind: `_workEnded` has no `_disposed` guard after `await _handle(...)` — for `ProjectOpened` `_handle` returns without awaiting, so `_workEnded` runs one microtask later; the coordinator's close waits behind `_ready`, `_serial` and `_ensureProjectWindow`, and the controller is disposed only after the window goes.
  - `[medium]` `[patch]` Blind: the clone's switch skips the leave guard when the same project stayed open, so edits made during a long clone are left without asking — the switch step now always asks `mayLeave` (the `left` identity check is gone); test "a clone asks again before it leaves the project that stayed open while it ran", red with the old condition: `Expected: <Instance of 'ProjectAdded'> Actual: <Instance of 'ProjectOpened'>`.
  - `[low]` `[reject]` Blind: the clone's start runs outside `_serial`, so its Discard prompt can show beside a queued open's, and the session no longer stops two clones — needs an open started while the clone's own prompt is up; only the Projects form starts clones and `_cloneBusy` holds it to one; the fix adds sequencing.
  - `[low]` `[reject]` Blind: unawaited closes allow two handles on one repository (A → B → A) — jj merges concurrent operations on one repository, and the old handle only finishes a cancelled call; the order of close against later commands is the worker's (14.7), which the intent excludes.
  - `[low]` `[reject]` Blind: the Fetch fix-it lost its error row and does nothing while `canFetch` is false — carried: same claims as the earlier canFetch row (rejected) and the "failure shows in the project toast" row (false).
  - `[low]` `[patch]` Blind: the push catch-all drops the stack trace of a non-jj error — a failure that is not jj's is now logged with its stack (`_logPushFailure`), still without its text; `push_sheet_test` asserts the record's `stackTrace` is set and `error` is null (not mutation-run: without the stack argument `LogRecord.stackTrace` is null by default).
  - `[low]` `[reject]` Blind: `ZsConfirmDialog` no longer pairs `confirmLabel` with `onConfirm` (and ⌘↩ decides by one, the footer by the other) — carried: same claim as the earlier pairing row; the only caller passes both or neither.
  - `[low]` `[reject]` Blind: ⌘↩ still runs Stop Clone while its hint is hidden; the DS JSX lets plain ↩ confirm from the secondary button — ⌘↩ confirms in every `ZsConfirmDialog`, the app's convention; the hint gave way for room only; the JSX is the DS reference and no shipped dialog has a non-destructive three-button form.
  - `[low]` `[reject]` Blind: `dispose` clears the Projects close handler without checking whose it is — carried: same as the earlier remount row.
  - `[false]` `[reject]` Blind: dismissing the "Opened" toast on a switch drops Story 11.22's Track-after-switch — the intent names the Track outliving its repository as defect A6 and its matrix says "toast gone".
  - `[low]` `[reject]` Blind: DS artifacts half-synced (bundle hash, `.ask` class, hard-coded `.dim-over` sizes) — the hash is already in `deferred:` and `.ask` is carried; the `.dim-over` sizes belong to a static card demo that follows the window's current size.
  - `[low]` `[reject]` Blind: the minute tick is not aligned to the minute and runs while the window is hidden — labels have minute resolution; a rebuild a minute is cheap; pausing needs visibility tracking.
  - `[low]` `[reject]` Blind: a second ⌘W during the close sheet's exit is lost; "1d ago" can no longer be produced; 25 h can jump from "23h ago" to "2d ago" — pressing again works; an unused plural branch is harmless; the jump is the intent's calendar-day rule ("Sun 23:00" on "Tue 00:30" reads "2d ago").
  - `[low]` `[reject]` Edge: Stop Clone pressed, then the clone ends during the sheet's exit animation, and `_workEnded` turns the choice into Keep Open — only within the exit animation; an opened clone closes Projects through the coordinator anyway, and a failed one keeps its notice (Stop's cancel never reached it).
  - `[low]` `[reject]` Edge: with a creation and a clone running together, the first to end after Close When Done closes the window — needs both to run at once, and an open closes Projects through the coordinator's pre-existing rule either way.
  - `[low]` `[patch]` Edge: a clone that ends as `ProjectAdded` (leaving a project opened meanwhile was refused) after Close When Done leaves the window open and forgets the request — `_workEnded` now closes on `ProjectAdded` too; test "Close When Done closes the window when the clone is only listed: leaving a project was refused", red without it: `settings writes not done after 10002 ms` (`Expected: true Actual: <false>`).
  - `[low]` `[reject]` Edge: Close When Done answered while the finished creation's offer sheet animates out closes at once and loses a failure notice — only within the offer sheet's exit animation; the fix needs a new running flag.
  - `[low]` `[reject]` Edge: an old controller's `dispose` clears the new close handler — carried: same as the earlier remount row.
  - `[false]` `[reject]` Edge: `didUpdateWidget` keeps a stale `AppWindows` or clock — carried for `windows` (a DI singleton); the clock is set only by the catalogue and tests, which never rebuild with another.
  - `[low]` `[patch]` Edge: `left` is captured after the clone's `mayLeave`, so a project opened during that prompt is left without asking — same root cause as the Blind leave-guard row: `left` is gone and the switch always asks.
  - `[low]` `[reject]` Edge: `_registry.add` throwing in the refused branch leaks the clone's handle — a failing settings write is not shown reachable there; the fix adds a try/finally.
  - `[low]` `[reject]` Edge: a non-FFI error from the unawaited `repo.close()` escapes — carried: it reaches the zone handler, which logs it (A3).
  - `[low]` `[reject]` Edge: Fetch fix-it silent while `canFetch` is false — carried.
  - `[low]` `[reject]` Edge: `confirmLabel`/`onConfirm` given inconsistently — carried.
  - `[medium]` `[defer]` Edge: ⌘Z / ⌘⇧Z in Projects or Settings undoes a graph operation — same as the Blind Undo/Redo row; in `deferred:`.
  - `[medium]` `[patch]` Verification gap: Change › Squash's own `projectKey` gate (the bound squash sheet) is not exercised; the Projects-key test bound no squash — the test now binds `squash:` and asserts nothing was squashed; red with the gate dropped: `Expected: false Actual: <true>` (`Squash kmnvxoqp into Parent while Projects is key`).
  - `[low]` `[patch]` Verification gap: the close sheet during a conversion is untested (only init) — test "during a conversion it asks without Stop; Close When Done closes once the project opens", red with `_OfferKind.convert` dropped from `_whileRunning`: `Found 0 widgets with text "Close while the project is created?"`.
  - `[low]` `[patch]` Verification gap (other): `ProjectAdded` after Close When Done keeps the window open — same as the Edge `ProjectAdded` row.
  - `[false]` `[reject]` Verification gap (other): each Fetch fix-it plans twice (`SyncModel.fetch`'s `finally` plus `_fix`) — `replan()` is a no-op while `_fixing` is set (`_busy` includes `_fixing != null`); the failed-fetch-as-success half is carried (false).
  - `[low]` `[reject]` Verification gap (other): the push-sheet test helper's `fetch` rethrows jj failures unlike `SyncModel.fetch` — test-only; no test drives a failing fix-it fetch through it.
  - `[low]` `[reject]` Intent: A1's cancel is driven by the widget lifecycle; poll and push cancellation on switch are shown at model level only — carried.
  - `[low]` `[reject]` Intent: `closeGate` is independent of the held fetch, so the witness does not model "close waits on the call" — the witness shows the session waits on neither; tying the close to the running call is the worker's (14.7).
  - `[low]` `[reject]` Intent: the close-sheet tests call the stored handler, not the red button or ⌘W — carried.
  - `[low]` `[patch]` Intent: the Keep Open test asserts a state the production coordinator contradicts — same as the Blind Keep Open row.
  - `[false]` `[reject]` Intent: the clone's re-ask and `ProjectAdded` fallback go beyond the matrix — names no defect; it is the session's leave guard, asked before every switch.
  - `[low]` `[reject]` Intent: A3's witness runs the extracted function, not `main.dart`'s wiring — carried.
  - `[low]` `[reject]` Intent: A4's test reads item state rather than pressing shortcuts, and its "graph unchanged" check holds trivially — an item without `onSelected` is disabled and its shortcut does not fire; the enabled checks fail without the change.
  - `[low]` `[reject]` Intent: A6 dismisses every report toast on a repository change, not only those with Track — a creation's warnings belong to the closed repository too.
  - `[low]` `[reject]` Intent: A7's witness calls `fetchAndReplan` instead of tapping the fix-it, and its failure half is not witnessed — the routing lives in `SyncModel.openPush`; `SyncModel.fetch`'s failure toast has its own tests.
  - `[false]` `[reject]` Intent: calendar days also drive week/month/year — carried.
  - `[low]` `[reject]` Intent: labels now read a cached "now" that a model change does not refresh — at most one minute stale, the tick's resolution.
  - `[low]` `[patch]` Witness check (dispatch): the Witnesses entry "Close When Done closes the window once the form's Cancel stopped the clone" had no failure line — mutation run (`ProjectSwitchCancelled` dropped from `_workEnded`): `settings writes not done after 10002 ms` (`Expected: true Actual: <false>`); line added to Witnesses.

## Design Notes

- Close of the old handle stays requested right away; only the session stops awaiting it. The worker still runs `CloseRepoCommand` after the (now cancelled) call — that is the "closed once it has ended" part, and why 14.7 stays untouched.
- Cancel is best effort: `NetworkOperation.cancel` is a no-op after the call ended. `SyncModel` keeps a `Set<NetworkOperation<Object?>>` of calls in flight (add on start, remove in `whenComplete`); `dispose` cancels each, unawaited.
- Clone outside the queue keeps the order of the creation's end: the switch to the clone still runs in `_serial`, after whatever the user did meanwhile.
- Prompt copy (decision 14.d, Notes of the story): title "Close while the clone runs?", body "‹url› into ‹folder›" (folder via `displayPath`), buttons "Stop Clone" (destructive confirm), "Close When Done" (secondary), "Keep Open" (cancel label; focus; Esc). For a creation the story fixes only the buttons: use the title "Close while the project is created?" and the folder as body, and add a `deferred:` question for Ralph on that wording.
- Close When Done: remember it; when the clone/creation ends — opened, only listed (`ProjectAdded`) or cancelled → `windows.close(projectsWindowKey)`; failed or refused → stay open (the notice already shows the error) and forget the request.

## Verification

**Commands:**
- `cd app && flutter test test/features/projects test/features/sync test/features/home test/app/menu test/app` -- expected: all pass
- `cd app && flutter test` -- expected: all pass (constructor changes reach catalogue and smoke tests)
- `cd packages/zanshin_ui && flutter test` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` and `cargo make --allow-private test-ui-analyze` -- expected: no findings
- `dart format --set-exit-if-changed app packages/zanshin_ui` (respecting the repo's line length config) -- expected: clean
- `cd app && flutter gen-l10n` and `dart run build_runner build --delete-conflicting-outputs` -- expected: generated files committed, no diff after a second run

**Witnesses:** (test name — the failure line seen without the change)
- `project_session_test` "a switch and a close return while the old handle's close waits on its running call" — `TimeoutException after 0:00:05.000000: Future not completed` (A1).
- `project_session_test` "a running clone holds no open, close or switch; it still opens when it ends" — `TimeoutException after 0:00:05.000000: Future not completed` (A2).
- `home_page_test` "a switch and a close during a fetch that never ends return at once and cancel the fetch" — `settings writes not done after 10004 ms of real time` with `project_session.dart` reverted (A1 end to end).
- `sync_model_test` "dispose … cancels a running fetch / poll / pushNow" — `Expected: true Actual: <false>` (the call never ended) (A1).
- `push_sheet_model_test` "dispose … cancels the running push" and "… cancels the dry runs still out and plans nothing more" — `TimeoutException after 0:00:30` with the cancel loop disabled; the second also red with the `_disposed` guard before the change plan removed (A1).
- `push_sheet_test` "a push that fails with an error that is not jj's leaves pushing and shows it" — `Bad state: the worker is gone` thrown out of the test (A5).
- `sync_model_test` "the sheet's Fetch fix-it runs as the project's fetch: fetching, the dot syncing, the badge cleared" — `Expected: true Actual: <false>` on `rig.model.fetching` (A7).
- `home_page_test` "the \"Opened\" toast with Track goes with its repository on a switch / on closing the project" — `Expected: no matching candidates … Found 1 widget with a semantics identifier` (A6; replaces the old Track-after-switch test, T30).
- `uncaught_error_test` "an asynchronous error no code catches reaches the logging façade as a SEVERE record" — red with the handler as `developer.log` only (`records.single` on an empty list) (A3).
- `app_menu_model_test` "with Projects key the Change, Go and graph View items are grey; …" — `Expected: false Actual: <true>` / `New Change while Projects is key` (A4; `_Rig.bindGraph` now focuses the project window, T31).
- `relative_time_test` "39:00:00 ago reads \"2d ago\"" and "from 24 hours on it counts calendar days …" — `Expected: '2d ago' Actual: '1d ago'` (D22, T29).
- `projects_window_test` "a minute later an idle window shows the new \"last opened\" times" — `Found 0 widgets with text "3h ago"` with `_Main` still on `DateTime.now()` (D23, T43).
- `projects_window_test` group "closing the window" (red button with nothing running, Keep Open/Esc, Stop Clone, Close When Done, failure after Close When Done, creation without Stop) — new behaviour; without the change no close handler is registered (`redButton!` is null).
- Review fixes: `projects_window_test` "a clone that fails while the sheet still asks takes the sheet away …" — `Expected: no matching candidates` (the sheet stayed); "Keep Open after an earlier Close When Done …" — `Expected: empty Actual: ['projects']`; "Close When Done closes the window once the form's Cancel stopped the clone" — covers the `ProjectSwitchCancelled` branch. `project_session_test` "a clone that ends after another project opened asks to leave it …" — `Expected: <1> Actual: <0>`. `relative_time_test` "over 24 hours on the same date of a fall-back day reads in hours" — `Expected: '24h ago' Actual: '0d ago'` (skipped where the local zone has no daylight saving). `push_sheet_test` "a push that fails with an error that is not jj's …" — `Actual: ['the push failed: ffi.unknown']`.
- `zs_confirm_dialog_test` "a secondary choice sits between Cancel and the confirm button …", "without a confirm button focus starts on Cancel …" — compile error `No named parameter with the name 'secondaryLabel'` before the change.
- Follow-up review fixes (each red under a mutation of the line it witnesses, then reverted):
  - `projects_window_test` "Keep Open after an earlier Close When Done keeps the window open when the form's Cancel stops it" (replaces "… when the clone opens", which the window coordinator contradicts in the app) — Keep Open's reset removed: `Expected: empty Actual: ['projects']`.
  - `projects_window_test` "Close When Done closes the window when the clone is only listed: leaving a project was refused" — `ProjectAdded` dropped from `_workEnded`: `settings writes not done after 10002 ms` (`Expected: true Actual: <false>`).
  - `projects_window_test` "Close When Done closes the window once the form's Cancel stopped the clone" — `ProjectSwitchCancelled` dropped from `_workEnded`: `settings writes not done after 10002 ms` (`Expected: true Actual: <false>`).
  - `projects_window_test` "during a conversion it asks without Stop; Close When Done closes once the project opens" — `_OfferKind.convert` dropped from `_whileRunning`: `Found 0 widgets with text "Close while the project is created?"`.
  - `project_session_test` "a clone asks again before it leaves the project that stayed open while it ran" — the re-ask skipped for the project that stayed open: `Expected: <Instance of 'ProjectAdded'> Actual: <Instance of 'ProjectOpened'>`.
  - `app_menu_model_test` "with Projects key the Change, Go and graph View items are grey; …" (now binds the squash sheet) — Squash's `projectKey` gate dropped: `Expected: false Actual: <true>` (`Squash kmnvxoqp into Parent while Projects is key`).
  - `push_sheet_test` "a push that fails with an error that is not jj's …" — asserts the log record carries the stack and no error text; not mutation-run (a `warning` without a stack leaves `LogRecord.stackTrace` null).

**Manual checks:**
- Catalogue: the Projects close-prompt use case matches the DS card; Esc and Keep Open close the dialog only.
- Running app: close/switch during a fetch to an unreachable remote returns at once; ⌘⌫ with Projects key does nothing to the graph.

**Checks run (no full gate, per the run's gate rule):**
- `flutter test` in `app/` — 3016 passed, 8 skipped (after the review fixes; 3011 before them).
- `flutter test test/features/projects test/features/sync test/features/home test/app` in `app/` — 625 passed (before the review fixes).
- `flutter test` in `packages/zanshin_ui` — 529 passed.
- `cargo make --allow-private test-dart-analyze` — 0 findings; `cargo make --allow-private test-ui-analyze` — 0 findings.
- `dart format --set-exit-if-changed app packages/zanshin_ui` — 0 changed.
- `flutter gen-l10n` and `build_runner` run twice by the implementer — identical output.
- Catalogue (Marionette `zanshinCatalogue.open`): `projects/projects-window/close-prompt`, `controls/confirmdialog/state-matrix` compared with the DS cards. Running-app high-risk check not run (see `deferred:`).
- No Rust, FFI, schema or jj verb changed: no cargo, codegen or parity-oracle run needed.
- Follow-up review pass (2026-12-02), after its fixes:
  - `flutter test` in `app/` — 3019 passed, 8 skipped (before the push-log helper was moved for `member_ordering`).
  - `flutter test test/features/sync test/features/projects test/app` in `app/` — 591 passed, 6 skipped (after the last edit).
  - `flutter test test/features/projects/projects_window_test.dart --plain-name "closing the window"` — 11 passed; `project_session_test.dart` — 53 passed.
  - `cargo make --allow-private test-dart-analyze` — 0 findings (one `avoid_long_functions` and one `member_ordering` finding on the way, fixed).
  - `dart format --set-exit-if-changed app packages/zanshin_ui` — 0 changed.
  - `packages/zanshin_ui`, l10n and DI untouched by this pass: no `zanshin_ui` test, `gen-l10n` or `build_runner` run.

## Auto Run Result

Status: built

**Summary:** Every finding the story owns reproduced and is fixed with a witness (none was closed as not reproducing). Closing or switching a project no longer waits for the old handle's close, and disposing the project's sync cancels its fetch, polls and pushes (A1). A clone runs outside the session queue and asks again before leaving a project opened meanwhile (A2). Uncaught zone errors go through the logging façade (A3). Change, Go, Fetch/Push and the View graph items act only while the project window is key (A4). The push sheet leaves "pushing" on any error (A5). The "Opened" toast goes with its repository (A6). The sheet's Fetch fix-it runs `SyncModel.fetch` (A7). Relative times count calendar days from 24 h on (D22). An idle Projects window refreshes its labels each minute (D23). Closing Projects during a clone or creation asks (items 3, 3a), on a `ZsConfirmDialog` with a new secondary choice.

**Files changed:**
- `app/lib/src/features/projects/project_session.dart` — unawaited old-handle close; clone outside the queue; re-ask before leaving.
- `app/lib/src/features/sync/sync_model.dart`, `push_sheet_model.dart` — cancel in-flight calls on dispose; catch-all push failure; fix-it through the project's fetch.
- `app/lib/src/features/home/home_page_view_model.dart` — dismiss report toasts of a closed repository.
- `app/lib/main.dart`, `app/lib/src/app/uncaught_error.dart` — zone errors through `forwardLogRecord`.
- `app/lib/src/app/menu/app_menu_model.dart` — `projectKey` gating.
- `app/lib/src/features/projects/relative_time.dart` — calendar days, fall-back-day guard.
- `app/lib/src/features/projects/projects_window.dart` (+ `.factory.dart`) — clock and minute tick; close handler and close sheet.
- `packages/zanshin_ui/lib/src/controls/zs_confirm_dialog.dart` — secondary choice, optional confirm.
- `app/lib/l10n/*` — new strings; `app/lib/main.inject.dart`, `app/test/helpers/test_component.inject.dart` — regenerated DI.
- Tests and stand-ins: `fake_remote_sync.dart`, `fake_projects.dart`, and the session, sync, push sheet, home page, menu, relative time, projects window, uncaught error and confirm dialog tests.
- Widgetbook: constructors followed; Projects close-prompt use case; ConfirmDialog three-button row.
- Design system (repo-kept): ConfirmDialog `.jsx`/`.d.ts`/`.prompt.md`, `_ds_bundle.js` block, `feedback.card.html` and `window.card.html` examples, readme line.

**Review:** 34 findings — 0 high, 7 medium, 20 low, 7 false. Patched: 4 medium entries (close sheet left up when the work ends, incl. its two duplicates; clone switch skipping `mayLeave`; Keep Open not clearing Close When Done; the ConfirmDialog card) and 6 low ones (form-Cancel test, fall-back-day "0d ago", push log, DS wrap claim). Deferred: quitting during a clone does not ask (medium, pre-existing). Rejected: the remaining low and false rows, each with its reason in the Review Triage Log.

**Follow-up review (2026-12-02):** 44 findings — 0 high, 4 medium, 34 low, 6 false. The pass read each Witnesses entry against its test. Patched:
- the clone's switch now always asks `mayLeave` (medium; the Edge "`left` captured after the prompt" row shares the root cause);
- the Squash gate is tested with the bound squash sheet (medium);
- Close When Done closes after a clone that is only listed (`ProjectAdded`) (low);
- a conversion's close sheet is tested (low);
- the Keep Open witness now ends in a cancelled clone, because in the app the window coordinator closes Projects after every open (low);
- a non-jj push failure is logged with its stack (low);
- the missing failure line of the form-Cancel witness was added after a mutation run (low).

Deferred: Edit › Undo/Redo still act on the project while Projects is key (medium, pre-existing; a question for Ralph). Every rejected row has its reason in the Review Triage Log.

**Follow-up review recommended:** false. This follow-up pass patched no high entry. Patched counts: high 0, medium 2, low 5.

**Verification:** see Verification › Checks run, including the follow-up pass's own runs; all green.

**Residual risks:**
- The Visual-check task stays open in part: the running-app check (close/switch during a fetch to an unreachable remote; ⌘⌫ with Projects key) was not run; it is in `deferred:`.
- The DS is not published to its claude.ai artifact; the hand-edited `_ds_bundle.js` block keeps its old source hash (`deferred:`).
- The creation-prompt wording is a question for Ralph (`deferred:`).
- Undo/Redo gating while Projects is key is a question for Ralph (`deferred:`).
