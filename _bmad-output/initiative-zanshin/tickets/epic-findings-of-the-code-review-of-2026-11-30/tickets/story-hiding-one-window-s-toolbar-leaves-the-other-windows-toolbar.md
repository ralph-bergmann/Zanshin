---
id: 49
type: story
title: "Hiding one window's toolbar leaves the other windows' toolbars alone [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R6]
after: []
refined: true
hitl: false
risk: low
---

# Hiding one window's toolbar leaves the other windows' toolbars alone [fix] [UI]

## Description

*(Added 2026-12-06, Ralph — deferred by the closing run of Story 14.6; unverified.)*

**Motivation.** Every chrome window builds `NSToolbar(identifier: "Toolbar")`. AppKit shares the visibility of toolbars with one identifier, so hiding the toolbar of the window that enters full screen (`MainWindowChrome.swift`) may hide the toolbars of other project windows and dialogs too. Nobody has seen it in the running app; the evidence is a comment in the runner's tests.

**Scope.**
1. Reproduce first (C1): two project windows, one enters full screen; read the other's toolbar. A finding that does not reproduce gets no fix: `## Auto Run Result` names it with the reason.
2. If it reproduces: each window's toolbar gets its own identifier, and full screen hides only its own window's toolbar.

**Witnesses.**
- An XCTest in `app/macos/RunnerTests/` with two windows: the other window's toolbar stays visible while one enters full screen. Seen failing before the change.

**Related:** 14.6.


## Requirements

1. **The finding is reproduced first** (R6, C1)
   **Given** two windows with the window chrome, in an XCTest in `app/macos/RunnerTests/`
   **When** one window starts entering full screen
   **Then** the test reads the other window's toolbar visibility
   **And** if that toolbar stays visible, the story changes no code: `## Auto Run Result` names the finding as not
   reproduced, with the test's result as the reason, and the test stays as a guard

2. **Full screen hides only its own window's toolbar** (R6)
   **Given** the two windows of criterion 1, and the finding reproduced
   **When** one window enters full screen, fails to enter it, or leaves it
   **Then** the other window's toolbar stays visible throughout
   **And** the full-screen window hides and shows its own toolbar as today

3. **Every chrome window has a toolbar of its own** (R6)
   **Given** a project window and a dialog window with the window chrome
   **When** the project window enters full screen
   **Then** the dialog's toolbar stays visible

## Boundaries

- Must not change: the full-screen behaviour of one window (the existing XCTests `testFullScreenHidesTheToolbar`
  and the failed-entry test pass unchanged), the traffic-light position and the drag area.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md
- related — Story 14.6's closing run (where the finding was deferred)

## Notes

- Decided (Ralph, 2026-12-06): make a ticket; reproduce first.
- Decision: 2026-12-06 (Ralph) — the two-window test stays as a guard when the finding does not reproduce. Criteria
  1–3 approved.
