---
title: 'A Push or Settings window that grows keeps its buttons on the screen'
type: bugfix
ticket: '95'
created: '2026-12-12'
status: built
baseline_revision: '2af289a99ea5fab211c3dc091823f934107f6c18'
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
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-a-push-or-settings-window-that-grows-keeps-its-buttons-on-th.md
warnings: [oversized]
deferred:
  - summary: >-
      Calling an open Push or Settings window again while the project window is on a lower display moves the dialog
      there at its old height, so its footer can end up below the screen.
    evidence: |-
      `handleFollow` calls `centre`, which limits the height of `full` windows only and puts the title bar first when
      the window is too high. The window does not grow, so the new rule does not run. Example: Push with a long list at
      zoom 150 is 1110 high on a 3008 x 2005 display; the built-in display has 1085. Read in the code, not seen in the
      app; it was so before this change. A limit set there must reach the Dart follower as the window's answer, or the
      follower takes it for a resize by the user.
    location: >-
      app/macos/Runner/WindowFrameStore.swift, handleFollow and centre
    severity: medium
    resolved: >-
      2026-12-12 — fixed (plan-14-95-closing-run, commit a499fa9e): a window called onto a lower display is limited to
      that display's visible area and goes on following its content.
---

<intent-contract>

## Intent

**Traces:** R3

**Problem:** A dialog window sized to its content keeps its top edge and grows downwards without a limit. On the laptop display the Push window's Cancel and Push buttons end up below the screen.

**Approach:** When such a window grows past the bottom of its display's visible area, the runner moves it up and keeps its height. Only when the display is too low for the whole window is the height limited; the window then shows its footer and scrolls its content, and its height goes on following the content.

## Boundaries & Constraints

**Always:**

- The rule holds for every dialog window sized to its content (runner frame mode `position`): Push, Settings, the confirmations.
- Unchanged: a window on screen does not move when it first becomes key; the project window's remembered frame; the sizes the other windows remember; a window that grows with room below keeps its top edge.
- The plan records a dialog window's frame before and after it grows past the bottom of the visible area (reproduce first).
- Comments name no story or ticket and say why, in plain language. Files are edited with Edit/Write only.
- `git commit` is not the implementer's job: leave the changes in the working tree.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**

- Where a window opens the first time. A window the user moved beyond the edge, as long as it does not grow. The frame of a window the user resized or zoomed.
- A change in the Flutter engine, a new platform channel method, a new dependency.
- Story 14.92 (focus after a window closes: `keyFrontmost` and its tests).
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R3 / 2, 3 | Grows past the bottom | `position` dialog on screen near the bottom edge; its content asks for more height, less than the visible area has | Bottom edge inside the visible area, height as asked | none |
| R3 / 4 | Display too low | The content asks for more than the visible area's height | Window exactly as high as the visible area and inside it | none |
| R3 / 5 | Buttons in a low screen | Push, Settings and a confirmation, limited as above | Footer buttons inside the window; the content scrolls; no overflow error | none |
| R3 / 5 | Still follows | A limited Push window; the list gets short, then long again | The window shrinks to the content, then grows to the limit again; the limit is not read as a resize by the user | none |
| R3 / 6 | Room below | Grows and stays inside the visible area | Top edge kept | none |
| R3 / 7 | Shrinks again | A window that was moved up shrinks | Keeps the top edge it has then | none |
| R3 / 8 | Several displays | The window is on any connected display, also one with another display below it | That display's visible area counts, chosen by where the window was before it grew | none |
| R3 / 9 | The user's placement | The user resized or zoomed the window, then it grows | Frame as the user set it, also past the bottom | none |
| non-goal | Beyond the edge | The user dragged the window partly below the edge; it shrinks or only its width changes | Not moved up | none |

</intent-contract>

## Code Map

