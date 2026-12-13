---
id: 105
type: story
title: "Eight small faults in the design system's menu section and UI kit [fix] [DS]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R16]
after: [25, 56, 104]
refined: true
hitl: false
risk: low
---

# Eight small faults in the design system's menu section and UI kit [fix] [DS]

## Description

*(Added 2026-12-13, Ralph — deferrals of the closing runs of Stories 14.25 and 14.56 in one ticket.)*

The two closing runs noticed eight faults in the design system's repo files and left them, as each run was limited to its
own items. The app is right in all eight places.

## Requirements

**A. The menu section** ("MENU BAR & SHORTCUTS" in `readme.md`)

1. **R16 — Missing items:** The section shall name Change › Absorb into Ancestors and View › Reload ⌘R.
2. **R16 — When items are grey:** The section shall say that the Change and Go items and View's graph items are also grey
   while a sheet shows in the project window, an action runs, the working copy is stale or the graph did not load.
3. **R16 — As the app:** Where the section and the app's menu model differ on these items, the section shall follow the
   app.

**B. The UI kit** (`ui_kits/desktop/`)

4. **R16 — Drop menu:** WHILE the pointer crosses the gap between the card and its drop menu, the menu shall stay open.
5. **R16 — Squash, bookmarks:** WHEN a squash empties the source, its bookmarks shall move to the source's parent, as in
   jj.
6. **R16 — Squash, description:** IF only one of the two changes has a description, THEN the squashed change shall keep
   it.
7. **R16 — Insert after and split:** WHEN the user inserts a change after another or splits one, children behind a gap
   shall move along like the direct children.
8. **R16 — Empty @ with a bookmark:** WHEN @ moves away from an empty change that a bookmark points to, the change shall
   stay, as in jj.
9. **R16 — Empty merge:** The card and the inspector shall mark a merge without changes as empty.
10. **R16 — Dates:** The sample changes rsyntlvq, sxmtvqno and tqwmlnxz shall show "1d".

**C. The bundle**

11. **R16 — In step:** Each changed source shall have its block and its hash in `_ds_bundle.js`.

## Invariants & Boundaries

- Must not change: the app; a drop menu closes when the pointer leaves card, gap and menu; an empty @ without
  description, bookmark and children still goes.
- Non-goals: other behaviour of jj the kit does not imitate; publishing to claude.ai (Ralph's).

## Verification

| Requirement | Condition | Expected | Check |
| --- | --- | --- | --- |
| 1, 2, 3 | — | The plan compares each item with the app's menu model | Text comparison |
| 4 | The pointer moves from the card to the menu in steps of 2 px | The menu is open at its first row | Render check, seen failing before the change |
| 4 | The pointer leaves to the side | The menu closes | Render check |
| 5 | Squash of tnrkslqw, which has exp/riverpod-3 | Its parent has the bookmark | Render check, seen failing before the change |
| 6 | A described change into one without a description | The description is kept | Render check, seen failing before the change |
| 7 | Insert after kxwsnptm; a split of it | Its child srkvzmop hangs on the new change | Render check for each, seen failing before the change |
| 8 | A bookmark on the empty @; New change on another change | The empty change and its bookmark stay | Render check, seen failing before the change |
| 9 | A merge without files | "empty" on the card and in the inspector | Render check, seen failing before the change |
| 10 | — | "1d" on the three cards | Render check, seen failing before the change |
| 11 | — | `differing 0, stale hashes 0`; Story 14.104's gate test passes | bundle_check.js, gate test |

The render checks live with those of Story 14.104.

Verify: Each of requirements 4 to 10 has a check that failed before its change; the menu section matches the app's menus;
bundle_check.js ends with differing 0, stale hashes 0.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R16, C2–C3
- design — _bmad-output/implementation-artifacts/design_system/readme.md, "MENU BAR & SHORTCUTS"
- related — 14.25, 14.56, 14.104

## Notes

- Decision: 2026-12-13 — one ticket for all eight; not urgent (Ralph).
- Decision: 2026-12-13 — after 14.104, whose render checks in the repo take the checks for requirements 4 to 10.
- Evidence for requirements 1 and 2: _bmad-output/initiative-zanshin/plan-14-25-closing-run.md, deferred; `_changeVerbs`,
  `_viewTools` and `AppMenuModel._ready` in app/lib/src/app/menu/app_menu_model.dart.
- Evidence for requirements 4 to 10: _bmad-output/initiative-zanshin/plan-14-56-closing-run.md, deferred; `beginDrag`,
  `squashInto`, `newChange`, `split` and `dropEmptyWc` in ui_kits/desktop/app.jsx, `ZKPlane` in graph.jsx, the header
  flags in inspector.jsx, and data.js. The drop menu's fault was seen in headless Chrome.
- For requirement 4, the design prototype keeps the menu while the pointer is within 10 px of the card and the menu
  (`nearMenu` in design/graph-view.jsx).
- render_check.js in the design-artifacts skill's folder (14.104) goes from the card to the drop menu in one step, so it does not see requirement 4; add the slow-pointer check there, and the new number of checks in section E of the skill.
