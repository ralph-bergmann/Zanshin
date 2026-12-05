---
id: 47
type: story
title: "Panel and inspector widths when both are open [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R19]
after: []
refined: false
hitl: false
risk: low
---

# Panel and inspector widths when both are open [fix] [UI]

## Description

*(Added 2026-12-05, Ralph — split from Story 14.19 in its refine: D10 and D11 change Story 11.3's width model, touch other files and tests than the rest of 14.19, and wait on a decision.)*

**Motivation.** Two findings of the third pass in the floating shell's widths (report §10.3, D10 and D11; §12.2, T26).

**Scope.**
1. D10: a closing inspector keeps its effective width during its exit while a panel is pinned.
2. D11: the panel's maximum is computed with the inspector at its minimum, and the inspector's with the panel at its minimum.

**Witnesses.**
- `ShellLayout.resolve` at 1150 px and 1100 px. `shell_layout_test.dart:102-108` and `pinned_panel_test.dart:117-129` expect today's formula (T26); they change, and the criteria are the dated correction of Story 11.3 item 11.

**Related:** 14.19, 14.13.


## Requirements

Draft from the refine of 14.19 (2026-12-05); not approved yet. The open question in Notes decides criterion 3.

1. **A closing inspector keeps its width** (R19, D10)
   **Given** a 1150 px wide window, a panel pinned and the inspector open at its squeezed width of 418
   **When** the inspector closes
   **Then** it is 418 wide in every frame of its exit, never 460

2. **The panel edge widens a squeezed panel** (R19, D11, T26)
   **Given** a 1150 px wide window, a panel pinned at 300 and the inspector open at 418
   **When** the user drags the panel edge to the right as far as it goes
   **Then** it stops at 338 (the inspector at its minimum of 380), and 320 px of graph remain
   **And** at 1192 px the panel edge's limit is 380; `shell_layout_test.dart:102-108` and
   `pinned_panel_test.dart:117-129`, which expect today's formula (T26), change

3. **The inspector edge widens a squeezed inspector** (R19, D11, T26)
   **Given** a 1100 px wide window, a panel pinned at 288 and the inspector open at its minimum of 380
   **When** the user drags the inspector edge to the left as far as it goes
   **Then** it stops at 428 (the panel at its minimum of 240), and 320 px of graph remain
   **And** the inspector grows on screen while it is dragged; how the panel gives way is the open question in Notes

## Boundaries

- Must not change: the collapse rule (the inspector shrinks first, then the panel), and the widths where the panel
  collapses and returns (1052 and 1112 px), unless the answer to the open question says otherwise.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md
- research — _bmad-output/initiative-zanshin/research/technical-code-review-2026-11-30.md, §10.3 (D10, D11), §12.2 (T26)
- spec — Story 11.3, "Limits" and "The collapse rule", in tag `v6-final`: `_bmad-output/planning-artifacts/epics.md:14057-14064`
- split from — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-rail-panels-flyout-bookmark-rows-undo-timeline-and-shell-wid.md (item 4)

## Notes

- Decision: 2026-12-05 (Ralph) — split from 14.19 in its refine; not in the loop of 2026-12-05.
- Source conflict: D11's inspector half. Story 11.3's collapse rule shrinks the inspector first. With the limit
  computed as the ticket asks, a drag of the inspector edge past its squeezed width changes only the remembered width:
  at 1100 px a remembered 428 still resolves to 380, so the edge would move and the inspector would not.
- Open question (D11): how does the panel give way when the inspector edge is dragged wider? (a) the drag also
  lowers the panel's remembered width to what is left (down to 240), so the inspector grows on screen; (b) only the
  panel's limit changes, and the inspector's limit stays as today; (c) while the inspector edge is dragged, the
  rule shrinks the panel first. Recommendation: (a), because the dragged edge then does what it shows and the
  collapse rule stays as Story 11.3 has it.
- Story 11.3 exists only in tag `v6-final`; as in 14.4, criteria 2 and 3 are its dated correction, and no archived
  file is edited.
