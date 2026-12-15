---
title: 'A clone or new repository that ends while another window is key only joins the list; its project opens when the user comes back to Projects'
type: bugfix # feature | bugfix | refactor | chore
ticket: '115' # the entry id from the ticket tree, or the story file's stem when the entry has no id; empty outside it
created: '2026-12-15'
status: built # draft | ready-for-dev | in-progress | in-review | built | done | blocked | dropped
baseline_revision: '4e1a47c2cdd3f857a940848a55592b2861ee4643' # the commit the work starts from, set before any code change
route: 'full' # oneshot | full — set by step-02
route_source: 'auto' # pinned | auto — set with route by step-02
risk: 'medium' # low | medium | high — set by step-02; a CI process can read it to decide how much review the change gets
review: 'thorough' # none | quick | thorough — set by step-04
review_source: 'pinned' # pinned | auto — set with review by step-04
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment] # ids of the lenses launched, set by step-04
review_loop_iteration: 0 # incremented by step-04 before each review loopback
followup_review_recommended: false # set by step-04 at Finalize — true if the LLM decided another review pass is worthwhile
context:
  - _bmad-output/project-context.md
  - _bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/window/Window.prompt.md
warnings: [oversized]
deferred: [] # append-only machine-readable deferred review findings; each item carries summary/evidence and optional location/severity
---

<intent-contract>

## Intent

**Traces:** R3

**Problem:** A clone, new repository or conversion that ends while the user works in another window (or another app) switches the open project at that moment: its questions open there and the project window comes to the front.

**Approach:** While the Projects window is not key, the finished project only joins the list and is remembered. When the Projects window becomes key again, the last remembered project opens, with today's questions, unless the user chose otherwise meanwhile or a failure waits.

## Boundaries & Constraints

**Always:**
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.
- A clone or creation that ends while the Projects window is key opens its project as today, also when its questions then bring another window to the front (the questions take the key away from Projects; that must not turn the open into a listing).
- **The Projects window's own confirmations count as the Projects window being key.** Each `ZsSheet` is a window of its own in the app: while the offer's sheet creates or converts, or the leave sheet stands on Projects, that sheet's window is key, not the Projects view. A creation that ends then opens as today.
- One that ends behind a failure, an offer, the folder picker or a close is only listed, as today, and does not open on return.
- Questions that answer the user's own action (Quit, Close, a switch the user starts, Recent, the Dock) and the failure queue (`_key`, `_awayForFile`, `_showNextFailure`'s order) stay as they are.
- Comments say why, and name no story, ticket or item. No new user-facing string is needed.
- Edit files with Edit/Write only: no `sed`, `perl`, `python`, `cat` or heredocs through Bash, and no inline scripts. Run every command synchronously, never in the background. Never edit git config, never push, never ask. Make no git commit: the parent run commits.

**Never:**
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.
- Waiting for the window inside `ProjectSession._finish`: it runs in the session's serial order.
- Publishing the design system to claude.ai; a notification or badge about the finished project; gating offers on the key window.

## I/O & Edge-Case Matrix

"Away" = neither the Projects window nor one of its own confirmations is key.

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R3 BUG-01/02/03 | Ends away | Clone, creation, conversion through while another window is key, or Zanshin is in the background | No switch, no guard asked, no window activated; the entry is in the list at once | — |
| R3 BUG-04 | Return | Then the Projects view is focused | `open` of that project, its guards asked once, the open reported (`onOpened`) | Refused question: stays listed, not asked again on the next return; a failed open: its dialog, as any open |
| R3 BUG-05 | Several | Two end away, then return | Only the last one to end opens | — |
| R3 BUG-06 | Chosen otherwise | Another project opened (Recent, repaired file) before the return, or the Projects window is gone | Only listed, no later open | An open still under way at the return wins too |
| R3 BUG-07 | Failure waits | A failure waits at the return | The failure's dialog; the project stays listed, also after OK | — |
| R3 BUG-08 | Retry | A creation the leave sheet's Retry started ends away | As the rows above | — |
| R3 BUG-09 | Failures away | A failed clone; a failure the leave sheet released; a failure after a save in Settings; another window key | No dialog until the return | Holds on current code (14.113): proof tests, BUG-11 |
| R3 K-1 | Key, question elsewhere | Ends while key; the question makes another view key; answered yes | Opens | — |
| R3 K-2 | Own sheet key | Creation ends while the offer's confirmation window is key | Opens, as today | That sheet's view resigns key (another app): away |
| R3 K-3 | Return under an offer, a question, a check, the leave sheet on Projects, or a pending close | Remembered project, then the Projects view focused | Waits; opens once that is gone and Projects is key | — |

