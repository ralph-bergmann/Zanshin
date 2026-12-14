---
title: "A new project that only joins the list keeps its switch question, its track offer and jj's warnings"
type: bugfix
ticket: '99'
created: '2026-12-13'
status: done
baseline_revision: '1ae1ed1119acd21bc8b7294400f569362f619898'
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
  - '_bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-a-new-project-that-only-joins-the-list-keeps-its-switch-ques.md'
  - '_bmad-output/implementation-artifacts/design_system/components/overlays/Toast.prompt.md'
  - '_bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md'
warnings: [oversized]
deferred:
  - summary: >-
      jj's warnings about a project that only joined the list are lost in the Projects window when another message
      replaces them before the user could read them, while the window stays open.
    evidence: |-
      ProjectsWindowController has one notice slot. After "Wait and Open" the failure of the chosen project's open
      replaces the notice of the clone listed under the sheet (_noteFailed, _setNotice); two creations listed under a
      close sheet that the user then cancels leave only the second notice. It was so before this story, and
      requirement 13 allows no toast while the window stays open, so a fix needs a notice that holds several messages.
    location: >-
      app/lib/src/features/projects/projects_window.dart, _setNotice
    severity: low
    resolved: >-
      2026-12-14 — fixed (Story 14.102, commit b0dd20e4): the window keeps several messages, and one with jj's warnings
      stays until its ✕. Story 14.106 will show these warnings as a toast instead.
---

<intent-contract>

## Intent

**Traces:** R3

**Problem:** A clone, creation or conversion ("creation" below) that ends while something else waits only joins the list of the Projects window, and the user misses what an opened project shows. A: while the Projects window's close sheet waits and a push or fetch runs, the question whether to switch never shows and counts as refused; opening a listed project is refused the same way. B: the offer to track a conversion's remote bookmarks is dropped. C: jj's warnings go with the notice when the Projects window closes.

**Approach:** A: the leave sheet holds the waiting close ask, shows the switch question in its place and takes the close ask up again after the answer. B: the session keeps the offer until the project's first opening in this run of the app and offers what is still untracked then. C: when the Projects window closes over a listing with warnings, the project window shows them as a toast under the notice's title. D: `AppWindows.attached` and its Completer go.

## Boundaries & Constraints

**Always:**

- Under "Reproduction" the plan records for A, B and C whether each reproduces, with the red test; one that does not gets its reason and no fix.
- Every pending ask is answered exactly once, also when the Projects window goes, the project's scope detaches or the model is disposed while the close ask is held.
- Unchanged: when the questions of a creation come; the questions' wording; a quit while the close sheet waits (it takes the sheet over, on a close ask taken up again too); a creation that ends under the "Open while …" sheet is only listed; "Wait and Open" opens the project the user chose; the wording of jj's warnings; the toast of a project that opens at once.
- Comments say why, in plain language, and carry no story or ticket ids. Strings go through `app/lib/l10n/app_en.arb`. Repo rules: `_bmad-output/project-context.md`.

Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**

- Keep an offer or a warning across app starts. Offer Track in the Projects window or in the warnings toast of a listed project.
- Change Rust code, the FFI, `ZsToast` or the push toasts (ticket 14.100 covers those).
- Import `graph` from `projects` (feature cycle; `app/test/architecture/layers_test.dart`).
- Publish the design system; only its repo files change.
- Edit files through Bash (`sed`, `perl`, `python`, heredocs) or run inline scripts; use Edit and Write. Run commands in the foreground only. The implementer never commits; nobody edits git config.

Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R3-2, 3, 5, 6 | Switch question over the close sheet | Clone and push run; "Wait and Close" in Projects; the clone ends; Cancel | The switch question stands where the close sheet stood; afterwards the project stays, the clone is listed, Projects closes | No error expected |
| R3-5 | The same, answered Wait or Stop | — | The clone opens once the push ended; Projects closes | A failed push turns the question to its failed form, as today |
| R3-4, 5 | Listed project opened meanwhile | The clone still runs; the user opens a listed project from the project window | The question shows; after any answer the close sheet waits again; Projects closes once the clone ended | A clone that failed meanwhile shows its failure in the close sheet taken up again |
| R3-7 | Unsaved description at the switch | First row plus a typed description; Discard | The question about the push follows | No error expected |
| R3-8, 9 | First and second opening | A conversion with untracked remote bookmarks was only listed; open it, leave it, open it again | First toast "Opened ‹name›" with Track / Track all, second opening no offer | Reading the bookmarks fails: the project opens without an offer, the next opening offers |
| R3-10 | Tracked or gone by then | All or some of them tracked, or deleted, elsewhere before the opening | Only those still untracked are offered; none left: no toast | — |
| R3-11, 12 | Projects closes over the listing | "Wait and Close", or "Wait and Open"; the clone ends with a warning and is only listed | The open project window's toast says "Cloned ‹name›" with the warnings | Two such listings give two toasts |
| R3-13 | Projects stays open | Cancel, or no ask at all | The notice as today, no toast, also when the window is closed later | — |