- `app/macos/Runner/WindowFrameStore.swift` -- `Placement` (`top`, `centring`, `userSized`), `observe` (the `didMove` and `didResize` observers; the last branch of `didResize` re-anchors the top edge only), `centre` (sets `top` for `position`). The class comment's "Top edge" point describes the rule.
- `app/macos/RunnerTests/RunnerTests.swift` -- `plainWindow`, `restore`, `visibleProjectWindow`, `forEachDialog` (five kinds of dialog, but every window resizable). The engine makes a confirmation's window `[.titled, .closable]`, not resizable (`confirmWindowSpec.resizable` is false).
- Engine, read only (`/Users/ralph.bergmann/development/sdks/flutter/engine/src/flutter/shell/platform/darwin/macos/framework/Source/FlutterWindowController.mm`): `setContentSize` keeps the top edge. `viewDidUpdateContents` sizes a resizable window to its content on the first frame only, a non-resizable one on every frame. `maximumViewSize` limits content-sized content to the visible frame of `window.screen`; it is read when metrics are sent (creation, `setConstraints`, a screen change), not on a resize. `onFirstFrame` must not be re-entered: a size change of the window inside its first frame crashes the engine.
- `app/lib/src/features/settings/settings_height_follower.dart` -- `SettingsHeightFollower` (Push and Settings): asks for `clamp(natural height)`; `windowSized` reads any size it did not ask for as the user's and stops following for good; `_applying` covers only a zoom change. `NaturalHeight` / `RenderNaturalHeight`: lays the child out at most `maxHeight` (740) high whatever the window's height is and clips it, so a lower window cuts the footer off.
- `app/lib/src/features/settings/height_following_window.dart` -- `bindFollowedWindow` wires `setSize` / `setConstraints` through `_outsideFrame`, which may run them later (a microtask); `_windowChanged` passes each new size on. AppKit and the engine report a resize synchronously inside `window.setSize`.
- `app/lib/src/features/sync/push_window.dart`, `app/lib/src/features/settings/settings_window.dart` -- the two users of `NaturalHeight`. Their bodies already keep the footer and scroll the rest at any bounded height.
- `app/lib/src/features/window/remembered_dialog_window_controller.dart` -- `create`: makes the hidden window, then calls `restore`, which centres it on the project window's display.
- `packages/zanshin_ui/lib/src/controls/zs_confirm_dialog.dart` -- title, body, command and footer in one `Column` with no scrolling: a lower window overflows. `packages/zanshin_ui/lib/src/materials/zs_sheet.dart` `_WindowPanel`: a `WindowDragArea` lies behind the content. `ZsScrollArea` (`zs_scroll_area.dart`) is the house scroll area.
- Tests to extend: `app/test/features/settings/settings_height_follower_test.dart`, `app/test/features/sync/push_window_test.dart` (`_Rig.bindWindow`, `useShellWindow`), `app/test/features/settings/settings_window_test.dart`, `packages/zanshin_ui/test/controls/zs_confirm_dialog_test.dart`; `app/test/helpers/fake_windows.dart` makes the stand-in windows.

## Tasks & Acceptance

**Execution:**
- [x] `app/macos/RunnerTests/RunnerTests.swift` -- first write the tests for matrix rows 2, 3, 4, 6, 7, 8, 9 and the non-goal row, over the three `position` kinds, the confirmation's window with the engine's style mask, and over every connected display (`NSScreen.screens`). Run them red and record the frames before and after the growth in Implementation Notes -- reproduce first; check here what `isZoomed` answers for a non-resizable window, because `didResize` reads it as "the user zoomed".
- [x] `app/macos/Runner/WindowFrameStore.swift` -- on a resize on screen of a `position` window the user did not size: keep the top edge as today; if it grew in height, limit the height to the visible area of the display it was on before it grew and move it up until its bottom edge is inside. Update the class comment -- one rule for all content-sized dialogs.
- [x] `app/lib/src/features/settings/settings_height_follower.dart`, `height_following_window.dart` -- the size the window takes inside the follower's own `setSize` / `setConstraints` call is the window's answer, not the user's resize, also when the call ran later in a microtask. Expose whether the window is lower than asked (`limited`) and notify when that changes -- the follower goes on following.
- [x] `app/lib/src/features/settings/settings_height_follower.dart` (`NaturalHeight`), `push_window.dart`, `settings_window.dart` -- while limited, report the natural height as today but lay the child out within the window's height -- the footer shows and the body scrolls.
- [x] `app/lib/src/features/window/remembered_dialog_window_controller.dart` -- nothing to change. The plan first asked to set the constraints once more after `restore`; the review showed that the engine reads the new display's height by itself (see the Plan Change Log).
- [x] `packages/zanshin_ui/lib/src/controls/zs_confirm_dialog.dart` -- body and command scroll between title and footer when the height is not enough; with enough height nothing changes (look, focus order, keys, dragging the window by the empty space beside the body).
- [x] Dart tests -- follower unit tests; a widget test of the Push window (and one of the Settings window) in a stand-in window that answers `setSize` as the runner does (first the asked height, then the limited one, both inside the call), with the host as high as the window; a widget test of the confirmation at a low height. Push and the confirmation tap a footer button; the Settings footer has none.
- [x] `_bmad-output/implementation-artifacts/design_system/components/window/Window.prompt.md`, `components/controls/ConfirmDialog.prompt.md`, `readme.md` (a dated entry after the last one, same form) -- one sentence each on the rule -- repo files only, no publishing, no bundle change.

