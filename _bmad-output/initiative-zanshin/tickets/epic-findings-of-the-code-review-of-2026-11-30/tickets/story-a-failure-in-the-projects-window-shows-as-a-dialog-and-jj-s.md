---
id: 106
type: story
title: "A failure in the Projects window shows as a dialog, and jj's warnings about a new project as a toast in the project window [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R3]
after: [99, 102]
refined: true
hitl: false
risk: medium
---

# A failure in the Projects window shows as a dialog, and jj's warnings about a new project as a toast in the project window [fix] [UI]

## Description

*(Added 2026-12-14, Ralph — from the app check of Story 14.102.)*

The Projects window shows its messages above the list. In the app check, one failure and jj's warnings about a clone took
almost half of the window. From now on a failure shows as a dialog, as in other Mac apps, and jj's warnings show as a
toast in the project window, which already does that in some cases. The Projects window shows only its list.

Two terms:

- A **failure** is a project that does not open, a folder that does not exist, or a failed clone, new repository or
  conversion. It does not matter whether it starts in the Projects window, at the start of the app, in the Recent menu or
  with a save in Settings.
- A **listed project** is one that was cloned, created or converted and only joined the list.

## Requirements

1. **R3 — Dialog:** WHEN a failure occurs, the Projects window shall show it as a dialog with today's title and one
   button, "OK".
2. **R3 — Content:** The dialog shall show jj's error, its hints and its warnings, in this order, word for word.
3. **R3 — Broken config file:** IF a config file that Settings can edit causes the failure, THEN the dialog shall name
   the file and show "Cancel" and "Open config file".
4. **R3 — Default button:** WHILE the dialog shows "Open config file", that button shall be the default.
5. **R3 — Repair:** WHEN the user clicks "Open config file", the dialog shall close before Settings shows the file.
6. **R3 — Save:** WHEN the user then saves the file, the app shall do what it does today: open the project when none is
   open.
7. **R3 — Still broken:** IF the project still does not open after the save, THEN the Projects window shall show the new
   failure as a dialog.
8. **R3 — Cancel:** WHEN the user clicks "Cancel", a later save of the file shall not open the project.
9. **R3 — One after another:** WHILE a dialog is open on the Projects window, a new failure shall wait until that dialog
   is closed.
10. **R3 — Several folders:** WHEN several dropped folders fail, the window shall show one dialog for each, in the order
    of the failures.
11. **R3 — No second dialog:** IF the "Close while …", "Open while …" or quit dialog already showed a failure, THEN the
    window shall not show it again.
12. **R3 — Exception:** IF that failure comes from a config file that Settings can edit, THEN its dialog shall follow
    when the user keeps the window open.
13. **R3 — Clone form:** WHEN a clone fails, the clone form shall stay open with the typed text, as today.
14. **R3 — Clone ends meanwhile:** WHILE a failure's dialog is open or waits, a clone, new repository or conversion that
    succeeds shall only join the list.
15. **R3 — Toast:** WHEN a listed project has warnings of jj's, the project window shall show the toast of Story 14.99,
    also while the Projects window stays open.
16. **R3 — Toast waits:** WHILE the project window is not active, that toast and its row behind the bell shall wait until
    it is.
17. **R3 — No project open:** WHILE no project is open, the toast shall wait for the next one, as today.
18. **R3 — Only the list:** The Projects window shall show no messages above its list.
19. **R3 — Design system:** `Window.prompt.md`, `Toast.prompt.md`, `ConfirmDialog.prompt.md`, `ConfigFilePage.prompt.md`
    and "Failures" in `readme.md` shall describe 1–18.

## Invariants & Boundaries

- Must not change: the wording of jj's texts and of the titles; the look and the timing of toasts; the toast about an
  opened project; the offers (convert, create, the repository around a folder); what the leave sheet asks.
