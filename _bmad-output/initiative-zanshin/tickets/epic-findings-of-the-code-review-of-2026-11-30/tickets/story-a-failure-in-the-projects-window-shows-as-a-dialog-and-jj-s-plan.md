---
title: "A failure in the Projects window shows as a dialog, and jj's warnings about a new project as a toast in the project window"
type: bugfix
ticket: '106'
created: '2026-12-14'
status: built
baseline_revision: '2d13871931c367bd141698243752502a337a201c'
route: full
route_source: auto
risk: medium
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '_bmad-output/project-context.md'
  - '_bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-a-failure-in-the-projects-window-shows-as-a-dialog-and-jj-s.md'
  - '_bmad-output/implementation-artifacts/design_system/components/window/Window.prompt.md'
  - '_bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md'
  - '_bmad-output/implementation-artifacts/design_system/components/overlays/Toast.prompt.md'
warnings: [oversized]
deferred:
  - summary: >-
      A second offer (convert, create, the repository around a folder) overwrites the first one.
    evidence: |-
      `ProjectsWindowController._ask` sets `_offer` without a look at an offer that is still open. The first
      offer's sheet goes, and its future never completes. It needs a second offer from outside the window, such
      as File › Open Recent on a folder that is no jj repository any more, while the first offer is open. The
      code did this before this story too.
    location: >-
      app/lib/src/features/projects/projects_window.dart, _ask
    severity: low
    resolved: >-
      2026-12-14 — fixed (plan-14-106-closing-run, commit 0e497994): offers wait in a queue, and each one shows.
  - summary: >-
      Two failed opens that come before the Projects window exists share one slot, so the first one is lost.
    evidence: |-
      `ProjectSession.reportFailedOpen` writes one value, and the window takes it when its content is built. A
      second report before that replaces the first. The warnings of listed projects use a list instead. The code
      did this before this story too.
    location: >-
      app/lib/src/features/projects/project_session.dart, reportFailedOpen
    severity: low
    resolved: >-
      2026-12-14 — fixed (plan-14-106-closing-run, commit 0e497994): failed opens are kept in a list, and each one
      gets its dialog.
  - summary: >-
      A clone or creation that fails after the Projects window is gone shows its failure nowhere.
    evidence: |-
      With the window gone, `_endWork` gives a failure only to the leave sheet, and no sheet asks at that time.
      The window goes without asking when a save in Settings opens the repaired project while a clone runs
      (`_repairOpened`). Found by reading, not tried. The code did this before this story too.
    location: >-
      app/lib/src/features/projects/projects_window.dart, _endWork
    severity: medium
    resolved: >-
      2026-12-14 — fixed (plan-14-106-closing-run, commit 0e497994): the window stays open while another clone or
      creation runs, so the failure has its dialog.
  - summary: >-
      A clone that succeeds while the folder picker is open can open its project and close the window under it.
    evidence: |-
      `_mayOpenMade` looks at offers, checks, the leave sheet and failures, but not at the folder picker. Found
      by reading while the failures learned to wait for the picker, not tried. The code did this before this
      story too.
    location: >-
      app/lib/src/features/projects/projects_window.dart, _mayOpenMade
    severity: low
    resolved: >-
      2026-12-14 — fixed (plan-14-106-closing-run, commit 0e497994): a clone that succeeds behind the folder picker
      only joins the list.
---

<intent-contract>

## Intent

**Traces:** R3 (the ticket numbers its requirements 1–19; "R3-4" below is its number 4)

**Problem:** The Projects window shows failures and jj's warnings above its list, where two of them took almost half of the window.

**Approach:** A failure shows as a dialog over the Projects window, one after another. jj's warnings about a project that only joined the list always go to the project window's toast. The messages above the list go.

Terms, as in the ticket:

- **Failure:** a project that does not open, a folder that does not exist, or a failed clone, new repository or conversion. It may start in the Projects window, at the app start, in the Recent menu or with a save in Settings.
- **Listed project:** one that was cloned, created or converted and only joined the list.
- **Config failure:** a failure that a config file causes which Settings can edit.

## Boundaries & Constraints

**Always:**

- Unchanged: the wording of jj's texts and of the titles; the look and the timing of toasts; the toast about an opened project; the offers (convert, create, the repository around a folder); what the leave sheet asks.
- Removing the project from the list, or a failure of another project, still ends a pending repair.
- No failure is lost unseen: not when the window would close, and not behind another dialog.
- The code and the strings of the messages above the list go, with their tests. A test whose rule lives on is rewritten for the dialog or the toast, not deleted.
- Comments say why, in plain language, and carry no story or ticket ids. Strings go through `app/lib/l10n/app_en.arb`. Repo rules: `_bmad-output/project-context.md`.

Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**

