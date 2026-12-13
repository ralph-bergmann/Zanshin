---
title: 'Cloning, creating and converting ask once about unsaved descriptions and lose none'
type: bugfix
ticket: '94'
created: '2026-12-12'
status: done
baseline_revision: 'bc6db408e7cdc58b3d7bd1a78ef6a8598c0d9417'
route: full
route_source: auto
risk: medium
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - _bmad-output/project-context.md
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-cloning-creating-and-converting-ask-once-about-unsaved-descr.md
  - _bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md
warnings: [oversized]
deferred:
  - summary: >-
      With a push or fetch of the open project running and the Projects window's "Wait and Close" sheet waiting, a
      clone, creation or conversion that ends is only listed: "Switch while the push runs?" never shows.
    evidence: |-
      The leave sheet shows one ask at a time. `LeaveSheetModel._ask(switchProject)` finds the close sheet, raises it
      and answers false, and `ProjectSession._finish` takes that as the user's refusal. With an unsaved description
      too, its question shows first and its Discard leads nowhere (the text stays). Nothing is lost; the new project
      is in the list. Read in the code, not reproduced. A clone ended this way before this story; for a creation it
      is new, because its question used to come before the work. The fix changes the leave sheet's rules, for example
      a switch takes the Projects close sheet over as a quit does, which also reaches opening a project from Recent.
    location: >-
      app/lib/src/features/sync/leave_sheet_model.dart, LeaveSheetModel._ask
    severity: medium
    resolved: >-
      2026-12-13 — handed on: Story 14.99, item 1
---

<intent-contract>

## Intent

**Traces:** R3

**Problem:** While a project is open, a clone asks every leave question twice (before it starts and at the switch), and a creation or conversion asks only before it starts, so a description typed while it runs is lost. A creation that a leave sheet's Retry runs again has no offer sheet of its own; when it ends under an offer for another folder, its project opens, the Projects window closes and that offer is lost.

**Approach:** All three start at once and ask only when the work has ended and the app is about to switch. A refused question, or an offer for another folder on screen, leaves the open project open and only lists the new one.

## Boundaries & Constraints

**Always:**

- The ticket's requirements 1–12 hold with their texts (R3).
- Unchanged: the questions' wording and their order among each other; opening an existing project; the open sheet ("Open while the clone runs?"), also before an offer's confirm while other work runs; a clone that ends behind an offer.
- A creation and a conversion keep running in the session's call order (one turn of `_serial`); a clone's network part keeps running beside it.
- A new project that is only listed is in the registry at its placement, its handle is closed, and the outcome is `ProjectAdded`.
- A failure, a refusal and a cancelled clone end as today, ask nothing and do not fire `leaving`.
- All user-facing text goes through the ARB files (no new text is expected); comments name no story or ticket.
- Design-system changes go to the repo files under `_bmad-output/implementation-artifacts/design_system/` only.
- Files are edited with Edit/Write, never through sed, perl, python or heredocs in Bash; files are read with Read. No inline scripts. Checks run in the foreground. The implementer does not commit.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**

- Undoing a creation or clone after Cancel; showing jj's warnings about a project that is only listed (Story 14.97).
- A change to the questions themselves (`unsaved_drafts_question*.dart`, the discard sheets of Settings and the Configurations window) or to the leave sheet's rules, beyond the one getter named in the tasks.
- Changes in `crates/` or `packages/`.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R3-2 | Start | project open with something to ask about; start a clone, creation or conversion | it runs at once, no question | – |
| R3-3, 4 | End | the work ends | each question that applies then shows once | – |
| R3-typed | Typed meanwhile | a description typed while a held creation runs | the question shows at the switch | – |
| R3-6, 7 | Cancel | any of the questions | the project stays with its texts and edits; the new one is listed, its handle closed | – |
| R3-8 | Nothing applies | – | it switches as today, with the creation's warnings | – |
| R3-9 | Remote checks | a check of the remotes runs or starts during the work | it is not cancelled before the work ended and the switch is due; not at all when the project is only listed behind an offer | – |
| R3-10, 11 | Other offer | a retried creation runs, an offer for another folder shows or its folder is being checked | only listed; offer and window stay | – |
| R3-own | Own offer | the creation was confirmed in its own offer sheet | it asks and switches; its own offer does not hold it back | – |
| R3-open | Open sheet | a retried creation ends while the open sheet asks or waits for another project | only listed, as a clone is; the chosen project opens | – |
| R3-close | Project closes meanwhile | the user closes the open project (its questions answered) while a creation runs | no second question; the new project is only listed; the old one closes | – |
| R3-quit | Quit waits | ⌘Q's leave sheet shows while a clone or creation runs and a project is open | no second question; the new project is only listed; the quit goes on. With no project open it opens as today | – |
| R3-12 | Failure | the creation or clone fails, is refused or is cancelled | today's note or silence, no question | as today |

