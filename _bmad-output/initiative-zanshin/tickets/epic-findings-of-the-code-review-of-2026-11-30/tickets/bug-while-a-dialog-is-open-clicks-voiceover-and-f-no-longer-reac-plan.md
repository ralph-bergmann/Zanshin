---
title: 'While a dialog is open, clicks, VoiceOver and the menu bar no longer reach the windows behind it'
type: bugfix
ticket: 135
created: '2026-12-19'
status: built
baseline_revision: '55fa33b7a1d2c850bbdcf3fb7c3225600a4d6a49'
route: full
route_source: auto
risk: medium
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment, project-rules, design-and-wording]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - .claude/skills/story-loop/run-rules.md
  - _bmad-output/project-context.md
  - _bmad-output/initiative-zanshin/architecture-zanshin/architecture-zanshin.md
  - _bmad-output/initiative-zanshin/glossary.md
  - _bmad-output/implementation-artifacts/design_system/readme.md
  - _bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/window/Window.prompt.md
warnings: [oversized]
deferred:
  - summary: >-
      For Ralph: About Zanshin stays on while a dialog is open, its panel takes the keyboard from the dialog, and the panel
      can be closed only after the answer.
    evidence: |-
      The item About Zanshin comes from the system (`PlatformProvidedMenuItem`), so `AppMenuModel` cannot grey it. Its
      panel becomes key: `keyChanged` leaves a window that the runner does not hold where it is. ↩ and Esc then do not
      reach the dialog until the user clicks something in the app. Since this change the panel's title-bar buttons are off
      and clicks on it are dropped like those on any other window, so it stays until the dialog is answered.
      Rule: `ConfirmDialog.prompt.md`, the paragraph on the dialog's window in the app: "No other window of the app comes
      to the front or becomes key".
      Proposal: grey About Zanshin while a dialog is open, as AppKit does in a modal session. The runner must do it, as it
      does for Minimize and Zoom through `zanshin/menu_state`. Then take About Zanshin out of the exceptions in "MENU BAR &
      SHORTCUTS" (design `readme.md`) and in the class comment of `AppMenuModel`.
    location: >-
      app/lib/src/app/menu/app_menu_model.dart:229; app/macos/Runner/WindowFrameStore.swift:656
    severity: medium
    resolved: >-
      2026-12-19 — fixed (plan-14-135-closing-run, commit 4961781b): About Zanshin is grey while a dialog is open; a panel
      that was open before stays behind the dialog and gives the keyboard back to it.
---

<intent-contract>

## Intent

**Traces:** R6

**Problem:** A dialog must be answered first, but today the mouse, VoiceOver, menu items and a folder from the Finder still
reach the windows behind it, and after the answer another window than the dialog's own may be key.

**Approach:** Close each way where all windows pass: the runner's event monitor and `pinOthers` (mouse, title bar),
`ZanshinWindowRoot` (VoiceOver, Finder), `AppMenuModel` (menu bar), and the close of the dialog's window (key window).

## Boundaries & Constraints

"Another window" is every window of the app but the newest open dialog and the windows it owns.

**Always:**
- A click on another window brings the dialog, and the window it belongs to, back to the front.
- The menu bar opens, and the Dock and Quit work while a dialog is open.
- The dialog drawn in place (no `ZsSheetWindowScope`, as in the catalogue) stays as it is.
- The dialog's close must not bring Zanshin in front of another app, and must not take the key status from a window that
  its answer opened or activated.
- Every new test that proves a changed behaviour is seen failing without its fix; name and failure line go under
  "Witnesses".

