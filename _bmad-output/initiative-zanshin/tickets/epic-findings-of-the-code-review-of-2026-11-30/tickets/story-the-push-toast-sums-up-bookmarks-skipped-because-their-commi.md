---
id: 103
type: story
title: "The push toast sums up bookmarks skipped because their commits are not ready [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R19]
after: [100]
refined: true
hitl: false
risk: low
---

# The push toast sums up bookmarks skipped because their commits are not ready [fix] [UI]

## Description

*(Added 2026-12-13, Ralph — deferred by Story 14.100.)*

Since Story 14.100 the push toast sums up bookmarks that are skipped for the same reason on the same remote. Bookmarks
skipped because a commit is not ready are left out of that, so a push that skips many of them still fills the toast with
up to 12 lines. From three such refs on, the toast now says it once with their number.

## Requirements

1. **R19 — Summed up from three:** WHEN a push skips three or more refs of one kind whose commits have exactly the same
   reasons, the toast shall show one clause with their number instead of jj's warnings about them.
2. **R19 — The wording:** The clause shall read "Won't push 30 bookmarks with a commit that ‹reasons›", with "tags"
   instead of "bookmarks" for tags and the reasons from the table below.
3. **R19 — Several reasons:** WHEN a commit has several reasons, the clause shall name them all in jj's order, joined
   with "and", as jj does.
4. **R19 — One or two:** WHEN a push skips one or two refs with the same reasons, the toast shall show jj's own text, as
   today.
5. **R19 — Each group by itself:** WHEN refs are skipped with different reasons or of both kinds, each group shall follow
   requirements 1 to 4 by itself.
6. **R19 — Counted once:** A ref skipped on several remotes shall count once.
7. **R19 — The bell keeps all:** The message in the bell's list shall show every warning of jj's, as today.
8. **R19 — VoiceOver:** VoiceOver shall read the toast's summed-up text.
9. **R19 — Design system:** `Toast.prompt.md` shall say when a toast sums these refs up.

| Reason | Clause for 30 bookmarks |
| --- | --- |
| No description | Won't push 30 bookmarks with a commit that has no description |
| No author or committer | Won't push 30 bookmarks with a commit that has no author and/or committer set |
| Conflicts | Won't push 30 bookmarks with a commit that has conflicts |
| Private | Won't push 30 bookmarks with a commit that is private |
| No description, and conflicts | Won't push 30 bookmarks with a commit that has no description and has conflicts |

## Invariants & Boundaries

- Must not change: what the push does; the clauses of Story 14.100; what the Push window shows; the toasts of other
  verbs; the toast's tone, its Undo and its 12-line limit.
- The reasons come from the push result's reason kinds, not from jj's text.

## Verification

| Requirement | Condition | Expected | Check |
| --- | --- | --- | --- |
| 1, 7 | Three bookmarks on commits without a description | One clause in the toast; jj's three lines in the bell's list | Widget test, seen failing before the change |
| 2, 3 | Each row of the table, for bookmarks and for tags | The table's wording | Tests, one per row |
| 4 | Two such bookmarks | jj's own text | Widget test |
| 5 | Three without a description, three with conflicts, one with both | Two clauses and one text of jj's | Widget test |
| 5 | Three without a description and three new on the remote | This story's clause and the one of Story 14.100 | Widget test |
| 6 | Three bookmarks skipped on two remotes | One clause with the number 3 | Widget test |
| 1 | A push that skips three bookmarks on commits without a description | The summed-up toast | Test over a real worker, seen failing before the change |

Verify: Push main in a project where three or more other bookmarks in the pushed range have commits without a
description: the toast sums them up, and the bell's list names each.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R19, C2
- design — _bmad-output/implementation-artifacts/design_system/components/overlays/Toast.prompt.md
- related — 14.100, 14.51

## Notes

- Decision: 2026-12-13 — make a ticket from this deferral (Ralph).
- Decision: 2026-12-13 — the wording "with a commit that …", with jj's words for the reason. It also holds when all
  bookmarks stand on the same commit that is not ready (Ralph).
- Decision: 2026-12-13 — refs with exactly the same reasons form a group; each ref counts once (Ralph).
- What is there: `_summedUpWarnings` in app/lib/src/features/sync/sync_model.dart groups by `PushRef.refusal`. These refs
  have a `rejection` (`PushCommitRejection.reasonKinds`) and no `refusal`, and the bridge gives one
  `jj.push_commit_skipped` warning per ref. jj's fourth reason, "is private", is treated like the other three.
- Evidence: Story 14.100's plan, deferred.