</intent-contract>

## Code Map

Paths are under `app/`.

- `lib/src/features/sync/leave_sheet_model.dart` -- A. `_ask` (:253): with an ask shown, a quit takes a `!_coversSync` ask over; nothing running → true; else raise and false, which is the defect. `_settle` (:402), `_drop` (:337), `_changed` (:353), `_takeInStarted` (:378), `projectsWindowGone` (:161), `dispose` (:243). Class doc :13-37 says only a quit takes the close sheet over. `kind == open` asks have `_coversSync` true and must keep refusing.
- `lib/src/features/sync/leave_sheet_host.dart`, `leave_sheet.dart` -- show the sheet on `model.window` and change its kind and phase in place, as the quit takeover does; no change expected.
- `lib/src/features/projects/project_session.dart` -- A's caller and B. `_finish` (:477) lists and drops `creation.trackableRemoteBookmarks`; `_open` (:356) calls `_switchTo` (:512) without `trackable`; `_switchTo` sets `openReport`. `ProjectOpenReport` (:684). Class doc :21-46.
- `lib/src/features/projects/project_repos.dart` (`ProjectRepo`), `worker_project_repos.dart` (`_WorkerProjectRepo`, :88) -- B. `handle.bookmarks(allRemotes: true)` gives each ref's name, remote and `tracked`. jj spells the symbols `NAME@REMOTE`, each side quoted by jj's rule when needed; `revsetStringLiteral` in `zanshin_core` is that quoting. jj's rule for the offer: `crates/zanshin-jj/src/convert.rs:753` (local bookmark present, remote ref untracked).
- Other `ProjectRepo` implementers: `test/helpers/fake_projects.dart` (:177), `widgetbook/demo_projects_window.dart` (:152). A rule added to the fake needs a case in `test/conformance/project_repo_conformance_test.dart`, which runs against the worker repo too.
- `lib/src/features/projects/projects_window.dart` -- C. `_closeRequested` (:814), `_mayOpenAdded` (:841), `_handle` (:893, `ProjectAdded` sets the notice), `_opened` (:983), `_madeNotice` (:1001, the titles), `_ask` (:1015), `_confirm` (:1029), `_createFor` (:1098), `_openEntry` (:1133), `_clone` (:1294), `dispose` (:559, ends a creation whose offer sheet was leaving). `_handle` runs before `_work.endWork`, so a listing is known when the close ask is answered. Class doc **Adding** (:56-64), **Closing** (:80-95).
- `lib/src/features/home/home_page_view_model.dart` (`showOpenReports`, `_report`), `open_report_toast.dart` (`openReportToast`) -- the toast; `ProjectToasts.of(root)` is the list of one project.
- `lib/src/app/app_window_coordinator.dart` -- an open made in Projects closes Projects and shows the project window; read only.
- `lib/src/features/window/app_windows.dart` (:138, :144-145, :187), `test/features/window/app_windows_test.dart` (:1112-1132) -- D.
- Tests: `test/features/projects/projects_window_test.dart` `_Rig` (:4648): `mayLeave = () => rig.windows.mayClose(kind: LeaveKind.switchProject)` before `pump(openUnderHome: …, mainHost: true)`, `startClone`, `holdPush`, `redButton`, `choose`, `start/through/made(_Work)`; it mounts no home page. `test/features/home/home_page_test.dart` (`pumpHome`, toast tests :723-1066), `test/features/home/unsaved_drafts_leave_test.dart` (typed descriptions, real worker), `test/features/projects/worker_project_repos_test.dart` (:407-480, conversion and Track over a real worker), `test/features/projects/project_session_test.dart` (:762-789, :1003-1107), `test/features/sync/leave_sheet_model_test.dart`. `test/helpers/test_component.dart` offers the home page and `projectsWindowFactory` from one graph, for a test that needs both windows.

