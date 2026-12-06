---
id: 47
type: story
title: "Panel and inspector widths when both are open [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R19]
after: []
refined: true
hitl: false
risk: medium
---

# Panel and inspector widths when both are open [fix] [UI]

## Description

*(Added 2026-12-05, Ralph — split from Story 14.19 in its refine: D10 and D11 change Story 11.3's width model, touch other files and tests than the rest of 14.19, and wait on a decision. Rewritten 2026-12-06 after Ralph's decision on the width model.)*

**Motivation.** Two findings of the third pass in the floating shell's widths (report §10.3, D10 and D11; §12.2, T26),
and how a pinned panel (the Bookmarks view, the Undo Timeline, …) and the inspector share the window. Today a narrow
window takes width from the inspector first and from the panel only after the inspector is at its minimum; a
squeezed inspector cannot be dragged wider even when the panel could give way.

**Scope.**
1. Width model (Ralph, 2026-12-06): each side keeps a remembered width, changed only by a drag of its own edge.
   A drag that widens one side takes the room from the graph, down to 320, then from the other side, down to its
   minimum; the other side keeps its remembered width and grows back toward it when the dragged side narrows
   again. A window that narrows or widens changes the panel and the inspector in proportion; the panel still
   collapses only in a very narrow window, as today.
2. D10: a closing inspector keeps its effective width during its exit while a panel is pinned.
3. D11: each edge's limit counts the other side at its minimum.

**Witnesses.**
- Widget tests that drag the edges and resize the window and read the widths. `shell_layout_test.dart:102-108` and
  `pinned_panel_test.dart:117-129` expect today's rule (T26); they change, and the criteria are the dated
  correction of Story 11.3 item 11.

**Related:** 14.19, 14.13.


## Requirements

Each finding is reproduced first (C1); its witness drags an edge, resizes the window or closes the inspector and
reads the widths on screen, seen failing before the change (C2). The numbers use the shell's constants: the rail
column 88, the gap before the inspector 24, the graph's minimum 320, the panel's minimum 240, the inspector's 380;
and the example's remembered widths, panel 300 and inspector 460, panel pinned, inspector open.

1. **A narrowing window takes width from both sides in proportion** (R19, Ralph 2026-12-06)
   **Given** the example layout in a 1192 px window, both sides at their remembered widths
   **When** the window narrows to 1122 px
   **Then** the panel is 270 and the inspector 420: each gives up the same share of the room it has above its
   minimum (60 and 80)
   **And** at 1052 px the panel is 240 and the inspector 380
   **And** below 1052 px the panel collapses, and widening, it returns at 1112 px, as today

2. **A widening window gives the width back in the same proportion** (R19, Ralph 2026-12-06)
   **Given** the example layout at 1052 px, the panel at 240 and the inspector at 380
   **When** the window widens to 1122 px, then to 1300 px
   **Then** at 1122 px the panel is 270 and the inspector 420
   **And** from 1192 px on both are at their remembered widths, and the graph takes the rest

3. **Dragging the inspector edge wider takes the room from the panel** (R19, D11)
   **Given** the example layout at 1122 px, the panel at 270 and the inspector at 420
   **When** the user drags the inspector's edge to the left as far as it goes
   **Then** it stops at 450, the panel is 240, and 320 px of graph remain
   **And** the inspector grows on screen during the drag, frame by frame
   **And** the inspector's remembered width is 450; the panel's stays 300

4. **The side that gave way comes back when the other narrows again** (R19, Ralph 2026-12-06)
   **Given** the layout after criterion 3: the panel at 240 (remembered 300), the inspector at 450
   **When** the user drags the inspector's edge back to 400, then to 380
   **Then** at 400 the panel is 290
   **And** at 380 the panel is 300, its remembered width, and the graph takes the other 10 px

5. **Dragging the panel edge wider takes the room from the inspector** (R19, D11)
   **Given** the example layout at 1122 px, the panel at 270 and the inspector at 420
   **When** the user drags the panel's edge to the right as far as it goes
   **Then** it stops at 310, the inspector is 380, and 320 px of graph remain
   **And** the panel's remembered width is 310; the inspector's stays 460
   **And** dragging the panel's edge back to 270 brings the inspector back to 420

