---
id: 88
type: bug
title: "After a click on another window, keys still go there while a confirmation is open [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R3]
after: [86]
refined: true
hitl: false
risk: medium
---

# After a click on another window, keys still go there while a confirmation is open [fix] [UI]

## Description

*(Added 2026-12-10, Ralph — seen in his app check after Bug 14.86.)*

Since Bug 14.86, a click on another window of the app or ⌘` keeps the window order while a confirmation is open. But
the keys then go to the other window: Esc no longer closes the confirmation, and Tab moves the focus inside the
project window. A click on the confirmation does not bring the keys back; only leaving the app and coming back through
the Dock does. A Mac user expects an app-modal dialog to keep the keys as long as it is open.

**Reproduction.**
1. Open a project window and its Settings window.
2. In Settings › Remotes, remove a remote: the confirmation opens.
3. Click into the project window, or press ⌘` (⌘´ on Ralph's German keyboard).
4. Press Esc: nothing happens. Press Tab: the focus moves in the project window.
5. Click on the confirmation and press Esc again: still nothing.
6. Switch to another app and back through the Dock, press Esc: the confirmation closes.

**Observed.** After step 3 the keys reach the project window until the app is left and entered again.

**Expected.** The confirmation keeps the keys while it is open.

**Cause hypothesis (unverified).** For a moment the project window becomes key, and Flutter moves its keyboard focus
into that window's view. The runner then makes the confirmation key again, but Flutter is not told, or is told in
the wrong order, so its focus stays in the project window's view. A click on the confirmation changes nothing because
it already is the key window. Leaving the app and coming back works because the confirmation then becomes key anew.

## Requirements

1. **It is reproduced first** (R3; epic C1)
   **Given** the reproduction above
   **When** the story starts
   **Then** the plan records where an Esc typed after the click lands, and whether the cause hypothesis holds or what
   the cause is instead

2. **The keys stay with the confirmation after a click elsewhere** (R3)
   **Given** an open confirmation
   **When** the user clicks another window of the app and then presses Esc
   **Then** the confirmation closes as by its Cancel button

3. **The keys stay with the confirmation after ⌘`** (R3)
   **Given** an open confirmation
   **When** the user presses ⌘` or ⇧⌘` and then presses Esc
   **Then** the confirmation closes as by its Cancel button

4. **Tab stays in the confirmation** (R3)
   **Given** an open confirmation and a click on another window of the app before
   **When** the user presses Tab
   **Then** the focus moves among the confirmation's controls and no other window's focus changes

5. **A click on the confirmation keeps its keys** (R3)
   **Given** an open confirmation and a click on another window of the app before
   **When** the user clicks the confirmation and presses Esc
   **Then** the confirmation closes as by its Cancel button

6. **After the confirmation the keys go back** (R3)
   **Given** a confirmation that was answered or cancelled after a click on another window
   **When** the user then types
   **Then** the keys reach the window the confirmation belonged to (Settings), as when no click happened

## Boundaries

- Must not change: Bug 14.86's window order and its disabled Window menu entries; the confirmation's content, buttons
  and keys; Story 14.77's window order when Zanshin loses focus.
- Non-goal: the short flicker on a click (Ralph, 2026-12-10: it can stay); a native `runModal` run loop (Story
  14.77's non-goal stands).

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R3, C1–C2, decision of 2026-12-10 (the Mac way)
- related — 14.86, 14.77

## Notes

- Seen by Ralph 2026-12-10 after Bug 14.86: the same failure after a click and after ⌘´; the window order, the Window
  menu and switching through the Dock work; the flicker on a click is fine with him.
- Code pointer: `restack()` and `keyChanged(to:)` in app/macos/Runner/WindowFrameStore.swift make the confirmation key
  again; the keyboard focus lives in the Flutter framework (one engine, one view per window).
- Witnesses: a test that reads where a key lands, not only which window AppKit holds key (Bug 14.86's XCTests do only
  that): after another window became key and the confirmation was made key again, an Esc reaches the confirmation.
  Seen failing before the change. The level is the plan's to choose: a runner XCTest that follows the key into the
  view, a Flutter test that drives the view focus events in the order AppKit sends them, or both.
- Check on the real screen (Ralph): the reproduction above, Esc closes the confirmation after a click and after ⌘´;
  Tab stays in it. On Ralph's German keyboard ⌘` is ⌘´ (the key right of ß), backwards ⇧⌘´.
