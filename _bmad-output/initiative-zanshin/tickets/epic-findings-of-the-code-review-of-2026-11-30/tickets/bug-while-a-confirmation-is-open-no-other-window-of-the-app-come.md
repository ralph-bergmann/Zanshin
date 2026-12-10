---
id: 86
type: bug
title: "While a confirmation is open, no other window of the app comes to the front [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R3]
after: [77]
refined: true
hitl: false
risk: medium
---

# While a confirmation is open, no other window of the app comes to the front [fix] [UI]

## Description

*(Added 2026-12-10, Ralph — seen in his app check after Story 14.77.)*

Since Story 14.77 every confirmation shows in a dialog window of its own that stays on top. With the project window,
the Settings window and a confirmation open in Settings (Remove remote), ⌘`, a click into the project window, or
picking the project window in the Window menu still brings the project window in front of the Settings window. The
confirmation then hangs over a window it does not belong to, and the Settings window it belongs to lies behind. A Mac
user knows an app-modal dialog differently: while it is open, the app's other windows stay where they are.

**Reproduction.**
1. Open a project window and the Settings window.
2. In Settings › Remotes, remove a remote: the confirmation opens in its own window over Settings.
3. Press ⌘`, or click into the project window, or pick the project window in the Window menu.

**Observed.** The project window comes in front of the Settings window; the confirmation window stays on top.

**Expected.** The Settings window stays in front of the project window, and the project window takes no keys.

**Cause hypothesis (unverified).** Story 14.77's event filter drops only mouse and scroll events on the other windows;
window cycling (⌘`), the Window menu and the window server's ordering on a click still make another window key and
order it front.

## Requirements

1. **It is reproduced first** (R3; epic C1)
   **Given** the reproduction above
   **When** the story starts
   **Then** the plan records which of the click, ⌘`, the Window menu and Mission Control bring the project window
   forward, and whether keys typed afterwards reach it

2. **A click keeps the order** (R3)
   **Given** an open confirmation
   **When** the user clicks another window of the app
   **Then** that window does not come to the front and does not become key

3. **⌘` keeps the order** (R3)
   **Given** an open confirmation
   **When** the user presses ⌘` or ⇧⌘`
   **Then** no other window of the app comes to the front or becomes key

4. **The Window menu keeps the order** (R3)
   **Given** an open confirmation
   **When** the user opens the Window menu
   **Then** the entries of the app's other windows are disabled

5. **Mission Control keeps the order** (R3)
   **Given** an open confirmation
   **When** the user picks another window of the app in Mission Control
   **Then** the confirmation and the window it belongs to come back to the front

6. **Everything works again after the confirmation** (R3)
   **Given** a confirmation that closes, by any of its buttons or Esc
   **When** the user then clicks another window, presses ⌘` or uses the Window menu
   **Then** that works as it does without a confirmation

## Boundaries

- Must not change: the confirmation's content, buttons and keys; Story 14.77's window order when Zanshin loses focus;
  other apps' windows, which come to the front as always.
- Non-goal: a native `runModal` run loop (Story 14.77's non-goal stands).

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R3, C1–C2, decision of 2026-12-10 (the Mac way)
- related — 14.77

## Notes

- Decided (Ralph, 2026-12-10): windows and dialogs behave as a Mac user expects; an app-modal confirmation keeps the app's other windows where they are (Claude's proposal).
- Confirms a deferral of Story 14.77 (medium, unverified): another window can become key through ⌘`, the Window menu or Mission Control; the modal monitor drops only mouse and scroll events (app/macos/Runner/WindowFrameStore.swift `admit`). Seen by Ralph: a mouse click also brought the project window in front of Settings.
- Witnesses: runner XCTests that, with a confirmation open, a click on another window, ⌘` and the Window menu's entry leave the confirmation's owner in front and the other window not key, and that the Window menu's other entries are disabled; one that all of it works again once the confirmation closes (each seen failing before the change where it changes behaviour).
- Check on the real screen (computer use, or Ralph): the reproduction above; the Settings window stays in front of the project window. A slow push for other confirmations: `scripts/test-repos/slow-push.sh` (README, "How do I try a slow push by hand?").
