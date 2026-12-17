---
id: 128
type: bug
title: "Three small flaws in the Push window: an empty line and \"their refs\" in the note after a push, an indented line under a blocked bookmark [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R18]
after: []
refined: true
hitl: false
risk: low
severity: P3
---

# Three small flaws in the Push window: an empty line and "their refs" in the note after a push, an indented line under a blocked bookmark [fix] [UI]

## Description

*(Added 2026-12-17, Ralph — two leftovers of Story 14.126 and one finding of its app check.)*

Three places in the Push window look unfinished. The note after a failed push has an empty line, and it says "their refs" for one remote. Under a bookmark that cannot be ticked, one remote's line is indented without a reason. None of the three changes what the push does.

## Reproduction

1. **Empty line.** Push to two remotes, where git fails at the first one ("Could not resolve host").
   - Actual: an empty line stands between git's text and "The push stopped at origin."
   - Expected: no empty line.
2. **"their refs".** Push to two remotes, where git fails at the second one.
   - Actual: "The push stopped at upstream. origin already got their refs."
   - Expected: "The push stopped at upstream. origin already got its refs."
3. **Indented line.** Choose two remotes. The bookmark `fix` is new on origin, and upstream has a different untracked `fix`. Wait for the dry runs' answer.
   - Actual: the name "origin" starts at x = 78, the name "upstream" at x = 59.
   - Expected: a disabled small checkbox stands in the indent of the line for origin. Nothing moves when the answer comes.

Items 1 and 3 were seen in the running app on 2026-12-17 (debug build). Item 2 was read in the code and the tests.

## Cause Hypothesis

1. jj keeps the last line break of git's text, and the note joins its lines with another one.
2. The text for the note has no singular.
3. The row keeps the place of the small checkbox after the dry runs have answered, but leaves it empty. Before they answer, nothing tells whether upstream is ahead or diverged, so the preview keeps the place on purpose (BUG-08 of Story 14.126).

## Acceptance Criteria

- **BUG-01 — No empty line:** WHEN git's text ends with line breaks, the note shall show no empty line before its next line.
- **BUG-02 — Leave sheet and toast:** WHEN the leave sheet or the toast shows the same failure, it shall show no empty line after git's text.
- **BUG-03 — Git's own lines:** The note shall keep every line break inside git's text.
- **BUG-04 — One remote:** WHEN one earlier remote took the push, the note shall say "origin already got its refs."
- **BUG-05 — Several remotes:** WHEN several earlier remotes took the push, the note shall say "origin and github already got their refs."
- **BUG-06 — Blocked row:** WHILE a bookmark is *behind* or *diverged* on one remote, the line of a remote where it is new shall start with a small checkbox.
- **BUG-07 — Off and disabled:** In such a row the small checkbox shall be off and disabled, with "will not be pushed" at the right.
- **BUG-08 — Reason:** The tooltip and VoiceOver shall give the row's reason at this small checkbox, as "upstream already has a different fix."
- **BUG-09 — Nothing moves:** WHEN the dry runs answer, no remote name and no id shall move sideways in any row.
- **BUG-10 — Regression tests:** WHEN the test suite runs, new regression tests shall fail without the fix and pass across affected cases.
- **BUG-11 — No-change proof:** IF a reproduction passes on current code, THEN the implementer shall record proof in the run's result.

## Invariants & Boundaries

- Must not change: what the push sends, and the exact command in the footer.
- Must not change: the small checkbox, its place and its texts in every other row.
- Must not change: the preview while the dry runs are out. The place of the small checkbox is empty for 300 ms, then shows its skeleton.
- Must not change: the reason and the buttons of a blocked row.
- Out of scope: the texts of a push that the user stopped.

## Verification

| Case / ID | Input / Condition | Expected Observable Output | Check Method |
| --- | --- | --- | --- |
| BUG-01, 03 | git's text ends with one and with two line breaks, and has a line break inside | No empty line; the inner line break stays | Widget test, seen failing first |
| BUG-02 | The same failure in the leave sheet and in the toast | No empty line after git's text | Widget test, seen failing first |
| BUG-04 | Two remotes, the second fails | "origin already got its refs." | Widget test, seen failing first |
| BUG-05 | Three remotes, the third fails | "origin and github already got their refs." | Widget test, seen failing first |
| BUG-06, 07, 08 | New on origin, *diverged* on upstream; the same for *behind* | A small checkbox on origin's line, off and disabled, with the reason; a click and Space change nothing | Widget test, seen failing first |
| BUG-09 | The same rows before and after the answer | Every remote name and id at the same x | Widget test |
| BUG-09 | The present test that no id moves with the answer | Passes unchanged | Existing widget test |

Verify: a failed push to two remotes shows a note without an empty line.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R18
- source — `deferred:` in the plan of the closing run of Story 14.126 (`plan-14-126-closing-run.md`), items 1 and 2
- source — the app check of Story 14.126 on 2026-12-17, item 3

## Notes

- Decision: one ticket for the three items (Ralph, 2026-12-17).
- Decision: item 3, the small checkbox stays in the blocked row, off and disabled (Ralph, 2026-12-17). Chosen over taking its place away with the answer, which moves the line left by 19 px. A row that jj refuses for another reason already shows it so (BUG-06 of Story 14.126).
- Decision: several earlier remotes are joined as a list with "and", as in the window's other texts (Ralph, 2026-12-17). Today they are joined with commas.
- Item 1, code: `_DoneNote` (`app/lib/src/features/sync/push_sheet.dart`) and `_pushFailureText` (`app/lib/src/features/sync/sync_model.dart`), which the leave sheet and the toast use. `_gitReason` (`sync_model.dart`) already trims such a text for a check of the remotes.
- Item 2, code: `pushSheetStoppedAt` in `app/lib/l10n/app_en.arb`, `_stoppedAtText` (`push_sheet.dart`). `toastListText` (`app/lib/src/features/shell/shell_toasts.dart`) joins a list with "and". Three tests contain the present text: `push_two_remotes_test.dart`, `push_sheet_test.dart`, `push_sheet_real_worker_test.dart`.
- Item 3, code: `hasCreatePlace` (`app/lib/src/features/sync/push_sheet_model.dart`) also answers yes for a blocked row; `_remoteLines` (`push_sheet.dart`) then leaves the place empty, while `_SecondLine` draws the disabled small checkbox of a row that jj refuses for another reason.
- Design-system changes go to the repo's files only.
