---
title: "Story 14.81 closing run: the clone form closes when its clone was only listed"
type: bugfix
ticket: ''
created: '2026-12-12'
status: built
baseline_revision: 'bbb96bfc66f718fcababc62cdfd86a760c20e47d'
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
      jj's warnings about a clone are lost when the clone is only listed.
    evidence: |-
      Read in the code, not tried. `ProjectSession._clone` hands the clone's `warnings` and `trackableRemoteBookmarks` only to `_switchTo`. For a clone that is only listed it returns `ProjectAdded`, which carries neither, so a warning such as jj's about a missing name and email shows nowhere. `jj git clone` prints it. Older than this run.
    location: >-
      app/lib/src/features/projects/project_session.dart, _clone
    severity: low
    resolved: >-
      2026-12-12 — handed on: Story 14.97, item 3
---

<intent-contract>

## Intent

**Problem:** Story 14.81 deferred one item. (1) The clone form stays open and filled, with Clone enabled, after its clone succeeded but was only listed (the clone ended while the open sheet showed, while an added folder was checked, or behind an offer). When the user then cancels, the form looks as if the clone had not run, and pressing Clone again is refused because the folder is not empty.

**Approach:** (1) The form closes after every clone that succeeded, whether its project opened or was only listed. After a failed, refused or cancelled clone it stays as it is.

## Boundaries & Constraints

**Always:**
- Work off only this item. Change Story 14.81's code only as far as the item needs.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**
- Change when a clone opens its project and when it is only listed.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

</intent-contract>

## Implementation Notes

- **Route:** oneshot, because the change is one condition in `_clone` and its widget tests.
- **The item is real, read from the code:** `ProjectsWindowController._clone` calls `_closeCloneForm` only for `ProjectOpened`. `ProjectSession.clone` ends as `ProjectAdded` when `opens` answers false or leaving the open project was refused; the repository is on disk and in the registry then. The two new tests showed it before the change: the form was still there after Cancel.
- **Change:** `_clone` closes the form for `ProjectAdded` too. The class comment states the rule.
- **When the open sheet's Cancel can show it:** with the clone as its only operation the sheet goes by itself once the clone ends, and the chosen project opens. The form stays in sight only when a push still runs beside the clone, so the test for the open sheet has one.
- **Files:** `app/lib/src/features/projects/projects_window.dart`, `app/test/features/projects/projects_window_test.dart`. The stand-in `FakeProjectRepos` did not need a correction.

## Plan Change Log

## Review Triage Log

### 2026-12-12 — Review pass
- verdicts: 21 findings — high 0, medium 0, low 14, false 7, maybe-false 0
- findings:
  - `[low]` `[reject]` (blind-hunter) A "Clone failed" notice stays after a second clone that was only listed — real, and older than this run. It needs a failed clone, a second one that ends behind a sheet, and a Cancel; the fix needs a check that the notice is the clone's, since it can be about another folder.
  - `[low]` `[reject]` (blind-hunter) A listed clone in a collapsed group, or one a search hides, shows no row — real but rare, and the same for folders dropped on a collapsed group; the fix adds expanding and a rule for the search.
  - `[low]` `[defer]` (blind-hunter) A listed clone's warnings are lost — real by reading, older than this run.
  - `[low]` `[patch]` (blind-hunter) No test reads the form when the clone ends while a folder is checked — assertion added to "a clone that succeeds while the folder is being checked is only listed; then the folder opens".
  - `[low]` `[patch]` (blind-hunter) No test reads the form when leaving the open project was refused — assertion added to "a clone that ends during a push with no open sheet asks to switch; Cancel lists the clone".
  - `[low]` `[patch]` (blind-hunter) No test shows that a clone that fails behind the offer keeps its form — assertion added to "a clone that fails behind the offer shows its notice under it; the offer stays".
  - `[low]` `[reject]` (blind-hunter) The sheet has no control to return the focus to when the form's Cancel had it — true (`ZsSheet` skips an opener that is gone); the window then has no focused control, as after the form's own Cancel and as when the window opens. Handing the focus on adds a rule for one rare case.
  - `[false]` `[reject]` (blind-hunter) The plan says the story deferred one item, but it deferred two — names no defect in the code; the other one, the check in the running app, was not given to this run.
  - `[false]` `[reject]` (blind-hunter) The plan has no witnesses and no check results — names no defect in the code; both are recorded below.
  - `[low]` `[patch]` (blind-hunter) The class comment does not say what happens to the form — one sentence added.
  - `[low]` `[patch]` (blind-hunter) The test of the open sheet does not check that the open project stayed, and ends without waiting — the check is added. The wait is not needed: the neighbour waits for the clone's own spinner, which is gone by then.
  - `[low]` `[reject]` (edge-case-hunter) The listed clone's row can be hidden by a collapsed group or a search — the same entry as the blind hunter's.
  - `[low]` `[reject]` (edge-case-hunter) The focus has nowhere to return to — the same entry as the blind hunter's.
  - `[false]` `[reject]` (verification-gap) The plan has no witnesses, check results and run result — names no defect in the code; recorded below.
  - `[false]` `[reject]` (intent-alignment) The open sheet with the clone as its only operation has no check of the form — the sheet leaves by itself when the clone ends, so there is no Cancel to press.
  - `[low]` `[patch]` (intent-alignment) No check of the form when the clone ends while a folder is checked — the same entry as above.
  - `[low]` `[patch]` (intent-alignment) No check of the form when leaving the open project was refused — the same entry as above.
  - `[false]` `[reject]` (intent-alignment) The refusal of a second clone is not exercised — "a destination that is not empty is refused by the verb with jj's text" covers it.
  - `[low]` `[patch]` (intent-alignment) The tests read the form only after Cancel, not when the clone ends — the check added for the folder being checked reads it right when the clone ends.
  - `[false]` `[reject]` (intent-alignment) No new sign of success — the clone is listed and selected, as every folder that is only listed.
  - `[false]` `[reject]` (intent-alignment) Missing run result, witnesses and outcomes in the plan — recorded below.

