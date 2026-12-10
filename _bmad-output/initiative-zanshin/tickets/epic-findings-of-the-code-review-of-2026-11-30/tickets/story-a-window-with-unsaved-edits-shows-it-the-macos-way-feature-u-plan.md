---
title: 'A window with unsaved edits shows it the macOS way'
type: feature
ticket: '78'
created: '2026-12-10'
status: built
baseline_revision: 'aab35adc5e8b0aa00d56d82d581933394096d7df'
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
warnings: [oversized]
deferred:
  - summary: >-
      App check not done: nobody has seen the dot in Settings' close button or the Window-menu mark in the running app, before (requirement 1) or after the change.
    evidence: |-
      First attempt (implementer): the debug build with a scratch home reached the Projects window; the first computer-use click came back "user interrupt" and the check stopped. Second attempt (orchestrator): Marionette connected, the Settings… tap opened no window, and computer use answered that the screen is locked. The runner XCTest shows `isDocumentEdited` set and cleared on a restored window; whether AppKit draws the dot under the secondary chrome (transparent, hidden-title titlebar, full-size content) and marks the Window menu entry is unverified. Settle: build the app, start it with `run_app.sh`'s scratch environment (not `flutter run` with CFFIXED_USER_HOME, which moves the pub cache), open Settings › Edit…, type, bring the project window to the front, capture the Settings window and list the Window menu; Save; repeat on the baseline build for requirement 1.
    location: >-
      app/macos/Runner/WindowFrameStore.swift handleEdited; app/lib/src/features/window/app_windows.dart markRememberedWindowEdited
    severity: medium (unverified)
  - summary: >-
      Question for Ralph: the project window now shows the edited dot for the inspector's describe and composer drafts, but closing the project, switching or quitting still drops them without asking (pre-existing); should they ask, and should drafts of changes that are gone be dropped?
    evidence: |-
      Requirement 5 asks for the sign on every window whose edits can be lost, and the story's boundary forbids changing what closing or quitting does, so this run only shows the sign. On macOS the dot usually means closing will ask. A draft kept for a change that was later abandoned can no longer be selected, so the dot stays until the project closes. Recommendation: let the close and quit questions also name kept inspector drafts (a story of its own), and drop drafts of changes no longer in the repository on reload.
    location: >-
      app/lib/src/features/graph/graph_inspector.dart _drafts / _composerDrafts; app/lib/src/features/home/project_scope.dart
    severity: low
---

<intent-contract>

## Intent

**Traces:** R3

