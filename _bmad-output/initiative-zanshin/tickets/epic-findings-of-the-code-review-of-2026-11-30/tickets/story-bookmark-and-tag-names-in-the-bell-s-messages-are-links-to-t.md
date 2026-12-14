---
id: 107
type: story
title: "Bookmark and tag names in the bell's messages are links to their commit [feature] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R19]
after: [70, 72]
refined: true
hitl: false
risk: low
---

# Bookmark and tag names in the bell's messages are links to their commit [feature] [UI]

## Description

*(Added 2026-12-14, Ralph.)*

The bell's messages name bookmarks and tags: the lines after a Fetch or a Reload, and messages such as "Moved main to …"
or "Pushed main to origin". Whoever wants to see that commit has to look the name up in the Bookmarks or Tags panel. From
now on the name itself leads there.

A **ref** here is a bookmark or a tag, local (`main`) or on a remote (`main@origin`).

## Requirements

1. **R19 — Link:** The bell's pinned list and its callout shall show the name of a ref as a link.
2. **R19 — Which messages:** This shall hold for a Fetch, a Reload, a Push, an opened project's untracked bookmarks and
   the app's own bookmark and tag actions.
3. **R19 — Only the name:** In a line such as `bookmark: main@origin [updated] tracked`, only `main@origin` shall be the
   link.
4. **R19 — Click:** WHEN the user clicks a link, the graph shall do what a click on the ref's row in the Bookmarks or Tags
   panel does.
5. **R19 — Beyond the view:** IF the commit is not in the shown graph, THEN the click shall switch to `all()`, as the
   panel's row does.
6. **R19 — Points now:** The link shall go to the commit the ref points at when the user clicks.
7. **R19 — Reload:** WHEN a Reload found a ref changed on the remote, the link shall go to the commit this repository
   knows for it.
8. **R19 — No commit:** WHILE a ref has no commit in the repository, the list shall show its name as plain text.
9. **R19 — Row disabled:** WHILE the ref's row in the panel is disabled, the list shall show the name as plain text.
10. **R19 — Project closed:** WHEN the project is closed, the names in its messages shall be plain text.
11. **R19 — Look:** The link shall look like the parent's change id in the inspector: a dotted underline at rest, a solid
    accent underline while hovered or focused, the pointing hand.
12. **R19 — Text stays:** The link shall keep the colour, the size and the weight of the text around it.
13. **R19 — Keyboard:** In the pinned list each shown link shall be a Tab stop that Space and ↩ activate.
14. **R19 — VoiceOver:** VoiceOver shall read a link as a button with the ref's name.
15. **R19 — Design system:** `Notifications.prompt.md` shall describe 1–14.

## Invariants & Boundaries

- Must not change: the wording and the folding of the messages (the first name when folded, at most 20 names unfolded);
  the sideways scrolling of the names; VoiceOver reads every line whole; the callout stays out of the Tab order.
- A bookmark and a tag can have the same name; the link goes to the kind the message is about.
- Non-goals: the toasts; names inside jj's own warnings and errors and inside a shown command, which are free text; links
  for change ids.

## Verification

A witness is a test seen failing before the change.

| Requirement | Condition | Expected | Check |
| --- | --- | --- | --- |
| 1–4 | A Fetch changed a bookmark and a tag; click each name | The graph selects the ref's commit | Widget test, witness |
| 2 | "Moved main to …", "Pushed main to origin" | The name is a link and selects the commit | Widget test, witness |
| 4 | A bookmark and a tag of the same name on two commits | Each link goes to its own commit | Widget test |
| 5 | The commit is outside the shown revset | The graph shows `all()` and selects it | Widget test |
| 6 | The bookmark moved after the message came | The click selects the new commit | Widget test |
| 7 | A Reload reports `main@origin [updated]` | The click selects the commit `main@origin` has here | Widget test |
| 8 | A deleted ref; a ref a Reload saw as new | Plain text, no button for VoiceOver | Widget test |
| 9, 10 | The graph's load failed; the project was closed | Plain text | Widget test |
| 11, 12 | At rest, hovered, focused | The underline changes, the text does not | Widget test; looked at in the running app |
| 13, 14 | Tab through an unfolded message | One stop per name, ↩ activates, the name is the label | Widget test |

Verify: After a Fetch that moved a bookmark, a click on its name in the bell's list selects the bookmark's commit in the
graph; a deleted bookmark's name is no link.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R19, C2
- design — _bmad-output/implementation-artifacts/design_system/components/overlays/Notifications.prompt.md, "Names"
- related — 14.70, 14.72

## Notes

- Decision: 2026-12-14 — the look of the parent's change id (Ralph). He remembered it as plain at rest; the code draws a
  faint dotted underline there, so the link can be told before the hover.
- Decision: 2026-12-14 — after a Reload the link goes to the commit the ref has here, as the panel's row does (Ralph).
- Decision: 2026-12-14 — each name is a Tab stop of its own; folded it is one per message (Ralph).
- What is there: `ListModel.pick` in app/lib/src/features/bookmarks/list_model.dart is the click on a panel's row, and
  `pickBlocked` says when it is disabled; `_ParentLinkId` in app/lib/src/features/graph/graph_inspector.dart has the look;
  `_NamesText` in app/lib/src/features/notifications/notifications_rail_item.dart draws the names. `_refLines` in
  app/lib/src/features/sync/sync_model.dart joins kind, name and status to one string, so a name must reach the list as a
  ref. `_OutcomeText.names` in app/lib/src/features/graph/graph_toasts.dart fills the names of the app's own actions.
- Evidence: read in the code, nothing built.
