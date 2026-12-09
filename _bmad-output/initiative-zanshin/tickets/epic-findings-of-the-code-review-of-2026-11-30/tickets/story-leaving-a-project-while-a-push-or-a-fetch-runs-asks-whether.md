---
id: 71
type: story
title: "Leaving a project while a push or a fetch runs asks whether to wait or stop [feature] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R3]
after: [68]
refined: true
hitl: false
risk: medium
---

# Leaving a project while a push or a fetch runs asks whether to wait or stop [feature] [UI]

## Description

*(Added 2026-12-09, Ralph — from the story loop of 14.68 to 14.70.)*

Closing the project, switching to another project and quitting (⌘Q) ask in a sheet while a push or a fetch the user
started still runs, instead of stopping it without a word (Story 14.3). For a push that matters: the server may
already have taken some refs. The sheet can wait for the operation, stop it, or keep the project open, and a failure
while it waits stays in the same sheet.

## Requirements

1. **Leaving asks** (R3)
   **Given** an open project whose push (from the Push window or without it) or fetch still runs
   **When** the user closes the project, opens another project, or quits the app (⌘Q or the system's exit request)
   **Then** the project window comes to the front and shows the sheet, and nothing closes, switches or quits yet
   **And** a switch started in the Projects window also shows the sheet on the project window, not in the Projects
   window and not in the new project

2. **The sheet asks and names what runs** (R3)
   **Given** the sheet for one running push to origin
   **When** it is shown
   **Then** its title asks "Close while the push runs?" ("Switch while the push runs?", "Quit while the push runs?";
   "the fetch" for a fetch; "2 operations" when two run)
   **And** its body names what runs: "Pushing to origin. A stopped push may already have reached it." for a push,
   "Fetching from origin." for a fetch
   **And** its buttons are "Cancel" (Esc), "Stop and Close" and "Wait and Close", the default (↩); the verbs follow
   for switch and quit ("Stop and Switch", "Wait and Quit")

3. **Cancel keeps the project** (R3)
   **Given** the sheet, asking or waiting
   **When** the user picks Cancel or presses Esc
   **Then** the sheet goes, the project stays open, and the push or fetch runs on

4. **Wait and Close waits, then leaves** (R3)
   **Given** the sheet
   **When** the user picks Wait and Close
   **Then** the same sheet says "Waiting for the push to origin…" with a progress bar, and still offers Cancel and
   Stop and Close
   **And** once the operation succeeds, the project closes, switches, or the app quits

5. **An operation that ends while the sheet asks** (R3; decided 2026-12-09)
   **Given** the sheet asking, before the user has picked a button
   **When** the operation succeeds
   **Then** the sheet goes and the leaving goes on
   **And** when it fails, the sheet turns into the failure sheet of criterion 6

6. **A failure keeps the project open** (R3)
   **Given** the sheet waiting (or asking)
   **When** the operation fails
   **Then** nothing closes, switches or quits, and the same sheet asks "The push failed. Close anyway?" with git's
   reason in mono and "jj recorded nothing"
   **And** its buttons are "Keep Open" (the default, ↩ and Esc), "Retry" and "Close Anyway" ("Switch Anyway",
   "Quit Anyway")
   **And** Retry runs the same push or fetch again and the sheet goes back to waiting
   **And** the failure also stays in the project's notifications

7. **Stop and Close stops, then leaves** (R3)
   **Given** the sheet, asking or waiting
   **When** the user picks Stop and Close
   **Then** the push or fetch stops as Story 14.68 stops a push, its stop message stands in the project's
   notifications, and the project closes, switches, or the app quits

8. **Quitting asks once** (R3)
   **Given** a push and a fetch running, or one of them
   **When** the user quits
   **Then** one sheet names every running push and fetch, and its choice applies to all of them

9. **The read-only checks do not ask** (R3)
   **Given** only Reload's check of the remotes or the check in the background runs
   **When** the user closes, switches or quits
   **Then** no sheet shows, and the check stops as today

10. **Keys follow Story 14.27** (R3)
    **Given** the sheet in any state
    **When** the user presses ↩
    **Then** the default button runs: Wait and Close while asking or waiting, Keep Open after a failure

11. **The design system shows the sheet** (R3)
    **Given** `ConfirmDialog.prompt.md`
    **When** this story is done
    **Then** it describes the sheet's three states: asking, waiting, failed (`design-artifacts`, repo files only)

## Boundaries

- Must not change: Story 14.68's stop and its message; what a push or a fetch sends to jj.
- Must not change: leaving with no push or fetch running closes, switches and quits as today.
- Non-goal: a sheet for the read-only checks; waiting without a sheet; clones and creations (Story 14.26).

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R3, C1–C2
- design — _bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md
- design — _bmad-output/implementation-artifacts/design_system/components/controls/ProgressBar.prompt.md
- related — 14.3, 14.27, 14.67, 14.68, 14.26

## Notes

- Decision: 2026-12-09 — a sheet instead of the silent stop, for push and fetch, on close, switch and quit; buttons Cancel, Wait and Close (default), Stop and Close; on a failure while waiting the project stays open, because after a switch the notifications of the new project would hide the failure (Ralph).
- Decision: 2026-12-09, after a design study — the title is a question (as the DS rule and the clone sheet of decision 14.d); the buttons say what happens in which order ("Stop Push" did not say whether the project closes); a failure while waiting shows in the same sheet, not only as a toast; the failure sheet has Keep Open (the default), Retry and Close Anyway (Ralph).
- Decision: 2026-12-09 — on a switch the sheet shows on the project window where the operation runs, not in the Projects window or the new project; the switch waits for the answer (Ralph).
- Decision: 2026-12-09 — an operation that succeeds while the sheet still asks lets the leaving go on; one that fails turns the sheet into the failure sheet (Ralph).
- Decision: 2026-12-09 — a fetch's body is "Fetching from origin." with no warning: a stopped fetch leaves jj's record unchanged (Ralph).
- Decision: 2026-12-09 — the existing close guards (Settings' "Discard changes?") ask first, because their window is what the user sees on top; the network sheet comes after them. Known cost: discarding the edits and then picking Cancel in the network sheet loses the edits (Ralph).
- Only one project is open at a time, so "quitting with several projects" of the first version means the one project's push and fetch; Story 14.26 adds clones and creations to the same quit sheet.
- What is there: ⌘Q already asks every window's close guard first (`AppWindows.mayClose` through `answerExitRequest`, app/lib/src/app/app_exit_handler.dart), and a switch asks `mayLeave`, which is the same `mayClose`; the sheet can hook in there.
- Witnesses: with a push held by a slow remote (a held `FakeRemoteSync` or a real worker with a held push), closing shows the sheet; Wait and Close closes after the push, Stop and Close stops it, Cancel keeps the project open; a push that fails while waiting keeps the project open and shows the failure sheet; Retry goes back to waiting; ⌘Q with a running fetch asks once.
- Check in the running app (Marionette): push to a slow remote, close the project, see the sheet.
