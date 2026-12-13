---
id: 56
type: story
title: "The design system's remaining places show a change id as the app does, and its bundle matches its sources [fix] [DS]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R16]
after: []
refined: true
hitl: false
risk: low
---

# The design system's remaining places show a change id as the app does, and its bundle matches its sources [fix] [DS]

## Description

*(Added 2026-12-07, Ralph — left over by the closing run of Story 14.53 and by Story 14.54.)*

The app draws every change id with its real unique prefix and, when it is divergent or hidden, `/n` (Story 14.53). Some
places in `_bmad-output/implementation-artifacts/design_system/` do not, so the reference shows less than the app. The
bundle also holds outdated source hashes, and nobody has checked whether its code is outdated too.

## Requirements

1. **R16 — Components:** `Menu` and `PushDialog` shall show each change id through `ChangeId` with its prefix and
   offset.
2. **R16 — UI kit:** Every place of the UI kit that shows a change id shall use `ChangeId` with its prefix and offset.
3. **R16 — Sample data:** The kit's sample data shall have a prefix for every change, and an offset for one divergent
   change.
4. **R16 — Spoken id:** `ChangeCard`'s `aria-label` shall say the id, with `/n` where it has one, as the app's card does.
5. **R16 — Adherence list:** `_adherence.oxlintrc.json` shall accept `onTag` of `ChangeCard`, and `descLines`, `distance`
   and `actions` of `PeekCard`.
6. **R16 — Bundled code:** Each block of `_ds_bundle.js` shall hold the code of its source file.
7. **R16 — Hashes:** Each source hash in `_ds_bundle.js` shall match its source file.
8. **R16 — What goes with it:** Typings, guides, cards and the readme's Sync section shall say what requirements 1 to 5
   changed.
9. **R16 — Findings named:** The plan shall list each bundled block whose code was outdated, not only its hash.

## Invariants & Boundaries

- A jj command shown as text (`jj describe -r …`) keeps its plain id; it is no change id display.
- Only the files in the repo change; publishing to claude.ai is Ralph's.
- Non-goal: the Flutter app, which is correct in all these places; a build tool for the bundle.

## Verification

| Requirement | Condition | Expected | Check |
| --- | --- | --- | --- |
| 1, 2, 4 | The changed components rendered from the real bundle, one id divergent | Prefix and `/n` bold, the rest not; the label says the id | Script, seen failing on the old bundle |
| 5 | The four props | Accepted | The adherence lint, or the script |
| 6, 7 | Every source file in the bundle's header | Code and hash match | Script, seen failing on the old bundle if a block is outdated |
| 1 to 4 | The UI kit and the changed cards in Night and Paper | No cut-off id, no console error | Looked at in the browser |

Verify: No component or UI kit row of the design system shows a change id without its real prefix and `/n`, and every
source hash in `_ds_bundle.js` matches its file.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R16
- design — _bmad-output/implementation-artifacts/design_system/components/graph/ChangeId.prompt.md
- related — 14.53, 14.54, 14.89

## Notes

- Decision: 2026-12-07 — make a ticket; not urgent (Ralph).
- What is there (checked 2026-12-13): `components/menus/Menu.jsx`, five places in `components/push/PushDialog.jsx`, and
  `ui_kits/desktop/` `search.jsx` and `app.jsx` use `ChangeId` without prefix and offset; `graph.jsx`, `chrome.jsx` and
  `inspector.jsx` cut ids themselves; `ChangeCard`'s `aria-label` has no id. The app's spoken id is `graphCardLabel`.
- The ticket named 13 outdated hashes, such as `StaleNotice.jsx` and `PushDialog.jsx`, on 2026-12-07. Story 14.89 and
  later ones touched the bundle since, so the run counts again and checks every file.