## Verification

**Commands:**
- `cargo make test-app test/features/projects` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` -- expected: 0 findings
- `dart format --output=none --set-exit-if-changed .` in `app` -- expected: 0 changed

**Checks run (2026-12-12), on the final code:**
- `cargo make test-app test/features/projects`: 366 passed
- `cargo make test-app test/features/sync/leave_sheet_model_test.dart`: 40 passed
- `cargo make test-app test/app`: 194 passed
- `cargo make --allow-private test-dart-analyze`: 0 findings
- `dart format --output=none --set-exit-if-changed .` in `app`: 0 changed
- Not run: the full gate and coverage (gate rule), the Rust checks and the parity oracle (no Rust and no jj verb changed), the catalogue and the running app

**Witnesses** (all in `app/test/features/projects/projects_window_test.dart`, group "opening during a clone"). The first four failed without the change at `expect(rig.id('projects-clone-url'), findsNothing)`: "Found 1 widget".
- "cancelling the offer once the clone behind it is listed shows no clone form; Clone… opens it empty": written and red before the change.
- "cancelling the open sheet after the clone was listed, while a push still runs, shows no clone form": written and red before the change.
- "a clone that succeeds while the folder is being checked is only listed; then the folder opens": new assertion, red with the change taken back.
- "a clone that ends during a push with no open sheet asks to switch; Cancel lists the clone": new assertion, red with the change taken back.
- "a clone that fails behind the offer shows its notice under it; the offer stays": guards the other side, the old code passes it. With the form closing after every clone that was not cancelled it failed at `expect(find.text('https://example.com/repo.git'), findsOneWidget)`: "Found 0 widgets".

## Auto Run Result

Status: built

**Items**
1. Fixed (cc90befd). The clone form closes after every clone that succeeded, also one that was only listed. After a failed, refused or cancelled clone it stays filled.

**Files changed**
- `app/lib/src/features/projects/projects_window.dart` -- `_clone` closes the form for a listed clone too; the class comment says so
- `app/test/features/projects/projects_window_test.dart` -- two new tests, and one more assertion in three existing tests

**Review:** 21 findings from four lenses. Five entries patched (eight findings), all `low`: four in the tests, one in the class comment. One entry deferred: jj's warnings about a clone are lost when the clone is only listed. Twelve findings rejected:
- A "Clone failed" notice of an earlier try stays above the list: rare, older than this run, and the fix needs a rule for whose notice it is.
- A collapsed group or a search can hide the listed clone's row (two findings): rare; the fix adds more rules.
- The sheet has nowhere to return the focus to when the form's Cancel had it (two findings): the same as after the form's own Cancel.
- The plan names one deferred item of two: the other one was not given to this run.
- Missing witnesses and results in the plan (three findings): recorded now.
- No check of the open sheet with the clone alone: it has no Cancel left once the clone ends.
- The refusal of a second clone is not exercised: an existing test covers it.
- No new sign of success: the clone is listed and selected.

**Follow-up review:** not recommended (patched: high 0, medium 0, low 5).

**Verification:** the targeted checks above, all passed.

**Residual risks:** the change was not looked at in the catalogue or the running app; it shows nothing new, the form only goes earlier.
