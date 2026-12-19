---
id: 135
type: bug
title: "While a dialog is open, clicks, VoiceOver and the menu bar no longer reach the windows behind it [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R6]
context:
  - _bmad-output/project-context.md
  - _bmad-output/initiative-zanshin/architecture-zanshin/architecture-zanshin.md
  - _bmad-output/implementation-artifacts/design_system/readme.md
  - _bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/window/Window.prompt.md
after: []
refined: true
hitl: false
risk: medium
severity: P2
---

# While a dialog is open, clicks, VoiceOver and the menu bar no longer reach the windows behind it [fix] [UI]

## Description

*(Added 2026-12-18, Ralph — found while the new reviewers of the story loop were tried on old changes.)*

A dialog that asks something must be answered first. Today four ways lead past it: the mouse, VoiceOver, menu items such
as Find, and a folder dragged from the Finder.

## Reproduction

Read in the code, not tried in the app. Item 1 is confirmed with a small Swift program.

1. Mouse: in the Projects window, choose Delete group in a group's menu, or close a project with an unsaved description,
   so that a dialog shows. Click, drag or scroll beside it.
   - **Observed:** The window behind the dialog takes the click, the drag and the scrolling.
   - **Expected:** Nothing happens there. A click brings the dialog back to the front, as today.
2. VoiceOver: with the same dialog open, move the VoiceOver cursor to the window behind it and press a control.
   - **Observed:** VoiceOver finds the controls there, and the press works.
   - **Expected:** VoiceOver finds only the dialog's controls.
3. Menu bar: with a project open, open the Projects window and one of its dialogs. Press ⌘F.
   - **Observed:** The project window comes to the front for a moment. Settings…, All Projects…, Open Recent, Reload and
     the others of BUG-05 work too. Close Window cancels the dialog.
   - **Expected:** These items are grey and their shortcuts do nothing.
4. Finder: with the dialog of step 1 open, drag a folder from the Finder onto a row of the Projects window.
   - **Observed:** The row takes the folder.
   - **Expected:** The window refuses it.

## Cause Hypothesis

- Item 1: the runner's event monitor gives a dropped event back, because the fallback for "no store" also takes the answer
  "drop it".
- Items 2 and 4: the window that a dialog belongs to draws nothing in its place since dialogs have windows of their own.
  So the part that keeps the rest away is missing.
- Item 3: the menu asks whether the Projects window is key. While its dialog is open, the dialog's own window is key.

## Acceptance Criteria

"Another window" means every window of the app but the newest open dialog and the windows it owns.

**Mouse and drag**

- **BUG-01 — Events:** WHILE a dialog is open, a mouse press, a drag, scrolling or a gesture on another window shall not
  reach that window.
- **BUG-02 — Ends of a press:** WHEN a press that began before the dialog opened ends on another window, the window shall
  get its end, as today.
- **BUG-12 — Finder:** WHILE a dialog is open, every other window shall refuse a folder dragged from the Finder.

**VoiceOver**

- **BUG-03 — Hidden:** WHILE a dialog is open, the content of every other window shall offer VoiceOver no control.
- **BUG-04 — Back again:** WHEN a dialog closes, the newest dialog still open, or every window if none is, shall offer
  VoiceOver its content again.
- **BUG-10 — The dialog:** WHILE a dialog is open, the newest dialog shall offer VoiceOver all its controls.
- **BUG-11 — Title bar:** WHILE a dialog is open, the title-bar buttons of every other window shall do nothing on a
  VoiceOver press.

**Menu bar**

- **BUG-05 — Menu items:** WHILE a dialog is open in any window, Settings…, All Projects…, Open Recent, Project Settings…,
  Close Window, Find, Edit Configurations…, Reload and Window › Projects shall be grey.

**After the answer**

- **BUG-06 — Active window:** WHEN a dialog closes, no other dialog is open and its answer opens or closes no window, the
  window it belongs to shall be key.

**Rules and proof**

- **BUG-07 — Card:** The card `ConfirmDialog.prompt.md` shall state BUG-03, BUG-05 and BUG-12.
- **BUG-13 — Design rules:** The design rules' section "MENU BAR & SHORTCUTS" shall state BUG-05 at each item.
- **BUG-08 — Regression tests:** New tests shall fail without the fix and pass with it, for BUG-01, BUG-03, BUG-05, BUG-11
  and BUG-12.
- **BUG-09 — No-change proof:** IF a reproduction passes on today's code, THEN the implementer shall record the proof
  under `## Auto Run Result`.

## Invariants & Boundaries

