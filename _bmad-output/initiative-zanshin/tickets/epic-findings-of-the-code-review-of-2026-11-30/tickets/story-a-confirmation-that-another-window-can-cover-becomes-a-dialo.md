---
id: 77
type: story
title: "A confirmation that another window can cover becomes a dialog window that stays in front [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R3]
after: [71, 26]
refined: true
hitl: false
risk: medium
---

# A confirmation that another window can cover becomes a dialog window that stays in front [fix] [UI]

## Description

*(Added 2026-12-09, Ralph — from the app check of Story 14.71.)*

Every confirmation in the app is a `ZsConfirmDialog` drawn inside its own window. The Push window and the revset
Configurations window float above the others while Zanshin is active, so they cover a sheet in the window below them.
Seen in the running app: switching projects during a push shows Story 14.71's leave sheet in the project window,
behind the Push window; only the Push window's progress is visible, and nothing says that the switch waits for an
answer. On quit, a question in a window that lies behind another is hidden the same way. Flutter's
`DialogWindowController` with a parent does not help: on macOS it becomes a native sheet on the parent window and is
covered the same way. Every confirmation therefore moves into a dialog window of its own that stays in front, so the
app has one way to ask.

## Requirements

1. **Each confirmation is reproduced first** (R3; epic C1)
   **Given** each of the eight confirmations listed in Notes
   **When** the story starts
   **Then** the plan records which window can cover it, and when

2. **A confirmation shows in a dialog window of its own** (R3)
   **Given** any of the eight confirmations
   **When** it is raised
   **Then** it shows in a dialog window of its own, placed over the window it belongs to

3. **The dialog window floats while Zanshin is active** (R3)
   **Given** an open confirmation dialog window
   **When** Zanshin is the active app
   **Then** the dialog window lies above every other window of the app, the Push and the Configurations window included
   **And** once another app is active, it lies at the normal window level

4. **The other windows take no input while it is open** (R3)
   **Given** an open confirmation dialog window
   **When** the user clicks another window of the app
   **Then** the click does not reach that window
   **And** that window does not come in front of the dialog window

5. **The confirmation keeps its content and keys** (R3)
   **Given** a confirmation in its dialog window
   **When** it is shown
   **Then** its title, text, buttons and keys are the ones it has today (Story 14.27)
   **And** a button's choice has the effect it has today

6. **The leave sheet keeps all its variants** (R3)
   **Given** the leave sheet of Stories 14.71, 14.26 and 14.74
   **When** it asks to switch, close, quit or open, and when it waits or shows a failure
   **Then** each variant shows in the dialog window, waiting and failure states included

7. **On quit, the window in front asks first** (R3)
   **Given** quitting asks more than one question in different windows
   **When** the user quits
   **Then** the window in front asks first, then the others in the order they lie behind it

8. **A window comes to the front before it asks** (R3)
   **Given** a question on quit that belongs to a window behind another
   **When** its turn comes
   **Then** that window comes to the front before its dialog window shows

9. **The design system names the dialog window** (R3)
   **Given** `ConfirmDialog.prompt.md`
   **When** this story is done
   **Then** it says that a confirmation shows in a dialog window of its own that floats while Zanshin is active
   (`design-artifacts`, repo files only)

## Boundaries

- Must not change: the confirmations' wording, buttons and effects; the Push window stays a window of its own (Story
  11.12).
- Non-goal: a native `runModal` in the runner (a second run loop beside the Flutter engine, not tried here); making
  the Push window a sheet on the project window.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R3, C1–C2
- design — _bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md
- related — 14.71, 14.26, 14.74, 14.27, 11.12

## Notes

- Decision: 2026-12-10 — changes criterion 3: when Zanshin loses focus, its windows keep their order among themselves (a confirmation above the Push or Configurations window, those above the project window); only toward other apps do they drop to the normal level. Seen in the app check of this story: on deactivation the Push window went behind the project window while the wait dialog stayed visible (Ralph).
- Decision: 2026-12-10 — the story updates the repo-kept design system's ConfirmDialog card to name the dialog window; publishing stays Ralph's (Ralph).
- Decided (Ralph, 2026-12-09): variant A — a dialog window at floatingWhileActive, app-modal while open; for the leave and the quit sheet together, and checked for every other confirmation.
- Decided (Ralph, 2026-12-09): all eight confirmations move, also those raised in their own window (ref delete, Projects offer and question, remote removal), so the app has one way to ask.
- Decided (Ralph, 2026-12-09), from his own use of the app: when quitting asks more than one question, the window in front asks first, then the others in the order they lie behind it (in his example: Fetch clicked in the project window, the Settings window behind it with unsaved config edits → the fetch question comes first). Each window that asks comes to the front before it asks, so no question waits in a window behind another. Seen: with the project and the Settings window open, a click on Fetch put the project window over Settings; on quit, Settings' discard question was hidden behind it. Claude's app check had missed this: Marionette's screenshots draw each window on its own, whatever lies over it.
- Research (2026-12-09): Cocoa's old guidance puts an alert without a window (app-modal) for what concerns the whole app, quitting among it, and a sheet for one window; Safari asks with an app-modal alert when quitting during a download. Firefox fixed the same covering with a higher level while active, normal while inactive (Mozilla bug 395334).
- The leave sheet has an Open variant since Story 14.74 (opening a project from the Projects window while a clone or creation runs, also merged with the open project's push or fetch, shown on the Projects window); 14.77 turns it into a dialog window with the sheet's other variants (Ralph, 2026-12-10).
- The eight confirmations (search of 2026-12-09, all `ZsConfirmDialog` uses). Raised by something outside the window: the leave and quit sheet (`leave_sheet.dart`, also the Projects window's close sheet during a clone and the Open variant of 14.74), the Settings window's discard question on quit or close (`settings_window.dart`, `settings-config-discard`), the Configurations window's discard question (`revset_configs_window.dart`). Raised in their own window: deleting a bookmark or tag (`ref_delete_sheet.dart`), the Projects window's offer and question sheets (`projects_window.dart`), removing a remote in Settings (`settings_window.dart`).
- What is there: `WindowLevel.floatingWhileActive` already exists for the Push and the Configurations window (app/lib/src/features/window/app_windows.dart); `RememberedDialogWindowController` is a dialog window the runner moves over the visible project window (app/lib/src/features/window/remembered_dialog_window_controller.dart).
- Witnesses: a test that opens the Push window over the project window, switches projects during a push, and sees the leave sheet in a window above the Push window; a test that a click on the project window while the dialog is open neither reaches it nor brings it in front of the dialog; a test that quitting with a fetch in the project window and unsaved config edits in a Settings window behind it asks the fetch question first, then brings Settings to the front and asks there (each seen failing before the change).
- Check in the running app (Marionette, plus a real screenshot of the screen: Marionette draws each window on its own, whatever lies over it): with a slow remote (a `pre-receive` hook that sleeps), switch projects during a push with the Push window open — the leave sheet shows above the Push window, and a click on the project window does not hide it; ⌘Q during a clone shows the quit sheet in front.
