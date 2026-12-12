---
id: 79
type: story
title: "A stale check no longer leaves the Push window's Push disabled [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R3]
after: []
refined: true
hitl: false
risk: medium
---

# A stale check no longer leaves the Push window's Push disabled [fix] [UI]

## Description

*(Added 2026-12-10, Ralph — deferred by the closing run of Story 14.73.)*

The Push window checks the command it would run with a dry run. When the user changes the command and then changes it
back to the one already checked, the check of the other command still answers later and is taken as the current one.
Push then stays disabled with no check running, until the next edit.

## Requirements

1. **It is reproduced first** (R3; epic C1)
   **Given** command A checked, then a change to command B whose check is held, then a change back to A
   **When** B's check answers
   **Then** the plan records what Push and its "checking" state show

2. **A stale check leaves Push enabled** (R3)
   **Given** command A, checked without an error, and B's check still running
   **When** the user changes the command back to A
   **Then** Push is enabled at once
   **And** it stays enabled when B's check answers, whatever B's check says

3. **A stale check does not hide an error** (R3)
   **Given** command A, whose check found an error, and B's check still running
   **When** the user changes the command back to A and B's check answers without an error
   **Then** the window shows A's error and Push stays disabled

4. **The current command's check still counts** (R3; must stay as today)
   **Given** command A checked and a change to B
   **When** B's check answers while B is the current command
   **Then** Push follows B's check

## Boundaries

- Must not change: what a check or a push sends to jj; the check's wording.
- Non-goal: stopping a dry run that is no longer needed.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R3, C1–C2
- related — 14.73

## Notes

- Found by the review of the closing run of Story 14.73 (medium, pre-existing): `_recheck` returns early when the command equals the checked one, without bumping `_checkSerial` (app/lib/src/features/sync/push_sheet_model.dart); plan-14-73-closing-run.md, deferred.
- Witnesses: a test that changes the command to B and back to A in the Push window while B's check is held, lets it answer, and sees the Push button enabled; the same with an error in A's check, which stays shown (each seen failing before the change). Criterion 4 holds today: its test pins it and needs no failure.
