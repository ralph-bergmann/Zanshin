---
title: "Leftovers of 14.111: the next failure's dialog waits for the Projects window, a linked .gitignore, ⌃↩"
type: bugfix # feature | bugfix | refactor | chore
ticket: '113' # the entry id from the ticket tree, or the story file's stem when the entry has no id; empty outside it
created: '2026-12-15'
status: done
baseline_revision: 'fd7466055a791cd541c64a65dcd4e6edbf13fe25' # the commit the work starts from, set before any code change
route: 'full' # oneshot | full — set by step-02
route_source: 'auto' # pinned | auto — set with route by step-02
risk: 'low' # low | medium | high — set by step-02; a CI process can read it to decide how much review the change gets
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
deferred: # append-only machine-readable deferred review findings; each item carries summary/evidence and optional location/severity
  - summary: >-
      The whole ⌃↩ path in the running app (Flutter leaves it unhandled, AppKit sends contextMenuKeyDown, the runner sends the context-menu key, the menu opens) has no automated test, also not after a text field had the focus.
    evidence: |-
      The widget tests only show that Flutter leaves ⌃↩ unhandled. The planned runner XCTests could not run: in the never-shown test window AppKit sent no contextMenuKeyDown (Implementation Notes). The ticket's case "after a text field had the focus" (hypothesis 1) is neither tested nor reproduced. Settled by Ralph's app check: ⌃↩ on a focused card, a bookmark row, an inspector chip and a file row, once after typing in the search field.
    location: >-
      app/lib/src/features/graph/graph_view.dart (_onActivate), app/lib/src/features/bookmarks/bookmark_row_tile.dart (rowActivateKey), app/macos/Runner
    severity: medium (unverified)
    resolved: >-
      2026-12-15 — record: checked in the running app (isolated copy, Zanshin in front, real key presses). ⌃↩ opens the menu of a focused card and of the inspector's file row a.txt, also after typing in the Bookmarks search. A click on a bookmark row or an inspector chip moves the focus to the card, and there ⌃↩ and ⇧F10 both open the card's menu; the row and the chip with keyboard focus were not reached. Two new findings, for Ralph: ⌃↩ in the single-line Bookmarks search inserts a line break ("No bookmark matches "b⏎""); ⌃↩ on the search's focused clear button opens the About window (⇧F10 there does nothing).
  - summary: >-
      The order of the engine's view-focus events that the Projects window's wait relies on (Projects key as the dialog's window closes, then Settings, then Projects again) is derived from the code, not observed in the running app.
    evidence: |-
      The tests inject ViewFocusEvents in that order (backFromSettings). If the engine sends no focus event for Projects as the dialog's window closes, the wait still holds; if Settings never takes the keyboard, this window's own unfocus or a close now ends the wait. Settled by Ralph's app check of reproduction 1: two failing projects, Open config file in the first dialog; the second dialog must not come up over Settings and must show when he clicks back into Projects.
    location: >-
      app/lib/src/features/projects/projects_window.dart (didChangeViewFocus, _showNextFailure)
    severity: medium (unverified)
    resolved: >-
      2026-12-15 — record: checked in the running app. Open config file in the dialog of broken2 with a failure of demo waiting: Settings came to the front with the file, no dialog over it for 5 s; a click into Projects brought it to the front and showed "Could not open demo" there.
  - summary: >-
      Every chain of failures, not only the one after Open config file, now needs the Projects view's focused event as a failure dialog's window closes; the tests never give the dialog's own view the keyboard.
    evidence: |-
      In the app each failure dialog is a ZsSheet window of its own, so while it is open another view is key and _key is false; after OK the next dialog shows only when the engine reports Projects focused again. The test rig has no ZsSheetWindowScope and sends no focus event for the dialog's view, so _key stays true through every close and back-to-back dialogs show at once in the tests. If the engine sends no focused event for Projects as the dialog's window closes, the second dialog waits until the user switches windows. Settled by Ralph's app check: two failing projects, OK in the first dialog; the second must show at once.
    location: >-
      app/lib/src/features/projects/projects_window.dart (didChangeViewFocus, _failureClosed); app/test/features/projects/projects_window_test.dart (_Rig)
    severity: medium (unverified)
    resolved: >-
      2026-12-15 — record: checked in the running app. Two failures from File › Open Recent (demo, then broken2); OK in "Could not open demo" showed "Could not open broken2" within a second.
---

<intent-contract>

## Intent

**Traces:** R3, R19

**Problem:** Three leftovers of Story 14.111. (1) After "Open config file", the next failure's dialog opens at once and brings the Projects window in front of the Settings window the user just opened; 14.111's re-raise of Settings has no effect. (2) A linked `.gitignore` takes a rule that jj does not read when the checked files stay untracked without it (another ignore file ignores them), and the app reports success. (3) ⌃↩ on a focused graph card opens no menu in the running app.

**Approach:** (1) A failure's dialog opens only while the Projects window is the key window, as its view's focus events report it; after "Open config file" the next one also waits until another window has taken the keyboard. 14.111's Settings re-raise goes. (2) `write_rule` refuses a linked project or folder `.gitignore` whatever is checked. (3) The Flutter handlers that take ↩ leave it alone while ⌃ is held, so the engine hands the unhandled key back to AppKit, which turns it into its context-menu command, which the runner already hands to Flutter as the context-menu key.

## Boundaries & Constraints

**Always:**
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.
- A failure's dialog belongs to the Projects window and locks the app while it is open. "Open config file" opens Settings on the broken file, in front. A first failure while the Projects window is key opens its dialog at once.
- `info/exclude` and the global file are still written through a link. ⌃↩ in a text field does what it does today.
- Strings through the ARB file; comments say why and name no story, ticket or item. Wire enums append-only.
- Edit files with Edit/Write only: no `sed`, `perl`, `python`, `cat` or heredocs through Bash, and no inline scripts. Run every command synchronously, never in the background. Never edit git config, never push, never ask. Make no git commit: the parent run commits.

**Never:**
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.
- Confirmation dialogs that lock only their own window; remote names without jj's quotes (Story 14.114); a new key binding for ⌃↩ in Dart (AppKit decides which combination is the context-menu key; the user may change it).
- Bringing Settings to the front after a failure's dialog closes; lowering the coverage baseline; publishing the design system to claude.ai.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R3-1 | Next failure after Open config file | Two failures; Open config file in the first; Projects view focused again (AppKit gives the key back as the dialog's window closes), then another view focused (Settings) | No second dialog | — |
| R3-2 | Return | The same; then the Projects view focused | The second dialog opens | — |
| R3-3 | No raise | OK, Cancel or Esc in the second dialog | `openSettings` not called again; config file opened once | — |
| R3-4 | Failure while another window is key | Another view focused, then a failure is reported | No dialog until the Projects view is focused | — |
| R3-5 | First failure while key | No focus event yet, or the Projects view focused | Its dialog opens at once, as today | — |
| R19-2 | Linked `.gitignore`, file checked | `a.log` tracked, `/a.log` in `info/exclude`, `.gitignore` a link; `ignore("a.log", Project, "*.log", ["a.log"])`; same for `build/out.log` with `build/.gitignore` and `Folder` | `InvalidInput` ".gitignore is a symbolic link, which jj does not read" (`build/.gitignore …`); target unchanged; no operation | Refused before the snapshot |
| R19-3 | ⌃↩ on a card | Focused graph card, ⌃ held, ↩ | Key not handled by Flutter, card not selected | — |
| R19-3b | ⌃↩ on rows | Bookmark row, tag row, the lists' toggle rows | Key not handled, nothing activated | — |
| R19-3c | Plain ↩ | The same surfaces without ⌃ | As today (selects / activates) | — |

