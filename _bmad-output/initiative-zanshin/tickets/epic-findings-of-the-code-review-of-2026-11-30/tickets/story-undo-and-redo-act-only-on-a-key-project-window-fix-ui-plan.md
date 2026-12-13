---
title: 'Undo and Redo act only on a key project window'
type: bugfix
ticket: '25'
created: '2026-12-13'
status: built
baseline_revision: '0a04afda03fac9206b9088d8bb9bc122d46434f7'
route: full
route_source: auto
risk: medium
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/project-context.md'
warnings: [oversized]
deferred:
  - summary: >-
      The design system's menu section does not say that the Change and Go items and View's graph items are grey while
      another window or none is key; since this story it says so for Undo and Redo only.
    evidence: |-
      The lines "View", "Change" and "Go" under "MENU BAR & SHORTCUTS" name no such condition, while
      `_MenuState.projectKey` in app_menu_model.dart has gated these items since Story 14.3. Text only, no code change:
      one sentence for all of them is enough.
    location: >-
      _bmad-output/implementation-artifacts/design_system/readme.md, "MENU BAR & SHORTCUTS"
    severity: low
    resolved: >-
      2026-12-13 — fixed (plan-14-25-closing-run, commit 54d9e1c6): one sentence in the menu section names the Change,
      Go and View items that are grey while the project window is not key.
---

<intent-contract>

## Intent

**Traces:** R3

**Problem:** With the Projects or Settings window key and no text field focused, Edit › Undo (⌘Z) and Redo (⇧⌘Z) run `jj undo` and `jj redo` on the open project. The user changes a repository they are not looking at.

**Approach:** Undo and Redo follow the key window, as the Change, Go and View items have since Story 14.3. While the project window is not key, they are grey and read plain "Undo" and "Redo". A focused text field still comes first, in any window.

## Boundaries & Constraints

**Always:**

- "Another window" means every window but the project window: Projects, Settings, Push, jj log Configurations and the confirmations.
- Do not change what Undo and Redo do while the project window is key, the toast's Undo, or the Undo Timeline.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.
- Edit files with Edit/Write only, never through Bash. No inline scripts (`python -c`, heredocs into an interpreter). Run every check in the foreground.

**Never:**

- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.
- Do not gate other items (Find, Reload and Zoom stay as they are). Do not edit git config, ticket files or anything published on claude.ai. Do not commit.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R3 (2) | Project window key, no text field focused | an own operation that can be undone, then redone | "Undo ‹action›" / "Redo ‹action›" on; ⌘Z undoes, ⇧⌘Z redoes | as today |
| R3 (3, 5, 6) | Another window key, no text field focused | Projects, Settings, Push, Configurations and a confirmation, each in turn; ⌘Z and ⇧⌘Z, with an undoable operation and with a redoable one | both items off, titles "Undo" and "Redo"; no operation written | none |
| R3 (4, 5, 6) | No window of Zanshin key | the key window's view loses focus; also a graph bound before any focus event | both items off, plain titles; no operation written | none |
| R3 (6) | Real repository, Projects key | ⌘Z and ⇧⌘Z | the repository's op log is unchanged | none |
| R3 (7) | A text field focused in Projects, Projects key | typed text, ⌘Z, then ⇧⌘Z | the text edit is undone, then redone; no operation written | none |

</intent-contract>

## Code Map

- `app/lib/src/app/menu/app_menu_model.dart` -- the only production file.
  - `_menuState()` (line 598) fills `_MenuState`; `undoable` / `redoable` (lines 624–625) ignore the key window although `projectKey: key == mainWindowKey` (line 616) is computed there. Gate both here: with `null`, `_undoRedoGroup` (line 273) already shows the plain title and a null `onSelected`, and its text-field branch comes first and reads neither.
  - The class doc comment (lines 42–60, "Text first" and "Project window items") and the doc comments of `_MenuState.projectKey`, `undoable` and `redoable` (lines 871–897) describe the old rule.
  - No other code binds ⌘Z / ⇧⌘Z; `undoLast` / `redoLast` are also called by `graph_toasts.dart` and `undo_timeline_rail_item.dart`, which must not change.
