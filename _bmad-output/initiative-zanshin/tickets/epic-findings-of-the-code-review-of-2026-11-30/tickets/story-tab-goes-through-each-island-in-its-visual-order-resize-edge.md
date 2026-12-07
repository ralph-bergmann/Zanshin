---
id: 60
type: story
title: "Tab goes through each island in its visual order: resize edges after the controls, the Working copy pill after the inspector, a changed timeline row in its place [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R6, R19]
after: []
refined: true
hitl: false
risk: medium
---

# Tab goes through each island in its visual order: resize edges after the controls, the Working copy pill after the inspector, a changed timeline row in its place [fix] [UI]

## Description


*(Added 2026-12-07, Ralph — found in the running-app checks of Epic 14, Claude with Marionette.)*

**Motivation.** With Tab, the focus leaves the order on screen in three places:
- **Resize edges.** The panel's edge and the inspector's edge come before their island's own controls. `ResizeEdge.prompt.md` says "a Tab stop (after the island's own controls)".
- **"Working copy" pill.** It comes in the middle of the inspector's stops.
- **Undo Timeline.** A row that changed while the panel was open (seen after a fetch) is skipped and reached only near the end; the list then jumps back. After reopening the panel the row was in its place.

**Likely cause, not proven.** `ShellPanels` (`app/lib/src/features/shell/shell_panels.dart`) uses `WidgetOrderTraversalPolicy`, which follows the order in which the focus nodes were attached, not the place on screen. Its `Stack` lists the panel before its edge, so the widget order alone does not explain the edge. `_InspectorSlot`, `_InspectorEdge` and `_BottomSlot` in `floating_shell.dart` are siblings with no traversal group of their own around the inspector.

**Scope.**
1. Reproduce each of the three in a widget test that presses Tab, and name its cause before the fix.
2. Tab goes through a panel's and the inspector's own controls first, then to that island's resize edge.
3. The pill is never between two stops of one island.
4. A row of the Undo Timeline that changed, came or moved while the panel is open is reached in its place in the list. Check the same for the Bookmarks, Tags and Notifications lists.
5. ⇧Tab goes the same way back.

**For the refine.** Item 3: where the pill comes. Claude's proposal: after the inspector and its edge, because it sits in the bottom slot, which F6 reaches as a region of its own.

**Witnesses.**
- One Tab walk per item in a widget test over the real shell, seen failing before the change. The timeline walk changes a row while the panel is open.
- In the running app, one walk with the panel pinned and the inspector open, and one through the timeline after a fetch.

**Non-goals.** F6 and its regions. What ↩ and Space do (Story 14.27). Which controls are Tab stops at all. The Projects and Settings windows.

**Related:** 14.19, 14.47, 14.27.


## Requirements

Each of the three defects is first reproduced in a widget test that presses Tab, and the plan names its cause before the
fix (C1, C2). One that does not reproduce is recorded with its reason and not fixed.

1. **The resize edge comes after its island's controls** (R6)
   **Given** a pinned panel or an open inspector
   **When** the user presses Tab through it
   **Then** the focus visits the island's own controls in their order on screen, then that island's resize edge
   **And** this also holds for an island that opened, closed and opened again, or changed its content

2. **The pill comes after the inspector** (R19)
   **Given** the "Working copy" pill shows and the inspector is open
   **When** the user presses Tab
   **Then** the pill comes after the inspector's resize edge
   **And** it never comes between two stops of one island

3. **A changed row is reached in its place** (R19)
   **Given** an open Undo Timeline
   **When** a row changes, comes or moves, and the user then presses Tab through the list
   **Then** each row is reached in its place in the list, and the list does not jump back

4. **The other lists too** (R19)
   **Given** an open Bookmarks, Tags or Notifications list
   **When** the story checks the same walk there
   **Then** criterion 3 holds for that list as well, with a test for each list

5. **⇧Tab goes the same way back** (R6)
   **Given** each walk of criteria 1 to 4
   **When** the user presses ⇧Tab
   **Then** the focus visits the same stops in the opposite order

## Boundaries

- Must not change: F6 and its regions, what ↩ and Space do (Story 14.27), which controls are Tab stops at all, the
  Projects and Settings windows.
- One walk with the panel pinned and the inspector open, and one through the timeline after a fetch, are also done in
  the running app.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md

## Notes

- Decided (Ralph, 2026-12-07): make a ticket of its own for the Tab order, because its cause is not proven.
- Decision: 2026-12-07 (Ralph) — the pill comes after the inspector and its resize edge. Criteria 1–5 approved.
