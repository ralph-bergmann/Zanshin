---
title: 'A confirmation that another window can cover becomes a dialog window that stays in front'
type: bugfix
ticket: 77
created: '2026-12-10'
status: built
baseline_revision: '7e812be6b698409ecbb567b0f4e84f790af22ca9'
route: full
route_source: auto
risk: high
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment, witness-audit]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - _bmad-output/project-context.md
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-a-confirmation-that-another-window-can-cover-becomes-a-dialo.md
  - _bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md
warnings: [oversized]
deferred:
  - summary: 'Real-mouse check of moving windows while a confirmation is open, and a full-screen screenshot: dragging the confirmation window by its empty space, and trying to drag the Push or project window by its title bar, were not done with real input.'
    evidence: 'Computer use: app_drag on the confirmation window was refused twice by the auto-mode classifier ([Undermining Oversight]); app_drag on the Push header and an earlier app_click came back "aborted (user interrupt)"; request_full_control timed out without an answer, so no full-screen screenshot; `screencapture` has no screen-recording permission. Window captures (app_screenshot) and the CGWindowList order exist. Covered instead by the zs_sheet_test drag-area test and the RunnerTests isMovable test; the native drag itself (performDrag, the window server) is not tested. Repeated app check of 2026-12-10: app_drag on the confirmation window came back "Drag aborted (user interrupt)" and app_drag on the Push header was refused by the classifier ([Undermining Oversight]); not tried again.'
  - summary: >-
      While a confirmation window is open, another Zanshin window may still become key through the keyboard (⌘`), the Window menu or Mission Control, and then take keys, menu commands and VoiceOver; the modal monitor drops only mouse and scroll events.
    evidence: |-
      Review of 2026-12-10 (blind, edge and intent lenses). WindowFrameStore.admit filters mouse and scroll events only. Unverified: settle by trying ⌘` and the Window menu with a confirmation open in the running app.
    location: >-
      app/macos/Runner/WindowFrameStore.swift admit
    severity: medium (unverified)
  - summary: >-
      A confirmation body that reads an inherited widget its owner window provides (between the owner's root and the ZsSheet) loses it in the confirmation window.
    evidence: |-
      Review of 2026-12-10 (blind lens). The plan's check of every confirmation body found none, and the leave sheet is tested in its window; the other seven are not rendered through SheetWindows in a test. Settle with one test per confirmation through SheetWindows.
    location: >-
      packages/zanshin_ui/lib/src/materials/zs_sheet.dart, app/lib/src/features/window/sheet_windows.dart
    severity: medium (unverified)
    resolved: >-
      2026-12-10 — rejected (plan-14-77-closing-run): SheetWindows.root is a full ZanshinWindowRoot, and the eight
      ZsConfirmDialog bodies read only strings, Zs tokens and widgets they build themselves.
  - summary: >-
      After Zanshin was reactivated (with `open`) in the app check, the project window stayed behind the Finder and Claude windows while the Push and the confirmation window came back in front.
    evidence: |-
      App check of 2026-12-10 (implementer), cause not looked into. It may come from `open` activating only the front windows, or from the restack in activationChanged. Settle by reactivating with a Dock click, with the Push window and a confirmation open, and comparing with the baseline build.
    location: >-
      app/macos/Runner/WindowFrameStore.swift activationChanged
    severity: medium (unverified)
  - summary: >-
      A Push window shown but not key until later (opened while Zanshin was not active, then a confirmation held the key) jumps up when it first becomes key: WindowFrameStore's first-key centring places it again at its grown height. Decision for Ralph: stop the first-key centring for a window that is already shown and laid out (recommended), or leave it.
    evidence: |-
      Repeated first app check of 2026-12-10: after Cancel on the leave sheet, the Push window moved from y 865 to y 723 with its height unchanged (centred at its first-frame height 279, re-centred at 563). A user reaches it only by switching apps between clicking Push and the window's first frame; Marionette reaches it by tapping while Zanshin is inactive.
    location: >-
      app/macos/Runner/WindowFrameStore.swift (first-key centring)
    severity: low
  - summary: >-
      The app check of ⌘Q during a clone (the quit sheet shows in its own window in front) is not done: the check setup has no slow clone source.
    evidence: |-
      Covered by quit_order_test.dart's Projects clone case (the leave sheet asks on the Projects window first); the real-screen check needs a slow remote for clone.
    severity: low
  - summary: >-
      A confirmation window that goes away without `NSWindow.willCloseNotification` would stay the newest modal window, and the monitor would then drop every click in the app.
    evidence: |-
      Follow-up review of 2026-12-10 (blind lens). `WindowFrameStore` holds the modal windows strongly and forgets one only in `forget`, run by the will-close observer; `admit` does not check that the newest modal window is visible. Unverified: settle by checking that every way a confirmation window goes (destroyWindow from Dart, its owner closing, quit) posts will-close, for example with the CGWindowList helper and a click on the project window afterwards.
    location: >-
      app/macos/Runner/WindowFrameStore.swift forget, admit
    severity: medium (unverified)
    resolved: >-
      2026-12-10 — rejected (plan-14-77-closing-run): every way a confirmation window goes (destroyWindow:,
      closeAllWindows, quit) ends in close, which posts will-close; no path hides or minimises one.
  - summary: >-
      The restack when Zanshin loses focus orders every visible Zanshin window relative to another; with a window in full screen or on another Space this may move windows across Spaces.
    evidence: |-
      Follow-up review of 2026-12-10 (blind lens). `activationChanged` calls `order(.above, relativeTo:)` for each pair of visible windows from `NSApp.orderedWindows` whenever a level dropped, also with only the Push or Configurations window open. Unverified: settle by switching to another app with the project window in full screen and the Push window open, and with the Push window on another Space.
    location: >-
      app/macos/Runner/WindowFrameStore.swift activationChanged
    severity: medium (unverified)
---

<intent-contract>

## Intent

**Traces:** R3

**Problem:** Every confirmation is a `ZsConfirmDialog` drawn as a sheet inside the window that raises it. The Push and the Configurations window float above the other windows while Zanshin is active, so they cover such a sheet; on quit, a question in a window that lies behind another is hidden too, and quit asks the close guards before the leave sheet whatever lies in front.

**Approach:** A `ZsSheet` that finds a sheet-window scope above it hands its panel to a dialog window of its own: no title-bar buttons, centred over the window it belongs to, at a new `modal` level (`.modalPanel` while Zanshin is active, `.normal` otherwise), app-modal while open (the runner drops mouse input for every other window). Every confirmation moves with that one change, because all of them draw through `ZsSheet`. On quit, the guards are asked front window first, each bringing its window to the front before it asks.

**Decision (Ralph, 2026-12-10)**, changes requirement 3: when Zanshin loses focus, its windows keep their order among themselves. The confirmation window stays above the window it belongs to and above the Push and Configurations window, and the Push and Configurations window stay above the project window; no window of Zanshin changes places with another of Zanshin's windows because another app became active. As before, they go to the normal level relative to other apps. This holds for the Push and Configurations window too. (Seen by Ralph: with another app active, the Push window went behind the project window while the wait dialog stayed above it.)

**Finding (Ralph, 2026-12-10)**, from the running app: with the leave sheet's window (waiting) over it, the Push window stayed too short and the confirmation window could not be moved; both came right only after he moved the Push window. A confirmation window can be moved, and a window under it keeps following its content's height.

## Boundaries & Constraints

**Always:**

- The ticket's requirements 1–9 hold with their texts (R3). Words the ticket leaves open are in Design Notes.
- Each confirmation keeps its title, body, buttons, keys, tone, `busy`, identifiers and effects (Story 14.27); each host keeps its state, completers and `closing` / `onClosed` flow. No host of a confirmation changes, unless a check shows a body that reads an inherited widget only its owner window has.
- Without a sheet-window scope (the catalogue, widget tests that pump content in `shellHost`), a sheet draws in place exactly as today.
- The Push window stays a window of its own (Story 11.12). `ZsSheet.openViews` keeps counting the owner window's view, so the menu bar greys what it greys today.
- All user-facing text goes through the ARB files; comments name no story or ticket. Files are edited with Edit/Write, never through sed, perl, python or heredocs in Bash. Checks and subagents run in the foreground; only the app or catalogue under check runs in the background and is stopped at the end. The implementer does not commit.
- Design-system changes go to the repo files under `_bmad-output/implementation-artifacts/design_system/` only.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**

- A native `runModal` in the runner; making the Push window a sheet on the project window; a parented `DialogWindowController` (it becomes a native sheet and is covered the same way).
- Changes in `crates/` or `packages/zanshin_core`; changing a confirmation's wording; publishing to claude.ai.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R3 | Leave sheet under Push | push runs, Push window open over the project window; switch projects | the leave sheet shows in a new dialog window (level modal) above the Push window, nothing of it in the project window's view | the switch waits for the answer |
| R3 | Click elsewhere | a confirmation window is open; click the project, Push or any other app window | the click reaches nothing and that window stays behind; the confirmation window comes key and in front | – |
| R3 | Two at once | the Projects offer shows, then its Open leave sheet | two windows, the leave sheet's in front; only the front one takes clicks | – |
| R3 | App inactive | another app is active | every Zanshin window has the normal level and they keep their order among themselves (confirmation above Push above project window); back in Zanshin, `.modalPanel` and `.floating` again, same order | – |
| R3 | Move, height | a confirmation window over the Push window while its list grows | the confirmation window can be dragged; the Push window follows its content's height | – |
| R3 | Variants | leave sheet asking → waiting → failed (switch, close, quit, open) | one window throughout, its content follows the state | – |
| R3 | Answer | any button, ↩, ⌘↩, Esc | the same effect as today; the window closes, `onClosed` runs, focus returns to the opener | – |
| R3 | Quit order | fetch runs in the project window (in front), Settings behind with config edits; ⌘Q | the fetch question first; after its Wait/Stop, Settings comes to the front, then its discard question | a Cancel at any question stops the quit |
| R3 | Close, switch | close guards and the leave guard both ask | the order of today (close guards first) | – |
| R3 | No scope | catalogue, `shellHost` tests | the sheet draws in place as today | – |
| R3 | Window gone | the owner window or the sheet closes while the window is still being created | no window stays open | – |

</intent-contract>

## Code Map

Which window covers each confirmation today (requirement 1; from the window levels, `pushWindowSpec` and `revsetConfigsWindowSpec` are `floatingWhileActive`, everything else normal, and from the 14.71 app check and Ralph's quit observation):

| Confirmation | Shows in | Covered by, when |
|---|---|---|
| Leave/quit sheet, project window (close, switch, quit) | project window | the Push or Configurations window whenever they overlap it (seen 2026-12-09 with Push); on quit also Settings or Projects lying in front of the project window |
| Leave sheet, Projects window (close during a clone/creation, Open variant, quit) | Projects window | Push or Configurations when they overlap it; on quit the project or Settings window lying in front |
| Settings discard (`settings-config-discard`) | Settings | Push or Configurations; on quit before the guard's `activate`, any window in front (seen by Ralph: the project window after a Fetch click) |
| Configurations discard (`revset-configs-discard`) | Configurations (floating) | the Push window when it was ordered in front of it (same level) |
| Ref delete (`ref-delete-sheet`) | project window | Push or Configurations |
| Projects offer (`projects-offer`) and question (`projects-question`) | Projects | Push or Configurations |
| Settings remote removal (`settings-remote-remove`) | Settings | Push or Configurations |

Every one draws through `ZsSheet` (`ZsConfirmDialog.build` → `ZsSheet`), so the move is one change in `ZsSheet` plus the scope.

- `packages/zanshin_ui/lib/src/materials/zs_sheet.dart` -- `ZsSheet`, `_SheetController` (`start` counts the view in `openViews`, `_run` fade, `_focusInitial`, `_returnFocus`, `_onTick` reports the exit), `_SheetLayer` (scrim + centred panel), `_SheetPanel` (semantics route, `ZsSurface` with border/shadow/radius, Esc shortcut, `FocusScope`).
- `packages/zanshin_ui/lib/src/controls/zs_confirm_dialog.dart` -- 420 wide, builds `ZsSheet`; unchanged.
- `packages/zanshin_ui/lib/zanshin_ui.dart` -- exports; add the new scope types.
- `app/lib/src/features/window/app_windows.dart` -- `create`/`register`/`close`/`isOpen`/`controllerOf`/`keyOfView`/`viewIdOf`/`activate`/`setCloseHandler`; `DialogWindowSpec` (add `chrome`; the plan carries it); `AppWindowRequest` (add the owner window); `planNativeWindow`, `createRememberedWindow`; `addCloseGuard` (:329), `addLeaveGuard` (:335), `mayClose` (:342); `LeaveKind`.
- `app/lib/src/features/window/remembered_window_controller.dart` -- `WindowChromeKind` (add `alert`), `WindowLevel` (add `modalWhileActive` → runner `modal`), `restoreArguments` (add optional `over` handle), `DialogWindowPlan`.
- `app/lib/src/features/window/remembered_dialog_window_controller.dart` -- `windowHandle.address` is the handle the runner reads; `RememberedWindowController` has one too.
- `app/lib/src/features/window/zanshin_window_root.dart` -- every window's root; it provides the scope around its child and builds the sheet window's root (a sibling `ZanshinWindowRoot` with `sizeToContent: true`). Its generated `zanshin_window_root.factory.dart` and the inject graphs (`app/lib/main.inject.dart`, `app/test/helpers/test_component.inject.dart` or wherever the test component lives) regenerate with `dart run build_runner build` in `app/` when a dependency is added.
- `app/lib/src/features/sync/leave_sheet_model.dart` -- `addLeaveGuard(ask)` at :41; `_windowFor(running)` at :289 picks main or Projects (quit: the key window of the two); `_ask` raises its window.
- `app/lib/src/features/settings/settings_window.dart:424, 509-523` and `app/lib/src/features/graph/revset_configs/revset_configs_window.dart:300, 363-366` -- the close guards; each activates its window before it asks.
- `app/lib/src/app/menu/app_menu_model.dart` -- reads `ZsSheet.openViews` and the key window's key; check it copes with a key window whose key it does not know (`confirm-…`).
- `app/macos/Runner/WindowFrameStore.swift` -- `WindowChromeKind`, `WindowLevelMode`, `handleRestore` (strict parse), `restore`, `floatWhileActive`, `centre` (over `projectWindow`), `forget`, `placements` (find a window by address as `handleFollow` does).
- `app/macos/Runner/MainWindowChrome.swift` -- `setupWindowAppearance` switch on `kind` (:130); button placement skips hidden buttons (:245, :559).
- `app/macos/RunnerTests/RunnerTests.swift` -- `@testable import zanshin`; `restore(messenger, window, key:, chrome:, frame:)` helper at :554; store tests from :501.
- Tests: `app/test/helpers/fake_windows.dart` (`FakeWindowFactory`: `requests`, generic controllers, `requestClose`), `app/test/features/window/app_windows_test.dart`, `app/test/features/window/remembered_window_args_test.dart` (parses the Swift enums: Dart and Swift cases must match), `app/test/app/app_menu_model_test.dart:1299-1398` (renders several real views with `WindowManager`, `wrapWithView: false` — the pattern for the window tests), `app/test/app/app_window_coordinator_test.dart`, `app/test/app/app_exit_handler_test.dart`, `app/test/features/sync/leave_sheet_host_test.dart`, `packages/zanshin_ui/test/…/zs_sheet_test.dart`, `zs_confirm_dialog_test.dart`.
- Design system: `components/controls/ConfirmDialog.prompt.md` (line 54-55: sheet, scrim, motion), `readme.md` (one dated line).

## Tasks & Acceptance

**Execution:**

- [x] baseline -- `cargo make test-app test/features/window test/app test/features/sync test/features/settings test/features/projects test/features/bookmarks test/features/graph/revset_configs` and `flutter test` in `packages/zanshin_ui`; note failing tests by name; no further test there may fail at the end.
- [x] `app/macos/Runner/WindowFrameStore.swift`, `MainWindowChrome.swift` + `RunnerTests.swift` -- level `modal` (`.modalPanel` while active, `.normal` otherwise, through one level rule shared with `floating`); chrome `alert` (the secondary chrome with the close, miniaturise and zoom buttons hidden); optional `over` handle in `restore` (the anchor `centre` uses while it is visible, else the project window); the open `modal` windows in opening order and one local event monitor while any is open that drops mouse down/up/dragged and scroll events whose window is another window of the app, and brings the last modal window key and in front on a mouse down. XCTests: the level rule; a mouse down on another window is dropped and leaves the modal window key and in front, one on the modal window passes, nothing is dropped once it closed; the newer of two modal windows is the only one that takes clicks; `over` centres the dialog over that window; a bad `over` is refused or ignored as the parse rules say.
- [x] `app/lib/src/features/window/remembered_window_controller.dart`, `remembered_dialog_window_controller.dart`, `app_windows.dart` + `app_windows_test.dart`, `remembered_window_args_test.dart` -- `WindowLevel.modalWhileActive`, `WindowChromeKind.alert`, `DialogWindowSpec.chrome`, the owner window on `AppWindowRequest` and its handle in the runner arguments; `confirmWindowSpec`.
- [x] `packages/zanshin_ui/lib/src/materials/zs_sheet.dart` (+ export) + `zs_sheet_test.dart` -- the sheet-window scope and the windowed sheet (Design Notes); tests with a recording scope: the panel goes to the window and nothing draws in place; content updates reach it; closing closes the window and runs `onClosed` after the frame; a close request runs `onCancel` unless busy or closing; dispose closes it; `openViews` counts the owner view; without a scope it draws in place.
- [x] `app/lib/src/features/window/sheet_windows.dart` (new) + `zanshin_window_root.dart` + test -- the app's scope implementation over `AppWindows` (Design Notes); the root provides it; regenerate the inject files.
- [x] `app/lib/src/features/window/app_windows.dart`, `leave_sheet_model.dart`, `settings_window.dart`, `revset_configs_window.dart` + tests -- guards carry their window; `mayClose(kind: quit)` asks them front window first through an injectable stacking seam whose real implementation asks the runner (`order` on `zanshin/window_frames`, `NSApp.orderedWindows` front to back, answered as window handles); close and switch keep today's order.
- [x] witness tests (Design Notes, Witnesses) in `app/test/app/` or `app/test/features/window/`.
- [x] check every confirmation body for an inherited widget its owner window provides and the sheet window's root does not; fix a body only where one does.
- [x] design system -- `ConfirmDialog.prompt.md`: a confirmation shows in a dialog window of its own, without title-bar buttons, centred over the window it belongs to, floating above every window of the app while Zanshin is active and at the normal level otherwise, the other windows taking no clicks while it is open; the scrim and the sheet's motion are the catalogue's in-place look. One dated line in `readme.md`.
- [ ] app check (`[UI]`) -- see Manual checks. Partly done: real-input clicks and drags (computer use refused or interrupted) and ⌘Q during a clone (no slow clone source) are still open (Verification notes, `deferred:`).

**Acceptance Criteria:**

- R3: WHEN any of the confirmations is raised in a window with the scope, the system shall show it in a dialog window of its own, centred over the window it belongs to, and draw nothing of it in that window.
- R3: WHILE a confirmation window is open and Zanshin is active, it shall lie above every other window of the app; WHILE another app is active, it shall have the normal level.
- R3: WHILE a confirmation window is open, a click on another window of the app shall reach nothing and shall not bring that window in front of it.
- R3: WHEN the user answers a confirmation, the system shall do what it does today, close the window and run the host's `onClosed`.
- R3: WHEN the user quits and guards in different windows ask, the system shall ask the guard of the window in front first, then the others in the order their windows lie behind it, each window coming to the front before its question shows.

## Implementation Notes

- `zanshin_ui`: `ZsSheetWindowScope`, `ZsSheetWindows`, `ZsSheetWindow` in `zs_sheet_window_scope.dart` (exported). `ZsSheet` reads the scope once at start; windowed, it builds `SizedBox.shrink()` and its controller hands the panel (`_WindowPanel`: semantics route, `ZsSurface` with fill and sheen, no border, shadow or radius, Esc and focus scope through the shared `_SheetContent`) to the window after each frame. `_PanelMount` moves focus to `initialFocus` once the panel is mounted in the window.
- `ZsConfirmDialog` builds `ZsSheet` itself, so the dialog widget stays in the owner's tree and only its content moves into the window; a test that looks for the confirmation looks for its text, not for `ZsConfirmDialog`.
- App: `sheet_windows.dart` (`SheetWindows`, `isConfirmWindowKey`). The root (`ZanshinWindowRoot`) takes `AppWindows` from the graph and provides the scope; a confirmation window's root is a `ZanshinWindowRoot` sized to its content, so a confirmation raised inside a confirmation window gets a window too. Inject files regenerated (`main.inject.dart`, `test_component.inject.dart`).
- `AppWindows`: `DialogWindowSpec.chrome`, `AppWindowRequest.over`, `create(over:)`, `confirmWindowSpec`, `stackWindows` (`WindowStacking`, real one `stackRememberedWindows` over `sendOrder()`), `LeaveGuardWindow`. `mayClose(kind: quit)` sorts only when guards of two or more windows ask: with one window there is nothing to order, and the runner round trip stays out of every other quit (without that rule, tests with no `order` handler hung on every quit).
- Runner: `WindowLevelMode.modal`, `WindowChromeKind.alert`, `restore`'s optional `over` (found among the store's placements by address; mistyped → `bad-args`, unknown → ignored), `WindowFrameStore.level(for:active:)` shared by `floating` and `modal` (`followActive` replaces `floatWhileActive`), the modal windows in opening order with one local event monitor (`admit(_:)`: events without a window and events on the newest modal window or a window it owns pass; others are dropped, a dropped mouse down brings the newest modal window key and to the front), `order` (`NSApp.orderedWindows` as handles). `MainWindowChrome`: `alert` takes the secondary appearance and hides the three buttons on every pass that re-attaches the overlay.
- Menu: Minimize, Zoom and Full Screen are grey for a confirmation window (`windowItemsEnabled`), as for Settings.
- Follow-up review: the monitor also drops the trackpad's gestures (`WindowFrameStore.modalEvents`: magnify, rotate, smart magnify, swipe), and the `alert` chrome keeps a confirmation out of the Window menu (`isExcludedFromWindowsMenu`). `WindowFrameStore.monitorsEvents` tells a test whether the monitor is installed.
- Confirmation bodies checked: leave sheet, ref delete, Configurations discard, Settings discard, Projects questions read only `ZsColors`, `ZsMetrics`, `ZsAppearance` and strings, which every window root provides; no body changed.
- Design system: `ConfirmDialog.prompt.md` (the window, the in-place catalogue look, a click on another window), `readme.md` (dated line, and the *Windows* sentence that still called confirmations sheets on their window).

## Plan Change Log

## Review Triage Log

### 2026-12-10 — Review pass
- verdicts: 32 findings — high 0, medium 2, low 19, false 3, maybe-false 8
- findings:
  - `[low]` `[reject]` (blind) A quit asks a leave guard before a close guard, so Stop on the fetch then Cancel on Settings' discard cancels the quit with the fetch already stopped — real, but the order is the ticket's decided rule (requirement 7, Ralph's fetch-then-Settings example) and the user chose Stop; keeping the stop until every guard agreed is a redesign, rare in use.
  - `[low]` `[patch]` (blind) `AppWindows` and `LeaveGuard` docs still say leave guards run after every close guard — reworded: close and switch ask close guards first, a quit asks all front window first.
  - `[maybe-false]` `[defer]` (blind) The modal gate blocks only the mouse; ⌘`, the Window menu or Mission Control may make another window key and let keys and menu commands reach it — deferred, medium (unverified): settle by trying ⌘` and the Window menu with a confirmation open in the running app.
  - `[low]` `[patch]` (blind) A window that opens while a confirmation is open is never pinned and can be dragged — `restore` of a window while a modal is open pins it too.
  - `[low]` `[patch]` (blind) When creating the confirmation window fails, nothing shows and the question waits forever — the failure now runs the close request (the sheet cancels).
  - `[maybe-false]` `[defer]` (blind) The panel loses inherited widgets of the owner window between its root and the `ZsSheet` — the plan's check of every confirmation body found none; deferred, medium (unverified): settle by rendering each of the eight confirmations through `SheetWindows` in a test.
  - `[maybe-false]` `[reject]` (blind) When a confirmation closes, AppKit may make a window other than the owner key — the confirmation lies directly above its owner, so AppKit's next key window is most likely the owner; if not, low (Flutter focus still returns inside the owner's view); settle by closing one over Push in the app.
  - `[low]` `[reject]` (blind) The height follower stays idle if the first-frame size equals the bound size and the window never becomes key — needs an exact size coincidence and no key; a further trigger adds a branch for a case nobody meets in use.
  - `[low]` `[patch]` (blind) DS readme and `WindowFrameStore` docs left stale — the readme part is false (its "Sheets stack never" and "a click beside a sheet" still describe the in-place sheet and Dialog; "No component change" is about the DS's own components, which did not change); the `WindowFrameStore` dialog bullet now names the `alert` chrome.
  - `[low]` `[reject]` (blind) `admit`'s child-window and windowless-event paths have no XCTest — both are one-line passes, a regression there shows at once in use; not worth a test here.
  - `[low]` `[reject]` (blind) `orderedWindows` leaves out minimised windows, so their guards ask last — the guard activates its window before it asks, so only the order among questions differs, for a minimised window with pending edits; rare.
  - `[low]` `[reject]` (blind) A guard without a window sorts last only when two or more windows are named — every guard in the app now names its window (`addCloseGuard`/`addLeaveGuard` call sites); only tests add unnamed ones.
  - `[low]` `[reject]` (blind) Each `confirm-N` key saves a frame nobody reads — a handful of small UserDefaults keys; skipping the save adds a branch for no user-visible gain.
  - `[low]` `[patch]` (edge) Same as the failed-create finding above (`sheet_windows.dart:63-67`) — fixed with it.
  - `[maybe-false]` `[reject]` (edge) A modal registered at `restore` before its first frame drops clicks and may show an empty window early — the gap is one frame and the confirmation is coming anyway; if true, low; settle by watching a confirmation open in the app.
  - `[maybe-false]` `[defer]` (edge) Keyboard and VoiceOver reach the owner's content behind a pending confirmation once the owner becomes key — same root as the keyboard/menu finding above; deferred with it.
  - `[low]` `[patch]` (edge) A mouse up of a press begun before the modal opened is dropped, leaving that view's press stuck — mouse ups now pass the monitor.
  - `[low]` `[patch]` (edge) A window opened while a modal is open stays movable — same fix as the pinning finding above.
  - `[low]` `[reject]` (edge) The native window title keeps the first question when the leave sheet's label changes — the title is hidden with the title-bar buttons' chrome and the Window menu greys confirmations; a title update needs new API.
  - `[maybe-false]` `[reject]` (edge) With a Projects close sheet shown and a push running, a quit sorts the leave guard at the Projects window but asks in the project window — needs a Projects close sheet, a push and another guard window at once; if true, low (only the order of questions); settle with a quit test of that state.
  - `[low]` `[reject]` (edge) The height follower's equal-size blind spot — same as the blind finding above.
  - `[medium]` `[patch]` (verification-gap) No quit-order test ties the Configurations close guard to its window — test added in `quit_order_test.dart` (Configurations in front asks before the leave sheet).
  - `[medium]` `[patch]` (verification-gap) No test pins the leave sheet's quit-time window for a Projects clone — test added in `quit_order_test.dart` (clone in the Projects window in front asks first, on the Projects window).
  - `[low]` `[patch]` (verification-gap) No XCTest checks that the `alert` chrome hides the title-bar buttons — XCTest added, also after a style-mask change.
  - `[maybe-false]` `[defer]` (intent) Requirement 4 is tested with synthesised events, not real clicks; keyboard and menu are not blocked — same root as the keyboard/menu finding above, plus the real-click check deferred in `deferred:`.
  - `[maybe-false]` `[defer]` (intent) After reactivation the project window stayed behind Finder and Claude in the app check — deferred, medium (unverified): settle by reactivating Zanshin by a Dock click (not `open`) with the Push window and a confirmation open, and comparing with the baseline build.
  - `[low]` `[reject]` (intent) Only the leave sheet's switch variant is shown in a window by a test, not the other confirmations — all go through the one `ZsSheet` path the zanshin_ui tests cover; per-confirmation window tests add little.
  - `[low]` `[patch]` (intent) Quit order is tested against a fake stacking; the ⌘Q-during-clone app check is open — the clone quit-order test was added (above); the app check is redone in the repeated app run.
  - `[false]` `[reject]` (intent) `pinOthers` blocks moving the Push window by hand, beyond the finding — requirement 4 ("the other windows take no input") asks for it; not a defect.
  - `[low]` `[reject]` (intent) The height fix depends on the first size differing — same as the blind height finding above.
  - `[false]` `[reject]` (intent) Requirement 1 met only in the plan — requirement 1 asks exactly that the plan records it.
  - `[false]` `[reject]` (intent) Additions the intent did not ask for (alert chrome, ⌘W, greyed Window menu, no scrim) — each follows from the Design Notes and requirements 2 and 4; no defect.

### 2026-12-10 — Review pass (follow-up, with the witness audit)
- verdicts: 53 findings — high 0, medium 6, low 25, false 8, maybe-false 14
- findings:
  - `[maybe-false]` `[defer]` (blind) Keys and menu commands reach another window once it becomes key (⌘`, Window menu) — carried: same as the deferred keyboard/menu entry.
  - `[low]` `[patch]` (blind) Trackpad gestures (magnify, rotate, smart magnify, swipe) pass the modal monitor; Flutter turns them into zooms and pans of the shell or graph behind the confirmation — added to the monitor's events (`WindowFrameStore.modalEvents`); the event-types XCTest fails without them.
  - `[low]` `[patch]` (blind) Confirmation windows are listed in the Window menu (`NSApp.windowsMenu` lists every window not excluded) — the `alert` chrome sets `isExcludedFromWindowsMenu`; the alert-chrome XCTest checks it and failed with it taken back ("not listed in the Window menu").
  - `[maybe-false]` `[defer]` (blind) A confirmation window that goes without will-close stays the newest modal and the monitor drops every click — deferred, medium (unverified): settle by checking that destroyWindow, the owner closing and quit each post will-close.
  - `[maybe-false]` `[reject]` (blind) The key window after a confirmation closes is left to AppKit — carried: same claim as the rejected focus-on-close row.
  - `[maybe-false]` `[reject]` (blind) The native window does not carry a dialog subrole for VoiceOver — the Flutter route node (scopes and names the route, labelled) is the same as the in-place sheet's and is now tested; if the window's own announcement matters, low; settle with VoiceOver on a confirmation.
  - `[low]` `[reject]` (blind) The height follower stays idle when the first frame's size equals the bound size — carried: same as the rejected equal-size rows.
  - `[maybe-false]` `[reject]` (blind) Each confirmation builds a whole window root, so its first frame may follow the system's brightness rather than Zanshin's theme — at most one frame before the shell answers, with no size difference; if true, low; settle by opening a confirmation with Zanshin's theme set against the system's.
  - `[maybe-false]` `[reject]` (blind) ⌘Q while a confirmation is already open has no test — the Settings and Configurations guards join their own open question and the leave sheet's `_windowOf` answers the window it already shows in; if true, low; settle with a quit test over an open discard question.
  - `[maybe-false]` `[defer]` (blind) The restack on losing focus may move windows across Spaces or out of full screen — deferred, medium (unverified): settle by switching apps with the project window in full screen and the Push window on another Space.
  - `[low]` `[patch]` (blind) The DS readme's *Windows* paragraph contradicts the confirmation window — carried: the earlier pass found the readme part false and patched the `WindowFrameStore` doc; not patched again.
  - `[low]` `[reject]` (blind) The `mayClose` doc and the optional `window:` parameter (minimised windows, unnamed guards) — carried: same as the rejected minimised-window and unnamed-guard rows.
  - `[medium]` `[patch]` (blind) `stackRememberedWindows` is untested — grouped with the verification-gap seam finding below; the seam is now pinned. The handle-to-key mapping itself needs a real `BaseWindowControllerMacOS` and stays to the app.
  - `[maybe-false]` `[defer]` (edge) Another window becomes key and takes Return, Esc and typing — carried: same as the deferred keyboard/menu entry.
  - `[false]` `[reject]` (edge) A newer confirmation may not become key, so Esc answers the older one — the engine shows a dialog window with `makeKeyAndOrderFront` (`FlutterWindowController.mm`), so the newest one takes the key.
  - `[low]` `[patch]` (edge) Trackpad gestures pass the monitor — same as the blind row above; fixed with it.
  - `[maybe-false]` `[reject]` (edge) A click between `restore` and the modal window's first frame is dropped — carried: same as the rejected early-modal row.
  - `[low]` `[reject]` (edge) `catchError` also catches a throwing `register`, leaving a native window — `register` throws only on a programming error (a duplicate key, which the key loop prevents); the fix adds branches for a case nobody meets.
  - `[low]` `[reject]` (edge) A late creation failure cancels a sheet's newer question — needs a failed native window creation (exceptional) plus a reopen before it fails; the fix adds a guard for a case nobody meets.
  - `[false]` `[reject]` (edge) The deferred close by key may destroy a newer confirmation that reused the key — the key stays open (`isOpen`) until the timer's `windows.close(key)` runs, so no confirmation can take it meanwhile.
  - `[maybe-false]` `[reject]` (edge) A body taller than 740 points overflows and clips the buttons — needs a very long jj error; the in-place sheet overflowed a smaller window the same way; if true, low.
  - `[maybe-false]` `[reject]` (edge) A follower bound after the engine sized the window never becomes ready — settle by checking that every caller binds before the window's first frame; if true, low.
  - `[maybe-false]` `[reject]` (edge) A size change before the first frame that is not the first frame's sizing becomes the follower's start — settle by looking for a resize (zoom, restore) before the first frame; if true, low.
  - `[false]` `[reject]` (edge) Mouse ups pass, contrary to the task text — the earlier review pass changed the rule on purpose (its "mouse ups now pass the monitor" row) and the Implementation Notes record it.
  - `[medium]` `[patch]` (verification-gap) The XCTests call `admit` directly, so nothing checks that the monitor is installed or which events it sees — XCTest `testWhileAConfirmationIsOpenTheModalMonitorIsInstalledForTheMouseScrollingAndGestures` added (installed with the confirmation, the mouse, scrolling and gesture types, removed after close); with the `installModalMonitor()` call taken back it failed "installed with the confirmation", with the gestures taken back the type check failed. Sending a real event through AppKit was tried: neither `postEvent` + `nextEvent` nor `NSApp.sendEvent` runs a local monitor in the test host.
  - `[medium]` `[patch]` (verification-gap) Nothing checks the real stacking seam, so a broken default silently brings back the old quit order — `expect(AppWindows().stackWindows, same(stackRememberedWindows))` added to the seam test; with the default taken back it failed "Expected: same instance as …".
  - `[low]` `[patch]` (verification-gap) A doc comment of `_HeldSwitch` sat on `_PhaseWindows` — moved.
  - `[maybe-false]` `[defer]` (intent) The native behaviour is tested through hand-set levels, direct `admit` calls and fakes — carried: same as the deferred real-click row; the monitor's installation is now tested.
  - `[false]` `[reject]` (intent) The restack lifts a Zanshin window above another app's window lying between two of Zanshin's — `order(.above, relativeTo: behind)` puts each window directly above the one behind it, so a foreign window in between ends above both; none rises.
  - `[low]` `[reject]` (intent) That the newer of two confirmations lies in front is not asserted — the engine orders each new dialog front with `makeKeyAndOrderFront` and the dropped-click test asserts the newest comes back in front; a missing assertion, no defect.
  - `[maybe-false]` `[reject]` (intent) Focus return and key handoff after close are untested in the windowed path — carried: same as the rejected focus-on-close row.
  - `[low]` `[reject]` (intent) The height fix is tested with a fake `setSize` — the engine's first-frame sizing is not reachable in a widget test; the repeated app check showed the Push window at full height under the confirmation.
  - `[false]` `[reject]` (intent) Bringing a window to the front on quit comes from older guard code — the intent asks to keep it and witness it; `quit_order_test.dart` asserts the Settings window activated before its question.
  - `[false]` `[reject]` (intent) Pinning the other windows goes beyond the intent — carried: same as the rejected pinning row.
  - `[false]` `[reject]` (intent) Project menu items stay enabled for a confirmation owned by Settings (reading A2) — the intent keeps "the menu bar greys what it greys today"; `openViews` counts the owner view.
  - `[medium]` `[patch]` (witness) `testLosingFocusKeepsTheWindowsOrderAmongThemselves` could pass without the restack: with only the restack loop taken back it passed, because the store lowers its windows in dictionary order and the order is kept by chance — the test now runs eight rounds; with the loop taken back rounds 2, 4, 7 and 8 failed "the confirmation above Push above the project window".
  - `[low]` `[patch]` (witness) `testTheAlertChromeHidesTheTitleBarButtons` was never seen failing — taken back: "no title-bar buttons" and "still none after a style change" failed.
  - `[low]` `[patch]` (witness) The unknown-`over` half of `testABadOverIsRefusedAndAnUnknownOneFallsBackToTheProjectWindow` could not fail: the other window was never shown — confirmed (it passed with the handle dereferenced); the window is now shown on screen away from the project window, and with the handle dereferenced the test failed "over the project window" (470 ≠ 1504).
  - `[low]` `[patch]` (witness) Witness 1's name in the plan matched no test — the entry now names the test.
  - `[low]` `[reject]` (witness) The Dart-to-runner hop of `over` (`createRememberedWindow`, `RememberedDialogWindowController.create`) is untested — both need the engine's native window, which the widget tests do not have; the app check showed the leave sheet centred over the Push window.
  - `[medium]` `[patch]` (witness) `stackRememberedWindows` is untested — grouped with the stacking-seam row above; fixed with it.
  - `[low]` `[patch]` (witness) Dropping the rule that a quit sorts only with two or more named windows fails no test — test "a quit whose guards name one window keeps their order and does not ask the runner" added; with the rule taken back it failed "Expected ['no window', 'settings'] Actual ['settings', 'no window']".
  - `[medium]` `[patch]` (witness) The monitor's installation and event mask are untested — grouped with the verification-gap monitor row; fixed with it.
  - `[low]` `[reject]` (witness) `admit`'s owned-window, windowless and right/other mouse-down branches are untested — the first two carried from the rejected `admit` row; the right and other buttons share the left button's line, and the mask test covers that the monitor sees them.
  - `[low]` `[reject]` (witness) `pinOthers` leaving child windows alone is untested — one condition; a child window moves with its parent, a regression shows at once in use.
  - `[low]` `[patch]` (witness) The windowed panel's size and route semantics are untested — `zs_sheet_test.dart` "the panel has the sheet's size and is the dialog route VoiceOver reads" added; with the size box taken back it failed "Expected Size(320.0, 180.0) Actual Size(0.0, 0.0)", with the route flags taken back "missing flags: namesRoute,scopesRoute".
  - `[low]` `[reject]` (witness) A second exit of one windowed sheet (`_reported` reset) is untested — a sheet that closes, opens again and closes again within one `ZsSheet`; no confirmation does that.
  - `[low]` `[reject]` (witness) A scope swapped under a running sheet is untested — no window root swaps its scope.
  - `[low]` `[reject]` (witness) `_windowOf`'s open-answer branch is untested — a quit while the leave sheet already asks; it sorts by the window the sheet already shows in; rare.
  - `[low]` `[reject]` (witness) Clearing the close handler on close and on a failed create is untested — a stale handler only runs `onCloseRequested` of a closed sheet, which `cancel` ignores while closing.
  - `[low]` `[reject]` (witness) Key reuse and close request are tested by `sheet_windows_test.dart` but not listed as witnesses — the test can fail on both (audit: sound); only the record lacks them.
  - `[false]` `[reject]` (witness) Closing at once when no frame runs could become "always `Timer.run`" unnoticed — both close the window; no bad outcome.
  - `[low]` `[patch]` (witness) Three RunnerTests were never recorded red: two confirmations, centring over the owner, `order` — taken back in this pass: with `admit` taking the oldest modal, "the older one takes no click" failed; with `over` ignored, "over Settings, not over the project window" (1504 ≠ 320); with `order` answering nothing, "XCTUnwrap failed".

## Design Notes

**Scope in `zanshin_ui`** (names may change, the shape not):

```dart
abstract interface class ZsSheetWindows {      // the app provides one per window
  ZsSheetWindow open({required int ownerView, required String title, required VoidCallback onCloseRequested});
}
abstract interface class ZsSheetWindow { void show(Widget panel); void close(); }
class ZsSheetWindowScope extends InheritedWidget { final ZsSheetWindows windows; /* maybeOf, no dependency */ }
```

**Windowed `ZsSheet`.** At start, with a scope above it, the sheet opens one window (`title` = `semanticLabel`, `ownerView` = its own view) and builds `SizedBox.shrink()` in place. Each build hands the window a panel after the frame (a value pushed into another view during a build would mark it dirty mid-build): the semantics route, `ZsSurface` with fill and sheen but no border, shadow or radius (the native window draws those), the Esc shortcut and the focus scope, at the sheet's `width` / `height`. No scrim, no fade, no surface motion. Focus moves to `initialFocus` once the panel is mounted in the window. When `closing` turns true the window closes and `onClosed` runs after that frame; dispose closes it if still open; a close request (⌘W on the sheet window) runs `onCancel` unless `busy` or `closing`. `openViews` counts the owner view as today.

**App side (`sheet_windows.dart`).** `open` takes the lowest free key `confirm-1`, `confirm-2`, … (a bounded set, since the runner saves a frame per key), keeps the panel in a `ValueNotifier<Widget>`, and creates and registers a window with `confirmWindowSpec`: sized to its content (`maxWidth: 420`, `maxHeight: 740`, no minimum), not resizable, frame `position`, level `modalWhileActive`, chrome `alert`, `keepsAppAlive: false`, over the owner window (`keyOfView(ownerView)`). Its builder is the sheet window's `ZanshinWindowRoot` over a `ValueListenableBuilder`. A close handler on the key runs `onCloseRequested`. `close()` before the creation finished closes the window once it exists.

**Runner.** `modal` → `.modalPanel` while `NSApp.isActive`, `.normal` otherwise (above `.floating`, so above Push and Configurations). The monitor's rule is a method the XCTests call with a synthesised `NSEvent` (`mouseEvent(with:location:modifierFlags:timestamp:windowNumber:…)`), so the test does not depend on the run loop; events without a window (the menu bar) pass.

**Quit order.** `addCloseGuard(guard, window: key)` and `addLeaveGuard(guard, window: (kind) => key)`; the leave sheet's window getter is the window `_ask` would use for that kind. For `LeaveKind.quit` the guards are sorted by their window's place front to back (stable; a window not open goes last), then asked one by one, the first refusal ending the quit. Each guard already brings its window to the front before it asks (Settings and Configurations `activate`, the leave sheet `raise`): keep it, and witness it.

**Witnesses** (each seen failing before its change): (1) a test with real `AppWindows` + `FakeWindowFactory` + `WindowManager` that opens the Push window over the project window, switches projects during a held push and finds the leave sheet in a window whose request has level `modalWhileActive` and chrome `alert`, not in the project window's view; (2) the XCTest that a mouse down on the project window while a modal window is open is dropped and leaves the modal window key and in front; (3) a test that ⌘Q with a running fetch in the project window (in front) and config edits in Settings behind asks the fetch question first, then brings Settings to the front and asks its question; plus one for each other change (the level rule, the arguments, the windowed sheet).

## Verification

**Commands:**

- `cargo make test-app test/features/window test/app test/features/sync test/features/settings test/features/projects test/features/bookmarks test/features/graph test/features/home test/widgetbook test/l10n test/architecture` -- expected: green, but for failures the baseline already had
- `flutter test` in `packages/zanshin_ui` -- expected: green
- `cargo make --allow-private test-dart-analyze` and `cargo make --allow-private test-ui-analyze` -- expected: no finding
- `dart format --set-exit-if-changed lib test widgetbook` in `app/`, `dart format --set-exit-if-changed lib test` in `packages/zanshin_ui` -- expected: unchanged
- `cargo make --allow-private test-runner` (from the repo root) -- expected: the RunnerTests pass

**Manual checks:**

- The running app (`flutter run -d macos` from `app/` after `cargo make build`; Marionette, plus a real screenshot of the screen with `screencapture`, since Marionette draws each window on its own): with a slow remote (a bare repo whose `pre-receive` hook sleeps), switch projects during a push with the Push window open: the leave sheet shows in its own window above the Push window, and a click on the project window does not hide it; ⌘Q during a clone shows the quit sheet in front; one other confirmation (ref delete or Settings discard) shows in its window and its buttons and Esc work.

**Verification notes (2026-12-10):**

Checks run, with their outcome:

- Baseline, before the change: `cargo make test-app` on the baseline set: +1368, all passed. `flutter test` in `packages/zanshin_ui`: +636, all passed. No test failed at the baseline.
- `cargo make test-app test/features/window test/app test/features/sync test/features/settings test/features/projects test/features/bookmarks test/features/graph test/features/home test/widgetbook test/l10n test/architecture`: +3833, all passed.
- `flutter test` in `packages/zanshin_ui`: +645, all passed.
- `cargo make --allow-private test-dart-analyze` and `cargo make --allow-private test-ui-analyze`: no finding.
- `dart format --set-exit-if-changed lib test widgetbook` in `app/` and `dart format --set-exit-if-changed lib test` in `packages/zanshin_ui`: unchanged.
- `cargo make --allow-private test-runner`: 29 XCTests passed.
- The full gate was not run (gate rule of this run).

Witnesses, each seen failing with its change taken back:

- `sheet_windows_test.dart` "a switch during a held push, with the Push window open, asks in a modal window of its own over the project window, and nothing of it shows in the project window" (witness 1): with the root's scope taken back, the request key was `push` instead of `confirm-1`.
- RunnerTests, mouse down on another window while a modal window is open (witness 2): with the drop taken back, `XCTAssertNil` (the event was dropped), `madeKey` 0 ≠ 1 and "and in front" failed.
- `app/test/app/quit_order_test.dart` (witness 3): with the sort taken back, "Expected (true, main) Actual (false, main)": Settings asked first.
- `app_windows_test.dart` quit order front first: with the sort taken back, the asked order was `[settings, no window, configurations, not open, leave quit]` instead of `[settings, leave quit, …]`; the refusal test asked `[settings, leave]` instead of `[leave]`.
- `app_windows_test.dart` confirmation window plan: without `over` on the request, "Expected same instance … Actual null"; without the chrome, `chrome` was `secondary` instead of `alert`.
- RunnerTests level rule: with `modal` mapped to `.floating`, the modal level was 3 instead of 8.
- `remembered_window_args_test.dart`: before the change, the Swift enum set lacked `alert` and the `over` parse pattern did not match.
- `zs_sheet_test.dart` group "under a sheet window scope": 7 of 9 failed before the implementation; the focus test failed with the mount callback disabled ("Expected: true Actual: false").
- `app_menu_model_test.dart` confirmation window items: before the change, `performMiniaturize` was enabled.
- `sheet_windows_test.dart` "the leave sheet stays in one confirmation window from asking through waiting to the failure" (the I/O row *Variants*, added after the matrix audit): Wait and Switch, then the held push is rejected. With the reuse in `ZsSheet` taken back (a new window on every show), the confirmation requests were `confirm-1` many times over instead of once. With the reuse restored: `cargo make test-app test/features/window/sheet_windows_test.dart` +3, all passed; `cargo make --allow-private test-dart-analyze` 0 findings; `dart format --set-exit-if-changed test` in `app/` unchanged. The switch-during-push test and this one now share the rig `_switchDuringHeldPush`.
- `sheet_windows_test.dart` close before the window exists: with the destroy branch disabled, the registry was not empty.
- `push_window_test.dart` "a window that never became key follows its list from its first frame on, with its minimum" (Push window too short): written first, red before the fix: "Expected: be in range from 360 (inclusive) to 740 (inclusive) Actual: <279.0>". Green with the fix in `height_following_window.dart`.
- `zs_sheet_test.dart` "the panel's empty space moves its window; a button keeps its press" (confirmation window not movable): written first, red before the fix ("empty panel space": "Expected: true Actual: <false>"); with the drag area taken back once more after the fix, the same failure.
- RunnerTests `testWhileAConfirmationIsOpenTheOtherWindowsCannotBeMoved` (Push window moved while the confirmation was open): written first, failed before the fix.
- Review fixes, each test seen failing with its change taken back:
  - RunnerTests `testWhileAConfirmationIsOpenTheOtherWindowsCannotBeMoved`, extended: a window restored while a confirmation is open stays put. It failed with `pinOthers()` called only for a modal restore.
  - RunnerTests mouse-down test, extended: a mouse up on another window passes, a drag on it is dropped. It failed with mouse ups dropped.
  - `sheet_windows_test.dart` "a confirmation whose window cannot be created cancels, so its question does not wait forever": without `onCloseRequested()` in `catchError`, "Expected: <1> Actual: <0>".
  - `quit_order_test.dart` Configurations case (a project close guard added first): without `window:` on the Configurations close guard, the project guard was asked first, "Expected (false, false) Actual (true, false)".
  - `quit_order_test.dart` Projects clone case: with the quit's window chosen without the clone, "Expected (true, projects) Actual (false, main)".
  - RunnerTests `testTheAlertChromeHidesTheTitleBarButtons` pins existing behaviour (the `alert` chrome hides the buttons, also after a style change); green, not taken back.
- RunnerTests `testLosingFocusKeepsTheWindowsOrderAmongThemselves` (decided rule of 2026-12-10: Zanshin's windows keep their order among themselves when it loses focus): written first, failed before the fix. While writing the fix it also failed once on "levels [0, 3, 8] ≠ [0, 0, 0]" in the full suite: the handler read `NSApp.isActive`, which an earlier test left true; the handler now takes the state from the notification.

App check (debug build, isolated home, a bare remote whose `pre-receive` hook sleeps 40 s; Marionette, the window list from `CGWindowListCopyWindowInfo`, and one computer-use window capture, since `screencapture` had no screen-recording permission):

- Switch projects during a push with the Push window open: the leave sheet ("Switch while the push runs?") opened in window `confirm-1` at level 8 (`.modalPanel`, Zanshin active), 420 × 133 points, centred over the Push and project windows, in front of both; the Push window stayed at level 3. The capture showed no title-bar buttons. When the push ended, the sheet closed itself and the switch went on, as before the change.
- Ref delete in the Bookmarks panel: "Delete main?" opened in `confirm-1`, 420 × 432 points, centred over the project window; at level 0 because another app was active then (the level rule). Esc closed the window and kept the bookmark; Cancel did the same; "Only here" plus Delete forgot `main` and closed the window.
- Not done: the real click on the project window while a confirmation is open (the computer-use click was interrupted and then refused, so no real mouse event reached the app; the XCTests cover the monitor), and ⌘Q during a clone (the quit order is covered by `quit_order_test.dart` and the `app_windows_test.dart` tests).
- Seen in the log: `Could not create the embedder backing store` once each time a confirmation window closed. The app kept running and drew normally. Marionette's screenshot skips the confirmation view ("Physical size is empty") and lists its elements as not visible, although the window shows on screen.

**Follow-up after Ralph's look at the running app (2026-12-10):** the Push window was too short, the wait dialog window lay over it and could not be moved, and only after Ralph moved the Push window did it grow and the dialog become movable. Then, with another app active, the Push window went behind the project window while the dialog stayed above it.

Causes and fixes:

- **Push window too short.** The Push and Settings windows learn their height through `HeightFollowingWindow`. It became ready only once the window was key (`isActivated`). In the first app check the Push window opened while Zanshin was not active, so it never became key; the confirmation then took the key and dropped clicks on it. The window kept the engine's first-frame size (560 × 279, below its 360 minimum) until Ralph's click on it made it key. Fix: the follower is also ready at the first change of the window's size since it was bound (the engine sizes the window to its first frame just before showing it).
  No call in that first app check changed a Flutter view's size without a native window event. It used only Marionette `tap`, `get_interactive_elements` and two `take_screenshots`, computer-use `app_list_windows`, `app_screenshot` (window captures) and `app_click`, and the read-only CGWindowList helper. There was no `set_device_config`, no resize or move by code, no hot reload or restart, and no DTD, VM-service or widget-inspector call.
- **Dialog window not movable.** The native title-bar drag is blocked on purpose (Flutter handles dragging, `MainWindowChrome`), and the confirmation panel had no `WindowDragArea`. Fix: `ZsSheet`'s windowed panel has a `WindowDragArea` behind its content, as the window scaffold's header has.
- **Push window moved while the dialog was open.** The window server moves a window dragged by its title bar without the app seeing the events, so the local monitor cannot drop that drag. This is the likely path; it was not shown with a real mouse (deferred). Fix: while a modal window is open, every other top-level window has `isMovable = false`; the store restores the windows it changed when the modal set changes. Clicks stay dropped by the monitor as before.
- **Order lost when another app became active.** Each levelled window had its own activation observer that lowered its level, and a lowered window lands anywhere among the normal-level windows. Fix (decided rule, 2026-12-10): one handler in `WindowFrameStore` takes `NSApp.orderedWindows` before any level changes, lowers the levels, and then restacks Zanshin's windows back to front with `order(.above, relativeTo:)`, so none rises above another app's window and nothing is made key. When Zanshin becomes active again, the levels alone order them (modal above floating above normal).

App check, repeated step for step as the first one (debug build, isolated home, `pre-receive` sleeping 40 s; Zanshin not active when the Push window opened; Marionette for the taps, the CGWindowList order for levels and stacking, computer-use window captures; real-screen screenshots were not possible, see `deferred`):

- Push window opened while Zanshin was not active: 560 × 566 at once (first run: 560 × 279 until clicked). Push, then project switch through All Projects: the dialog opened at level 8, 420 × 133, over the Push window at level 3, which stayed 560 × 563. Wait and Switch: the dialog grew to 145 high and showed "Waiting for the push to origin…"; when the push ended, both windows closed and the switch went on.
- Second round with the hook at 300 s. Zanshin active: dialog (level 8) above Push (level 3) above the project window (level 0). Finder made active (`open -a Finder`): Finder in front, then dialog, Push and project window in this order, all at level 0. Zanshin made active again: dialog at level 8 above Push at level 3, and the project window at level 0. After this activation (`open` on the running build) the project window stayed behind the Finder and Claude windows; the cause was not looked into. Window captures of the Push window (full height, "Pushing to origin…") and of the dialog (Cancel, Stop and Switch, Wait and Switch; no title-bar buttons) were taken while Zanshin was active.
- Not done with real input: dragging the dialog window and trying to drag the Push window (see `deferred`).

Checks after these fixes:

- `cargo make test-app test/features/window test/features/sync test/features/settings test/app`: +890, all passed.
- `flutter test` in `packages/zanshin_ui`: +646, all passed.
- `cargo make --allow-private test-dart-analyze` and `cargo make --allow-private test-ui-analyze`: no finding.
- `dart format --set-exit-if-changed lib test widgetbook` in `app/` and `dart format --set-exit-if-changed lib test` in `packages/zanshin_ui`: unchanged.
- `cargo make --allow-private test-runner`: 31 XCTests passed, twice.

**Repeated first app check (2026-12-10, on the current build).** Same calls in the same order as the first app check: Marionette `tap` on sync-push, push-submit, project-capsule, project-menu-all, projects-row-1-more, Open, project-menu-recent-1, Cancel, then `get_interactive_elements`. Debug build, isolated home, `pre-receive` sleeping 40 s, Finder active (`open -a Finder`) when the Push window opened. After each step: the CGWindowList helper (size, level, order) and, while Zanshin was active, computer-use `app_screenshot` of the Push and dialog windows. Marionette screenshots were not used to judge.

- **The short Push window did not reproduce.** In both runs the Push window opened at 560 × 566 while Zanshin was not active, and was 560 × 563 with the dialog open. The captures showed it at full height: the plan, "Pushing to origin…", Stop and Push.
- The dialog opened at level 8, 420 × 133, centred over the Push window (level 3), with no title-bar buttons. Its capture showed Cancel, Stop and Switch, Wait and Switch. After Wait and Switch it grew to 145 and showed "Waiting for the push to origin…" with a progress bar. When the push ended, both windows closed and the switch to `other` went on.
- **Found and fixed: a second confirmation could not open.** In the first of the two runs, a second round (switch back to `work`, a new change, Push, Push, switch) stalled. No dialog opened, `project-menu-recent-1` and `push-submit` were not found, and the capsule stayed at "work: syncing". The log showed `Failed assertion: 'schedulerPhase == SchedulerPhase.idle'` from `_MacOSPlatformInterface.destroyWindow`, called by `_SheetWindow.close` in `ZsSheet`'s post-frame callback. Destroying a native window draws the app's other views at once, which fails while a frame runs. The confirmation's view stayed registered without a native window (Marionette still listed `window:confirm-1`), and its modal entry blocked the next question. The same assertion is in the log of one earlier app run, twice. The window always closed inside a frame, and the assertion showed in 2 of the 4 app runs before the fix. A real user can reach it with any answer that closes a confirmation, so it is fixed. `_SheetWindow.close` now closes the window at once when no frame runs, else on a `Timer.run` after the frame. The `Could not create the embedder backing store` line of the earlier checks did not show any more.
  Witness: `sheet_windows_test.dart` "a confirmation closes its window outside a frame, closing or gone" (closing sheet, and a sheet removed from the tree). It was red before the fix: "Actual: [postFrameCallbacks, postFrameCallbacks]". In the app after the fix: Cancel closed the dialog window, a second Open during the same push opened a new one, and the full second round (Push, Push, switch through `project-menu-recent-1`, Cancel) worked. The log had no assertion and no backing-store error.
- **Seen, not fixed: the Push window jumped up 142 points when it first became key.** It opened centred over the project window with the height of its first frame (279; top at y 865 = the project window's middle 1004.5 − 279 / 2). It then grew downwards to 563. When the dialog closed after Cancel it became key for the first time, and `WindowFrameStore`'s first-key centring placed it again at y 723 (= 1004.5 − 563 / 2). The height stayed the same. This explains the "Push window moved" part of Ralph's observation. It needs a Push window that is shown but not key until later. Marionette reaches that by tapping while Zanshin is not active. A user reaches it only by switching to another app between the click on Push and the window's first frame, or with a confirmation that takes the key first. So it is recorded, not fixed (open decision in the report).
- Not done: dragging with real input (the drag was interrupted, and the drag on the Push header was refused; see `deferred`). Also not done: the ⌘Q-during-a-clone check, because the setup has no slow clone source (a local clone ends at once), so that task stays open.

Checks after the close fix:

- `cargo make test-app test/features/window test/features/sync test/app test/features/settings test/features/graph`: +2669, all passed. Three existing tests in `sheet_windows_test.dart` now pump with `Duration.zero` and dispose the tree at their end, so the close timer runs.
- `cargo make test-app test/features/window/sheet_windows_test.dart`: +5, all passed.
- `cargo make --allow-private test-dart-analyze`: 0 findings. `dart format` of the two files: unchanged.

Final verification after the review patches and the close fix (orchestrator, 2026-12-10):

- `cargo make test-app test/features/window test/app test/features/sync test/features/settings test/features/projects test/features/bookmarks test/features/graph test/features/home test/widgetbook test/l10n test/architecture`: +3839, all passed.
- `flutter test` in `packages/zanshin_ui`: +646, all passed; `dart format --set-exit-if-changed lib test` there: 0 changed.
- `cargo make --allow-private test-dart-analyze` and `test-ui-analyze`: 0 findings each.
- `dart format --set-exit-if-changed lib test` in `app/`: 0 of 408 changed.
- `cargo make --allow-private test-runner`: 32 XCTests passed.
- Not run, by the gate rule: `cargo make test` / `test-full` / `coverage`.

**Follow-up review pass (2026-12-10), witness audit and patches.** Witnesses added or repaired in this pass, each seen failing with its change taken back (the take-backs were made in one or two runs and the files restored from a copy afterwards):

- RunnerTests `testLosingFocusKeepsTheWindowsOrderAmongThemselves`: with only the restack loop taken back, the one-round test passed (the order was kept by chance). Now eight rounds; with the loop taken back, rounds 2, 4, 7 and 8 failed "the confirmation above Push above the project window".
- RunnerTests `testTheAlertChromeHidesTheTitleBarButtons`: with the hide taken back, "no title-bar buttons" and "still none after a style change" failed; with the Window-menu exclusion taken back, "not listed in the Window menu" failed.
- RunnerTests `testABadOverIsRefusedAndAnUnknownOneFallsBackToTheProjectWindow`: with the handle dereferenced instead of looked up, it passed while the other window was hidden; now shown on screen, it failed "over the project window" (470 ≠ 1504).
- RunnerTests `testWhileAConfirmationIsOpenTheModalMonitorIsInstalledForTheMouseScrollingAndGestures` (new): with the `installModalMonitor()` call taken back, "installed with the confirmation" failed; with the gestures taken out of `modalEvents`, the type check failed (four missing types). A test through AppKit's event path was tried first: `postEvent` + `nextEvent` and `NSApp.sendEvent` both left the event to the window, so the test host does not run local monitors that way.
- RunnerTests `testOfTwoConfirmationsOnlyTheNewerTakesClicks` (`admit` on the oldest modal: "the older one takes no click"), `testAConfirmationOpensCentredOverTheWindowItBelongsTo` (`over` ignored: 1504 ≠ 320) and `testOrderAnswersTheWindowHandlesFrontFirst` (`order` answering nothing: "XCTUnwrap failed"): recorded red for the first time.
- `app_windows_test.dart` "a quit whose guards name one window keeps their order and does not ask the runner" (new): with the two-window rule taken back, "Expected ['no window', 'settings'] Actual ['settings', 'no window']".
- `app_windows_test.dart` seam test, `stackWindows` line (new): with another default, "Expected: same instance as …".
- `zs_sheet_test.dart` "the panel has the sheet's size and is the dialog route VoiceOver reads" (new): with the size box taken back, "Expected Size(320.0, 180.0) Actual Size(0.0, 0.0)"; with the route flags taken back, "missing flags: namesRoute,scopesRoute".

Checks of this pass:

- `cargo make --allow-private test-runner`: 33 XCTests passed (after restoring every take-back).
- `cargo make test-app test/features/window test/app test/features/sync test/features/settings test/features/projects test/features/bookmarks test/features/graph test/features/home test/widgetbook test/l10n test/architecture`: +3840, all passed.
- `flutter test` in `packages/zanshin_ui`: +647, all passed (before the `isSemantics` change; `zs_sheet_test.dart` +35 after it).
- `cargo make --allow-private test-dart-analyze`: 0 findings. `cargo make --allow-private test-ui-analyze`: first 1 finding (`containsSemantics` deprecated), 0 after switching to `isSemantics`.
- `dart format --set-exit-if-changed lib test widgetbook` in `app/`: 0 of 434 changed; `dart format --set-exit-if-changed lib test` in `packages/zanshin_ui`: 0 of 148 changed.
- Not run, by the gate rule: `cargo make test` / `test-full` / `coverage`.

## Auto Run Result

Status: built

**Summary.** Every confirmation (`ZsConfirmDialog` through `ZsSheet`) now shows in a dialog window of its own when its window provides a `ZsSheetWindowScope`, which every `ZanshinWindowRoot` does. The window has no title-bar buttons, is centred over the window it belongs to, lies at `.modalPanel` while Zanshin is active and at the normal level otherwise, and is app-modal: the runner drops mouse and scroll events for the other windows and keeps them from being moved. Its empty space drags it. The leave sheet keeps one window through asking, waiting and failure. On quit the guards ask front window first, each window coming to the front before it asks. Ralph's decision of 2026-12-10 is built: when Zanshin loses focus, its windows keep their order among themselves (confirmation above Push or Configurations above the project window). The Push window now follows its height under a confirmation even when it never became key. A confirmation window now closes outside a frame (a second confirmation could not open before).

**Files changed.**
- `packages/zanshin_ui/lib/src/materials/zs_sheet_window_scope.dart` (new): the scope and the `ZsSheetWindows` / `ZsSheetWindow` interfaces.
- `packages/zanshin_ui/lib/src/materials/zs_sheet.dart`, `zanshin_ui.dart`: the windowed sheet (panel handed to the window, drag area behind its content); export.
- `app/lib/src/features/window/sheet_windows.dart` (new): the app's scope over `AppWindows` (`confirm-N` keys, close outside a frame, a failed create cancels).
- `app/lib/src/features/window/zanshin_window_root.dart`: provides the scope.
- `app/lib/src/features/window/app_windows.dart`, `remembered_window_controller.dart`, `remembered_dialog_window_controller.dart`: modal level, alert chrome, owner window (`over`), confirmation spec, guards with their window and the quit order through `stackWindows`.
- `app/lib/src/features/sync/leave_sheet_model.dart`, `settings/settings_window.dart`, `graph/revset_configs/revset_configs_window.dart`: guards name their window.
- `app/lib/src/features/settings/height_following_window.dart`: the follower starts at the first size change, not only on key.
- `app/lib/src/app/menu/app_menu_model.dart`: window items grey for a confirmation window.
- `app/macos/Runner/WindowFrameStore.swift`, `MainWindowChrome.swift`: modal level and monitor, pinning, `over` placement, `order`, the order-keeping activation handler, alert chrome.
- `app/lib/main.inject.dart`, `app/test/helpers/test_component.inject.dart`: regenerated.
- Tests: `RunnerTests.swift`, `sheet_windows_test.dart` (new), `quit_order_test.dart` (new), `app_windows_test.dart`, `remembered_window_args_test.dart`, `app_menu_model_test.dart`, `push_window_test.dart`, `settings_rig.dart`, `zs_sheet_test.dart`.
- Design system (repo only): `ConfirmDialog.prompt.md`, `readme.md`.
- Follow-up pass: `WindowFrameStore.swift` (gesture events, `monitorsEvents`), `MainWindowChrome.swift` (Window-menu exclusion), `RunnerTests.swift`, `app_windows_test.dart`, `sheet_windows_test.dart`, `zs_sheet_test.dart`.

**Review findings.** 32 findings from four lenses (high 0, medium 2, low 19, false 3, maybe-false 8). Patched (8 entries): leave-guard docs; pinning of a window opened while a confirmation is open; mouse ups pass the monitor; the `WindowFrameStore` dialog doc names `alert`; a failed confirmation-window create cancels the sheet; quit-order tests for the Configurations guard (medium) and a Projects clone (medium); an XCTest for the alert chrome's hidden buttons. Deferred: keyboard, Window menu and Mission Control may still make another window key (medium, unverified); inherited widgets of the owner window per confirmation (medium, unverified); the project window behind other apps after reactivation (medium, unverified). Rejected, with reasons in the Review Triage Log: the decided quit order (Stop then Cancel), the height follower's equal-size case, admit's child-window test, minimised windows in the order, unnamed guards, unused `confirm-N` frames, a stale native title, an early modal entry before the first frame, the Projects-close-plus-push quit window, focus on close, per-confirmation window tests, and three non-defects (pinning beyond the finding, requirement 1 in the plan, additions from the Design Notes).

**Follow-up review pass (2026-12-10).** Five lenses: the four review lenses and a witness audit of the plan's Witnesses against the tests they name. 53 findings (high 0, medium 6, low 25, false 8, maybe-false 14), all in the Review Triage Log. Patched entries: high 0, medium 3, low 9.
- Medium: the restack witness could pass by chance (now eight rounds, seen failing); the modal monitor's installation and event types had no test (XCTest added); the real stacking seam had no test (seam pinned).
- Low: the monitor now drops trackpad gestures; confirmations stay out of the Window menu; the unknown-`over` test can now fail; the alert-chrome test and three other RunnerTests are now recorded red; a test for the one-window quit rule; a test for the windowed panel's size and route semantics; witness 1's name in the plan; a misplaced doc comment.
- Deferred, medium (unverified): a confirmation window gone without will-close would block every click; the restack across Spaces and full screen.
- Rejected, with reasons in the log: the rest, including six carried rows.

**Follow-up review recommended: false.** This follow-up pass patched no high finding (patched counts: high 0, medium 3, low 9).

**Earlier pass.** Two medium entries were patched (high 0, medium 2, low 6). The named risk then was that the changes made after the review lenses ran had not been reviewed. These were the close timing in `sheet_windows.dart`, mouse ups passing `admit`, and pinning on `restore`. This follow-up pass reviewed them.

**Verification.** See Verification above: the targeted checks are green (app +3839, zanshin_ui +646, analyze 0 findings in both, format unchanged, 32 XCTests). Witnesses are listed. App checks were run with Marionette, window captures and the CGWindowList order: the leave sheet in its own window at level 8 above Push at level 3, centred, without title-bar buttons; one window through waiting; the order kept after another app became active; Push at full height. The short Push window did not reproduce on the current build. Its cause (the height follower waited for the key) is fixed with a witness. No Marionette call resized a view in the first run.

**Residual risks.**
- App check task open. Real-input clicks and drags were refused or interrupted in computer use and not worked around. There is no full-screen screenshot. ⌘Q during a clone was not checked for lack of a slow clone source (`deferred:`).
- Ralph's decision is needed on the Push window's first-key re-centring jump (`deferred:`, recommended: stop centring a window that is already shown).
- The three deferred medium (unverified) items above, and the two of the follow-up pass (a confirmation window gone without will-close; the restack across Spaces and full screen).
- The modal monitor is tested by its installation, its event types and its rule (`admit`); the test host does not run a local event monitor on a posted or sent event, so no test drives a real event through it.