**Never:**
- No `runModal`, no `accessibilityModal`.
- No change of `admit`'s rule; no pointer or semantics blocker that a widget other than `ZanshinWindowRoot` must know of.
- No edit of ticket or epic files. No story or ticket number in code comments.
- Not "Move to…" and the choice dialog's warning (ticket 14.137), not the inspector's Tab stops (14.136).

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| BUG-01 | Events | Dialog open; mouse down, drag, scroll on another window go through the function the installed monitor runs | nil for each; the mouse down restacks | Store gone: the event passes |
| BUG-02 | End of a press | Dialog open; mouse up on another window | The event itself | — |
| BUG-11 | Title bar | Dialog open, then closed; VoiceOver press on another window's close button, also of a window opened meanwhile | Refused, then taken; a button that was disabled before stays so | — |
| BUG-03, 04, 10 | VoiceOver | Two windows with a button each, a dialog over each, closed one by one | Only the newest dialog's buttons; then the older one's; then both windows' | The dialog's window cannot be created: nothing is hidden |
| BUG-12 | Finder | "Delete group" asks; a folder is dragged over a tree row | Refused, no landing shown, nothing added | A drag already over the row: the row gets its exit |
| BUG-05 | Menu | Dialog over Projects, Settings or jj log Configurations; the dialog's window is key | The nine items are grey | — |
| BUG-06 | Key window | Dialog over Projects closes; project window and Push window open, Push floating in front | Projects is key, whether the opener is in Projects, in another window or gone | Dialog not key as it closes: nothing is activated |

</intent-contract>

## Code Map

- `app/macos/Runner/WindowFrameStore.swift` -- `installModalMonitor` (593): `self?.admit(event) ?? event` gives a dropped
  event back. `admit` (606) is right. `pinOthers` (572) visits every window but the newest modal one, remembers what it
  changed in `pinned`, undoes it; called from `restore` and `forget`. `keyChanged` (635) is the one place that hears of a
  window the store does not hold (About). Class comment "Level `modal`" (95) to update.
- `app/macos/Runner/MainWindowChrome.swift` -- keeps the buttons pressable for VoiceOver on purpose. Do not change.
- `app/macos/RunnerTests/RunnerTests.swift` -- indented by 2 spaces. Templates: `modalWindow`, `mouseDown`,
  `visibleProjectWindow` (1070–1114), `testWhileAConfirmationIsOpenTheOtherWindowsCannotBeMoved` (1142),
  `requests(pressing:in:)` with `RecordingWindow` (446). The comment at 1116 says why a test cannot send a real event.
- `app/lib/src/features/window/app_windows.dart` -- `_open` is in opening order; set in `_create` after
  `createController`, removed in `unregister`. `ownerOf`, `activate`, `close`. A dialog's window is the one whose spec has
  `WindowLevel.modalWhileActive`.
- `app/lib/src/features/window/zanshin_window_root.dart` -- `_WindowKeyed` wraps all window content, for dialogs' windows
  too; it has `_windows` and `windowKey`.
- `app/lib/src/features/window/sheet_windows.dart` -- `_SheetWindow.close` destroys the window at once or from a timer.
- `packages/zanshin_ui/lib/src/materials/zs_sheet.dart` -- `_SheetController.attach` remembers the opener, `_returnFocus`
  gives it the focus. Doc line 48: "A close request on the window (⌘W)".
- `packages/zanshin_shell/lib/src/folder_drop_dispatcher.dart` -- finds the target by `hitTestInView`, so an
  `IgnorePointer` at the root refuses the drag and ends a running visit. Do not change.
- `app/lib/src/app/menu/app_menu_model.dart` -- `_sheetIn`, `_projectSheet`, `_ready`, `_find`, `_fileMenu`,
  `_viewTools`, `_windowMenu`, `_appMenu`, `_MenuState`; it listens to `ZsSheet.openViews` already.
- Tests: `app/test/app/menu/app_menu_model_test.dart` (`_Rig`, `_content`; 871 and 949 expect the old rule),
  `app/test/features/window/sheet_windows_test.dart`, `app/test/app/boot/zanshin_window_host_test.dart` (`_KeyWindows`),
  `app/test/app/last_window_close_test.dart` and `app/test/helpers/test_component.dart` (`rootFactory`,
  `projectsWindowFactory`), `app/test/helpers/recording_shell.dart` (`folderDragHandler`),
  `packages/zanshin_ui/test/materials/zs_sheet_test.dart` (group "under a sheet window scope").

## Tasks & Acceptance

**Execution:** write each test first and see it fail on today's code.

- [x] `app/macos/RunnerTests/RunnerTests.swift` -- BUG-01, BUG-02: events through the monitor's own function. BUG-11:
  other window, window opened meanwhile, window the store does not hold that becomes key, then after the close.
- [x] `app/macos/Runner/WindowFrameStore.swift` -- the monitor runs one named handler (`modalHandler`) that returns
  `admit`'s answer, and the event only without a store. `pinOthers` also disables the standard title-bar buttons and
  enables again exactly those it disabled; `keyChanged` calls it first, so it reaches windows the store does not hold.
  Update the comments.
