---
title: "Story 14.82 closing run: starting a clone takes the note of the failed one away"
type: bugfix
ticket: ''
created: '2026-12-12'
status: built
baseline_revision: '33d278dc683aa2f0d0720af46beb7ea03dab26fb'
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
      The note of a failed conversion or new repository stays while the leave sheet's Retry creates it again.
    evidence: |-
      Read in the code, not tried. `_createAgain` starts the creation without taking the earlier "Conversion failed" or init note away. The note then stands under the sheet while the creation runs. It also stays when the switch away from an open project is refused, because `_handle` returns for `ProjectSwitchCancelled`. A success or another failure replaces it. Older than this run; its item named only "Clone failed".
    location: >-
      app/lib/src/features/projects/projects_window.dart, _createAgain
    severity: low
    resolved: >-
      2026-12-12 — handed on: Story 14.97, item 4
---

<intent-contract>

## Intent

**Problem:** Story 14.82 deferred one item. (1) The note "Clone failed" in the Projects window stays while the next clone runs, after that clone is cancelled, and after it succeeded but was only listed. In its error look it reads as a failure of the current clone.

**Approach:** (1) Starting a clone takes the note of an earlier failed clone away. Only one clone runs at a time, so the note is then gone for all three cases. A note about something else stays.

## Boundaries & Constraints

**Always:**
- Work off only this item. Change Story 14.82's code only as far as the item needs.
- A note about another failure (a folder that did not open, a failed conversion) and its pending repair stay when a clone starts: saving the repaired config file must still open that project.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**
- Publish the design system to claude.ai; its changes go to the repo files only.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

</intent-contract>

## Implementation Notes

- **Route:** oneshot, because the change is one condition in `_startClone` and its widget tests.
- **The item is real, read from the code:** `_startClone` leaves `_notice` alone; `_handle` returns for `ProjectSwitchCancelled` and only selects the project for `ProjectAdded`. The leave sheet's Retry starts its clone through `_startClone` too.
- **Change:** `_startClone` takes the note away when its title is "Clone failed". The title names the note's kind: it has no parameter and no other note has it. A marker in the note would touch every place that makes one.
- **The pending repair stays:** the first version used `_setNotice(null)`, which also drops the repair the user started with Open config file. When the next clone failed on the same file, saving it no longer ended the message. The review found this; `_startClone` now clears only the note. A clone's repair never opens a project, so one left without a note does nothing when its file is saved.
- **Not changed:** `_handle`. A note of an earlier clone cannot be there when a clone ends.
- **Design system:** `Window.prompt.md` describes when the message goes, so it got one sentence, and `readme.md` one log line. Not published.
- **Files:** `app/lib/src/features/projects/projects_window.dart`, `app/test/features/projects/projects_window_test.dart`, the two design-system files. The stand-in `FakeProjectRepos` did not need a correction.

## Plan Change Log

## Review Triage Log

### 2026-12-12 — Review pass
- verdicts: 21 findings — high 0, medium 3, low 13, false 5, maybe-false 0
- findings:
  - `[medium]` `[patch]` (blind-hunter) Cloning again drops the pending repair, so a second "Clone failed" outlives the repaired file — shown by a new test, red on the first version; `_startClone` now clears only the note.
  - `[low]` `[reject]` (blind-hunter) The note's kind is read from its title — true, and nothing goes wrong today: the title has no parameter, no other note has it, and the app has one language. A marker adds a field and a parameter to every place that makes a note.
  - `[low]` `[defer]` (blind-hunter) A retried conversion or new repository keeps its old failure note — real by reading, older than this run, not in the item.
  - `[low]` `[patch]` (blind-hunter) The guard test does not prove that a clone ran and was cancelled — both checks added.
  - `[low]` `[reject]` (blind-hunter) Only one kind of other note is tested — the condition names one title, so every other note takes the same path; more cases add nothing.
  - `[medium]` `[patch]` (blind-hunter) No test has a second clone that fails too — the new test for the pending repair does; same entry as the first.
  - `[false]` `[reject]` (blind-hunter) The plan has no witnesses and no check results — names no defect in the code; recorded below.
  - `[low]` `[patch]` (blind-hunter) The class comment does not state the rule — one sentence added.
  - `[low]` `[patch]` (blind-hunter) The sentence in `Window.prompt.md` stands apart from the other rules for when the message goes, and does not name Retry — moved to the end of the paragraph, Retry named.
  - `[low]` `[patch]` (blind-hunter) `_startClone` notifies before the work is reported — gone with the first entry's fix: clearing the note no longer notifies by itself.
  - `[low]` `[defer]` (edge-case-hunter) A retried conversion or new repository keeps its old failure note — the same entry as the blind hunter's.
  - `[false]` `[reject]` (edge-case-hunter) "Only one clone runs at a time" is true per window only — the finding itself says the note is not affected: a clone of a closed window never reaches `_handle`.
  - `[medium]` `[patch]` (verification-gap) After a second failed clone, saving the repaired file no longer removes the note — the same entry as the blind hunter's first.
  - `[false]` `[reject]` (verification-gap) The plan has no witnesses — names no defect in the code; recorded below.
  - `[low]` `[reject]` (intent-alignment) The state after Cancel is not shown red by itself — the test stops at the running clone first; both checks read the same note, which one line takes away.
  - `[low]` `[reject]` (intent-alignment) A clone that is listed while an added folder is being checked is not tested with an earlier note — the note goes at the start, before either way to be only listed; the offer case covers it.
  - `[medium]` `[patch]` (intent-alignment) No test has a "Clone failed" note with Open config file — the same entry as the blind hunter's first.
  - `[false]` `[reject]` (intent-alignment) The test of the note about a project passes without the change — it is a guard; the witnesses below say so and name what makes it fail.
  - `[low]` `[reject]` (intent-alignment) The note's kind is read from its title — the same as the blind hunter's.
  - `[false]` `[reject]` (intent-alignment) No witnesses, check results and run result in the plan — names no defect in the code; recorded below.
  - `[low]` `[defer]` (intent-alignment) Other retried creations are not covered — the same entry as the blind hunter's.

