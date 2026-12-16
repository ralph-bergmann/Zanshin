---
id: 123
type: story
title: "The Push window says \"new on origin\" and \"delete on origin\" instead of \"add to\" and \"delete from\" a commit [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R18]
after: []
refined: true
hitl: false
risk: low
---

# The Push window says "new on origin" and "delete on origin" instead of "add to" and "delete from" a commit [UI]

## Description

*(Added 2026-12-16, Ralph — from a look at the Push window after Story 14.118.)*

The line under a bookmark or tag is jj's own text: "move forward from A to B", "add to A", "delete from A". A and B are
commits, not the remote. "add to" and "delete from" read as if something were added to a commit or deleted from it, and
the line does not name the remote.

After this story a new ref reads "new on origin, at A" and a deleted one "delete on origin, was at A". The moves keep jj's
words. The line also stands there before the dry run answers, as far as the bookmark list tells it: new, delete, and for a
tracked bookmark the direction of the move. A stands for the change id and the commit id, as today.

## Requirements

All of them belong to R18 (Push sheet).

**The words**

- **REQ-01 — New:** WHEN the push creates a ref on the remote `origin`, its line shall read "new on origin, at A".
- **REQ-02 — Deleted:** WHEN the push deletes a ref on the remote `origin`, its line shall read "delete on origin, was at A".
- **REQ-03 — Moved:** WHEN the push moves a ref, its line shall read "move forward", "move backward" or "move sideways", then "from A to B".
- **REQ-04 — Several remotes:** WHILE several remotes are chosen, the line shall name its remote once, at its start: "origin", then "new, at A" or "delete, was at A".
- **REQ-05 — After the push:** WHEN the push has ended, the line shall keep these words beside its result.
- **REQ-06 — VoiceOver:** VoiceOver shall read the line in the same words.

**Before the dry run answers**

- **REQ-07 — New and deleted:** An early row shall show the text of REQ-01 or REQ-02 for a ref that the remote lacks or that is deleted here.
- **REQ-08 — Known direction:** An early row shall show the whole text of REQ-03 for a tracked bookmark that differs from its remote.
- **REQ-09 — Open direction:** WHERE the bookmark list gives no direction, the early row shall show "move", a place for the direction, and "from A to B".
- **REQ-10 — That place:** The place for the direction shall be empty for 300 ms after the opening, then show the Skeleton.
- **REQ-11 — Conflict:** IF a ref is conflicted, THEN its early row shall name no kind.
- **REQ-12 — Ids stay:** WHEN the dry run confirms the text of an early row, its ids shall stay where they are.
- **REQ-13 — The dry run counts:** IF the dry run names another kind than the early row, THEN the line shall show the dry run's.

**Design system**

- **REQ-14 — Design system:** The design system's files shall show and describe the line as REQ-01 to REQ-13 do.

## Invariants & Boundaries

- Must not change: the command, and what jj reports through the bridge.
- Must not change: the colour of each kind, and the results beside the line ("pushed", "moved on origin", "rejected", "not reached").
- Must not change: toasts and messages outside the Push window.
- Out of scope: "forward by n commits", an open idea in jj's own code; new data from jj for the direction of a tag.
- Design changes go to the files in the repo only; publishing to claude.ai is Ralph's.

## Verification

| Case / ID | Input / Condition | Expected Observable Output | Check Method |
| --- | --- | --- | --- |
| REQ-01 to 03 | A new, a deleted and a moved bookmark and a new tag, one remote | The texts above, with both ids | Widget test, seen failing first |
| REQ-04 | The same with two remotes | Each line names its remote once | Widget test, seen failing first |
| REQ-05 | A finished push with "pushed" and "rejected" | The same words beside the result | Widget test, seen failing first |
| REQ-06 | The semantics of the rows | The same words | Widget test |
| REQ-07, 08, 12 | Dry runs that do not answer, then answer the same | The whole text from the first frame; the ids have the same left edge afterwards | Widget test, seen failing first |
| REQ-08 | A repository with tracked bookmarks moved forward, backward and sideways | The early direction equals the dry run's | Test against a real worker |
| REQ-09, 10 | A moved tag and an untracked bookmark of the same name, at 299 ms and 300 ms | An empty place, then the Skeleton, after "move" | Widget test |
| REQ-11 | A conflicted bookmark | No kind in its early row | Widget test |
| REQ-13 | A dry run that names another direction | The dry run's text | Widget test |
| REQ-14 | The changed cards and the UI kit in Night and Paper | As in the app, no console error | Render checks and bundle check in the repo |

Verify: the parity oracle still compares jj's own text.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R18
- related — 14.118 (the early rows), 14.122 (the ticks with the first dry run)
- design — _bmad-output/implementation-artifacts/design_system/components/push/PushDialog.prompt.md

## Notes

- Decision: 2026-12-16 (Ralph) — the window leaves jj's words for a new and a deleted ref on purpose; the moves keep them.
- Decision: 2026-12-16 (Ralph) — the text shows at once, for the moves as well: "from A to B" already says that the ref moves. This replaces the part of 14.118's REQ-12 that an early row shows no kind.
- The direction comes from data the window already reads: `jj bookmark list` counts, for a tracked bookmark, the commits only the remote has (`ahead`) and those only the local one has (`behind`). Only `behind` above zero is forward, only `ahead` above zero is backward, both is sideways. This is the same test as jj's own ("the new commit descends from the old one", `crates/zanshin-jj/src/push.rs`), and a count of zero is exact.
- `jj tag list` has no such counts, and an untracked bookmark has none either: REQ-09 covers both.
- Code: `_RemoteLine` with `_actionSpans` and `_EarlyLine` (`app/lib/src/features/sync/push_sheet.dart`), `pushEarlyRows` (`push_early_rows.dart`). `_RemoteLine` is the only place in the app that shows `PushRef.action`. `PushRef.actionKind` already tells the kind; `action` stays in the bridge as jj's text.
- The new words are the app's own, so they belong in the app's texts (l10n), unlike jj's words.
- The design system's `PushDialog` draws the line differently ("new", "A → B", "deleted") while its prompt quotes jj's text. Both follow.
