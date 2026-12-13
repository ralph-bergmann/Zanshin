---
id: 72
type: story
title: "The name lines in the notifications list stay whole and scroll sideways [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R19]
after: [70]
refined: true
hitl: false
risk: low
---

# The name lines in the notifications list stay whole and scroll sideways [fix] [UI]

## Description

*(Added 2026-12-09, Ralph — deferred by Story 14.70.)*

The bell's list names the refs a Fetch or a Reload changed in jj's lines (`bookmark: main@origin [updated] tracked`). At
320 px about 36 mono characters fit, so the lines wrap: jj's columns no longer line up, and 20 names take far more than
20 lines. Each line now stays whole, with its kind right after the name, and the block of names scrolls sideways.

## Requirements

1. **R19 — Whole lines:** A name line shall never wrap.
2. **R19 — Scrolls as one block:** WHEN a name line is wider than the row, the whole block of names shall scroll
   sideways.
3. **R19 — One space:** One space shall follow each name instead of jj's padding; the words, their order and the kinds
   shall stay jj's.
4. **R19 — Folded:** WHILE a row is folded, it shall show the message and the first name line, cut at the right edge and
   without scrolling.
5. **R19 — Tab stop:** Only a block that really scrolls shall be a Tab stop.
6. **R19 — Named:** A block that is a Tab stop shall have a name VoiceOver can say.
7. **R19 — Trackpad:** WHEN the user swipes sideways over the block, the block shall scroll and the list shall stay where
   it is.
8. **R19 — Up and down:** WHEN the user scrolls up or down over the block, the list shall scroll, as today.
9. **R19 — VoiceOver:** VoiceOver shall read each name line whole, also where it is scrolled out of view.
10. **R19 — The limit:** An unfolded row shall show at most 20 names, each on one line, then "… and n more" as today.
11. **R19 — Design system:** `Notifications.prompt.md`, the component's CSS and the bundle shall have the same rule.

## Invariants & Boundaries

- The rule holds in the notifications panel and in the bell's callout.
- The scroll bar does not cover a name line.
- Must not change: the message above the names and jj's warnings after them, which wrap as today; the toasts; jj's
  diagrams (Story 14.69).
- Non-goal: glyphs in place of `bookmark: ` and `tag: `.

## Verification

| Requirement | Condition | Expected | Check |
| --- | --- | --- | --- |
| 1, 2 | A name line longer than the row | One line high; the block scrolls sideways | Widget test, seen failing before the change |
| 3 | A long and a short name | The kind one space after each name | Widget test, seen failing before the change |
| 4 | A folded row with a long first name | Message and one cut line; no scrolling | Widget test |
| 5, 6 | A block that fits, and one that scrolls | Only the second is a Tab stop, with a name | Widget test |
| 7, 8 | Sideways and vertical scrolling over the block | Only the block moves; only the list moves | Widget test |
| 9 | A line wider than the row | Its semantics label is the whole line | Widget test |
| 10 | 25 names | 20 lines, then "… and 5 more" | Widget test |

Verify: In a 320 px notifications panel, a Fetch with long bookmark names shows one line per name with its kind right
after it, and the block scrolls sideways.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R19, C2
- design — _bmad-output/implementation-artifacts/design_system/components/overlays/Notifications.prompt.md
- related — 14.69, 14.70

## Notes

- Decision: 2026-12-09 — version D of the study: lines whole, one space instead of jj's padding, the block scrolls
  sideways; the limit of 20 stays (Ralph).
- What is there: `JjDiagram` (app/lib/src/jj_diagram.dart) keeps diagram lines whole, scrolls sideways and is a Tab stop
  only when it scrolls; 14.70's names are `_listSpan` in app/lib/src/features/notifications/notifications_rail_item.dart,
  with `.zs-notif-names` in the DS overlays.css.