- Removing the project from the list, or a failure of another project, still ends a pending repair.
- The code and the strings of the messages above the list go, with their tests.
- Non-goal: failures in the other windows (the graph's error card, the Push window, Settings).

## Verification

A witness is a test seen failing before the change, except where the table says "as today".

| Requirement | Condition | Expected | Check |
| --- | --- | --- | --- |
| 1, 2 | Each kind of failure; one of them with a hint and a warning | The dialog has the title, the texts in order and "OK", which closes it | Widget test per kind |
| 1 | The open at the start of the app fails | The dialog shows over the Projects window | Widget test |
| 3–6 | A project's config file is broken | ↩ closes the dialog and opens the file in Settings; the save opens the project | Widget test |
| 7 | The saved file is still broken | A dialog shows the new reason | Widget test |
| 8 | Cancel, then a save of the file | No project opens | Widget test |
| 9 | The chosen project fails while a clone's sheet is open | The dialog shows once the sheet is gone | Widget test |
| 10 | Three dropped folders, two of them fail | Two dialogs, one after the other | Widget test |
| 11, 12 | A clone fails under "Close while …"; a creation fails there on a broken config file | No second dialog; the dialog with "Open config file" after "Keep Open" | Widget tests |
| 13 | A clone fails | The form still has the URL and the folder | Widget test, as today |
| 14 | A clone ends while a failure's dialog is open | The project is listed, the dialog stays, no switch | Widget test |
| 15, 16 | A clone with a warning is only listed while the project window is inactive | No toast; it shows once the project window is active, and the bell's list has it | Widget test |
| 17 | No project is open | The toast shows in the next project | Widget test, as today |
| 18 | A failure and a listed project with warnings | Nothing shows between the header and the list | Widget test |

Verify: Open a project that does not open while a clone with warnings of jj's runs. A dialog shows the failure, and the
Projects window shows only its list. Back in the project window, the warnings show as a toast and in the bell's list.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R3, C2, decision of 2026-12-10 (the Mac way)
- design — _bmad-output/implementation-artifacts/design_system/components/window/Window.prompt.md, "The message in the Projects window"
- design — _bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md
- design — _bmad-output/implementation-artifacts/design_system/components/overlays/Toast.prompt.md, "A new project that was only listed"
- design — _bmad-output/implementation-artifacts/design_system/readme.md, "Failures"
- related — 14.102, 14.99, 14.82, 14.77, 14.71

## Notes

- Decision: 2026-12-14 — failures as a dialog, warnings as a toast in the project window, no messages above the list any
  more (Ralph). This replaces the decision of 2026-12-13 in Story 14.102. Not taken: warnings as one line with "Show
  more" in the window.
- Decision: 2026-12-14 — the toast waits until the project window is active (Ralph).
- Decision: 2026-12-14 — warnings that come with a failure stay in its dialog, below jj's error and hints (Ralph).
- Decision: 2026-12-14 — a clone that ends while a failure's dialog is open only joins the list, as behind another
  folder's offer (Ralph).
- Decision: 2026-12-14 — a failure waits while another dialog is open (Ralph).
- Decision: 2026-12-14 — requirement 12 (Claude's proposal, approved by Ralph). The leave sheet has no "Open config
  file", so without the exception the way to the file would be gone.
- The design system says a confirmation's button is never "OK". That holds for questions; a failure asks nothing.
- Risk medium: the change touches every way a project opens, and a lost failure would go unnoticed.
- What is there: `ZsConfirmDialog` works with one button already (no `confirmLabel`, an own `cancelLabel`), and
  `_Failures` in app/lib/src/features/sync/leave_sheet.dart shows jj's reason in a dialog. `ProjectSession.reportListed`
  hands warnings to the project window; `HomePageViewModel` in app/lib/src/features/home/home_page_view_model.dart shows
  them and knows when the window turns active. `_note`, `_showNotice`, `_noteFailed`, `_madeNotice` and `_Notices` in
  app/lib/src/features/projects/projects_window.dart make today's messages; `_mayOpenMade` decides whether a new project
  opens or only joins the list.
- A dismissed failure ends the pending repair of its config file today (`_dropFailure`). With a dialog that closes on
  "Open config file", the repair must stay pending until the save.
- Best before 14.13, which splits the app's largest files.
- Evidence: seen in the running app on 2026-12-14; read in the code, nothing built.
