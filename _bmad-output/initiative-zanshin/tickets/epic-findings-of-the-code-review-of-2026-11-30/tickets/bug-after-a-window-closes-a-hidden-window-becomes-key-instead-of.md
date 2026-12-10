---
id: 90
type: bug
title: "After a window closes, a hidden window becomes key instead of the frontmost one [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R3]
after: []
refined: true
hitl: false
risk: medium
---

# After a window closes, a hidden window becomes key instead of the frontmost one [fix] [UI]

## Description

*(Added 2026-12-10, Ralph — seen in his app check after Bug 14.88.)*

After ⌘` cycling, closing the front window makes a window key that lies hidden behind another one. Keys then go to a
window the user cannot see: ⌘W closes it. TextEdit, with three documents in the same order, makes the frontmost
remaining window key, as a Mac user expects.

**Reproduction.**
1. Open the project window of `alpha`.
2. Open Settings, then All Projects: three windows are open.
3. Press ⌘` (⌘´ on Ralph's German keyboard) until Settings lies over the project window and Projects is hidden
   behind them.
4. Close Settings with its red close button.
5. Look at the Window menu, then press ⌘W.

**Observed.** Only the project window is visible. The Window menu checks Projects, not `alpha`. ⌘W closes the hidden
Projects window. With ⇧⌘` instead of ⌘` Ralph could not reproduce it.

**Expected.** The frontmost remaining window, `alpha`, becomes key and main: the Window menu checks it and ⌘W closes
it.

**Cause hypothesis (unverified).** Nothing in the runner picks the next key window on close: the frame store only
forgets the closed window, and the windowing bootstrap detaches the closing Flutter window's delegate. Candidates:
AppKit's choice of the next key window once that delegate is gone, the Flutter engine's window handling, or the window
order the levels and the activation handling leave after ⌘` cycling.

## Requirements

1. **It is reproduced first** (R3; epic C1)
   **Given** the reproduction above
   **When** the story starts
   **Then** the plan records which window becomes key after the close, and what makes it key

2. **The frontmost window becomes key after a close** (R3)
   **Given** several of Zanshin's windows, reordered by ⌘` or ⇧⌘`
   **When** the user closes the front window with its close button or ⌘W
   **Then** the frontmost remaining visible window becomes the key window

3. **It also becomes main** (R3)
   **Given** the close in requirement 2
   **When** the user opens the Window menu
   **Then** the menu checks the frontmost remaining visible window

4. **⌘W follows it** (R3)
   **Given** the close in requirement 2
   **When** the user presses ⌘W
   **Then** the frontmost remaining visible window closes

5. **No hidden window takes the keys** (R3)
   **Given** the close in requirement 2
   **When** the user types
   **Then** no window that lies hidden behind another receives the keys

6. **Proof instead of a fix** (R3)
   **IF** the frontmost window already becomes key in a build without the cause found in requirement 1,
   **THEN** the plan shall record that evidence and change no code

## Boundaries

- Must not change: what ⌘` and ⇧⌘` cycle through; Bugs 14.86 and 14.88 (confirmations keep the window order and the
  keys); Story 14.77's window order when Zanshin loses focus.
- Non-goal: a window the user minimised; it stays in the Dock.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R3, C1–C2, decision of 2026-12-10 (the Mac way)
- related — 14.86, 14.88, 14.77

## Notes

- Seen by Ralph 2026-12-10: ⌘W closed the hidden Projects window; TextEdit, with three documents in the same order,
  makes the frontmost remaining window key.
- Decided (Ralph, 2026-12-10): windows behave as a Mac user expects them to (the epic's decision of that date).
- Code pointers: `WindowFrameStore` (`forget` on `willCloseNotification`, `activationChanged`) in
  app/macos/Runner/WindowFrameStore.swift; the `willCloseNotification` observer that detaches a Flutter window's
  delegate in app/macos/Runner/WindowingBootstrap.swift.
- Witnesses: a runner XCTest (or a test at the level the cause sits at): after ⌘`-style reordering and closing the
  front window, the key and main window is the frontmost visible one. Seen failing before the change.
- Check on the real screen (Ralph): the reproduction above; the Window menu checks `alpha`, ⌘W closes `alpha`. On
  Ralph's German keyboard ⌘` is ⌘´ (the key right of ß), backwards ⇧⌘´.