</intent-contract>

## Code Map

- `app/lib/src/features/projects/project_session.dart` -- `convert` (:219) and `initRepo` (:226) call `_leave()` and queue `_create` (:414), which asks `_mayLeaveFor(null)` before the creation and switches after it. `_clone` (:442) asks before, runs, calls `_leave()`, then in a turn of `_serial` checks `opens`, asks again, and either lists (registry add, `_closeRepo`, `ProjectAdded`) or `_switchTo`. Docs to follow: the class doc's **Create** and **Switch** lines, `mayLeave` (:61), `leaving` (:127), `convert`, `initRepo`, `clone`, `ProjectAdded` (:689), `ProjectSwitchCancelled` (:762). `_leave()` cancels the project's checks of the remotes (`SyncModel._cancelChecks`, through `project_scope.dart:384`).
- `app/lib/src/features/projects/projects_window.dart` -- `_confirm` (:1019) and `_createFor` (:1066) run `_create` (:1046); `_clone` (:1262) passes `opens: () => !_work.opening && _offer == null && _checking == 0`. During `_confirm` the creation's own offer is still `_offer`. `_handle` already lists a `ProjectAdded`. Class doc **Closing** paragraph (:79-90).
- `app/lib/src/features/projects/projects_work.dart` -- `ProjectsWork.opening`; `app/lib/src/features/sync/leave_sheet_model.dart` (:99) implements it (the only implementer).
- `app/lib/src/app/app_window_coordinator.dart` (:257) -- closing the project window asks `mayClose`, then awaits `session.closeProject()`, which queues behind a running creation. Read only.
- `app/lib/src/features/window/app_windows.dart` (:376) -- `mayClose` asks each guard once. Read only.
- Tests that pin today's behaviour and change with it: `app/test/features/projects/project_session_test.dart` (:406 the `leaving` signal, :919 "a clone asks again …", :1064 order), `app/test/app/app_window_coordinator_test.dart` (:463; after the change initRepo, convert and clone end as `ProjectAdded`).
- Test rigs: `app/test/features/projects/projects_window_test.dart` `_Rig` (:4218; `startClone`, `startCreation`, `startCreationWithoutOffer`, `holdPush`, `add`, `choose`, `sheets`, `quit`, `mayLeave`, `pump(openUnderHome:, mainHost:)`); patterns :3708 (clone behind an offer), :3945 (creation under the open sheet), :4012 (clone during a push; Cancel lists). `app/test/helpers/fake_projects.dart` (`creationGate`, `cloneGate`, `creationFailures`). `app/test/features/home/unsaved_drafts_leave_test.dart` -- the typed description over a real worker (`_Project`, `_newRepository`, :311 opens another project through the session). `app/test/helpers/settings_rig.dart` + `settings_config_file_page_test.dart` (:603) and `revset_configs_window_test.dart` (:618) -- unsaved edits and their question. `app/test/helpers/fake_remote_sync.dart` -- `changesGate` holds a check of the remotes, a cancel is logged.
- `_bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md` (:23, :30, :43, :53), `readme.md` (last dated line :129).

## Tasks & Acceptance

**Execution:**