## Tasks & Acceptance

**Execution:**

- [x] `app/test/features/projects/projects_window_test.dart`, `app/test/features/sync/leave_sheet_model_test.dart` -- red tests for rows R3-2 to R3-6: Cancel, Wait and Stop, the listed project opened meanwhile, a failure meanwhile; the window going and the disposal while the close ask is held; ⌘Q on the close ask taken up again -- reproduces A.
- [x] `app/test/features/home/unsaved_drafts_leave_test.dart` (or the projects window test with the real drafts guard) -- red test for row R3-7.
- [x] `app/lib/src/features/sync/leave_sheet_model.dart` -- hold the close ask under the switch question and take it up again; update the class doc -- A.
- [x] `app/test/features/home/home_page_test.dart`, `project_session_test.dart`, `worker_project_repos_test.dart`, `app/test/conformance/project_repo_conformance_test.dart` -- red tests for rows R3-8 to R3-10; Track and the check for what is still untracked over a real worker, with a bookmark or remote name jj quotes among them -- B.
- [x] `app/lib/src/features/projects/project_repos.dart`, `worker_project_repos.dart`, `project_session.dart`, `app/test/helpers/fake_projects.dart`, `app/widgetbook/demo_projects_window.dart` -- keep the offer per listed path, reduce it to what is still untracked at the first opening and report it once; docs -- B.
- [x] Tests for rows R3-11 to R3-13 with the Projects window and the project window's page together, red for "Wait and Close" and for "Wait and Open" -- C.
- [x] `app/lib/src/features/projects/project_session.dart`, `projects_window.dart`, `app/lib/src/features/home/home_page_view_model.dart`, `open_report_toast.dart` -- hand the listings whose notice the close hid to the project window and show them under the notice's title; docs -- C.
- [x] `app/lib/src/features/window/app_windows.dart`, `app/test/features/window/app_windows_test.dart` -- remove `attached`, `_attached` and its `complete()`; the test keeps its checks that registering fails without a registry and works with one -- D.
- [x] `_bmad-output/implementation-artifacts/design_system/`: `components/controls/ConfirmDialog.prompt.md` (questions at a switch), `components/overlays/Toast.prompt.md` ("After a conversion", a listed project's warnings), `components/window/Window.prompt.md` (the notice), `readme.md` (one dated changelog line in its neighbours' form, after the last 2026-12-13 one) -- the contract follows the app.

**Acceptance Criteria:**

- R3-1: The plan shall name under "Reproduction" the red test of each of A, B and C.
- R3-2, R3-3: WHEN the clone is ready while the close sheet waits and a push runs, the Projects window shall show the "Switch" question as its only sheet, with the buttons and text it has today elsewhere.
- R3-5: WHEN that question is answered, the Projects window shall close once its creation has ended, without another press.
- R3-8: WHEN the user presses Track in the toast of the first opening, jj shall track exactly the bookmarks the toast names.
- R3-11: IF the Projects window was already gone when its creation ended as a listing with warnings, THEN the project window shall show the same toast.
- R3-14: WHEN `attached` is searched in `app/lib` and `app/test`, no declaration or reader of `AppWindows.attached` shall be found, and the window tests shall pass.

### Reproduction

All three reproduce.

- **A:** yes. Red: `projects_window_test.dart` "a clone that is through while the window's close waits for it asks about the push in the close sheet's place; Cancel lists the new project and the window closes": no widget with the text "Switch while the push runs?". The listed project opened meanwhile fails the same way.
- **B:** yes. Red: `home_page_test.dart` "a conversion that was only listed offers Track on its first opening, and nothing on the second": no toast (`Bad state: No element`).
- **C:** yes. Red: `listed_project_toast_test.dart` "a clone only listed while Projects waits to close shows its warnings in the project window's toast" and the same for "Wait and Open": `Expected: ['Cloned repo · Failed to import refs.'] Actual: []`.

## Implementation Notes

