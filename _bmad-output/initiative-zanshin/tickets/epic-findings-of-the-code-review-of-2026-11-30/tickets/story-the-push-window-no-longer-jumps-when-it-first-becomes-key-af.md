---
id: 83
type: story
title: "The Push window no longer jumps when it first becomes key after a confirmation [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R3]
after: [77]
refined: true
hitl: false
risk: low
---

# The Push window no longer jumps when it first becomes key after a confirmation [fix] [UI]

## Description

*(Added 2026-12-10, Ralph — deferred by Story 14.77.)*

The runner centres a dialog window when it first becomes key. A Push window that was opened while Zanshin was not
active, and then had to wait for a confirmation, is on screen long before that moment: it has grown to its content, and
becoming key moves it. A window the user already sees now stays where it is.

## Requirements

1. **It is reproduced first** (R3; epic C1)
   **Given** a dialog window that is on screen, has grown since, and has never been key
   **When** it becomes key
   **Then** the plan records its position before and after

2. **A window on screen does not move** (R3)
   **Given** a dialog window that is on screen and has grown since its first frame, and has never been key
   **When** it becomes key for the first time
   **Then** its position and size stay as they were

3. **A window that opens is centred as today** (R3; must stay as today)
   **Given** a dialog window that becomes key as it comes on screen
   **When** it opens
   **Then** it is centred over the window it belongs to, or over the project window, as today

4. **The rule holds for every dialog window** (R3)
   **Given** the Push, Settings, Projects and Configurations windows and the confirmations
   **When** one of them becomes key for the first time
   **Then** requirements 2 and 3 apply to it

## Boundaries

- Must not change: the project window's remembered frame; the sizes the other windows remember; a window keeps its top
  edge while it grows.
- Non-goal: where a window opens the first time.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R3, C1–C2, decision of 2026-12-10 (the Mac way)
- related — 14.77, 11.12

## Notes

- Decided (Ralph, 2026-12-10): stop the first-key centring for a window that is already shown and laid out (Claude's recommendation in Story 14.77's deferral).
- Seen in the app check of Story 14.77: after Cancel on the leave sheet, the Push window moved from y 865 to y 723 with its height unchanged (centred at its first-frame height 279, centred again at 563).
- What is there: `centring` and the `didBecomeKeyNotification` observer in app/macos/Runner/WindowFrameStore.swift; Story 14.77's plan, deferred, has the evidence.
- Witnesses: a runner XCTest that shows a window at one height, grows it, makes it key for the first time and finds its position unchanged (seen failing before the change). Criterion 3 holds today: a test pins it.
- Check on the real screen: click Push, switch to another app before the Push window shows, switch back, answer a confirmation; the Push window does not move.