6. **With room, a drag takes from the graph first** (R19, Ralph 2026-12-06)
   **Given** the example layout at 1300 px: the panel at 300, the inspector at 460, 428 px of graph
   **When** the user drags the inspector's edge to the left as far as it goes
   **Then** the graph narrows first, to 320, while the inspector reaches 568
   **And** then the panel gives way, down to 240, and the inspector stops at 628

7. **A window resize after a drag starts from the widths on screen** (R19, Ralph 2026-12-06)
   **Given** the layout after criterion 3 at 1122 px: the panel at 240 (remembered 300), the inspector at 450
   (remembered 450)
   **When** the window widens to 1182 px
   **Then** the panel grows back to 300 and the inspector stays 450, because only the panel has room to its
   remembered width
   **And** when it narrows from there, both give up width in proportion to their room above their minimums

8. **A closing inspector keeps its width** (R19, D10)
   **Given** the example layout at 1122 px, the inspector at 420
   **When** the inspector closes
   **Then** it is 420 wide in every frame of its exit, never 460
   **And** after its exit the panel is at its remembered width, 300

9. **A new window or a relaunch starts from the remembered widths** (R19, Ralph 2026-12-06)
   **Given** remembered widths that do not both fit the window
   **When** the project window opens
   **Then** the widths follow criterion 1 from the remembered widths

10. **The keyboard, VoiceOver and the design system follow the new limits** (R19, D11)
    **Given** the example layout at 1122 px, the inspector's edge focused
    **When** the user presses End, or VoiceOver reads the edge
    **Then** End widens the inspector to 450, as the drag of criterion 3 does, and the panel gives way to 240
    **And** VoiceOver reads 450 as the edge's maximum
    **And** a double-click on an edge sets its side to the default width (460 or 300), and the other side gives way
    or grows back as after a drag
    **And** the design system's ResizeEdge text describes the new rule in place of "the inspector before a pinned
    panel" (`ResizeEdge.prompt.md:13`); publishing it to claude.ai is Ralph's

## Boundaries

- Must not change: the window widths where the panel collapses and returns (1052 and 1112 px with the example),
  the collapsed panel's flyout, the graph's minimum of 320, and the layout with the inspector closed (panel and
  minimap column only).
- Must not change: what is remembered and saved: only a drag of a side's own edge changes its remembered width.
- Not in this story: splitting the shell files (14.13).

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md
- research — _bmad-output/initiative-zanshin/research/technical-code-review-2026-11-30.md, §10.3 (D10, D11), §12.2 (T26)
- spec — Story 11.3, "Limits" and "The collapse rule", in tag `v6-final`: `_bmad-output/planning-artifacts/epics.md:14057-14064`
- code — app/lib/src/features/shell/shell_layout.dart (the width model and its doc comment, `_pinnedWidths`)
- design system — _bmad-output/implementation-artifacts/design_system/components/surfaces/ResizeEdge.prompt.md
- split from — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-rail-panels-flyout-bookmark-rows-undo-timeline-and-shell-wid.md (item 4)

## Notes

- Decision: 2026-12-05 (Ralph) — split from 14.19 in its refine; not in the loop of 2026-12-05.
- Decision: 2026-12-06 (Ralph) — both sides give way when the other is dragged wider, and keep their remembered
  width to grow back to when the other narrows again. A window resize changes the panel and the inspector in
  proportion. The panel still collapses only in a very narrow window. Replaces Story 11.3's "the inspector
  shrinks first, then the panel" and settles D11's open question (how the panel gives way).
- Decision: 2026-12-06 — the widths on screen become state of their own: a drag or a resize starts from them.
  `ShellLayout.resolve` computes them from the remembered widths only for a new window or a relaunch
  (criterion 9). Without this, a proportional rule would shrink the side just dragged wider as well.
- Decision: 2026-12-06 (Ralph) — "in proportion" means in proportion to each side's room above its minimum
  (narrowing) or below its remembered width (widening), so both reach their minimums at the width where the panel
  collapses. Criteria 1–10 approved.
- Story 11.3 exists only in tag `v6-final`; as in 14.4, the criteria are its dated correction, and no archived file
  is edited. The doc comment of `ShellLayout` and the design system's ResizeEdge text change with the rule.