**Acceptance Criteria:**
- R3 / 1: The plan shall show a dialog window's frame before and after it grows past the bottom of the visible area, without the change.
- R3: WHEN Push opens in the running app on a display whose visible area ends close below the project window, the system shall show Cancel and Push on the screen (app check by the orchestrating session; Ralph checks on the laptop display after the loop).

## Implementation Notes

- **Reproduced in the running app** (2026-12-12, from the ticket; debug build of 341b9da7; y from the top): built-in display 1728 x 1117, visible area y 124 to 1209. Push with 27 bookmarks opened at y 528 and grew to a height of 740, so it ended at y 1268, 59 points below the screen; its Cancel and Push buttons (y 1222 to 1252) were off the screen. On a 3008 x 2005 display the same window fits.
- **Frames without the change** (2026-12-12, RunnerTests on three displays; x, y from the bottom, width, height):

  | Window, display (visible area) | Before | After growing |
  |---|---|---|
  | Push, built-in (3008, 796, 1728, 1084) | 3592, 816, 560, 279 | 3592, 532, 560, 563: 264 below the visible area |
  | Push, BenQ (2) (0, 67, 3008, 1908) | 1224, 87, 560, 279 | 1224, -197, 560, 563: 264 below |
  | Push on BenQ (2), asks for more than the display has | 1224, 87, 560, 279 | 1224, -1542, 560, 1908 |
  | Confirmation, built-in, asks for 1284 | | 3592, -189, 560, 1284: higher than the visible area |

  Settings and the confirmation gave the same frames as Push in the first two rows. With the change the bottom edge is the visible area's and the height is as asked, or the visible area's when that is lower.
- **`isZoomed` is true for a window that is not resizable.** So the first resize of a confirmation counted as the user's zoom, and it kept its frame. It is also true for a resizable window at its maximum size, also while it is hidden: Settings opens on General at 620 x 740, its maximum at creation. `didResize` now asks `isZoomed` only of resizable windows that are visible.
- **AppKit limits a resizable window's height** to the visible area inside `setContentSize`, but not its position. A confirmation, which is not resizable, gets no such limit.
- **The measuring layout moved scroll positions.** Laid out at its natural height, a list has less to scroll, so a list at its end jumped back on every change while the window was limited. `NaturalHeight` now puts the positions back before the second layout. It learns of the scrollables through their metrics notifications.
- **`ZsScrollArea` took the pointer over empty space.** Its `MouseRegion` now defers to its child. Scrollables are opaque by default, so the other users see no change; the confirmation's scroll view defers too, and the window still moves by the space beside the body.
- **No connected display lies below another one.** Matrix row R3 / 8 for that layout is tested on the pure function `WindowFrameStore.fitted` with made-up displays.
- **The Settings footer is text without a button.** Its test checks that the footer is in the window and works a switch that has to be scrolled to.

## Plan Change Log

- 2026-12-12, review — the task for `remembered_dialog_window_controller.dart` is dropped and its code removed. Reviewers found no evidence for the line. The check showed that it does nothing: AppKit posts `didChangeScreen` at once when a hidden window moves to another display, the engine then sends new metrics with that display's height, and a too high confirmation opened at the same height with and without the line. No code was derived again.

