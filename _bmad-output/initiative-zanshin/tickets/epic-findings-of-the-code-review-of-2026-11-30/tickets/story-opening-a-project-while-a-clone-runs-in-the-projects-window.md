---
id: 74
type: story
title: "Opening a project while a clone runs in the Projects window asks first [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R3]
after: [26]
refined: true
hitl: false
risk: medium
---

# Opening a project while a clone runs in the Projects window asks first [fix] [UI]

## Description

*(Added 2026-12-09, Ralph — from the story loop of 14.27, 14.71 and 14.26. Re-scoped 2026-12-10, Ralph.)*

Opening a project in the Projects window while a clone or a creation runs there closes the Projects window without
asking, and the clone runs on with no window: ⌘Q then has no window for Story 14.26's quit sheet, and a Retry on a
failed clone does nothing. The close button and ⌘W already ask (Story 14.26). Opening a project now asks the same
way, so a clone never outlives its Projects window.

## Requirements

1. **Opening asks** (R3)
   **Given** a clone or a creation that runs in the Projects window
   **When** the user opens a project from the Projects window
   **Then** the Projects window shows Story 14.71's leave sheet
   **And** no project opens and the Projects window stays open yet

2. **The sheet names the open** (R3)
   **Given** the sheet for a clone
   **When** it is shown
   **Then** its title asks "Open while the clone runs?" ("the creation" for an init or a convert), with the text of
   Story 14.26's clone sheet
   **And** its buttons are "Cancel" (Esc), "Stop and Open" and "Wait and Open", the default (↩)
   **And** during a creation it offers only "Cancel" and "Wait and Open", as Story 14.26 decided for quitting

3. **Cancel keeps the Projects window** (R3)
   **Given** the sheet, asking or waiting
   **When** the user picks Cancel or presses Esc
   **Then** the sheet goes, no project opens, and the clone or creation runs on in the Projects window

4. **Wait and Open waits, then opens** (R3)
   **Given** the sheet
   **When** the user picks Wait and Open
   **Then** the sheet waits, as Story 14.71's sheet does
   **And** once the clone or creation succeeds, the chosen project opens and the Projects window closes, as today

5. **Stop and Open stops, then opens** (R3)
   **Given** the sheet during a clone
   **When** the user picks Stop and Open
   **Then** the clone stops as the clone form's Cancel stops it, then the chosen project opens

6. **A failure keeps the Projects window** (R3)
   **Given** the sheet waiting
   **When** the clone or creation fails
   **Then** no project opens, and the same sheet shows the error with "Keep Open" (the default, ↩ and Esc), "Retry"
   and "Open Anyway"
   **And** Retry clones (or creates) again with the same input and the sheet goes back to waiting
   **And** Open Anyway opens the chosen project and closes the Projects window

7. **Opening asks once** (R3)
   **Given** an open project whose push or fetch runs, and a clone or a creation in the Projects window
   **When** the user opens another project from the Projects window
   **Then** one sheet on the Projects window names all of them, and its choice applies to all of them
   **And** it offers Stop and Open only when every one of them can stop, as Story 14.26 decided for quitting

8. **A clone that ends while the sheet waits opens nothing** (R3)
   **Given** the sheet of criterion 7 waiting
   **When** the clone succeeds first
   **Then** its project joins the list without opening
   **And** once the push or fetch ends too, the project the user chose opens

9. **A clone that ends during a push or fetch still asks** (R3; must stay as today)
   **Given** an open project whose push or fetch runs, and a clone in the Projects window
   **When** the clone succeeds and would open its project
   **Then** Story 14.71's switch sheet asks about the push or fetch before the project opens
   **And** Cancel keeps the open project, and the cloned project joins the list

10. **The design system shows the sheet** (R3)
   **Given** `ConfirmDialog.prompt.md` (its clone example)
   **When** this story is done
   **Then** it names the open variant's title and buttons (`design-artifacts`, repo files only)

## Boundaries

- Must not change: opening a project with no clone or creation running; the close sheet and the quit sheet of Story
  14.26; what a clone or creation sends to jj.
- Non-goal: the sheet's wording beyond the verb; stopping a creation.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R3, C1–C2, decision 14.d
- design — _bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md
- related — 14.26, 14.71, 14.27

## Notes

- Decision: 2026-12-10 — opening a project in the Projects window while a clone or creation runs asks with the leave sheet (Cancel, Stop and Open, Wait and Open), instead of closing the window without asking. This replaces the first scope (⌘Q reopens the Projects window; Retry works after the window came back): opening was the only way a clone outlived its window (Ralph).
- Decision: 2026-12-10 — Retry works wherever the sheet shows; with the Projects window kept alive it always can (Ralph).
- Decision: 2026-12-10 — with a push or fetch and a clone or creation running, opening a project from the Projects window asks in one sheet, on the Projects window where the user acts, as ⌘Q asks once (Ralph).
- Decision: 2026-12-10 — the sheet stays a sheet in its window here; Story 14.77 turns it into a dialog window with the other variants of the leave sheet (Ralph).
- What is there for criterion 9: a clone asks the leave guards before it starts and again before it switches (`_clone`, app/lib/src/features/projects/project_session.dart); a refused switch adds the project to the list.
- What is there: a project opened in the Projects window opens the project window, then closes the Projects window with no ask (`_afterOpenInProjects`, app/lib/src/app/app_window_coordinator.dart); the close button and ⌘W ask through `askProjectsClose` (app/lib/src/features/sync/leave_sheet_model.dart).
- Witnesses: with a held clone, opening a project from the Projects window shows the sheet and opens nothing; Wait and Open opens the project once the clone ends; Stop and Open stops the clone and opens; a clone that fails while the sheet waits shows the failure, and Retry clones again; a clone and a fetch running, opening a project asks once, naming both (each seen failing before the change). Criterion 9 holds today: its test pins it and needs no failure.
- Check in the running app (Marionette): start a clone, open another project from the list, see the sheet.
