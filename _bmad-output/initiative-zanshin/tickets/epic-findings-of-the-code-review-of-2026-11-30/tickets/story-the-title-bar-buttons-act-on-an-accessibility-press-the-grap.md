---
id: 57
type: story
title: "The title-bar buttons act on an accessibility press; the graph's error card, the notifications list and a leaving toast read well [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R6]
after: []
refined: true
hitl: false
risk: medium
---

# The title-bar buttons act on an accessibility press; the graph's error card, the notifications list and a leaving toast read well [fix] [UI]

## Description


*(Added 2026-12-07, Ralph — found while looking at Stories 14.51–14.54 in the running app.)*

**Motivation.** Five flaws seen in the debug app:
- Close and zoom ignore an accessibility press (AXPress). Close was tried on the project window and on Settings, zoom on Settings; a breakpoint in `AppWindows._closeRequested` was not reached by close, but was by File › Close Window. At rest, `TrafficLightOverlayView.applyState` (`app/macos/Runner/MainWindowChrome.swift`) sets the three native buttons to `alphaValue` 0. A small AppKit window, without focus, shows the same: at 0 the close button ignores `accessibilityPerformPress()` and `performClick(_:)`; at 0.01 and at 1 it asks to close. The overlay's doc comment says a fully transparent button stays clickable. This is not the fault `727bd881` fixed: there the request reached Dart and stalled without focus. A mouse click was not tried; hovering makes the buttons opaque, so it should work. VoiceOver itself was not run.
- The graph's error card gives VoiceOver jj's whole diagram, with its `|`, `-->` and `^---`, twice: in the live region's label (`'$title. $reason'`) and in the text of the message box (`app/lib/src/features/graph/graph_error_card.dart`).
- When the faulty line in that diagram is wider than the card, it wraps, and jj's marker `^---^` below it stands at the left edge and points at nothing.
- In the notifications list, "4m ago · Happened 3 times" wraps into two lines beside "Show more" and "Retry" (`_RowFooter`, `app/lib/src/features/notifications/notifications_rail_item.dart`). Seen in a project window of 915 × 579.
- "Retry" in the fetch error toast disappears at once on a click, and the toast gets narrower while it still fades out (180 ms). The click runs `dismiss()` and then `fetch()`, which makes `canFetch` false; the button stands behind `if (canFetch)` (`_fetchFailedEntry`, `app/lib/src/features/sync/sync_model.dart`), and a leaving toast still rebuilds when its model notifies (`_Toast`, `app/lib/src/features/shell/shell_toasts.dart`). "Undo" and "Redo" in a graph toast follow their model the same way; read in the code, not seen.

**Scope.**
1. Close, minimise and zoom act on an accessibility press at rest, in the project window and in the dialog windows, as far as the window has the button. The resting look stays: rings only, no colour of the native buttons visible. The overlay's doc comment says what is true.
2. VoiceOver gets the error card's reason in words, without the diagram's drawing characters, and once. The setting, the file and what jj expected stay in it.
3. In the error card, jj's marker stands under the part it marks, however long the line is: the lines of a diagram do not wrap, and the diagram scrolls sideways. When the marker lies outside the visible part, the card opens scrolled to it. A message of one line, the hints and the file's path still wrap. A template keeps its red underline. The notifications list can show such a diagram too: check it there first; if the marker slips there as well, the same rule applies.
4. In the notifications list, the time and the count stay on one line beside "Show more" and the action, at the panel's narrowest width too.
5. A toast that leaves, or fades under the one that replaces it, keeps the look it had last until it is gone: it shows the toast built last and does not build a new one. Not listening any more is not enough, because `dismiss()` and `fetch()` both run before the next frame. A toast that stands, and the row in the notifications list, still follow their model. A toast shown again during its exit follows its model again.

**For the refine.** Item 2: what VoiceOver says for a diagram, and whether the box keeps a text of its own. Item 4: a shorter count, or the buttons on a line of their own.

