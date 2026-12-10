---
id: 78
type: story
title: "A window with unsaved edits shows it the macOS way [feature] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R3]
after: []
refined: true
hitl: false
risk: low
---

# A window with unsaved edits shows it the macOS way [feature] [UI]

## Description

*(Added 2026-12-09, Ralph — from his use of the app after the app check of Story 14.71.)*

With the project and the Settings window open, a click in the project window puts it over Settings. Nothing then says
that Settings still holds unsaved edits to a config file; the user learns it only when quitting asks. macOS has a
standard sign for this: a window whose `isDocumentEdited` is set shows a dot in its close button and a mark beside its
name in the Window menu. The runner sets it nowhere today.

## Requirements

1. **It is reproduced first** (R3; epic C1)
   **Given** a config file edited in Settings without saving, and the project window brought to the front
   **When** the story starts
   **Then** the plan records what the Settings window's close button and the Window menu show

2. **Unsaved edits set the edited state** (R3)
   **Given** a window that can hold unsaved edits
   **When** it gets its first unsaved edit
   **Then** the window's edited state is set
   **And** its close button shows the dot and the Window menu marks it

3. **Saving clears the edited state** (R3)
   **Given** a window whose edited state is set
   **When** its edits are saved
   **Then** the window's edited state is cleared

4. **Discarding clears the edited state** (R3)
   **Given** a window whose edited state is set
   **When** its edits are discarded or reverted
   **Then** the window's edited state is cleared

5. **Every window whose edits can be lost is covered** (R3)
   **Given** the app's windows
   **When** the story is done
   **Then** the Settings window's config file page and the Configurations window's draft follow criteria 2–4
   **And** any other window with edits that can be lost follows them too, and the plan names each one it found

## Boundaries

- Must not change: what saving, discarding or quitting does.
- Non-goal: a sign that a window is merely open (Ralph, 2026-12-09: other apps show none; the Window menu lists the
  open windows already); the questions on quit (Story 14.77).

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R3, C1–C2
- related — 14.77

## Notes

- Decided (Ralph, 2026-12-09): show unsaved edits with macOS's edited state; no sign for a window that is only open.
- Witnesses: a test that the Settings window's edited state follows the config file page's unsaved edits — set on the first edit, cleared on save and on discard; the same for the Configurations window's draft (each seen failing before the change). The runner side gets an XCTest where it adds code.
- Check in the running app: edit a config file in Settings without saving and bring the project window to the front — the Settings window's close button shows the dot, and the Window menu marks it; save — both go. Marionette cannot see the close button or the Window menu: take a real screenshot of the screen.
