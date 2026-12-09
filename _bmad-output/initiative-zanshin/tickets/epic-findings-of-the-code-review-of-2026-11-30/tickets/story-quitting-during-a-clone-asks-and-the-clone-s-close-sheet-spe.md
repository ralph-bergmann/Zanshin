---
id: 26
type: story
title: "Quitting during a clone asks, and the clone's close sheet speaks as Story 14.71's sheet [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R3]
after: [71]
refined: true
hitl: false
risk: medium
---

# Quitting during a clone asks, and the clone's close sheet speaks as Story 14.71's sheet [fix] [UI]

## Description

*(Added 2026-12-02, Ralph — deferred by Story 14.3. Changed 2026-12-09, Ralph: it builds on Story 14.71's sheet.)*

Quitting the app (⌘Q, or the system's exit request) while a clone or a creation runs, or while Close When Done waits
for one, cuts it off without asking; only the Projects window's close button and ⌘W ask (decision 14.d). This story
puts clones and creations into Story 14.71's quit sheet, and gives the Projects window's close sheet the same
buttons, which say whether the window closes.

## Requirements

1. **Quitting during a clone asks** (R3)
   **Given** a clone that runs, or that Close When Done waits for
   **When** the user quits
   **Then** Story 14.71's sheet asks "Quit while the clone runs?" with the text "‹url› into ‹folder›", and the app
   does not quit yet
   **And** its buttons are "Cancel" (Esc), "Stop and Quit" and "Wait and Quit", the default (↩)
   **And** Cancel keeps the app running and the clone runs on

2. **Stop and Quit stops the clone** (R3)
   **Given** the quit sheet during a clone
   **When** the user picks Stop and Quit
   **Then** the clone stops as the clone form's Cancel stops it, then the app quits

3. **Wait and Quit waits** (R3)
   **Given** the quit sheet during a clone
   **When** the user picks Wait and Quit
   **Then** the sheet shows that it waits, as in Story 14.71, and the app quits once the clone succeeds

4. **During a creation the sheet cannot stop** (R3)
   **Given** an init or a convert that runs
   **When** the user quits
   **Then** the sheet offers only "Cancel" and "Wait and Quit"
   **And** a creation together with a clone, push or fetch also leaves out Stop and Quit (decided 2026-12-09)

5. **⌘Q asks once** (R3)
   **Given** a clone or creation and a push or fetch of the open project, running together
   **When** the user quits
   **Then** one sheet names all of them, and its choice applies to all of them
   **And** it shows on the front window of the two (decided 2026-12-09); with only a clone or creation, on the
   Projects window

6. **A failure while waiting keeps the app running** (R3)
   **Given** the quit sheet waiting for a clone or a creation
   **When** it fails
   **Then** the app keeps running, and the same sheet shows the error, as Story 14.71 does for a push
   **And** its buttons are "Keep Open" (the default, ↩ and Esc), "Retry" and "Quit Anyway"
   **And** Retry clones (or creates) again with the same input and the sheet goes back to waiting

7. **The Projects window's close sheet speaks the same way** (R3; decision 14.d changed 2026-12-09)
   **Given** a clone that runs in the Projects window
   **When** the user closes the window (close button or ⌘W)
   **Then** the sheet asks "Close while the clone runs?" with "Cancel", "Stop and Close" and "Wait and Close", the
   default (↩)
   **And** during a creation it offers only "Cancel" and "Wait and Close"
   **And** a failure while it waits shows in the same sheet with Keep Open, Retry and Close Anyway
   **And** these replace "Stop Clone", "Close When Done" and "Keep Open"

8. **The design system shows both sheets** (R3)
   **Given** `ConfirmDialog.prompt.md` (its clone example) and the DS card of the Projects window
   **When** this story is done
   **Then** they show the quit sheet and the close sheet during a clone (`design-artifacts`, repo files only)

## Boundaries

- Must not change: what quitting does when no clone, creation, push or fetch runs; what a clone or creation sends to
  jj; Story 14.71's sheet for a push or fetch alone.
- Non-goal: stopping a creation.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R3, C1–C2, decision 14.d (changed 2026-12-09)
- design — _bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md
- design — _bmad-output/implementation-artifacts/design_system/components/window/window.card.html
- related — 14.3 (items 3, 3a), 14.27, 14.71

## Notes

- Decision: 2026-12-09 — 14.26 comes after 14.71 and uses its sheet; ⌘Q asks once for clones, creations, pushes and fetches; the Projects window's close sheet during a clone takes the same buttons (decision 14.d changed) (Ralph).
- Decision: 2026-12-09 — the failure sheet of a clone offers Retry too, as Story 14.71's does for a push, so the sheets behave the same (Ralph).
- Decision: 2026-12-09 — a creation's failure sheet offers Keep Open, Retry and Quit Anyway, the same as a clone's (Ralph).
- Decision: 2026-12-09 — Stop and Quit shows only when every running operation can stop; with a creation in the mix the sheet offers Cancel and Wait and Quit (Ralph).
- Decision: 2026-12-09 — when a clone or creation and a push or fetch run, the one quit sheet shows on the front window of the two (Ralph).
- Return and Space follow Story 14.27's rule, as in Story 14.71's sheet.
- Witnesses: a test that asks the exit handler to quit while a held clone runs: the sheet shows, Cancel keeps the app, Wait and Quit quits once the clone ends (seen failing before the change); a clone and a push run, and ⌘Q asks once, naming both; a widget test: the Projects window's close sheet during a clone shows Cancel, Stop and Close, Wait and Close, and ↩ chooses Wait and Close (seen failing before the change); a clone that fails while the sheet waits keeps the app running and shows the error in the sheet.
- Check in the running app (Marionette): ⌘Q during a clone shows the sheet.