- Change Rust code, the FFI, `ZsConfirmDialog`, how a toast looks, the questions and buttons of the leave sheet, or failures in other windows (the graph's error card, the Push window, Settings).
- Work of later tickets: links behind the bell (14.107), Ignore in the file menu (14.108), the split of the largest files (14.13).
- Publish the design system; only its repo files change.
- Edit files through Bash (`sed`, `perl`, `python`, heredocs) or run inline scripts; use Edit and Write. Run commands in the foreground only. The implementer never commits; nobody edits git config.

Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R3-1, 2 | Each kind of failure | Open; missing folder; clone; creation; conversion; one with a hint and a warning | A dialog with today's title; jj's error, hints, warnings in this order; one button "OK", which closes it (also ↩ and Esc) | A missing folder has only its title |
| R3-1 | Failure outside the window | The open at the app start or from the Recent menu fails | The dialog shows over the Projects window, also when the window only then opens | — |
| R3-3–6 | Broken config file | A config failure; ↩ | The dialog names the file and has Cancel and "Open config file" (default); it is gone before Settings shows the file; the save opens the project | A file Settings does not edit is named; the dialog has only "OK" |
| R3-7 | Still broken | The save does not repair the project | A dialog with the new reason; its "Open config file" leads to the file that is broken now | — |
| R3-8 | Cancel, then save | — | No project opens | Esc counts as Cancel |
| R3-9 | Another dialog is open | The chosen project fails while a clone's leave sheet, an offer or a list question is open | The failure's dialog shows once that one is gone | An offer that comes while a failure's dialog is open shows after it |
| R3-10 | Several folders | Three dropped folders, two fail | Two dialogs, one after the other, in the order of the failures | When one of the folders opened a project, the window closes only after the last dialog |
| R3-11 | The leave sheet showed the failure | A clone fails under "Close while …", "Open while …" or quit; Keep Open / Cancel | No second dialog | Retry that fails outside the sheet gets a dialog |
| R3-12 | The same with a config failure | A creation fails there; the window is kept open | Its dialog with "Open config file" follows | Close Anyway: no dialog, the window closes |
| R3-13 | A clone fails | — | The form keeps the URL and the folder (as today) | — |
| R3-14 | Work ends behind a failure | A clone succeeds while a failure's dialog is open or waits | Listed, the dialog stays, no switch | — |
| R3-15, 16 | Listed project with warnings | The project window is inactive, Projects stays open | No toast, no row behind the bell; both once the project window is active | Already active: at once |
| R3-17 | No project is open | — | The toast shows in the next project (as today) | — |
| R3-18 | Failure and listed project with warnings | — | Nothing between the header and the list | — |
| R3-invariant | The repair ends | After "Open config file": the project is removed from the list, or another project fails | A later save opens nothing | Failures that wait about a removed project go with it |

</intent-contract>

## Code Map

Paths are under `app/`.

- `lib/src/features/projects/projects_window.dart` -- the main production file (2323 lines).
  - Goes: `_Notice`, `_notices`, `_noticesScroll`, `_listed`, `_Offer.noted` and every `noted`/`since` parameter, `_repair`/`_repairChanged`, `_reportListed`, `_reportListedIfOpened`, `_madeNotice`, `_showNotice`, `_dismissNotice`, `_dropFailure`, and in the view `_Notices`/`_NoticeBlock`/`_NoticeText` (:2153-2285) with the `LayoutBuilder` in `_Main` (:1583).
  - Pattern to follow: `_Question` (:199), `_questionClosed` (:908) and `_QuestionSheet` (:1878): `closing`, then the action runs in `onClosed`. `_Content`'s Stack (:1451-1490) shows the sheets.
  - Failures enter through `_failedOpen` (:689, from `ProjectSession.failedOpen`) and `_handle` (:984: `ProjectNotARepo(pathNotFound)`, `ProjectOpenFailed` → `_noteFailed` :1037, `ProjectRefused`).
  - `_mayOpenMade` (:1168) decides open or list. `_endWork` (:894) and `_listedReport` (:902) build the toast's report. `_opened` (:1080) and `_addEach` (:948) report an open; `lib/src/app/app_window_coordinator.dart` closes the window on it (read only).
  - `_ask`, `_confirm`, `_createFor` and `_clone` call `_handle` before `_endWork`, so a failure is queued before the leave sheet learns of it.
  - Other touch points: `removeProject` (:567), `dispose` (:592, keeps `dropRepair`), `_dragUpdate` (:815), `_closeRequested` (:873), `_createAgain` (:1185), `_startClone` (:1370). The class doc (:56-115) describes the messages.
- `lib/src/features/projects/projects_work.dart` -- `ProjectsWork` (only implementer: `LeaveSheetModel`) and `ProjectsOperation`.
- `lib/src/features/sync/leave_sheet_model.dart` -- a `ChangeNotifier`; `_changed` (:368), `_settle` (:417), `_held`, `shown`, `window`, `operations`. `LeaveSheetHost` shows the sheet above the dialogs of its window.
- `lib/src/features/projects/project_session.dart` -- `startRepair`/`dropRepair`/`configFileSaved` (:188-223), `reportListed`/`takeListedReports` (:129-172). The rules stay; doc comments that name the notice follow.
- `lib/src/features/home/home_page_view_model.dart` -- `windowInactive`, `_reported`, `_report`, `_show`; `open_report_toast.dart` builds the toast (unchanged).
- `packages/zanshin_ui/lib/src/controls/zs_confirm_dialog.dart` (repo root) -- without `confirmLabel` the Cancel button, with its own `cancelLabel`, is the default; with tone standard the confirm button is. Read only. `lib/src/jj_message_text.dart` (`JjMessageText`) shows a line of jj's, diagrams included.
- `lib/l10n/app_en.arb` -- `noticeDismiss`, `projectsOpened` are used only by the messages; `openConfigFile` exists. "OK" needs a string of its own (`revsetConfigsOk` belongs to another window). Regenerate with `flutter gen-l10n` in `app/`.
- Tests: `test/features/projects/projects_window_test.dart` (5750 lines; `_Rig` :5297 with `startClone`, `startCreationWithoutOffer`, `choose`, `redButton`, `quit`, `sheetIn`/`sheetOut`, `leave`; groups "failed opens made outside Projects", "the note's look", "a broken config file", "several messages"; many others read `projects-notice`), `test/features/home/listed_project_toast_test.dart` (home page and Projects under one appearance; the last two tests say "no toast while Projects stays open", which turns around), `test/helpers/broken_config_repair.dart` (real worker), `test/features/sync/leave_sheet_model_test.dart`, `test/features/home/home_page_test.dart`, `test/features/projects/project_session_test.dart`, `test/app/app_window_coordinator_test.dart`.
- Catalogue: `widgetbook/folders/projects.dart` (`_failClone`, `_failOpen`, `_cloneThenFailOpen`, `_cloneWarnings`), `widgetbook/demo_projects_window.dart` (`cloneWarnings`), `test/widgetbook/catalogue_smoke_test.dart` (:92, :480-500).

## Tasks & Acceptance

**Execution:**

- [x] `app/test/features/projects/projects_window_test.dart` -- red tests for the matrix rows R3-1 to R3-14, R3-18 and the invariant, before the change; then move the tests that read the messages to the dialog, and delete only those about the messages' look, their scroll area and their ✕ -- the ticket asks for a witness per row
- [x] `app/test/features/home/listed_project_toast_test.dart`, `app/test/features/home/home_page_test.dart` -- red tests for R3-15 to R3-17, with an appearance per window -- the toast waits for its own window
- [x] `app/lib/src/features/projects/projects_work.dart`, `app/lib/src/features/sync/leave_sheet_model.dart`, `app/test/features/sync/leave_sheet_model_test.dart` -- tell the Projects window when the leave sheet stands on it, whether it still covers an operation, and which failures it showed -- R3-9, 11, 12
- [x] `app/lib/l10n/app_en.arb` and the generated files -- add "OK", remove the two strings
- [x] `app/lib/src/features/projects/projects_window.dart` -- the queue of failures and its dialog by the Design Notes; every listed project's warnings go to `reportListed`; the messages go; the class doc follows
- [x] `app/lib/src/features/home/home_page_view_model.dart` -- take the reports of listed projects only while the window is active, and when it turns active
- [x] `app/lib/src/features/projects/project_session.dart`, `app/test/helpers/broken_config_repair.dart`, the other tests of the Code Map -- follow the change
- [x] `app/widgetbook/folders/projects.dart`, `demo_projects_window.dart`, `app/test/widgetbook/catalogue_smoke_test.dart` -- "Failed clone" and "Broken config file" show their dialogs; "Several messages" goes with its demo parameter
- [x] `_bmad-output/implementation-artifacts/design_system/` -- `components/window/Window.prompt.md` (:26), `components/overlays/Toast.prompt.md` (:23), `components/controls/ConfirmDialog.prompt.md` (:9, :54), `components/settings/ConfigFilePage.prompt.md` (:10), `readme.md` ("Failures" :179 and one dated changelog line after the last one) -- R3-19

**Acceptance Criteria:**

- R3-1: WHEN a failure of any kind occurs, the Projects window shall show one dialog with today's title and, unless Settings can edit the file that caused it, the one button "OK".
- R3-2: The dialog shall show jj's error, then its hints, then its warnings, each as jj wrote it.
- R3-4: WHILE the dialog shows "Open config file", ↩ shall press it.
- R3-5: WHEN "Open config file" is pressed, Settings shall be asked for the file only after the dialog is gone.
- R3-9: WHILE an offer, a list question, the leave sheet or another failure's dialog is open on the Projects window, a new failure shall show no dialog; WHEN that one is gone, its dialog shall show.
- R3-10: WHEN several dropped folders fail and another one opens a project, the window shall stay until the last dialog is closed.
- R3-11, 12: WHEN the user keeps the window open after the leave sheet showed a failure, the window shall show a dialog for it only if it is a config failure.
- R3-15, 16: WHEN a listed project has warnings, its toast and its row behind the bell shall show at the moment the project window is active, whether the Projects window is open or not.
- R3-18: The Projects window shall show nothing between its header and its list but the clone form.
- R3-19: The five design-system files shall describe 1–18 and shall no longer describe messages above the list.
- R3-invariant: The tests of the offers, the leave sheet's questions and the toast about an opened project shall pass with unchanged expectations.

## Implementation Notes

## Plan Change Log

## Review Triage Log

### 2026-12-14 — Review pass

- verdicts: 41 findings — high 0, medium 12, low 23, false 5, maybe-false 1
- The edge-case lens could not read this plan (its command was refused) and skipped its claims check and one part of the test diff; the orchestrator compared the plan with the code instead.
- findings:
  - `[low]` `[reject]` Blind: a Finder drop on a tree row is not refused while a failure's dialog is up — true in the app, as for offers before: rows have their own drop target and the sheet is a window of its own. The folder joins the queue and nothing is lost. Dropping on a window behind a modal dialog is rare, and the fix needs a new method on the tree's host.
  - `[low]` `[reject]` Blind: the Finder drop test can't catch that gap — same entry as above.
  - `[low]` `[reject]` Blind: "Open config file" with another failure waiting opens Settings, then the next modal dialog stands before it — the ticket orders one dialog for each folder; after the last one the user brings Settings forward. The fix needs another thing to remember until the queue is empty. Named under residual risks.
  - `[low]` `[reject]` Blind: repeated failures of one project queue up — needs two opens of the same project within moments; each attempt gets its answer.
  - `[low]` `[patch]` Blind: a confirmed close is forgotten when an unseen failure waits — the window stays and the user closes it again; nothing is lost. `Window.prompt.md` promised more, so its sentence was corrected.
  - `[low]` `[reject]` Blind: a close request with a failure behind an open offer does nothing visible — the offer is a modal dialog the user sees and answers first.
  - `[low]` `[reject]` Blind: ⌘Q drops waiting failures — the user ends the app; a clone or creation that still runs is asked about by the leave sheet, which shows its failure.
  - `[false]` `[reject]` Blind: an offer jumps ahead of failures, and the created project does not open — the failures keep their order among each other, and requirement 14 asks that a creation behind a waiting failure only joins the list.
  - `[low]` `[reject]` Blind: `retry()` marks failures as answered that it did not run again — needs two failed operations of which one can't be retried; the sheet showed both.
  - `[low]` `[patch]` Blind: the class doc of `ProjectsWork` promises a notification for every change — narrowed to the sheet's state.
  - `[medium]` `[patch]` Blind: VoiceOver no longer speaks jj's reason — the message was a live region, the dialog's route is named by its title only. The dialog's text is a live region now.
  - `[low]` `[reject]` Blind: four or more waiting toasts push each other out — needs four listed projects with warnings before the project window is active once; the bell keeps every row, and the look and timing of toasts must not change.
  - `[medium]` `[patch]` Blind: the quit part of requirement 11 has no test at the window — added (with the first verification-gap finding).
  - `[low]` `[reject]` Blind: a shown "does not exist" dialog stays when a clone creates that folder — the user is reading it and OK ends it; requirement 14 says the dialog stays.
  - `[low]` `[patch]` Blind: the dialog's documentation describes questions only — `ConfirmDialog.d.ts` names the failure now. The comments of `ZsConfirmDialog` stay, as the contract forbids changes there.
  - `[low]` `[reject]` Blind: the catalogue shows no queue and no failure with hints and warnings — the widget tests cover the order of the texts, the queue and the scrolling reason.
  - `[low]` `[reject]` Edge: the same project fails again while its earlier failure waits — same as the fourth row.
  - `[false]` `[reject]` Edge: OK or Cancel on a second failure of the same project ends the repair — requirement 8 asks for that: after Cancel a save opens nothing.
  - `[low]` `[patch]` Edge: the confirmed close is forgotten — same entry as the fifth row.
  - `[medium]` `[patch]` Edge: a failure that comes while the folder picker is open shows over it — the picker is a sheet on the window, so requirement 9 covers it. The queue waits for the picker now.
  - `[low]` `[reject]` Edge: the last failure's end reports a waiting open while an offer waits — an open closed the window under an offer before this change too; needs an open from the menu while both a failure and an offer wait.
  - `[low]` `[defer]` Edge: a second offer overwrites the first one — in the code before this change.
  - `[false]` `[reject]` Edge: the quit sheet stands over a failure's dialog — intended: `LeaveSheetHost` shows above the dialogs of its window, and the failure below was seen.
  - `[low]` `[defer]` Edge: two failed opens before the Projects window mounts share one slot — in the code before this change.
  - `[low]` `[reject]` Edge: waiting failures about a repaired file still show when another project is open — they did occur, and nothing opened their projects since.
  - `[medium]` `[patch]` Gap: no test that a clone's failure waits behind the quit sheet on the project window — added.
  - `[medium]` `[patch]` Gap: no test for a retried creation that fails again under the leave sheet — added, with and without a config file.
  - `[medium]` `[patch]` Gap: the test of a refused clone under "Close while …" ends before a second dialog could show — extended past Keep Open.
  - `[medium]` `[patch]` Gap: no test that an open from outside takes the stale failure away — added.
  - `[medium]` `[patch]` Gap: no test that OK on another project's waiting failure keeps the repair — added.
  - `[medium]` `[patch]` Intent: a folder that is gone at the app start shows no dialog — the ticket names both "a folder that does not exist" and "at the start of the app". `reopenLast` reports it now; a test of 2026-11-01 that said otherwise was turned around.
  - `[medium]` `[defer]` Intent: a clone or creation that fails after the Projects window is gone shows nowhere — in the code before this change. The window goes without asking only when a save in Settings opens the repaired project while a clone runs.
  - `[false]` `[reject]` Intent: jj's warnings on a failure the leave sheet showed appear nowhere — requirement 11 rules it: no second dialog; the leave sheet must not change.
  - `[low]` `[reject]` Intent: after "Open Anyway" a config failure gets no dialog, also when that open fails — the user answered it, and opening that project again shows it.
  - `[medium]` `[patch]` Intent: the folder picker does not hold a failure back — same entry as the edge-case row.
  - `[low]` `[reject]` Intent: of two config failures a save opens only the last one chosen — only one project can be open; same entry as the third row.
  - `[maybe-false]` `[reject]` Intent: no test shows that the dialog's own window comes to the front — if it did not, it would hold for every dialog of the app; a check in the running app settles it. Named under residual risks.
  - `[low]` `[reject]` Intent: "active" is simulated in one widget tree — the window host sets the same `ZsAppearance.inactive`; that part did not change.
  - `[low]` `[reject]` Intent: the failure at the app start is tested in two halves — both halves meet at `failedOpen`, which each of them checks.
  - `[medium]` `[patch]` Intent: the ticket's row for 11, 12 names a creation, the test uses a clone — added with the retried creation.
  - `[false]` `[reject]` Intent: the manual step and "seen failing before" can't be read from the diff — the witnesses and their failures stand in the verification notes; the manual step is Ralph's.

### 2026-12-14 — Review pass (follow-up)

- verdicts: 33 findings — high 0, medium 4, low 19, false 10, maybe-false 0
- One more finding came from the orchestrator, who read the "Witnesses" entries against their tests. It is the last row and is not in the count.
- findings:
  - `[low]` `[reject]` Blind: the "Opened …" toast of a dropped folder can run out while another folder's failure is still open — true when the project opened with warnings. The ticket says that the toast about an opened project must not change; its row behind the bell stays.
  - `[medium]` `[patch]` Blind: "Open config file" in the last dialog, with an open that waits: Settings opens first, then the project window comes to the front over it — `_failureClosed` asked for Settings before it reported the open, and the coordinator runs both in that order. The order is turned around. The other half of this finding, the next failure's dialog before Settings, is carried: rejected in the first pass.
  - `[low]` `[reject]` Blind: a clone that failed by itself before the user pressed Stop counts as known, and no dialog tells of it — needs a push that still runs and a Stop after the failure. The user gave the clone up with that Stop; the fix needs one more state per operation.
  - `[false]` `[reject]` Blind: the red button or ⌘W puts the leave sheet over an open failure's dialog — the dialog is a modal window of its own (`WindowFrameStore`, level `modal`): the Projects window takes no clicks while it is open, and ⌘W reaches the dialog. ⌘Q over it is a row of the first pass.
  - `[low]` `[reject]` Blind: a shown failure that a clone or creation made untrue stays — carried: the user is reading it and OK ends it; requirement 14 says the dialog stays.
  - `[low]` `[reject]` Blind: repeated failures of one project queue up — carried: needs two opens of the same project within moments; each attempt gets its answer.
  - `[false]` `[reject]` Blind: a creation the user confirmed is only listed behind a waiting failure — carried: requirement 14 asks for that.
  - `[low]` `[defer]` Blind: `ProjectSession.failedOpen` holds one failure — carried; it is in `deferred` already.
  - `[false]` `[reject]` Blind: the Finder drop test sends no drop — `FolderDropDispatcher._drop` asks the same `_dragUpdate` again before it drops, so the refusal the test sees holds for the drop too.
  - `[low]` `[reject]` Blind: no test asserts `--text-muted` for jj's text — true. The dialog's own default for its body is the same colour, so the look would stay even without the explicit style; the ticket lets the look tests of the messages go.
  - `[low]` `[patch]` Blind: the docs of the dialog — `ConfirmDialog.d.ts` named only OK; it names Cancel and "Open config file" too now. The comments of `ZsConfirmDialog` are carried: the contract forbids changes there.
  - `[false]` `[reject]` Blind: the translator's description of `projectsPathMissing` is unclear — "a project's or an added folder" says both cases.
  - `[low]` `[defer]` Edge: a second offer overwrites the first one — carried; it is in `deferred` already.
  - `[low]` `[reject]` Edge: the last failure's end reports a waiting open while an offer waits — carried: an open closed the window under an offer before this change too.
  - `[low]` `[reject]` Edge: a Finder drop on a tree row is not refused behind a failure's dialog — carried: the folder joins the queue and nothing is lost.
  - `[low]` `[reject]` Edge: ⌘Q with a running push takes over a close sheet that shows a clone's config failure, and the failure's dialog shows while the quit sheet asks on the project window — true by reading. It needs a clone that failed on a config file under the close sheet, a running push and then ⌘Q. Nothing is lost; the fix would carry the failed operations into the next ask.
  - `[low]` `[reject]` Edge: `retry()` marks failures as answered that it did not run again — carried: needs two failed operations of which one can't be retried; the sheet showed both.
  - `[low]` `[defer]` Edge: two failed opens before the window mounts share one slot — carried; it is in `deferred` already.
  - `[false]` `[reject]` Edge (claims): the expectations of the offer and leave sheet tests changed — the changed lines read the messages above the list, which are gone. Titles, buttons and answers of the offers and the leave sheet are expected as before. That a failure which shows keeps a clone from switching, and so from asking, is requirement 14.
  - `[medium]` `[patch]` Gap: no test that removing another project leaves a pending repair — added.
  - `[medium]` `[patch]` Gap: no test that a failed clone's dialog stays when the project at its path opens — added.
  - `[low]` `[patch]` Gap: the assertion "Settings is not asked again" could not fail, as nobody pressed "Open config file" in that dialog — it went; a test of its own presses the button before the save.
  - `[medium]` `[patch]` Gap (other): Settings may end behind the project window — same entry as the second row.
  - `[low]` `[patch]` Gap (other): "saving the repaired file before the dialog is gone opens nothing" never saves — it saves now.
  - `[false]` `[reject]` Intent: Settings is asked for before the dialog's macOS window is destroyed — `_SheetWindow.close` destroys it with a zero timer. `_openSettings` waits for the runner's answer before it shows or activates a window, which comes later.
  - `[false]` `[reject]` Intent: the project window that opens for one dropped folder may cover the dialogs of the others — while a dialog is open the runner brings it back in front of any other window that becomes key (`WindowFrameStore.restack`). Read, not tried in the app.
  - `[low]` `[reject]` Intent: ⌘Q drops waiting failures — carried: the user ends the app; the leave sheet asks about a clone or creation that still runs.
  - `[false]` `[reject]` Intent: waiting failures also go when the project opened or was made, which is wider than the text — they are no longer true then, so nothing the user must know is lost.
  - `[low]` `[reject]` Intent: the failure at the app start is tested in two halves — carried: both halves meet at `failedOpen`, which each of them checks.
  - `[low]` `[reject]` Intent: "active" is a flag in the toast tests — carried: the window host sets the same `ZsAppearance.inactive`.
  - `[false]` `[reject]` Intent: the diff can't show that each test was seen failing — carried: the failures stand under "Witnesses".
  - `[low]` `[patch]` Intent: `readme.md` does not name `ConfirmDialog.d.ts` among the changed files — added to the dated line.
  - `[false]` `[reject]` Intent: additions beyond the text (the folder picker, the Finder drop, only OK without window actions) — a description, no defect; the first two follow requirement 9, the third has nothing to open the file with.
  - `[low]` `[patch]` Witness check: the test for R3-18 compared the list's place only after OK, so a failure above the list that goes with OK would have passed — it also compares while the dialog is open now.

## Auto Run Result

Status: built

**Follow-up pass (2026-12-14).** 33 findings of four lenses, and one from reading the witnesses against their tests. Patched entries after grouping: high 0, medium 3, low 5. Nothing new was deferred; the other findings were rejected, each with its reason in the Review Triage Log. One patch changes the app: after "Open config file" in the last dialog, Settings now opens after the project window came to the front, so it is not covered. The others are four new or sharper tests and two corrected lines in the design system. All targeted checks pass; see "Checks of the follow-up pass".

**Follow-up review: not recommended.** No patched entry was `high`. The rest of this section is the report of the first pass, with its residual risks; they still hold.

**Summary.** A failure in the Projects window shows as a dialog over the window, one after another. A failure that leads to a config file Settings can edit has "Open config file" as its default button. jj's warnings about a project that only joined the list show as a toast in the project window, once that window is active. The messages above the list are gone, with their code, strings and tests.

**Files changed**

- `app/lib/src/features/projects/projects_window.dart` — the queue of failures and their dialog, the wait for other dialogs and the folder picker; the messages are gone
- `app/lib/src/features/projects/projects_work.dart`, `app/lib/src/features/sync/leave_sheet_model.dart` — the leave sheet tells which failures it covers, showed and had answered
- `app/lib/src/features/projects/project_session.dart` — a project folder that is gone at the app start is reported as a failure
- `app/lib/src/features/home/home_page_view_model.dart` — reports of listed projects wait until the window is active
- `app/lib/l10n/` — "OK" for the dialog; two strings of the messages are gone
- `app/widgetbook/` — "Failed clone" and "Broken config file" show their dialogs; "Several messages" is gone
- `app/test/` — the witnesses above, and the tests that follow the change
- `_bmad-output/implementation-artifacts/design_system/` — `Window.prompt.md`, `Toast.prompt.md`, `ConfirmDialog.prompt.md`, `ConfirmDialog.d.ts`, `ConfigFilePage.prompt.md`, `readme.md`

**Review.** 41 findings of four lenses: 15 patched, 3 deferred, 23 rejected. Each one has its row with its reason in the Review Triage Log. Patched entries after grouping: high 0, medium 8, low 3. A fourth deferred item came from the fixes themselves.

**Findings that do not reproduce** are the five rows marked `false` in the triage log, each with its reason.

**Why the first pass asked for a follow-up.** The review's fixes brought new behaviour that no reviewer has read: failures wait while the folder picker is open, and the app start reports a folder that is gone. The named risk: a picker that never answers would keep every later failure hidden. The tests use a stand-in for the native picker.

**Verification.** All targeted checks pass on the final tree; see "Checks by the orchestrator on the final tree". The full gate did not run (gate rule).

**Residual risks**

- A project folder that is gone at the app start was quiet on purpose since 2026-11-01. The ticket counts it as a failure, so it has a dialog now, once. A folder that is a Git repository or a plain folder now stays quiet.
- With several failures waiting, "Open config file" opens Settings, and then the next dialog comes before it. After the last dialog the user brings Settings forward.
- jj's warnings on a failure that the leave sheet showed appear nowhere, as that sheet shows only the error and the hints, and requirement 11 rules out a second dialog.
- A Finder drop on a row of the list is not refused while a dialog is open, as with offers before. The folder is handled after the dialog.
- Not tried in the real app: that the dialog's window comes to the front after a save in Settings, and that VoiceOver speaks the dialog's text.

## Design Notes

**The queue** (`ProjectsWindowController`). One list of failures in the order they came, and the one whose dialog is open. A failure has its title, lines, project, config file (or none), the clone or creation it came from (or none) and `closing`. It stays in the list until its dialog's exit ended. One method shows the next failure. It runs when a failure comes, when an offer, a question or a failure's dialog is gone, and on every notification of `ProjectsWork`. It does nothing while one is shown, an offer or question is set, the leave sheet stands on this window, or the leave sheet (on any window) still covers the failure's operation.

**The leave sheet.** When its operations ended and some failed, it marks those operations as seen. It marks them also when the user stopped them. A seen failure without a config file leaves the queue; one with a config file waits until the sheet is gone. After an answer that goes on (Close Anyway, Open Anyway) and on Retry, all seen failures leave the queue. Whether the sheet covers an operation is derived from its current and held question, not from a flag that Retry would have to reset.

**The dialog.** `ZsConfirmDialog`, identifier `projects-failure`, lines as `JjMessageText`. Config failure: `confirmLabel` "Open config file", tone standard, Cancel. Otherwise, and without window actions in scope: only "OK". While it is open, it is the only sheet drawn in place and a Finder drop is refused, as behind an offer.

**The repair.** "Open config file" marks the choice and closes; in `onClosed` the repair starts and Settings opens, then the next failure shows. Cancel, OK and Esc end a pending repair of the failure's project, as the ✕ of the message did. A failure of another project ends the pending repair when it comes, as today, and closes no dialog.

**Failures that are no longer true.** When a project opens, waiting failures about opening that same project go, and a shown one closes. Case: the file is repaired and saved while the "still broken" dialog is open. When a clone or creation succeeds, waiting failures about the same project go too.

**The window's end.** An open closes the Projects window. While failures wait or show, that report waits until the last dialog is closed; otherwise the failures of a batch would be lost. `_closeRequested` keeps the window when a failure the user has not seen still waits, so its dialog shows first.

**Work that ends behind a failure** only joins the list: `_mayOpenMade` is false while the queue is not empty.

**Warnings.** `_endWork` reports every listed project with warnings, so the window needs no record of its own. `HomePageViewModel` takes these reports while a project is open and its window is active. The report of an opened project keeps its timing.

**As today:** a failed save in Settings does not raise the Projects window.

## Verification

**Commands** (repo root; paths relative to `app/`):

- `cargo make test-app test/features/projects` · `test/features/home` · `test/features/sync` · `test/features/window` · `test/app` · `test/widgetbook` · `test/architecture` · `test/l10n` · `test/conformance` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` -- expected: no findings
- `dart format --set-exit-if-changed` on the touched files in `app/` -- expected: nothing changed
- `rg -n "projects-notice|noticeDismiss|projectsOpened" app/lib app/test app/widgetbook` -- expected: no hit

**Manual checks (if no CLI):**

- By the orchestrator, not the implementer: the catalogue (`flutter run -d macos -t widgetbook/main.dart` from `app/`, Marionette `zanshinCatalogue.open`), `projects/projects-window/failed-clone` and `…/broken-config-file`, night and paper: the dialog, its texts and its default button; nothing above the list.

### Verification notes

**Witnesses**

Seen red in `projects_window_test.dart` before the production change (87 failures in that run). "Timed out" means that the test waited 10 s for a dialog that never came.

- R3-1, 2, 13, group "a failure's dialog": the six "… shows its title and reason with OK; ↩ closes it" and "a refused clone keeps the URL and the destination as typed": timed out. "OK closes it", "Esc closes it", "a reason longer than the window scrolls; the button stays in view": dialog not found. "a Finder drop waits for its answer, as behind an offer": `Found 1 widget with text "Drop to add directory"`.
- R3-1 outside the window, group "failed opens made outside Projects", all three: `Actual: []`.
- R3-3 to R3-8 and the invariant, group "a broken config file": 38 red, among them "↩ presses Open config file; Settings is asked for the file only once the dialog is gone", "saving the repaired file opens the project, and the open is reported once", "a save that repairs the project while its 'still broken' dialog is open…" and "without window actions there is only OK" (`Expected: an object with length of <1>`, `Actual: []`).
- R3-9, group "failures and listed projects one after another": "Wait and Open: the failed open's dialog shows once the leave sheet is gone; …": `Expected: true Actual: <false>`. "a failure behind a list question…": `Expected: ['Could not open top', 'the store is broken'] Actual: []`. "a failure behind an offer…": timed out. "an offer that comes while a failure's dialog is open shows after it": `Actual: ([], 0)`. "a failure that comes while another's dialog is open shows after it": red.
- R3-10: "dropped folders that fail show their dialogs in order; the window ends after the last one". The test was rewritten after the first run, as its batch opened no project. Seen red again with the wait for the last dialog taken back: `Expected: empty Actual: [Instance of 'ProjectOpened']`.
- No failure lost: "the red button keeps the window for a failure the user has not seen": `Expected: empty Actual: ['projects']`.
- R3-11, 12: with the rule about failures the leave sheet showed taken back, "a failure the leave sheet showed has no dialog after Keep Open", "Close Anyway closes the window with no dialog, also after a config failure" and "a Retry that fails after the sheet is gone has its dialog, the failure before it has none": `Expected: no matching candidates Actual: Found 1 widget`. "a config failure the leave sheet showed has its dialog after Keep Open": red before the change, `Bad state: No element`.
- R3-14: "a clone that ends while a failure is open only joins the list; the dialog stays": `Expected: (true, null) Actual: (true, ProjectEntry(…/repo…))`.
- R3-18: "a failure and a listed project with warnings leave the list right under the header": OK button not found.
- Failures no longer true: "a waiting failure about a project goes when a creation lists that project" and "… when a conversion lists that project": `Bad state: No element`.
- `leave_sheet_model_test.dart`, with the marks and the held question taken out of the model: "a failure the sheet shows is seen and covered; Keep Open …", "… Close Anyway …", "… Retry …": `Expected: (true, true, false) Actual: (true, false, false)`. "a clone that fails after Stop is seen and answered, …": `Expected: (true, true, true) Actual: (true, false, false)`. "Close Anyway that asks about a clone that started meanwhile still covers the failed one; …": `Expected: (asking, true) Actual: (asking, false)`. "a clone that failed under the switch question shows its failure in the close sheet that comes back": `Expected: (true, false) Actual: (false, false)`.
- R3-15, 16, `home_page_test.dart`, "while the window is inactive an opened project's toast shows at once, a listed project's once the window turns active": before the change `Expected: empty Actual: ['Cloned repo · Failed to import refs.']`; without the report on turning active `Expected: ['Cloned repo · Failed to import refs.'] Actual: []`.
- R3-15, 16, `listed_project_toast_test.dart`, "a clone only listed while Projects stays open shows its toast and its row behind the bell once …" (two variants) and "… behind an added folder's offer", "… while an added folder is checked …": `Expected: true Actual: <false>` before the change.

Witnesses of the review's fixes. "Found 1 widget" is the failure's dialog, with `Expected: no matching candidates`.

Red before the change:

- `project_session_test.dart`, "a stored project that is gone reports that its folder does not exist", and `app_window_coordinator_test.dart`, "a stored folder that is gone: Projects is the first and only window, …": `Expected: '/r/gone' Actual: <null>`.
- "a clone that fails while the folder picker is open shows its dialog once the picker is cancelled" and "a failure behind the clone form's folder picker shows once the picker is cancelled": Found 1 widget, while the picker was open.
- "a conversion that fails with a diagram of jj's: … VoiceOver says the reason in words", which now looks for the live region: `Bad state: Finder returned no matching elements.`

Red with the rule taken back:

- "a folder picker that ends after the window is gone shows nothing", without the check for dispose: `A ProjectsWindowController was used after being disposed.`
- "an open from outside the window takes that project's failure away; the next one shows", without dropping the failures of the opened project: `Expected: 'Could not open api-server' Actual: 'Could not open top'`.
- "OK on another project's failure that waited already leaves the repair: …", with OK ending any repair: `Expected: '…/code/top' Actual: <null>`.
- "a clone refused for a destination that is not empty …", now past Keep Open, without the rule about failures the leave sheet showed: Found 1 widget.
- "a failed init whose Retry fails again under the sheet has no dialog after Keep Open" and the same for "convert", without the same rule: `Expected: empty Actual: ['OK']`. The two variants "… on a config file Settings can edit has its dialog …", without the exception for a config file: `Expected: ['Cancel', 'Open config file'] Actual: []`; without dropping the failure that Retry answered: Found 1 widget after the dialog was cancelled.
- "a clone that fails under the quit sheet on the project window has no dialog while the push runs, and none after Keep Open" and its variant "… on a config file Settings can edit …", without `covers`: Found 1 widget while the push ran. After Keep Open, the first without the rule about seen failures: `Expected: empty Actual: ['OK']`; the variant without the exception for a config file: `Expected: ['Cancel', 'Open config file'] Actual: []`.

Witnesses of the follow-up pass, all in `projects_window_test.dart`.

Red before the change:

- "Open config file in the last dialog after a dropped folder opened: Settings is asked for the file after the open is reported": `Expected: (1, 0) Actual: (1, 1)`.

Red with the rule taken back or broken for one run:

- "removing another project leaves the repair: …", with Remove from list ending any repair: timed out, the save opened nothing.
- "a clone refused for the folder of a listed project keeps its dialog when that project opens", with every failure about the opened project dropped: `Bad state: No element`.
- "a save that repairs the project while its dialog leaves after Open config file: Settings is not asked again", without taking the choice back: `Expected: an object with length of <1>`, `Which: has length of <2>`.
- "a failure and a listed project with warnings leave the list right under the header", with 20 px above the list while a failure shows: `Expected: Rect.fromLTRB(200.0, 52.0, …) Actual: Rect.fromLTRB(200.0, 72.0, …)`.
- "saving the repaired file before the dialog is gone opens nothing: …", with the repair starting at the press: `Expected: null Actual: ({String file, …})`. The run ends at that line, before the new save.

Not witnessed on their own:

- A folder picker that throws: the test framework ends a test at the uncaught error, so no test shows that the waiting failure follows. The same `finally` serves Cancel, which is tested.
- "a stored path that is now a plain folder is no longer the open project, and nothing is reported", and the same expectation for a Git repository and a folder inside a repository: they behave as before.

- "a clone only listed while the project window is active shows its toast at once" (R3-16) and "a listed project reported while no project is open…" (R3-17, as today). They were red before the change only because of state left by an earlier failed test.
- The two catalogue tests in `catalogue_smoke_test.dart`, written after the change.
- A clone that fails after Stop can't be made at the window's level, as the fake repositories report every stopped clone as cancelled. The rule is tested on the leave sheet's model.

**Checks after the review's fixes** (2026-12-14, only the tests of the files these fixes touch)

| Check | Outcome |
| --- | --- |
| `cargo make test-app` with `project_session_test.dart`, `projects_window_test.dart`, `app_window_coordinator_test.dart`, `listed_project_toast_test.dart` and `projects_environment_conformance_test.dart` | 444 passed |
| `cargo make --allow-private test-dart-analyze` | 0 findings |
| `dart format --set-exit-if-changed` on the 18 touched Dart files | nothing changed |

**Checks of the implementation** (2026-12-14, before the review's fixes)

| Check | Outcome |
| --- | --- |
| `cargo make test-app test/features/projects` (with the two real-worker tests of a broken config file) | 498 passed |
| `cargo make test-app test/features/home` | 177 passed |
| `cargo make test-app test/features/sync` | 490 passed |
| `cargo make test-app test/features/window` | 110 passed |
| `cargo make test-app test/app` | 204 passed |
| `cargo make test-app test/widgetbook` | 661 passed |
| `cargo make test-app test/architecture` | 4 passed |
| `cargo make test-app test/l10n` | 7 passed |
| `cargo make test-app test/conformance` | 73 passed |
| `cargo make --allow-private test-dart-analyze` | 0 findings |
| `dart format --set-exit-if-changed` on the 17 touched Dart files | first run reformatted `home_page_test.dart` and `projects_window_test.dart`; both tests passed again afterwards, second run changed nothing |
| `rg -n "projects-notice\|noticeDismiss\|projectsOpened" app/lib app/test app/widgetbook` | no hit (the getter `projectsOpened` of `app_window_coordinator_test.dart` is now `onProjectsOpened`) |

**Checks by the orchestrator on the final tree** (2026-12-14, after the review's fixes)

| Check | Outcome |
| --- | --- |
| `cargo make test-app test/features/projects` | 510 passed |
| `cargo make test-app test/features/home`, in two runs (`unsaved_drafts_leave_test.dart` alone, then the rest) | 82 and 95 passed |
| `cargo make test-app test/features/sync` | 490 passed |
| `cargo make test-app test/app` | 204 passed |
| `cargo make test-app test/features/window test/architecture test/l10n test/conformance` | 194 passed |
| `cargo make test-app test/widgetbook` | 661 passed |
| `cargo make --allow-private test-dart-analyze` | 0 findings |
| `dart format --set-exit-if-changed` on the 18 touched Dart files | nothing changed |
| `rg -n "projects-notice\|noticeDismiss\|projectsOpened" app/lib app/test app/widgetbook` | no hit |

An earlier run of `test/features/home`, at the same time as other suites, had two failures in `unsaved_drafts_leave_test.dart`. Alone, the file passed twice (before and after the review's fixes).

Catalogue, seen in the running app before the review's fixes: `failed-clone` and `broken-config-file`, each in night and paper. The dialog stands over the window with its title and jj's text. OK, or the gold "Open config file" beside Cancel, has the focus. Nothing stands above the list but the clone form. The fixes changed nothing one sees there.

**Checks of the follow-up pass** (2026-12-14, on its final tree)

| Check | Outcome |
| --- | --- |
| `cargo make test-app test/features/projects` | 514 passed |
| `cargo make test-app` with `listed_project_toast_test.dart`, `home_page_test.dart`, `test/features/sync` and `test/app` | 774 passed |
| `cargo make test-app test/features/home` | 177 passed |
| `cargo make test-app test/features/window test/architecture test/l10n test/conformance` | 194 passed |
| `cargo make test-app test/widgetbook` | 661 passed |
| `cargo make --allow-private test-dart-analyze` | 0 findings |
| `dart format --set-exit-if-changed` on the 2 touched Dart files | nothing changed |
| `rg -n "projects-notice\|noticeDismiss\|projectsOpened" app/lib app/test app/widgetbook` | no hit |

The catalogue was not opened again: this pass changed nothing one sees there. That Settings ends in front of the project window was read in the coordinator's queue and tested as the order of the two requests, not tried in the running app.

Not run: the full gate (gate rule).