- `app/test/app/menu/app_menu_model_test.dart` -- the menu tests and their `_Rig` (line 1325).
  - `focus(key)` makes a window key through `ActiveWindowTracker.didChangeViewFocus`; a `ViewFocusState.unfocused` event for the key view leaves no key window. `bindGraph` focuses the project window; `_GraphActions.ran` records the verbs. `item` / `enabled` / `select` find an item by its label. `_content` gives a window a text field from `field` / `text`; only the project window has one now.
  - Line 1076 shows how a further window opens (`windows.openOrActivate(key:, title:, builder:, dialog:)`) and is destroyed in a teardown. Keys and specs: `settingsWindowKey` / `settingsWindowSpec`, `pushWindowKey` / `pushWindowSpec`, `revsetConfigsWindowKey` / `revsetConfigsWindowSpec` and `confirmWindowSpec` in `app_windows.dart`; a confirmation's key is `confirm-1` (`sheet_windows.dart`).
  - Line 575 is the sibling test for the Change, Go and View items; line 976 the text-field test.
- `app/test/features/graph/graph_real_repo_test.dart` lines 50–128 -- the pattern for a `testWidgets` on the real worker: `startTestWorker()`, `initRepo(path, backend: 0)`, `WorkerProjectRepos(worker).open(path)`, `RepoGraphSource(repo)`, `RepoGraphActions(repo)`, every worker call in `tester.runAsync`, `_settle`, and the teardown order. `repo.handle.opLog()` reads the op log.
- `_bmad-output/implementation-artifacts/design_system/readme.md` -- line 318 (Edit menu) and the dated Sync entries (last one line 139).
- `_bmad-output/implementation-artifacts/design_system/components/overlays/Toast.prompt.md` -- line 24, "Undo, three places".

## Tasks & Acceptance

**Execution:**
- [x] `app/test/app/menu/app_menu_model_test.dart` -- first, add the tests for the matrix and run them red. Press a shortcut as AppKit does: find the item by its `shortcut` and run it only when `onSelected` is not null. (a) one test over the five other windows and no key window, with "Undo ‹action›" / "Redo ‹action›" on again once the project window is key; (b) one test over a real worker whose op log is read before and after; it must also show that ⌘Z does undo there with the project window key, so that it cannot pass on a menu that never acts; (c) one test that types into a text field in the Projects window and reads its text after ⌘Z and ⇧⌘Z -- the tests record the defect and the fix.
- [x] `app/lib/src/app/menu/app_menu_model.dart` -- set `undoable` and `redoable` only while the project window is key; correct the doc comments named above -- one gate where the menu state is read, so title, enabled state and shortcut agree.
- [x] `_bmad-output/implementation-artifacts/design_system/readme.md` -- say in the Edit menu line that Undo and Redo are greyed, with plain titles, while another window or none is key, except in a text field; add a dated Sync entry in the style of its neighbours -- the design system states the rule.
- [x] `_bmad-output/implementation-artifacts/design_system/components/overlays/Toast.prompt.md` -- add to ⌘Z in "Undo, three places" that it acts only while the project window is key -- same reason.
- [x] This plan, `## Verification` -- record under "Witnesses" each red test with its assertion line, and under "Checks run" every command with its outcome.

**Acceptance Criteria:**
- R3: WHEN the key window changes between the project window and another window, the menu bar shall offer Undo and Redo again without any other event.
- R3: The existing menu tests shall pass unchanged, except for rig helpers the new tests extend.

## Implementation Notes

- One gate in `_menuState()`: `undoable` and `redoable` are null unless the project window is key. `_undoRedoGroup` needed no change: null already gives the plain title and a grey item, and its text-field branch comes first.
- The test rig now sends window focus through the test platform dispatcher, so Flutter moves the keyboard focus as in the app. No existing expectation changed.

## Plan Change Log

## Review Triage Log

