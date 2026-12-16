---
id: 119
type: story
title: "A commit id looks the same everywhere, and a click on an id in a peek copies it [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R5]
after: []
refined: true
hitl: false
risk: low
---

# A commit id looks the same everywhere, and a click on an id in a peek copies it [fix] [UI]

## Description

*(Added 2026-12-16, Ralph — from a screenshot of the parent peek beside the inspector's header.)*

Since Story 14.53 the app draws every change id through one shared renderer. Commit ids have none: that story left them
out, and each place cuts and styles its own. So the inspector's header shows `f3bef9a5` with a bold prefix and a small
`git`, and the peek right below it shows `004c20f1` plain. After this story commit ids have a shared renderer too, and
the ids in a peek look and copy as in the inspector's header.

"Peek" means all three: the one beside a graph card, the one in a stack's list and the parent's in the inspector.

## Requirements

- **REQ-01 — One look (R5):** The app shall show every commit id of the 8-character form with its unique prefix bold and the rest faint.
- **REQ-02 — Length:** The 8-character form shall grow to the unique prefix's length when that is longer than 8.
- **REQ-03 — Same weight:** The app shall draw a commit id's prefix in the same bold weight and colour role as a change id's prefix beside it.
- **REQ-04 — Unknown prefix:** IF a commit id's unique prefix length is unknown, THEN the app shall show no character of it bold.
- **REQ-05 — Ids in a peek:** A peek shall show its change id with a lowered `jj` and its commit id with a lowered `git`, as the inspector's header does.
- **REQ-06 — Click copies:** WHEN the user clicks an id in a peek, the app shall copy the full id.
- **REQ-07 — `/n` is copied:** WHEN the user clicks the change id of a divergent or hidden commit in a peek, the app shall copy it with `/n`.
- **REQ-08 — Feedback:** WHEN an id in a peek was copied, the app shall show and announce "Copied", as the inspector's header does.
- **REQ-09 — Tooltip:** WHILE the pointer rests on an id in a peek, the app shall show "Click to copy" with the full id.
- **REQ-10 — Copy failed:** IF the clipboard refuses the id, THEN the app shall show it in full as selectable text until an outside click or Esc.
- **REQ-11 — Button gone:** The parent peek shall show no "Copy change id" button.
- **REQ-12 — Select parent:** The parent peek shall keep "Select parent" at the right end of its last row.
- **REQ-13 — Keyboard:** WHEN the parent peek is open, Tab shall reach its change id, its commit id and "Select parent", in this order.
- **REQ-14 — Keyboard copy:** WHEN an id in the parent peek has the focus, ↩ and Space shall copy it.
- **REQ-15 — Guard:** IF Dart code outside the shared renderers cuts a commit id to its 8-character form, THEN a test shall fail and name the file and line.
- **REQ-16 — Design system:** The design system's commit ids and its `PeekCard` shall show and describe what REQ-01 to REQ-14 say.

## Invariants & Boundaries

- Must not change: how a change id looks, and the 5 characters on a graph card.
- Must not change: a commit id of 12 characters, in jj's own sentences, in toasts and in the Push window.
- Must not change: operation ids, and the ids in a command shown as text.
- Must not change: "Copy change id" in the right-click menu of a parent id and of a card.
- Must not change: when a peek opens and closes, and that VoiceOver skips the peek beside a graph card.
- Out of scope: the Rust side and the FFI. The app already has the prefix length in all these places.
- Design changes go to the files in the repo only; publishing to claude.ai is Ralph's.

## Verification

| Case / ID | Input / Condition | Expected Observable Output | Check Method |
| --- | --- | --- | --- |
| REQ-01, 03 | A commit with prefix length 3 in the header, each peek, a search hit by commit id, and the Undo Timeline | 3 characters bold, 5 faint, same weight as the change id | Widget test per place, seen failing first where it differs today |
| REQ-02 | Prefix length 9 | 9 characters, all bold | Unit test of the renderer |
| REQ-04 | Prefix length 0 | 8 characters, none bold | Unit test of the renderer |
| REQ-05 | Each of the three peeks | `jj` and `git` lowered after the ids | Widget test, seen failing first |
| REQ-06, 08, 09 | Rest on and click each id, in each of the three peeks | Tooltip with the full id; full id in the clipboard; "Copied" | Widget test, seen failing first |
| REQ-07 | A divergent change | The clipboard holds the full change id and `/n` | Widget test |
| REQ-10 | A clipboard that throws | The full id as selectable text; Esc closes it | Widget test |
| REQ-11 to 14 | The parent peek, by pointer and by keyboard | One button, at the right; Tab order; ↩ and Space copy | Widget test, seen failing first |
| REQ-15 | A cut of a commit id outside the renderer | The test names file and line | The test's own matcher cases |
| REQ-16 | The changed cards and the UI kit in Night and Paper | As in the app, no console error | Render checks and bundle check in the repo |

Verify: in the inspector of a change, the parent peek's two ids look like the header's two ids, and a click on each puts
the full id into the clipboard.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R5
- design — _bmad-output/implementation-artifacts/design_system/components/graph/ChangeId.prompt.md
- design — _bmad-output/implementation-artifacts/design_system/components/overlays/PeekCard.prompt.md
- related — 14.53 (the change id in the app), 14.56 (the change id in the design system)

## Notes

- Decision: 2026-12-16 (Ralph) — make this a story; the parent peek's ids look like the header's and copy on a click, and its "Copy change id" button goes.
- Decision: 2026-12-16 (Ralph) — all three peeks get the look and the click. This replaces the design system's rule "Graph cards and the peek keep click = select" for the peek; a graph card keeps it.
- Decision: 2026-12-16 (Ralph) — the 12-character commit ids stay.
- What is there (read 2026-12-16, not run): five styles of a commit id in the app. `graph_inspector.dart` `_commitIdSpan` (8, prefix in weight 600; a change id has 700), `graph_peek.dart` `_PeekMeta` (8, plain), `graph_search_field.dart` `_ChangeRowMain` (8, plain), `operation_changes_model.dart` `_shortCommit` (8, plain, part of the line's text), `push_sheet.dart` and `graph_toasts.dart` `_shortCommit` (12).
- The prefix length is there: the graph's layout has it per node (`commitIdPrefixLengthOf`), a search hit and the Undo Timeline's names have it in `FoundChange.commitPrefixLen`.
- jj's model: `format_short_commit_id` is `id.shortest(8)`, the same template as a change id's (`cli/src/config/templates.toml` @ v0.48.0); `short_commit_hash` in jj's sentences has 12.
- The copying id is private to the inspector today (`_CopyId`), so the peek cannot use it yet.
- `change_id_guard_test.dart` lets a commit id pass with the marker `change-id-ignore: a commit id`; that excuse goes for the 8-character form (REQ-15).
- The design system lags in the same places: `PeekCard` shows the commit id plain, the UI kit's header gives `ZKCopyId` no prefix for it, and the kit's search makes the typed characters bold instead of the prefix.
- For `project-context.md`, applied by the story loop after the gate: "A commit id in its 8-character form is shown only through the shared renderer in `zanshin_ui`: unique prefix bold, then the rest. A 12-character commit id stands only where jj's own sentence has one, and in the Push window's list of unsigned commits."
