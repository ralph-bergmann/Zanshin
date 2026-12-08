---
id: 64
type: story
title: "Toasts, the Bookmarks and Tags notes and the Absorb tooltip give jj's reason in words, not its diagram [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R6, R19]
after: []
refined: true
hitl: false
risk: low
---

# Toasts, the Bookmarks and Tags notes and the Absorb tooltip give jj's reason in words, not its diagram [fix] [UI]

## Description


*(Added 2026-12-08, Ralph — deferred by the closing run of Story 14.57.)*

**Motivation.** jj explains a faulty revset or template with a diagram made of `|`, `-->` and `^---`. The graph's error card and the notifications list give VoiceOver the reason in words (`JjMessage.spoken`, Story 14.57). Three places still use the raw diagram:
- **Toasts.** `ZsToast` (`packages/zanshin_ui/lib/src/controls/zs_toast.dart`) labels its live region with the message's plain text. It is in `zanshin_ui`, which does not know `JjMessage`, so it needs a label that the app can give it. Found by reading the code, not heard.
- **The failure note of the Bookmarks and Tags panels.** `_Note` (`app/lib/src/features/bookmarks/list_rail_item.dart`) is one line with an ellipsis and no label of its own. VoiceOver gets the whole diagram, and on screen jj's reason at the end is cut off. Found by reading the code, not heard.
- **The tooltip of Absorb in the inspector's Squash menu.** It shows the raw diagram when the alias `mutable()` does not parse. `_absorbDisabled` (`app/lib/src/features/graph/graph_inspector.dart`) hands the error's context to the tooltip. Seen with a real worker and `revset-aliases."mutable()" = 'gone(& x'`. Rare: jj warns against redefining `mutable()`.

**Scope.**
1. A toast with a jj diagram gives VoiceOver the same words as its row in the notifications list. Its look stays.
2. The failure note of the Bookmarks and Tags panels gives VoiceOver jj's reason in words, and the reason can be read on screen.
3. The Absorb tooltip says jj's reason in words.
4. Search for further places that hand jj's error text to a label or a tooltip. The same fault there is fixed too.

**For the refine.** Item 2: what the one line shows, such as jj's reason alone, and where the rest can be read. Item 1: whether the tooltip of a toast whose text is cut off keeps the diagram.

**Witnesses.**
- A widget test per place that reads the semantics label or the tooltip of a message with a diagram: the words are there, the drawing characters are not. Seen failing before the change.
- A widget test: the note's visible line contains jj's reason at the panel's narrowest width. Seen failing before the change.

**Non-goals.** The words of jj's errors. How a diagram is drawn where it has room (Story 14.57). Controls without a VoiceOver name (Story 14.58).

**Related:** 14.51, 14.54, 14.57, 14.58.


## Requirements

1. **Toasts** (R6)
   **Given** a toast whose message holds a jj diagram
   **When** VoiceOver announces or reads it
   **Then** it gets the same words as from the message's row in the notifications list, once and without the diagram's
   characters
   **And** the toast's look stays, and its tooltip still shows the whole message with the diagram in mono

2. **The failure note of the Bookmarks and Tags panels** (R19)
   **Given** a Bookmarks or Tags panel whose read failed with a jj diagram
   **When** its note shows
   **Then** the note shows jj's reason in words, on up to three lines
   **And** at the panel's narrowest width the start of the reason is visible, not the diagram or the text above it
   **And** its tooltip shows the whole message with the diagram in mono
   **And** VoiceOver gets the reason in words, without the diagram's characters

3. **The notes without a diagram** (R19)
   **Given** a note of these panels without a diagram
   **When** it fits on one line
   **Then** it looks as it does today

4. **The Absorb tooltip** (R6)
   **Given** a jj refusal of Absorb or Squash that holds a diagram, such as a `mutable()` that does not parse
   **When** the tooltip of the Squash button or of a row in its menu shows
   **Then** it says jj's reason in words, without the diagram's characters, to the eye and to VoiceOver

5. **Further places** (R6)
   **Given** every other label and tooltip of the app that takes jj's error text
   **When** the story lands
   **Then** each gives VoiceOver the words and not the diagram, and the plan lists the places that were checked

## Boundaries

- Must not change: the words of jj's errors, and how a diagram is drawn where it has room (Story 14.57).

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md

## Notes

- Decided (Ralph, 2026-12-08): make one ticket for these places.
- Decision: 2026-12-08 (Ralph) — the note of the Bookmarks and Tags panels shows only jj's reason in words, on up to three
  lines; the whole message is in its tooltip. Criteria 1–5 approved.