</intent-contract>

## Code Map

Paths relative to the project root; `projects/` = `app/lib/src/features/projects/`.

- `projects/projects_window.dart` -- `ProjectsWindowController`: `_settingsCovered` (376, goes), `_note` (789; resets it at 802-804), `_showNextFailure` (823; its early return at 842-849 is the gate), `_failureClosed` (901; its `else if` raising Settings at 912-915 goes), `_openBrokenFile` (919). `_attach` (656) registers listeners, `dispose` (629) removes them. `_dependenciesChanged` (680) runs from the State's `didChangeDependencies` (294): pass `View.of(context).viewId` there. The dialog: `_FailureDialog.build` (~2065), `onClosed` → `_failureClosed`.
- `app/lib/src/features/window/active_window_tracker.dart` -- the pattern for following key windows: `WidgetsBindingObserver.didChangeViewFocus`; a focused view is the key window; another view's unfocus changes nothing; before the first event every window counts as active.
- `app/macos/Runner/WindowFrameStore.swift:659-691` -- why the transient happens: while a confirmation is open, another window becoming key restacks the confirmation and its owner in front; when the confirmation's window closes, AppKit makes its owner (Projects) key; a new Settings window shows key only on its first frame, after that.
- `packages/zanshin_ui/lib/src/materials/zs_sheet.dart:284-308` -- a windowed sheet reports `onClosed` in the same post-frame callback that asks its window to close (`SheetWindows.close` closes by `Timer.run`), so at `_failureClosed` the dialog's window is still key.
- `app/test/features/projects/projects_window_test.dart` -- group 'a broken config file' (1045). Tests that go: `'$button in the last dialog brings Settings back to the front, once; a later failure does not'` (1209-1240) and `'a last dialog that goes because its project opened leaves Settings where it is'` (1242-1258). 32 calls of `pressFailure(open)`: those followed by an expected next dialog (e.g. 1190-1207) need the focus round trip (helper below). `_Rig` at 6062, `pressFailure` 6393; `rig.actions` is `FakeWindowActions` (`app/test/helpers/fake_window_actions.dart`: `settings`, `configFiles`). Focus events in a test: `tester.binding.handleViewFocusChanged(ViewFocusEvent(viewId: …, state: ViewFocusState.focused, direction: ViewFocusDirection.forward))`; the window's view is `tester.view.viewId`; any other id stands for Settings (see `app/test/features/window/active_window_tracker_test.dart`).
- `crates/zanshin-jj/src/ignore.rs` -- `is_skipped_link` (173), `write_rule` (437-463: drop `untracks` and its doc lines), caller `crates/zanshin-jj/src/repo.rs:5227-5230` (`!untrack.is_empty()` argument goes); doc comment of `Repo::ignore` 5209-5218.
- `crates/zanshin-jj/tests/it/ignore.rs` -- `a_gitignore_that_is_a_link_is_refused_and_restored` (817; expects `PathsNotIgnored` today: change to the `InvalidInput` reason, as `a_gitignore_that_is_a_link_is_refused_with_nothing_to_untrack_too` (847) checks it); `a_link_is_kept_and_its_target_written` (688) shows how `colocated_fx` writes `.git/info/exclude`; helpers `op_count`, `at_paths`, `strings`, `write`.
- Texts that state the old exception: `crates/zanshin-ffi/src/ignore.rs` (~305, doc of `zanshin_ignore`), `packages/zanshin_core/lib/src/worker/repo_handle.dart` (~3050), `docs/ffi-abi.md` (2079-2081), `docs/rust-error-codes.md` (row `jj.invalid_input`, its last sentence "when `untrack` is empty"); then `cargo make codegen` (header and `bindings.dart` take the doc comment).
- `app/lib/src/features/graph/graph_view.dart` -- `onKey` (286), `_onActivate` (366): takes ↩ and Space whatever modifiers are held, so ⌃↩ selects the card and is reported handled.
- `app/lib/src/features/bookmarks/bookmark_row_tile.dart` -- `rowActivateKey` (372): the same for bookmark and tag rows (317) and `list_rail_item.dart:465`.
- Already right, check only: `packages/zanshin_ui/lib/src/controls/zs_control_core.dart:245-252` (`_modified` includes ⌃), the inspector's chips (`_MenuTabStop`, `graph_inspector.dart:5463`, `activateOnKeys: false`), the inspector's file list (`graph_inspector.dart:5995-6005`, `modified` includes ⌃).
- `app/macos/Runner/AppDelegate.swift:38-66` -- `contextMenuKeyDown(_:)` override on `FlutterViewController` (stays). `app/macos/RunnerTests/RunnerTests.swift:1636-1701` -- its tests, `KeyRecordingController`, `ContextMenuWindow`. The engine: `$FLUTTER/engine/src/flutter/shell/platform/darwin/macos/framework/Source/FlutterViewController.mm:233-245` (`FlutterViewWrapper.performKeyEquivalent:` hands every key to Flutter while the Flutter view is first responder, unless `[controller isDispatchingKeyEvent:]`), `FlutterKeyboardManager.mm:274-305` (a key Flutter leaves unhandled goes to the controller's `nextResponder` `keyDown:` with `isDispatchingKeyEvent:` true). `$FLUTTER` = `/Users/ralph.bergmann/development/sdks/flutter`.
- Design system: `components/window/Window.prompt.md:30` (**Several failures**), `components/controls/ConfirmDialog.prompt.md:61`, `readme.md` sync log (latest entries ~149-154).

## Tasks & Acceptance

**Execution:**
- [x] `crates/zanshin-jj/tests/it/ignore.rs` -- new test for R19-2 (both places; target unchanged; `op_count` unchanged; `a.log` still tracked); change `a_gitignore_that_is_a_link_is_refused_and_restored` to expect the `InvalidInput` reason. Run both red first.
- [x] `crates/zanshin-jj/src/ignore.rs`, `repo.rs` -- `write_rule` refuses `is_skipped_link` whatever is checked; drop `untracks`; doc comments say the refusal holds with and without files to untrack.
- [x] `crates/zanshin-ffi/src/ignore.rs`, `repo_handle.dart`, `docs/ffi-abi.md`, `docs/rust-error-codes.md`, then `cargo make codegen` -- the texts lose the "empty `untrack`" condition and the `jj.path_not_ignored` exception for links.
- [x] `app/test/features/projects/projects_window_test.dart` -- a rig helper that reports focus events (`focusWindow()` for `tester.view.viewId`, `focusOther()` for another id); new tests for R3-1..R3-4 (red first); delete the two tests named in the Code Map; add the focus round trip to the tests whose next dialog follows "Open config file". Keep every other test green unchanged.
- [x] `projects/projects_window.dart` -- the controller follows its view's focus events (see Design Notes); `_showNextFailure` waits while the window is not key or while "Open config file" waits for another window; `_settingsCovered` and the raise go; the doc comments of `_showNextFailure` and `_failureClosed` say the new rule.
- [x] `app/test/features/graph/graph_view_test.dart` (or the file that tests card keys; find it by `_onContextMenu`'s tests) and the bookmark/tag row tests -- ⌃↩ on a focused card and on a bookmark, tag and toggle row: `tester.sendKeyEvent` reports it not handled and nothing is selected or activated (red first); plain ↩ unchanged. For the inspector's chips and file list, the same check, recorded as passing on current code (BUG-09).
- [x] `graph_view.dart`, `bookmark_row_tile.dart` -- `_onActivate` and `rowActivateKey` leave the key alone while ⌃ is held (`HardwareKeyboard.instance.isControlPressed`); a one-line why comment (AppKit turns an unhandled ⌃↩ into its context-menu command).
- [x] `app/macos/RunnerTests/RunnerTests.swift` -- a test that sends a real ⌃↩ key-down (a `CGEvent` with `.maskControl`, key 0x24, wrapped by `NSEvent(cgEvent:)`) to the window (`window.sendEvent(_:)`) while the Flutter view is first responder; the stand-in controller follows the engine's rule: it notes each key and hands it, unhandled, to its `nextResponder` while answering `isDispatchingKeyEvent:` (`@objc(isDispatchingKeyEvent:)`) with true for that event. Expected keys: the ⌃↩ itself, then `down 6e 0`, `up 6e 0`, once. A second test: a text view was first responder, then the Flutter view again (as the engine's text input hands it back) → the same. If AppKit does not turn the sent event into its command in the test host (window never shown), record what was tried in Implementation Notes and keep the test out. -- kept out, see Implementation Notes.
- [x] Design system -- `Window.prompt.md` (**Several failures**: a dialog shows only while the Projects window is key; one that waits behind Settings or the project window shows when the user comes back), `ConfirmDialog.prompt.md:61` in one clause, one sync-log line in `readme.md`.

**Acceptance Criteria:**
- R3: WHILE the Projects window is not the app's key window, the app shall not open a waiting failure's dialog.
- R3: WHEN the Projects window becomes the key window and a failure waits, the app shall open that failure's dialog.
- R3: WHEN a failure's dialog closes with OK, Cancel or Esc, the app shall not bring Settings to the front.
- R19: IF the chosen `.gitignore` is a symbolic link at confirmation, THEN the app shall refuse the rule and leave the link's target unchanged, whatever files are checked.
- R19: WHEN the user presses ⌃↩ on a focused graph card, bookmark or tag row, the inspector's chips or its file list, Flutter shall leave the key unhandled, so AppKit's context-menu command reaches the runner.

## Implementation Notes

- **Runner XCTests for ⌃↩ kept out.** Tried as planned: a `CGEvent(keyboardEventSource: nil, virtualKey: 0x24, keyDown: true)` with `flags = .maskControl`, wrapped by `NSEvent(cgEvent:)`, sent with `window.sendEvent(_:)` to a never-shown `ContextMenuWindow` whose content controller was a `KeyRecordingController` subclass that noted each key, handed it to `nextResponder` and answered `@objc(isDispatchingKeyEvent:)` true for it; once with the Flutter view first responder, once after a text view had it. Both runs saw only `["down 24 262144"]`: the ⌃↩ reached the controller and went on to the window, but AppKit sent no `contextMenuKeyDown:` (the window counted 0 commands, Flutter got no `6e`). The window is not shown (showing it would start a second engine), so it is not key, and AppKit does not turn the event into its command there. The tests and the stand-in were taken out again; `RunnerTests.swift` is unchanged. The runner path stays covered by the existing `contextMenuKeyDown` tests; the full path needs Ralph's app check.
- `_Failure.dismissed` went with the raise: nothing else read it.
- Review fixes (2026-12-15): this window's own `unfocused` event also ends the wait of Open config file, so a failure no longer stays hidden when Settings never comes in front or the user goes to another app and straight back. A close requested while a failure waits unseen (the window is not key, or the wait of Open config file) stays refused, ends that wait, asks the Projects window to the front (`AppWindows.activate`) and shows the dialog once the window is key. `_failureClosed` binds the broken file once with a pattern (no `!`). The test `a_gitignore_that_is_a_link_is_refused_and_restored` is now `a_gitignore_that_is_a_link_is_refused_with_a_checked_file`. The test rig's `_Windows` records `activate`, and the rig has `unfocusWindow()`. The design system text names every case: another window of the app, Zanshin in the background, and the close.
- The inspector's chips: the ⌃↩ check went into `_menuFromKeyboardAndVoiceOver` (`graph_inspector_test.dart`), which both chip tests (change id, bookmark/tag names) run; the file list got a test of its own. Neither path changed in this run.

## Plan Change Log

- `projects_window_test.dart`: besides the two tests the Code Map names, the test "Open config file in an earlier dialog: the last one brings Settings to the front after the open is reported" asserted the removed raise (`settings == [userConfigFile, null]`). It now says that the last dialog shows once the user is back (`backFromSettings`), that its OK reports the open, and that Settings was asked once. The test "a project that still does not open shows the new reason …" got the focus round trip: its second save's dialog waits behind Open config file.

## Review Triage Log

### 2026-12-15 — Review pass
- verdicts: 29 findings — high 0, medium 6, low 16, false 3, maybe-false 4
- findings:
  - `[low]` `[reject]` (blind) the controller tracks key state itself beside `ActiveWindowTracker` / `ZsAppearance.inactive` — Design Notes: `inactive` updates a frame later and would race the clearing of `_awayForFile`; moving to the tracker is a refactor, not a direct correction.
  - `[low]` `[reject]` (blind) `_key` starts true, so a window created behind another could show a dialog at once — the Projects window is created by an open that makes it key; no path creates it behind Settings; guarding it adds state for an unseen case.
  - `[medium]` `[patch]` (blind) `_awayForFile` is cleared only by another view's focus, so failures can stay hidden for good — fixed: this window's own `unfocused` event also ends the wait; test "… leaves this window for another app and comes back" (red first).
  - `[medium]` `[patch]` (blind) no test of this window's own unfocus — fixed: rig `unfocusWindow()`, test "one reported while Zanshin is in the background waits until this window is key again".
  - `[low]` `[patch]` (blind) no test of the ticket's Note (save in Settings opens the project, the next dialog waits for Projects) — fixed: test "a save that opens the repaired project brings no dialog over the project window; the next one waits for this window" (passes; guards existing behaviour).
  - `[low]` `[patch]` (blind) `Window.prompt.md` says "A dialog shows only while … key", broader than the code (offers are not held) — fixed: the text says "A failure's dialog".
  - `[maybe-false]` `[defer]` (blind) the runner XCTest with a real ⌃↩ is missing — the plan allowed keeping it out (Implementation Notes); whether the menu opens in the running app needs Ralph's app check; deferred (medium, unverified).
  - `[false]` `[reject]` (blind) the inspector ⌃↩ tests pass on the old code although BUG-08 wants a red test — the plan records them as BUG-09 "passing on current code" proofs (Witnesses), which the ticket asks for paths that need no change.
  - `[low]` `[reject]` (blind) the ⌃ opt-out is copied into two handlers; `graph_gap_legend` and `projects_tree` still take ⌃↩ — those rows have no keyboard menu today; a shared helper is new surface for a future row.
  - `[low]` `[patch]` (blind) the test name `a_gitignore_that_is_a_link_is_refused_and_restored` no longer fits — renamed `a_gitignore_that_is_a_link_is_refused_with_a_checked_file`.
  - `[low]` `[patch]` (blind) the doc of `…_with_nothing_to_untrack_too` still gives the old reasoning — rewritten: the call refuses the link before writing.
  - `[low]` `[patch]` (blind) `_failureClosed` tests `broken` twice and force-unwraps `windows!`; its comment no longer fits — one pattern binding, no `!`, the comment explains the order.
  - `[low]` `[patch]` (blind) the design docs name only Settings and the project window — fixed: "another window of the app, or while Zanshin is in the background", and the close.
  - `[medium]` `[patch]` (edge) Open config file with no other view ever focused leaves failures hidden — same fix as the blind finding on `_awayForFile`.
  - `[medium]` `[patch]` (edge) the red button / ⌘W with a failure waiting unseen is refused silently — fixed: the close stays refused, ends the wait, `activate`s Projects and shows the dialog once key; test "a red button while one waits behind another window asks this window to the front, then shows it" (red first).
  - `[low]` `[reject]` (edge) ⌃Space and ⌃ keypad Enter no longer activate a row or card — ⌃Space is macOS's input-source shortcut and does not reach the app by default; nobody activates rows with ⌃ held.
  - `[low]` `[reject]` (edge) `_key` starts true — same as the blind finding: the window is created key.
  - `[medium]` `[patch]` (edge) the latch hides the failure when Settings never takes the keyboard — same fix as the blind finding on `_awayForFile`.
  - `[medium]` `[patch]` (verification-gap) nothing tests this window losing key to another app — fixed with the blind finding's test and helper.
  - `[low]` `[patch]` (verification-gap) the Rust test name says "restored" — same rename as the blind finding.
  - `[low]` `[reject]` (verification-gap) `ignore_dialog_test.dart:268` "… takes no rule without a checked file" — the name is still true: that test unchecks the file; the checked case is pinned by the new Rust test.
  - `[false]` `[reject]` (intent) the latch departs from BUG-02 ("WHEN Projects becomes key … open") — the key Projects gets as the dialog's window closes is AppKit's, not the user coming back; opening then is the original bug (Design Notes).
  - `[maybe-false]` `[defer]` (intent) the engine's focus-event order the latch relies on is assumed, not observed — deferred (medium, unverified); settled by Ralph's app check of reproduction 1.
  - `[false]` `[reject]` (intent) failures now wait while Zanshin is in the background, against "as today" — BUG-01 says the dialog must not open while Projects is not key; a dialog shown in the background is restacked in front of the window the user returns to, the bug itself.
  - `[low]` `[patch]` (intent) `Window.prompt.md` gates "a dialog", the code only failures — same fix as the blind finding on the wording.
  - `[maybe-false]` `[defer]` (intent) ⌃↩ is fixed in Dart and the tests only show "unhandled", not that the menu opens — same deferred item as the runner XCTest.
  - `[maybe-false]` `[defer]` (intent) ⌃↩ after a text field had the focus is neither tested nor reasoned about — same deferred item as the runner XCTest.
  - `[low]` `[reject]` (intent) ⌃Space also stops activating — same as the edge finding.
  - `[low]` `[reject]` (intent) the Dart dialog's display of the new refusal with files checked is not tested — it is the same `jj.invalid_input` path the existing link test pins (`ignore_dialog_test.dart:268`, the error text in the dialog).

### 2026-12-15 — Review pass (follow-up: witnesses against their tests)
- verdicts: 30 findings — high 0, medium 0, low 24, false 3, maybe-false 3
- findings:
  - `[low]` `[reject]` (blind) a second key-window state machine beside `ActiveWindowTracker` — carried: same claim as the first pass's row; `inactive` lags a frame.
  - `[low]` `[reject]` (blind) `_key` starts true, so a window created behind another can show a dialog at once — carried: the Projects window is created by an open that makes it key.
  - `[low]` `[reject]` (blind) offers are not gated on key, and an offer can now show before an older failure that waits for key — the order inversion needs a failure waiting for key and a clone ending at the same moment; the fix adds a gate to the offers, more than a direct correction; offers pulling Projects in front predate this change.
  - `[maybe-false]` `[defer]` (blind) the tests never give the dialog's own view the keyboard, so back-to-back dialogs run with `_key` true, a state the app does not have — deferred (medium, unverified), with the intent lens's wider dependency: every chain needs Projects' focused event as the dialog's window closes; settled by Ralph's app check (two failures, OK in the first).
  - `[low]` `[patch]` (blind) `Window.prompt.md` and the readme sync log say the wait of Open config file ends "after another window had the keyboard"; the code also ends it when Zanshin goes to the background — both now say "after the keyboard left Projects, for another window of the app or another app".
  - `[false]` `[reject]` (blind) the red button can bring Projects in front with nothing to show (failure behind an offer, question, picker or leave sheet) — in each of those cases the offer, question, picker or leave sheet stands on the Projects window and is what the user sees; kept-open failures without a file are dropped on the work's notification before any close.
  - `[low]` `[reject]` (blind) the wait of Open config file has no way out if Settings never becomes key while Projects stays key — this window's unfocus, any other window's focus and the red button end it (tests at 1281, 1262, the new red-button test); a branch on the open's future is more than a direct correction for an open that does not fail in practice.
  - `[low]` `[reject]` (blind) the ⌃ opt-out is copied per call site; `graph_gap_legend` still takes ⌃↩ — carried: those rows have no keyboard menu.
  - `[low]` `[reject]` (blind) `_menuFromKeyboardAndVoiceOver` now also checks ⌃↩ — a red check names its own line; it is the chips' only ⌃↩ check, so moving it gives no new witness.
  - `[low]` `[reject]` (blind) the renamed Rust link test does not check `op_count` — the no-operation claim is pinned by `…_refused_while_another_file_ignores_the_checked_ones` on the same refusal path; a copy adds no witness.
  - `[false]` `[reject]` (blind) no test of a waiting failure that stops being true while the window is not key — `_dropWaiting` runs before the key gate in `_showNextFailure`, unchanged by this change, and the new test "a first failure after the waiting ones went …" drops one while it waits.
  - `[false]` `[reject]` (blind) the name `_key` is ambiguous — no harm named; its doc comment says what it means.
  - `[low]` `[reject]` (edge) `_key` true at attach — carried, same as the blind row.
  - `[low]` `[reject]` (edge) Settings never takes key while the user stays in Projects — same as the blind row on the wait of Open config file.
  - `[low]` `[reject]` (edge) an offer arriving while a failure waits for key — same as the blind row on offers.
  - `[low]` `[reject]` (edge) on macOS 12 to 14 (no `contextMenuKeyDown:`; deployment target 12.0) ⌃↩ now does nothing where it used to act as ↩ — ⌃↩ was never an activation key; the fix would add an OS-version branch.
  - `[low]` `[reject]` (edge) claim R3 broken by `_key` true at attach — carried, same as the blind row.
  - `[low]` `[patch]` (verification-gap) no test sends another view's unfocus, so the `event.viewId == _view` guard has no witness — added `_Rig.unfocusOther()` and the test "another window resigning key leaves this one key: one reported then shows at once"; red with the guard taken out (line 921, actual `[]`).
  - `[low]` `[reject]` (verification-gap) ⌃Space and ⌃ keypad Enter stop activating — carried: same as the first pass's row.
  - `[low]` `[reject]` (intent) ⌃ with other keys has no witness — carried: same as the first pass's ⌃Space row.
  - `[low]` `[patch]` (intent) `_closeRequested`'s `_awayForFile = false` has no witness: the red-button test starts from `focusOther()` — added "a red button after Open config file, before another window took the keyboard, shows the next dialog"; red with the line taken out (line 1317, actual `[]`).
  - `[low]` `[reject]` (intent) `activate` also runs when the close is refused behind an offer, question, picker or leave sheet, untested — it fronts the window whose close the user pressed, where that dialog stands; one witness pins the call.
  - `[low]` `[patch]` (intent) `_note`'s reset of `_awayForFile` with an empty queue has no witness — added "a first failure after the waiting ones went shows at once, also right after Open config file"; red with the reset taken out (line 1331, actual `[]`).
  - `[low]` `[reject]` (intent) two tests listed as "not seen failing, already right" would fail at the baseline (no key gate there) — plan record only, no code defect; they are witnesses of the gate against the baseline, guards against the first pass's intermediate code.
  - `[low]` `[reject]` (intent) the R3-5 test sits under the "seen failing" heading but passes at the baseline — plan record only; it is a guard of unchanged behaviour, as the entry's own wording ("and every existing test …") says.
  - `[low]` `[reject]` (intent) the `Folder` half of R19-2 was never seen red (the `Project` half fails first) — plan record only; the half can fail on the change (same `write_rule` refusal).
  - `[low]` `[reject]` (intent) stale line numbers in the Witnesses list — plan record only; after this pass's tests the R3-1 assertion is at line 1280 (was 1238), R3-3's at 1377 (was 1275), the "another app" one at 1303 (was 1291).
  - `[maybe-false]` `[defer]` (intent) R3 tests inject synthetic events with no windowed dialogs; every chain of failures depends on the engine's focus event — grouped with the blind row on the dialog's own view; one deferred item.
  - `[low]` `[reject]` (intent) the app-level real-worker test covers only the unchecked link case — carried: same `jj.invalid_input` path as the first pass's row.
  - `[maybe-false]` `[defer]` (intent) the ⌃↩ witness shows only the Flutter half — carried: already deferred (the whole ⌃↩ path).

## Design Notes

**Item 1 — why "another window took the keyboard":** at `_failureClosed` the dialog's window is still key (it closes by `Timer.run` after `onClosed`). When it closes, AppKit makes its owner, Projects, key; a new Settings window becomes key only on its first frame, later. So the Projects view gets one focus event between the two. Waiting only for "Projects is key" would open the next dialog then, and the original bug comes back. The controller therefore follows the focus events itself:

```dart
// in ProjectsWindowController (with WidgetsBindingObserver; addObserver in _attach, removeObserver in dispose)
late int _view;            // set in _dependenciesChanged from View.of(context).viewId
var _key = true;           // as ActiveWindowTracker: true before the first event
var _awayForFile = false;  // "Open config file" while failures wait: hold until another window took the keyboard

void didChangeViewFocus(ViewFocusEvent event) {
  if (event.state == ViewFocusState.focused && event.viewId != _view) { _key = false; _awayForFile = false; }
  else if (event.viewId == _view) { _key = event.state == ViewFocusState.focused; }
  if (_key) _showNextFailure();
}
```

`_showNextFailure` returns before showing when `!_key || _awayForFile`. `_failureClosed` sets `_awayForFile = _failures.isNotEmpty` before its `_showNextFailure()` for an "Open config file" close; `_note` clears it when the queue was empty (a first failure while Projects is key opens at once). The dialog's own window gaining focus also sets `_key = false`; harmless, since a shown dialog blocks the queue anyway. One source (the view's focus events) rather than `ZsAppearance.inactive`, whose update comes a frame later and would race the clearing of `_awayForFile`.