- [x] `app/lib/src/features/window/app_windows.dart` -- `ValueListenable<String?> get newestDialog`: the key of the newest
  open window with level `modalWhileActive`, or null; followed where `_open` changes.
- [x] `app/lib/src/features/window/zanshin_window_root.dart` -- while `newestDialog` is another window, the content sits
  under an ignoring `IgnorePointer` and an excluding `ExcludeSemantics`. Both are always in the tree, so state survives.
- [x] `app/lib/src/app/menu/app_menu_model.dart` -- one "a dialog is open" (`openViews` not empty) replaces the questions
  per window; it greys the nine items of BUG-05 and the graph's.
- [x] `app/lib/src/features/window/sheet_windows.dart` -- the close: when the dialog's window is key (`isActivated`) and no
  dialog is left, activate its owner right after the window is destroyed.
- [x] `packages/zanshin_ui/lib/src/materials/zs_sheet.dart` -- an opener in another view than the dialog's owner gets no
  focus back: it would make that window key. Read its view after the first frame, when its context is safe to use.
- [x] `app/test/features/window/sheet_windows_test.dart` -- BUG-03, BUG-04, BUG-10 with real window roots; BUG-12 through
  the real Projects content (here, or in `app/test/app/last_window_close_test.dart` if its rig fits better).
- [x] `app/test/app/menu/app_menu_model_test.dart` -- BUG-05 for the three owners, the dialog in a window of its own that is
  key. Adapt the two tests that expect the old rule.
- [x] `app/test/app/boot/zanshin_window_host_test.dart` -- BUG-06 with `_KeyWindows`, extended by what the runner (the
  dialog becomes key again) and AppKit (the frontmost window becomes key) do, in both orders.
- [x] `packages/zanshin_ui/test/materials/zs_sheet_test.dart` -- an opener in another view gets no focus back.
- [x] `_bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md` -- lines 85 and 88:
  BUG-03, BUG-05, BUG-12, the title-bar buttons, and the key window after the answer.
- [x] `_bmad-output/implementation-artifacts/design_system/readme.md` -- "MENU BAR & SHORTCUTS": BUG-05 at each item, and one
  2026-12-19 entry at the end of the sync list.

**Acceptance Criteria:**
- BUG-07: `ConfirmDialog.prompt.md` shall state BUG-03, BUG-05 and BUG-12.
- BUG-13: "MENU BAR & SHORTCUTS" shall state BUG-05 at each of the nine items.
- BUG-08: New tests shall fail without the fix and pass with it, for BUG-01, BUG-03, BUG-05, BUG-11 and BUG-12.
- BUG-09: IF a reproduction passes on today's code, THEN the proof shall stand under `## Auto Run Result`.

## Implementation Notes

- **Title-bar buttons:** each `pinOthers` call first enables what the store disabled and then disables again, so a new
  newest dialog, a closed one and a window opened meanwhile need no cases of their own. The store holds the buttons weakly.
- **`newestDialog`** is set when the dialog's window exists, not when the dialog is asked for. A dialog whose window cannot
  be created therefore hides nothing (BUG-10).
- **Menu bar:** `_dialogOpen` also greys the Change and Go items, Undo, Redo and the graph's View items, through `_ready`.
  Undo and Redo still act on a focused text field, in the dialog too.
- **Opener in another view:** `ZsSheet` forgets it after the first frame. Only a sheet with a window of its own does so; a
  sheet drawn in place behaves as before.
- **`_KeyWindows`** now keeps the fake controllers' `isActivated` in step with its key window, puts the Push window in front
  of the others and a dialog in front of it, and has the runner's and AppKit's moves as `runLoopTurn` and `gone`.
- **Not settled by a test:** an answer can bring an open window forward before the dialog's window is gone, and the runner
  can make the dialog key again in between. The dialog is then key as it closes, so its owner becomes key and not that
  window. Read in the code: the runner had already put the owner in front of it, so the result is the one from before this
  change. "Open config file" does not run into it, because bringing Settings forward first waits for a reply of the runner
  (`followDialog`), which comes after the timer that closes the dialog.
- **Old menu tests:** of the two tests that the plan wanted adapted, only "a sheet in the project window greys the project
  items; …" changed. "Find while Projects is key … grey under its sheet" holds under the new rule too, and it is the only
  test that reaches the Projects branch of `_find`.

