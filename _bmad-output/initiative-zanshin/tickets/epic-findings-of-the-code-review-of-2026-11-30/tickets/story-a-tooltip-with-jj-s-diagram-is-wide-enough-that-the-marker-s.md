---
id: 69
type: story
title: "A tooltip with jj's diagram is wide enough that the marker stays under the faulty part [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R6]
after: []
refined: true
hitl: false
risk: low
---

# A tooltip with jj's diagram is wide enough that the marker stays under the faulty part [fix] [UI]

## Description


*(Added 2026-12-08, Ralph — deferred by Story 14.64.)*

**Motivation.** A mono tooltip shows jj's own text with its diagram, and jj's marker stands under the faulty part. The bubble is at most 300 px wide (`ZsTooltipBubble._maxWidth`, `packages/zanshin_ui/lib/src/controls/zs_tooltip_bubble.dart`), about 40 mono characters. A longer line wraps, and the marker then no longer stands under the part it points at. This affects every mono tooltip with a wide diagram: the toasts of a failed Fetch or Push, their entries in the notifications, and the notes of the Bookmarks and Tags panels. The design system asks for this today: "still max 300px, longer lines wrap" (`Tooltip.prompt.md`). Found by reading the code, not seen on screen.

**Scope.**
1. Reproduce it first, with a source line of more than 40 characters.
2. A mono tooltip may be wider than 300 px, so that jj's marker stays under the faulty part.
3. The tooltip stays inside the window, also in a narrow one.
4. Every other tooltip keeps its 300 px.
5. The design system gets the same rule: `Tooltip.prompt.md`, the component's CSS and the bundle.

**For the refine.** The new maximum width. What happens to a line that is wider than that or than the window.

**Witnesses.**
- A widget test: in a mono tooltip with a source line of more than 40 characters, the marker stands under the faulty part. Seen failing before the change.
- A widget test: the same tooltip in a narrow window stays inside it.
- A widget test: a tooltip without `mono` is still at most 300 px wide.

**Non-goals.** The words of the messages (Story 14.64). The error card in the graph (Story 14.57).

**Related:** 14.51, 14.57, 14.64.


## Requirements

1. **Reproduce first** (R6)
   **Given** a mono tooltip with jj's diagram whose source line has more than 40 characters
   **When** it shows today
   **Then** a test shows the marker off the faulty part, before anything changes

2. **A mono tooltip is as wide as its diagram** (R6)
   **Given** a mono tooltip whose text holds jj's diagram
   **When** it shows
   **Then** the bubble is as wide as its widest diagram line, at least 300 px and at most 640 px
   **And** diagram lines never wrap, so jj's marker stands under the faulty part
   **And** jj's other lines wrap at the bubble's width

3. **The tooltip stays inside the window** (R6)
   **Given** a window narrower than the bubble would be
   **When** the tooltip shows
   **Then** the bubble is at most the window's width minus 8 px on each side, and stays inside the window

4. **A line wider than the bubble is cut, with the marker in view** (R6)
   **Given** a diagram line wider than the bubble, for example a source line of 235 characters
   **When** the tooltip shows
   **Then** the bubble shows the part of the diagram that holds jj's marker and the faulty part, as `JjDiagram` opens
   with the marker in view
   **And** the lines are cut at the bubble's edges, and the marker still stands under the faulty part

5. **Every other tooltip keeps 300 px** (R6)
   **Given** a tooltip without `mono`, or a mono tooltip without a diagram
   **When** it shows
   **Then** it is at most 300 px wide and wraps as today

6. **The design system says the same** (R6)
   **Given** the repo-kept design system
   **When** the story lands
   **Then** `Tooltip.prompt.md`, the component's CSS and the bundle give the rules of criteria 2–5

## Boundaries

- Must not change: the words of the messages (Story 14.64), the error card in the graph (Story 14.57), where a tooltip
  stands and when it shows.
- Not in this story: scrolling inside a tooltip; the bubble takes no pointer.

## Verification

- A widget test: in a mono tooltip with a source line of more than 40 characters, the marker stands under the faulty
  part (`expectMarkerUnder`). Seen failing before the change.
- A widget test: the same tooltip in a narrow window stays inside it.
- A widget test: with `wideJjError` (a source line of about 235 characters) the marker and the faulty part are visible
  in the bubble and the marker stands under the faulty part. Seen failing before the change.
- A widget test: a tooltip without `mono` is still at most 300 px wide.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md
- design — _bmad-output/implementation-artifacts/design_system/components/controls/Tooltip.prompt.md

## Notes

- Decided (Ralph, 2026-12-08): make a small ticket of its own; a tooltip with a diagram may be wider than 300 px.
- Decision: 2026-12-09 (Ralph) — a mono tooltip with a diagram is as wide as its widest diagram line, 300 to 640 px
  (about 94 mono characters), and never wider than the window minus 8 px on each side.
- Decision: 2026-12-09 (Ralph) — a diagram line wider than that is cut, with jj's marker and the faulty part in view,
  as `JjDiagram` does; the full text stays readable in the notifications list.
- What is there: `JjMessage.hasDiagram` (`app/lib/src/jj_message.dart`) finds a diagram; `JjDiagram`
  (`app/lib/src/jj_diagram.dart`) measures the marker and opens with it in view; the helpers `wideJjError` and
  `expectMarkerUnder` are in `app/test/helpers/jj_marker.dart`. The bubble lives in `packages/zanshin_ui`, which cannot
  import from `app`.
- Decision: 2026-12-09 (Ralph) — criteria 1–6 approved, with their texts.