**Witnesses.**
- A runner test (XCTest): at rest, an accessibility press on the close button reaches the window's delegate. Seen failing before the change.
- Widget tests: the card's semantics hold the reason once and without the diagram; the marker stands under its part and is visible when the card opens, with a line wider than the card; the footer's height with a count, "Show more" and an action at the narrowest panel width; after a tap on "Retry", the leaving toast keeps the button and its width until it is gone, while a standing toast loses the button when a fetch starts elsewhere. Each change of behaviour seen failing before the change.
- In the running app: the resting buttons in Night and Paper show no colour.

**Non-goals.** When "Retry", "Undo" and "Redo" show in a standing toast or in the list. The words of jj's errors. Which faults the card names (Story 14.55).

**Related:** 14.52, 14.54, 14.55.


## Requirements

1. **The title-bar buttons act on an accessibility press** (R6)
   **Given** a project window or a dialog window whose title-bar buttons rest, with or without focus
   **When** an accessibility press reaches close, minimise or zoom, as far as the window has the button
   **Then** the button does what a click does
   **And** at rest only the rings show, in Night and in Paper: no colour of the native buttons
   **And** the overlay's doc comment says what is true

2. **VoiceOver hears the reason once, in words** (R6)
   **Given** the graph's error card with a jj message that holds a diagram
   **When** the card appears
   **Then** VoiceOver announces the title and the reason in words, what jj expected included, such as "The graph could
   not be loaded. Failed to parse revset: Syntax error. Expected <expression>."
   **And** the announcement has none of the diagram's drawing characters (`-->`, `|`, `^---`, `=`)
   **And** the message box has no text of its own for VoiceOver, so the reason is there once
   **And** the sentence with the setting, the hints and the file's path stay readable as their own texts

3. **The marker stands under the part it marks** (R6)
   **Given** a diagram with a line wider than the card
   **When** the card shows
   **Then** the diagram's lines do not wrap, and the diagram scrolls sideways
   **And** the card opens with the marker in the visible part
   **And** a message of one line, the hints and the path still wrap, and a template keeps its red underline

4. **The same in the notifications list, if it slips there too** (R6)
   **Given** a message with such a diagram in the notifications list
   **When** the story checks whether the marker slips there
   **Then** criterion 3 also holds for the list if it does; if it does not, the plan records how that was checked

5. **Time and count on one line** (R6)
   **Given** a repeated failure in the notifications list, with "Show more" and an action, at the panel's narrowest width
   **When** the list shows it
   **Then** the time and the count stand on one line beside the buttons: "4m ago · 3×"
   **And** a text that still does not fit ends in an ellipsis and never wraps
   **And** VoiceOver says the time and "Happened 3 times"

6. **A leaving toast keeps its look** (R6)
   **Given** a toast that leaves, or fades under the one that replaces it
   **When** its model changes before it is gone, such as after a click on "Retry"
   **Then** it keeps the buttons, the text and the width it had last until it is gone
   **And** a standing toast and the row in the notifications list still follow their model
   **And** a toast shown again during its exit follows its model again

7. **The design system follows** (R6)
   **Given** criteria 3 and 5
   **When** the story lands
   **Then** the repo's design system describes the diagram that scrolls sideways and the short count

## Boundaries

- Must not change: when "Retry", "Undo" and "Redo" show in a standing toast or in the list; the words of jj's errors;
  which faults the card names (Story 14.55).
- The look of the resting buttons in Night and Paper is checked in the running app.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md

## Notes

- Decided (Ralph, 2026-12-07): make a ticket for items 1 to 4.
- Decided (Ralph, 2026-12-07): item 3, a diagram scrolls sideways instead of wrapping and opens with its marker visible; everything else in the card wraps as before.
- Decided (Ralph, 2026-12-07): item 5 added. The leaving toast keeps the widget built last; Visibility.maintain would leave a gap and Offstage keeps no room, and with both the button would still go at once.
- Decision: 2026-12-07 (Ralph) — VoiceOver's announcement holds the whole reason in words and the message box is silent;
  the list's count is short ("3×") and stays beside the buttons. Criteria 1–7 approved.
