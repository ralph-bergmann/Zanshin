---
id: 99
type: story
title: "A new project that only joins the list keeps its switch question, its track offer and jj's warnings [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R3]
after: [92, 94, 97]
refined: true
hitl: false
risk: low
---

# A new project that only joins the list keeps its switch question, its track offer and jj's warnings [fix] [UI]

## Description

*(Added 2026-12-13, Ralph — deferrals of Stories 14.94 and 14.97, and one cleanup of Story 14.92, in one ticket.)*

A clone, creation or conversion that ends while something else waits only joins the list of the Projects window. Nothing
is lost, but the user misses what an opened project would have shown: the question whether to switch, the offer to track
its remote bookmarks, and jj's warnings.

## Requirements

1. **R3 — Reproduced first (epic C1):** The plan shall record for each of items A to C whether it reproduces; one that
   does not gets its reason and no fix.

**A. The switch question** (14.94)

2. **R3 — It shows:** WHEN the new project is ready while the Projects window's close sheet waits and a push or fetch of
   the open project runs, the app shall ask whether to switch.
3. **R3 — In the sheet's place:** WHEN the app asks that question, it shall take the place of the waiting close sheet.
4. **R3 — Opening another project:** WHEN the user opens a listed project while that close sheet waits and a push or fetch
   runs, requirements 2 and 3 shall hold for it.
5. **R3 — The close still holds:** WHEN the question is answered, whatever the answer, the Projects window shall close
   once its own clone, creation or conversion has ended.
6. **R3 — Cancel:** WHEN the user cancels the question, the open project shall stay open and the new project shall be in
   the list.
7. **R3 — After unsaved descriptions:** WHEN the user discards unsaved descriptions at the switch, the question about the
   running push or fetch shall follow.

**B. The track offer** (14.97)

8. **R3 — Kept for the first opening:** WHEN the user first opens a converted project that had only joined the list, the
   "Opened" toast shall offer Track or Track all, as after a conversion that opens at once.
9. **R3 — Once:** WHEN that toast has shown, later openings of the project shall not offer it again.
10. **R3 — No offer without need:** IF the bookmarks are tracked or gone by then, THEN the toast shall not offer them.

**C. jj's warnings** (14.97)

11. **R3 — Shown after the close:** IF the Projects window closes as the new project joins the list, THEN the project
    window open then shall show jj's warnings in a toast.
12. **R3 — Which project:** The toast of requirement 11 shall name the new project with the notice's title, for example
    "Cloned beta".
13. **R3 — Not twice:** WHILE the Projects window stays open, jj's warnings shall show only in its notice, as today.

**D. Cleanup** (14.92)

14. **R3 — Dead code goes:** `AppWindows.attached` and its Completer shall be gone.

## Invariants & Boundaries

- Must not change: when the questions of a clone, creation or conversion come (Story 14.94); the questions' wording; a
  quit while the close sheet waits; "Wait and Open" opens the project the user chose (Story 14.74); the wording of jj's
  warnings; the toast of a project that opens at once.
- Item D changes no behaviour.
- Non-goal: an offer that survives quitting the app.

## Verification

| Requirement | Condition | Expected | Check |
| --- | --- | --- | --- |
| 2, 3, 5, 6 | Clone and push held; "Wait and Close" in Projects; the clone ends; Cancel | The question shows; afterwards the project stays, the clone is listed, Projects is closed | Widget test, seen failing before the change |
| 4, 5 | The same; a listed project is opened while the sheet waits | The question shows; Projects closes once the clone has ended | Widget test, seen failing before the change |
| 7 | The same as the first row with an unsaved description; Discard | The question about the push follows | Widget test, seen failing before the change |
| 8, 9 | A conversion with untracked remote bookmarks only joins the list; open it twice | The first toast has Track, the second not | Widget test, seen failing before the change; Track over a real worker |
| 10 | The bookmarks are tracked elsewhere before the opening | No Track | Test over a real worker |
| 11, 12 | "Wait and Close", and "Wait and Open"; the clone ends with a warning | The open project window's toast names the clone and holds the warning | Widget test for each, seen failing before the change |
| 13 | The Projects window stays open | The notice as today, no toast | Widget test |
| 14 | — | No reader and no declaration left; the app's tests pass | Search, test run |

Verify: Start a clone and a push, close Projects with "Wait and Close": when the clone is done, the app asks whether to
switch, and Projects closes after the answer.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R3, C1–C2
- design — _bmad-output/implementation-artifacts/design_system/components/overlays/Toast.prompt.md, "After a conversion"
- related — 14.94, 14.97, 14.92, 14.81, 14.74, 14.71

## Notes

- Decision: 2026-12-13 — the switch question takes the waiting close sheet's place, and the Projects window still closes
  after its answer once its own work has ended; the same for opening a listed project while the sheet waits (Ralph).
- Decision: 2026-12-13 — the track offer comes with the "Opened" toast at the first opening in this run of the app, not
  in the Projects window's note (Ralph).
- Decision: 2026-12-13 — jj's warnings show as a toast in the project window that is open once Projects has closed
  (Claude's proposal, approved with these criteria).
- Evidence for A: Story 14.94's plan, deferred; `LeaveSheetModel._ask` in app/lib/src/features/sync/leave_sheet_model.dart
  finds the close sheet, raises it and answers false, and `ProjectSession._finish` takes that as the user's refusal. Read
  in the code, not reproduced.
- Evidence for B and C: Story 14.97's plan, deferred; `ProjectSession._finish` returns `ProjectAdded` without
  `trackableRemoteBookmarks`, and the notice is state of the Projects window, which `_opened` in projects_window.dart
  clears. Read in the code, not reproduced.
- Evidence for D: Story 14.92's plan, deferred; app/lib/src/features/window/app_windows.dart, only reader
  app/test/features/window/app_windows_test.dart (checked 2026-12-13).