## Review Triage Log

### 2026-12-12 — Review pass
- verdicts: 31 findings — high 0, medium 4, low 24, false 3, maybe-false 0
- findings:
  - `[medium]` `[defer]` (blind-hunter) `follow` moves an open dialog to a lower display and leaves its footer below the screen — true: `centre` limits only `full` windows. It was so before this change, and the window does not grow there.
  - `[low]` `[reject]` (blind-hunter) A limited window with a long list does not grow again on a higher display — true, but its footer shows and its list scrolls; a fix needs a new reaction to the change of display. The wrong Design Note is corrected.
  - `[low]` `[reject]` (blind-hunter) `limited` can be true for a moment while a newer height waits for its call — true, but the waiting call runs in a microtask, before the next frame; a fix adds a count of waiting calls.
  - `[low]` `[reject]` (blind-hunter) Growth in width can push the right end off the display — true before this change too. It needs a zoom change while the dialog stands near the right edge; the ticket speaks of the bottom edge only.
  - `[low]` `[reject]` (blind-hunter) A visible area that shrinks while the dialog is open is not handled — true before this change too, rare, and the window does not grow; a fix needs a new observer.
  - `[false]` `[reject]` (blind-hunter) The path of a confirmation too high for its display was never run in the engine — it has been now: height 1084, its buttons inside, no error.
  - `[low]` `[patch]` (blind-hunter) The second `setConstraints` after `restore` has no evidence — it does nothing; removed.
  - `[low]` `[reject]` (blind-hunter) In a scrolling confirmation the wheel does nothing over empty space — true for the 10-point gaps and beside narrow blocks; texts fill the width, and only a confirmation too high for its display scrolls. A fix needs a second hit test mode.
  - `[low]` `[reject]` (blind-hunter) The scrolling confirmation has a third Tab stop without a name — it is `ZsScrollArea`'s own rule for keyboard users; Return, Esc and the buttons' Space work as before.
  - `[low]` `[patch]` (blind-hunter) The dialog tests pick the dialogs by name and can pass without running — the helper now fails unless all three ran on each display.
  - `[low]` `[patch]` (blind-hunter) Two tests were never seen red — both run red with their code taken back; recorded under Witnesses.
  - `[low]` `[patch]` (blind-hunter) The rule stands in the Settings paragraph of `Window.prompt.md` and leaves out the user's frame — now a point of its own in the general list, with that exception.
  - `[low]` `[patch]` (blind-hunter) The comment of `fitted` reads as a move down — reworded.
  - `[low]` `[reject]` (edge-case-hunter) The follower can notify after it was disposed inside its own window call — needs the content to go in the very frame a resize runs and the limit to change in it; not shown, and the fix adds a state.
  - `[medium]` `[patch]` (edge-case-hunter) A resizable dialog whose hidden first frame has its maximum size counts as zoomed by the user and is never moved up — confirmed with AppKit; Settings on General opens so. `isZoomed` now counts only while the window is visible; new XCTest, seen red.
  - `[low]` `[reject]` (edge-case-hunter) An edge pressed and not dragged counts as a resize by the user — true before this change too, unlikely; a fix needs the size at the start of each live resize.
  - `[low]` `[reject]` (edge-case-hunter) Growth in width near the right edge — as the blind hunter's fourth entry.
  - `[low]` `[reject]` (edge-case-hunter) A limited window on a higher display asks for nothing new — as the blind hunter's second entry; the proposed guard would not help, because a list above the cap reports no new height.
  - `[low]` `[reject]` (edge-case-hunter) The visible area shrinks while a dialog is open — as the blind hunter's fifth entry.
  - `[low]` `[reject]` (edge-case-hunter) Wheel over empty space in a scrolling confirmation — as the blind hunter's eighth entry.
  - `[low]` `[reject]` (edge-case-hunter) The plan says each widget test taps a footer button, the Settings test does not — names no defect in the code; the plan's sentence is corrected.
  - `[low]` `[patch]` (verification-gap) No test runs a window call inside another one — test added, seen red. The code was right; only a later change could have broken it unseen.
  - `[low]` `[patch]` (verification-gap) No test shows that a resize in steps below a pixel adds up — test added, seen red. The code was right here too.
  - `[low]` `[patch]` (verification-gap) Nothing checks the constraints set again after `restore` — as the blind hunter's seventh entry; the line is removed.
  - `[medium]` `[defer]` (verification-gap) `follow` to a lower display — as the blind hunter's first entry.
  - `[low]` `[reject]` (intent-alignment) No automated test goes from the runner through the engine to the Dart layout — true; the app check covers it for Push, Settings and a confirmation, and an automated one needs a test harness the project does not have.
  - `[low]` `[reject]` (intent-alignment) A limited window on a higher display is not evaluated again — as the blind hunter's second entry.
  - `[medium]` `[defer]` (intent-alignment) `centre` does not limit a content-sized window, so `follow` can leave the footer below the screen — as the blind hunter's first entry.
  - `[false]` `[reject]` (intent-alignment) The height of the first frame is touched although opening is a non-goal — that line is removed; opening is as before.
  - `[low]` `[reject]` (intent-alignment) No test grows a window the user dragged beyond the edge — true; it takes the same path as any other growth, and the ticket excludes only the window that does not grow.
  - `[false]` `[reject]` (intent-alignment) `ZsScrollArea`, the follower's check for an unchanged size and the design documents lie outside the surface the ticket names — names no bad outcome; each is needed for the confirmation, the limit or the house rule, and the whole app and UI suites pass.

