---
id: 93
type: story
title: "Text typed in the Squash form counts as an unsaved description [feature] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R3]
after: [84]
refined: true
hitl: false
risk: medium
---

# Text typed in the Squash form counts as an unsaved description [feature] [UI]

## Description

*(Added 2026-12-12, Ralph — deferred by Story 14.84.)*

Since Story 14.84, closing the project, switching projects and quitting ask before they drop an unsaved description of
the describe form or the composer. The combined description typed in the Squash form is lost without a word. It now
counts like the other two.

## Requirements

1. **R3 — Reproduced first (epic C1):** The plan shall record that closing the project drops an edited combined
   description without a question.
2. **R3 — The dot:** WHILE the Squash form holds a text that differs from its prefill, the project window shall show the
   edited dot.
3. **R3 — The question:** WHEN the user closes, switches or quits with such a text, the question of Story 14.84 shall
   ask first.
4. **R3 — The count:** WHILE other unsaved descriptions exist, the question shall count the Squash form's text as one
   more.
5. **R3 — Cancel keeps the text:** WHEN the user picks Cancel in the question, the Squash form shall stay open with the
   typed text.
6. **R3 — Unedited form:** WHILE the Squash form's text equals its prefill, the app shall show no dot and ask nothing on
   its account.
7. **R3 — The form closes:** WHEN the Squash form closes (Squash ran, Cancel, Esc, another change, a new operation), its
   text shall no longer count.
8. **R3 — A refused squash:** IF jj refuses the squash, THEN the form shall keep its text, which still counts.
9. **R3 — The design system:** The design system's text on this question shall name the Squash form as the third place
   that counts.

## Invariants & Boundaries

- Must not change: when the Squash form opens and closes (Story 14.5); the question's wording beyond its count; the
  describe form's and the composer's drafts.
- Non-goal: keeping the Squash form's text when the form closes because another change is selected or a new operation
  lands.

## Verification

| Requirement | Condition | Expected | Check |
| --- | --- | --- | --- |
| 2, 6, 7 | Type in the form, type the prefill back, close the form | Dot on, off, off | Widget test that types into the form and reads the window's edited state, seen failing before the change |
| 3, 5 | Type in the form, close the project, Cancel | The question shows; the text is still in the form | Widget test, seen failing before the change |
| 4 | A describe draft and an edited Squash form | "Discard 2 unsaved descriptions?" | Widget test |
| 8 | jj refuses the squash | Text and dot stay | Widget test |
| 9 | `ConfirmDialog.prompt.md` | Names the Squash form as counting | Read it (`design-artifacts`, repo files only) |

Verify: Change the combined description in the Squash form and press ⌘W: the app asks, and Cancel keeps the text.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R3, C1–C2
- design — _bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md (it says today that the Squash form's text does not count)
- related — 14.84, 14.78, 14.5

## Notes

- Decision: 2026-12-12 — the Squash form's text counts like the other descriptions, with the same dot and the same
  question (Claude's proposal, approved by Ralph with the criteria).
- What is there: `_DescribeController.changed` in app/lib/src/features/graph/graph_inspector.dart keeps a squash form's
  text to itself; the question is `unsaved_drafts_question.dart` beside it. Found by reading the code, not reproduced
  (Story 14.84's plan, deferred).
