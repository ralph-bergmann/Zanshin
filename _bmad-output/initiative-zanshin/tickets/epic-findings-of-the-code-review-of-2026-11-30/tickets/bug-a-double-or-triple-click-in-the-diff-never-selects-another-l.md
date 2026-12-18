---
id: 131
type: bug
title: "A double or triple click in the diff never selects another line's text [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R5]
context:
  - _bmad-output/project-context.md
  - _bmad-output/implementation-artifacts/design_system/components/content/DiffView.prompt.md
after: []
refined: false
hitl: false
risk: low
severity: P3
---

# A double or triple click in the diff never selects another line's text [fix] [UI]

## Description

*(Added 2026-12-18, Ralph — two leftovers of the closing run of Story 14.129.)*

A double click in the diff selects the word under the pointer, a triple click the line. Beside a short line, and on a
line whose text is scrolled out of view, the click selects nothing or another line. It must never select text of another
line.

## Reproduction

1. Item 1: open a diff side by side with a long line on the left and a short one beside it on the right. Triple-click
   right of the end of the short text, then copy.
   - **Observed:** Nothing is selected, with the sides scrolled together and apart.
   - **Expected:** The short right line is selected.
2. Item 1, read in Flutter's source: the same click beside a short line between two long ones, in the unified view.
   - **Observed:** A long neighbour line is selected, if the click is further right than half a row's height.
   - **Expected:** The short line is selected.
3. Item 2: open a diff with a long line, the short line `ab` and another long line. Scroll to the right until nothing of
   `ab` shows. Triple-click its number, then copy.
   - **Observed:** A neighbour line is copied, unified and side by side.
   - **Expected:** `ab` is copied.

## Cause Hypothesis

- Side by side, the long left line's rect holds the point and passes the click on. The right text's rect does not hold
  it, so nothing is selected.
- Elsewhere no text's rect holds the point. Flutter then takes the nearest text, which can be a neighbour line.

## Acceptance Criteria

- **BUG-01 — Line:** WHEN the user triple-clicks a line's row or cell, the diff shall select that line.
- **BUG-02 — Word beside the text:** WHEN the user double-clicks right of a line's text, the diff shall select that
  line's last word.
- **BUG-03 — Word out of view:** WHEN the user double-clicks the number or the blank of a line whose text is scrolled
  out of view, the diff shall select nothing.
- **BUG-04 — Nothing to select:** WHEN the user double- or triple-clicks an empty cell or a fold row, the diff shall
  select nothing.
- **BUG-05 — Layouts:** BUG-01 to BUG-04 shall hold unified and side by side, with the sides scrolled together and apart.
- **BUG-06 — Design rules:** The card `DiffView` shall state these rules in a point "Selecting".
- **BUG-07 — Regression tests:** New tests shall fail without the fix and pass with it, for each case below.
- **BUG-08 — No-change proof:** IF a reproduction passes on today's code, THEN the implementer shall record the proof in
  the Notes.

## Invariants & Boundaries

- Must not change: drags, and clicks on a text that shows.
- Must not change: what Copy gives for a selection, and an empty line that copies as an empty line.
- Must not change: a click on a conflict header.
- Out of scope: scrolling to the selected text.

## Verification

| Case / ID | Input / Condition | Expected Observable Output | Check Method |
| --- | --- | --- | --- |
| BUG-01, 05 | Side by side, a long left and a short right line, triple click right of the right text, sides together and apart | Copy gives the right line | Widget test, seen failing first |
| BUG-01, 02, 05 | A short line between two long ones, triple and double click far right of its text, unified and in each cell | Copy gives the short line; its last word | Widget test, seen failing first |
| BUG-01, 03, 05 | Long line, `ab`, long line, scrolled until nothing of `ab` shows; triple and double click on its number and its blank | Copy gives `ab`; nothing | Widget test, seen failing first |
| BUG-04 | A double and a triple click on an empty cell and on a fold row | Nothing is selected | Widget test, seen failing first |
| BUG-01 | A triple click on an empty line between two lines with text | Copy gives no text of a neighbour | Widget test |
| Invariant | The tests named in the Notes | Unchanged and green | `inspector_diff_view_test.dart` |

Verify: in the app, a triple click far right of a short line marks that line, and so does one on the number of a line
that is scrolled out of view.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R5
- related — 14.37 and 14.129 (clicks in the blank before a scrolled line and on the right cell's number)
- design — _bmad-output/implementation-artifacts/design_system/components/content/DiffView.prompt.md
- broken rule — none is written down yet; BUG-06 adds it.
- architecture — _bmad-output/initiative-zanshin/architecture-zanshin/architecture-zanshin.md, AD-10

## Notes

- Decision: 2026-12-18 (Ralph) — one ticket for the two items.
- Decision: 2026-12-18 (Ralph) — a double click on the number or the blank of a line that is scrolled out of view selects
  nothing, because no word shows there. The same holds for an empty cell and a fold row.
- Step 1 was seen in the running app on 2026-12-18 (debug build, side by side, sides together, at rest). Step 3 was
  measured with a temporary widget test. Step 2 follows from Flutter's source (`selectable_region.dart:2988-3063`) and
  the height of a row, about 17 px: prove it with a failing test first.
- Code: `dispatchSelectionEventToChild`, `_pastLeftText`, `_shownAt`, `_dispatchShown`, `_leadAt` and `_spanAt` in
  `app/lib/src/features/graph/diff_selection_scope.dart`. An empty cell has no text and no `DiffTextLead`
  (`inspector_diff_hunk.dart:1330`). `_NoSelect` on a fold row stops only drags, so clicks reach the selection today.
- Tests for the neighbouring behavior in `app/test/features/graph/inspector_diff_view_test.dart`: lines 3838, 4244, 4342,
  5048, 5867, 6187, 6242 (state of 2026-12-18). None clicks right of a short text.