## Plan Change Log

## Review Triage Log

### 2026-12-19 — Review pass
- verdicts: 47 findings — high 0, medium 9, low 27, false 6, maybe-false 5
- findings:
  - `[low]` `[reject]` (blind-hunter) A scroll or pinch under way when the dialog opens never gets its end — real: `admit` drops the end too, and the engine keeps the gesture open for that view until the next one. Rare, and the next gesture ends it. A fix adds a branch to `admit`, whose rule the plan keeps.
  - `[medium]` `[defer]` (blind-hunter) The About panel can be opened over a dialog, takes the keys and cannot be closed until the answer — see `deferred`.
  - `[false]` `[reject]` (blind-hunter) "A window the answer opened stays key" does not hold for a window that was already open — no dialog of today ends so: a quit question ends with the next question key, the Projects and project window paths run after a reply that comes later than the closing timer, and "Open config file" waits for the runner. See the Implementation Notes.
  - `[maybe-false]` `[reject]` (blind-hunter) The dialog closes while Zanshin is in the background, and the Push window may be key on return — AppKit's choice is not known. To settle: confirm a busy dialog, switch to another app, return with the Push window open. If true only low.
  - `[low]` `[patch]` (blind-hunter) The new menu rule contradicts the Zoom items, which stay on — the class comment of `AppMenuModel` and the design `readme.md` now name what stays on.
  - `[low]` `[patch]` (blind-hunter) The card's list of grey items leaves out the graph's — `ConfirmDialog.prompt.md` names them now.
  - `[low]` `[patch]` (blind-hunter) "VoiceOver finds only the newest confirmation" is too strong — the card says now that it finds no control in the content of the other windows, only their title-bar buttons, dimmed.
  - `[low]` `[patch]` (blind-hunter) The comment of `ZsSheet.openViews` tells the old menu rule — rewritten.
  - `[low]` `[patch]` (blind-hunter) `zs_sheet_window_scope.dart` still says ⌘W asks a dialog to close — rewritten.
  - `[medium]` `[patch]` (blind-hunter) No test fails without the "last dialog" condition in `_SheetWindow._destroy` — new test with two dialogs in `zanshin_window_host_test.dart`, seen failing without the condition.
  - `[low]` `[reject]` (blind-hunter) The tests leave out dialogs of the Push window and of the project window as owners — neither `_dialogOpen` nor `_destroy` asks for the owner's kind, so such a test covers no other line.
  - `[low]` `[patch]` (blind-hunter) The comment of `keyChanged` promises that the About panel is pinned, the test checks only its buttons — the runner test now checks `isMovable` too.
  - `[maybe-false]` `[reject]` (blind-hunter) Title-bar buttons that AppKit replaces would come back enabled — full screen cannot be switched while a dialog is key, its item is grey and the buttons are off. To settle: leave full screen while a dialog is open. If true only low.
  - `[medium]` `[patch]` (blind-hunter) Three words for one thing, and two cards missed — "dialog" in all texts this change wrote; `TrafficLights.prompt.md` has the disabled buttons. `Window.prompt.md` states the general rule only and stays.
  - `[low]` `[reject]` (edge-case-hunter) The owner closes before its dialog's window, then the Push window may become key — BUG-06 leaves out answers that close a window, and `activate` on a closed window does nothing.
  - `[false]` `[reject]` (edge-case-hunter) The dialog is key again as it closes, and its owner covers the window the answer brought forward — no dialog of today ends so, see the third row.
  - `[low]` `[reject]` (edge-case-hunter) Between the question and its window nothing is hidden from VoiceOver yet — milliseconds, and the dialog is not on the screen yet. A fix adds a second state.
  - `[low]` `[patch]` (edge-case-hunter) The Zoom items act while a dialog is open — wanted, they scale the dialog too, and BUG-05 does not name them. The texts say so now.
  - `[maybe-false]` `[reject]` (edge-case-hunter) Title-bar buttons that AppKit replaces would come back enabled — as above.
  - `[medium]` `[patch]` (verification-gap) No test that a closing dialog leaves its owner alone while another dialog is open — the new test with two dialogs.
  - `[false]` `[reject]` (verification-gap) The card promises more than the code does when the runner makes the dialog key again — the reviewer found no dialog that runs into it either.
  - `[low]` `[reject]` (verification-gap) The plan ticks two adapted tests, only one changed — no defect in the code: the other test still holds. Noted in the Implementation Notes.
  - `[low]` `[patch]` (verification-gap) The comment of `ZsSheet.openViews` tells the old menu rule — rewritten.
  - `[maybe-false]` `[reject]` (verification-gap) Title-bar buttons may come back enabled after AppKit rebuilt the title bar — as above.
  - `[false]` `[reject]` (intent-alignment) The tests stop one layer below the running app — the ticket names these surfaces. What shows only in the whole app is listed for Ralph below.
  - `[maybe-false]` `[reject]` (intent-alignment) BUG-06 is narrower while Zanshin is in the background — as in the fourth row.
  - `[false]` `[reject]` (intent-alignment) "Focus returns to the opener" is narrowed to the dialog's own window — needed for BUG-06: focus in another window makes that one key.
  - `[low]` `[reject]` (intent-alignment) Three sources say whether a dialog is open, with a gap between them — the gap is the milliseconds until the dialog's window exists.
  - `[medium]` `[defer]` (intent-alignment) About Zanshin opens a panel over the dialog — see `deferred`.
  - `[false]` `[reject]` (intent-alignment) The menu change is broader than BUG-05 — the graph's items were already grey while another window is key, and the dialog's window is one.
  - `[low]` `[patch]` (intent-alignment) The Zoom items contradict "every item that would reach a window behind it" — the texts name what stays on.
  - `[low]` `[reject]` (intent-alignment) Gestures under way end for no window — as in the first row.
  - `[low]` `[reject]` (intent-alignment) An outdated test for Find stays — its assertion holds, and it is the only one that reaches that branch.
  - `[medium]` `[patch]` (project-rules) "Sheet" and "confirmation" for the glossary's "dialog", and the menu rule reads as if it included the Push window — "dialog" in the texts this change wrote.
  - `[low]` `[patch]` (project-rules) The general menu rule is not what the code does (Zoom, Bring All to Front) — class comment and `readme.md` corrected.
  - `[medium]` `[patch]` (project-rules) The condition in `_destroy` has no test — the new test with two dialogs.
  - `[low]` `[patch]` (project-rules) `_KeyWindows` has the closing rule twice — `close` calls `gone`.
  - `[low]` `[patch]` (project-rules) `AppWindows.viewIdOf` is used only by tests now, and the comment of `openViews` is old — marked `@visibleForTesting`, comment rewritten.
  - `[low]` `[patch]` (design-and-wording) The card describes opening a listed project while a dialog waits, which is closed now — sentence deleted.
  - `[medium]` `[patch]` (design-and-wording) "Sheet" in the new menu texts — "dialog" there now.
  - `[low]` `[patch]` (design-and-wording) "Every item … greyed" is not true — the exceptions are named.
  - `[medium]` `[defer]` (design-and-wording) About Zanshin takes the keyboard, and its panel cannot be closed — see `deferred`.
  - `[low]` `[patch]` (design-and-wording) The claim about VoiceOver is too strong — the card names the dimmed title-bar buttons.
  - `[low]` `[patch]` (design-and-wording) The card leaves out a second open dialog — it says now which one VoiceOver finds and which one is key after the answer.
  - `[low]` `[patch]` (design-and-wording) The card of the traffic lights does not know the disabled buttons — added.
  - `[low]` `[patch]` (design-and-wording) The comment of `ZsSheet.openViews` is old — rewritten.
  - `[low]` `[patch]` (design-and-wording) The comment about ⌘W is old — rewritten.

