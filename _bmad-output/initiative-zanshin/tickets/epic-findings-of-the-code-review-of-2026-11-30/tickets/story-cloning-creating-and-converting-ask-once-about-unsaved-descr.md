---
id: 94
type: story
title: "Cloning, creating and converting ask once about unsaved descriptions and lose none [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R3]
after: [84]
refined: true
hitl: false
risk: medium
---

# Cloning, creating and converting ask once about unsaved descriptions and lose none [fix] [UI]

## Description

*(Added 2026-12-12, Ralph — two deferrals of Story 14.84.)*

While a project is open, a clone asks every leave question twice (before it starts and at the switch), and a creation or
conversion asks only before it starts, so a description typed while it runs is lost. All three now ask once, when the
app is about to switch to the new project.

## Requirements

1. **R3 — Reproduced first (epic C1):** The plan shall record both cases: a description typed during a held creation,
   and a clone started with an unsaved description.
2. **R3 — Starts at once:** WHEN the user starts a clone, creation or conversion, the app shall start it without asking
   a leave question.
3. **R3 — Asks at the switch:** WHEN the work ends and the app is about to leave the open project, the app shall ask the
   leave questions that apply then.
4. **R3 — Once:** The app shall ask each leave question at most once per clone, creation or conversion.
5. **R3 — Every leave question:** Requirements 2 to 4 shall hold for unsaved descriptions, Settings, jj log
   Configurations and the leave sheet about a running push or fetch.
6. **R3 — Cancel at the switch keeps the project:** WHEN the user cancels one of these questions, the open project shall
   stay open with its descriptions and edits.
7. **R3 — Cancel at the switch lists the new project:** WHEN the user cancels one of these questions, the new project
   shall be in the project list.
8. **R3 — Nothing to ask:** WHILE no leave question applies at the switch, the app shall switch to the new project as
   today.
9. **R3 — The remotes keep working:** WHILE the clone, creation or conversion runs, the open project's background checks
   of its remotes shall go on.
10. **R3 — A creation behind an offer:** IF a creation ends while the Projects window shows an offer for another folder,
    THEN the new project shall only join the list.
11. **R3 — The offer stays:** IF requirement 10 applies, THEN the offer and the Projects window shall stay open.
12. **R3 — A failed start:** IF the clone, creation or conversion fails, THEN the app shall show its failure as today
    and ask no leave question.

## Invariants & Boundaries

- Must not change: the questions' wording and their order among each other (Story 14.84); opening an existing project;
  Story 14.74's sheet when the user opens a project while a clone or creation runs; a clone that ends behind an offer
  (Story 14.81).
- Non-goal: undoing a creation or clone after Cancel; the folder stays and the project is in the list.

## Verification

| Requirement | Condition | Expected | Check |
| --- | --- | --- | --- |
| 2, 3, 6, 7 | A held creation, a description typed meanwhile, the creation ends, Cancel | The question shows at the switch; the project stays with its text; the new one is listed | Test that holds the creation, seen failing before the change |
| 2, 4 | A clone with an unsaved description | One question, at the end | Test, seen failing before the change |
| 5 | The same with unsaved Settings edits, Configurations edits and a running push | Each asks once, at the switch | Tests |
| 9 | A clone or creation starts with a project open | The remote check is not stopped before the switch | Test |
| 10, 11 | A retried creation held, an offer for another folder shown, the creation ends | Only listed; the offer is still there | Test, seen failing before the change |
| 12 | The creation fails with an unsaved description | The failure note, no question | Test |

Verify: Start a clone with an unsaved description: nothing asks until the clone has ended, then one question; Cancel
keeps your project, and the clone is in the list.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R3, C1–C2
- design — _bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md
- related — 14.84, 14.74, 14.81, 14.97 (jj's warnings when the project only joins the list)

## Notes

- Decision: 2026-12-12 — every leave question comes only at the switch, for all three. Ralph knows the consequence:
  Cancel no longer prevents the creation (Ralph).
- What is there: `ProjectSession._create` and `_clone` in app/lib/src/features/projects/project_session.dart; `_create`
  asks mayLeave once before the creation, `_clone` before the clone and again before the switch. Found by reading the
  code, not reproduced (Story 14.84's plan, deferred).
- Requirements 10 and 11 (Ralph, 2026-12-12; a residual risk of Story 14.81): a failed creation that the leave sheet's
  Retry runs again has no offer sheet, so Add directory can show an offer for another folder meanwhile. When the
  creation ends, its project opens, the Projects window closes and that offer is lost. What is there: `_createFor` and
  `_opened` in app/lib/src/features/projects/projects_window.dart; the clone passes `opens`. Found by reading the code,
  not reproduced: a creation cannot be held in the running app, so a test must hold it.