- Must not change: a click on another window brings the dialog, and the window it belongs to, back to the front.
- Must not change: the menu bar opens, and the Dock and Quit work while a dialog is open.
- Must not change: the dialog drawn in place, as the catalogue shows it.

## Verification

| Case / ID | Input / Condition | Expected Observable Output | Check Method |
| --- | --- | --- | --- |
| BUG-01, 02 | A dialog is open; press, drag, scroll and the end of a press on another window go through the function that the installed monitor runs | Nothing for the first three, the event itself for the last | Swift test, seen failing first |
| BUG-03, 04, 10 | Two windows with a button each; a dialog opens over each in turn, then they close one by one | Only the newest dialog's buttons; then the older one's; then both windows' buttons | Widget test, seen failing first |
| BUG-05 | A project and the Projects window are open; a dialog over Projects, with the dialog's window key | Each item of BUG-05 is grey | Widget test, seen failing first |
| BUG-05 | The same with a dialog over Settings and over jj log Configurations | Each item of BUG-05 is grey | Widget test |
| BUG-06 | A dialog over the Projects window closes; the project window and the Push window are open too | The Projects window is key | Widget test with the stand-in `_KeyWindows` |
| BUG-11 | A dialog is open, then closes | The other window's close button refuses the press, then takes it | Swift test, seen failing first |
| BUG-12 | Delete group asks; a folder is dragged over a tree row | Refused | Widget test, seen failing first |

Verify: in the running app with VoiceOver on, only the dialog's controls can be reached. After the answer, the window the
dialog belongs to is key, also with the Push window open.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R6
- broken rules — _bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md: "the
  app's other windows take no clicks", "no other window of the app comes to the front or becomes key" and "focus returns
  to the opener"; _bmad-output/implementation-artifacts/design_system/readme.md, "MENU BAR & SHORTCUTS", the entries for
  Find and Close Window. No document speaks of VoiceOver here; BUG-07 adds that.
- architecture — _bmad-output/initiative-zanshin/architecture-zanshin/architecture-zanshin.md, AD-11 and the row for
  `app/macos/Runner/`

## Notes

- Decision: 2026-12-18 (Ralph) — one ticket for all items.
- Decision: 2026-12-10 (Ralph) — Mac conventions win over earlier decisions on windows and dialogs.
- Decision: 2026-12-19 (Ralph) — the ticket closes every way found: all the menu items of BUG-05, the title-bar buttons
  (BUG-11) and a folder from the Finder (BUG-12).
- Item 1, code: `installModalMonitor` in `app/macos/Runner/WindowFrameStore.swift` has `self?.admit(event) ?? event`. The
  tests in `app/macos/RunnerTests/RunnerTests.swift` call `admit` themselves, so none notices. The test host never runs a
  local event monitor on a sent event (a comment there), so the new test must call the function that the monitor runs.
- Item 2, code: `build` in `packages/zanshin_ui/lib/src/materials/zs_sheet.dart` returns `SizedBox.shrink()` for a dialog
  with a window of its own. `BlockSemantics` is only in `_SheetLayer`. A press through VoiceOver is no mouse event, so
  `admit` does not see it.
- Item 2, trap: each dialog's window has a `ZanshinWindowRoot` too, so hiding whenever some dialog is open would hide the
  dialog as well. `ZsSheet.openViews` holds the views that dialogs belong to, not the dialogs' own views or their order;
  `AppWindows` has the order. A listener must defer its rebuild (comment there). `ZanshinWindowRoot` is the one place all
  window content passes (AD-11). The catalogue does not use it.
- BUG-11, code: `pinOthers()` in `WindowFrameStore.swift` already visits every window but the newest dialog and undoes its
  change. `MainWindowChrome.swift` keeps the buttons pressable for VoiceOver on purpose. Do not rely on AppKit's
  `accessibilityModal`: whether VoiceOver respects it is not documented.
- Item 3, code: `_find` and `_sheetIn` in `app/lib/src/app/menu/app_menu_model.dart`. The test "Find while Projects is key
  runs the Projects content's registered search focus; grey under its sheet" checks a state that the app no longer has.
  Another test there expects two of the items of BUG-05 enabled and changes.
- Item 4, code: `projects_window.dart` refuses a drop only during an offer or a failure; a row of `projects_tree.dart`
  always accepts.
- BUG-06 was not seen failing; reading the code did not settle it. `ZsSheet._returnFocus` asks for the opener's focus, and
  AppKit picks the frontmost window when the dialog's window closes. A Swift test cannot prove it, because the test host is
  never active. The stand-in is in `zanshin_window_host_test.dart`.
- The run cannot try it in the running app (`run-rules.md`, "Background work"). The tests are the reproduction.