**Item 3 — where ⌃↩ is lost (probed 2026-12-15 with a small AppKit program, macOS 27.2):** AppKit sends `contextMenuKeyDown:` to the first responder only for a real event (one with a `CGEvent` behind it; an `NSEvent.keyEvent(...)` never), and only once no view took it as a key equivalent: in `NSApplication.sendEvent` after `performKeyEquivalent:`, and in `NSWindow.keyDown:` at the end of the responder chain after a second `performKeyEquivalent:` round. A view that returns YES from `performKeyEquivalent:` stops it. The engine's wrapper view does exactly that and hands ⌃↩ to Flutter; Flutter's graph view takes it as ↩ (`_onActivate`, any modifiers) and reports it handled, so the engine never hands it back. Left unhandled, the engine sends it to the controller's next responder with `isDispatchingKeyEvent:` true; then the wrapper declines, `NSWindow.keyDown:` turns it into the command, and the existing override sends Flutter the context-menu key. The fix is therefore only in Dart; the runner stays.

## Verification

**Commands:**
- `cargo test -p zanshin-jj --test it ignore::` -- expected: pass, new test included
- `cargo test -p zanshin-jj --lib ignore` and `cargo test -p zanshin-ffi --test it ignore_ffi::` -- expected: pass
- `cargo clippy -p zanshin-jj -p zanshin-ffi --all-targets -- -D warnings`, `cargo fmt --all --check` -- expected: clean
- `cargo make codegen` -- expected: only doc comments change in the header and `bindings.dart`
- `cargo make test-core test/worker/ignore_test.dart`, `cargo make --allow-private test-core-analyze` -- expected: pass, 0 findings
- `cargo make test-app test/features/projects/projects_window_test.dart test/features/graph/ignore_dialog_test.dart` plus the touched graph and bookmark test files -- expected: pass
- `cargo make --allow-private test-dart-analyze`, `dart format --set-exit-if-changed` on the touched Dart files -- expected: clean
- `cargo make --allow-private test-runner` -- expected: the runner's XCTests pass
- `flutter test test/design` in `packages/zanshin_ui` and `cargo make test-app test/widgetbook/ds_manifest_parity_test.dart` -- expected: pass (design system texts)

