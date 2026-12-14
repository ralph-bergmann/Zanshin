---
title: 'Story 14.106 closing run: no offer, failed open or failed clone of the Projects window gets lost'
type: bugfix
ticket: ''
created: '2026-12-14'
status: built
baseline_revision: 'fbb03172c0e4f275081cee85dde6c31ebf8c9396'
route: full
route_source: auto
risk: medium
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: true
context:
  - '_bmad-output/project-context.md'
warnings: [multiple-goals, oversized]
deferred: []
---

<intent-contract>

## Intent

**Problem:** Four items Story 14.106 deferred. In the Projects window (1) a second offer takes the place of the first one, (2) the first of two failed opens is lost when both come before the window exists, (3) a clone or creation that fails after the window went shows its failure nowhere, and (4) a clone that succeeds behind the open folder picker opens its project and closes the window under the picker.

**Approach:** Offers wait in a queue, as failures do. Failed opens wait in a list, as the reports of listed projects do. The window stays open after an open while another clone or creation still runs, so its failure has a place to show. An open folder picker counts as adding a folder, so a clone that ends behind it is only listed.

Terms: an **offer** is the sheet that asks to convert a folder, to create a repository in it, or to add the repository around it. **Listed** means that a project joined the list without being opened.

## Boundaries & Constraints

**Always:**

- A failure shows as a dialog on the Projects window, as Story 14.106 rules (Ralph, 2026-12-14). No toast or other surface for it.
- Unchanged: every text, the order of failures among each other, what the leave sheet asks, when a clone asks about leaving the open project.
- Comments say why, in plain language, and carry no story or ticket ids.

Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**

- Work beyond the four items; any change of Rust code, the FFI, `ZsConfirmDialog` or the leave sheet's questions. Change Story 14.106's code only as far as an item needs.
- Publish the design system; only its repo files change.
- Edit files through Bash (`sed`, `perl`, `python`, heredocs) or run inline scripts; use Edit and Write. Run commands in the foreground only. The implementer never commits; nobody edits git config.

Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| 1a | Second offer, first cancelled | An offer is open; File › Open Recent picks another plain folder; Cancel | The first offer stays until Cancel; then the second one shows, and its Create creates a repository in the second folder | — |
| 1b | Second offer, first confirmed | As 1a, but Create | The first project opens; the window stays for the second offer; after its Cancel the open is reported once, which ends the window | — |
| 1c | The project closes meanwhile | As 1b; the opened project is closed before the second offer is cancelled | The window stays; no open is reported | — |
| 2 | Two failed opens, no window | Two opens fail before the Projects window mounts | Both dialogs show, in the order of the opens | — |
| 3a | A save opens the repaired project while a clone runs; the clone fails | — | The project opens and the window stays; the clone's dialog shows with title and reason; the form keeps URL and folder | — |
| 3b | As 3a, the clone succeeds | — | Its project opens, and the window ends with that one open | — |
| 3c | A creation without its offer opens its project while a clone runs; the clone fails | — | As 3a | — |
| 4 | A clone succeeds while the folder picker is open | Add directory is pressed during the clone | The project is only listed, no open is reported; the picked folder is then handled as usual | — |

</intent-contract>

## Code Map

Paths are under `app/`. All four items are verified against the code at `fbb03172` and are real.