</intent-contract>

## Code Map

`projects/` = `app/lib/src/features/projects/`.

- `projects/projects_window.dart` -- `ProjectsWindowController`:
  - `_key` (380), `didChangeViewFocus` (666): follows only this view; the failure queue relies on it. Keep its meaning.
  - `_mayOpenMade` (1341): whether a made project may open now; used as `opens` by `_create` (1334) and `_clone` (1586). `ProjectSession._finish` calls `opens` **twice**: before the leave questions and after them.
  - `_handle` (1133), case `ProjectAdded` (1144): where a listed creation arrives with its `operation`; callers `_ask` (1285), `_createFor` (1369, the Retry), `_clone` (1598).
  - `_showNextFailure` (856): already called whenever the window turns key, an offer, a question, the picker or a failure goes, and on every `_work` notification.
  - `_sessionChanged` (803): `root != _identityRoot` is "the open project changed".
  - `_openEntry` (1418): how a listed project opens (`_session.open` then `_handle`).
  - `dispose` (637); class doc lines 95-113 state which creations are only listed.
- `projects/project_session.dart` -- `open` (230), `_finish` (528), class doc 29-33. `_serial` runs calls in order.
- `app/lib/src/features/window/app_windows.dart` -- `create` (204) gets `over:` (the owner's key) but keeps only its controller; `_create` (459) fills `_open[key]` (typedef `_OpenWindow` 859); `keyOfView` (311).
- `app/lib/src/features/window/sheet_windows.dart:53-63` -- the only caller that passes `over:`.
- `projects/projects_work.dart` -- `opening`, `closesProject`, `onProjectsWindow`.
- Reports of listed projects already wait for the active project window (`home_page_view_model.dart`): no change.
- `app/test/features/projects/projects_window_test.dart` -- `_Rig` (6187): `focusWindow` / `focusOther` / `unfocusWindow`, `start(_Work)`, `through`, `made`, `startCreationWithoutOffer` (the Retry), `holdPush`, `refusedThenCloning`; `opened(...)` in group 'with a project open' (5519) records the guard asks. `_Windows` (6656) records `activated` and `closed`.
  - 4806 and 4832 wait for `session.current != null` after the Projects window is gone: a gone window is not key, so they must wait for the registry entry instead and expect no open project.
- `app/test/app/quit_order_test.dart` -- mounts the real Settings (with an unsaved config edit) and the real jj log Configurations (with an edit) over one `AppWindows`.
- `app/test/features/home/unsaved_drafts_leave_test.dart` -- `_Project.open` mounts the real project window with typed descriptions; `_component.projectsWindowFactory.create()` builds the real Projects window of the same graph; `_HeldRepos.hold` holds a creation.
- `app/test/features/window/app_windows_test.dart`, `sheet_windows_test.dart`, `app/test/features/projects/project_session_test.dart` (find the real path) -- tests of the seams.

## Tasks & Acceptance

**Execution:**
- [x] `projects_window_test.dart` -- red tests first, for `_Work.values` where the row says so: BUG-01..08, K-1..K-3 of the matrix; BUG-09 as three proof tests (record them as passing on current code). BUG-04 once through `unfocusWindow` (background) and once through `focusOther`.
- [x] Guard tests with the real guards, one each: a clone ends away → its question does not show, the old project stays open, the clone is listed; then the Projects view is focused → the question shows; its confirm opens the clone. Settings' unsaved config edit and jj log Configurations' edit in a new `app/test/app/made_project_away_test.dart` (pattern: `quit_order_test.dart`, with the real `ProjectsWindow` in the same tree); unsaved descriptions in `unsaved_drafts_leave_test.dart`; the leave sheet (a running push) in `projects_window_test.dart`.
- [x] `app_windows.dart` + its test -- keep the owner's key of a window created `over:` another and answer it with `String? ownerOf(String key)`.
- [x] `project_session.dart` + its test -- `open` takes an optional `ValueGetter<bool>? opens`, asked in its turn: false opens nothing (`ProjectSwitchCancelled`).
- [x] `projects_window.dart` -- as in Design Notes; update the class doc and the doc comments that state the old rule.
- [x] `Window.prompt.md` -- the rule of BUG-03 to BUG-07 in "Projects window" / "Several failures" (one source, no repetition); one sync-log line at the end of the dated list in the design system's `readme.md`.

**Acceptance Criteria:**
- R3 (BUG-01): WHILE the Projects window is not key, a clone, new repository or conversion that succeeds shall not switch the open project.
- R3 (BUG-02): WHILE the Projects window is not key, a clone, new repository or conversion that succeeds shall open no question.
- R3 (BUG-03): WHEN a clone, new repository or conversion succeeds while the Projects window is not key, the app shall add its project to the list at once.
- R3 (BUG-04): WHEN the Projects window becomes key, the app shall open the project that joined the list under BUG-03, with today's questions.
- R3 (BUG-05): WHEN several projects joined the list under BUG-03, the app shall open only the last one on return.
- R3 (BUG-06): IF the user opened another project or closed the Projects window before the return, THEN the app shall leave the finished project in the list.
- R3 (BUG-07): IF a failure waits on return, THEN the app shall show the failure and leave the finished project in the list.
- R3 (BUG-08): BUG-01 to BUG-07 shall hold for a creation that the leave sheet's Retry started.
- R3 (BUG-09): WHILE the Projects window is not key, the app shall open no dialog for a failed clone, a failure the leave sheet released, or a failure after a save in Settings.
- R3 (BUG-10): WHEN the test suite runs, each new regression test shall fail without its fix and pass with it.
- R3 (BUG-11): IF a criterion holds on current code, THEN the implementer shall record the proof here, which supersedes that criterion.

## Implementation Notes

- **The open on return needs two triggers.** `_showNextFailure` covers the focus, an offer, a question, the picker and a leave sheet that goes. `_handle` tries it once more when the project is listed, because the end of a clone notifies `_work`'s listeners only while the leave sheet asks: without it, a user who comes back during the listing gets no open. `_sessionChanged` tries it when no project is open any more (a pending close, K-3).
- **`ProjectSession.open(opens:)` also gives way to a close that waits its turn** (`_closesWaiting`), as `_finish` does. A close whose question just ended asks for its turn only after one turn of the event loop, so `open` waits that turn before it asks.
- **Stand-in corrected:** in `fake_projects.dart`, a folder that was created or converted is detected as a jj workspace from then on. It stayed a plain folder before, so the later open offered to create it again.
- **`_Session.open` in `app_menu_model_test.dart`** takes the new parameter.
- **Tests with the old expectation:** besides the two in the Code Map, "the Projects window going while … is being checked asks and opens nothing" (two cases) waited for the open project too. All four now wait for the list entry and expect no open project.
- **BUG-05** is tested as a creation or conversion, then a clone. The other order cannot happen while a creation runs: the end of a clone waits behind it in the session's serial order.
- **BUG-09, BUG-11:** the three proof tests passed on the unchanged code: "a clone that fails shows its dialog once the user comes back", "a failure that the leave sheet releases shows its dialog once the user comes back", "a project that still does not open after a save in Settings shows its dialog once the user comes back". BUG-09 holds without a change, and this proof supersedes it.
- **`ConfirmDialog.prompt.md`** said that the app switches as soon as the new project is ready. It now points to the rule in `Window.prompt.md`.

## Plan Change Log

## Review Triage Log

### 2026-12-15 — Review pass
- verdicts: 33 findings — high 0, medium 8, low 13, false 12, maybe-false 0
- findings:
  - Blind Hunter
    - `[medium]` `[patch]` The open on return does not check again after the leave questions — `_finish` asks before and after `_mayLeaveFor`, `open(opens:)` asked only before. Seen failing: the clone opened over an open folder picker and over a close that shared the question. `ProjectSession.open` now asks `opens` and `_closesWaiting` again after the questions.
    - `[false]` `[reject]` Closing Projects while the question shows still switches — the switch then follows the user's own yes to the question. "Closed meanwhile" (BUG-06) is a close before the return, and the direct path does the same today.
    - `[low]` `[patch]` An older project can open although a newer one ended later behind an offer — seen failing: the creation opened after the offer was cancelled. The end of any later clone or creation now clears the remembered one.
    - `[low]` `[reject]` The open can be queued many times — true while another open holds the queue, but each extra one ends as `ProjectSwitchCancelled`, and since the next fix it signals nothing. A flag would only add state.
    - `[low]` `[patch]` `open(opens:)` signals `leaving` before it may open — seen failing (`Expected: <0>, Actual: <1>`). The signal now comes after the first yes.
    - `[medium]` `[patch]` No test closes Projects after the clone ended — added "closing the window while the open of the clone waits its turn opens nothing". What was remembered goes with the window's controller, so a window opened again knows nothing of it.
    - `[low]` `[patch]` `_Rig.idle()` checks nothing without an argument — the check now runs only with one.
    - `[false]` `[reject]` An open the user starts right after coming back is not specified — BUG-04 decides it: the project opens when the window becomes key; BUG-06 covers only choices before the return.
    - `[low]` `[patch]` `Window.prompt.md` lists the exceptions incompletely — the sentence now also names what would only have joined the list in the key window.
    - `[low]` `[patch]` The sync log still calls the cases open — the new entry says that they follow the rule now.
    - `[low]` `[reject]` The focus helper is copied between test files — true, but each rig owns its helpers today; a shared one is a refactoring of its own.
  - Edge Case Hunter
    - `[medium]` `[patch]` A close, quit or check that starts during the question — same defect and fix as the first finding.
    - `[false]` `[reject]` Work that ends away behind an offer, check or sheet is not remembered — the ticket demands it ("only listed, as today, and does not open on return").
    - `[false]` `[reject]` Work that ends away while a close waits its turn is not remembered — the same invariant names a close.
    - `[low]` `[reject]` A project removed from the list while its open waits its turn is added again — needs a removal in the moment between the return and the open's turn; the fix adds a guard.
    - `[false]` `[reject]` Returning by a double-click on another project opens the clone first — decided by BUG-04, as above.
    - `[low]` `[reject]` After "Wait and Quit" a remembered project can start to open before the app exits — needs a quit that waited for a push, Projects key and a project held back by it. The process ends right after; a fix needs new state in the leave sheet. Named under residual risks.
    - `[low]` `[patch]` With a later one behind an offer, the earlier project opens — same defect and fix as the older project above.
  - Verification Gap
    - `[medium]` `[patch]` No test has a confirmation over another window key when a clone ends — added "a clone that is through while a dialog of the project window is key only joins the list".
    - `[medium]` `[patch]` No test ends a clone away behind an offer — added "a clone that is through behind an offer stays listed after the offer is cancelled" (2 cases).
    - `[medium]` `[patch]` No test closes Projects with the open on return queued — the added test of the Blind Hunter's finding.
    - `[medium]` `[patch]` The open on return does not check again after its questions — same defect and fix as the first finding.
  - Intent Alignment
    - `[medium]` `[patch]` D1, no second check after the questions — same defect and fix as the first finding.
    - `[false]` `[reject]` D2, work that outlives the Projects window only joins the list — a window that is gone is not key, so BUG-01 asks for it.
    - `[false]` `[reject]` D3, the open can come later than the key event, also after the open project closed — matrix row K-3; a close is not "another project opened" (BUG-06).
    - `[false]` `[reject]` D4, a refused question uses up the return — as today: Cancel leaves the project listed. Documented and tested.
    - `[low]` `[patch]` D5, `leaving` before `opens` — fixed, see above.
    - `[false]` `[reject]` The guard tests use fake windows, synthetic focus and a clone only — the ticket asks for widget tests that drive the focus as the engine reports it; creation and conversion run through the same closure and have tests of their own. The running app is Ralph's check.
    - `[false]` `[reject]` The project window's coming to the front is tested only indirectly — it comes to the front through `onOpened`, which the tests read as empty.
    - `[low]` `[reject]` The own confirmation window is made by hand in the test — the order of the real events can only be seen in the app; named under residual risks.
    - `[false]` `[reject]` BUG-05 is not tested with the clone first — a clone's end waits behind a running creation, so that order cannot come up then.
    - `[low]` `[patch]` BUG-06 has no test for a project that joined the list before the close — the added test above.
    - `[false]` `[reject]` BUG-08 is not tested while the leave sheet still waits — the Retry runs through the same closure; a close sheet about Projects' own work does not hold it back, so it takes the tested branch.

## Design Notes

**Only the first `opens` asks about the key window.** `_finish` asks `opens` again after the questions; those make another window key. So the key check belongs to a per-operation closure that lets the second ask through:

```dart
ValueGetter<bool> _opensMade(ProjectsOperation operation) {
  var asked = false;
  return () {
    if (!_mayOpenMade(operation)) return false;   // as today: only listed, not remembered
    if (!asked && !_windowKey) { _madeAway = (operation: operation, path: null); return false; }
    return asked = true;
  };
}
```

`_windowKey` = `_key`, or the key view is one of this window's confirmations: `_windows.ownerOf(key of the focused view) == projectsWindowKey`, remembered as a view id on `focused`, cleared by that view's `unfocused` and by the next `focused`. `dispose` makes the window not key.

**Remembering at the end, not in `_handle`.** One field, overwritten by the next one (BUG-05). `_handle`'s `ProjectAdded` fills in the path when the operation is the remembered one, and then tries the open (the user may be back already). `_sessionChanged` clears it when another project becomes the open one (BUG-06); a project that only closes does not.

**The open on return** hangs on `_showNextFailure`, which every release point already calls: with no failure left it opens the remembered project when `_key`, `_mayOpenMade`, no list question and no leave sheet on this window; with a failure waiting while `_key` it forgets the project (BUG-07). It does not ask `askProjectsOpen`: a project made while another clone runs opens today without it. The open passes `opens:`, which checks the same conditions in its turn and then forgets the project; so an open the user started before the return wins, a second focus event opens nothing twice, and a window that lost the key again keeps waiting. A project removed from the list meanwhile is not opened (look the entry up).

## Verification

**Commands:**
- `cargo make test-app test/features/projects/ test/features/window/ test/features/home/unsaved_drafts_leave_test.dart test/app/ test/features/sync/leave_sheet_model_test.dart test/widgetbook/ test/l10n/ test/architecture/` -- expected: pass
- `cargo make --allow-private test-dart-analyze` -- expected: 0 findings
- `dart format --set-exit-if-changed` on the touched Dart files -- expected: clean
- `flutter test test/design` in `packages/zanshin_ui` -- expected: pass (design system texts)

**Checks run (2026-12-15), final state, after the review's patches:**
- `cargo make test-app test/features/projects/ test/features/window/ test/features/home/unsaved_drafts_leave_test.dart` -- 789 passed
- `cargo make test-app test/app/ test/features/sync/leave_sheet_model_test.dart test/widgetbook/ test/l10n/ test/architecture/` -- 960 passed
- `cargo make test-app test/features/home/ test/features/settings/` (with `unsaved_drafts_leave_test.dart`; the rest because `fake_projects.dart` changed) -- 387 passed
- `cargo make --allow-private test-dart-analyze` -- 0 findings
- `dart format --line-length 120 --set-exit-if-changed` on the 10 touched Dart files -- clean
- `flutter test test/design` in `packages/zanshin_ui` -- 83 passed
- Not run: the full gate (gate rule), any Rust check (no Rust change), the running app (manual check below).

**Witnesses** (P = `projects_window_test.dart`, group "what ends while the window is not key"; "made" = the new project's path, "open" = the path of the project that was open)

Red on the unchanged `projects_window.dart`:
- P "a clone / creation / conversion that is through behind another window / another app only joins the list; its project opens when the user comes back" (6): `Expected: open, Actual: made`.
- P "a creation / conversion from the leave sheet's Retry that is through behind another window …" (2): `Expected: open, Actual: made`.
- P "a creation / conversion that is through behind another app after its offer's window was key only joins the list" (2; one test with the offer's case then, split since): `Expected: open, Actual: made`.
- P "a creation, then a clone …: only the clone opens …": `Expected: open, Actual: made`. The conversion's case came later and was not run on the old code.
- P "a refused question is not asked again …" and "a running push is asked about when the user comes back …": `Expected: true, Actual: <false>` (the question came while the user was away, so the clone never ended).
- P "an open that fails when the user comes back shows its dialog", "another project opened / on its way when the user comes back stays …", "a clone removed from the list …", "a failure that waits when the user comes back …": `Expected: open, Actual: made`.
- P "a repaired project that a save opened stays …": `Expected: null, Actual: ProjectEntry`.
- P "behind an offer …", "behind the question about a list edit …", "under the leave sheet on the window …", "a window that is key only for a moment …": `Expected: open, Actual: made`. "while the close of the open project waits …": `Expected: true, Actual: <false>`. "while an added folder is checked …" stopped in its own setup there (a null check in `_Rig.add`), so its witness is the one below.
- "a clone that outlives the Projects window …", "a creation that outlives …": `Expected: null, Actual: ProjectEntry`.

Red with stubs for the new seams:
- `project_session_test.dart` "an open asks whether it may in its turn, after the opens before it: false opens nothing" and "an open that asks whether it may does not come before a close that waits its turn": `Expected: <ProjectSwitchCancelled>, Actual: <ProjectOpened>`.
- `app_windows_test.dart`, `ownerOf` in the confirmation window's test: `Expected: 'main', Actual: <null>`.

Red with one part of the change taken back for one run, then put back:
- No key check in `_opensMade`: `made_project_away_test.dart` (Settings, Configurations) and `unsaved_drafts_leave_test.dart` "a clone that ends while the project window is key leaves the typed description alone …": `Expected: no matching candidates, Actual: Found 1 widget with text "Discard your edits to config.toml?"` / `"Discard changes?"` / `"Discard your unsaved description?"`.
- Key check on both asks: P "… that is through while the window is key opens, also when its question brings another window to the front" (3, K-1): `Expected: made, Actual: open`.
- Own confirmations not counted: P "a creation / conversion that is through while its offer's window is key opens" (2, K-2): `Expected: made, Actual: open`.
- No clearing when another project opens: the two "another project …" tests and the repaired project's: `Expected: not contains 'open made'`.
- No clearing when a failure waits: "a failure that waits when the user comes back …": `Expected: not contains 'open made'`.
- Open on return without the list question, the leave sheet, the offer, or the key window: "behind the question …", "under the leave sheet …", "behind an offer …", "a window that is key only for a moment …": `Expected: not contains 'open made'`; without the running check: "while an added folder is checked …": `Expected: 'detect other', Actual: 'detect plain'`.
- No open when the project closed: "while the close of the open project waits …": `Expected: true, Actual: <false>` (never opened).
- No open once the project is listed: P "a clone that is still being listed when the user comes back opens once it is listed": `Expected: true, Actual: <false>` (never opened).
- `dispose` leaves the window key: the two "… outlives the Projects window …" tests and "the Projects window going while a jj repository / a plain folder is being checked asks and opens nothing": `Expected: null, Actual: ProjectEntry`.

From the review, red on the code before its patches:
- P "a clone stays listed when the folder picker opens while the question about the switch waits" and "a close of the open project that shares the question about the switch closes it; the clone stays listed": `Expected: not contains 'open made'`.
- P "a clone that is through behind an offer stays listed after the offer is cancelled, and so does the creation through before it": `Expected: not contains 'open made'` (the creation's).
- `project_session_test.dart` "an open asks whether it may in its turn …", `leaving`: `Expected: <0>, Actual: <1>`.

From the review, red with one part taken back for one run, then put back:
- The key check before `_mayOpenMade`: P "a clone that is through behind an offer stays listed …": `Expected: not contains 'open made'`.
- `dispose` leaves the window key: P "closing the window while the open of the clone waits its turn opens nothing": `Expected: not contains 'open made'`.
- A confirmation over any window counts: P "a clone that is through while a dialog of the project window is key only joins the list": `Expected: open, Actual: made`.

**Manual checks (if no CLI):**
- In the running app after the loop (Ralph): start a clone, leave an edit unsaved in Settings, let the clone end: nothing asks and nothing switches; then click the Projects window: "Discard edits?" asks and the clone opens.
- Also there: confirm "Create" for a plain folder and stay in that dialog: the new project opens at once, as before.

## Auto Run Result

Status: built

**Summary:** A clone, new repository or conversion that succeeds while neither the Projects window nor one of its own dialogs is key only joins the list. The last one opens, with the questions about leaving the open project, once Projects is key again and no dialog stands on it.

**Files changed:**
- `app/lib/src/features/projects/projects_window.dart` -- remembers the last project made while the user was away and opens it on return
- `app/lib/src/features/projects/project_session.dart` -- `open` takes `opens`, asked in its turn and again after the questions
- `app/lib/src/features/window/app_windows.dart` -- `ownerOf`, the window a dialog was created over
- `Window.prompt.md`, `ConfirmDialog.prompt.md`, `readme.md` of the design system -- the rule and its log entry
- `app/test/app/made_project_away_test.dart` (new), `projects_window_test.dart`, `project_session_test.dart`, `unsaved_drafts_leave_test.dart`, `app_windows_test.dart` -- the tests
- `app/test/helpers/fake_projects.dart`, `app/test/app/menu/app_menu_model_test.dart` -- the stand-ins

**Review:** 33 findings: 8 medium, 13 low, 12 false. Patched entries: 4 medium (the second check after the questions, and three missing tests), 5 low. Deferred: none. Every rejected finding stands with its reason in the Review Triage Log. The parent run applied the patches itself: continuing the implementing subagent would have run it in the background.

**Follow-up review recommended:** false. Four medium entries were patched, but each patch has a test seen failing without it, and no specific risk is left that another review could settle. What is open needs the running app.

**Verification:** every check under "Verification" passed on the final code. The full gate did not run (gate rule). No widget looks different, so there was no visual check.

**Residual risks:**
- The tests send the focus events themselves. The real order of macOS key-window changes, above all with the Projects window's own dialogs, shows only in the app check.
- After "Wait and Quit" with Projects key, a project held back by that quit can start to open in the moment before the app exits.
- A clone or creation whose Projects window was closed while it ran now only joins the list; before, it opened its project. This follows from BUG-01.
- When the user closes the open project while a finished one waits, the finished one still opens on return.