- **A:** as designed (`_HeldClose` in `LeaveSheetModel`). A second close of the Projects window and a quit are refused while the question shows, as over any switch question.
- **B:** `ProjectRepo.stillUntracked(symbols)` answers those of the given symbols that jj would still offer. It compares with both spellings of each side, quoted and bare, so the repo needs no quoting rule of its own. A later creation at the same path drops the kept offer.
- **C:** the Projects window remembers how many listings it had noted before it asked, and hands over the later ones. For an added folder it counts from before the check of that folder, so a creation that ends during the check is handed over too. `ProjectSession.listedReports` waits while no project is open and shows in the next one.
- **Tests:** the new `app/test/features/home/listed_project_toast_test.dart` mounts the project window's page and the Projects content over one graph. A conversion's offer is modal, so its test with two listings starts the clone beside the Retry of a failed conversion, which runs without its offer.
- The toast of a listed project has the tone of the "Opened ‹name›" toast with warnings: neutral, the warnings as warn clauses.

- **C, after the review:** an offer about an added folder carries that count too (`_Offer.noted`), from before the folder's check or from when the offer shows, so a listing under the offer is handed over when the offered project opens.

## Plan Change Log

## Review Triage Log

### 2026-12-13 — Review pass
- verdicts: 30 findings — high 0, medium 3, low 20, false 7, maybe-false 0
- findings, Blind Hunter:
  - `[low]` `[defer]` The warnings of a clone listed under "Wait and Open" are lost when the chosen open fails — real: one notice slot, and `_noteFailed` replaces it. It was so before, and requirement 13 rules out a toast while the window stays open.
  - `[low]` `[defer]` A second warned listing replaces the first notice while the window stays open — the same single slot.
  - `[low]` `[reject]` A listed report can land in the toasts of a project that is just closing — possible only when the project window's close shares the new project's own question while Projects waits to close too. Rare, and a fix needs the session to tell of queued closes.
  - `[low]` `[reject]` The close sheet can turn into the switch question under the user's hand — the ticket asks for exactly this (requirement 3 and the decision of 2026-12-13); the failed form changes a sheet in place the same way.
  - `[low]` `[patch]` Holding the close sheet while it asks or shows a failure is untested — test added for both phases.
  - `[low]` `[patch]` Dropping a stale track offer has no test — test added for conversion, init and clone.
  - `[low]` `[patch]` The hand-over of a listing made during a folder's check has no test — test added.
  - `[low]` `[patch]` `Toast.prompt.md` and the changelog promise a toast whenever Projects closes over its message — both now say "under a sheet".
  - `[low]` `[patch]` `ConfirmDialog.prompt.md` names the covered list as the way to open another project — now the project menu and File › Open Recent.
  - `[low]` `[patch]` The refused ⌘Q during the question is not in the design docs — sentence added.
  - `[low]` `[reject]` `_listed` is append-only and read by position — a double report needs two overlapping asks, which the modal sheets exclude; the list holds a few entries per window.
  - `[low]` `[reject]` `FakeProjectRepo.stillUntracked` is simpler than jj's rule — `settledBookmarks` stands for "tracked or gone" by its doc; tracking is in the shared conformance case, deletion in the real-worker test.
  - `[false]` `[reject]` The plan's metadata contradicts itself — the review was running; this log is its result. No defect in the code.
- findings, Edge Case Hunter:
  - `[medium]` `[patch]` Warnings are lost when the clone is listed during an added folder's check or behind its offer, and the user confirms the offer — real: `_confirm` counted the listings at the press. The offer now carries the count from before the check, or from when it shows.
  - `[low]` `[defer]` A failed or missing chosen project replaces the clone's notice — as the first Blind Hunter row.
  - `[low]` `[reject]` Closing Projects while "Open while 2 operations run?" still waits for a push loses the listing when that question is then cancelled — real by reading, but it needs a clone and a push, a clone with warnings, a close under an open sheet and a Cancel; the fix adds state shared by the open and the close path.
- findings, Verification Gap:
  - `[low]` `[patch]` A switch over a close sheet that asks or failed is untested — as above.
  - `[low]` `[patch]` A listing with warnings during the check of an added folder is untested — as above.
  - `[low]` `[patch]` The rule for a deleted local bookmark is untested where it matters — the real-worker test now deletes a bookmark that tracks one remote and not the other.
  - `[low]` `[patch]` A second creation at the same path is not checked to drop the kept offer — as above.
  - `[medium]` `[patch]` Warnings lost behind another folder's offer — as the first Edge Case Hunter row.
