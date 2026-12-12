---
id: 84
type: story
title: "Closing, switching and quitting ask about the inspector's kept drafts [feature] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R3]
after: [78, 77]
refined: true
hitl: false
risk: medium
---

# Closing, switching and quitting ask about the inspector's kept drafts [feature] [UI]

## Description

*(Added 2026-12-10, Ralph — deferred by Story 14.78.)*

Since Story 14.78 the project window shows the macOS edited dot while the inspector keeps a description the user typed
and has not saved (in the describe form or in the composer). On macOS that dot says that closing asks, but closing,
switching and quitting still drop these drafts without a word. They ask now. A draft of a change that has left the
repository goes on its own, and the dot with it.

## Requirements

1. **It is reproduced first** (R3; epic C1)
   **Given** a typed description that was not saved
   **When** the user closes the project, and in a second try abandons the change
   **Then** the plan records that nothing asks, and what the dot shows

2. **Leaving asks about drafts** (R3)
   **Given** an open project with at least one unsaved draft in the inspector
   **When** the user closes the project, opens another project, or quits
   **Then** the project window comes to the front and a confirmation asks, and nothing closes, switches or quits yet

3. **The question names the drafts** (R3)
   **Given** the confirmation for one draft
   **When** it is shown
   **Then** its title is "Discard your unsaved description?", its text "You typed it in the inspector and haven't saved
   it. Cancel keeps it here.", and its buttons are "Cancel" and "Discard description"
   **And** for several drafts the title is "Discard 2 unsaved descriptions?", the text "You typed them in the inspector
   and haven't saved them. Cancel keeps them here.", and the button "Discard descriptions"

4. **It behaves like Settings' discard question** (R3)
   **Given** the confirmation
   **When** the user uses its keys
   **Then** they do what they do in Settings' "Discard your edits" question
   **And** it shows in a dialog window of its own (Story 14.77)

5. **Cancel keeps everything** (R3)
   **Given** the confirmation
   **When** the user picks Cancel or presses Esc
   **Then** the project stays open with its drafts, and nothing closes, switches or quits

6. **Discard lets the leaving go on** (R3)
   **Given** the confirmation
   **When** the user picks Discard
   **Then** the project closes or switches, or the app quits

7. **The drafts question comes before the push question** (R3)
   **Given** unsaved drafts and a running push or fetch
   **When** the user closes, switches or quits
   **Then** the drafts question asks first, and after Discard the leave sheet of Story 14.71 asks

8. **A later Cancel still keeps the drafts** (R3)
   **Given** Discard picked, and a later question of the same leaving
   **When** the user picks Cancel there
   **Then** the project stays open and the drafts are still in the inspector

9. **No unsaved draft, no question** (R3)
   **Given** an inspector whose drafts equal the descriptions they started from, or that has none
   **When** the user closes, switches or quits
   **Then** no drafts question shows

10. **A draft of a change that left the repository goes** (R3)
    **Given** a draft of a change that is then abandoned, in the app or by another program
    **When** the project reloads
    **Then** the draft is dropped
    **And** the dot goes when no other unsaved draft is left

11. **A draft of a change that is only hidden stays** (R3)
    **Given** a draft of a change that the graph's current search or view does not show, but that is in the repository
    **When** the project reloads
    **Then** the draft stays

12. **A failed check keeps the draft** (R3)
    **IF** the app cannot find out whether a draft's change is still in the repository,
    **THEN** the draft stays

13. **The design system shows the question** (R3)
    **Given** `ConfirmDialog.prompt.md`
    **When** this story is done
    **Then** it names this question with its texts and buttons (`design-artifacts`, repo files only)

## Boundaries

- Must not change: the leave sheet of Stories 14.71, 14.26 and 14.74; the discard questions of Settings and the
  Configurations window; the inspector's own Cancel and Discard.
- Non-goal: a Save button in the question; keeping drafts across app starts; bringing a dropped draft back when the
  user undoes the abandon.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R3, C1–C2, decision of 2026-12-10 (the Mac way)
- design — _bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md
- related — 14.78, 14.77, 14.71, 14.26, 14.74

## Notes

- Decided (Ralph, 2026-12-10): closing and quitting ask about kept inspector drafts, and drafts of changes no longer in the repository are dropped on reload (Claude's recommendation in Story 14.78's deferral).
- Decision: 2026-12-12 — a question of its own, before the leave sheet, with the wording of requirement 3; not one merged sheet: the leave sheet goes away by itself when the push ends (Story 14.71, criterion 5), which would drop the drafts without an answer (Ralph). This replaces "in the same confirmation" of the first scope.
- Decision: 2026-12-12 — Discard only lets the leaving go on; the drafts go with the project. So a Cancel in the leave sheet after it loses nothing, unlike Settings' question (decision of 2026-12-09 in Story 14.71) (Claude's proposal, approved by Ralph with the criteria).
- Opening a project from the Projects window during a clone asks Story 14.74's open sheet before the switch begins; there the drafts question comes after that sheet.
- What is there: the drafts are `_drafts` and `_composerDrafts` in app/lib/src/features/graph/graph_inspector.dart, summed up in `unsavedDrafts`; the project window's edited state goes through app/lib/src/features/home/project_scope.dart; `AppWindows.addCloseGuard` asks before the leave guards (app/lib/src/features/window/app_windows.dart).
- Witnesses: a typed description, then closing the project, switching and quitting each ask first; Discard and then Cancel in the leave sheet keeps the text in the form; a draft whose change is abandoned is dropped on reload and the window's edited state clears; a draft of a change the current search hides stays, against a real worker (each seen failing before the change, except where the behaviour holds today).
- Check in the running app (Marionette): type a description, close the project, see the question; Cancel, and the text is still there.