### 2026-12-13 — Review pass
- verdicts: 18 findings — high 0, medium 0, low 12, false 6, maybe-false 0
- findings:
  - `[low]` `[patch]` (blind) The `projectKey` doc says no shortcut pressed in another window changes the repository or the graph — Reload (⌘R) stays on there and reads again. Fixed: the claim names only the items it covers.
  - `[low]` `[reject]` (blind) The key window is read when the menu is built, not when the item fires — the old handler lives for a microtask and one frame after a key-window change, too short to press ⌘Z in. A check in the handler would be a new guard, and Change and Go have the same shape.
  - `[false]` `[reject]` (blind) Text focus could stay in a project-window field while another window or none is key — Flutter's `_ViewState.didChangeViewFocus` moves the focus to the view that became key and parks it on the root scope when a view stops being key. The extended text-field test now shows it.
  - `[low]` `[patch]` (blind) The rig tells only the tracker about a key window, so Flutter's focus does not move as in the app — Fixed: the rig sends the event through the test platform dispatcher, and the text-field test covers Settings key and no window key.
  - `[low]` `[reject]` (blind) The real-repository test closes its worker only at its end — a leak only after a failed run, in a test process that ends then. It is the form of the other real-worker widget tests; the order of the model, repository and worker makes teardowns more than a direct fix.
  - `[false]` `[reject]` (blind) The menu test file now needs the pinned environment; move or drop the real-worker test — project-context.md names `cargo make test-app` as the way to run app tests, and the story asks for a menu test over a real worker.
  - `[low]` `[reject]` (blind) `_settle` fails without a reason — the stack trace names the step, and the sibling helpers have the same form.
  - `[low]` `[defer]` (blind) The design system's View, Change and Go lines do not say that these items are grey while another window is key — true since Story 14.3, not caused by this change.
  - `[low]` `[patch]` (blind) `Toast.prompt.md` gives the key-window condition for ⌘Z only — Fixed for ⇧⌘Z. The text-field rule stays out: the bullet is about operations, and the menu bar section states it.
  - `[low]` `[patch]` (blind) `canUndo` also gates Redo, and two comments leave out the new condition or the text-field exception — Fixed: name and comments.
  - `[low]` `[reject]` (edge) A press after the key window changed and before the next frame runs the old handler — same claim as the second row, same reason.
  - `[low]` `[reject]` (edge) Worker, repository and folder leak when the real-repository test fails — same claim as the fifth row, same reason.
  - `[false]` `[reject]` (intent) The diff holds no plan and no record of a red run — the plan was left out of the reviewed diff on purpose; "Witnesses" below holds the record.
  - `[false]` `[reject]` (intent) The op log is read for Projects only, the other windows are checked through the recorded actions — the gate is one comparison with the project window's key, and an action that never starts writes no operation. The story asks for the real worker with Projects key.
  - `[low]` `[reject]` (intent) The shortcut and the native menu are simulated — a test cannot press the native menu bar; the story allows the menu test over a real worker, and the manual check stays with Ralph.
  - `[low]` `[patch]` (intent) The key window is simulated on the tracker, so a field's focus and the key window are never tested together — same cause as the fourth row, fixed there.
  - `[false]` `[reject]` (intent) Before the first focus event the items are grey although windows count as active — no window is key then, so requirement 4 applies; Change and Go do the same.
  - `[false]` `[reject]` (intent) A click on a project row might leave the focus in the search field, and Undo would then be on for the text — a click focuses its row (`projects_window_test.dart`, "a click focuses its row and the keys continue from there").

## Verification

**Commands:**
- `cargo make test-app test/app/menu/app_menu_model_test.dart` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `dart format --output=none --set-exit-if-changed app/lib/src/app/menu app/test/app/menu` -- expected: no file changed

**Manual checks (if no CLI):**
- The running app is not driven: ⌘Z reaches the native menu bar, which Marionette cannot press. The real-worker menu test stands in for it, as the story allows. For Ralph: open Projects over a project whose last operation can be undone and click a project row; Edit › Undo is grey, and ⌘Z changes nothing in the graph.