**Problem:** A window that holds unsaved edits (Settings' config file page, the jj log Configurations draft) gives no sign of it once another window covers it: the runner sets `NSWindow.isDocumentEdited` nowhere (`rg isDocumentEdited app/macos` finds nothing), so the close button never shows the dot and the Window menu never marks the window. The user learns of the edits only when quitting asks.

**Approach:** One app-wide call, `AppWindows.setEdited(key, edited:)`, keeps which windows hold unsaved edits and tells the runner over `zanshin/window_frames` (`edited`), which sets `isDocumentEdited` on that NSWindow; AppKit then draws the close button's dot and the Window menu's mark itself. Every window whose edits can be lost reports its state through it.

## Boundaries & Constraints

**Always:**
- R3. Saving, discarding, reverting and quitting do what they do today; only the sign is new.
- Windows found whose edits can be lost (requirement 5): the Settings window (config file page draft); the jj log Configurations window (its draft); the project window (the inspector's describe-form and composer drafts, kept per change for the session and dropped silently on project close, switch or quit). Not edits (each is the input of one command that Cancel drops by design, or is written at once): the project window's name and move sheets, the graph search and rail filter fields, the file masks popover, Settings' fields (written on submit, flushed on close) and its add-remote form, the Push window's rename field, the Projects window's clone and new-project forms and group rename. The plan's Auto Run Result repeats this list.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.
- No sign for a window that is only open; no change to the questions on quit (Story 14.77) or to which windows ask.
- No custom-drawn dot: AppKit's `isDocumentEdited` only.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R3-a | First edit | type into the config file editor / the Configurations name or a rule / a describe or composer field | that window's edited state set (`AppWindows.isEdited`), runner gets `edited: true` once | none |
| R3-b | Save | Settings Save or ⌘S; Configurations Apply or OK; describe Save / composer run that writes | edited state cleared | a refused save keeps it set |
| R3-c | Discard / revert | Settings Revert, Discard sheet, page left; Configurations Discard; typing back to the saved text; inspector Load new | edited state cleared | none |
| R3-d | Window or project gone | Settings / Configurations window closes; project closes or switches | key forgotten; a reopened window starts clean | runner never dereferences a closed window |
| R3-e | Runner refuses or is absent | `edited` throws (`MissingPluginException`, bad args) | logged as a warning; the Dart state still follows | no rethrow |

</intent-contract>

## Code Map

- `app/macos/Runner/WindowFrameStore.swift` -- `handle(_:result:)` switch: add `edited` (args `window` Int handle, `edited` Bool; strict, else `bad-args`); find the window with `placement(of:)` (by address, never dereferenced) and set `window.isDocumentEdited`; an unknown handle answers nil.
- `app/macos/RunnerTests/RunnerTests.swift` -- `FakeMessenger`, `call(messenger, …)`, `plainWindow()`, `restore(...)` helpers; add XCTests beside `testOrderAnswersTheWindowHandlesFrontFirst`.
- `app/lib/src/features/window/remembered_window_controller.dart` -- `sendFollow` / `sendOrder` pattern: add `sendEdited({required int window, required bool edited})` on `windowFramesChannel`.
- `app/lib/src/features/window/app_windows.dart` -- `AppWindows`: seams `placeButtons`, `followDialog`, `stackWindows` (constructor defaults + typedef + real function using `_handleOf`); add seam `markEdited` (real: `markRememberedWindowEdited`, no-op without a native handle), `setEdited(String key, {required bool edited})`, `isEdited(String key)`; forget the key in `unregister`.
- `app/lib/src/features/settings/settings_window.dart` -- `_TabContent.build` passes `onEditing: (editing) => state.editing = editing` to the config page; `window` there is the `SettingsWindow` widget (`windows`, `windowKey`). The page's `editing` notifier (`settings_config_file_page.dart` `_changed`, `dispose` sets false) already follows save, revert, reload and discard.
- `app/lib/src/features/graph/revset_configs/revset_configs_window.dart` -- `RevsetConfigsWindowController._draftChanged` already tracks `draft.dirty` transitions for the close guard; report the same transitions.
- `app/lib/src/features/graph/graph_inspector.dart` -- `InspectorViewModel`: `_drafts` / `_composerDrafts` maps (each `(draft, base)`), mutated in `updateDraft` (no notify), `updateComposerDraft`, `loadNewDescription`, `loadNewComposerDescription`, `save`, `runComposer`, `_keptDraft`; `_notify()`; `draftFrom(base)` is the untouched prefill.
- `app/lib/src/features/home/project_scope.dart` -- `ProjectScope` constructor/`dispose` wire per-project objects; AppWindows is reachable from the project subcomponent (BootModule). Regenerate inject code (`dart run build_runner build -d` in `app/`) when its constructor changes; `app/test/helpers/test_component.dart` exposes `windows`.
- Tests: `app/test/features/settings/settings_config_file_page_test.dart` (`SettingsRig`: `openConfig`, `edit`, `tap('settings-config-save' / 'settings-config-revert')`, `rig.windows`), `app/test/features/graph/revset_configs/revset_configs_window_test.dart`, `app/test/features/graph/graph_inspector_test.dart` (describe-form Save tests ~2113), `app/test/features/home/project_graph_host_test.dart`, `app/test/features/window/app_windows_test.dart`, `app/test/features/window/remembered_window_args_test.dart`.

## Tasks & Acceptance

**Execution:**
- [x] Reproduce (requirement 1) -- record under Implementation Notes what the baseline shows: by code (`rg -n isDocumentEdited app/macos` is empty) and, when the app check runs, on the baseline build (Settings › Edit…, type, project window in front: no dot in Settings' close button, no mark in the Window menu).
- [x] `app/macos/Runner/WindowFrameStore.swift` + `RunnerTests.swift` -- XCTest first: after `restore`, `edited` true sets `isDocumentEdited`, false clears it; bad args answer `bad-args`; a handle the store does not hold answers nil and touches nothing. Then the handler.
- [x] `remembered_window_controller.dart`, `app_windows.dart` + `app_windows_test.dart` / `remembered_window_args_test.dart` -- tests first: `setEdited` on an open window calls `markEdited` once per change (no repeat for the same value), `isEdited` follows, a closed window's key is forgotten, a throwing marker is logged and the state still follows; `sendEdited` sends `edited` with `{window, edited}`. Then the code.
- [x] `settings_window.dart` + `settings_config_file_page_test.dart` -- widget test first: type into the editor → `rig.windows.isEdited(settingsWindowKey)` true; Save → false; edit, Revert → false; edit, type back the saved text → false; edit, leave the page with Discard → false. Then report `editing` through `window.windows.setEdited(window.windowKey, edited: editing)` beside `state.editing`.
- [x] `revset_configs_window.dart` + `revset_configs_window_test.dart` -- widget test first: an edit in the name field sets the window's edited state; Apply clears it; an edit then Cancel › Discard clears it. Then report in `_draftChanged`.
- [x] `graph_inspector.dart`, `project_scope.dart` (+ regenerated inject code) + `graph_inspector_test.dart` / `project_graph_host_test.dart` -- tests first: typing in the describe form's summary marks the inspector as holding unsaved drafts (a `ValueListenable<bool>`), Save that writes clears it, typing back the description clears it, Load new clears it; same for a composer field and a composer run; a refused save keeps it. Wiring test: the open project's drafts set `windows.isEdited(mainWindowKey)`, closing the project clears it. Then the code: the inspector's flag is true while any kept describe or composer draft differs from `draftFrom(base)`.

**Acceptance Criteria:**
- R3: WHEN a window from the list in Boundaries gets its first unsaved edit, the system shall set that NSWindow's `isDocumentEdited`, so its close button shows the dot and the Window menu marks it.
- R3: WHEN its edits are saved, discarded or reverted, the system shall clear `isDocumentEdited`.
- R3: WHILE the window has no unsaved edits, the system shall leave `isDocumentEdited` false.
- R3: The running app shall show the dot on the Settings window's close button and the Window menu mark after an unsaved edit with the project window in front, and neither after Save (window capture and the Window menu read through computer use; Marionette cannot see either).

## Implementation Notes

- Reproduce: at the baseline `rg -n isDocumentEdited app/macos` finds nothing (exit 1), so no window ever gets the close-button dot or the Window-menu mark. The baseline build was not run in the app.
- `AppWindows.setEdited` records the state for any key and calls the marker only while the window is open. The plan asked for open windows only, but the Settings and Configurations widget tests pump the window content without opening it through `AppWindows`. A closed window's key is still forgotten in `unregister`, so a reopened window starts clean.
- Windows whose edits can be lost, as in Boundaries: Settings (the config file page draft), jj log Configurations (its draft) and the project window (the inspector's describe-form and composer drafts). The name and move sheets, the search and filter fields, the file masks popover, the Settings fields and add-remote form, the Push rename field, and the Projects clone, new-project and group-rename forms are not edits and report nothing.
- The project window reports through `ProjectScope`: it listens to `InspectorViewModel.unsavedDrafts` and calls `setEdited(mainWindowKey, edited: false)` in `dispose`, which covers a project close, a switch and a quit. The inject code was regenerated (`lib/main.inject.dart`, `test/helpers/test_component.inject.dart`).

## Plan Change Log

## Review Triage Log

### 2026-12-10 — Review pass
- verdicts: 22 findings — high 0, medium 0, low 13, false 5, maybe-false 4
- findings:
  - `[maybe-false]` `[defer]` (blind) The running-app acceptance criterion (dot and Window-menu mark seen on screen) is unmet; the secondary chrome's transparent, hidden-title titlebar may or may not draw the dot — medium (unverified); settle with the app check in `deferred:`.
  - `[low]` `[reject]` (blind) `setEdited` keeps state for a window that is not open and never pushes it to a window opened later; a key never opened stays — in the app every reporter runs inside its open window (the Settings and Configurations controllers live in their window's content, `ProjectScope` only while the project window is open), so the order does not occur; a push at creation adds a branch for a test-only path.
  - `[low]` `[patch]` (blind) Doc comments of `isEdited`, `_edited`, `setEdited` say "open window" — reworded to what the code does (implementer).
  - `[low]` `[reject]` (blind) The plan hides its deviation (empty Plan Change Log) — a plan-file finding naming no code defect; the deviation is recorded in Implementation Notes.
  - `[low]` `[reject]` (blind) `_draftsChanged` runs during build through `_keptDraft` — the value can change there only when a stale emptied draft is dropped; no widget listens to `unsavedDrafts`, and the listener only sends a channel message; deferring it adds machinery for no current harm.
  - `[false]` `[defer]` (blind) The project window shows the dot but closing it does not ask — not a defect of this change: requirement 5 asks for the sign on every window whose edits can be lost, and the boundary forbids changing what closing or quitting does. The silent drop of inspector drafts is pre-existing; recorded in `deferred:` as a question for Ralph.
  - `[low]` `[patch]` (blind) No test shows that a draft of a change no longer selected keeps the flag — added `a draft of a change no longer selected still counts as unsaved` (implementer; seen red with the flag narrowed to the selected key). Its second half (a draft of an abandoned change keeps the dot until the project closes) is real but low and rare; the draft is truly unsaved and lost on close, and pruning needs a pass over the graph — noted in the `deferred:` question.
  - `[low]` `[reject]` (blind) Settings test misses a refused save, a disk reload and window close — all go through the page's `editing` notifier the test already drives; a refused save leaves `dirty` unchanged; reopen-clean is tested in `app_windows_test`.
  - `[low]` `[reject]` (blind) Configurations test misses rule edits, OK, and Discard from the close guard — each changes the draft and goes through the one `_draftChanged` call the test witnesses.
  - `[maybe-false]` `[defer]` (blind) Only the negative path of `markRememberedWindowEdited` is tested — no Dart test can build a native controller; grouped with the app check in `deferred:`.
  - `[low]` `[patch]` (blind) The warning reads "as edited failed" also when clearing — message now names the value (implementer).
  - `[false]` `[reject]` (blind) Swift handler not strictly typed (NSNumber bridging) — the Dart codec sends a bool and an int as written in `sendEdited`, as for `placeButtons`; no caller sends other types.
  - `[low]` `[reject]` (edge) Edited draft kept for an abandoned change keeps the dot until project close — same as the blind row above; rare, the draft is truly lost on close, a fix needs pruning by graph reload; in the `deferred:` question.
  - `[low]` `[reject]` (edge) `setEdited(true)` before the window opens is never sent and dedupe blocks later reports — same as the blind `setEdited` row: the order does not occur in the app.
  - `[low]` `[patch]` (verification-gap) No test for a draft of a change no longer selected — same fix as the blind row (one test added).
  - `[maybe-false]` `[defer]` (verification-gap) The Dart-to-runner link is witnessed only by the app check, which did not run — medium (unverified); `deferred:` app check.
  - `[maybe-false]` `[defer]` (intent) Requirement 1's baseline was recorded from code only, not seen in the app — settle with the baseline build in the deferred app check.
  - `[low]` `[defer]` (intent) Requirement 2's visible signs (dot, menu mark) are exercised by no test or check — grouped with the app check in `deferred:`.
  - `[low]` `[reject]` (intent) Settings and Configurations tests read `AppWindows.isEdited`, Dart bookkeeping — the widget tests type into the control and read what the window reports; the native step is the runner XCTest plus the app check; doc comments fixed by the patch above.
  - `[false]` `[reject]` (intent) It is not shown that the real windows are placements the runner finds — every window is made by `createRememberedWindow`, whose two controllers both send `restore`, which registers the placement (`WindowFrameStore.restore`, `placements[id]`).
  - `[false]` `[reject]` (intent) Scope reading D (the project window too) goes past the two named windows — requirement 5 asks for every other window whose edits can be lost and the plan names each; the question whether closing should then ask is in `deferred:`.
  - `[false]` `[reject]` (intent) A report before the window opens is never sent — the same order the blind row shows does not occur in the app.

## Design Notes

- One central call instead of per-window channel code: AppKit already draws both signs from `isDocumentEdited`, so the runner change is one setter.
- `AppWindows` keeps the edited keys itself so a repeated report sends nothing and so widget tests, whose fake controllers have no NSWindow, read `isEdited`. The marker seam stands in for the runner and does what it does: records the window and the value, nothing else.
- Settings reports the config page's own `editing` notifier rather than `SettingsWindowState.editing` (a plain field the state resets without notifying): the page's notifier already changes on every edit, save, revert, reload and dispose.
- The inspector flag compares each kept draft with its base, not with the current description, so drafts of changes no longer selected count too.

## Verification

**Commands:**
- `cargo make --allow-private test-runner` (the gate's XCTest step, with its own test home) -- expected: all RunnerTests pass.
- `cargo make test-app test/features/window test/features/settings test/features/graph/revset_configs test/features/graph/graph_inspector_test.dart test/features/home` -- expected: all pass.
- `cargo make --allow-private test-dart-analyze` -- expected: 0 findings.
- `dart format --set-exit-if-changed app` -- expected: unchanged.

**Manual checks:**
- Running app (`cargo make build`, then `flutter run -d macos` in `app/`): open Settings › Edit…, type, click the project window; computer-use window capture of the Settings window shows the dot in its close button; the Window menu (computer use `app_menu`) marks Settings; Save — both go.

**Checks run (2026-12-10):**
- `cargo make --allow-private test-runner`: all 34 RunnerTests passed, `testEditedMarksAndClearsTheWindowsDocumentEditedState` among them.
- `cargo make test-app test/features/window test/features/settings test/features/graph/revset_configs test/features/graph/graph_inspector_test.dart test/features/home`: 731 passed. After the lint fixes, `test/features/window` and `project_graph_host_test.dart` were run again (119 passed), and so were `test/l10n` and `test/architecture` (11 passed).
- `cargo make --allow-private test-dart-analyze`: 0 findings.
- `dart format --set-exit-if-changed app`: 0 changed.
- Manual app check: NOT done. The debug build was started with a scratch home and jj config and reached the Projects window. The user interrupted the first click into the app, so the check stopped there and the app was shut down. Neither the dot nor the Window-menu mark was seen in the running app.
- Second app-check attempt (orchestrator, after review): the same build with `run_app.sh`, Marionette connected; the Projects window's Settings… tap opened no window, and computer use answered that the screen is locked (window-level actions need it unlocked). App stopped, nothing changed on disk outside the scratch home. Deferred (see `deferred:`).
- After the review fixes (orchestrator): `dart format --set-exit-if-changed app` unchanged; `cargo make --allow-private test-dart-analyze` 0 findings; `cargo make test-app test/features/window test/features/settings test/features/graph/revset_configs test/features/graph/graph_inspector_test.dart test/features/home` 732 passed; `cargo make --allow-private test-runner` 34 passed (run before the review fixes, which touched no Swift).

**Witnesses:**
- `RunnerTests.testEditedMarksAndClearsTheWindowsDocumentEditedState`: red before the handler. `XCTAssertTrue(window.isDocumentEdited, "edited true marks the window")` failed, as did the three `bad-args` assertions, because the store answered `edited` with not-implemented.
- `remembered_window_args_test.dart` › `edited sends the window handle and whether it holds unsaved edits`: red with `sendEdited` taken back. `Expected: ['edited', 'edited'] Actual: []`.
- `app_windows_test.dart` › `unsaved edits` › `setEdited marks the open window once per change, and isEdited follows`, `a failing marker is logged as a warning and the edited state still follows` and `a closed window forgets its edits and opens again clean; …`: red with `setEdited` taken back (`Expected: true Actual: <false>`, lines 443, 480, 467). With only the forget-on-close taken back, the last one failed at line 462: `Expected: false Actual: <true>`.
- `settings_config_file_page_test.dart` › `the window shows unsaved edits from the first edit until Save, Revert, the saved text or Discard`: red before the wiring, at the first-edit assertion (line 542, `Expected: true Actual: <false>`).
- `revset_configs_window_test.dart` › `the window shows unsaved edits from an edit of the name until Apply, and until Cancel › Discard`: red before the wiring (line 567, `Expected: true Actual: <false>`).
- `graph_inspector_test.dart` › `unsaved drafts` (4 tests: describe form, refused Save + Load new, composer, refused composer run + Load new): red with `unsavedDrafts` never set (lines 2628, 2649, 2664, 2682, `Expected: true Actual: <false>`).
- `graph_inspector_test.dart` › `unsaved drafts` › `a draft of a change no longer selected still counts as unsaved` (added after review): red with `_draftsChanged` narrowed to the selected key's entries. It failed at line 2659, `Expected: true Actual: <false>`, after an edit of the newly selected change was typed back.
- `project_graph_host_test.dart` › `the open project's unsaved drafts mark the project window until the project closes`: red before the `ProjectScope` wiring (line 467, `Expected: true Actual: <false>`).
- The test that the real marker sends nothing for a non-remembered controller is a guard: it passes with or without the change.

## Auto Run Result

Status: built

**Summary.** A window that holds unsaved edits now sets its NSWindow's `isDocumentEdited`, which is what makes AppKit draw the dot in the close button and mark the window in the Window menu. `AppWindows.setEdited(key, edited:)` keeps the state per key and tells the runner (`zanshin/window_frames` › `edited`) while the window is open; the runner sets the flag on the placement it finds by address. Reporters: the Settings window (the config file page's `editing`), the jj log Configurations window (`draft.dirty`), and the project window (the inspector's describe and composer drafts, cleared when the project closes, switches or quits).

**Windows found (requirement 5).** Edits that can be lost: Settings' config file page, the Configurations draft, the project window's inspector describe and composer drafts. Not edits (input of one command that Cancel drops by design, or written at once): the project window's name and move sheets, the graph search and rail filter fields, the file masks popover, Settings' fields and add-remote form, the Push window's rename field, the Projects window's clone, new-project and group-rename forms. The squash form's description is such a one-command input too.

**Reproduction (requirement 1).** By code: at the baseline `rg -n isDocumentEdited app/macos` finds nothing, so no window could show the dot or the mark. Not seen in the running app (deferred).

**Files changed.**
- `app/macos/Runner/WindowFrameStore.swift` — `edited` method: strict arguments, sets `isDocumentEdited` on a held placement.
- `app/macos/RunnerTests/RunnerTests.swift` — XCTest for set, clear, bad arguments, unknown handle.
- `app/lib/src/features/window/remembered_window_controller.dart` — `sendEdited`.
- `app/lib/src/features/window/app_windows.dart` — `setEdited`, `isEdited`, the `markEdited` seam and its real marker; the key is forgotten when its window closes.
- `app/lib/src/features/settings/settings_window.dart` — the config page's `editing` reported.
- `app/lib/src/features/graph/revset_configs/revset_configs_window.dart` — the draft's dirty state reported.
- `app/lib/src/features/graph/graph_inspector.dart` — `unsavedDrafts` flag over all kept drafts.
- `app/lib/src/features/home/project_scope.dart` — forwards the flag for the project window, clears it on dispose.
- `app/lib/main.inject.dart`, `app/test/helpers/test_component.inject.dart` — regenerated.
- Tests: `app_windows_test.dart`, `remembered_window_args_test.dart`, `settings_config_file_page_test.dart`, `revset_configs_window_test.dart`, `graph_inspector_test.dart`, `project_graph_host_test.dart`.

**Review findings.** 22 findings (thorough review, four lenses). Patched (all low): the doc comments of `isEdited` / `_edited` / `setEdited`; the warning text names the value; a test for a draft of a change no longer selected (plus the same gap from the verification lens). Deferred: the running-app check (medium, unverified; it also covers the untested native link and requirement 1's on-screen baseline) and a question for Ralph on the project window's drafts (pre-existing silent drop on close and quit; drafts of vanished changes keep the dot). Rejected, with reasons in the triage log: state recorded for a window not open (cannot occur in the app; three rows), the plan-file deviation, `_draftsChanged` during build, the Settings and Configurations test-coverage rows, the abandoned-change dot (rare; in the question), the Swift typing, the tests reading Dart state, the placement registration (every window sends `restore`), and scope reading D (requirement 5 asks for it).

**Follow-up review recommended:** false — patched entries: high 0, medium 0, low 4.

**Verification.** Targeted checks only (gate rule): `cargo make --allow-private test-runner` 34 passed; `cargo make test-app test/features/window test/features/settings test/features/graph/revset_configs test/features/graph/graph_inspector_test.dart test/features/home` 732 passed after the review fixes; `cargo make --allow-private test-dart-analyze` 0 findings; `dart format --set-exit-if-changed app` unchanged. Witnesses above, each seen red.

**Residual risks.** The on-screen signs are unverified until the app check runs (`deferred:`). The project window's dot can stay for a draft of a change that no longer exists until the project closes.