- findings, Intent Alignment:
  - `[medium]` `[patch]` Warnings listed behind another folder's offer are still lost — as the first Edge Case Hunter row.
  - `[low]` `[reject]` A quit during the switch question is refused — as over every switch question; the close sheet takes a quit again once it is back (tested).
  - `[false]` `[reject]` A failed clone brings back "Close anyway?" instead of closing — as today for a failure; requirement 5 speaks of the clone's end, and the ticket changes no failure rule.
  - `[low]` `[reject]` "Once" counts from reading the bookmarks, not from the toast drawn — only another open within the same frame would skip the toast.
  - `[false]` `[reject]` The test opens the listed project through the session, not through a menu — `openRecentProject` does nothing but call `session.open`.
  - `[false]` `[reject]` No test joins the toast's Track to a real worker — the toast's Track is tested to call `trackBookmarks` with the named symbols, and that call over a real worker.
  - `[false]` `[reject]` The toast tests use a stubbed refusal and a test callback for the close — the question itself is tested in the Projects window's tests, the close after an open in the window coordinator's.
  - `[false]` `[reject]` A and C are never tested together — they meet in the answer of `askProjectsClose`, which the A tests show to be true after Cancel and the C tests start from.
  - `[false]` `[reject]` The manual step is not done — it is Ralph's; named as a residual risk.

## Design Notes

