---
id: 96
type: story
title: "The composer's command line shows what Return runs while Discard has the keyboard focus [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R18]
after: [85]
refined: true
hitl: false
risk: low
---

# The composer's command line shows what Return runs while Discard has the keyboard focus [fix] [UI]

## Description

*(Added 2026-12-12, Ralph — deferred by Story 14.85.)*

Return runs the composer's gold button (Commit, Commit all or Split) wherever the focus is. While Discard has the
keyboard focus, the preview and the command line still show `jj restore …`, which only Space runs. They now show what
Return runs; only the pointer on Discard switches them to the restore.

## Requirements

1. **R18 — Reproduced first (epic C1):** The plan shall record what the command line shows with the keyboard focus on
   Discard.
2. **R18 — Keyboard focus:** WHILE Discard has the keyboard focus and a gold button shows, the preview and the command
   line shall show what that button runs.
3. **R18 — Pointer:** WHILE the pointer is on Discard, the preview and the command line shall show the restore, also
   when Discard has the keyboard focus.
4. **R18 — Pointer leaves:** WHEN the pointer leaves Discard, the preview and the command line shall show what the gold
   button runs.
5. **R18 — No gold button:** WHILE no gold button shows and Discard has the keyboard focus, the preview and the command
   line shall show the restore, as today.
6. **R18 — The design system:** The design system's text on Discard shall say that only the pointer, or the focus
   without a gold button, shows the restore.

## Invariants & Boundaries

- Must not change: what Return and Space do (Story 14.85); the commands' and the preview's wording; the preview that
  follows the highlighted row of the split button's menu.

## Verification

| Requirement | Condition | Expected | Check |
| --- | --- | --- | --- |
| 2 | Pick a file, Tab to Discard | Preview and command line of Split | Widget test, seen failing before the change |
| 3, 4 | Pointer on Discard, then off it | `jj restore …`, then Split again | Widget test |
| 5 | Everything picked on another change than @, Tab to Discard | `jj restore …` | Widget test |
| 6 | The design system's composer text | Names the rule | Read it (`design-artifacts`, repo files only) |

Verify: Pick a file and Tab to Discard: the command line shows the command Return runs. Point at Discard with the
mouse: it shows `jj restore`.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R18, C1–C2
- design — _bmad-output/implementation-artifacts/design_system/ui_kits/desktop/inspector.jsx (the composer's Discard) and design_system/readme.md, entry of 2026-11-28 ("while the pointer or focus is on it")
- related — 14.85

## Notes

- Decision: 2026-12-12 — with the keyboard focus on Discard the command line shows what Return runs; only the pointer
  switches it to the restore (Ralph). This changes the rule of Story 10.53 that focus shows the restore too.
- What is there: `_ComposerController.discardHot` in app/lib/src/features/graph/graph_inspector.dart is true for hover
  and for focus, and `_ComposerContent` then shows `discardCommand` (Story 14.85's plan, deferred).
- Confirmed 2026-12-12 in the running app: with the focus on Discard the composer showed `jj restore root-file:one.txt`
  with "Keeps" and "Discarded", and Return split.
