---
id: 75
type: story
title: "A fetch from the Push window does not replace the push's failure in the leave sheet [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R3]
after: [71]
refined: true
hitl: false
risk: medium
---

# A fetch from the Push window does not replace the push's failure in the leave sheet [fix] [UI]

## Description

*(Added 2026-12-09, Ralph — from the story loop of 14.27, 14.71 and 14.26.)*

While Story 14.71's sheet shows a push failure ("The push failed. Close anyway?"), the Push window's stop note can
start a fetch. Today the fetch replaces the failure in the sheet, which goes back to asking; Wait and Close then
closes the project once the fetch ends, and the user never chose Close Anyway for the failed push. The failure now
stays until the user chooses, and the fetch is still asked about before a leave cuts it off.

## Requirements

1. **The failure stays** (R3)
   **Given** the sheet showing a push's failure
   **When** a fetch starts meanwhile (from the Push window's stop note, or any other way the sheet's ask covers)
   **Then** the sheet still shows the push's failure with "Keep Open", "Retry" and "Close Anyway"
   **And** nothing closes, switches or quits when the fetch ends

2. **Keep Open keeps the fetch** (R3)
   **Given** the failure sheet and the fetch running
   **When** the user picks Keep Open or presses Esc or ↩
   **Then** the sheet goes, the project stays open, and the fetch runs on

3. **Close Anyway asks about a fetch that still runs** (R3)
   **Given** the failure sheet and the fetch running
   **When** the user picks Close Anyway ("Switch Anyway", "Quit Anyway")
   **Then** the sheet turns into Story 14.71's sheet asking about the fetch ("Close while the fetch runs?")
   **And** nothing closes, switches or quits until the user answers that sheet

4. **Close Anyway leaves once the fetch has ended** (R3)
   **Given** the failure sheet, and the fetch that started meanwhile has ended
   **When** the user picks Close Anyway
   **Then** the project closes, switches, or the app quits, as today

5. **A fetch that fails meanwhile does not join the failure** (R3)
   **Given** the failure sheet
   **When** the fetch that started meanwhile fails
   **Then** its failure shows in the project's notifications, as without the sheet
   **And** the sheet still shows only the push's failure

## Boundaries

- Must not change: Retry (it runs the failed push again and waits, also for an operation that started meanwhile); the
  sheet's wording; a sheet that asks or waits, which still takes in an operation that starts meanwhile (Story 14.71).
- The same holds for any failure the sheet shows (a fetch's, a clone's) when another operation starts; the push is
  the case seen.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R3, C1–C2
- related — 14.71, 14.26

## Notes

- Decided (Ralph, 2026-12-09): the failure stays until the user chooses.
- Decision: 2026-12-10 — Close Anyway with a fetch still running asks about the fetch; a fetch that fails meanwhile shows its failure in the notifications only (Ralph).
- Found by the follow-up review of Story 14.71 (rejected there as low).
- What is there: the leave sheet takes an operation that starts while it shows a failure back to asking (`_takeInStarted` in app/lib/src/features/sync/leave_sheet_model.dart); the test "an operation that starts while the sheet shows is watched too: the sheet asks about it again" pins today's behaviour and changes with this story.
- Witnesses: a push fails while the sheet waits, then a fetch starts; the sheet still shows the failure with its three buttons, and nothing closes when the fetch ends; Close Anyway while the fetch runs asks about it; Keep Open lets it run on (each seen failing before the change).