**Witnesses** (all in `app/test/app/menu/app_menu_model_test.dart`):

- "Undo and Redo act only while the project window is key; with another window or none key they are grey and plain" -- red before the change at `expect(rig.graphActions!.ran, hasLength(ran))`: expected length 1, actual `[GraphAbandon, GraphUndo]`, "no operation: no focus event yet". That run stopped at the first case, so the windows were shown red separately: with the gate loosened to "some window is key", the same line failed with "no operation: projects is key". The test stops at its first failure, so Settings, Push, Configurations and the confirmation were not seen red one by one.
- "a real repository: ⌘Z and ⇧⌘Z with Projects key leave the op log as it is; with the project window key they undo and redo" -- red before the change at `expect(afterKeysInProjects, described)`: the op log had two new operations, "nothing to undo from Projects".
- "a text field in Projects, Projects key: ⌘Z and ⇧⌘Z undo and redo the typed text, not the operation" -- its first part (Projects key) passes before the change too: it guards behaviour that was right and must stay. Seen failing with the text field gated on the project window as well: at `expect(undone, 'abc')`, expected `'abc'`, actual `'abc typed'`. Its second part (Settings, then no window key, then Projects again) was added after the review and seen red with the gate taken back: at `expect(rig.undoRedo, _plainAndGrey)`, Undo was on, "Settings is key".

After the review the rig sends window focus through the test platform dispatcher, so the keyboard focus moves as in the app. With the gate taken back, the first two tests failed there at the same lines as before.

These temporary changes were taken back; all checks below ran on the final state, after the review's corrections.

**Checks run:**

- `cargo make test-app test/app/menu/app_menu_model_test.dart` -- pass, 38 tests
- `cargo make --allow-private test-dart-analyze` -- 0 findings (a first run had 4, style only; fixed)
- `dart format --output=none --set-exit-if-changed app/lib/src/app/menu app/test/app/menu` -- 0 files changed
- `cargo make test-app test/app test/architecture test/l10n test/test_worker_guard_test.dart test/features/graph/graph_toasts_test.dart test/features/undo_timeline` -- pass, 402 tests
- Not run: the full gate (gate rule) and the running app (see Manual checks).

## Auto Run Result

Status: built

Edit › Undo (⌘Z) and Redo (⇧⌘Z) act on an operation only while the project window is key. While another window or none is key, both are grey and read "Undo" and "Redo". A focused text field still comes first, in any window.

**Files changed:**
- `app/lib/src/app/menu/app_menu_model.dart` -- the gate in `_menuState()`, and the comments that describe it
- `app/test/app/menu/app_menu_model_test.dart` -- three tests: every other window and no window key, a real repository's op log, a text field in Projects; the rig sends window focus the way the engine does
- `_bmad-output/implementation-artifacts/design_system/readme.md` -- the Edit menu line and a dated Sync entry
- `_bmad-output/implementation-artifacts/design_system/components/overlays/Toast.prompt.md` -- the condition in "Undo, three places"

**Review:** 18 findings from four reviewers.
- Patched: 5 findings (4 entries, all low) -- two comments and a local name that said too much or too little, ⇧⌘Z's condition in `Toast.prompt.md`, and the rig's window focus with a longer text-field test.
- Deferred: 1 (low) -- the design system names the key-window rule for Undo and Redo only.
- Rejected: 12; the triage log gives each reason. Six are false. Six are low: a press within one frame after the key window changed (reported twice), clean-up after a failed real-worker test (twice), a wait helper without a message, and the simulated key press.

**Follow-up review:** not recommended. Patched entries: high 0, medium 0, low 4.

**Verification:** the menu tests, the neighbouring app tests (402 in all), the analyze step and the format check pass on the final state; see "Checks run".

**Residual risks:**
- ⌘Z was not pressed in the running app's native menu bar. The manual check above is Ralph's.
- The change to `design_system/` is in the repo only; publishing it is Ralph's, after the loop.
