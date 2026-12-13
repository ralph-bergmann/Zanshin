---
id: 98
type: story
title: "The Squash form keeps edited text when an operation lands or jj refuses the squash [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R3, R5]
after: [93]
refined: true
hitl: false
risk: medium
---

# The Squash form keeps edited text when an operation lands or jj refuses the squash [fix] [UI]

## Description

*(Added 2026-12-13, Ralph — two deferrals of Story 14.93.)*

An edited combined description in the Squash form counts as an unsaved description, but two cases still drop it without
a word: an operation that lands (a fetch's, a jj command in a terminal, a snapshot), and a squash jj refuses because the
working copy is stale. The form now keeps the text as long as the squash is still possible, as the describe form does.

## Requirements

1. **R5 — Reproduced first (epic C1):** The plan shall record for both cases whether they reproduce, and whether a
   squash that jj refuses can write a snapshot operation.
2. **R5 — An operation leaves the form open:** WHEN an operation lands and the squash is still possible, the edited
   Squash form shall stay open with its text.
3. **R5 — Content changes too:** WHEN a snapshot changes only files of the squashed change or its destination, the edited
   form shall stay open with its text.
4. **R5 — The proposal changed:** IF jj would now propose another combined description, THEN the form shall keep the
   user's text and show "The description changed since you opened this."
5. **R5 — Load new:** WHEN the user presses Load new at that hint, the form shall show jj's new combined description and
   drop the hint.
6. **R5 — Save squashes what the form shows:** WHEN the user saves after an operation landed, jj shall squash the same
   change into the same destination as before, with the form's text.
7. **R5 — Not possible any more:** IF the squashed change is gone or immutable after an operation, THEN the form shall
   close and its text shall no longer count as unsaved.
8. **R5 — A refused squash:** IF jj refuses the squash for any reason, THEN the form shall keep its text.
9. **R5 — Stale working copy:** WHEN the stale working copy is updated after such a refusal, the inspector shall show the
   form with its text again.
10. **R3 — The question stays:** WHILE the question about unsaved descriptions shows and edited text is left, an operation
    that lands shall not answer it.
11. **R3 — No leaving unasked:** IF requirement 10 applies, THEN the app shall not close, switch or quit until the user
    answers.

## Invariants & Boundaries

- Must not change: an unedited Squash form closes on an operation as today; Cancel, Esc and selecting another change
  close the form; the question's wording; the describe form and the composer (Stories 14.5, 14.32, 14.84).
- Must not change: the leaving goes on when the last unsaved text went for another reason (the change was abandoned, a
  running Save ended).

## Verification

| Requirement | Condition | Expected | Check |
| --- | --- | --- | --- |
| 2 | Edited form; a second program writes an operation elsewhere in the repository | Form open with the text | Test over a real worker, seen failing before the change |
| 3 | Edited form for @; a file of @ changes and a snapshot lands | Form open with the text | Test over a real worker, seen failing before the change |
| 4, 5 | Edited form; the destination's description is changed elsewhere | Text kept, hint shown; Load new shows the new proposal | Widget test, seen failing before the change |
| 6 | Save after requirement 2's operation | The op log shows the squash of that change; the description is the text | Test over a real worker |
| 7 | Edited form; the change is abandoned elsewhere | Form closed, no edited dot | Widget test |
| 8, 9 | Edited form; the working copy is stale; Save; then the stale copy is updated | Refusal shown; afterwards the form with its text | Test over a real worker, seen failing before the change |
| 10, 11 | The question is open; an operation lands | The question stays; nothing closes | Widget test, seen failing before the change |

Verify: Edit the text in the Squash form and run `jj new` on another change in a terminal: the form stays open with the
text.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R3, R5, C1–C2
- related — 14.93, 14.84, 14.32, 14.5

## Notes

- Decision: 2026-12-13 — the form stays open while the squash is possible; when jj would propose another combined text,
  it keeps the user's text with the describe form's hint and Load new (Ralph). Replaces Claude's first proposal, which
  closed the form when the change or its parent changed.
- What is there: `InspectorViewModel._selectionChanged` in app/lib/src/features/graph/graph_inspector.dart closes the
  form on every new operation and while the graph is stale; `squashPlan` answers the combined description jj would
  propose; the hint's texts are `inspectorDescriptionChanged` and `inspectorLoadNewDescription`;
  `UnsavedDraftsQuestion._draftsChanged` in unsaved_drafts_question.dart lets the leaving go on once no unsaved text is
  left. Found by reading the code (Story 14.93's plan, deferred).
- Reproduced in the running app on 2026-12-13 (debug build of 6e8661ec, case 1): with an edited Squash form open on one
  change, `jj bookmark set main` on another change in a terminal closed the form and its text was gone. Case 2 (a refused
  squash) is not reproduced yet.