## Design Notes

- **Why the root, not the dialog:** VoiceOver and the Finder reach a window without a mouse event, so the monitor cannot
  stop them. `ZanshinWindowRoot` is under every window's content (AD-11), the dialog's own included, so it compares keys.
- **Why `isActivated`:** it is `NSWindow.isKeyWindow`. Only a key dialog leaves the choice of the next key window to
  AppKit, which takes the frontmost one: the floating Push window. Activating the owner in any other case would bring
  Zanshin in front of another app, or cover the window that the answer opened.
- **Two orders at the close:** the opener's focus request makes the owner key; the runner makes the dialog key again on the
  next turn of the run loop, before or after the dialog's window closes. Both must end with the owner key.

## Verification

**Commands:** (no full gate in this run)
- `cargo make --allow-private test-runner` -- expected: all RunnerTests pass
- `cargo make test-app test/app test/features/window test/features/projects` -- expected: pass
- `flutter test` in `packages/zanshin_ui` -- expected: pass
- `cargo make --allow-private test-dart-analyze`, `… test-ui-analyze` -- expected: no finding
- `dart format --output=none --set-exit-if-changed .` in `app` and `packages/zanshin_ui` -- expected: nothing to change

**Manual checks (if no CLI):**
- Visual check in the catalogue, light and dark, when `ZsSheet` changed: `ZsConfirmDialog`'s use cases look as before.
- Only in the whole app (Ralph): VoiceOver finds only the dialog's controls; the menu bar opens by mouse while a dialog is
  open; grey title-bar buttons on hover; the owner is key after the answer with the Push window open.

