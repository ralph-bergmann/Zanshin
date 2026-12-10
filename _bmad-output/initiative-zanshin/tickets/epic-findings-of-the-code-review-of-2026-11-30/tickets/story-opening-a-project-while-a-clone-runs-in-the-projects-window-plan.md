---
title: 'Opening a project while a clone runs in the Projects window asks first'
type: bugfix
ticket: 74
created: '2026-12-10'
status: done
baseline_revision: '4e7ae48b6ddfa7a3fda60658717fa7df89a95432'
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
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-opening-a-project-while-a-clone-runs-in-the-projects-window.md
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-quitting-during-a-clone-asks-and-the-clone-s-close-sheet-spe-plan.md
  - _bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md
warnings: [oversized]
deferred:
  - summary: >-
      Check in the running app (Marionette) that opening another project from the Projects window during a clone shows the sheet; only the catalogue was checked.
    evidence: |-
      The ticket's note asks for this check. The run checked the catalogue use cases "Opening during a clone" and "Opening during a clone and a push" with Marionette; the widget tests open a row by double-click with a held clone. A real slow clone in the running app was not tried.
    location: >-
      app/lib/src/features/projects/projects_window.dart, app/lib/src/features/sync/leave_sheet_model.dart
    severity: low
    resolved: >-
      2026-12-10 — checked (Claude, Marionette, debug app): a clone over HTTP whose object requests the server held
      20 s each, then a double-click on another project row in the Projects window. The Projects window showed "Open
      while the clone runs?" with the clone's URL and folder and Cancel, Stop and Open, Wait and Open. Cancel kept the
      clone running and opened nothing. Wait and Open showed "Waiting for the clone into …" with a progress bar, then
      opened the chosen project; the clone was only listed, not opened. Stop and Open waited for the stop, opened the
      chosen project and left no clone folder. The failure path and the merged sheet with a push or fetch were not
      tried.
---

<intent-contract>

## Intent

**Traces:** R3

**Problem:** Opening a project in the Projects window while a clone or creation runs there opens it at once and the window coordinator closes the Projects window (`_afterOpenInProjects`), so the clone runs on without its window: ⌘Q's sheet has no Projects window to show on and a failed clone's Retry does nothing.

**Approach:** Before the Projects window opens a project it asks the app's leave sheet (`askProjectsOpen`), which, while a clone or creation runs there, asks on the Projects window with Open verbs about it and about the open project's push or fetch in one sheet; the open runs only when the sheet lets it go. While that sheet shows, a clone that ends is only listed, not opened.

## Boundaries & Constraints

**Always:**

