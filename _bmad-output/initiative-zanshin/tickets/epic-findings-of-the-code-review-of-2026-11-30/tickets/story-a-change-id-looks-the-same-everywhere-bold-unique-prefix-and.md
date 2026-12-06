---
id: 53
type: story
title: "A change id looks the same everywhere: bold unique prefix, and /n when divergent or hidden [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R1]
after: []
refined: true
hitl: false
risk: medium
---

# A change id looks the same everywhere: bold unique prefix, and /n when divergent or hidden [fix] [UI]

## Description

*(Added 2026-12-06, Ralph. Design: sync #44 in `design/DESIGN-SYSTEM-SYNC.md`.)*

**Motivation.** jj prints every short change id through one template, `format_short_change_id_with_change_offset` (`cli/src/config/templates.toml` @ v0.48.0): the unique prefix bold, and `/n` after the id of a divergent or hidden commit. Zanshin has about a dozen renderers of its own, and they differ:
- Bold prefix and `/n`: the graph card, the stack card, the peek, the stack popover.
- Bold prefix, no `/n`: the inspector header (`_HeaderIds`, `_CopyIdText`), the card menu's head (`GraphMenuId`), the search (`_ChangeId` in `graph_search_field.dart`), the bookmark and tag rows (`_sub` in `bookmark_row_tile.dart`), toasts (`_changeId` in `graph_toasts.dart`), the Push window (`_idSpans`), the drag ghost (`_ChangeId` in `zs_drag_ghost.dart`), the gap callout (`_NodeRow`).
- Neither: the Undo Timeline's operation view (`summaryOf`), the rows of "Move to…" (`graph_move_sheet.dart`), a parent outside the shown graph (`_AbsentParent`), the gap callout's hidden parent, the same-name tag hint (`RefTagTwin.shortId`).
- The commit id in the change id's place, for a divergent or hidden commit: the inspector's parent link, toasts and shown commands (`graphShortIdOf`, `_OutcomeText.id`).

The bold weight is 600 in some places and 700 in others. Where the unique prefix is unknown, the search, the lists and the toasts make two characters bold, which can be wrong.

**Scope.**
1. One renderer in `zanshin_ui` for a short change id, as a text span and as a widget. It takes the id, its unique prefix length and its offset together. Every place above uses it, VoiceOver labels included.
2. The worker sends the prefix length and the offset wherever it sends a change id that the app shows. Today only the graph topology carries the offset; the search hits (`FoundChange`), the push rows (`PushRef`, `UnsignedCommit`), the bookmark and tag rows and `Change` with its parents do not.
3. An unknown prefix makes nothing bold.
4. A shown command names a divergent or hidden commit as `<change id>/<n>`. Zanshin still runs the verb with the commit id: `/n` moves when the change is edited (`jj describe x/1` makes that commit `x/0`).
5. A check fails when code outside the shared renderer cuts a change id for display.
6. The design system's `ChangeId` gets the offset, and the readme's "Ids." rule says where `/n` shows (sync #44).

**For the refine.** Whether `/n` is bold like the prefix, as jj prints it (proposed: yes). What "Copy change id" copies for a divergent or hidden commit. Which offset a toast names after a verb that moved it. The form of the check in item 5 (a lint of the repo's analyzer plugin or a test). The text of the rule for `project-context.md`.

**Witnesses.**
- A real-worker test on a repository with a divergent change and a hidden commit: each reply of item 2 carries the prefix length and the offset that `jj log` prints. Seen failing before the change.
- Widget tests, one per place, that read the painted id of a divergent change: bold prefix, rest, `/n`. Seen failing before the change for every place that lacks `/n` today.
- A test that a command shown with `/n` runs with the commit id.

**Non-goals.** jj's own messages stay as jj wrote them. The lengths stay: 5 characters on cards, 8 elsewhere, more when the prefix is longer.

**Related:** 14.17, 14.24 (the fixture with a divergent change), 14.48.


## Requirements

The places that differ are reproduced first (C1). "Every place" means every place the Description lists, and any other
place found that shows a change id.

1. **One look** (R1, C3)
   **Given** a divergent or a hidden commit
   **When** any place shows its change id
   **Then** it shows the unique prefix bold, the rest, and `/n` bold, as `jj log` prints them
   **And** the bold weight is the same everywhere
   **And** VoiceOver reads the same id, `/n` included

2. **A change with one visible commit has no `/n`** (R1, C3)
   **Given** a change that is neither divergent nor hidden
   **When** any place shows its change id
   **Then** it shows the bold prefix and the rest, without `/n`

3. **The change id, never the commit id in its place** (R1)
   **Given** a divergent or hidden commit
   **When** the inspector's parent link or a toast names it
   **Then** it shows the change id with `/n`, where today it shows the commit id

4. **The worker sends what the app shows** (R1, C2)
   **Given** a repository with a divergent change and a hidden commit
   **When** the worker replies with a change id the app shows (search hits, push rows, bookmark and tag rows, a change
   and its parents, the operation view)
   **Then** the reply carries the unique prefix length and the offset that `jj log` prints

5. **An unknown prefix makes nothing bold** (R1)
   **Given** a change id whose unique prefix length is not known
   **When** it shows
   **Then** no character is bold

6. **A toast names the change as it is after the verb** (R1, C3)
   **Given** a verb that moved a commit's offset, such as a describe of `x/1`
   **When** its toast shows
   **Then** the toast names the commit with its new offset, `x/0`, as jj prints it after the operation

7. **Shown commands use `/n`, verbs run with the commit id** (R1)
   **Given** a divergent or hidden commit
   **When** a shown command names it
   **Then** the command reads `<change id>/<n>`
   **And** the verb runs with the commit id

8. **Copying a change id gives an id jj accepts** (R1)
   **Given** a divergent or hidden commit
   **When** the user copies its change id (the card menu, the inspector's header, the parent's peek)
   **Then** the clipboard holds the full change id with `/n`
   **And** for any other change it holds the full change id, as today

9. **A check keeps it that way** (R1)
   **Given** Dart code outside the shared renderer that cuts a change id for display
   **When** the app's or `zanshin_ui`'s tests run
   **Then** one fails and names the file and line

10. **The design system follows** (R1)
    **Given** sync #44
    **When** the story lands
    **Then** `ChangeId` takes the offset (`.jsx`, `.d.ts`, `.prompt.md`, `graph.css`, its `_ds_bundle.js` block), and the
    readme's "Ids." rule says where `/n` shows

## Boundaries

- Must not change: jj's own messages, the shown lengths (5 on cards, 8 elsewhere, more when the prefix is longer), and
  how commit ids and operation ids look.
- The check is a test in this repository. The analyzer plugin with the project's lints lives in another repository.
- The rule for `project-context.md` is applied by the story loop after the gate (Notes).

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md

## Notes

- Decided (Ralph, 2026-12-06): a change id is shown the same way everywhere, with the bold prefix and, where jj has one, /n; make a ticket.
- Decision: 2026-12-06 (Ralph) — copying the change id of a divergent or hidden commit copies the full id with /n. Criteria 1–10 approved.
- Applied by the story loop after the gate, in `project-context.md`; the story run does not edit that file: "A change id is shown only through the shared renderer in `zanshin_ui`: unique prefix bold, then the rest, then `/n` bold when the commit is divergent or hidden. Never cut a change id for display anywhere else. `/n` moves when a change is edited, so a verb runs with the commit id."
