---
title: "Story 14.95 closing run: a dialog called again onto a lower display keeps its footer on the screen"
type: bugfix
ticket: ''
created: '2026-12-12'
status: built
baseline_revision: '99c6e1ce962c41cc008db9eaa56fbd0df8b4ea14'
route: full
route_source: auto
risk: medium
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 1
followup_review_recommended: false
context:
  - _bmad-output/project-context.md
warnings: [oversized]
deferred: []
---

<intent-contract>

## Intent

**Problem:** Story 14.95 deferred one item. (1) Calling an open Push or Settings window again while the project window is on a lower display moves the dialog there at its old height. `handleFollow` calls `centre`, which limits the height of `full` windows only, so the footer can end up below the screen (Push at zoom 150 is 1110 high; the built-in display has 1084).

**Approach:** (1) When the runner moves an open dialog to another display, it limits the window to that display's visible area, for every dialog kind. The Dart follower takes a size the window gets during that move as the runner's answer, not as a resize by the user. After the move it asks once more for the height its content needs, so a window limited on the low display grows again when it is called back to a higher one.

## Boundaries & Constraints

**Always:**
- Work off only this item. Change Story 14.95's code only as far as the item needs.
- Design-system changes go to the repo files only; publishing is Ralph's.
- Comments name no story or ticket and say why, in plain language. Files are edited with Edit/Write only, no inline scripts.
- `git commit` is not the implementer's job: leave the changes in the working tree.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**
- Change where or how high a window opens the first time, a window that is called again on the project window's own display, or the rule for a window that grows (`fitted`).
- A change in the Flutter engine, a new platform channel method, a new dependency.
- A reaction to the user dragging a dialog to another display.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| 1a | Runner, too high | `follow` of a `position` dialog (Push, Settings, confirmation) higher than the project window's display has room for | As high as the visible area and inside it | none |
| 1b | Runner, sized by the user | As 1a, after a live resize | The same | none |
| 1c | Runner, fits | `follow` of a dialog that fits | Size kept, centred over the project window | none |
| 1d | Runner, after 1a | The content then asks for less | Shrinks at the top edge it has on the new display | none |
| 1e | Follower, limited by the move | Called again, the window comes back lower | Goes on following, `limited`; footer inside the window, content scrolls | none |
| 1f | Follower, called back | The limited window is called again onto a higher display | Back at the height the content asks for, not `limited` | none |
| 1g | Follower, after the move | The user resizes the window after the move answered | Read as the user's: stops following | none |
| 1h | Window closes during the move | `follow` pending, window destroyed | No call on the destroyed window | none |

</intent-contract>

## Code Map

- `app/macos/Runner/WindowFrameStore.swift` -- `handleFollow` (calls `centre` only when the dialog is on another display than the visible project window), `centre` (limits `full` windows; also used for the first placement in `restore`, `didResize` while `centring`, `didBecomeKey`), the `didResize` observer (re-anchors a `position` window at the top edge of `placement.frame`), the class comment's points on `follow` and the bottom edge.
- `app/macos/RunnerTests/RunnerTests.swift` -- `forEachDialog`, `testFollowMovesADialogOnAnotherDisplayOverTheProjectWindowOnly` (moves a hidden dialog off every screen: the window server keeps part of a shown one on a screen).
- `app/lib/src/features/window/app_windows.dart` -- `openOrActivate` awaits `followDialog(open)`, then returns if the window closed meanwhile; `setCloseHandler` / `_closeHandlers` are the pattern for a handler per key.
- `app/lib/src/features/settings/settings_height_follower.dart` -- `windowSized` reads a size outside `_applying` as the user's; `_apply`, `_checkLimited`, `_asked`.
- `app/lib/src/features/settings/height_following_window.dart` -- `bindFollowedWindow` / `unbindFollowedWindow` (Settings calls the second twice); used by `app/lib/src/features/sync/push_window.dart` (`_bindWindow`) and `app/lib/src/features/settings/settings_window.dart` (`_bindWindow`), which both hold the `AppWindows` and their key.
- Engine, read only: a native resize reaches the Dart window listener synchronously, inside the runner's `setFrame`, so before the runner answers `follow`.
- Tests: `app/test/features/settings/settings_height_follower_test.dart` (`_LowWindow`), `app/test/features/sync/push_window_test.dart` (`_Windows`, `_Rig`; the low-display test), `app/test/features/settings/settings_window_test.dart` (the low-display test), `app/test/features/window/app_windows_test.dart` (group "an open dialog called again"), `app/test/helpers/fake_windows.dart`.