- R3: the ticket's criteria 1–10 hold with their texts verbatim; the words they leave open are in Design Notes.
- Opening a project with no clone or creation running in the Projects window acts as today (no sheet from the Projects window; a running push or fetch still gets 14.71's switch sheet on the project window). The close sheet and the quit sheet of 14.26 act as today; their tests stay green unchanged. What a clone or creation sends to jj does not change.
- Return and Space follow 14.27's rule, as the leave sheet already does (ZsConfirmDialog).
- All user-facing text goes through `app/lib/l10n/app_en.arb` (then `flutter gen-l10n` in `app/`). Comments name no story, ticket or epic.
- Design-system changes go to the repo files under `_bmad-output/implementation-artifacts/design_system/` only.
- Files are edited with Edit/Write, never through sed, perl, python or heredocs in Bash.
- Checks and subagents run in the foreground, in the same turn (raise the timeout); only the catalogue or the app runs in the background, and it is stopped at the end. The implementer does not commit: the workflow commits at its end, on `main`.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**

- Any change in `crates/` or `packages/zanshin_core`; stopping a creation; changing the sheet's wording beyond the verb; turning the sheet into a dialog window (Story 14.77); publishing to claude.ai.
- A quit taking over an open sheet (only the Projects close sheet is taken over, as 14.26 built it).
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R3 | Open during a clone | clone of `https://example.com/repo.git` into `~/repo` runs; the user opens `top` (double-click, ••• › Open, Add directory, a confirmed offer) | sheet on the Projects window: "Open while the clone runs?", body "https://example.com/repo.git into ~/repo" (mono parts); Cancel · Stop and Open · Wait and Open (default, focused) | nothing opens; no `onOpened`; Projects stays |
| R3 | Open during a creation | a creation of `~/plain` runs (its offer sheet gone, e.g. after a Retry) | "Open while the project is created?", body `~/plain`; Cancel · Wait and Open | – |
| R3 | Cancel / Esc | asking or waiting | sheet goes; nothing opens; the clone runs on; once through it opens its own project as today | – |
| R3 | Wait and Open | clone only | "Waiting for the clone into ~/repo…"; when the clone ends without failure the cloned project is listed, not opened, and then `top` opens and `onOpened` hears it | – |
| R3 | Stop and Open | clone | the clone stops as the form's Cancel stops it (`CloneTicket.cancel`), then `top` opens | – |
| R3 | Failure while waiting | the clone fails (jj error, or destination not empty) | "The clone failed. Open anyway?", the reason in mono; Keep Open (default, ↩, Esc) · Retry · Open Anyway; nothing opens | Keep Open: Projects stays; Retry: same URL, destination and group, back to waiting, its clone also listed only; Open Anyway: `top` opens |
| R3 | Clone plus a push of the open project | open project `api-server` with a held push; clone runs; open `top` | one sheet on the Projects window: "Open while 2 operations run?", the push line and the clone line; Cancel · Stop and Open · Wait and Open; its answer applies to both | a creation among them: no Stop |
| R3 | Clone ends first while the 2-operation sheet waits | as above, Wait and Open, the clone ends | the cloned project is listed, not opened; once the push ends, `top` opens | – |
| R3 | Clone ends during a push, no open sheet | open project with a held push; clone ends | 14.71's switch sheet asks on the project window ("Switch while the push runs?"); Cancel keeps the open project and lists the clone | must stay as today |
| R3 | Nothing in Projects runs | open `top`, with or without a push of the open project | no sheet from the Projects window; the open goes as today (a push: 14.71's switch sheet) | – |

</intent-contract>

## Code Map

- `app/lib/src/features/projects/projects_work.dart` -- `ProjectsWork` (the interface the Projects window talks to; `LeaveSheetModel` is its only implementer): add `askProjectsOpen()` and `opening`.
- `app/lib/src/features/sync/leave_sheet_model.dart` -- `ask` (:110), `askProjectsClose` (:113), `_ask` (:211: the second-ask rules and the quit takeover, keep them), `_windowFor` (:256), `_running` (:250), `_settle`. The open ask covers sync and work and always shows on `projectsWindowKey`.
- `app/lib/src/features/window/app_windows.dart:666` -- `LeaveKind` (close, switchProject, quit): add `open`. `mayClose` never receives it; only the sheet's verb uses it.
- `app/lib/src/features/sync/leave_sheet.dart` -- verbs come from `kind.name` through the ICU selects; no code change expected beyond what the new enum value needs.
- `app/lib/l10n/app_en.arb:2910-2965` -- `leaveTitle`, `leaveFailedTitle`, `leaveStop`, `leaveWait`, `leaveAnyway`: each `{kind, select, close{Close} switchProject{Switch} other{Quit}}` gets `open{Open}`; update the descriptions (kind is close, switchProject, open or quit). Regenerate with `flutter gen-l10n`.
- `app/lib/src/features/projects/projects_window.dart` -- the user's opens: `_openEntry` (:1057, tree double-click, ••• › Open, Enter), `_addFolders` (:814, the single-folder `_session.open`), `_confirm` (:978, an offer's open or creation; ask before `startWork` and before `busy`). Clone: `_startClone` (:1191), `_clone` (:1210, calls `_session.clone`). Class doc **Closing** (:79-84) gets one sentence about opening.
- `app/lib/src/features/projects/project_session.dart:228-234, 431-478` -- `clone(...)` and `_clone`: after the clone, inside `_serial`, a refused `_mayLeaveFor(null)` lists the clone (`ProjectAdded`). `_mayLeaveFor` asks nothing when no project is open (:331), so the open sheet cannot refuse through the guard there.
- `app/lib/src/app/app_window_coordinator.dart:274-288` -- `_afterOpenInProjects` closes Projects after every open the Projects window reports; unchanged.
- Tests: `app/test/features/projects/projects_window_test.dart` -- `_Rig` (:3330: `startClone`, `startCreation`, `holdPush`, `choose`, `leaveButtons`, `sheetIn/Out`, `settle`, `opened`, `whenOpened`, `mayLeave`, `pump(openUnderHome:, mainHost:)`), groups "closing the window" (:2551) and "quitting" (:2907) as patterns; the double-click helper at :851. `app/test/features/sync/leave_sheet_model_test.dart` for model rules.
- Catalogue: `app/widgetbook/folders/sync.dart:87-160` (`_Leave` use cases over hand-made operations).
- DS: `components/controls/ConfirmDialog.prompt.md:36-45` (the clone and creation variants), `readme.md` (dated lines near :116).

## Tasks & Acceptance

**Execution:**

- [x] baseline -- run `cargo make test-app test/features/projects test/features/sync test/app` before any change; note failing tests by name; no further test there may fail at the end.
- [x] `app/test/features/projects/projects_window_test.dart` -- new group "opening during a clone" (witnesses first, seen red): with a held clone, opening `top` by double-click shows "Open while the clone runs?" with Cancel · Stop and Open · Wait and Open (Wait focused), `rig.opened` stays empty and `session.current` unchanged; Esc/Cancel keeps all and the clone runs on; Wait and Open opens `top` once the clone ends and the cloned project is in the registry but not current; Stop and Open logs `cancel clone` and opens `top`; a clone failing while it waits shows "The clone failed. Open anyway?" with Keep Open · Retry · Open Anyway, Retry clones again with the same input and waits, Open Anyway opens `top`; with `openUnderHome` + `holdPush` + `mainHost` + `rig.mayLeave` wired to `windows.mayClose(kind: switchProject)`: one sheet on the Projects window "Open while 2 operations run?" naming both, the clone ending first only lists it, the push ending opens `top`; a creation running uncovered asks "Open while the project is created?" with Cancel · Wait and Open only (reach it as the "a failed init shows its reason; Retry …" close test does: `startCreation` with a failure, red button, Wait and Close, Retry with a new held `creationGate`, then Cancel the close sheet; the creation runs on with no sheet over the list); nothing running opens at once with no sheet; criterion 9: clone ends during a held push without an open sheet → "Switch while the push runs?" on the project window, Cancel keeps the open project and lists the clone (passes today; no failure needed).
- [x] `app/lib/src/features/window/app_windows.dart` -- `LeaveKind.open` with a doc line ("A project opens from the Projects window while its clone or creation runs").
- [x] `app/lib/src/features/projects/projects_work.dart` -- `askProjectsOpen()` and `bool get opening` with docs (Design Notes).
- [x] `app/lib/src/features/sync/leave_sheet_model.dart` + `app/test/features/sync/leave_sheet_model_test.dart` -- implement both (Design Notes); class doc names the open; model tests for: no work running → true at once even with a push running; work running → asks on `projectsWindowKey` with kind open covering push and clone; `opening` true while that sheet asks, waits or shows a failure, false after Cancel and after it settles.
- [x] `app/lib/src/features/projects/project_session.dart` -- `clone(..., ValueGetter<bool>? opens)`: inside the post-clone `_serial`, when `opens` answers false the clone is listed (`_registry.add`, close its repo, `ProjectAdded`) without asking `_mayLeaveFor`; doc it.
- [x] `app/lib/src/features/projects/projects_window.dart` -- ask `_work.askProjectsOpen()` before the session open in `_openEntry`, the single-folder branch of `_addFolders`, and `_confirm` (before `busy`/`startWork`; on false the offer stays as it was); return without opening on false. Pass `opens: () => !_work.opening` to `_session.clone` (covers Retry's clones too). Class doc: one sentence on opening.
- [x] `app/lib/l10n/app_en.arb` -- `open{Open}` in the five selects and their descriptions; `flutter gen-l10n` in `app/`.
- [x] `app/widgetbook/folders/sync.dart` -- use case "Opening during a clone" (`kind: LeaveKind.open`, the clone) and "Opening during a clone and a push" (push + clone).
- [x] design system -- `ConfirmDialog.prompt.md`: after the clone/creation paragraph, the open variant (title "Open while the clone runs?" / "Open while the project is created?", Cancel · Stop and Open · Wait and Open, failed: Keep Open · Retry · Open Anyway; with a push too, one sheet on the Projects window) and a jsx example; one dated line in `readme.md`.
- [ ] manual check -- the catalogue (Marionette, `zanshinCatalogue.open` `sync/leave-sheet/opening-during-a-clone`) against the DS ConfirmDialog card; best effort: the running app, a clone, then open another project from the list, see the sheet. (Done in the catalogue, not in the running app: see Verification.)

**Acceptance Criteria:**

- R3: WHILE a clone or creation runs in the Projects window, WHEN the user opens a project from the Projects window, the system shall show the leave sheet on the Projects window and shall open no project and keep the Projects window open until it is answered.
- R3: WHILE the open sheet asks or waits, WHEN the user picks Cancel or presses Esc, the sheet shall go, no project shall open, and the clone or creation shall run on.
- R3: WHEN the user picks Wait and Open, the system shall wait and, once every operation ended without failure, open the chosen project.
- R3: WHEN the user picks Stop and Open during a clone, the system shall cancel the clone through its `CloneTicket` and then open the chosen project.
- R3: IF a watched clone or creation fails, THEN the sheet shall show Keep Open, Retry and Open Anyway and no project shall open until Open Anyway.
- R3: WHILE the open sheet shows, WHEN a clone ends without failure, the system shall list its project without opening it.
- R3: WHEN a push or fetch of the open project and a clone or creation run and the user opens a project from the Projects window, the system shall ask once in one sheet on the Projects window and offer Stop and Open only when every operation can stop.
- R3: The DS `ConfirmDialog.prompt.md` shall name the open variant's title and buttons.

## Implementation Notes

- `LeaveSheetModel.askProjectsOpen()` clears `_projectsGone`, returns true when no clone or creation runs, else calls `_ask(LeaveKind.open, sync: true, work: true, window: projectsWindowKey)`. `_ask` takes an optional `window`; without it, `_windowFor` picks the window as before. `opening` is `_answer != null && _kind == LeaveKind.open`.
- The Projects window asks in `_openEntry`, in `_confirm` (before `busy` and `startWork`; on false the offer stays as it was) and in `_addFolders` for one folder. To keep `_addFolders` under the cognitive-complexity limit, its old body moved unchanged to `_addEach`; `_addFolders` now asks and then calls it. `_clone` hands `opens: () => !_work.opening` to `ProjectSession.clone`, which also covers the clones Retry starts.
- `ProjectSession.clone(..., opens:)`: inside the post-clone serial task, `opens` answering false lists the clone (`ProjectAdded`) without asking `_mayLeaveFor`.
- New `_Rig.doubleClick(name)` in `projects_window_test.dart` (the same steps as the local helper of the "a broken config file" group).
- Catalogue: `_Leave.openClone` ("Opening during a clone") and `_Leave.openBoth` ("Opening during a clone and a push").

## Plan Change Log

## Review Triage Log

### 2026-12-10 — Review pass

- verdicts: 24 findings — high 0, medium 0, low 19, false 5, maybe-false 0
- findings:
  - `[low]` `[patch]` Blind: the DS says "Nothing opens until it is answered", but when every operation ends while the sheet asks, the sheet settles and the chosen project opens — grouped with Edge #4; this is the close and quit sheets' "ends while asking" rule, kept on purpose; the DS sentence and readme line were reworded.
  - `[low]` `[reject]` Blind: with a push and a clone, the clone ends while the sheet asks (listed), then Cancel: neither project opens — the clone's own switch would have met 14.71's switch sheet over the same push; it is in the list one double-click away; opening it on Cancel adds state and a branch for a rare order.
  - `[false]` `[reject]` Blind: `_openEntry` does not check `_disposed` after the ask — deliberate: when a creation's own open closed the Projects window while the sheet waited, the chosen project must still open (criterion 4); `_handle` after the open is still guarded by `_disposed`.
  - `[low]` `[reject]` Blind: a creation that ends while Wait and Open waits opens its own project first; not pinned or documented — grouped with Edge #5 and Verification "other"; a creation runs uncovered by its offer sheet only after a Retry from a close or quit sheet and a Cancel; the end state holds (the chosen project opens); holding it needs an `opens` parameter on `convert`/`initRepo`. Named in the residual risks.
  - `[false]` `[reject]` Blind: asking when the open project's row is opened again is a no-op ask — not a no-op: that open reaches `onOpened`, and the window coordinator closes the Projects window, which is what orphans the clone.
  - `[low]` `[reject]` Blind: Add directory asks before it knows the folder opens; on a non-repository Wait and Open lists the clone and then only an offer shows — grouped with Edge #2 and Intent's scope note; asking after detection would need the ask inside the session queue, where the clone's own switch waits behind it (deadlock); a rare order (Add directory of a plain folder during a clone).
  - `[low]` `[patch]` Blind: no test that a quit does not take over the open sheet — added a test: ⌘Q while the open sheet shows is refused and the sheet stays.
  - `[low]` `[patch]` Blind: Cancel while the sheet waits is untested (criterion 3) — grouped with Intent's R3 note; added a test: Wait and Open, Cancel, the clone ends and opens its own project.
  - `[low]` `[reject]` Blind: the catalogue has no creation and no failed open variant — the words differ only by the verb, which the widget tests read in every phase; the DS card shows the asking state.
  - `[low]` `[patch]` Blind: the `LeaveSheetModel` lead paragraph, the `ProjectsWork` interface doc and the ARB descriptions of `leaveCancel` and `leaveKeepOpen` do not mention opening — updated; `flutter gen-l10n` re-run.
  - `[low]` `[patch]` Blind: the model test "… a fetch running or not" only runs with a fetch — fixed (see Verification).
  - `[low]` `[reject]` Blind: `_Rig.doubleClick` repeats the local helper of the "a broken config file" group — replacing the local one touches unrelated tests; mentioned only.
  - `[false]` `[reject]` Edge: `_openEntry` opens after the window went — same as Blind #3; deliberate.
  - `[low]` `[reject]` Edge: a single added folder that is missing or no repository is asked about; Stop and Open cancels the clone for nothing — same root as Blind #6; rejected for the same reason.
  - `[low]` `[reject]` Edge: push plus clone, the clone ends while the sheet shows, then Cancel or Keep Open: neither opens — same as Blind #2.
  - `[low]` `[patch]` Edge: a clone ending while the sheet asks opens the chosen project without an answer — grouped with Blind #1: intended (14.26's "ends while asking"); the DS text was the defect and was reworded.
  - `[low]` `[reject]` Edge: a creation ending under the open sheet opens its project and closes Projects, then the chosen one opens — same as Blind #4.
  - `[low]` `[patch]` Verification gap: several folders dropped during a clone ask nothing, but no test pins it — added a test: a two-folder drop during a clone shows no sheet, lists the jj folder, opens nothing, and the clone runs on.
  - `[low]` `[reject]` Verification other: should a creation also be only listed (decision) — same as Blind #4; criterion 8 names the clone only; residual risk.
  - `[low]` `[reject]` Intent: no test reads whether the Projects window is open or closed; the coordinator is outside the rig — `onOpened` is exactly what closes the window (`_openedInProjects` → `_afterOpenInProjects`, unchanged); the tests assert `rig.opened`.
  - `[false]` `[reject]` Intent: the creation variant is reached only through a Retry path — that is the only way a creation runs with the list uncovered: the offer sheet covers it otherwise.
  - `[low]` `[reject]` Intent: Retry of a creation inside the open sheet is untested — the same `_createAgain` the close sheet's creation Retry tests run; the open sheet only changes the verb.
  - `[low]` `[reject]` Intent: Stop and Open and Cancel with a push and a clone, and a creation plus a push, are untested for the open sheet — `stop()` and the Stop rule are the quit sheet's, tested with a clone and a push and a creation and a push in 14.26.
  - `[false]` `[reject]` Intent: the scope goes past "opens a project" (Add directory, offers) — each of those ends in `onOpened`, which closes the Projects window; the ticket's goal is that no open closes it during a clone.

## Design Notes

**The open ask.** `askProjectsOpen()`: with no clone or creation of the Projects window running, true at once (the session's own switch ask then runs 14.71's sheet as today). Else `_ask(LeaveKind.open, sync: true, work: true)` with the window fixed to `projectsWindowKey` (an optional parameter of `_ask`, or a branch in `_windowFor` for `kind == open`); clear `_projectsGone` as `askProjectsClose` does. The existing second-ask rules stay: a second ask while a sheet shows is refused and raises the shown window, unless nothing it covers runs or failed.

**A clone that ends while the open sheet shows.** `opening` is `_answer != null && _kind == LeaveKind.open`. The Projects window hands `opens: () => !_work.opening` to `ProjectSession.clone`; the session reads it when the clone is through, before its switch ask. Why not the leave guard: `_mayLeaveFor` asks nothing with no project open, and with one open and no push the guard would let the clone's switch go. The clone's operation then ends with `ProjectAdded` (no failure), so the sheet settles and the chosen open goes on.

```dart
// project_session.dart, _clone's serial task
if (!(opens?.call() ?? true) || !await _mayLeaveFor(null)) {
  await _registry.add(target, group: group, index: index);
  unawaited(_closeRepo(creation.repo));
  return ProjectAdded(target);
}
```

**Projects window.** One private helper keeps the three call sites short:

```dart
Future<void> _openEntry(ProjectEntry entry) async {
  if (!await _work.askProjectsOpen()) return;
  final ProjectOpenOutcome outcome = await _session.open(entry.path);
  ...
```

Asking before `_session.open` means a folder that turns out to be no repository was asked about too; the offer then follows, and its confirm asks again only if a clone runs again. A creation's own switch is not held (session `_create` switches at once); a creation runs uncovered by its offer sheet only after a Retry from a quit sheet, so it may open its project before the chosen one. Accepted, noted in the result.

**Words.** Verb `open` → "Open": "Open while the clone runs?", "Open while the project is created?", "Open while 2 operations run?", "Stop and Open", "Wait and Open", "The clone failed. Open anyway?", "Open Anyway". Bodies, waiting lines and failures are 14.26's.

## Verification

**Commands:**

- `cargo make test-app test/features/projects test/features/sync test/features/home test/features/window test/app test/widgetbook test/l10n test/architecture` -- expected: green, but for failures the baseline already had
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `dart format --set-exit-if-changed lib test widgetbook` (from `app/`) -- expected: unchanged

**Manual checks:**

- The catalogue (`flutter run -d macos -t widgetbook/main.dart` from `app/`, Marionette `zanshinCatalogue.open`): the open use cases against the DS ConfirmDialog card. Best effort: the running app with a slow clone, open another project from the list, see the sheet.

**Run notes (2026-12-10):**

- Baseline before the change: `cargo make test-app test/features/projects test/features/sync test/app` — +928, all passed.
- After the change: `cargo make test-app test/features/projects test/features/sync test/features/home test/features/window test/app test/widgetbook test/l10n test/architecture` — +1766, all passed.
- `cargo make --allow-private test-dart-analyze` — first run 3 findings (`_addFolders` cognitive complexity 18 > 15; `opening` placed after methods in `projects_work.dart` and `leave_sheet_model.dart`), fixed; second run 0 findings.
- `dart format --set-exit-if-changed lib test widgetbook` — 431 files, 0 changed.
- After the analyzer fixes: `cargo make test-app test/features/projects test/features/sync test/widgetbook` — +1400, all passed.
- `flutter gen-l10n` in `app/` regenerated `app_localizations.dart` and `app_localizations_en.dart`.
- Review fixes: the DS wording (nothing opens while the sheet asks about a running operation; when every operation ends first, the open goes on); the lead docs of `LeaveSheetModel` and `ProjectsWork`; the `@leaveCancel` and `@leaveKeepOpen` descriptions, with `flutter gen-l10n` re-run; three new widget tests; and the no-fetch case in the model test. Checks: `cargo make test-app test/features/projects/projects_window_test.dart test/features/sync/leave_sheet_model_test.dart`, +195, all passed; `cargo make test-app test/l10n`, +7, all passed; `cargo make --allow-private test-dart-analyze`, 0 findings; `dart format --set-exit-if-changed` on the touched paths, 0 changed.
- Catalogue (Marionette): `sync/leave-sheet/opening-during-a-clone` (night) shows "Open while the clone runs?", the URL and `~/code/jj` in mono, Cancel · Stop and Open · Wait and Open (focused). `sync/leave-sheet/opening-during-a-clone-and-a-push` (paper) shows "Open while 2 operations run?" with the push line and the clone line. Both match the ConfirmDialog prompt. The running app with a real clone was not tried. The catalogue was stopped.

**Witnesses** (the widget and model tests were written first and seen red on the baseline code; the stub `askProjectsOpen() => true` / `opening => false` stood in for the model at first):

- "opening during a clone opening a project asks on the Projects window and opens nothing; …": `Expected: 'projects'  Actual: 'main'` (`rig.leave.window`).
- "… Wait and Open waits; the clone ends only listed, then the chosen project opens", "… Stop and Open stops the clone …", "… a clone that fails while it waits …", "… after a failed clone Keep Open opens nothing, and Open Anyway opens the project": no sheet, so `choose` found no "Wait and Open" / "Stop and Open" button.
- "… Add directory asks too; Cancel opens nothing" (`_addFolders`) and "… an offer's Create asks when a clone started while the offer showed; Cancel keeps the offer" (`_confirm`): `Found 0 widgets with text "Open while the clone runs?"`.
- "… with a push of the open project one sheet on the Projects window names both; the clone is listed": `Expected: 'projects'  Actual: 'main'` (14.71's switch sheet asked instead).
- "… a creation running after its offer asks without Stop": `Found 0 widgets with text "Open while the project is created?"`.
- `leave_sheet_model_test.dart` "opening during a clone asks on the Projects window about the clone and the fetch; opening while it shows": `Expected: (LeaveKind.open, projects, true)  Actual: (LeaveKind.close, main, false)`.
- `leave_sheet_model_test.dart` "opening from a Projects window that came back shows its later quit sheet there again": `Expected: 'projects'  Actual: 'main'`.
- Take-backs after the change, one run each:
  - Without `opens: () => !_work.opening` in `_clone`, "Wait and Open waits; the clone ends only listed …" and "a clone that fails while it waits …; Retry …" failed: `session.current` was `…/repo`, not `top`.
  - Without `window: projectsWindowKey`, the model test "opening during a clone asks on the Projects window …" failed (`Actual: (LeaveKind.open, main, true)`), and so did the widget test "with a push of the open project one sheet on the Projects window …" (`Actual: 'main'`).
  - Without the `_projectsGone` reset in `askProjectsOpen`, "opening from a Projects window that came back …" failed: `Actual: 'main'`.
  - Without the shortcut for "no clone or creation running", the widget test "with nothing running opening goes at once; a push of the open project asks to switch as before" failed: the settle for "Switch while the push runs?" timed out. The model test "opening from the Projects window with no clone or creation running goes at once …" hung on its unanswered ask; that run was stopped after 10 minutes.
- Pinned without a failure, because they hold today: "with nothing running opening goes at once; …" (matrix row "Nothing in Projects runs"), "a clone that ends during a push with no open sheet asks to switch; Cancel lists the clone" (criterion 9), and the model test "opening from the Projects window with no clone or creation running goes at once, a fetch running or not".
- Review fixes (2026-12-10), new tests, each seen red with one take-back:
  - "opening during a clone Cancel while it waits opens nothing; the clone then opens its own project": with `opening` as `_kind == LeaveKind.open` (ignoring whether the sheet shows), the settle for `rig.opened.isNotEmpty` timed out (`Expected: true  Actual: <false>`). The clone was only listed after the Cancel.
  - "opening during a clone a quit while the open sheet shows is refused; the open sheet stays": with the takeover condition missing `!_coversSync`, `Expected: AppExitResponse.cancel  Actual: <null>`, because the quit took the sheet over.
  - "opening during a clone several folders dropped during a clone are listed without asking": without the `paths.length == 1 &&` guard in `_addFolders`, the settle for the second folder's registry entry timed out (`Expected: true  Actual: <false>`), because the sheet asked.
  - The model test "opening from the Projects window with no clone or creation running goes at once, a fetch running or not" now also asks before the fetch starts. Both cases hold today; no failure was needed.
- The ARB `open{Open}` branches: every widget test above that reads "Open while …", "Wait and Open", "Stop and Open" or "Open Anyway" would read "Quit …" without them. Each of those tests ran red before the change.

**Workflow verification on the final patched tree (2026-12-10):** `cargo make test-app test/features/projects test/features/sync test/features/home test/features/window test/app test/widgetbook test/l10n test/architecture` — +1769, all passed; `cargo make --allow-private test-dart-analyze` — 0 findings; `dart format --set-exit-if-changed lib test widgetbook` — 431 files, 0 changed. Matrix audit: every row of the I/O & Edge-Case Matrix has a test in the group "opening during a clone" (or the model test) that ran and passed in that run.

## Auto Run Result

Status: built

**Summary.** Opening a project from the Projects window while a clone or creation runs there now asks first, in the leave sheet on the Projects window: "Open while the clone runs?" (or "Open while the project is created?"), the clone's URL and folder in mono, Cancel · Stop and Open · Wait and Open (default; no Stop for a creation). Nothing opens and the Projects window stays while it asks about a running operation. Wait and Open opens the chosen project once every operation ended without a failure; Stop and Open stops the clone as the form's Cancel does, then opens. A failure shows Keep Open · Retry · Open Anyway; Retry runs the same clone or creation again. With a push or fetch of the open project too, one sheet on the Projects window names all of them. A clone that ends while the sheet shows is only listed, so the chosen project opens. With nothing running in the Projects window, opening acts as before (14.71's switch sheet still asks about a push).

**Files changed**

- `app/lib/src/features/window/app_windows.dart`: `LeaveKind.open`.
- `app/lib/src/features/projects/projects_work.dart`: `askProjectsOpen()`, `opening`.
- `app/lib/src/features/sync/leave_sheet_model.dart`: the open ask on the Projects window, `opening`, an optional window in `_ask`, docs.
- `app/lib/src/features/projects/project_session.dart`: `clone(..., opens:)` lists the clone when it answers false.
- `app/lib/src/features/projects/projects_window.dart`: asks before `_openEntry`, `_confirm` and a single-folder `_addFolders` (body moved to `_addEach`); `_clone` passes `opens`.
- `app/lib/l10n/app_en.arb` + generated l10n: `open{Open}` in the five leave strings, descriptions.
- `app/widgetbook/folders/sync.dart`: "Opening during a clone", "Opening during a clone and a push".
- DS: `components/controls/ConfirmDialog.prompt.md` (the open variant), `readme.md` (dated line).
- Tests: `projects_window_test.dart` (group "opening during a clone", 14 tests, `_Rig.doubleClick`), `leave_sheet_model_test.dart` (3 tests).

**Review findings.** 24 findings: high 0, medium 0, low 19, false 5.

- Patched (6 low entries): the DS wording about opening while the sheet asks; tests for Cancel while waiting, a quit refused while the open sheet shows, and several folders dropped during a clone; the lead docs and the ARB descriptions of Cancel and Keep Open; a model test's title.
- Deferred: the check in the running app with a real clone (see `deferred:`).
- Rejected: 5 false (the missing `_disposed` check in `_openEntry` is deliberate, twice; asking for the open project's row is not a no-op; the creation variant's test path is the only one; the scope beyond rows) and 13 low (a clone listed while the sheet asks and then Cancel; a creation's own project opening first; Add directory asking before detection, twice as Edge; the catalogue's missing variants; the duplicate double-click helper; the coordinator outside the rig; untested Retry of a creation and Stop or Cancel with a push, covered by the same code's tests). Each reason is in the triage log.

**Follow-up review recommended: false.** No high and no medium entry was patched.

**Verification.** Baseline +928 passed. Final: +1769 passed over `projects`, `sync`, `home`, `window`, `app`, `widgetbook`, `l10n`, `architecture`; the analyze step 0 findings; `dart format` 0 changed. Every behaviour test was seen red (witnesses above). The catalogue was checked with Marionette. The full gate is left to the story loop.

**Residual risks**

- The running app was not checked with a real clone (unticked manual task; deferred).
- A creation running with no offer sheet over the list (only after a Retry from a close or quit sheet and a Cancel) still opens its own project when it ends while the open sheet waits, which closes the Projects window; the chosen project then opens too.
- Add directory during a clone asks before the folder is checked: a folder that is no repository gets an offer after Wait and Open, and the clone was only listed.
- With a push and a clone, a clone that ends while the sheet still asks is only listed; a Cancel then opens neither project.