## Design Notes

- **Where the limit sits.** The runner knows the visible area, Dart does not (Flutter's `Display` has the whole display only), and a channel call would come after the resize. So the runner limits the frame and the follower takes the window's synchronous answer. For a window the engine sizes on every frame (a confirmation) the engine's own `maximumViewSize` limits the content to the same area, so the two agree.
- **Two layouts only while limited.** The natural height must still be measured up to 740 so that the window shrinks and grows again; the second layout must stay loose (no minimum height, `parentUsesSize: true`), or the child becomes a relayout boundary and its changes never reach the measure. Not limited, the one-frame clip during growth stays as it is.
- **Choose the display before the growth.** AppKit's `window.screen` is the display with most of the window, which after a growth may be the one below. Keep the window's last frame instead of only its top edge.
- **Limited height on a move.** A limited window that the user drags to a higher display keeps its height there, with its footer showing, until its content asks for another height. A list that stays above the cap of 740 asks for the same one, so the window then stays as it is.

## Verification

**Commands:**
- `cargo make --allow-private test-runner` (repo root) -- expected: the RunnerTests pass
- `cargo make test-app test/features/settings test/features/sync/push_window_test.dart test/features/window test/macos` -- expected: green
- `flutter test` in `packages/zanshin_ui` -- expected: green
- `cargo make --allow-private test-dart-analyze`, `cargo make --allow-private test-ui-analyze` -- expected: no finding
- `dart format --set-exit-if-changed` on the touched Dart files -- expected: no change

**Manual checks (if no CLI):**
- The running app (debug build, scratch home): Push with a long list near the bottom edge of the display and at zoom 150 on the laptop display: the footer is on the screen and the list scrolls.

**Checks run (2026-12-12, implementation):**
- `cargo make --allow-private test-runner` -- green.
- `cargo make test-app test/features/settings test/features/sync/push_window_test.dart test/features/window test/macos` -- green, 322 tests.
- `cargo make test-app test` (the whole app suite, because `ZsScrollArea` and the confirmation are used all over it) -- green, 4396 tests. Afterwards two private methods in `settings_height_follower.dart` only changed places; the targeted run above came after that.
- `flutter test` in `packages/zanshin_ui` -- green, 649 tests.
- `cargo make --allow-private test-dart-analyze`, `cargo make --allow-private test-ui-analyze` -- no finding. The first run had 4 and 1 findings, all in new lines and fixed.
- `dart format --set-exit-if-changed` on the touched Dart files -- no change.
- Not run: the full gate (gate rule).

**App check (2026-12-12, orchestrating session; debug build, scratch home and jj config, Marionette for the taps, the window list from `CGWindowListCopyWindowInfo`; y from the top).** Built-in display, visible area y 124 to 1209, project window y 125, height 1084, as in the ticket's reproduction:
- Zoom 100, Push with 27 bookmarks: y 469, height 740, so it ends at y 1209 (before the change y 1268). Cancel and Push show.
- Zoom 150, where Push asks for 1110: y 125, height 1084. The footer shows, the list scrolls to `feature/b27`, its check box takes the click, Cancel closes the window.
- Zoom 150, Project Settings: y 125, height 1084. The footer shows.
- Zoom 150, the confirmation "Remove origin?" over Settings: height 326, centred over Settings.
- Zoom 150, the confirmation "Delete feature/b27?" for a bookmark on 14 remotes, too high for the display: y 125, height 1084. By the element list (Marionette's screenshots leave this window out) Cancel and Delete end at y 1060 of the window, and the body is higher than its scroll area. Cancel closes it. The same height came without the second `setConstraints` after `restore`.
- No exception and no overflow in the app's log.
- Not checked: displays above one another; a Settings window that opened at its maximum height and grows later (the zoom menu closes by itself while the app is not in front), which has an XCTest.

**Checks run after the review patches (2026-12-12, orchestrating session):**
- `cargo make --allow-private test-runner` -- green; every dialog test above is in the list of passed tests.
- `cargo make test-app test/features/settings test/features/sync test/features/window test/macos test/features/bookmarks` -- green, 821 tests.
- `flutter test` in `packages/zanshin_ui` -- green, 649 tests.
- `cargo make --allow-private test-dart-analyze`, `cargo make --allow-private test-ui-analyze` -- no finding.
- `dart format --set-exit-if-changed` on the touched Dart folders and files -- no change.

**Witnesses:**

Seen red before the change:
- `testADialogThatGrowsPastTheBottomOfItsDisplayMovesUpAtTheHeightItAsksFor` -- `("532.0") is not equal to ("796.0") +/- ("1.0") - no further up than it needs`. The confirmation failed in the same way again with the store change but without the `isZoomed` fix.
- `testADialogThatAsksForMoreThanItsDisplayHasIsAsHighAsTheVisibleFrameAndGoesOnFollowing` -- `XCTAssertTrue failed - inside it`; confirmation: `("1284.0") is not equal to ("1084.0") - as high as the visible frame`.
- `on a display too low for the list the window shows its footer, the list scrolls, and the height goes on following the list` (Push) -- `Expected: a value less than <480>, Actual: <480.0>`.
- `on a display too low for the tab the window shows its footer and the tab scrolls` (Settings) -- `following`: `Expected: true, Actual: <false>`.
- `in a window too low for it the body and the command scroll between the title and the footer` -- `A RenderFlex overflowed by 355 pixels on the bottom.`
- `testADialogThatOpensAtItsMaximumSizeStillMovesUpWhenItGrows`, before `isZoomed` counted only for a visible window -- `XCTAssertTrue failed - Push: (1194.0, -197.0, 620.0, 563.0) inside (0.0, 67.0, 3008.0, 1908.0)`; Settings the same.

Seen red with the change taken back:
- `testTheDisplayAWindowWasOnBeforeItGrewIsTheOneThatCounts`, the display chosen by the new frame -- `("(400.0, 440.0, 560.0, 740.0)") is not equal to ("(400.0, 960.0, 560.0, 740.0)") - inside the upper display`.
- `a display too low for the asked height limits the window; it goes on following` and `the limited size is no resize by the user when the calls run later, nor at a zoom change`, sizes inside the call read as the user's -- `Expected: (true, true), Actual: (false, false)`.
- `limited, it reports the natural height and lays a higher child out within the window`, without the second layout -- `Expected: <500.0>, Actual: <750.0>, the footer shows`; without putting the scroll positions back -- `Expected: <250>, Actual: <0.0>`.
- The Push test, without the second layout -- `Expected: a value less than <690.0>, Actual: <934.0>, the footer is in the window`; without putting the scroll positions back -- `Expected: <1282.0>, Actual: <1274.0>, the list stays where the user scrolled it`.
- The Settings test, without the second layout -- `Expected: a value less than <500>, Actual: <725.0>, the footer is in the window`.
- `in a window high enough the empty space beside the body moves the window, and nothing scrolls`, with the scroll area's opaque `MouseRegion` -- `Expected: true, Actual: <false>, beside the body`.
- `testADialogTheUserResizedOrZoomedGrowsPastTheBottomWhereItIs`, without the `!placement.userSized` condition -- `("630.0") is not equal to ("366.0") +/- ("1.0") - Push on BenQ RD280U (2), resized: its top edge stays`; zoomed, Settings and the other displays failed the same way.
- `a height the content reports while a call runs leaves the rest of that call the window's answer`, with `_applying = false` after an inner call -- `Expected: (true, true), Actual: (false, false)`.
- `a slow resize by the user in steps below a pixel ends the following`, with the last size recorded at every step -- `Expected: false, Actual: <true>`.
- `the user resizing a limited window ends the following and the limit`, without `_limited = false` -- `Expected: (false, false), Actual: (false, true)`.

No failing run:
- `testADialogThatGrowsWithRoomBelowKeepsItsTopEdge` and `testADialogMovedBeyondTheEdgeStaysThereWhileItDoesNotGrow` guard behaviour that stays as it was, and passed without the change too.

## Auto Run Result

Status: built

**Summary:** A dialog window sized to its content (Push, Settings, a confirmation) that grows past the bottom of its display's visible area now moves up and keeps its height. Only on a display too low for all of it is the height limited to the visible area; the footer then shows, the content scrolls, and the window goes on following its content. In the ticket's reproduction Push now ends at y 1209, the bottom of the visible area, instead of y 1268.

**Files changed:**
- `app/macos/Runner/WindowFrameStore.swift` -- the rule (`fitted`), the last frame in place of the top edge, `isZoomed` only for a visible, resizable window
- `app/lib/src/features/settings/settings_height_follower.dart` -- a size the window takes inside the follower's own call is its answer; `limited`; `NaturalHeight` lays the content out within a limited window
- `app/lib/src/features/settings/height_following_window.dart`, `settings_window.dart`, `app/lib/src/features/sync/push_window.dart` -- wire `limited`
- `packages/zanshin_ui/lib/src/controls/zs_confirm_dialog.dart` -- body and command scroll between the title and the footer
- `packages/zanshin_ui/lib/src/controls/zs_scroll_area.dart` -- leaves empty space to its child, so a confirmation's window can still be dragged there
- `app/macos/RunnerTests/RunnerTests.swift`, `app/test/features/settings/settings_height_follower_test.dart`, `settings_window_test.dart`, `app/test/features/sync/push_window_test.dart`, `app/test/helpers/fake_windows.dart`, `packages/zanshin_ui/test/controls/zs_confirm_dialog_test.dart` -- tests
- `Window.prompt.md`, `ConfirmDialog.prompt.md`, `readme.md` of the design system -- the rule, in the repo only

**Review:** 31 findings of four lenses. 9 led to patches (1 medium, 8 low), 3 name one deferred item (medium), 19 were rejected. Each rejected finding and its reason is in the Review Triage Log.
- Patched, medium: a Settings window that opened at its maximum height counted as zoomed by the user and was never moved up.
- Patched, low: the second `setConstraints` after `restore` removed, three gaps in the tests, two tests seen red afterwards, the design document and one comment.
- Deferred: an open dialog called again onto a lower display keeps its old height.

**Follow-up review recommended:** false. One patched entry was medium, none high.

**Verification:** runner XCTests, the targeted app tests (821), the `zanshin_ui` suite (649), both analyze steps and `dart format` are green on the final tree. App check on the built-in display at zoom 100 and 150 for Push, Settings and two confirmations. The full gate was not run (gate rule).

**Residual risks:**
- The patch for a Settings window that opened at its maximum height has an XCTest with real AppKit windows, but was not seen in the running app.
- No connected display lies below another one; that layout is tested only on the pure function.
- A dialog that grows in width near the right edge (a zoom change), and a visible area that shrinks while a dialog is open, are handled as before: not at all.
- Open for Ralph: Push with a long list on the laptop display. It does not hold up the story.