- **A, the held ask.** `LeaveSheetModel` gets one private record for the held close ask: its completer, phase, operations and whether Stop was pressed. `_ask` fills it when the shown ask is the Projects window's close (`!_coversSync`) and a `switchProject` ask has a running push or fetch, in any phase of the close sheet, so no state needs a rule of its own. The question shows on the same window (the Projects window): that is the sheet's place, it keeps Projects modal, and the "Open while …" question about a push shows there already. `_settle` answers the question, puts the close ask back without its entrance or exit and calls `_changed`, which leaves at once when the creation ended or turns to its failure. `projectsWindowGone` answers a held close with true (the window is gone), `dispose` answers both.
- **A, order.** The unsaved descriptions are asked before the leave sheet (window guards first), so row R3-7 follows from the same change.
- **B, where.** A map path → symbols in `ProjectSession`, filled by `_finish`'s listing branch, cleared when the path opens with an answer from the check. The check is one new `ProjectRepo` method that takes the symbols and answers those still offered by jj's rule; it compares spellings, so nothing has to build jj's symbols in `projects`. `_open` runs it only for a path with a kept offer, before `_switchTo`, whose `trackable` parameter then works as for a conversion.
- **C, when.** The controller keeps the listings it noted with warnings. A close that asked (`_closeRequested`) hands over those added while it waited; an open that asked (`_openEntry`, `_mayOpenAdded`, `_confirm`, through one helper around `askProjectsOpen`) hands them over once its project opened, so the toast lands in the project that is open then. A failed open, or a Cancel, hands over nothing. The places that end a creation share one helper, which also covers a window that is already gone. The session holds them as a list beside `openReport` (several can be pending, and an open's report must not replace them); `HomePageViewModel` takes them when a project is open.
- **C, the toast.** `ProjectOpenReport` gets an optional title, the notice's, in place of "Opened ‹name›"; `openReportToast` stays the only builder.

## Verification

**Commands** (repo root; paths relative to `app/`):

- `cargo make test-app test/features/projects` · `test/features/sync` · `test/features/home` · `test/features/window` · `test/app` · `test/architecture` · `test/conformance` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` -- expected: no findings
- `dart format --set-exit-if-changed` on the touched files in `app/` -- expected: nothing changed

**Manual checks (if no CLI):**

- The running app (Ralph): start a clone and a push, close Projects with "Wait and Close"; when the clone is done the app asks whether to switch, and Projects closes after the answer.

### Verification notes

Checks of the final state, 2026-12-13 (no gate, no coverage, as the gate rule says):

- `cargo make test-app test/features/projects`: 473 passed.
- `cargo make test-app test/features/sync`: 441 passed.
- `cargo make test-app test/features/home`: 171 passed.
- `cargo make test-app test/features/window`: 110 passed.
- `cargo make test-app test/app`: 201 passed.
- `cargo make test-app test/architecture`: 4 passed.
- `cargo make test-app test/conformance`: 73 passed.
- `cargo make --allow-private test-dart-analyze`: 0 findings (the first run had 16, all in this change; fixed).
- `dart format --set-exit-if-changed` on the 19 touched Dart files: nothing changed.
- `rg` finds no declaration or reader of `AppWindows.attached` in `app/lib` and `app/test`.
- Not done: the manual check in the running app (Ralph).

**Witnesses** (test: failure seen without the change)

A, `leave_sheet_model_test.dart`:

- "a switch takes the place of the Projects window's waiting close sheet, which comes back after the answer", "a quit takes over the close sheet that came back after a switch question", "a clone that failed under the switch question shows its failure in the close sheet that comes back", "the Projects window going under the switch question lets its close go; the question moves to the project window", "a project that goes under the switch question lets the switch go; the close sheet comes back", "dispose lets a switch and the close under it go": each `Expected: (null, null) Actual: (null, false)`, the switch refused at once. They fail in their shared set-up, so the failure shows the defect and not each later step.
- "the close sheet that comes back keeps its Stop: its stopped clone leaves whatever its end was": `Expected: false Actual: <true>`.

A, `projects_window_test.dart`, group "with a project open":

- "a clone / creation / conversion that is through while the window's close waits for it asks about the push in the close sheet's place; Cancel lists the new project and the window closes" (3 tests), "a listed project opened while the window's close waits for a clone asks about the push in the close sheet's place; after Cancel / Stop and Switch the close waits again until the clone is through" (2 tests), "a clone that fails while a switch asks over the waiting close shows its failure there after the answer": `Found 0 widgets with text "Switch while the push runs?"`.
- "Wait and Switch / Stop and Switch over the window's waiting close opens the clone, and the window closes without another press" (2 tests), "a push that fails while the switch waits over the window's close shows its failure there; Keep Open lists the clone and the window closes": `Found 0 widgets with type "ZsButton"` for the "Wait and Switch" or "Stop and Switch" button.

A, `unsaved_drafts_leave_test.dart`:

- "while the Projects window's close waits for a clone, its switch asks about the typed description and, after Discard, about the running push in the close sheet's place": `Found 0 widgets with text "Switch while the push runs?"`.

B (with `stillUntracked` answering its input and the session not using it):

- `project_repo_conformance_test.dart`, fake and real worker: "stillUntracked after close is refused": `Expected: throws RepoHandleClosedError`, nothing thrown. "a tracked bookmark of a conversion is no longer untracked": `Expected: ['main@origin'] Actual: ['main@origin', 'side@origin']`.
- `worker_project_repos_test.dart`, real worker: "a conversion's untracked bookmarks, opened later: those tracked or deleted meanwhile are no longer untracked, names jj quotes among them": `Expected: ['"kept#2"@"größe"', 'main@origin'] Actual: ['"fix#1"@origin', 'gone@origin', '"kept#2"@"größe"', 'main@origin']`.
- `project_session_test.dart`, for a conversion, an init and a clone: "… that is only listed keeps its untracked bookmarks for its first opening": `Expected: ['reading the untracked bookmarks failed: jj.io_error'] Actual: []`. "… that is only listed offers nothing once all its bookmarks are tracked": `Expected: null Actual: ProjectOpenReport` (seen with the session changed and the fake not yet filtering).
- `home_page_test.dart`: "a conversion that was only listed offers Track / Track all on its first opening, and nothing on the second" (2 tests): `Bad state: No element` where the toast is read.

C, `listed_project_toast_test.dart` (the first two bullets before the change; the others with their part of it taken back for one run):

- "a clone only listed while Projects waits to close shows its warnings in the project window's toast" and "… while another project waits to open by a double-click …": `Expected: ['Cloned repo · Failed to import refs.'] Actual: []`.
- "a clone / a conversion that ends as a listing after Projects went shows the same toast" (2 tests): no toast within 10 s, `Expected: true Actual: <false>`.
- "two projects only listed while Projects waits to close give two toasts; the conversion's offers no Track": `Expected: equals ['Cloned repo · …', 'Converted plain · …'] unordered Actual: []`.
- "… while another project waits to open by Add directory …" and "… by the offer to add the repository around a folder …": `Expected: ['Cloned repo · Failed to import refs.'] Actual: []`.
- "a listed project reported while no project is open shows its toast in the next one" (reports dropped without a project): `Expected: ['Cloned repo · Failed to import refs.'] Actual: []`.
- "a conversion only listed whose offer still leaves when Projects goes shows the same toast": no toast within 10 s, `Expected: true Actual: <false>`.

"a clone only listed while Projects stays open shows its notice there and no toast, also once Projects closes" and "… shows no toast when that open fails" guard what stays the same. Both fail when every warned listing is reported: `Expected: empty Actual: ['Cloned repo · Failed to import refs.']`.

D removes unused code and changes no behaviour. The window test now also registers a window once a registry is attached.

**After the review's patches** (the main session applied them, since the implementer could not be continued in the foreground)

- `cargo make test-app`: `test/features/projects` 476, `test/features/sync` 443, `test/features/home` 174, `test/features/window` 110, `test/app` 201, `test/architecture` 4, `test/conformance` 73, all passed. `cargo make --allow-private test-dart-analyze`: 0 findings. `dart format --set-exit-if-changed`: nothing changed.
- One run of `test/features/home` before the patches failed in "a change abandoned in the app takes its typed texts and the dot with it, and leaving asks nothing", while a second suite ran beside it. The same file alone and two full runs of the folder passed. The failing line was not kept; the test waits at most 15 s of real time.

Witnesses of the patches:

- `listed_project_toast_test.dart` "a clone only listed behind an added folder's offer shows its warnings in the project that opens" and "… while an added folder is checked that then gets an offer …", before the fix; "… while an added folder is checked that then opens …" with the count taken after the check: each `Expected: ['Cloned repo · Failed to import refs.'] Actual: []`.
- `leave_sheet_model_test.dart` "a switch takes the place of the Projects window's close sheet that is asking / failed, which comes back so", with the hold limited to a waiting sheet: `Expected: (LeaveKind.switchProject, LeavePhase.asking, null) Actual: (LeaveKind.close, LeavePhase.asking, false)`, for the second `LeavePhase.failed`.
- `project_session_test.dart` "… that opens at once drops the offer of an earlier one at its path that was only listed" (3 tests), without the removal: `Expected: null Actual: <Instance of 'ProjectOpenReport'>`.
- `worker_project_repos_test.dart` "a conversion's untracked bookmarks, opened later …" with the deleted bookmark that tracks one remote, without the target check: `Expected: ['"kept#2"@"größe"', 'main@origin'] Actual: [… , 'two@upstream']`.

## Auto Run Result

Status: built

**Summary:** A, B and C reproduced and are fixed; D is removed.

- A: the question about a running push or fetch takes the place of the Projects window's close sheet, and the close goes on after the answer.
- B: a conversion that was only listed keeps its track offer for its first opening in this run of the app, reduced to the bookmarks still untracked.
- C: when the Projects window closes while its notice about a listed project stands under a sheet, or is gone already, the project window shows jj's warnings under the notice's title.
- D: `AppWindows.attached` and its Completer are gone.

**Files changed:**

- `app/lib/src/features/sync/leave_sheet_model.dart` — holds the close ask under a switch question.
- `app/lib/src/features/projects/project_session.dart` — keeps the track offer per listed project; carries the reports of listed projects.
- `app/lib/src/features/projects/project_repos.dart`, `worker_project_repos.dart` — `ProjectRepo.stillUntracked`.
- `app/lib/src/features/projects/projects_window.dart` — hands the listings whose notice a sheet covered to the session.
- `app/lib/src/features/home/home_page_view_model.dart`, `open_report_toast.dart` — the toast of a listed project.
- `app/lib/src/features/window/app_windows.dart` — D.
- `app/test/…`, `app/widgetbook/demo_projects_window.dart` — tests, the new `listed_project_toast_test.dart`, the fake and the demo.
- `_bmad-output/implementation-artifacts/design_system/` — `ConfirmDialog.prompt.md`, `Toast.prompt.md`, `Window.prompt.md`, `readme.md`; not published.

**Review:** 30 findings. Patched entries: 1 medium (warnings lost behind another folder's offer), 7 low (four tests, three design texts). Deferred: 1 low (one notice slot). Rejected: 14, each with its reason in the Review Triage Log.

**Follow-up review:** not recommended; one medium entry was patched, with tests seen failing.

**Verification:** see Verification notes. The full gate and the coverage were not run, as the gate rule says.

**Residual risks:** the running app was not tried: how the sheet swap looks, and the ticket's "Verify" step, are Ralph's check. One home test failed once while two suites ran at the same time (see above).
