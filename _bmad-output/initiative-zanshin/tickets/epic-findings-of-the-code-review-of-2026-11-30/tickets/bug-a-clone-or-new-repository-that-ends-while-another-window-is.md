---
id: 115
type: bug
title: "A clone or new repository that ends while another window is key does not switch the project there [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R3]
context:
  - _bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/window/Window.prompt.md
after: [113]
refined: true
hitl: true
risk: medium
severity: P2
---

# A clone or new repository that ends while another window is key does not switch the project there [fix] [UI]

## Description

*(Added 2026-12-15, Ralph — from the survey of dialogs against the new rule.)*

A dialog belongs to its window and does not push itself to the front; one the app shows on its own waits until its window is key (Ralph's rule of 2026-12-15). One case still breaks it: a clone, new repository or conversion that ends while the user works in another window switches the open project at that moment. The switch asks its questions there (Settings' "Discard edits?", jj log Configurations' "Discard changes?", unsaved descriptions, the leave sheet) and brings the project window to the front.

While the Projects window is not key, the finished project must only join the list. It opens when the user comes back to the Projects window.

A person does one part: the check in the running app after the build.

## Reproduction

From the code on 2026-12-15, not observed in the app:

1. A project is open. Start a clone in the Projects window.
2. Open Settings and leave an edit unsaved.
3. The clone ends. Actual: "Discard edits?" opens, then the project window comes to the front with the cloned project. Expected: nothing asks and nothing switches while Settings is key.

## Cause Hypothesis

The end of a clone or creation asks whether another action holds the switch back (an offer, the folder picker, a failure, a close), but not whether the Projects window is key.

## Acceptance Criteria

- **BUG-01 — Nothing switches (R3):** WHILE the Projects window is not key, a clone, new repository or conversion that succeeds shall not switch the open project.
- **BUG-02 — Nothing asks (R3):** WHILE the Projects window is not key, a clone, new repository or conversion that succeeds shall open no question.
- **BUG-03 — Listed at once:** WHEN a clone, new repository or conversion succeeds while the Projects window is not key, the app shall add its project to the list at once.
- **BUG-04 — Opens on return (R3):** WHEN the Projects window becomes key, the app shall open the project that joined the list under BUG-03, with today's questions.
- **BUG-05 — Several:** WHEN several projects joined the list under BUG-03, the app shall open only the last one on return.
- **BUG-06 — The user chose otherwise:** IF the user opened another project or closed the Projects window before the return, THEN the app shall leave the finished project in the list.
- **BUG-07 — A failure waits too:** IF a failure waits on return, THEN the app shall show the failure and leave the finished project in the list.
- **BUG-08 — Retry:** BUG-01 to BUG-07 shall hold for a creation that the leave sheet's Retry started.
- **BUG-09 — Failures keep the rule:** WHILE the Projects window is not key, the app shall open no dialog for a failed clone, a failure the leave sheet released, or a failure after a save in Settings.
- **BUG-10 — Regression tests:** WHEN the test suite runs, each new regression test shall fail without its fix and pass with it.
- **BUG-11 — No-change proof:** IF a criterion holds on current code, THEN the implementer shall record the proof in the plan, which supersedes that criterion.

## Invariants & Boundaries

- Must not change: a clone or creation that ends while the Projects window is key opens its project as today.
- Must not change: one that ends behind a failure, an offer, the folder picker or a close is only listed, as today, and does not open on return.
- Must not change: questions that answer the user's own action (Quit, Close, a switch the user starts, Recent, the Dock).
- Must not change: the failure queue of 14.113.
- The design system says it too: `Window.prompt.md` gets the rule of BUG-03 to BUG-07.

## Verification

| Input / Condition | Expected output | Check method |
| --- | --- | --- |
| A clone succeeds while Settings with an unsaved edit is key | No question; the old project stays open; the clone is in the list | Widget test, one per guard: Settings, jj log Configurations, unsaved descriptions, the leave sheet |
| The same; then the Projects window becomes key | The switch runs with its questions | Widget test |
| A clone ends while Zanshin is in the background; the user returns to the Projects window | The project opens on return | Widget test that drives the view's focus as the engine reports it |
| The same; the user opens another project first | No switch to the clone | Widget test |
| A clone and a new repository end while away | Only the last one opens | Widget test |
| Retry of a failed creation in the leave sheet, another window key | No switch, no question | Widget test |
| The three failures of BUG-09 while another window is key | No dialog until return | Widget tests; existing ones count |

Verify, in the running app after the story loop: the reproduction above, then a click on the Projects window.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R3
- rule — _bmad-output/project-context.md, "Dialogs and their window"
- design — _bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md, "When a dialog may open"
- design — _bmad-output/implementation-artifacts/design_system/components/window/Window.prompt.md, "Projects window" and "Several failures"
- story — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/bug-leftovers-of-14-111-the-next-failure-s-dialog-waits-for-projects.md

## Notes

- Decided (Ralph, 2026-12-15): the rule "a dialog belongs to its window and does not push itself to the front", and a story for the cases that still break it.
- Decision (Ralph, 2026-12-15): the finished project opens on return (BUG-04). The entry leaned to "only joins the list". But the Projects window is not key either while another app is in front, so a clone the user lets run while in the browser would never open by itself any more; today it does.
- Where it lives: `_finish` in `app/lib/src/features/projects/project_session.dart` already lists without switching when its `opens` callback says no; that callback is `_mayOpenMade` in `projects_window.dart`, where `_key` follows the window. `_finish` runs in the session's serial order, so it must not wait there for the window.
- Traced in the refinement: the leave sheet's Retry (`_createAgain`) reaches the same switch through `_mayOpenMade`.
- hitl: the app check above is Ralph's, after the loop.
