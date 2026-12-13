---
id: 25
type: story
title: "Undo and Redo act only on a key project window [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R3]
after: []
refined: true
hitl: false
risk: medium
---

# Undo and Redo act only on a key project window [fix] [UI]

## Description

*(Added 2026-12-02, Ralph — deferred by Story 14.3's follow-up review.)*

With the Projects or Settings window key and no text field focused, Edit › Undo (⌘Z) and Redo (⇧⌘Z) run `jj undo` and
`jj redo` on the open project. They now follow the key window, as the Change, Go and View items have since Story 14.3.

## Requirements

1. **R3 — Reproduced first (epic C1):** The plan shall record a test in which ⌘Z with another window key undoes an
   operation of the open project.
2. **R3 — Project window key:** WHILE the project window is key and no text field has focus, Undo and Redo shall work as
   today.
3. **R3 — Another window key:** WHILE another window is key and no text field has focus, Undo and Redo shall be disabled.
4. **R3 — No window key:** WHILE no window of Zanshin is key, Undo and Redo shall be disabled.
5. **R3 — Plain title:** WHILE requirement 3 or 4 applies, the items shall read "Undo" and "Redo", without an action.
6. **R3 — Nothing runs:** WHEN the user presses ⌘Z or ⇧⌘Z while requirement 3 or 4 applies, jj shall write no operation.
7. **R3 — Text fields first:** WHILE a text field has focus, in any window, Undo and Redo shall act on its text, as
   today.

## Invariants & Boundaries

- "Another window" means every window but the project window: Projects, Settings, Push, jj log Configurations and the
  confirmations.
- Must not change: what Undo and Redo do while the project window is key; the toast's Undo; the Undo Timeline.

## Verification

| Requirement | Condition | Expected | Check |
| --- | --- | --- | --- |
| 3, 5, 6 | An undoable operation; each other window key in turn; ⌘Z and ⇧⌘Z | Items off with the plain titles; the op log unchanged | Menu test, seen failing before the change |
| 4 | No key window | Items off | Menu test |
| 2 | The project window key | "Undo ‹action›" on; ⌘Z undoes | Menu test |
| 7 | A text field focused in Projects | ⌘Z undoes the text edit; the op log unchanged | Widget test |
| 6 | The running app with Projects key, no text field focused; ⌘Z | The graph does not change | Marionette, if the run can drive it; else a menu test over a real worker |

Verify: Open Projects over a project whose last operation can be undone and click a project row: Edit › Undo is grey, and
⌘Z changes nothing in the graph.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R3, C1–C2, decision of 2026-12-10 (the Mac way)
- design — _bmad-output/implementation-artifacts/design_system/components/overlays/Toast.prompt.md, "Undo, three places"
- related — 14.3 (A4)

## Notes

- What is there: `_undoRedoGroup` in app/lib/src/app/menu/app_menu_model.dart does not read `_MenuState.projectKey`, which
  gates the Change, Go and View items.