**Checks run, after the fixes of the review:**
- `cargo make --allow-private test-runner`: exit 0, all 61 RunnerTests passed.
- `cargo make test-app test/app test/features/window test/features/projects`: +945, all passed.
- `flutter test` in `packages/zanshin_ui`: +688, all passed.
- `cargo make --allow-private test-dart-analyze` and `… test-ui-analyze`: no finding.
- `dart format --output=none --set-exit-if-changed .` in `app` and `packages/zanshin_ui`: nothing to change.
- Visual check in the catalogue, light and dark, of the three use cases under `## Auto Run Result`: they match the card and
  look as before.

**Checks run before the review only:** `cargo make test-app test/features/sync test/features/settings
test/features/graph/revset_configs` (the other features that ask in dialogs): +1073, all passed. The review changed no
running code after that, only tests, comments, documents and one annotation. `test/features/settings` ran again and passed.

**Not run:** the full gate (rule of this run) and the checks in the whole app.

**Witnesses** (each seen failing without its fix):
- BUG-01: `RunnerTests.testTheModalMonitorSwallowsTheEventsOfAnotherWindowAndLeavesItTheMouseUp`:
  `XCTAssertNil failed: "NSEvent: type=LMouseDown …" - a mouse down is dropped`; the drag and the scroll failed too.
- BUG-11: `RunnerTests.testWhileADialogIsOpenTheOtherWindowsRefuseAnAccessibilityPressOnTheirTitleBarButtons`:
  `XCTAssertEqual failed: ("["close", "zoom"]") is not equal to ("[]") - the project window`; also for a window opened
  meanwhile and for one the store does not hold.
- BUG-03, BUG-04: `sheet_windows_test.dart`, "VoiceOver finds only the newest dialog: …":
  `Expected: ['Answer main']  Actual: ['main', 'projects', 'Answer main']`.
- BUG-12: `sheet_windows_test.dart`, 'while "Delete group" asks, Projects takes no folder from the Finder':
  `Expected: false  Actual: <true>`.
- BUG-05: `app_menu_model_test.dart`, "a dialog over the window projects (settings, revset-configs) greys every item that
  would reach a window behind it": `Expected: empty  Actual: ['Settings…', 'All Projects…', 'Open Recent', …]`. And "a dialog
  in the project window greys the project items, whichever window is key": `Expected: false  Actual: <true>`.
- BUG-06: `zanshin_window_host_test.dart`, "the answer to a dialog over Projects leaves Projects key, …", five of six cases:
  `Expected: 'projects'  Actual: 'push'`, and `Actual: 'main'` with the opener in the project window and the dialog key
  again only after its window closes.
- BUG-06, dialog not key as it closes: "a window that the answer to a dialog made key stays key" passed on the old code. With
  only the `wasKey` condition taken out it failed: `Expected: empty  Actual: ['projects']`.
- BUG-06, opener: `zs_sheet_test.dart`, "closing does not give the focus back to an opener in another window":
  `Expected: <false>  Actual: <true>`.
- BUG-06, two dialogs: "the answer to the newer of two dialogs leaves the older one key and activates no window". With only
  the "last dialog" condition taken out it failed: `Expected: empty  Actual: ['projects']`.

## Auto Run Result

Status: built

**Summary:** While a dialog is open, the app's other windows take no click, no scrolling and no folder from the Finder.
VoiceOver finds no control in their content, and their title-bar buttons are off. The menu items that would open another
window, bring one to the front or act in one are grey. After the answer the window the dialog belongs to is key, also with
the Push window in front of it. One way past the dialog is left, About Zanshin (see `deferred`).

