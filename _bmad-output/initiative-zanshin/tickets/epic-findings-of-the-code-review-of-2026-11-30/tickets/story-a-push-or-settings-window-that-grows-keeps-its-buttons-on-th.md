---
id: 95
type: story
title: "A Push or Settings window that grows keeps its buttons on the screen [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R3]
after: [83]
refined: true
hitl: false
risk: medium
---

# A Push or Settings window that grows keeps its buttons on the screen [fix] [UI]

## Description

*(Added 2026-12-12, Ralph — deferred by Story 14.83.)*

A dialog window that grows with its content keeps its top edge and grows downwards without a limit. On the laptop
display the Push window's Cancel and Push buttons end up below the screen. Such a window now moves up as far as it needs.

## Requirements

1. **R3 — Reproduced first (epic C1):** The plan shall record a dialog window's frame before and after it grows past the
   bottom of the screen's visible area.
2. **R3 — Moves up:** WHEN a dialog window on screen grows past the bottom of the visible area, the runner shall move it
   up until its bottom edge is inside that area.
3. **R3 — Height kept:** WHILE the visible area is at least as high as the window, the runner shall keep the height the
   content asks for.
4. **R3 — Screen too low:** IF the content asks for more height than the visible area has, THEN the window shall be as
   high as that area.
5. **R3 — Buttons in a low screen:** WHILE requirement 4 limits the height, the window shall show its footer buttons
   and scroll its content.
6. **R3 — Room below (as today):** WHEN a dialog window grows and stays inside the visible area, the runner shall keep
   its top edge.
7. **R3 — Shrinks again:** WHEN a window that was moved up shrinks, the runner shall keep the top edge it has then.
8. **R3 — Its own screen:** WHERE several displays are connected, the runner shall use the visible area of the display
   the window is on.
9. **R3 — The user's placement wins:** WHEN the user resized or zoomed a window, the runner shall leave its frame as
   the user set it.

## Invariants & Boundaries

- The rule holds for every dialog window sized to its content, the confirmations included.
- Must not change: Story 14.83 (a window on screen does not move when it first becomes key); the project window's
  remembered frame; the sizes the other windows remember.
- Non-goal: where a window opens the first time; a window the user moved beyond the edge, as long as it does not grow.

## Verification

| Requirement | Condition | Expected | Check |
| --- | --- | --- | --- |
| 2, 3 | A window near the bottom of the visible area grows | Its frame is inside the area, its height as asked | Runner XCTest, seen failing before the change |
| 4, 5 | The content is higher than the visible area | The window is as high as the area; the buttons show | Runner XCTest, and a widget test of the Push window at that height |
| 6, 9 | Room below; a window the user resized | Top edge kept; frame untouched | Runner XCTest |
| 7 | A window that was moved up shrinks | Its top edge stays | Runner XCTest |

Verify: On the laptop display open Push with a long list: Cancel and Push are on the screen (Ralph, after the loop; it
does not hold up the story).

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R3, C1–C2, decision of 2026-12-10 (the Mac way)
- related — 14.83, 14.77

## Notes

- Decision: 2026-12-12 — the window moves up and keeps its height; the height is limited only when the screen is too low
  for the whole window (Ralph).
- Found by the review of Story 14.83. What is there: `observe` (didResizeNotification) in
  app/macos/Runner/WindowFrameStore.swift re-anchors the top edge only.
- Reproduced 2026-12-12 in the running app (debug build of 341b9da7), for the Push window only: built-in display
  1728 x 1117 points, its visible area from y 124 to 1209; the project window filled it (y 125, height 1084), so it
  need not be near the bottom. Push with 27 bookmarks opened at y 528 and grew to a height of 740, so it ended at y
  1268, 59 points below the screen. The footer's Cancel and Push buttons (about y 1222 to 1252) were off the screen. On
  a 3008 x 2005 display the same window fits.
- For requirement 4: the engine sizes a content-sized window to its Flutter content, and a comment in `centre` says that
  content would fight a shrink done by the runner. The limit may therefore belong to the content's constraints in Dart.