## Tasks & Acceptance

**Execution:**
- [x] Start from the first attempt: `git apply /private/tmp/claude-502/s/883933256080/scratchpad/first-attempt.patch`. Keep what the Plan Change Log says to keep; the tasks below say what must differ. A test that the patch brings is seen red again only where its code or its claim changes.
- [x] `app/macos/RunnerTests/RunnerTests.swift` -- tests for rows 1a to 1d (in the patch), on a dialog that was on screen before (so it is no longer `centring`). `follow` now answers a bool: adjust every test that sends it. In the patch's `testFollowBetweenTwoDisplaysLimits…`: the first and the last call answer true; the call on the project window's own display answers false, and the dragged window stays, without asking for the size again. `testAConfirmationTooHighForItsDisplayKeeps…` (first placement is not limited): see it red once with `centre` always limiting.
- [x] `app/macos/Runner/WindowFrameStore.swift` -- `follow` limits the size to the visible area as `full` windows are limited (never below the content minimum), in `centre` through a parameter so the first placement stays as it is. Set a `position` window's `placement.frame` to the new frame before the window takes it, or the resize observer puts it back at the old display's top edge. `follow` answers whether it moved the window (true only when it was on another display), a closed window false. Correct the comments, the class comment included; it also says that a window the user sized keeps the lower height when it is called back, as a `full` one does.
- [x] `app/lib/src/features/window/remembered_window_controller.dart` (`sendFollow`), `remembered_dialog_window_controller.dart` (`FollowsProjectWindow.follow`), `app_windows.dart` (`followRememberedDialog`, `DialogFollower`) -- pass that answer on as `Future<bool>` (no runner, no answer: false). Their docs, `followDialog`'s and `openOrActivate`'s say that the runner also limits the window to that display.
- [x] `app/lib/src/features/window/app_windows.dart` -- `setMoveHandler(key, handler)`, like `setCloseHandler`. The handler hears an enum `DialogMove`: `started` before `followDialog` runs, then `moved` or `stayed` by its answer (`stayed` when it failed), the second only while the same window is still open. The doc says that a size the window takes in between is the runner's.
- [x] `app/lib/src/features/settings/settings_height_follower.dart` -- takes these steps in one method in place of the patch's `moving` setter: from `started` on a size the window takes is the runner's answer (once the first frame is up); at the end it checks the limit, and only after `moved` a limited window asks for its wanted size again.
- [x] `app/lib/src/features/settings/height_following_window.dart`, `push_window.dart`, `settings_window.dart` -- bind and unbind the move handler with the window.
- [x] Dart tests, red first: rows 1e to 1h (in the patch). `FakeProjectDisplay.follow` answers as the runner does: whether the window was on another display. New: (a) a limited window called again on the project window's own display asks for no size (red with the patch's rule); (b) a window the user resized and that fits keeps its size when it is called again and moved, and goes on not following (see it red once with `_following` taken out of `_checkLimited`); (c) `sendFollow` hands on the runner's answer (`remembered_window_args_test.dart`). `push_window_test.dart`: one `replan` helper on `_Rig` in place of the three copies.
- [x] `_bmad-output/implementation-artifacts/design_system/components/window/Window.prompt.md` (point "Growing with the content") and `readme.md` (a dated entry after the last one, same form; the patch's is fine). In the prompt: a window the user resized or zoomed keeps its frame until it is called again onto another display; an open dialog called again moves to the project window's display and is at most as high as the visible area there; back on a higher display a window that still follows its content has its full height again, one the user resized keeps the lower height.

**Acceptance Criteria:**
- 1: WHEN an open Push or Settings window is called again while the project window is on a display too low for it, the system shall show the window's footer on that display and keep following the content's height.

## Implementation Notes

- The runner tests' `forEachDialog` hands its body the messenger too, so a test can send `follow`. The new Dart stand-in is `FakeProjectDisplay` in `app/test/helpers/fake_windows.dart`.
- Not checked in the running app: the move between two real displays.

## Plan Change Log

- 2026-12-12, first review pass.
  - **Finding:** the follower asked for its height again after every call, also when the runner moved nothing. A limited window that the user had dragged partly below the screen then jumped back up, against the boundary "a window that is called again on the project window's own display". Seen in an XCTest on the built-in display: `(3592.0, 796.0, 560.0, 1084.0) is not equal to (3592.0, 696.0, 560.0, 1084.0)`.
  - **Amended:** the tasks, and the Design Note that said the second request changes nothing there. `follow` answers whether it moved the window, and only then does the follower ask again. Also taken in: the review's small points on tests, docs and the design-system text.
  - **Known-bad state avoided:** a call on the same display that moves or resizes the window.
  - **KEEP** (saved as the patch the first task names): the `limited` parameter of `centre` and `placement.frame` set before `setFrame`; `setMoveHandler` next to `setCloseHandler`, with the check for the same window before the second call; the check for the first frame in `windowSized`; the single removal of the handler in `unbindFollowedWindow`; `FakeProjectDisplay`; all tests, the two-display XCTest included.

## Review Triage Log

### 2026-12-12 — Review pass
- verdicts: 31 findings — high 0, medium 3, low 21, false 7, maybe-false 0
- findings:
  - `[low]` `[reject]` (blind-hunter) A content minimum higher than the display leaves the footer below the screen — true at zoom 150 on a display some 630 points high or lower; `full` windows follow the same rule, and going below the minimum needs a rule of its own in the engine's constraints too.
  - `[low]` `[reject]` (blind-hunter) Called back to a higher display the window is not exactly centred, because it grows after the move — true: 13 points for Push at zoom 150 between the displays here. A fix must send the wanted height with the call.
  - `[medium]` `[bad_plan]` (blind-hunter) The second request also runs when the runner moved nothing — confirmed with an XCTest; the plan is amended, `follow` answers whether it moved.
  - `[low]` `[patch]` (blind-hunter) A window the user resized does not get its height back, and no text says so — the behaviour is the one `full` dialogs have; now written into the plan's tasks for the class comment and the prompt.
  - `[low]` `[patch]` (blind-hunter) The paragraph in `Window.prompt.md` contradicts itself and leaves the call back out — wording in the amended task.
  - `[false]` `[reject]` (blind-hunter) An exception in the move handler keeps the window from coming to the front — the handler only calls `setSize` on a window that was just found open; nothing shows that it can throw.
  - `[low]` `[reject]` (blind-hunter) Overlapping calls end the state too early, and a resize by the user during a move is swallowed — the second call moves nothing, the window is already there; the interval is one channel call. A counter is not worth it.
  - `[low]` `[patch]` (blind-hunter) The XCTests never run `follow` on a visible window — a test on two connected displays of different height is added; the content minimum is `atLeastMinimum`, unchanged.
  - `[low]` `[patch]` (blind-hunter) The Dart docs describe `follow` as a pure move — in the amended tasks.
  - `[low]` `[patch]` (blind-hunter) A third copy of `replan` in the Push tests — in the amended tasks.
  - `[false]` `[reject]` (edge-case-hunter) After a press on the window's edge the second request grows the window past the bottom — the XCTest on two displays runs this case: asking again changes nothing, AppKit limits the height.
  - `[low]` `[reject]` (edge-case-hunter) The zoomed minimum exceeds the visible height — as the blind hunter's first entry.
  - `[medium]` `[bad_plan]` (edge-case-hunter) A limited window moved by the user and called again on the same display snaps back — as the blind hunter's third entry.
  - `[low]` `[reject]` (edge-case-hunter) A too high window that the user dragged onto the project window's low display keeps its height when it is called again — true, but the user put it there and nothing moves it; the item is about the move. It was so before.
  - `[low]` `[patch]` (verification-gap) No Dart test shows that a window the user resized keeps its size when it is called again — in the amended tasks.
  - `[low]` `[patch]` (verification-gap) No test shows that the first placement does not limit a content-sized dialog — test added for the confirmation, the kind AppKit does not limit itself.
  - `[medium]` `[bad_plan]` (verification-gap) A limited window called again on the project window's own display can move — as the blind hunter's third entry.
  - `[low]` `[reject]` (intent-alignment) Limiting a window the user resized is decided here, not by Ralph — the app has this rule already: Projects and Configurations, whose size is the user's, shrink on the same call. Leaving the footer below the screen would be the item itself.
  - `[low]` `[patch]` (intent-alignment) The limit is one-way for such a window and the prompt does not say so — as the blind hunter's fourth entry.
  - `[false]` `[reject]` (intent-alignment) The return to a higher display goes beyond the item's text — without it this change would take away the height the window has there today.
  - `[false]` `[reject]` (intent-alignment) The width is limited too, the texts speak of the height — names no bad outcome; no content-sized dialog is wider than a display.
  - `[low]` `[reject]` (intent-alignment) The content minimum wins over the limit — as the blind hunter's first entry.
  - `[low]` `[reject]` (intent-alignment) The runner's answer is recognised by time — as the blind hunter's seventh entry.
  - `[low]` `[patch]` (intent-alignment) The XCTests know one display only — as the blind hunter's eighth entry.
  - `[false]` `[reject]` (intent-alignment) No automated check shows that the resize reaches Dart before the answer — the code settles it: `setFrame` posts the resize to the engine's `windowDidResize:` inside the call, which calls the Dart listener directly, and the runner answers after it.
  - `[low]` `[patch]` (intent-alignment) The dialog is hidden in the XCTests — as the blind hunter's eighth entry.
  - `[low]` `[patch]` (intent-alignment) Growing again is tested only against stand-ins — the test on two displays asks for the height again on both.
  - `[low]` `[patch]` (intent-alignment) A window the user resized is tested only in the runner — as the first verification gap.
  - `[low]` `[reject]` (intent-alignment) The item's example, zoom 150 and 1110 high, is not a test — the XCTest uses the same display and 1144; the zoom only changes the number.
  - `[false]` `[reject]` (intent-alignment) No code calls a confirmation again — true and harmless: the rule is per frame mode, and the test covers the kind.
  - `[false]` `[reject]` (intent-alignment) Some new tests pass without the change — the one that does is named as a guard under Witnesses.

### 2026-12-12 — Review pass
- verdicts: 31 findings — high 0, medium 0, low 24, false 7, maybe-false 0
- findings:
  - `[low]` `[reject]` (blind-hunter) `follow` does not clear the runner's `userSized`, so after a mere press on the window's edge a later growth is not moved up — true, but it is the rule for a growing window, which this run must not change, and it is the same without a call. It takes a press on the edge without a resize.
  - `[low]` `[reject]` (blind-hunter) The same flag on the way back to a higher display — as the entry before; it also needs the project window near the bottom of the higher display.
  - `[false]` `[reject]` (blind-hunter) The move handler outlives its window — both owners remove it in `unbindFollowedWindow`, as they do with the close handler.
  - `[low]` `[reject]` (blind-hunter) A resize by the user during the pending call counts as the runner's, also when the window stayed — carried; the interval is one channel call, and a second remembered size is not worth it.
  - `[low]` `[patch]` (blind-hunter) No follower test for `DialogMove.stayed` — test added.
  - `[low]` `[patch]` (blind-hunter) The one-way limit of a window the user resized is not tested — follower test added: low display, then back.
  - `[low]` `[patch]` (blind-hunter) The two-display XCTest passes without running on one display — it is now skipped there, visibly.
  - `[low]` `[patch]` (blind-hunter) `Window.prompt.md` leaves out the minimum and the window that is on that display already — both added.
  - `[low]` `[patch]` (blind-hunter) Other texts still say that a resized window keeps its size, and the change-log entry leaves the lower height out — the entry in `readme.md` is completed. The other texts say that the window stops following its content, which holds; `Window.prompt.md` has the exception.
  - `[low]` `[reject]` (blind-hunter) Called back to a higher display the window is not exactly centred — carried; a fix must send the wanted height with the call.
  - `[low]` `[reject]` (blind-hunter) `FakeProjectDisplay` knows a display by its height and ignores the minimum — its doc says the first, no test needs two displays of one height, and the tests' displays are higher than the minimum.
  - `[low]` `[reject]` (blind-hunter) `bindFollowedWindow` takes the window and its key — the two callers look the window up by that key; another signature gains nothing today.
  - `[low]` `[reject]` (edge-case-hunter) A dialog whose edge was pressed grows past the bottom after the move — as the blind hunter's first entry.
  - `[low]` `[reject]` (edge-case-hunter) The zoomed minimum exceeds the visible height — carried.
  - `[low]` `[reject]` (edge-case-hunter) A resize by the user between `started` and `stayed` — carried.
  - `[low]` `[reject]` (edge-case-hunter) A too high dialog that is on that display already is not limited — carried.
  - `[low]` `[patch]` (verification-gap) No test shows that a resize by the user still counts after `stayed` — as the blind hunter's fifth entry.
  - `[low]` `[patch]` (verification-gap) The two-display XCTest can pass empty, and no other test asks a user-sized dialog for its height again — skipped visibly; `testFollowLimitsADialogTheUserResizedToo` now asks again; the comment is corrected.
  - `[false]` `[reject]` (intent-alignment) The bool answer and the second request go beyond the narrowest reading — carried; without them this change would take away the height the window has on the higher display today.
  - `[low]` `[reject]` (intent-alignment) Limiting a window the user resized is decided here — carried.
  - `[false]` `[reject]` (intent-alignment) No code calls a confirmation again — carried.
  - `[false]` `[reject]` (intent-alignment) The first placement is pinned for confirmations only — AppKit limits the other kinds itself, so the store's rule shows on no other.
  - `[low]` `[reject]` (intent-alignment) A window on the project window's display stays as it is, also partly below the screen — carried; a boundary of this plan.
  - `[low]` `[reject]` (intent-alignment) No single test crosses from the runner to the follower — true; it needs the engine and two displays. Named under residual risks, with the steps for a check in the app.
  - `[low]` `[patch]` (intent-alignment) The two-display XCTest asserts nothing without two displays — as the blind hunter's seventh entry.
  - `[false]` `[reject]` (intent-alignment) The second request is imitated with `setContentSize` — that is the call the engine makes for it.
  - `[false]` `[reject]` (intent-alignment) The stand-in assumes that the resize comes before the answer — carried; the engine calls the listener inside `setFrame`.
  - `[low]` `[reject]` (intent-alignment) The stand-in models a display as a height — as the blind hunter's eleventh entry.
  - `[low]` `[reject]` (intent-alignment) The item's example is not reproduced — carried.
  - `[false]` `[reject]` (intent-alignment) The footer is checked only in the widget tests — the two halves add up: the footer is inside the window there, the window inside the visible area in the runner tests.
  - `[low]` `[patch]` (intent-alignment) A window the user resized and moved to a lower display is tested only in the runner — as the blind hunter's sixth entry.

## Design Notes

- **Why a parameter in `centre`.** At the first placement the engine already limits the content to the display, and a size change inside the first frame crashes it. So only `follow` may limit a content-sized window.
- **Why `AppWindows` carries the state.** It already runs the move and is the seam tests replace, and both windows hold it. The native controller cannot be made in a test.
- **Why the follower asks again.** AppKit limits a resizable window inside `setContentSize`, so the runner never learns the height the content wanted; only the follower knows it. Right after a move to a low display the second request changes nothing.
- **Why only after a move.** On the project window's own display the same request would pull a window the user dragged partly below the screen back up.

## Verification

**Commands:**
- `cargo make --allow-private test-runner` (repo root) -- expected: the RunnerTests pass
- `cargo make test-app test/features/settings test/features/sync test/features/window test/macos` -- expected: green
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `dart format --output=none --set-exit-if-changed` on the touched Dart files -- expected: no change

**Results of the second attempt (2026-12-12):**
- `test-runner`: 62 passed, 0 skipped; two displays of different height were connected, so the two-display test ran.
- `test-app test/features/settings test/features/sync test/features/window test/macos test/app test/architecture test/features/projects test/features/home test/widgetbook` (the last five are the other users of the window helpers): 2085 passed.
- `test-dart-analyze`: 0 findings. `dart format` on the 13 touched Dart files: no change.
- The full gate did not run (gate rule of this run).

**Results after the second review's patches (2026-12-12, the committed tree):**
- `test-runner`: 62 passed, 0 failed, 0 skipped.
- `test-app test/features/settings test/features/sync test/features/window test/macos`: 748 passed.
- `test-dart-analyze`: 0 findings. `dart format` on the 13 touched Dart files: no change.

**Witnesses of the second review's patches:**
- Follower `a resize after a call that moved nothing is the user too`, with only `moved` ending the move: `Expected: (false, false), Actual: (true, false)`.
- Follower `a window the user resized keeps the lower height when it is called back to a higher display`, with `_following` taken out of `_checkLimited`: `Expected: Size(620.0, 500.0), Actual: Size(620.0, 700.0)`.
- The second request in `testFollowLimitsADialogTheUserResizedToo` was not seen red: it guards a limit that AppKit sets, not this change.

**Witnesses of the second attempt** (the new tests, and those of the first whose code or claim changed):
- `follow` answers a bool, runner: `testFollowMovesADialogOnAnotherDisplayOverTheProjectWindowOnly`, with `follow` answering nil: `("nil") is not equal to ("Optional(true)") - answers that it moved`. The four other tests that send `follow` failed the same way, the two-display one with `Push, BenQ RD280U (2) to Built-in Retina Display, edge clicked: false: moved to the lower display`.
- First placement not limited: `testAConfirmationTooHighForItsDisplayKeepsItsHeightWhileItIsPlacedTheFirstTime`, with `centre` always limiting: `("1908.0") is not equal to ("2108.0") - a resize inside the first frame crashes the engine`.
- (a) Push `a limited window called again on the display it is on asks for no size`, with the first attempt's rule: `Expected: empty, Actual: Set:[740.0]`.
- (b) Push `a window the user resized keeps its size when it is called again onto another display with room for it, …`, with `_following` taken out of `_checkLimited`: `Expected: Size(600.0, 500.0), Actual: Size(560.0, 740.0)`.
- (c) `follow hands on the runner's answer, whether it moved the window; without one it is false`, with `sendFollow` dropping the answer: `Expected: true, Actual: <false>`. `the real follower moves a dialog that follows the project window and hands on its answer`, with the answer inverted: `Expected: true, Actual: <false>`.
- `the dialog's move handler hears that the follow starts, then whether the window moved or stayed`, with `moved` whatever the answer: `at location [3] is DialogMove.moved instead of DialogMove.stayed`.
- 1h `a dialog closed during the follow hears nothing more, …`, with the handler told before the check for the same window: `Expected: [DialogMove.started], Actual: [DialogMove.started, DialogMove.moved]`.
- 1e, 1f (follower, Push, Settings), 1g and `a first frame that comes during a move still sets the minimum`, seen red again against `windowMove`: the same failures as below.

**Witnesses of the first attempt:**
- 1a `testFollowLimitsADialogTooHighForTheProjectWindowsDisplayWhichThenGoesOnFollowingItsContent`, without the change: `("2108.0") is not equal to ("1908.0") +/- ("1.0") - Push: as high as the visible frame`. With the limit, but without `placement.frame` set first: `Push: (1224.0, -101629.0, 560.0, 1908.0) inside (0.0, 67.0, 3008.0, 1908.0)`.
- 1d, the second half of the same test, without `placement.frame` set first: `("-99721.0") is not equal to ("1975.0") +/- ("1.0") - Push: at the top edge it has on that display`.
- 1b `testFollowLimitsADialogTheUserResizedToo`, without the change: `("2108.0") is not equal to ("1908.0") +/- ("1.0") - Push: as high as the visible frame`.
- 1c `testFollowKeepsTheSizeOfADialogThatFits`: passes with and without the change; it guards behaviour that stays.
- 1e, 1f Push `called again while the project window is on a display too low for it, …`, without the change: `Expected: a value less than <480>, Actual: <480.0>`. Without the second request: `Expected: Size(560.0, 740.0), Actual: Size(560.0, 480.0)`.
- 1e, 1f Settings, the test of the same name, without the change: `Expected: true, Actual: <false>, the move is no resize by the user`. Without the second request: `Expected: Size(620.0, 740.0), Actual: Size(620.0, 500.0)`.
- 1e, 1f follower `moved to a display too low for it the window is limited and goes on following; …`, with an inert `moving`: `Expected: (true, true), Actual: (false, false)`. Without the second request: `Expected: Size(620.0, 700.0), Actual: Size(620.0, 500.0)`.
- 1g follower `a resize after the move answered is the user: it stops following`, with `moving` never ending: `Expected: (false, false), Actual: (true, true)`.
- Follower `a first frame that comes during a move still sets the minimum`, without the check for the first frame: `Expected: true, Actual: <false>`.
- `the dialog's move handler hears true before the follow and false once it answered or failed`, with a handler never called: `Expected: [true, 'follow', 'answer', false], Actual: ['follow', 'answer']`.
- 1h `a dialog closed during the follow hears nothing more, nor does one opened in its place`, with the handler told before the check for the same window: `Expected: [true], Actual: [true, false]`.

## Auto Run Result

Status: built

**Items:**
1. Fixed (a499fa9e). The item was real: `follow` moved a content-sized dialog at its old height.

**Summary:** An open Push or Settings window that is called again onto a lower display is now at most as high as the visible area there, so its footer stays on the screen. `follow` answers whether it moved the window. The height follower takes the size from the move as the runner's answer, goes on following, and after a move asks once more for the height its content needs. So the window has its full height again when it is called back to a higher display. One the user resized is limited too and keeps the lower height. A call on the same display changes nothing.

**Files changed:**
- `app/macos/Runner/WindowFrameStore.swift`: `follow` limits the window and answers whether it moved it.
- `app/lib/src/features/window/remembered_window_controller.dart`, `remembered_dialog_window_controller.dart`: hand that answer on.
- `app/lib/src/features/window/app_windows.dart`: `setMoveHandler` and `DialogMove` (`started`, `moved`, `stayed`).
- `app/lib/src/features/settings/settings_height_follower.dart`: `windowMove`.
- `app/lib/src/features/settings/height_following_window.dart`, `settings_window.dart`, `app/lib/src/features/sync/push_window.dart`: bind the handler to the window.
- `app/macos/RunnerTests/RunnerTests.swift` and six files under `app/test/`: the tests and the stand-in `FakeProjectDisplay`.
- `_bmad-output/implementation-artifacts/design_system/components/window/Window.prompt.md`, `readme.md`: the rule; not published.

**Review:** two passes with four lenses each. The first found that a call on the same display could move a limited window; the code was derived again from the amended plan. The second patched 9 findings in five entries, all low: two follower tests, one more step in an XCTest, a visible skip of the two-display XCTest, and two sentences in the design-system texts. Nothing was deferred. Rejected in the second pass, with the reasons in full in the triage log:
- After a mere press on the window's edge the runner does not move a growing window up (three findings): the rule for a growing window is outside this run, and it is the same without a call.
- The move handler outlives its window: false, both owners remove it.
- A resize by the user during the pending call counts as the runner's (two findings): the interval is one channel call.
- The window is not exactly centred after it was called back: a fix must send the wanted height with the call.
- `FakeProjectDisplay` knows a display by its height (two findings): no test needs more.
- `bindFollowedWindow` takes the window and its key: another signature gains nothing today.
- The content minimum can exceed the visible height: `full` windows follow the same rule.
- A too high window that is on the project window's display already stays as it is (two findings): the user put it there; the item is about the move.
- The answer and the second request go beyond the narrowest reading: without them the window would lose the height it has on the higher display today.
- A window the user resized is limited too: Projects and Configurations follow the same rule on the same call.
- No code calls a confirmation again: true and harmless.
- The first placement is pinned for confirmations only: AppKit limits the other kinds itself.
- No single test crosses from the runner to the follower: see the residual risks.
- The second request is imitated with `setContentSize`: that is the engine's call.
- The stand-in assumes the resize before the answer: the engine works that way.
- The item's example is not reproduced: the XCTest uses the same display and a higher window.
- The footer is checked only in the widget tests: the runner tests check the window's place.

**Follow-up review recommended:** no. Patched entries in the last pass: high 0, medium 0, low 5.

**Verification:** see "Results after the second review's patches". The full gate did not run (gate rule of this run).

**Residual risks:**
- Not checked in the running app. To check with two displays of different height: zoom 150, open Push with a long list on the high display, move the project window to the low one, call Push again. The footer must show, and the window must have its old height after the same call back on the high display.
- The two-display XCTest is skipped on a Mac without two displays that differ in height by over 100 points.
- At zoom 150 the minimum height (Settings 630) still wins over a lower visible area.