- `lib/src/features/projects/projects_window.dart` -- the controller `ProjectsWindowController` and the view.
  - Item 1: `_offer` (:356), `_ask` (:1176), `_closed` (:1274). Readers of `_offer`: `dispose` (:621), `_showNextFailure` (:793), `_dragUpdate` (:891), `_mayOpenMade` (:1236), `_Content.build` (:1550, the sheet has no key; the failure's sheet beside it has `ObjectKey(failure)`). Pattern to follow: `_failures` with `_shownFailure`.
  - Item 2: `_failedOpen` (:702) takes one report. `_attach` (:651) calls it after the first frame.
  - Item 3: `_opened` (:1156) and the end of `_addEach` (:1038) set `_waitingOpen`; `_showNextFailure` reports it through `_opens`, and the window's coordinator closes the window on that report (`lib/src/app/app_window_coordinator.dart` `_afterOpenInProjects`, read only). `_handle` (:1046) gets the `operation` that made the project; `_endWork` runs after `_handle`, so that operation still counts as running in `_opened`. `_repairOpened` (:713) is the save in Settings. `_sessionChanged` (:750) hears a close.
  - Item 4: `_picking` (:370), set by `_pickFolder` (:1284); `_mayOpenMade` (:1236).
  - The class doc (:56-112) and the doc of `onOpened` (:160) describe these rules.
- `lib/src/features/projects/projects_work.dart` -- `ProjectsWork`, whose only implementer is `LeaveSheetModel` (`lib/src/features/sync/leave_sheet_model.dart`: `_work` :61 holds the running ones, `working` :118).
- `lib/src/features/projects/project_session.dart` -- item 2: `_failedOpen` (:74), `failedOpen` (:133), `reportFailedOpen` (:173), `takeFailedOpen` (:180), `dispose` (:367), docs at :203, :291, :763. Pattern to copy: `listedReports` / `reportListed` / `takeListedReports` (:72, :129, :159-171).
- Tests: `test/features/projects/projects_window_test.dart` (`_Rig` :5509 with `add`, `pressOffer`, `startClone`, `startCreationWithoutOffer`, `through`, `pressFailure`, `failureText`, `settle`, `opened`; groups "failed opens made outside Projects" :789, "a broken config file" :1029 with `failed` and `save`, "failures and listed projects one after another" :1681, the picker tests :1756-1802; `openRecentProject` as the menu calls it at :1069), `test/features/projects/project_session_test.dart`, `test/features/sync/leave_sheet_model_test.dart`. Readers of `failedOpen` to follow the rename: these two, `test/features/home/home_page_test.dart` (:1517, :1565), `test/app/app_window_coordinator_test.dart` (:251, :268).
- Stand-in: `test/helpers/fake_projects_environment.dart` `chooseDirectory` waits on `pickerGate` and answers `pickerAnswers`; it needs no change.

## Tasks & Acceptance

**Execution:**

- [x] `app/test/features/projects/projects_window_test.dart` -- a red test for each matrix row, before its change -- the witnesses
- [x] `app/lib/src/features/projects/project_session.dart` and the tests that read `failedOpen` -- `failedOpens` is a list, `takeFailedOpens` takes all; a test in `project_session_test.dart` that two reports are both taken, in order, once -- item 2
- [x] `app/lib/src/features/projects/projects_work.dart`, `app/lib/src/features/sync/leave_sheet_model.dart`, `app/test/features/sync/leave_sheet_model_test.dart` -- say whether a clone or creation other than a given one runs -- item 3
- [x] `app/lib/src/features/projects/projects_window.dart` -- the four changes by the Design Notes; the class doc and the doc of `onOpened` follow -- items 1 to 4
- [x] `_bmad-output/implementation-artifacts/design_system/components/window/Window.prompt.md` (:24, :30), `components/controls/ConfirmDialog.prompt.md` (:54) and one dated line in `readme.md` after the last "2026-12-14" entry (:149) -- the new rules: a second offer waits for the first; the window stays while another clone or creation runs; a clone that ends behind the folder picker is only listed

**Acceptance Criteria:**

- WHILE an offer is open on the Projects window, a further offer shall wait, and WHEN the open one is gone, the next one shall show.
- WHEN failed opens were reported before the Projects window exists, the window shall show a dialog for each, in the order of the reports.
- WHEN a project opens while another clone or creation of the Projects window runs, the window shall stay open.
- WHILE the folder picker stands on the Projects window, a clone or creation that succeeds shall only join the list.
- IF no project is open any more, THEN the end of an offer or a failure's dialog shall not report an earlier open.
- All existing tests of the Projects window, the leave sheet and the coordinator shall pass with unchanged expectations, apart from the renamed `failedOpen`.

## Implementation Notes

- `ProjectsWork.workingBesides(operation)` is the new member; `working` is `workingBesides(null)`.
- `_endWith` in `projects_window.dart` is the one place that keeps an open for the report. `_opened` and the end of a batch both use it. It also drops the open when the project was closed while the offer's sheet left, a case `_sessionChanged` cannot catch because nothing waits yet.
- Beyond the Design Notes: `_closed` no longer looks for a report after a confirmed offer; `_ask` does it once the outcome is handled. Otherwise the open of the first offer would be reported between the end of the second offer's sheet and its outcome, and the window would close over a failed second creation.
- "No project is open" is read from `session.repo`, as the window's coordinator does.
- The `ObjectKey` on the offer's sheet is not what makes the second offer visible: `ZsSheet` plays its entrance again when `closing` turns back. The key gives each offer a state of its own.
- After the review: a failure stays in the queue while the leave sheet asks about it. `_showNextFailure` looks again for another running clone or creation before it reports an open, so `_waitingOpen` also holds the operation that made the project. `_ask` drops an offer of the same kind about the same path. An offer the user has not seen keeps the window from the red button, also one behind a failure's dialog.

## Plan Change Log

- 2026-12-14, after the review, without a loopback: the Design Note "Offers" said that two offers about one folder are not merged. The second one is out of date once the first is confirmed, so the same offer is now queued once. Nothing else in the plan's approach changed.

## Review Triage Log

### 2026-12-14 — Review pass

- verdicts: 33 findings — high 0, medium 5, low 25, false 3, maybe-false 0
- findings, Blind Hunter:
  - `[low]` `[patch]` The same folder picked twice queues two offers, and the second is out of date after the first — real: `_ask` always appended. The same offer is now queued once. A folder that a clone made while its offer waits stays as it was: rare, and jj refuses the second creation.
  - `[low]` `[patch]` The red button drops offers nobody has seen — real: `_closeRequested` looked only at failures. It now looks at offers too.
  - `[medium]` `[patch]` The check for other running work happens only when the project opens, not when the open is reported — real. The example given cannot happen, because a creation behind an unanswered failure is only listed. Two offers and the close sheet's Retry get there. `_showNextFailure` now checks again.
  - `[low]` `[patch]` The window stays open for good when the other clone is cancelled or only listed — the plan wants this, but the documents did not say it. `Window.prompt.md` now does.
  - `[low]` `[reject]` A waiting open ignores the folder picker and the questions — real only for a save in Settings while the picker or a question is up on Projects. It was like this before, is rare, and holding the open back needs an order between the picked folder and the report.
  - `[low]` `[reject]` A switch to another project while a clone runs does not bring the project window forward — real: the coordinator raises it only on the report. The user stays in the window they work in; raising it needs a second signal.
  - `[low]` `[reject]` `failedOpens` can hold outdated or equal entries — the window takes the list when it mounts, right after the report. Two opens of one broken project get two dialogs, as they do with the window open.
  - `[false]` `[reject]` Offers and failures do not show in the order they came — no document says so across both kinds. `Window.prompt.md` says that a failure waits while an offer is open.
  - `[low]` `[patch]` `Window.prompt.md` contradicts itself on when the window closes — corrected.
  - `[low]` `[reject]` Cancelling the picker still costs the clone its open — the rule item 4 asks for, the same as behind an offer. It is documented, and the project is in the list.
  - `[low]` `[patch]` No test confirms both offers — added.
  - `[low]` `[reject]` The batch test starts its clone in a way a user cannot — true, and a comment in the test says so. The guard is the same one the reachable tests 3a to 3c use.
- findings, Edge Case Hunter:
  - `[medium]` `[patch]` A waiting open closes the window under the leave sheet's failure question — real: the failure counted as seen and was dropped. It now stays while the sheet covers it.
  - `[medium]` `[patch]` Retry: the window closes under the creation that runs again — real, fixed by the second check in `_showNextFailure`.
  - `[low]` `[reject]` A save in Settings closes the window under the picker or a question — as above.
  - `[low]` `[patch]` The red button drops a queued offer — as above.
  - `[low]` `[patch]` The same folder picked twice — as above.
- findings, Verification Gap Reviewer:
  - `[low]` `[patch]` No test shows that the coordinator keeps Projects open without a report — taken as filed; a coordinator test added.
  - `[medium]` `[patch]` A waiting open closes Projects under the leave sheet's failure question — as above.
  - `[low]` `[patch]` The red button loses an unseen offer — as above.
  - `[low]` `[patch]` A queued offer can be out of date — as above.
- findings, Intent Alignment Auditor:
  - `[false]` `[reject]` Item 3 is fixed elsewhere than at `_endWork`, with a rule that could be Ralph's decision — no defect. Story 14.106 already rules that a failure is a dialog on the Projects window and that none is lost unseen; keeping the window follows from it.
  - `[medium]` `[patch]` The guard is evaluated once — as above.
  - `[low]` `[reject]` No test for a clone that is cancelled or only listed after an open — nothing looks at the end of that clone any more, so there is no branch to test. The rule is documented now.
  - `[low]` `[patch]` Closing the window loses the second offer — as above.
  - `[low]` `[patch]` Equal offers queue — as above.
  - `[low]` `[reject]` The tests call `openRecentProject`, not the menu item — it is the function the menu item runs, and `home_page_test.dart` covers the rows.
  - `[low]` `[reject]` The tests of item 2 report the failures by hand — that reopen-last and Recent report is tested in `project_session_test.dart` and `home_page_test.dart`.
  - `[low]` `[reject]` A cancelled picker and a creation behind the picker are not tested — the same condition in `_mayOpenMade` decides all of them.
  - `[low]` `[reject]` A repair can close the window under the picker — as above.
  - `[false]` `[reject]` Dropping the open of a closed project is named by no item — it follows from items 1 and 3: the window now stays longer after an open, and a report without a project would bring up an empty project window.
  - `[low]` `[patch]` The tests read `onOpened`, not the windows — the coordinator test added above covers the other half.
  - `[low]` `[reject]` The repair tests call `configFileSaved`, and the batch test the button's callback — the existing repair tests do the same; the batch test as above.

## Design Notes

**Offers.** A list `_offers` in the order they came; `_offer` becomes a getter for its first entry. `_ask` appends, `_closed` removes. The sheet needs `ObjectKey(offer)`, else the next offer takes over the state of the one that played its exit. The same offer about the same folder is queued once: after its confirm a second one would be out of date.

**A waiting open waits for offers too.** In `_showNextFailure` the report of `_waitingOpen` also waits while `_offer` is set. Without that, confirming the first offer would end the window under the second. The open folder picker does not hold the report back. A report without an open project would bring up an empty project window, so `_sessionChanged` drops `_waitingOpen` when no project is open.

**The window stays (item 3).** In `_opened`, and at the end of a batch in `_addEach`, the open is not kept for the report when a clone or creation other than the one that made this project runs. It is not caught up on later: after a failed clone its form must stay usable, a clone that succeeds reports its own open, and after one that is only listed the user closes the window. Everything else of `_opened` runs as before. `ProjectsWork` gets one member for "another one runs"; `working` is the same question without an exception.

Rejected for item 3: opening the Projects window again when the clone fails. It needs the window's actions and the kind of the work outside the window, and it would not help a clone that fails between the report and the close. Also rejected: a toast in the project window, as Story 14.106 wants failures as dialogs.

**Item 4.** `_picking` joins the conditions of `adding` in `_mayOpenMade`.

## Verification

**Commands** (repo root; paths relative to `app/`):

- `cargo make test-app test/features/projects` · `test/features/home` · `test/features/sync` · `test/app` · `test/widgetbook` · `test/architecture` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` -- expected: no findings
- `dart format --set-exit-if-changed` on the touched Dart files -- expected: nothing changed

**Results** (2026-12-14, on the committed code, after the review's fixes):

- `cargo make test-app`, one folder after another: `test/features/projects` 534 passed · `test/features/home` 177 · `test/features/sync` 490 · `test/app` 205 · `test/widgetbook` 661 · `test/architecture` 4. `test/l10n` 7 passed before the review's fixes; no text changed since.
- `cargo make --allow-private test-dart-analyze`: 0 findings. `dart format`: 34 files, 0 changed.
- `flutter test test/design` in `packages/zanshin_ui` (it reads the design system): 83 passed.
- One run before the review's fixes had `test/features/home` and `test/widgetbook` side by side. There one test of `unsaved_drafts_leave_test.dart` failed ("the form's text and the composer's show under their commit once their change becomes divergent"). Alone, `test/features/home` passed before and after the fixes.
- Not run: the full gate (gate rule), and a look at the running app or the catalogue.

**Witnesses.** In `projects_window_test.dart`, red before any change:

| Row | Test | Failure seen |
|---|---|---|
| 1a | "the second waits until the first is cancelled; its Create creates in the second folder" | Found 0 widgets with text "Create a jj repository in one?" |
| 1b | "once the first opened its project the window stays for the second; its Cancel ends the window" | the same |
| 1c | "a project closed before the second is cancelled is not reported; the window stays" | the same |
| 2 | "two from before the window mounts both show, in the order of the opens" | at location [0] is 'Could not open top' instead of '…/code/gone does not exist.' |
| 3a | "a save opened the repaired project; the clone that fails shows its dialog and keeps the form" | Expected: empty, Actual: [Instance of 'ProjectOpened'] |
| 3b | "a save opened the repaired project; the clone that succeeds opens its own, which ends the window" | the same |
| 3c | "a creation without its offer opened its project; the clone that fails shows its dialog" | the same |
| 3, batch | "a dropped folder opened its project; the batch that ends during the clone keeps the window" | the same |
| 4 | "a clone that succeeds while the folder picker is open is only listed; the picked folder then opens" | (true, ProjectEntry(…)) instead of (true, null): the clone opened |
| 1c, failure | "behind a failure's dialog: its end reports no open" | Expected: empty, Actual: [Instance of 'ProjectOpened'] |
| 1c, exit | "while its offer's sheet leaves: no open is reported" | the same |

After the review, red before the fix each one names:

| Fix | Test | Failure seen |
|---|---|---|
| A failure under the leave sheet stays | "the window stays while the sheet asks" | Expected: empty, Actual: [Instance of 'ProjectOpened'] |
| Look for other work at the report | "Retry: the window stays for the creation, and the sheet shows that it failed again" (red also with the fix above in place) | the same, while the creation runs |
| One offer per folder and kind | "a folder picked twice has one offer" | Expected: empty, Actual: ['projects-offer'] |
| An unseen offer keeps the window | "the red button keeps the window for an offer the user has not seen" | Expected: empty, Actual: ['projects'] |
| The same | "the red button keeps the window for an offer behind a failure's dialog" | the same |

Seen red with one piece of the change taken back:

| Piece taken back | Test | Failure seen |
|---|---|---|
| `_sessionChanged` drops the waiting open | 1c, and "behind a failure's dialog: its end reports no open" | Expected: empty, Actual: [Instance of 'ProjectOpened'] |
| `_endWith` without the check for a closed project | "while its offer's sheet leaves: no open is reported" | the same |
| `_closed` reports also after a confirm | "a creation from the second that fails shows its dialog before the window ends" | the same; since the review's fixes opened (0, …/one) instead of (1, …/one) |
| `_ask` does not look for a report at its end | "a creation from the second that is only listed ends the window with the open of the first" | opened (0, …/one) instead of (1, …/one) |
| `ObjectKey(offer)` | 1a | Expected: not same instance as _ZsConfirmDialogState |
| `reportFailedOpen` appends | `project_session_test.dart` "two failed opens reported before anyone takes them are both taken, in order, once" | at location [0] is /r/a instead of /r/gone |
| `_showNextFailure` forgets an open it reported | "Create in both: the second project is the open one, and one open ends the window" | opened (2, …/two) instead of (1, …/two) |
| The coordinator's `_sessionChanged` leaves Projects open (here made to close it) | `app_window_coordinator_test.dart` "a project that opens without a report from there keeps Projects open until the report" | Expected ['main', 'projects'], Actual ['main'] |
| `workingBesides` leaves the given operation out | `leave_sheet_model_test.dart` "opening from the Projects window with no clone or creation running goes at once, a fetch running or not" | Expected (true, false), Actual (true, true) |

## Auto Run Result

Status: built

**Items:**

1. A second offer overwrites the first: **fixed** (0e49799489bd62861cdc80d52c8d567f403281f2). Offers wait in a queue, and each shows. The same offer about the same folder is queued once. The red button keeps the window while an offer waits that the user has not seen.
2. Two failed opens share one slot: **fixed** (0e49799489bd62861cdc80d52c8d567f403281f2). `ProjectSession.failedOpens` is a list, and the window shows a dialog for each.
3. A failure after the Projects window is gone shows nowhere: **fixed** (0e49799489bd62861cdc80d52c8d567f403281f2). The window stays open after an open while another clone or creation runs, so the failure's dialog and the clone form are still there.
4. A clone that succeeds behind the folder picker closes the window under it: **fixed** (0e49799489bd62861cdc80d52c8d567f403281f2). It is only listed.

None was rejected or deferred; none needs a decision from Ralph.

**Files changed:**

- `app/lib/src/features/projects/projects_window.dart` -- the queue of offers, the conditions for ending the window, the picker
- `app/lib/src/features/projects/project_session.dart` -- `failedOpens`, `takeFailedOpens`
- `app/lib/src/features/projects/projects_work.dart`, `app/lib/src/features/sync/leave_sheet_model.dart` -- `workingBesides`
- `app/test/features/projects/projects_window_test.dart`, `project_session_test.dart`, `app/test/features/sync/leave_sheet_model_test.dart`, `app/test/app/app_window_coordinator_test.dart` -- new tests; `app/test/features/home/home_page_test.dart` -- the rename
- design system (repo files only, not published): `Window.prompt.md`, `ConfirmDialog.prompt.md`, the change log in `readme.md`

**Review:** 33 findings from four lenses: 18 patched, 15 rejected (reasons in the triage log), none deferred. By cause, the patches are two `medium` entries (a waiting open closed the window under the leave sheet's failure question; Retry there closed it under the running creation) and six `low` ones (equal offers, the red button, two missing tests, two gaps in `Window.prompt.md`).

**Follow-up review recommended: true.** Two `medium` entries were patched. The unverified risk is the rule for when a waiting open ends the window. One case is read, not tested: two offers, the first opened its project, the creation from the second failed under the "Close while …" sheet, and the user chooses Keep Open. The failure then counts as seen, the waiting open is reported, and Projects closes although the user kept it open.

**Verification:** see "Results" above. Not run: the full gate (gate rule). Not looked at: the running app.

**Residual risks:**

- The Keep Open case above.
- A save in Settings that opens the repaired project while the folder picker or a question is up on Projects still closes the window under it, as before this run.
- Offers are compared by the path as given: one folder reached through a symbolic link gets two offers.