**Files changed:**
- `app/macos/Runner/WindowFrameStore.swift`: the event monitor drops what `admit` refuses; the title-bar buttons of the other
  windows are disabled while a dialog is open.
- `app/lib/src/features/window/app_windows.dart`: `newestDialog`, the key of the newest open dialog; `viewIdOf` is for tests.
- `app/lib/src/features/window/zanshin_window_root.dart`: hides the other windows' content from VoiceOver and the Finder.
- `app/lib/src/features/window/sheet_windows.dart`: the last dialog that closes while key makes its owner key.
- `app/lib/src/app/menu/app_menu_model.dart`: one question, "is a dialog open", greys the items.
- `packages/zanshin_ui/lib/src/materials/zs_sheet.dart`: an opener in another window gets no focus back.
- `packages/zanshin_ui/lib/src/materials/zs_sheet_window_scope.dart`: a comment.
- `app/macos/RunnerTests/RunnerTests.swift`, `app/test/app/boot/zanshin_window_host_test.dart`,
  `app/test/app/menu/app_menu_model_test.dart`, `app/test/features/window/sheet_windows_test.dart`,
  `packages/zanshin_ui/test/materials/zs_sheet_test.dart`: the tests named under "Witnesses".
- `ConfirmDialog.prompt.md`, `TrafficLights.prompt.md` and `readme.md` of the design system: the new behaviour.

**Review:** 47 findings from six reviewers.
- Patched: 2 medium and 10 low entries (6 medium and 19 low rows). The medium ones: no test for two open dialogs, and three
  words for "dialog".
- Deferred: 1 medium entry (3 rows), About Zanshin while a dialog is open. For Ralph.
- Rejected (reasons in full in the log):
  - Gestures under way when the dialog opens (low, 2 rows): rare, the next gesture ends them, a fix changes `admit`'s rule.
  - Tests without the Push window and the project window as owners (low): they cover no other line.
  - The owner closes before its dialog (low): BUG-06 leaves such answers out.
  - The gap until the dialog's window exists (low, 2 rows): milliseconds.
  - The plan ticks two adapted tests, and the old Find test stays (low, 2 rows): that test still holds.
  - A window that the answer brought forward loses the key status (false, 3 rows): no dialog of today ends so.
  - The tests stop below the running app; focus goes back to fewer openers; the menu change is too broad (false, 1 row each):
    the ticket names the surfaces, BUG-06 needs it, and those items were grey already.
  - The dialog closes in the background (maybe-false, 2 rows) and AppKit replaces title-bar buttons (maybe-false, 3 rows):
    low if true; the log says what would settle them.

**Follow-up review:** not recommended. Two medium entries were patched, but the patches changed tests, comments, documents
and one annotation, no running code, so no specific unverified risk can be named.

**How the fixes were made:** for about two minutes the implementation subagent and the run itself edited the same files. The
subagent was stopped, and the run then read the whole change to the code again and ran the checks on the result.

**Use cases in the catalogue** (nothing to click; the dialog is drawn in place there and looks as before):
- `controls/confirmdialog/state-matrix`
- `controls/confirmdialog/interactive`
- `materials/sheet/over-islands`

**Only in the whole app (Ralph):**
- While a dialog is open, VoiceOver finds the dialog's controls, and of the other windows only the dimmed title-bar buttons.
- The menu bar opens with the mouse while a dialog is open, and the items above are grey.
- The title-bar buttons of the other windows are grey on hover while a dialog is open.
- With the Push window open, answer a dialog of Projects: Projects is key afterwards, not the Push window.

**Residual risks:**
- The tests for the key window use a model of AppKit, not AppKit.
- A pinch that is interrupted by a dialog ends for its window only with the next pinch there.

**Reproductions that passed on the old code (BUG-09):**
- BUG-10: "a dialog whose window cannot be created hides no window from VoiceOver" (`sheet_windows_test.dart`). Nothing hid a
  window before; the test guards the new hiding.
- BUG-06, one case of six: the opener is in Projects and the dialog becomes key again only after its window closes. The
  opener's focus had already made Projects key.
- BUG-06, "a window that the answer to a dialog made key stays key", see "Witnesses".