## Verification

**Commands:**
- `cargo make test-app test/features/projects` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` -- expected: 0 findings
- `dart format --output=none --set-exit-if-changed .` in `app` -- expected: 0 changed

**Checks run (2026-12-12), on the final code:**
- `cargo make test-app test/features/projects`: 386 passed
- `cargo make test-app test/features/sync/leave_sheet_model_test.dart`: 40 passed
- `cargo make test-app test/app`: 194 passed
- `cargo make test-app test/widgetbook/ds_manifest_parity_test.dart`: 1 passed
- `cargo make --allow-private test-dart-analyze`: 0 findings
- `dart format --output=none --set-exit-if-changed .` in `app`: 0 changed
- `cargo make test-app test/widgetbook`: 655 passed, before the review's patch; not run again
- Not run: the full gate and coverage (gate rule), the Rust checks and the parity oracle (no Rust and no jj verb changed), the running app

**Witnesses** (all in `app/test/features/projects/projects_window_test.dart`):
- "cloning again after a refused clone takes its note away; cancelling that clone leaves none": red before the change at `expect(find.text('Clone failed'), findsNothing)` while the second clone runs: "Found 1 widget". The check after Cancel comes later in the same test and was not reached.
- "a clone that is only listed leaves no note of the refused one before it": red before the change at `expect(find.text('Clone failed'), findsNothing)` after the clone was listed: "Found 1 widget".
- "Retry clones again with the same URL, destination and group, waits, then closes the window": new assertion `expect(find.text('Clone failed'), findsNothing)`, red before the change: "Found 1 widget".
- "cloning again before the file is repaired fails on it again; saving it ends that message too": red on the first version, which dropped the repair, at the last `expect(notice, findsNothing)`: "Found 1 widget".
- "a clone keeps the message about a project; saving its file still opens that project": a guard, the old code passes it. With every note cleared at the start of a clone it failed at `expect(find.text('Could not open top'), findsOneWidget)`: "Found 0 widgets".

## Auto Run Result

Status: built

**Items**
1. Fixed (ad28387b). Starting a clone, also by the leave sheet's Retry, takes the note of an earlier failed clone away. It is then gone while the clone runs, after a cancel and after a clone that was only listed. Any other note stays.

**Files changed**
- `app/lib/src/features/projects/projects_window.dart` -- `_startClone` clears a "Clone failed" note; the class comment says so
- `app/test/features/projects/projects_window_test.dart` -- four new tests, one more assertion in the Retry test, one rig helper
- `_bmad-output/implementation-artifacts/design_system/components/window/Window.prompt.md` -- one sentence on when the note goes
- `_bmad-output/implementation-artifacts/design_system/readme.md` -- one log line; not published to claude.ai

**Review:** 21 findings from four lenses. Four entries patched (eight findings): one `medium`, the lost repair of the config file; three `low`, the guard test's checks, the class comment and the place of the design-system sentence. One entry deferred (three findings): a retried conversion or new repository keeps its old failure note. Ten findings rejected:
- The note's kind is read from its title (two findings): nothing goes wrong today, and a marker touches every place that makes a note.
- Only one kind of other note is tested: every other note takes the same path.
- "Only one clone runs at a time" is true per window only: the note is not affected.
- The state after Cancel is not shown red by itself: the same line clears the note for both checks.
- A clone listed while a folder is being checked is not tested with an earlier note: the note goes before that.
- The test of the note about a project passes without the change: it is a guard.
- Missing witnesses and results in the plan (three findings): recorded now.

**Follow-up review:** not recommended (patched: high 0, medium 1, low 3).

**Verification:** the targeted checks above, all passed.

**Residual risks:** the change was not looked at in the running app. The design system on claude.ai does not have the new sentence until Ralph publishes it.
