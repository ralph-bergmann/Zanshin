---
title: 'Closing Projects as the last window asks about unsaved text first'
type: bugfix # feature | bugfix | refactor | chore
ticket: '134' # the entry id from the ticket tree, or the story file's stem when the entry has no id; empty outside it
created: '2026-12-19'
status: done
baseline_revision: 'b098c2b3b5a616c4ad7fa7ba9bbc34a10f00209a' # the commit the work starts from, set before any code change
route: 'full' # oneshot | full — set by step-02
route_source: 'auto' # pinned | auto — set with route by step-02
risk: 'medium' # low | medium | high — set by step-02; a CI process can read it to decide how much review the change gets
review: 'thorough' # none | quick | thorough — set by step-04
review_source: 'pinned' # pinned | auto — set with review by step-04
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment, project-rules, design-and-wording] # ids of the lenses launched, set by step-04
review_loop_iteration: 0 # incremented by step-04 before each review loopback
followup_review_recommended: false # set by step-04 at Finalize — true if the LLM decided another review pass is worthwhile
context:
  - '{project-root}/.claude/skills/story-loop/run-rules.md'
  - '{project-root}/_bmad-output/project-context.md'
  - '{project-root}/_bmad-output/initiative-zanshin/architecture-zanshin/architecture-zanshin.md'
  - '{project-root}/_bmad-output/initiative-zanshin/glossary.md'
  - '{project-root}/_bmad-output/implementation-artifacts/design_system/components/settings/ConfigFilePage.prompt.md'
  - '{project-root}/_bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md'
  - '{project-root}/_bmad-output/implementation-artifacts/design_system/components/search/RevsetDialog.prompt.md'
  - '{project-root}/_bmad-output/implementation-artifacts/design_system/components/window/Window.prompt.md'
warnings: [oversized]
deferred: # append-only machine-readable deferred review findings; each item carries summary/evidence and optional location/severity
  - summary: 'In the Projects window a missing project shows only one of its two strike lines, on the name or on the path; ProjectRow.prompt.md strikes both. Older than this change.'
    evidence: 'Catalogue pictures at 1x of 2026-12-19, light and dark: "tree" strikes only the path of old-prototype, "close-prompt" only its name. Cause not checked; the line has decorationThickness .5. Not looked at on a Retina display.'
    location: 'app/lib/src/features/projects/projects_tree.dart:1747'
    severity: 'low'
    resolved: >-
      2026-12-19 — fixed (plan-14-134-to-14-137-visual-check-closing-run, commit 5cd1aa7c): both lines are at least one
      pixel of the screen thick. Seen in unscaled pictures at 1x and 2x.
  - summary: >-
      For Ralph: after "Wait and Close" in the Projects window, the question about unsaved edits can bring Zanshin in
      front of another app, perhaps minutes later. Two written rules contradict each other here.
    evidence: |-
      Read in the code, not tried in the app. No project is open, Settings or jj log Configurations has unsaved edits, and
      a clone runs. The user closes Projects, presses "Wait and Close" and goes to another app. The clone succeeds; as
      neither Projects nor its dialog is key, its project is only listed, so the close goes on as the last window, and the
      guard activates the window that asks. "Wait and Quit" already does the same.
      Place 1: ConfirmDialog.prompt.md, "When a dialog may open": a dialog that answers Quit or Close, or another window
      that asks this one, opens at once and may bring its window to the front.
      Place 2: the same paragraph: "a question asked because background work finished" waits while its window is not key.
      Window.prompt.md, "Projects window", also says that such a clone asks nothing and brings no window to the front.
      To decide: the question comes at once, as it does now, or it waits until the user is back in Zanshin, then for
      "Wait and Quit" too. The fix writes the answer into ConfirmDialog.prompt.md, and code only for the second one.
    location: >-
      app/lib/src/features/projects/projects_window.dart, _closeRequested; app/lib/src/features/window/app_windows.dart,
      mayClose
    severity: medium
    resolved: >-
      2026-12-19 — handed on: Ralph decided that the question waits until the user is back in Zanshin; notes on
      ticket 14.138.
---

<intent-contract>

## Intent

**Traces:** R3, R20

**Problem:** With no project open the app ends when the Projects window closes. Its close handler does not ask the close
guards, so unsaved text on the Config file page and unsaved edits in jj log Configurations are lost without a question.

