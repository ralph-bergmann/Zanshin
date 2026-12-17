---
id: 124
type: bug
title: "The Push window says only what happens to a deleted bookmark, and a long line shows its whole text [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R18]
after: []
refined: true
hitl: false
risk: low
severity: P2
---

# The Push window says only what happens to a deleted bookmark, and a long line shows its whole text [fix] [UI]

## Description

*(Added 2026-12-17, Ralph — deferred by the runs of Stories 14.121 and 14.123.)*

Two small bugs in the rows of the Push window, and one in the design system's Push window. One ticket, because all three are in the same rows.

1. **Deleted bookmark.** When the chosen mode leaves out a bookmark the user deleted, its row explains that with four lines and a chip. The row must say only what the push does, as every other row does.
2. **Long line.** With two remotes, "move forward from … to …" is cut at the window's first width. The line must show its whole text.
3. **Design system only.** A click on a row's checkbox does nothing there; only a click beside it ticks the row.

## Reproduction

1. Delete a tracked bookmark and open the Push window. Actual: its row shows jj's warning, jj's hint, an explanation, the chip "Push with --deleted" and the pill "skipped". The first tick on any row takes them away, and every row below moves up by about 80 px. Expected: the row shows its name and "delete on origin, was at …", and no row moves.
2. Choose two remotes, with a bookmark that moved, in a window 560 px wide. Actual: the second commit id ends in "…", and nothing shows the rest. Expected: the whole line can be read.
3. Open the design system's Push card and click the checkbox of a row. Actual: nothing changes. Expected: the row is ticked or unticked.

## Cause Hypothesis

1. The explanation belongs to the mode's skip. The first tick by hand ends the mode, so the explanation goes with it. Read in the code; the 80 px were measured on 2026-12-16.
2. The line is laid out in one row and ends in an ellipsis. It needs about 422 px and has about 417 px beside "origin". Measured on 2026-12-17.
3. The row hands the checkbox a click handler that replaces the checkbox's own. Seen in the browser on 2026-12-17.

## Acceptance Criteria

**Deleted bookmark or tag**

- **BUG-01 — Only the line:** WHILE a deleted bookmark or tag can be ticked, its row shall show only its name and its line for each chosen remote.
- **BUG-02 — No explanation:** That row shall show no warning, no explanation, no "Push with --deleted" chip and no "skipped" pill.
- **BUG-03 — Rows stay:** WHEN the user ticks or unticks a row, every row shall keep its place.
- **BUG-04 — VoiceOver:** VoiceOver shall read that row's name, its line and whether it is ticked.

**Long line**

- **BUG-05 — Whole text:** Every line under a name shall show its whole text at every width the window allows.
- **BUG-06 — Break:** WHEN a move line does not fit in one row, the line shall break before "to".
- **BUG-07 — Ids stay together:** A change id and its commit id shall stand in the same row of the line.
- **BUG-08 — One row:** WHILE a line fits in one row, the line shall stay in one row.

**Design system**

- **BUG-09 — Checkbox:** WHEN the user clicks a row's checkbox in the design system's Push window, that row's tick shall change.
- **BUG-10 — Files:** The design system's files shall show and describe the rows as the app has them.

**Tests**

- **BUG-11 — Regression tests:** WHEN the test suite runs, new regression tests shall fail without the fix and pass across affected cases.
- **BUG-12 — No-change proof:** IF a reproduction passes on current code, THEN the implementer shall record proof in the run's result.

## Invariants & Boundaries

- Must not change: the command, what is pushed, and which rows each mode ticks.
- Must not change: the words of the lines, and the 12 digits of a commit id.
- Must not change: what a row shows that cannot be ticked (refused, behind, diverged), and the "Allow" chips.
- Out of scope: jj's text of a refused push. It stands above the rows and goes at the user's next choice, which moves the rows.
- Accepted: a line can need a second row once a result such as "moved on origin" stands beside it. The rows below then move.
- Design changes go to the files in the repo only; publishing to claude.ai is Ralph's.

## Verification

| Case / ID | Input / Condition | Expected Observable Output | Check Method |
| --- | --- | --- | --- |
| BUG-01, 02 | A deleted bookmark and a deleted tag; each bulk mode; one and two remotes | Name and "delete …" lines, nothing else | Widget test, seen failing first |
| BUG-03 | A deleted bookmark above four others; tick one of the others, then the deleted one | Every row has the same top; the command names the ticked refs | Widget test, seen failing first |
| BUG-04 | The deleted row, unticked and ticked | Name, line and tick are read | Widget test of the semantics |
| BUG-05, 06, 07 | Two remotes, a moved bookmark, 560 px; early rows, the dry run's rows, and the result "moved on origin" | Both commit ids with 12 digits; "to" starts the second row | Widget test, seen failing first |
| BUG-08 | The same bookmark with one remote | One row | Widget test |
| BUG-09 | A click on a checkbox in the Push card | The tick and the command change | Render check in the repo, seen failing first |
| BUG-10 | The changed design files | As in the app | Render checks and bundle check in the repo |

Verify: in a repository with two remotes and a deleted bookmark, every row reads as what the push does, and no line ends in "…".

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R18
- source — `deferred:` in _bmad-output/initiative-zanshin/plan-14-121-closing-run.md (item 1) and in the plan of Story 14.123 (item 2)
- design — _bmad-output/implementation-artifacts/design_system/components/push/PushDialog.prompt.md

## Notes

- Decision: 2026-12-17 (Ralph) — one ticket for all three bugs.
- Decision: 2026-12-17 (Ralph) — a deleted bookmark gets only its line, as a moved or a new one does. The long explanation helps beginners once and is in the way afterwards. Seen side by side with a "not sent" pill and with a short sentence.
- Decision: 2026-12-17 (Ralph) — a text must be right and whole, and goes when it is no longer right. That comes before a list that stands still.
- Decision: 2026-12-17 (Ralph) — a long line breaks. Chosen over a tooltip and over shorter commit ids.
- Decision: 2026-12-17 (Ralph) — jj's text of a refused push stays as it is. It shows almost only when the user pushes before the dry run has answered.
- Item 1: `skippedOn` (`app/lib/src/features/sync/push_sheet_model.dart`), `_rowSubs`, `_Refused` with `skip`, `_remoteLines` and `_fixFor` (`app/lib/src/features/sync/push_sheet.dart`). In the app a mode's skip shows only for deleted refs; what nothing uses afterwards goes, the strings too.
- Item 1: the "Deleted" mode above the rows does what the chip did.
- Item 2: `_RemoteLine` (`app/lib/src/features/sync/push_sheet.dart`); `.zs-push-move` in the design system's `push.css`.
- Item 3: `PushDialog.jsx` passes `onClick` to `Checkbox`, whose `...rest` comes after its own `onClick`. It is the only place in the design system that does.
