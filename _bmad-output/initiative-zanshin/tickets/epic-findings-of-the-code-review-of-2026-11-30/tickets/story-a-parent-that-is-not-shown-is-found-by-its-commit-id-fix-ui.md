---
id: 48
type: story
title: "A parent that is not shown is found by its commit id [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R17]
after: []
refined: true
hitl: false
risk: medium
---

# A parent that is not shown is found by its commit id [fix] [UI]

## Description

*(Added 2026-12-06, Ralph — deferred by Story 14.17's follow-up review.)*

**Motivation.** `graphShownParentOf` (`app/lib/src/features/graph/graph_layout.dart:417`) falls back to the parent's change id when no direct edge matches. A hidden parent whose change has a shown successor (keyed by its change id) then links that successor in the inspector's meta line, and the gap callout leaves it out. The parent's commit id is not on `Change`, so the exact lookup needs it.

**Scope.**
1. `Change` carries its parents' commit ids, from `zanshin-jj` through the FFI and the Dart bridge, read fresh with every read as `Bookmark.target_commit_id` is (Story 14.17).
2. `graphShownParentOf`, the inspector's meta line and the gap callout find a parent by its commit id; a parent whose commit is not shown is hidden, even when another commit of its change is shown.

**Witnesses.**
- A widget test with a hidden parent whose change has a shown successor: the meta line does not link the successor, and the gap callout lists the parent as hidden. Seen failing before the change.

**Related:** 14.17.


## Requirements

The finding is reproduced first (C1): the widget witness of criterion 2 runs against today's code and fails. The
witnesses use fixtures whose change ids and commit ids differ (T12).

1. **`Change` carries its parents' commit ids** (R17)
   **Given** a real repository with a merge commit of two parents
   **When** the worker reads the change, in the log and in `show`
   **Then** the change lists each parent's commit id, in the order of its parent change ids
   **And** after a parent is rewritten (`describe`), the next read gives the parent's new commit id
   **And** the witness runs against a real worker, not a stand-in (C2)

2. **The meta line does not link another commit of a hidden parent's change** (R17)
   **Given** a shown change whose parent commit is not shown, while another commit of that parent's change is shown
   **When** the inspector shows the change
   **Then** the meta line shows the parent as absent: its short change id, muted, with the "not in the shown graph"
   tooltip
   **And** the meta line does not link the shown commit of the parent's change

3. **The gap callout lists that parent as hidden** (R17)
   **Given** the layout of criterion 2, the change's Missing edge open in the gap callout
   **When** the callout reads the hidden parents
   **Then** it lists the parent's change id with "parent, not in revset"

4. **Two parents from one divergent change are told apart** (R17)
   **Given** a merge whose two parents are commits of one divergent change, one shown and one hidden
   **When** the inspector shows the merge and its gap callout opens
   **Then** the meta line links the shown parent to its card
   **And** shows the hidden parent as absent
   **And** the callout lists only the hidden parent

5. **Shown parents still link** (R17)
   **Given** a change whose parents the graph shows as cards, by a direct edge or keyed by their commit id
   (divergent)
   **When** the inspector shows the change
   **Then** each parent links to its own card, as today
   **And** without a `show` entry (the stale state) the meta line lists the layout's direct parents, as today

## Boundaries

- Must not change: what the meta line and the callout display for a parent (its change id, short and prefixed as
  today); only how the parent is found.
- Must not change: `Change.parents` stays the parents' change ids; the commit ids are a field beside it.
- Not in this story: other places that look a parent up by its change id; the review found none besides these three.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md
- research — _bmad-output/initiative-zanshin/research/technical-code-review-2026-11-30.md, §12 (T12, fixtures with equal ids)
- related — Story 14.17's plan (`Bookmark.target_commit_id`, read fresh with every read)

## Notes

- Decided (Ralph, 2026-12-06): make a ticket; the fix adds the parents' commit ids to `Change`.
- The `shortcut:` comment on `graphShownParentOf` (two parents from one divergent change) is the case of criterion 4;
  it goes with the fix.
- The FFI schema changes: `cargo make codegen` and the generated files are part of the story.