**Approach:** When the Projects window closes as the last window, it asks the app's close guards as a quit does, after
its own questions. It closes only when no guard refuses.

## Boundaries & Constraints

**Always:**
- "The last window" means: no project window is open or on its way, so the app ends with Projects. It is decided after
  the question about a running clone or creation is answered.
- Order: the clone's or creation's sheet, then waiting failures and offers, then the close guards last. "Discard edits"
  drops the text at once, so nothing may refuse the close after the guards answered.
- AD-11: the guards that exist are reused.

**Never:**
- No new guard, no new dialog, no new text. The questions, their texts and buttons stay, and so do the questions of a
  quit, of closing and of switching a project.
- No guard for a short text field in Settings that is not written yet (AD-11).
- Other ways past an open dialog belong to 14.135.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| BUG-01, BUG-02 | Cancel | No project, unsaved text on the Config file page, Projects closes | Settings comes to the front and asks; Cancel keeps both windows and the text, the app goes on | No error expected |
| BUG-01, BUG-03 | Discard | As above, "Discard edits" | Projects closes and the app ends | No error expected |
| BUG-11 | jj log Configurations | No project, unsaved edits there, Projects closes | That window comes to the front and asks; Cancel keeps everything | No error expected |
| BUG-04 | Nothing unsaved | No project, nothing runs or waits | No question, the app ends | No error expected |
| BUG-05 | A project is open | Project window open, unsaved text | No question, Projects closes, the app goes on | No error expected |
| BUG-06 | Clone stopped | A clone runs, unsaved text; "Stop and Close", then Cancel | First "Close while the clone runs?", then the question in Settings; both windows stay | No error expected |
| BUG-05, BUG-06 | Clone succeeds | A clone runs, unsaved text; "Wait and Close", the clone succeeds | Its project opens, Projects closes, no question in Settings | No error expected |
| BUG-10 | Unseen failure | An unseen failure waits, unsaved text | No question in Settings, Projects stays, the text is there | No error expected |

</intent-contract>

## Code Map

- `app/lib/src/features/projects/projects_window.dart` -- `_closeRequested` (line 1056) is the only place to change. It
  asks `_work.askProjectsClose()`, refuses for unseen failures and offers, then calls `_windows.close(projectsWindowKey)`.
  The `else` branch (bring Projects to the front, show the waiting failure) must not run when a guard refused.
  The class doc of `ProjectsWindow`, "**Closing**" (line 90), describes the handler. `_disposed` says that the content
  went, as when a project opened meanwhile and the coordinator closed Projects.
- `app/lib/src/features/window/app_windows.dart` -- reuse, no new method. `isOpen(mainWindowKey)` is true for a window
  that is open or being created. `mayClose(kind: LeaveKind.quit)` asks every guard, front window first, and answers false
  at the first that refuses. `LeaveKind.quit`'s doc ("The app quits.") must also name this caller. The exit rule is in
  `unregister`. Do not use `session.repo` for "on its way": with a project open but no window, the app would end
  without the question.
- `app/lib/src/features/sync/leave_sheet_model.dart` -- read only. `askProjectsClose` uses the verb Close; `mayClose`
  does not replace it. With nothing running its guard answers true at once.
- `app/lib/src/features/settings/settings_window.dart` (`_guard`, 485),
  `app/lib/src/features/graph/revset_configs/revset_configs_window.dart` (`_guard`, 365) -- read only. Each brings its
  window to the front and asks, or joins the question that shows.
- `app/lib/src/app/app_window_coordinator.dart` -- read only. `_afterOpenInProjects` opens the project window, then
  closes Projects.
- `app/test/app/quit_order_test.dart` -- the pattern: a real `AppWindows` over `FakeWindowFactory` with `stackWindows`,
  Settings with an edited config file, Configurations made dirty through `revset-configs-item-c1` and
  `revset-configs-default`.
- `app/test/app/app_window_coordinator_test.dart` (`_Rig`) -- how to run the real coordinator over fake windows, with
  the exits recorded.
- `app/test/features/home/listed_project_toast_test.dart` (`_Rig`) -- how to mount window contents side by side while
  the registry has them, start a clone, press a button of the leave sheet, and alternate real time and pumps.
