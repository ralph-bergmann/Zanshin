---
title: 'Add directory during a clone checks the folder before the open sheet asks'
type: bugfix
ticket: 81
created: '2026-12-12'
status: built
baseline_revision: '7fd5a02bfd78f53c1cf852ab3b02c99f8206c93a'
route: full
route_source: auto
risk: low
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - _bmad-output/project-context.md
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-add-directory-during-a-clone-checks-the-folder-before-the-op.md
  - _bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md
warnings: [oversized]
deferred:
  - summary: >-
      Check in the running app that adding a plain folder during a real slow clone shows the init offer first; only the catalogue was checked.
    evidence: |-
      The ticket's note asks for it. Add directory opens the native folder panel, which Marionette cannot drive, and the running app writes into the user's own settings. The catalogue use case "Adding during a clone" showed the offer first and the open sheet after Create; the conformance test shows that the real worker answers a detect while a clone runs.
    location: >-
      app/lib/src/features/projects/projects_window.dart
    severity: low
  - summary: >-
      The clone form stays open and filled, with Clone enabled, after its clone succeeded but was only listed.
    evidence: |-
      `_clone` closes the form only for `ProjectOpened`; a clone that ends behind an offer or the open sheet ends as `ProjectAdded`. When the user then cancels the offer, the form looks as if the clone had not run; pressing Clone again is refused because the folder is not empty. Read in the code, not tried; the open sheet's Cancel had the same result before this story.
    location: >-
      app/lib/src/features/projects/projects_window.dart, _clone
    severity: low
    resolved: >-
      2026-12-12 — fixed (plan-14-81-closing-run, commit cc90befd): the clone form closes after every clone that succeeded, also one that was only listed.
---

<intent-contract>

## Intent

**Traces:** R3

**Problem:** While a clone or a creation runs, adding one folder (Add directory or a drop from Finder) asks the open sheet before anyone has looked at the folder. For a folder that is no jj repository the user answers "Wait and Open" and only then learns that it has to be created or converted first.

**Approach:** While a clone or creation runs, the added folder is classified first. A jj workspace asks the open sheet as today; a plain folder, a Git repository or a folder inside a repository shows its offer at once, and confirming the offer asks the open sheet (as `_confirm` already does); a folder that is missing or cannot be read shows its note. A clone that succeeds behind the offer is only listed.

## Boundaries & Constraints

**Always:**

- R3: the ticket's criteria 1–7 hold.
- Adding a folder with no clone or creation running takes exactly today's path: one `detect`, inside the session's call order. Existing tests stay green unchanged, except where this plan names a change.
- Comments name no story, ticket or epic. Files are edited with Edit/Write, never through sed, perl, python or heredocs in Bash.
- Checks run in the foreground, in the same turn (raise the timeout). The implementer does not commit.
- Design-system changes go to the repo files under `_bmad-output/implementation-artifacts/design_system/` only.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**

- Any change to the open sheet's or the offers' wording, to opening a project from the list (`_openEntry`), or to adding several folders at once.
- Any change in `crates/` or `packages/zanshin_core`; a second place that classifies folders (only `ProjectSession._detect` does).
- Asking the open sheet inside the session's serial queue: the clone's own switch waits behind it (deadlock).
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R3 | jj repository | clone running; add `top` | open sheet "Open while the clone runs?"; nothing opens before its answer | – |
| R3 | plain folder | clone running; add a folder detected `neither` | init offer, no open sheet | – |
| R3 | Git repository | clone running; add a folder detected `git` | convert offer, no open sheet | – |
| R3 | inside a repository | clone running; add a folder whose `suggestedRoot` is a jj (or Git) root | enclosing (or convert) offer, no open sheet | – |
| R3 | confirm the offer | that offer, clone still running | open sheet; Wait and Open waits, then creates / converts / opens; Cancel keeps the offer | – |
| R3 | cancel the offer | that offer | no open sheet, nothing opens, the clone runs on; later it opens its own project as today | – |
| R3 | clone succeeds behind the offer | that offer on screen | the clone's project is in the list, not open; no `onOpened`; the offer stays, and can still be confirmed | a clone that fails shows its notice under the offer |
| R3 | missing / unreadable folder | clone running; detect answers `pathNotFound`, or throws | today's note; no open sheet; the clone runs on | – |
| R3 | clone succeeds while the folder is still being checked | detect has not answered | the clone is only listed; then the added folder opens, or its offer shows | – |
| R3 | creation running | a creation whose jj call has answered and whose project is still being read; add a plain folder / a jj repository | offer first / open sheet "Open while the project is created?" | – |
| R3 | nothing running | any single folder | exactly as today | – |

