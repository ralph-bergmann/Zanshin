---
id: 81
type: story
title: "Add directory during a clone checks the folder before the open sheet asks [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R3]
after: [74]
refined: true
hitl: false
risk: low
---

# Add directory during a clone checks the folder before the open sheet asks [fix] [UI]

## Description

*(Added 2026-12-10, Ralph — a residual risk of Story 14.74.)*

While a clone or a creation runs, Add directory asks the open sheet of Story 14.74 before it has looked at the folder.
When the folder is no jj repository, the user answers "Wait and Open" and only then learns that the folder has to be
initialised or converted first. The folder is checked first now; the open sheet asks only when something is about to
open.

## Requirements

1. **It is reproduced first** (R3; epic C1)
   **Given** a running clone
   **When** the user adds a plain folder, a Git repository, and a folder inside a repository with Add directory
   **Then** the plan records which question comes first for each

2. **A jj repository asks as today** (R3)
   **Given** a running clone or creation
   **When** the user adds a folder that is a jj repository
   **Then** the open sheet of Story 14.74 asks before the project opens

3. **An offer comes before the open sheet** (R3)
   **Given** a running clone or creation
   **When** the user adds a plain folder, a Git repository or a folder inside a repository
   **Then** the offer (create, convert, or open the repository around it) shows first, with no open sheet before it

4. **Confirming the offer asks the open sheet** (R3)
   **Given** that offer, and the clone or creation still running
   **When** the user confirms it
   **Then** the open sheet asks, as it does today when an offer is confirmed

5. **Cancelling the offer leaves the clone alone** (R3)
   **Given** that offer
   **When** the user cancels it
   **Then** no open sheet shows, nothing opens, and the clone or creation runs on

6. **A clone that ends behind the offer opens nothing** (R3)
   **Given** that offer on screen
   **When** the clone succeeds
   **Then** its project joins the list without opening, and the offer stays, as Story 14.74 decided for the open sheet

7. **A folder that cannot open asks nothing** (R3)
   **IF** the added folder does not exist or cannot be read,
   **THEN** the Projects window shows the note it shows today, with no open sheet before it

## Boundaries

- Applies to one folder, whether it comes from Add directory or is dropped from Finder: both take the same way today.
- Must not change: the open sheet's and the offers' wording; adding a folder with no clone or creation running; several
  folders at once (they are only listed).
- Non-goal: opening a project from the list.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R3, C1–C2
- related — 14.74

## Notes

- Found by the run of Story 14.74 (residual risk in its report).
- Decision: 2026-12-12 — criterion 6 follows Story 14.74's criterion 8: without it, a clone that ends would open its project and close the Projects window under the offer. Before this story an offer could not show during a clone (Claude's proposal, approved by Ralph with the criteria).
- What is there: `_addFolders` asks `askProjectsOpen` before `_addEach` opens the folder; `_confirm` asks it again for an offer (app/lib/src/features/projects/projects_window.dart); the folder is classified in `ProjectSession._detect` (project_session.dart).
- Witnesses: with a held clone, adding a plain folder shows the init offer and no open sheet; confirming it shows the open sheet; the clone succeeding behind the offer opens nothing; a missing folder shows its note and no sheet (each seen failing before the change). Criteria 2 and 5 may hold today: their tests pin them.
- Check in the running app (Marionette): start a slow clone, add a plain folder, see the init offer first.