- `app/test/helpers/` -- `fake_windows.dart`, `fake_projects.dart` (`cloneGate`), `fake_projects_environment.dart`
  (`configFileTexts`), `settings_rig.dart` (`settingsWindow`), `fake_settings_reads.dart`, `shell_host.dart`,
  `settle_settings.dart`.
- `app/test/features/projects/projects_window_test.dart` -- its fake `_Windows` never opens the project window, also with
  a project open, so a close there now counts as the last one. Where a test breaks for that reason, correct the
  stand-in (with a project open, the project window is open), not the product.

## Tasks & Acceptance

**Execution:**
- [x] `app/test/app/last_window_close_test.dart` -- new widget tests for every row of the matrix, over a real
  `AppWindows` whose `exitProcess` is recorded, with the real contents of Projects, Settings and jj log Configurations.
  Close Projects with `windows.requestClose(projectsWindowKey)`, as ⌘W does. Run them before the fix and record the
  failures -- the witness at the level of the defect.
- [x] `app/lib/src/features/projects/projects_window.dart` -- ask the guards last, and only for the last window; close
  only while the content is still there; update the two doc comments -- the fix.
- [x] `app/lib/src/features/window/app_windows.dart` -- the doc of `LeaveKind.quit` and of `AppWindows`' close guards
  names the last close of Projects -- the comments stay true.
- [x] `_bmad-output/implementation-artifacts/design_system/components/window/Window.prompt.md`,
  `…/components/settings/ConfigFilePage.prompt.md`, `…/components/search/RevsetDialog.prompt.md` -- say that closing
  Projects as the last window asks about unsaved text first; `Window.prompt.md` also gives the order -- BUG-07.
- [x] `_bmad-output/implementation-artifacts/design_system/readme.md` -- the **Projects** bullet under WINDOWS
  ("closing it quits"), and a dated entry at the end of the change list in the form of the entries before it -- the
  design rule and its history.

**Acceptance Criteria:**
- BUG-07: The three cards shall state that closing Projects as the last window asks about unsaved text first.
- BUG-08: The new tests for BUG-01, BUG-02, BUG-03 and BUG-11 shall fail without the fix and pass with it.
- BUG-09: IF the reproduction passes on today's code, THEN the proof shall be recorded under `## Auto Run Result`.

## Implementation Notes

## Plan Change Log

## Review Triage Log