</intent-contract>

## Code Map

- `app/lib/src/features/projects/projects_window.dart`
  - `_addFolders` (:816): one folder asks `_work.askProjectsOpen()` before `_addEach` (:824) runs `_session.open`. The change goes here; Add directory, the window drop and the row drop all reach it.
  - `_handle` (:858) turns an outcome into the offer (`_ask`, :974, sets `_offer` synchronously), the note, or the open. Reuse it for the check's outcome.
  - `_confirm` (:988) already asks the open sheet before it runs an offer, and keeps the offer on Cancel. No change.
  - `_clone` (:1226) passes `opens: () => !_work.opening` to the session, which lists the clone when it answers false.
  - Class doc, "Closing / Opening" (:79-86) and "Adding" (:56).
- `app/lib/src/features/projects/project_session.dart` -- `open` (:196), `_open` (:338: the open project's own path answers without a detect), `_detect` (:377: the only classification; null for a jj workspace).
- `app/lib/src/features/projects/projects_work.dart` -- `ProjectsWork`; `LeaveSheetModel` (`app/lib/src/features/sync/leave_sheet_model.dart`, `askProjectsOpen` :126) is its only implementer.
- `app/test/helpers/fake_projects.dart` -- `FakeProjectRepos`: `detect` (:78) answers at once even while a creation runs. The real worker runs init and convert on its own isolate (`zanshin_worker.dart` `_initRepo`, `_convertRepo`), so a detect sent meanwhile answers after them; a clone runs on a helper isolate and holds no detect.
- `app/test/conformance/project_repo_conformance_test.dart` -- fake against real worker.
- `app/test/features/projects/projects_window_test.dart` -- `_Rig` (:3707), group "opening during a clone" (:3188); "Add directory asks too; Cancel opens nothing" (:3367) pins criterion 2; "a creation running after its offer asks without Stop" (:3452) shows how to reach a creation with no offer over the list.
- DS: `_bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md:46`, `readme.md:117` (dated lines).

## Tasks & Acceptance

**Execution:**

- [x] baseline -- `cargo make test-app test/features/projects test/features/sync test/conformance` before any change; note failing tests.
- [x] `app/test/conformance/project_repo_conformance_test.dart` + `app/test/helpers/fake_projects.dart` -- first a case run against both: a detect asked while an init runs answers after it (record the order in which both futures complete; a detect of another folder). See it red on the fake and green on the real worker, then make the fake's `detect` wait for a running creation. Add a `detectGate` (as the other gates) for the "still being checked" row.
- [x] `app/test/features/projects/projects_window_test.dart` -- in "opening during a clone", tests for every matrix row through the Add directory button (one of them through a Finder drop), red first. Record for criterion 1 which question came first for the plain folder, the Git repository and the folder inside a repository before the change. Move the steps that leave a creation running without its offer into a `_Rig` method and use it from the existing creation test too. For the creation rows hold `readGate` and complete `creationGate`.
- [x] `app/lib/src/features/projects/projects_work.dart`, `app/lib/src/features/sync/leave_sheet_model.dart` -- `bool get working`: whether a clone or creation of the Projects window runs; `askProjectsOpen` uses it. One model test line in `app/test/features/sync/leave_sheet_model_test.dart`.
- [x] `app/lib/src/features/projects/project_session.dart` -- `check(path)` (Design Notes), with a test in `app/test/features/projects/project_session_test.dart`.
- [x] `app/lib/src/features/projects/projects_window.dart` -- the check before the open sheet, the clone listed only while an offer shows or a check runs, class doc (Design Notes).
- [x] design system -- `ConfirmDialog.prompt.md`, the Opening bullet: one sentence that an added folder is checked first, so an offer or a note comes before this sheet, and a clone that ends behind the offer is only listed; one dated line in `readme.md` in the style of its neighbours.
- [x] checks -- the commands under Verification; record them and the witnesses there.

**Acceptance Criteria:**

- R3: The plan shall record which question came first for a plain folder, a Git repository and a folder inside a repository before the change.
- R3: WHILE a clone or creation runs, WHEN the user adds a jj repository, the system shall ask the open sheet before the project opens.
- R3: WHILE a clone or creation runs, WHEN the user adds a plain folder, a Git repository or a folder inside a repository, the system shall show the offer with no open sheet before it.
- R3: WHILE that clone or creation still runs, WHEN the user confirms the offer, the system shall ask the open sheet before anything is created, converted or opened.
- R3: WHEN the user cancels the offer, the system shall show no open sheet, open nothing and leave the clone or creation running.
- R3: WHILE the offer shows, WHEN the clone succeeds, the system shall list its project without opening it and keep the offer.
- R3: IF the added folder does not exist or cannot be read, THEN the system shall show today's note with no open sheet before it.

## Implementation Notes

- Implemented as the Design Notes say; no deviation.
- Added by the workflow after the review: the catalogue use case "Adding during a clone" (`app/widgetbook/folders/projects.dart`), so the order of the questions can be seen without the native folder panel.

## Plan Change Log

## Review Triage Log

### 2026-12-12 — Review pass

- verdicts: 32 findings — high 0, medium 3, low 28, false 1, maybe-false 0
- findings:
  - `[low]` `[patch]` Blind: during a creation the check cannot answer "at once", but the docs say so — true: the worker runs init and convert on its own isolate; the class doc, the `_mayOpenAdded` doc and the DS line now say that the offer or note comes before or instead of the sheet.
  - `[low]` `[reject]` Blind: a creation that ends during the check or behind the offer opens its project and closes Projects with the offer — real; criterion 6 names the clone only, and a creation runs with the list uncovered only after a Retry from a close or quit sheet and a Cancel; before the change the added plain folder was lost the same way; holding it needs an `opens` parameter on `convert` and `initRepo`. Named in the residual risks.
  - `[low]` `[reject]` Blind: no test for a creation that ends there — same root as the row above; there is no decided behaviour to pin.
  - `[low]` `[reject]` Blind: two overlapping adds overwrite `_offer` — needs a second add while the first detect is pending (milliseconds; the picker is modal); two queued adds with nothing running do the same today; the fix is a guard or a queue.
  - `[low]` `[reject]` Blind: no feedback while the folder is being checked — a detect answers in milliseconds during a clone; only a creation holds it; a busy state is new UI nobody asked for.
  - `[low]` `[reject]` Blind: `_checking` does not cover a drop of several folders — unchanged by this story (several folders are only listed, and must not change); the clone would have to end within the batch's milliseconds.
  - `[low]` `[reject]` Blind: a clone that ends in the exit animation of a cancelled offer is only listed — real for a fraction of a second; the project is in the list; the fix adds a condition on the offer's state.
  - `[low]` `[patch]` Blind: `check`'s doc leaves out its side effects — the doc now names the missing mark; `lastFailure` was set by the same failed detect before, and nothing in `lib` reads it.
  - `[medium]` `[patch]` Blind: nothing checks on the real worker that a detect answers while a clone runs — added the conformance case against the fake and the real worker.
  - `[low]` `[patch]` Blind: the fake's `_creation` comments claim more than the code does — corrected. `convert` takes the same path in both, so it gets no case of its own.
  - `[low]` `[reject]` Blind: opening a listed project still asks before it checks — the ticket names it as a non-goal.
  - `[low]` `[reject]` Edge: a second folder added while the first check is pending — same as the overlapping adds above.
  - `[low]` `[reject]` Edge: `opens` is read once, so a folder added while the clone's own switch asks or reads loses its offer — the switch sheet is app-modal, so the Projects window takes no clicks meanwhile; during the reading the folder was lost before the change too (the sheet settled, the window closed).
  - `[low]` `[reject]` Edge: a creation that succeeds while another folder's offer shows — same as the creation row above.
  - `[low]` `[reject]` Edge: the exit animation of a cancelled offer — same as above.
  - `[low]` `[reject]` Edge: the offer shows, the user closes or quits with Wait, the clone ends only listed — criterion 6 as written: a clone that succeeds with the offer on screen is listed; the user was leaving.
  - `[low]` `[reject]` Edge: a jj folder whose check answers while another leave sheet shows is refused without a word — the ask refused it the same way before the change and brings the shown sheet to the front.
  - `[low]` `[reject]` Edge: a Projects window closed and opened again during its clone reads the old window's offer state — the user cannot close it without ending the clone or waiting for it; keeping the state in `ProjectsWork` is new structure for it.
  - `[low]` `[patch]` Verification gap: no test reads the group of a folder offered during a clone — the dropped Git case asserts it.
  - `[low]` `[patch]` Verification gap: no test takes the window away while a folder is being checked — added, for a jj folder and a plain one.
  - `[medium]` `[patch]` Verification gap: that a detect answers during a clone is only true of the fake — same entry as Blind's conformance row.
  - `[low]` `[reject]` Verification other: a creation that ends closes the window under the offer — same as above.
  - `[low]` `[reject]` Verification other: an offer left up when the window goes keeps the clone from opening — same as the closed and reopened window above; the clone is listed.
  - `[low]` `[reject]` Verification other: two checks in flight — same as above.
  - `[low]` `[reject]` Verification other: a jj folder dropped silently when a listed project's sheet came up first — same as Edge's row on another leave sheet.
  - `[low]` `[patch]` Intent: during a creation the offer is not immediate, though the docs say "at once" — same entry as the first row.
  - `[low]` `[reject]` Intent: a creation can still open its project over the offer — same as above.
  - `[low]` `[reject]` Intent: criterion 6 is decided at one moment — same as Edge's row on `opens`.
  - `[false]` `[reject]` Intent: the rule covers any offer on screen, so an existing test's last wait changed — no bad outcome: criterion 6 speaks of the offer on screen, and an offer shown before the clone started loses its window the same way without the rule.
  - `[low]` `[reject]` Intent: an add while a leave sheet is up — the sheet is app-modal, so the button takes no click; a Finder drop there was not tried.
  - `[medium]` `[patch]` Intent: the tests do not check "a clone does not hold up a detect" on the real worker — same entry as Blind's conformance row.
  - `[low]` `[defer]` Intent: the check in the running app was not run — the folder panel is native and the app writes the user's own settings; a catalogue use case was added and checked instead, and the running app is deferred.

## Design Notes

**Where the check runs.** Outside the session's serial queue: a running creation, or a clone's own switch that waits for an answer, holds that queue. It only reads (and marks a missing entry, as today). The open after the sheet's answer detects again, so a folder that changed while the sheet waited still gets its offer or note.

```dart
// project_session.dart
/// How [open] would end for [path] without opening anything: null when it would open, else the outcome. It does not wait its turn: …
Future<ProjectOpenOutcome?> check(String path) async {
  final String target = projectKey(path);
  return target == _path && _repo != null ? null : await _detect(target);
}
```

```dart
// projects_window.dart
Future<void> _addFolders(List<String> paths, ProjectsPlacement placement) async {
  if (paths.length == 1 && _work.working && !await _mayOpenAdded(paths.single, placement)) return;
  await _addEach(paths, placement);
}
```

`_mayOpenAdded` counts itself in `_checking` while `_session.check` runs (try/finally), returns false when `_disposed`, hands a non-null outcome to `_handle` and returns false, else returns `await _work.askProjectsOpen() && !_disposed`.

**A clone that ends meanwhile.** `_clone` passes `opens: () => !_work.opening && _offer == null && _checking == 0`. Without the `_checking` part a clone that ends during the check opens its own project, which closes the Projects window and drops the folder the user just added; before this change the open sheet already showed at that moment.

**A creation.** The real worker answers no detect while init or convert runs, so during one the offer or the open sheet shows when that call is through. A creation runs with the list uncovered only after a Retry from a close or quit sheet and a Cancel.

## Verification

**Commands:**

- `cargo make test-app test/features/projects test/features/sync test/features/home test/app test/conformance test/widgetbook test/l10n test/architecture` -- expected: green, but for failures the baseline already had
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `dart format --set-exit-if-changed lib test widgetbook` (from `app/`) -- expected: unchanged

**Manual checks:**

- The ticket asks for a check in the running app: start a slow clone, add a plain folder, see the init offer first. The folder picker is a native panel Marionette cannot drive; best effort, by the workflow and not by the implementer.

### Verification notes (2026-12-12)

**Which question came first before the change** (criterion 1; a held clone, `projects_window_test.dart`): the open sheet for all of them — a plain folder, a Git repository (dropped from Finder), a folder inside a jj repository and a folder inside a Git repository. Each test failed with `Expected: ['projects-offer']  Actual: ['leave-sheet']`.

**Checks**

- Baseline, before any change: `cargo make test-app test/features/projects test/features/sync test/conformance` — 837 passed, none failed.
- `cargo make test-app test/features/projects test/features/sync test/features/home test/app test/conformance test/widgetbook test/l10n test/architecture` — 1781 passed. After it only `project_repo_conformance_test.dart` (one function moved below `main`) and the format of two test files changed; `cargo make test-app test/conformance test/features/projects test/features/sync` then passed again (851).
- `cargo make --allow-private test-dart-analyze` — 0 findings (the first run found the function order in the conformance test; fixed).
- `dart format --set-exit-if-changed lib test widgetbook` — 0 changed (the first run formatted two test files).
- Not run: the full gate (gate rule), the check in the running app.

**Witnesses** (each seen failing)

- `project_repo_conformance_test.dart`, "a detect of another folder asked while an init runs answers after it": on the old fake `Expected: ['init', 'detect']  Actual: ['detect', 'init']`; green on the real worker.
- `projects_window_test.dart`, group "opening during a clone", without the change:
  - "… shows its offer first; confirming it asks, Cancel keeps the offer, Wait and Open waits" (four folders), "cancelling the offer asks nothing …", "a clone that fails behind the offer …", "while a creation runs a plain folder shows its offer first, and a jj repository asks": `Expected: ['projects-offer']  Actual: ['leave-sheet']`.
  - "a folder that is missing or cannot be read …": `Expected: empty  Actual: ['leave-sheet']`.
- The same group with the check in place but the clone's `opens` rule still the old one: "a clone that succeeds behind the offer is only listed …" and "a clone that succeeds while the folder is being checked is only listed; then the folder opens" / "… then the folder's offer shows": `Expected: null  Actual: ProjectEntry` (the clone had opened its project).
- `project_session_test.dart`, "a check answers how an open would end, opens nothing and does not wait its turn": with the check put into the serial queue, `TimeoutException after 0:00:05`.
- `leave_sheet_model_test.dart`, "opening from the Projects window with no clone or creation running goes at once …" (`working`): with the getter answering false, `Expected: true  Actual: <false>`.
- Not a witness: "Add directory asks too; Cancel opens nothing" and the jj repository in the creation test pin criterion 2, which held before.

**After the review**

- Witnesses, `projects_window_test.dart`, group "opening during a clone":
  - "a Git repository dropped from Finder shows its offer first …" now also reads the group the project lands in: with a null placement passed to `_handle`, `Expected: 'g2'  Actual: <null>`.
  - "the Projects window going while a jj repository is being checked asks and opens nothing": without the `_disposed` guard after the check, `Expected: false  Actual: <true>` (`rig.leave.shown`).
  - "the Projects window going while a plain folder is being checked asks and opens nothing": without that guard, `A ProjectsWindowController was used after being disposed.`
- Not a witness: `project_repo_conformance_test.dart`, "a detect asked while a clone runs answers before it", passed from the start on the fake and on the real worker. It pins the rule the window tests lean on. To show that it can fail, the fake's clone held a detect back for one run: `TimeoutException after 0:00:20`.
- Checks: `cargo make test-app test/features/projects/projects_window_test.dart test/features/projects/project_session_test.dart test/conformance/project_repo_conformance_test.dart` — 250 passed; the conformance file three more times — 13 passed each time. `cargo make --allow-private test-dart-analyze` — 0 findings. `dart format --set-exit-if-changed lib test widgetbook` — 0 changed.

**Changed existing test:** "an offer's Create asks when a clone started while the offer showed; Cancel keeps the offer" ended by waiting for the clone to open its project behind the offer. The clone is only listed there now, so it waits for the list entry.

**Workflow verification on the final tree (2026-12-12)**

- `cargo make test-app test/features/projects test/features/sync test/features/home test/app test/conformance` — 1125 passed; `cargo make test-app test/widgetbook test/l10n test/architecture` — 663 passed (with the new use case in the smoke test).
- `cargo make --allow-private test-dart-analyze` — 0 findings. `dart format --set-exit-if-changed lib test widgetbook` — 434 files, 0 changed.
- Matrix audit: every row has a test that ran and passed: the group "opening during a clone", and for "nothing running" the group "Add directory", unchanged, with its single `detect`.
- Catalogue (Marionette), `projects/projects-window/adding-during-a-clone`, night: "Create a jj repository in plain?" shows first while the clone's progress runs behind it; Create brings "Open while the clone runs?" with Cancel · Stop and Open · Wait and Open over the offer. The catalogue was stopped.
- Not run: the full gate (gate rule); the running app (deferred).

## Auto Run Result

Status: built

**Summary.** While a clone or creation runs, one folder added in the Projects window (Add directory or a Finder drop) is checked before the open sheet asks. A plain folder, a Git repository or a folder inside a repository shows its offer first, and confirming the offer asks the open sheet. A missing or unreadable folder shows its note and asks nothing. A jj repository asks as before. A clone that succeeds during the check or behind the offer is only listed, and the offer stays. With nothing running, adding a folder takes the same path as before.

**Reproduced first (criterion 1).** Before the change the open sheet came first for a plain folder, a Git repository and a folder inside a jj or Git repository.

**Files changed**

- `app/lib/src/features/projects/project_session.dart`: `check(path)`, how an open would end, outside the call order.
- `app/lib/src/features/projects/projects_window.dart`: `_mayOpenAdded` before a single folder opens; the clone's `opens` rule; docs.
- `app/lib/src/features/projects/projects_work.dart`, `app/lib/src/features/sync/leave_sheet_model.dart`: `working`.
- `app/widgetbook/folders/projects.dart`: use case "Adding during a clone".
- `app/test/helpers/fake_projects.dart`: a detect waits for a running creation, as on the real worker; `detectGate`.
- Tests: `project_repo_conformance_test.dart`, `project_session_test.dart`, `projects_window_test.dart`, `leave_sheet_model_test.dart`.
- Design system: `ConfirmDialog.prompt.md`, `readme.md` (dated line); not published.

**Review findings.** 32 findings: high 0, medium 3, low 28, false 1.

- Patched: one medium entry (no check on the real worker that a detect answers while a clone runs; three findings) and five low entries (the words "at once" for a creation, two findings; `check`'s doc; the fake's comments; the group of an offered folder; the window going during the check).
- Deferred: the check in the running app. The run itself found one more item for later, the clone form that stays open after a listed clone.
- Rejected, with the reasons in the triage log: a creation that ends under the offer (five findings); overlapping adds (three); the exit animation of a cancelled offer (two); `opens` read only once (two); another leave sheet already showing (three); a Projects window that goes or is opened again with the offer up (two); no busy state; a drop of several folders; closing with Wait behind an offer; opening from the list (non-goal); and the false one, the rule covering any offer on screen.

**Follow-up review recommended: false.** Patched entries: high 0, medium 1, low 5.

**Verification.** See Verification: 1788 app tests passed, analyze 0 findings, format 0 changed, the catalogue checked. The full gate is left to the story loop.

**Residual risks**

- The running app was not checked with a real clone (deferred).
- The real worker answers the check only after a running init or convert. A creation that then ends opens its own project and closes the Projects window, and with it an offer. A creation runs with the list uncovered only after a Retry from a close or quit sheet and a Cancel.