**Manual checks (if no CLI):**
- In the running app after the loop (Ralph): reproductions 1 and 3 with Zanshin in front, and ⌃↩ on a file row of the inspector.

**Verification notes (2026-12-15):**

Witnesses (each seen failing before its change):
- `ignore::a_gitignore_that_is_a_link_is_refused_while_another_file_ignores_the_checked_ones` (R19-2) -- `expect_err("jj does not read the link")` got `Ok(UntrackResult { … committed: true … })`.
- `ignore::a_gitignore_that_is_a_link_is_refused_with_a_checked_file` (changed, then renamed from `a_gitignore_that_is_a_link_is_refused_and_restored`) -- `ignore.rs:834`: `PathsNotIgnored { paths: ["a.log"] }` instead of the `InvalidInput` reason.
- `a broken config file after Open config file the next dialog shows when the user leaves this window for another app and comes back, …` (review fix) -- line 1291, `expect(rig.failureText(), ['Could not open gone', 'gone'])`: actual `[]`.
- `failed opens made outside Projects … a red button while one waits behind another window asks this window to the front, then shows it` (review fix) -- line 897, `expect(rig.windows.activated, ['projects'])`: actual `[]`.
- Not seen failing, guard behaviour that was already right: `… one reported while Zanshin is in the background waits until this window is key again` and `a broken config file a save that opens the repaired project brings no dialog over the project window; the next one waits for this window` (the ticket's Note).
- `failed opens made outside Projects … one reported while another window is key waits until this window is key again` (R3-4) -- line 866, `expect(rig.failure, findsNothing)` found the dialog.
- `a broken config file after Open config file the next dialog waits for another window to take the keyboard, then for this one` (R3-1, R3-2) -- line 1238, `expect(rig.failure, findsNothing)` found the dialog right after Open config file.
- `a broken config file {Cancel, OK, Esc} in the next dialog leaves Settings where it is` (R3-3) -- line 1275, `expect(rig.actions.settings, isEmpty)`: actual `[null]`.
- `Story 10.6 ⌃↩ on the focus card is left unhandled, for AppKit to turn into its context-menu key` (R19-3, R19-3c) -- line 724, `expect(handled, isFalse)`: actual `true`.
- `{bookmarks, tags}: ⌃↩ on a row or a folder is left unhandled, …; plain ↩ still picks` (R19-3b, R19-3c) -- line 279, `expect(await controlEnter(), isFalse)`: actual `true`.
- Passing on current code (BUG-09, paths not changed): the ⌃↩ check in `_menuFromKeyboardAndVoiceOver` (inspector chips) and `⌃↩ on the current row is left unhandled, …` (inspector file list).
- R3-5 (a first failure while key opens at once) -- the new test `one reported while this window is key shows at once` and every existing test that sends no focus event.

Checks run:
- `cargo test -p zanshin-jj --test it ignore::` -- 36 passed.
- `cargo test -p zanshin-jj --lib ignore` -- 7 passed.
- `cargo test -p zanshin-ffi --test it ignore_ffi::` -- 5 passed.
- `cargo clippy -p zanshin-jj -p zanshin-ffi --all-targets -- -D warnings`, `cargo fmt --all --check` -- clean.
- `cargo make codegen` -- only the doc comment of `zanshin_ignore` changed in `zanshin_ffi.h` and `bindings.dart` (4 lines each).
- `cargo make test-core test/worker/ignore_test.dart` -- 6 passed; `cargo make --allow-private test-core-analyze` -- 0 findings.
- `cargo make test-app` on `projects_window_test.dart`, `ignore_dialog_test.dart`, `graph_view_test.dart`, `test/features/bookmarks/`, `graph_inspector_test.dart`, `graph_stacks_test.dart`, `zanshin_app_test.dart`, `zanshin_application_test.dart`, `leave_sheet_model_test.dart`, `listed_project_toast_test.dart`, `test/widgetbook/` (with `ds_manifest_parity_test.dart`), `test/l10n/`, `test/architecture/` -- all passed.
- `cargo make --allow-private test-dart-analyze` -- 0 findings; `dart format --set-exit-if-changed` on the touched Dart files -- clean after formatting `graph_inspector_test.dart`.
- `cargo make --allow-private test-runner` -- the existing XCTests pass; the two planned ⌃↩ tests failed as described in Implementation Notes and were taken out (`RunnerTests.swift` unchanged).
- `flutter test test/design` in `packages/zanshin_ui` -- 83 passed.
- Re-run by the orchestrator after the review fixes: `cargo make test-app` on `projects_window_test.dart`, `graph_view_test.dart`, `list_rail_item_test.dart`, `graph_inspector_test.dart`, `ignore_dialog_test.dart` -- 867 passed; `cargo make --allow-private test-dart-analyze` -- 0 findings; `dart format --set-exit-if-changed` on `app/lib/src/features` and `app/test/features` -- clean; `cargo test -p zanshin-jj --test it ignore::` -- 36 passed; `cargo test -p zanshin-ffi --test it ignore_ffi::` -- 5 passed; clippy (`-D warnings`) and `cargo fmt --all --check` -- clean.
- Follow-up pass (witnesses against their tests), each new test seen red with its line taken out for one run, then put back:
  - `failed opens made outside Projects … another window resigning key leaves this one key: one reported then shows at once` -- with `else if (event.viewId == _view)` turned into `else`: line 921, `expect(rig.failureText(), ['Could not open top', 'the store is broken'])`, actual `[]`.
  - `a broken config file a red button after Open config file, before another window took the keyboard, shows the next dialog` -- without `_awayForFile = false` in `_closeRequested`: line 1317, actual `[]`.
  - `a broken config file a first failure after the waiting ones went shows at once, also right after Open config file` -- without `_note`'s reset of `_awayForFile`: line 1331, actual `[]`.
  - Checks: `cargo make test-app test/features/projects/projects_window_test.dart` -- 321 passed; `cargo make --allow-private test-dart-analyze` -- 0 findings; `dart format --set-exit-if-changed` on the test file -- clean; `flutter test test/design` in `packages/zanshin_ui` -- 83 passed; `cargo make test-app test/widgetbook/ds_manifest_parity_test.dart` -- passed. No Rust or library code changed in this pass.
- After the review fixes: `cargo make test-app test/features/projects/projects_window_test.dart` -- 318 passed; `cargo test -p zanshin-jj --test it ignore::a_gitignore` -- 4 passed; `cargo fmt --all --check`, `cargo make --allow-private test-dart-analyze` (0 findings), `dart format` on the two touched Dart files -- clean; `flutter test test/design` (83) and `ds_manifest_parity_test.dart` -- passed.

## Auto Run Result

Status: built

**Summary.** Three leftovers of 14.111 are fixed.
1. A failure's dialog in the Projects window now waits while that window is not key. The controller follows its view's focus events. After "Open config file" the next dialog also waits until the keyboard left Projects, so it no longer pulls Projects in front of Settings. The 14.111 raise of Settings is gone. A close requested while a failure waits unseen brings Projects to the front and shows it.
2. A `.gitignore` that is a symbolic link is refused whatever files are checked. Before, jj's untrack accepted it when another ignore file ignored the checked files, and the rule went into the link's target.
3. ⌃↩ is left to AppKit. The graph card and the bookmark/tag rows took it as plain ↩, so AppKit never turned it into its context-menu command. The runner needed no change.

**Files changed:**
- `app/lib/src/features/projects/projects_window.dart` -- focus-gated failure queue, the wait of Open config file, the close that brings Projects forward; the Settings raise removed.
- `app/lib/src/features/graph/graph_view.dart`, `app/lib/src/features/bookmarks/bookmark_row_tile.dart` -- ↩/Space ignored while ⌃ is held.
- `app/test/features/projects/projects_window_test.dart` -- focus rig helpers, new tests for R3-1..R3-5 and the review fixes, two tests removed, two adjusted.
- `app/test/features/graph/graph_view_test.dart`, `app/test/features/bookmarks/list_rail_item_test.dart`, `app/test/features/graph/graph_inspector_test.dart` -- ⌃↩ left unhandled.
- `crates/zanshin-jj/src/ignore.rs`, `crates/zanshin-jj/src/repo.rs` -- `write_rule` refuses a linked `.gitignore` always; `untracks` dropped.
- `crates/zanshin-jj/tests/it/ignore.rs` -- new test with a checked file ignored elsewhere; the old link test now expects `InvalidInput` and is renamed.
- `crates/zanshin-ffi/src/ignore.rs`, `crates/zanshin-ffi/include/zanshin_ffi.h`, `packages/zanshin_core/lib/src/ffi/bindings.dart`, `packages/zanshin_core/lib/src/worker/repo_handle.dart`, `docs/ffi-abi.md`, `docs/rust-error-codes.md` -- the error texts of `zanshin_ignore` (header and bindings regenerated).
- `_bmad-output/implementation-artifacts/design_system/components/window/Window.prompt.md`, `.../controls/ConfirmDialog.prompt.md`, `.../readme.md` -- the new rule and a sync-log line; not published.

**Review findings:** 29 findings (high 0, medium 6, low 16, false 3, maybe-false 4). Patched: 3 medium entries (the stuck Open-config-file wait; no test of this window's own unfocus; the silently refused close) and the low entries (the Note's scenario test, the design-system wording, the Rust test name and doc, `_failureClosed` without `!`). Deferred: 2 (the whole ⌃↩ path in the running app; the engine's focus-event order), both medium, unverified. Rejected: the separate key tracker beside `ActiveWindowTracker` (refactor, the tracker's value lags a frame), `_key` starting true (the window is created key), the ⌃ opt-out copied in two handlers (no other row has a keyboard menu), ⌃Space no longer activating (macOS's input-source shortcut), the `ignore_dialog_test` name (still true), the Dart display of the new refusal (same path, pinned), and three `false` ones (the inspector tests are BUG-09 proofs; the latch is not a departure from BUG-02; waiting in the background is what BUG-01 asks). Each one has its reason in the Review Triage Log.

**Follow-up review pass (2026-12-15, witnesses against their tests):** 30 findings (high 0, medium 0, low 24, false 3, maybe-false 3). Patched (all low): three lines of new behaviour had no witness, so three tests were added, each seen red with its line taken out: another view's unfocus leaves this window key (`_Rig.unfocusOther()`), the red button ends the wait of Open config file, and `_note`'s reset of that wait. The design-system text now says the wait ends when the keyboard leaves Projects, for another window or another app. Deferred: 1, medium unverified: every chain of failures, not only the one after Open config file, depends on the Projects view's focused event as a dialog's window closes, and the tests never give the dialog's view the keyboard. Rejected, each with its reason in the Review Triage Log: the Witnesses list's own slips (two guards that would fail at the baseline, R3-5 under the "seen failing" heading, the unobserved `Folder` half, stale line numbers; corrected in the triage rows), offers not gated on key, Settings never taking key, ⌃↩ on macOS 12 to 14, the shared ⌃↩ helper check, the Rust test's `op_count`, `activate` behind other dialogs, and the carried rows of the first pass. Files changed in this pass: `app/test/features/projects/projects_window_test.dart` (three tests, one rig helper), `Window.prompt.md` and the design-system `readme.md` (one clause each).

**Follow-up review recommended: false.** This follow-up pass patched no `high` entry (patched at entry verdict: high 0, medium 0, low 4).

**Verification:** see "Checks run" above; all targeted checks pass, re-run by the orchestrator after the review fixes. The full gate was not run (gate rule of the story loop).

**Residual risks:**
- Nothing automated covers ⌃↩ from the key press to the open menu. The runner XCTests could not work in the never-shown test window. Ralph's app check: ⌃↩ on a focused card, a bookmark row, an inspector chip and a file row, once after typing in a text field.
- Ralph's app check of reproduction 1: two failing projects, Open config file in the first dialog. The second dialog must not show over Settings and must show when he comes back to Projects.
- Ralph's app check of a plain chain: two failing projects, OK in the first dialog. The second must show at once, without leaving Projects.
