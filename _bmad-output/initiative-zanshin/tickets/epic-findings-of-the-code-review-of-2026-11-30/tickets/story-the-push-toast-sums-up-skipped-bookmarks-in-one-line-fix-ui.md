---
id: 100
type: story
title: "The push toast sums up skipped bookmarks in one line [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R19]
after: []
refined: true
hitl: false
risk: low
---

# The push toast sums up skipped bookmarks in one line [fix] [UI]

## Description

*(Added 2026-12-13, Ralph — seen in the app check after Stories 14.92 to 14.97.)*

A push warns once for every bookmark it skips, as jj does, and the toast joins all these warnings, up to 12 lines. With
30 bookmarks that are not on the remote yet, pushing `main` gave a toast that covered the lower part of the graph, at
every push. From three refs skipped for the same reason, the toast now says it once with their number.

## Requirements

1. **R19 — Summed up from three:** WHEN a push skips three or more refs of one kind for the same reason on the same
   remote, the toast shall show one clause with their number instead of jj's warnings about them.
2. **R19 — The wording:** The clause shall read as the table below says, with "tags" instead of "bookmarks" for tags.
3. **R19 — One or two:** WHEN a push skips one or two refs for the same reason, the toast shall show jj's own text, as
   today.
4. **R19 — Several groups:** WHEN refs are skipped for several reasons, on several remotes or of both kinds, each group
   shall follow requirements 1 to 3 by itself.
5. **R19 — The bell keeps all:** The message in the bell's list shall show every warning of jj's, as today.
6. **R19 — Other warnings:** WHILE a push has warnings that are not about a skipped ref, the toast shall show them in
   jj's own text, as today.
7. **R19 — VoiceOver:** VoiceOver shall read the toast's summed-up text.
8. **R19 — Design system:** `Toast.prompt.md` shall say when a toast sums warnings up.

| Reason | Clause for 30 bookmarks on `origin` |
| --- | --- |
| New on the remote | Refusing to create 30 new remote bookmarks on origin |
| Not tracked there | 30 non-tracking remote bookmarks exist on origin |
| Conflicted here | 30 bookmarks are conflicted |
| Conflicted on the remote | 30 bookmarks are conflicted on origin |
| Deleted here | Refusing to push 30 deleted bookmarks |

## Invariants & Boundaries

- "Conflicted here" and "Deleted here" name no remote, as jj's texts do not: a ref skipped on several remotes counts
  once there.
- Must not change: what the push does; the toast's tone, its Undo and its 12-line limit; what the Push window shows; the
  toasts of other verbs.
- The reason comes from the push result's refusal kind, not from jj's text.

## Verification

| Requirement | Condition | Expected | Check |
| --- | --- | --- | --- |
| 1, 5 | Three refs skipped for the same reason | One clause in the toast; jj's three lines in the bell's list | Widget test, seen failing before the change |
| 2 | Each reason, for bookmarks and for tags | The table's wording | Tests, one per row |
| 3 | Two refs skipped | jj's own text | Widget test |
| 4 | Three new bookmarks on `origin`, three on `upstream`, one conflicted | Two clauses and one text of jj's | Widget test |
| 6 | Three skipped refs and a commit without a description | The clause and jj's text about the commit | Widget test |
| 1 | A push that skips three new bookmarks | The summed-up toast | Test over a real worker, seen failing before the change |

Verify: In a project with three or more bookmarks that are not on the remote yet, push main: the toast says in one line
how many were not pushed, and the bell's list names each.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R19, C2
- design — _bmad-output/implementation-artifacts/design_system/components/overlays/Toast.prompt.md
- related — 14.51, 14.54, 14.70

## Notes

- Decision: 2026-12-13 — a ticket from Claude's proposal: sum up from three with the same reason; the bell's list keeps
  all lines (Ralph).
- Decision: 2026-12-13 — the wording stays close to jj's words, not a short reason after a colon (Ralph).
- What is there: `SyncModel._pushedEntry` in app/lib/src/features/sync/sync_model.dart joins the warnings with
  `toastWithWarnings`; `PushRef.refusal` carries the reason as a `PushRefusalKind`, so no text of jj's needs parsing;
  `ShellToastEntry.listText` gives the bell's list a text of its own. jj's texts: cli/src/commands/git/push.rs at v0.48.0,
  `classify_bookmark_update` and `classify_tag_update`.