- [x] Reproduce (requirement 1) -- before any change, write and run red: in `unsaved_drafts_leave_test.dart` a description typed while a held creation runs over the real worker (a `ProjectRepos` in the test that holds init, convert or clone before it hands the call to `WorkerProjectRepos`), and a clone of a local repository started with a typed description. Record both results in Implementation Notes.
- [x] `app/lib/src/features/projects/project_session.dart` + `project_session_test.dart` -- one end for all three: after the work, in its turn, list the project when `opens` answers false or a `closeProject` waits its turn; else signal `leaving`, ask once, list on a refusal, else switch. `convert` and `initRepo` take `opens` as `clone` does and no longer signal before the work. Docs follow.
- [x] `app/lib/src/features/projects/projects_work.dart`, `app/lib/src/features/sync/leave_sheet_model.dart` + `leave_sheet_model_test.dart` -- a getter that says whether the sheet asks, waits or shows a failure for a quit.
- [x] `app/lib/src/features/projects/projects_window.dart` + `projects_window_test.dart` -- one rule for clone, creation and conversion whether the new project may open: no open sheet, no folder being checked, no offer other than the creation's own, and no quit waiting while a project is open. Tests for the matrix rows through the window's controls, for a creation and a conversion where both reach the row, with a running push for the leave sheet.
- [x] `settings_config_file_page_test.dart` and `revset_configs_window_test.dart` (or one new test file) -- unsaved Settings edits and Configurations edits are asked about once, at the switch of a held creation, through a `ProjectSession` whose `mayLeave` is the rig's `windows.mayClose(kind: LeaveKind.switchProject)`; Cancel keeps the edits and lists the project.
- [x] A test that a check of the remotes that runs when a creation or clone starts is not cancelled while the work runs, and is when the switch is due (a `SyncModel` whose `leaving` is the session's).
- [x] `app/test/app/app_window_coordinator_test.dart` -- the guard test follows the new outcomes; closing the project window during a held creation asks once.
- [x] `ConfirmDialog.prompt.md`, `readme.md` of the design system -- when a clone, creation or conversion asks, what Cancel does, the offer rule for a creation; one dated changelog line in the form of its neighbours.

**Acceptance Criteria:**

- R3 (2, 3, 4): WHEN the user starts a clone, creation or conversion with a project open, the system shall start it without a question and, once it ended, shall show each question that applies then exactly once before it switches.
- R3 (5): The same shall hold for unsaved descriptions, Settings edits, jj log Configurations edits and a running push or fetch.
- R3 (6, 7): WHEN the user cancels one of these questions, the system shall keep the open project with its texts and edits and shall show the new project in the project list.
- R3 (10, 11): IF a retried creation ends while the Projects window shows an offer for another folder, THEN the system shall only list the new project and keep the offer and the window open, and confirming the offer shall work.
- R3 (12): IF the work fails, THEN the system shall show today's note and no question.

## Implementation Notes

Reproduction, before any change in `lib/`, over a real worker (`unsaved_drafts_leave_test.dart`):

- A description typed while a creation or conversion runs: the app switched without a question and the text was lost (`Expected: (1, null)`, `Actual: (0, ProjectOpened)`).
- A clone started with a typed description: "Discard your unsaved description?" showed before the clone ran. After Discard it showed a second time at the switch.

What was built:

- `ProjectSession._finish` is the one end of `convert`, `initRepo` and `clone`. `_closesWaiting` counts the `closeProject` calls that wait their turn; it is a counter because two closes can wait.
- `ProjectsWindowController._mayOpenMade` is the one rule of the window. `ProjectsWork.closesProject` is the new getter (named `quitting` until the review widened it to the project window's close).
- Add directory itself still signals `leaving` when the folder is added, because it goes through `open`. A check of the remotes that runs at that moment stops then, as before this change. The creation that follows stops none until it is through.

Changed by the review (its patches were made in the main session: continuing the implementer would have run it in the background, which this run does not allow):

- `_finish` asks whether the project may open once more after the question, which can wait as long as a push.
- A new project that is only listed gets a clean entry, so one listed as missing before can be opened.
- A creation that succeeds on Retry and is only listed takes the notice of its first failure away.

Changed by the follow-up review (2026-12-13):

- After the question `_finish` checks on the next turn of the event loop (`Future<bool>(mayOpen)`), not at once. A close that joined the switch's question hears the answer after the switch does, so its `closeProject` was not counted yet.
- The wait helpers of three test files pump with `Duration.zero`: a bare `pump()` fires no timer, so the session's turn never came in the fake zone. One test of the Projects window waits for the reading it names instead of one pump.

## Plan Change Log

## Review Triage Log

### 2026-12-12 — Review pass
- verdicts: 40 findings — high 0, medium 11, low 23, false 6, maybe-false 0
- findings (blind-hunter):
  - `[medium]` `[patch]` `opens` and the waiting close are checked only before the question, so an offer that appears meanwhile is lost — true: `_finish` awaited `mayLeave` and then switched. Patched: checked again after the answer; session and window tests.
  - `[medium]` `[patch]` A close of the project window that waits in its leave sheet gets the description question a second time — true: `_closesWaiting` rises only after that sheet. Patched: the getter covers the project window's close too; window and model tests.
  - `[low]` `[reject]` An open from Recent queued behind a creation asks again after the switch question — true, but it is a second leaving the user asked for, each question still comes once per creation, and a creation is short. The fix would count waiting opens.
  - `[low]` `[patch]` A successful Retry that is only listed leaves the old failure notice — true. Patched: the notice of that project goes; window test.
  - `[low]` `[patch]` A project listed over a missing entry stays missing and can't be opened from its row — true: `ProjectRegistry.add` keeps an existing entry. Patched: the state is cleared; session test.
  - `[low]` `[reject]` The work counts as running while its switch question shows — true, as for a clone before, and a creation counted its question too. A state of its own would be needed.
  - `[low]` `[reject]` The new handle stays open when `mayLeave` or the registry throws — only a failed settings write gets there; `_switchTo` has the same shape, and the clone's end had it before.
  - `[low]` `[reject]` `_finish` goes on after the session is disposed during the question — the session goes only with the process; an open does the same today.
  - `[low]` `[patch]` "Start without a question" contradicts the open sheet before an offer's confirm — true in the text. Patched in `ConfirmDialog.prompt.md`.
  - `[low]` `[reject]` Requirement 5 is tested for init alone in Settings and Configurations, with a push only, and never with two questions — all three share `_finish` and `mayClose`, each tested for all three; the order of the questions is not touched.
  - `[low]` `[patch]` No test fails a creation with an unsaved description, as the ticket asks — true. Patched: a test over the real worker.
  - `[low]` `[patch]` The coordinator test was not run against the old code — true. Run, see Witnesses.
  - `[false]` `[reject]` The plan's triage log is empty and its line numbers are old — it names no defect in the code; the log is written after the review.
- findings (edge-case-hunter):
  - `[medium]` `[patch]` `opens` is not read again after the answer — the same defect as the first row.
  - `[medium]` `[patch]` A creation ends while the red button's question shows — the same defect: the close is seen by the second check; session test.
  - `[medium]` `[patch]` A creation ends during the quit's questions, before its leave sheet — the same defect: the sheet shows by the second check.
  - `[low]` `[patch]` Stale failure notice — as above.
  - `[low]` `[reject]` Several dropped folders are cut off when a clone or retried creation opens meanwhile — true and older than this change; listing them takes milliseconds, and the fix adds a count around the batch.
  - `[low]` `[patch]` Missing mark — as above.
  - `[medium]` `[defer]` The switch question never shows behind the Projects window's waiting close sheet — true by reading `_ask`; see `deferred`.
  - `[low]` `[reject]` Discard in Configurations or Settings, then Cancel in the leave sheet: the edits are gone — the user pressed Discard; every leaving does this today, and the questions must not change.
- findings (verification-gap, other findings):
  - `[medium]` `[patch]` The check runs only before the question — the same defect as the first row.
  - `[medium]` `[defer]` The waiting close sheet of the Projects window — as above.
- findings (intent-alignment):
  - `[false]` `[reject]` The new project is only listed under a quit, a close or the open sheet — intended: the user already answered, or chose another project; the plan's matrix records it.
  - `[false]` `[reject]` Add directory stops a running check before the offer shows — that is the open of a folder, which must not change; the creation starts with the offer's confirm.
  - `[false]` `[reject]` Confirming an offer while other work runs still asks the open sheet — the ticket keeps that sheet as it is.
  - `[medium]` `[patch]` The offer rule is judged once, before the question — the same defect as the first row.
  - `[medium]` `[patch]` Closing the project window during a push asks the description question twice — as the second row.
  - `[medium]` `[defer]` The Projects window's "Wait and Close" with a push — as above.
  - `[low]` `[reject]` Discard, then Cancel in a later question — as above.
  - `[low]` `[patch]` The missing mark stays — as above.
  - `[low]` `[reject]` The description tests start the work in the session, not from the window — the window tests drive the same calls by their controls, and the app check did a clone with a description.
  - `[low]` `[reject]` The window tests show the push sheet or a recording guard, not a description — as the row before.
  - `[low]` `[reject]` Settings and Configurations are tested with init only — as above.
  - `[low]` `[reject]` No fetch in the tests — the leave sheet treats push and fetch alike, with its own tests for both.
  - `[low]` `[reject]` Several questions at once are not tested — as above.
  - `[false]` `[reject]` No test starts a new check of the remotes during the work — nothing stops one: only the `leaving` signal reaches the checks, and the tests show it does not fire.
  - `[false]` `[reject]` The retried creation in the offer test is queued, not running — it ends behind the offer, which is what the requirement names; the second test has a running one.
  - `[low]` `[patch]` A failure with an unsaved description is not tested — as above.
  - `[low]` `[patch]` The close that waits for a push is not tested — true; its test came with the second row's patch.

### 2026-12-13 — Review pass (follow-up)
- verdicts: 40 findings — high 0, medium 7, low 29, false 4, maybe-false 0
- findings (blind-hunter):
  - `[low]` `[reject]` A close or quit that still asks (Settings, after the descriptions) is not seen, so the switch asks about the descriptions again — true by reading `AppWindows.mayClose`. It needs unsaved descriptions and unsaved Settings or Configurations edits, and a work that ends in the seconds between the two answers. The second question loses nothing, and the fix needs a new state in `AppWindows`.
  - `[low]` `[reject]` Discard, then a switch that is held back by the second check: the Settings or Configurations edits are gone — true; the user pressed Discard, and the questions must not change. An offer that appears during the question is rare.
  - `[medium]` `[defer]` A refusal by the Projects window's waiting close sheet counts as the user's Cancel — carried: in `deferred` already.
  - `[low]` `[reject]` The work counts as running while its switch question shows — carried: a state of its own would be needed.
  - `[low]` `[reject]` Nothing says that the project was only listed, and its row can lie in a collapsed group — true; the row is selected and in the list. It needs a selected, collapsed group and a refused switch, and the same holds for a clone listed before this change.
  - `[low]` `[reject]` The warnings and the trackable remote bookmarks of a listed project are dropped — true, and Story 14.97 is about both; the plan excludes them.
  - `[low]` `[reject]` The listing writes nothing to the log — true; no rule asks for it, and the clone's listing wrote none before.
  - `[false]` `[reject]` `lastFailure` goes stale after a Retry that is only listed — nothing in `app/lib` reads it, and its doc says "until a project opens", which is what it does.
  - `[low]` `[reject]` The new handle stays open when the question or the listing throws — carried: only a failed settings write gets there.
  - `[low]` `[reject]` The rule does not cover the open folder picker, a list question, a typed group name or a batch of dropped folders — true and older than this change, which keeps the clone's rule; each needs one more condition. The batch was rejected in the first pass too.
  - `[low]` `[reject]` A cancelled offer still holds the switch back during its exit — true for a fraction of a second; the project is in the list. Story 14.81 rejected the same for a clone.
  - `[low]` `[patch]` The design system's changelog line leaves the close out — true. Patched in `readme.md`.
  - `[low]` `[reject]` Several questions at one switch, a fetch, and init alone in Settings and Configurations — carried.
  - `[low]` `[reject]` Two test helpers loop without a limit, and the Git fixture uses the developer's config — the first is true, as in the helper it replaced; the test's own timeout ends it. The second is not: `Makefile.toml` pins `GIT_CONFIG_GLOBAL` for these tests.
- findings (edge-case-hunter):
  - `[low]` `[reject]` Warnings and trackable bookmarks of a listed project — as above, Story 14.97.
  - `[low]` `[reject]` The new project's path is the open project's: it asks to leave the project for itself, and a Cancel clears its status — it needs the half-made clone to be opened while it runs, and the next reading writes the status again.
  - `[low]` `[reject]` A quit or close in a later question — as the first row.
  - `[medium]` `[defer]` The Projects window's close sheet with a push — carried.
  - `[low]` `[reject]` An open from Recent queued behind a creation asks again — carried.
  - `[low]` `[reject]` Discard edits or Stop and Switch, then held back by the second check — as above.
  - `[medium]` `[defer]` The claim "each question exactly once" fails under the waiting close sheet, and in a later question of a quit or close — carried for the first; the second as the first row.
  - `[low]` `[reject]` Discard, then Cancel in a later question: the edits are gone — carried.
- findings (verification-gap):
  - `[medium]` `[patch]` The test "a close asked for while the question of … shows" raises the close before the answer, an order the app never has — true: the red button asks first and calls `closeProject` after it. The new coordinator test showed the defect behind it: with the switch asking first, the app opened the new project and then closed it. Patched with the check on the next turn.
  - `[low]` `[patch]` No test fails when the notice of another project goes too — true, and no witness named it. Test added; the code was right.
- findings (verification-gap, other findings):
  - `[medium]` `[patch]` The order in the first gap happens in the code today — the same defect, reproduced. While the question shows, its window is modal and drops a click on the red button, so a press by accessibility, or one already under way, gets there.
- findings (intent-alignment):
  - `[medium]` `[defer]` A push question that never appears under the waiting close sheet — carried.
  - `[low]` `[reject]` With an offer that appears during the question, the checks of the remotes were stopped although the project is only listed — true; the work had ended and the switch was due when they stopped, and the next poll checks again.
  - `[false]` `[reject]` Add directory stops a running check before the offer shows — carried.
  - `[low]` `[reject]` An offer for the same folder holds the retried creation's switch back too — true, as offers are told apart by their creation; the project is listed, and nobody adds the folder that is being created in everyday use.
  - `[low]` `[reject]` Discard, then Cancel or a held back switch: the edits are gone — carried.
  - `[false]` `[reject]` The cleared status and the cleared notice are not in the intent — the first pass added both for defects this change exposed; each has its test.
  - `[low]` `[reject]` The description tests start the work in the session — carried.
  - `[low]` `[reject]` Settings and Configurations with init only — carried.
  - `[low]` `[reject]` No fetch — carried.
  - `[low]` `[reject]` Only the push tests look at the row in the list; the others read the registry — true; the list shows the registry, with its own tests.
  - `[low]` `[reject]` Several questions at one switch are not tested — carried.
  - `[low]` `[reject]` The failure with a typed description is tested for a creation only — true; the three share the failure path, and the window tests show the note for all three.
  - `[medium]` `[patch]` The close is tested with a guard that answers at once — the verification gap's first row; patched.
  - `[low]` `[reject]` No test goes from a window control to a description question and back to the list — carried.
  - `[false]` `[reject]` An older assertion was turned round: a refused clone, init or conversion is now in the registry — that is requirement 7.

## Design Notes

- **One end for three calls.** `_clone` already has the wanted end. Move it into one private method that `_create` and `_clone` share, instead of copying it. `_leave()` moves into it, after the `opens` check, so a project that is only listed behind an offer stops no check. The signal then comes in the call's turn, no longer before it. That holds nothing up: no reading waits for a check of the remotes.
- **Why a creation stays in the queue.** Beside the queue, an open the user asks for during a creation would run first, and the creation would then switch away from it.
- **A close that waits its turn.** The user already answered for the open project when `closeProject` is called. Asking again at the creation's end would repeat the question, and after a Cancel the waiting close would still drop the text. The session knows this by itself: a flag set when `closeProject` is called and cleared when its turn starts. The end state is today's: no project open.
- **A quit that waits.** The quit asks its questions before the leave sheet waits for the work. Asking again at the switch would repeat them, and the quit would go on even after a Cancel. With a project open the new one is therefore only listed, as it already is when a push runs too. The difference: the next launch reopens the project the user had open, not the new one.
- **The open sheet.** The creation follows the clone's whole rule, not only the offer part. Otherwise it would ask its questions under the open sheet and the chosen project's open would ask them again.

## Verification

**Commands:**

- `cargo make test-app test/features/projects test/features/home test/features/sync test/features/settings test/features/graph/revset_configs test/features/window test/app test/architecture test/l10n` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` -- expected: 0 findings
- `dart format --set-exit-if-changed lib test widgetbook` in `app/` -- expected: unchanged

**Manual checks:**

- Running app (debug build, scratch home and jj config, Marionette), as far as it can be reached: open a scratch repository, type a description, clone a local repository: nothing asks until the clone ended, then one question; Cancel keeps the text, and the clone is in the list.

### Verification notes

Checks run, 2026-12-12:

- `cargo make test-app` with the nine paths above: all passed (+1545) before the review, all passed (+1560) after its patches.
- `cargo make --allow-private test-dart-analyze`: 0 findings, also after the patches.
- `dart format --set-exit-if-changed lib test widgetbook` in `app/`: 438 files, 0 changed, also after the patches.
- `flutter build macos --debug`: ok, before the review.
- Not run, by the gate rule: `cargo make test`, `cargo make test-full`, `cargo make coverage`.

App check (debug build before the review's patches, scratch home and jj config, Marionette): opened a scratch repository, typed a description, cloned a local Git repository from the Projects window.

- While the clone ran there was no question. When it had ended, the question window opened with the singular title.
- Cancel: the question went, the text was still in the form, "cloned" was a row in the list, and `openProject` in `settings.json` was still the first project.
- A second clone, then Discard description: the app switched to the second clone.
- Not seen in the running app: a creation and a conversion (Add directory opens the native folder picker), the quit, the leave sheet, and the look of the windows.

**Witnesses** (test: the failure seen without the change)

`app/test/features/home/unsaved_drafts_leave_test.dart`, before any change

- "a description typed while a creation / conversion runs is asked about once, at the switch: …": Expected `(1, null)`, Actual `(0, ProjectOpened)`.
- "a description typed before a creation / conversion / clone …" and "… while a clone runs …": Expected no matching candidates, found 1 widget with "Discard your unsaved description?" ("it starts without a question").

`app/test/features/projects/project_session_test.dart`, with the `opens` parameters added but unused

- "leaving fires as a switch or a close is asked for, …": Expected 0, Actual 1 ("a running creation leaves nothing yet").
- "asks once, when it is through; …" for conversion, init and clone: Expected empty, Actual `['leaving', 'ask']` (clone `['ask']`).
- "that may not open … only listed, …": Expected `ProjectAdded`, Actual `ProjectOpened` (clone: Expected empty, Actual `['ask', 'leaving']`).
- "that fails asks nothing …": Expected empty, Actual `['leaving', 'ask']` (clone `['ask']`).
- "a close that waits while … ends asks nothing more: …": Expected `ProjectAdded`, Actual `ProjectOpened`.

`app/test/features/projects/projects_window_test.dart`, group "with a project open"

- With the question and the signal put back before the work: "a clone starts at once while a push runs …": found 1 `leave-sheet`, expected none. The same test for a creation and a conversion, and "a creation / conversion that fails …": the work never started (Expected true, Actual false in the rig's wait for it). "a clone that is through after Wait and Switch opens": Expected empty, Actual `[switchProject]`. "a clone / creation / conversion leaves a running check of the remotes alone …": Expected not to contain `cancel changes origin`, Actual contained it.
- Without the window's rule for a creation: "a retried creation / conversion that is through behind another folder's offer …", "… while another folder is being checked …" and "… while the open sheet asks / waits …": the open project was expected to stay (or the chosen one to open), Actual `…/plain`.
- Without the quit in the rule: "a clone / creation / conversion that is through while a quit waits …": Expected `[quit]`, Actual `[quit, switchProject]`.

`app/test/features/settings/settings_config_file_page_test.dart` and `app/test/features/graph/revset_configs/revset_configs_window_test.dart`, with the question put back before the work

- "a project created while edits are open asks about them once, …" (Cancel, Discard edits): found 1 "Discard your edits to config.toml?", expected none.
- "while dirty a project that is created asks once, …" (Cancel, Discard): found 1 "Discard changes?", expected none.

`app/test/app/app_window_coordinator_test.dart`, without the check for a waiting close

- "its red button during a creation asks once: …": Expected `ProjectAdded`, Actual `ProjectOpened`.

Against the old source (`app/lib` of the baseline)

- "a guard that refuses keeps the project on a switch: …" (`app_window_coordinator_test.dart`): Expected `ProjectAdded`, Actual `ProjectSwitchCancelled`.
- "a creation that fails asks nothing about a typed description and keeps it" (`unsaved_drafts_leave_test.dart`): Expected no matching candidates, found 1 "Discard your unsaved description?".

For the review's patches, each before its patch

- "… that may not open any more when its question is answered is only listed" and "a close asked for while the question of … shows …" (`project_session_test.dart`, all three kinds): Expected `ProjectAdded`, Actual `ProjectOpened`.
- "a clone is only listed when a folder gets its offer while the clone waits to switch; …" (`projects_window_test.dart`): Expected the open project's path, Actual `…/repo`.
- "a clone / creation / conversion that is through while closing the project waits for a push …" (`projects_window_test.dart`): Expected `[close]`, Actual `[close, switchProject]`.
- "a retried creation / conversion that is through behind another folder's offer …" (`projects_window_test.dart`): Expected no "Permission denied", found 1.
- "… at a path listed as missing is no longer missing when it is only listed" (`project_session_test.dart`): Expected `(null, null)`, Actual `(ProjectStatus.missing, old)`.

No failure seen: the two "closesProject while …" tests (`leave_sheet_model_test.dart`) test the new getter, which did not exist before; its effect has the quit and close tests above as witnesses.

Follow-up review, 2026-12-13

- "its red button and the switch to a created project share one question, the switch asking first: …" (`app_window_coordinator_test.dart`), before the patch: Expected `ProjectAdded`, Actual `ProjectOpened`.
- The same test with the red button asking first passed before the patch. Without any check after the question: Expected `ProjectAdded`, Actual `ProjectOpened`.
- "a quit that joins the question of a clone / creation / conversion that is through: …" (`projects_window_test.dart`) also passed before the patch: the first pass had only read this case. Without any check after the question: Expected `…/code/work/api-server`, Actual `…/repo` (clone) and `…/plain`.
- "a clone that is only listed keeps the message about another project; …" (`projects_window_test.dart`), with the notice cleared whatever project it is about: Expected exactly one "Could not open top", found 0.

The entries above were read against their tests. One did not show what it was listed for in the app: "a close asked for while the question of … shows" calls the close before the answer. It still pins the count of waiting closes; the coordinator test now shows the app's order. One kept behaviour had no entry: with no project open, a project that is through under a waiting quit still opens. Without that condition, "⌘Q during a clone asks on the Projects window; …" and "⌘Q during a creation asks without Stop" fail (Expected `…/repo`, Actual null).

Checks run, 2026-12-13:

- `cargo make test-app` in parts: `test/features/projects test/app test/features/window test/architecture test/l10n` (+762), `test/features/home test/features/sync` (+543), `test/features/settings test/features/graph/revset_configs test/widgetbook` (+916), `test/features/graph/graph_error_real_worker_test.dart test/conformance` (+85): all passed. Two tests of `home_page_test.dart` failed in the first run until its wait helper pumped with a duration.
- `cargo make --allow-private test-dart-analyze`: 0 findings. `dart format --set-exit-if-changed lib test widgetbook` in `app/`: 438 files, 0 changed.
- Not run: the full gate and the coverage (gate rule), and the running app: the patched order can't be reached there by mouse, because the question's window is modal.

## Auto Run Result

Status: built

**Summary:** A clone, a creation and a conversion start at once. When the work has ended, each question about leaving the open project comes once; Cancel keeps that project with its texts and edits and lists the new one. With an offer for another folder, the open sheet, or a waiting quit or close of the open project, the new project is only listed, without a question.

**Files changed**

- `app/lib/src/features/projects/project_session.dart` — one end for all three calls; the questions before the work are gone.
- `app/lib/src/features/projects/projects_window.dart` — one rule for whether the new project may open; a successful Retry clears its old notice.
- `app/lib/src/features/projects/projects_work.dart`, `app/lib/src/features/sync/leave_sheet_model.dart` — the getter `closesProject`.
- Eight test files under `app/test/` — session, Projects window, descriptions over a real worker, Settings, jj log Configurations, window coordinator, leave sheet, home page (its wait helper).
- `_bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md`, `readme.md` — when the questions come. Not published.

**Review:** two passes of four lenses with 40 findings each. The log above has the reason for every rejected one.

- First pass, patched by root cause: 2 medium (the rule is checked again after the question; a close that waits for a push asks nothing twice) and 6 low (old failure notice, missing mark, design text, three test or witness gaps). Deferred: 1 medium (the switch question behind the Projects window's waiting close sheet).
- Follow-up pass, patched by root cause: 1 medium (a close that joins the switch's question: the app opened the new project and closed it again) and 2 low (a missing test for the notice of another project, a changelog line). Nothing new deferred: 4 findings are the deferred one again, 31 were rejected.

**Follow-up review:** not recommended: the follow-up pass patched no high finding. Tests settle the first pass's open risk: when the red button shares the switch's question, in either order, or ⌘Q joins it, the new project is only listed.

**Verification:** the targeted checks above, all green after the follow-up pass. The full gate and the coverage were not run (gate rule).

**Residual risks**

- After "Wait and Quit" with a project open, the next launch reopens that project, not the new one.
- With unsaved descriptions and unsaved Settings or Configurations edits, a work that ends between the two questions of a quit or close asks about the descriptions a second time. Nothing is lost.
- In the running app only the clone with a description was seen, before the reviews' patches. The creation, the conversion, the quit and the leave sheet are covered by tests alone.