### 2026-12-19 — Review pass
- verdicts: 41 findings — high 0, medium 5, low 26, false 10, maybe-false 0
- findings:
  - `[low]` `[patch]` (blind-hunter) The comment that justifies the order is untrue when two windows hold edits — the second guard can still refuse after a Discard in the first; the comment now speaks of this window's own checks only.
  - `[low]` `[patch]` (blind-hunter) No test has unsaved edits in both windows — true; same cause as the gap about the quit's order, one test added for both.
  - `[false]` `[reject]` (blind-hunter) The cards promise more than the code keeps — each sentence speaks of the window that asks ("this window comes to the front", "Cancel keeps it and Projects open"), and that window keeps its edits; who asks first is in `ConfirmDialog.prompt.md`.
  - `[low]` `[reject]` (blind-hunter) The question goes on after a project opened meanwhile — true, but it needs an open that is still loading when the user closes Projects, the question stays true, and only the user's own "Discard edits" drops the text; taking a question back would need a new path in every guard.
  - `[low]` `[reject]` (blind-hunter) A failure or an offer that arrives while a guard asks is not shown — true, and the app ended without showing it before this change too; checking again would refuse the close after "Discard edits", which the ticket's order rules out.
  - `[low]` `[reject]` (blind-hunter) "About to open" claims more than `isOpen` checks — while a project still loads, its window is not on its way and the app does end, so the question is right; the words are the ticket's.
  - `[false]` `[reject]` (blind-hunter) The stand-in in `projects_window_test.dart` hides that gap — no test there closes Projects between a project's open and its window's creation, so the two rules give the same answer; `last_window_close_test.dart` runs the real coordinator.
  - `[medium]` `[patch]` (blind-hunter) BUG-10 is tested for a failure only, not for an offer — true; the offer test now counts the calls of a close guard.
  - `[low]` `[patch]` (blind-hunter) The front-to-back order is never exercised for this close — true; the new test with two edited windows passes the order in.
  - `[false]` `[reject]` (blind-hunter) The Cancel test checks less than its name says — `isEdited` follows the content itself (Settings: the editor's text against the file; jj log Configurations: the draft against the saved settings), so it is false once the edit is gone; BUG-06's test compares the text after Cancel.
  - `[low]` `[patch]` (blind-hunter) Comments on the reused guards leave out the last close of Projects — true for the three places in `settings_window.dart` and `revset_configs_window.dart`, now added; `app_exit_handler.dart` stays, what it says about a quit is still true.
  - `[false]` `[reject]` (blind-hunter) The opening sentences about closing contradict the new ending — the same paragraph names every exception one after another, as it did for failures and offers.
  - `[low]` `[patch]` (blind-hunter) `ConfirmDialog.prompt.md` holds the rule for the order and does not know this close — true; its order sentence and its bullet about the Projects window's clone or creation now name it.
  - `[low]` `[patch]` (blind-hunter) The cards use "unsaved text" and "unsaved edits" for one thing — true; the new sentences now say "unsaved edits", as `ConfirmDialog.prompt.md` does for these two windows.
  - `[low]` `[reject]` (blind-hunter) The test rig reports a timeout without a reason and cleans up only on success — the failing line names the wait, and a teardown would run too late for the check of pending timers; the other rigs in `test/app` end the same way.
  - `[low]` `[reject]` (edge-case-hunter) Discard in the first window, Cancel in the second: the first one's edits are gone — true, as on a quit; BUG-02 keeps only the text in the window that asked, and the questions of a quit must not change.
  - `[low]` `[reject]` (edge-case-hunter) An open that fails while the guard asks is never shown — as above: the ticket's order rules out a check after the guards.
  - `[low]` `[reject]` (edge-case-hunter) A project window that opens while the question shows leaves the question up — as above.
  - `[false]` `[reject]` (edge-case-hunter) The guards ask although a project is about to open — before its window is being created, closing Projects ends the app (`unregister` counts only open windows and those being created); the proposed check of `session.repo` would end it without the question.
  - `[low]` `[reject]` (edge-case-hunter) A short text row in Settings that is not written yet is lost — the ticket puts it out of scope, and AD-11 says it needs no guard.
  - `[medium]` `[patch]` (verification-gap) No test closes Projects while the project window is still being created — filed as a gap; a test that holds the creation was added.
  - `[medium]` `[patch]` (verification-gap) BUG-10 is tested for a waiting failure, not for a waiting offer — filed as a gap; see the offer test above.
  - `[low]` `[patch]` (verification-gap) No test shows that the guards are asked as a quit asks them — filed as a gap; see the test with two edited windows.
  - `[false]` `[reject]` (intent-alignment) The proof lives in a widget test with fake windows, not in the running app — the ticket says so itself: a run cannot start the app, "the widget test is the reproduction".
  - `[false]` `[reject]` (intent-alignment) Two definitions of "open or on its way" stand side by side — as above for the stand-in; the product follows the app's exit rule.
  - `[low]` `[reject]` (intent-alignment) Two windows with unsaved edits: Discard, then Cancel — as above, BUG-02 in its words.
  - `[low]` `[reject]` (intent-alignment) Failures and offers are not checked again after the answer — as above, the ticket's order.
  - `[false]` `[reject]` (intent-alignment) BUG-02 and BUG-11 compare the edited mark, not the content — as above, the mark follows the content.
  - `[low]` `[reject]` (intent-alignment) BUG-06 is tested with a clone, not with a creation — both go through the one `askProjectsClose` before the guards, and `projects_window_test.dart` covers its dialog for a creation; the ticket's table asks for the clone.
  - `[medium]` `[patch]` (intent-alignment) BUG-10 is tested with a failure, not with an offer — as above.
  - `[false]` `[reject]` (intent-alignment) BUG-04 is not tested with Projects as the only window — the red-button tests in `projects_window_test.dart` close it without any other window.
  - `[low]` `[reject]` (intent-alignment) "Wait and Close" with Zanshin in the background is not tested: the project is only listed and Settings asks — true, and it follows the ticket's definition of the last window; when that question may come to the front is the deferred item below.
  - `[false]` `[reject]` (intent-alignment) The diff cannot show that the tests failed first — the plan records it under "Witnesses".
  - `[low]` `[patch]` (intent-alignment) `ConfirmDialog.prompt.md` still describes the order only for a quit — as above.
  - `[medium]` `[defer]` (project-rules) After "Wait and Close" the question in Settings can take the keyboard from another app — true: when the clone ends while Zanshin is in the background, its project is only listed, the close goes on, and the guard activates Settings. Two rules of `ConfirmDialog.prompt.md`, "When a dialog may open", contradict each other here; for Ralph.
  - `[low]` `[patch]` (project-rules) No test fails when the guards are not asked as on a quit — as above.
  - `[low]` `[patch]` (project-rules) The new text calls a dialog a "sheet" — true; `Window.prompt.md` and the new test file now say "dialog".
  - `[low]` `[patch]` (design-and-wording) "MENU BAR & SHORTCUTS" still has the old rule for ⌘W on Projects — true; the row now says which window asks about what.
  - `[low]` `[patch]` (design-and-wording) The comments on the two guards still list the old occasions — as above.
  - `[low]` `[patch]` (design-and-wording) "Unsaved text" is the wrong name for what jj log Configurations asks about — as above.
  - `[low]` `[patch]` (design-and-wording) New text calls a dialog a "sheet" — as above.

## Design Notes

The decision stays in the Projects window's handler, because only it knows its failures and offers:

```dart
if (await _work.askProjectsClose() && /* every failure and offer is seen */) {
  // Last: Discard drops the typed text at once, so nothing may keep the window open after it.
  final bool closes = _windows.isOpen(mainWindowKey) || await _windows.mayClose(kind: LeaveKind.quit);
  if (closes && !_disposed) {
    _windows.close(projectsWindowKey);
  }
} else if (…)
```

Until a guard has answered, a project can still open and the coordinator can close Projects. The answer then must not
close a Projects window that was opened again, hence `_disposed`.

## Verification

**Commands:**
- `cargo make test-app test/app/last_window_close_test.dart` -- expected: the rows of BUG-01, 02, 03, 06 and 11 fail
  before the fix, all pass after it
- `cargo make test-app <path>` for `test/app`, `test/features/projects`, `test/features/home`, `test/features/settings`,
  `test/features/sync`, `test/features/window`, `test/features/graph/revset_configs`, `test/widgetbook` and
  `test/architecture` -- expected: all pass
- `dart format --set-exit-if-changed` on the changed Dart files, and
  `cargo make --allow-private test-dart-analyze` -- expected: no change, no finding

**Outcomes (implementation, 2026-12-19):**
- `last_window_close_test.dart`: 6 of 10 tests failed before the fix, all 10 pass after it.
- `cargo make test-app` for the nine folders above, `test/macos` and `test/test_worker_guard_test.dart`: 2901 tests pass.
- `dart format --set-exit-if-changed` on the four changed Dart files: no change. `test-dart-analyze`: 0 findings.
- Not done: a run of the new tests against mutations of the fix. The permission system refused it.

**Outcomes (after the review fixes, 2026-12-19):**
- `cargo make test-app` for the nine folders above: 2888 tests pass, among them all 12 of `last_window_close_test.dart`.
  Before the review fixes the same folders had 2886.
- `dart format --set-exit-if-changed` on the six changed Dart files: no change. `test-dart-analyze`: 0 findings.

**Witnesses:** all in `app/test/app/last_window_close_test.dart`, seen failing on the code before the fix.
- "Projects closes as the last window with unsaved edits in settings: that window comes to the front and asks, and
  Cancel keeps both windows and the edits" (BUG-01, BUG-02): `Expected: exactly one matching candidate, Actual: Found 0
  widgets with text "Discard your edits to config.toml?"`
- "… in settings: Discard edits closes Projects, and the app ends" (BUG-01, BUG-03): `tap()` found no button "Discard
  edits" in a `ZsConfirmDialog`, because no question came.
- "… in revset-configs: that window comes to the front and asks, …" (BUG-11): `Found 0 widgets with text "Discard your
  edits?"`
- "… in revset-configs: Discard edits closes Projects, and the app ends" (BUG-11): as for Settings.
- "a stopped clone: Projects asks about the clone first, then Settings about its text, …" (BUG-06): the wait for
  Settings' question ended with `Expected: true, Actual: <false>`.
- "an answer that comes after Projects went leaves a Projects window opened again alone": failed because no question
  came. It was not seen failing with the fix but without its `!_disposed`.

The tests for BUG-04, BUG-05, BUG-10 and the clone that succeeds pass with and without the fix. They guard what must stay
as it was.

Nobody has seen these three fail, because they came after the fix, with the review: "… with unsaved edits in two windows:
the one in front asks first, …", "Projects closes while the project window is on its way, …", and the count of the guard's
calls in "the red button keeps the window for an offer the user has not seen".

**Manual checks (if no CLI):**
- Pictures of the catalogue's `projects/projects-window/tree` and `projects/projects-window/close-prompt`, in light and
  in dark: the Projects window and its "Close while …" sheet look as before. That the question then comes up in
  Settings shows only in the whole app; a run must not start it, so the widget tests are the reproduction.
  Outcome (2026-12-19): done, and repeated after the review fixes. All four pictures were new each time. The window and
  the dialog match `Window.prompt.md` and `ConfirmDialog.prompt.md`, except for the strike lines in `deferred:`. There
  were no pictures from before the change to compare with.

## Auto Run Result

Status: built

**Summary:** When the Projects window closes as the last window, it now asks the app's close guards as a quit does, after
the question about a running clone or creation and after its waiting failures and offers. Settings and jj log
Configurations come to the front and ask about their unsaved edits. Cancel keeps every window open. No new guard, dialog or
text.

**Files changed:**
- `app/lib/src/features/projects/projects_window.dart`: the fix in `_closeRequested`, and its doc comments.
- `app/lib/src/features/window/app_windows.dart`, `app/lib/src/features/settings/settings_window.dart`,
  `app/lib/src/features/graph/revset_configs/revset_configs_window.dart`: doc comments that name the new occasion.
- `app/test/app/last_window_close_test.dart`: new, 12 widget tests over the real window coordinator.
- `app/test/features/projects/projects_window_test.dart`: the stand-in's project window is open while a project is; the
  offer test counts the guard's calls.
- Design system: `Window.prompt.md`, `ConfigFilePage.prompt.md`, `RevsetDialog.prompt.md`, `ConfirmDialog.prompt.md`, and
  in `readme.md` the change list, "WINDOWS" and "MENU BAR & SHORTCUTS".

**Review:** 41 findings of six reviewers: 5 medium, 26 low, 10 false.
- Patched: 18 findings, which are 9 entries: 2 medium (no test for a project window on its way; none for a waiting offer)
  and 7 low (no test for the order of a quit; the comment on the order; the comments on the two guards;
  `ConfirmDialog.prompt.md`; "unsaved text"; "sheet"; the ⌘W row of the menu bar section).
- Deferred: 1 finding, for Ralph: the question after "Wait and Close" while the user works in another app. The list also
  holds an older defect that the pictures showed (strike lines of a missing project).
- Rejected: 22 findings, 10 of them false. The other 12 describe what the ticket itself settles (the order, BUG-02's "the
  text in the window that asked", short fields out of scope) or cost more than they are worth. Each has its reason in the
  `## Review Triage Log`.

**Follow-up review:** not recommended. Two medium entries were patched, but the patches changed only tests, comments and
cards, so there is no unverified risk in the product to name.

**Verification:** see `## Verification`. All targeted checks pass; the full gate is the loop's.

**Residual risks:**
- Nobody has tried it in the running app; a run must not start it.
- Three tests and the check for a reopened Projects window were not seen failing against a broken fix, see "Witnesses".

**Use cases in the catalogue:**
- `projects/projects-window/tree`: nothing to press.
- `projects/projects-window/close-prompt`: opens with "Close while the clone runs?". Nothing to press.

**Only in the whole app** (the catalogue shows one window at a time), each time with no project open:
- Settings › Config file › type something, then close Projects with the red button or ⌘W. Settings comes to the front and
  asks "Discard your edits to config.toml?". Cancel keeps both windows and the text. "Discard edits" ends the app.
- The same with a changed entry in jj log Configurations: its question is "Discard your edits?".
- The same while a clone runs: the question about the clone comes first.

**Known limit:** a failure or an offer that comes up in Projects while Settings or jj log Configurations asks is not
checked again after the answer.

**BUG-09** does not apply: the reproduction failed on the code before the fix.
