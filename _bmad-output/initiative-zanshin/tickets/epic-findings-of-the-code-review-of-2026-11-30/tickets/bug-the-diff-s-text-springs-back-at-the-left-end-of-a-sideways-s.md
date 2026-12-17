---
id: 129
type: bug
title: "The diff's text springs back at the left end of a sideways scroll too [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R5]
after: []
refined: true
hitl: false
risk: low
severity: P3
---

# The diff's text springs back at the left end of a sideways scroll too [fix] [UI]

## Description

*(Added 2026-12-17, Ralph — found when Ralph asked where the app's scrolling bounces.)*

On the Mac a view that is scrolled past its end gives way and springs back. The diff does that sideways at its right end only. At the left end the text stands still, so the diff feels different from the graph and the Config file editor. The text must give way and spring back at both ends.

## Reproduction

1. Open a diff with a line wider than the view, scrolled to its left end.
2. Pull the text to the right with two fingers on the trackpad.

Actual, scroll position past the end / movement of the text: -25/0, -42/0, -62/0 px. The text does not move.

Expected, as at the right end: 25/-25, 42/-42, 62/-62 px. The text moves by the overscroll.

Measured on 2026-12-17 with a throwaway widget test (macOS variant, trackpad gesture). Not tried in the running app.

## Cause Hypothesis

The code that places the text limits the scroll offset to 0 or more, and the code that maps a selection to the text has the same limit. Both limits look like leftovers: they come from a version in which the whole line scrolled and the line numbers were held in place. Today the text moves and the line numbers stand still. No commit message names another reason.

## Acceptance Criteria

- **BUG-01 — Left end:** WHILE a trackpad gesture holds the scroll past its left end, the text shall stand right of its place by the overscroll.
- **BUG-02 — Way back:** WHEN the gesture ends, the text shall follow the scroll position in every frame until it is back at its place.
- **BUG-03 — Layouts:** BUG-01 and BUG-02 shall hold unified, side by side, and side by side with each side scrolling on its own.
- **BUG-04 — One side:** WHILE each side scrolls on its own, only the pulled side's text shall move.
- **BUG-05 — Line numbers:** The line numbers shall keep their place during the overscroll.
- **BUG-06 — Gap:** WHILE the text stands right of its place, the gap beside it shall show the line's own background.
- **BUG-07 — Clip:** No text shall show outside its line's text area.
- **BUG-08 — Selection:** WHEN a selection starts during the overscroll, it shall start at the character under the pointer.
- **BUG-09 — Regression tests:** WHEN the test suite runs, new regression tests shall fail without the fix and pass across affected cases.
- **BUG-10 — No-change proof:** IF the reproduction passes on current code, THEN the implementer shall record proof in the run's result.

## Invariants & Boundaries

- Must not change: the right end of the scroll.
- Must not change: a diff whose lines all fit.
- Must not change: selecting and copying while the scroll is at rest.
- Out of scope: the bounce of the diff's vertical scroll and of other views.

## Verification

All cases on the macOS variant, with the text's place read in every frame.

| Case / ID | Input / Condition | Expected Observable Output | Check Method |
| --- | --- | --- | --- |
| BUG-01, 02, 03 | Pull past the left end and lift: unified, side by side, sides apart | The text moves by the overscroll and comes back to its place | Widget test, seen failing first |
| BUG-04 | Sides apart, pull the left side, then the right side | The other side's text stays | Widget test |
| BUG-05, 06, 07 | During the overscroll, on an added, a removed and an unchanged line | Line numbers stay; the gap has the line's color; no text outside its area | Widget test |
| BUG-08 | A selection that starts during the overscroll: unified, and on each side | It starts at the character under the pointer | Widget test, seen failing first |
| Boundary | The present tests of the sideways scroll and of the selection | Pass unchanged | Existing widget tests |

Verify: the diff's text gives way at the left end as it does at the right end.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R5
- source — the measurement of 2026-12-17

## Notes

- Code: `_shown` in `app/lib/src/features/graph/diff_side_text_viewport.dart` and `_offsetOf` in `app/lib/src/features/graph/diff_selection_scope.dart`, each with `math.max(0, …)`. Both must change together, or a selection misses the text by the overscroll.
- Origin of the limits: commits ce0b31de (line numbers held in place) and 3e0acd43 (Story 10.52, the text moves instead).
- `_shown` also serves painting, hit tests and the text's place for VoiceOver.
- The harness of `diff_side_text_viewport_test.dart` (`_slotted`) has a scroll view beside the slot that a test can use. `inspector_diff_view_test.dart` has trackpad gestures sideways in both layouts.
