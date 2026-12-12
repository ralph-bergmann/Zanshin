---
id: 97
type: story
title: "Small leftovers of Stories 14.79 to 14.85: hidden drafts, Reload's stop, clone warnings, a stale note, key docs [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R3, R5, R15]
after: [79, 81, 82, 84, 85, 94]
refined: true
hitl: false
risk: low
---

# Small leftovers of Stories 14.79 to 14.85: hidden drafts, Reload's stop, clone warnings, a stale note, key docs [fix] [UI]

## Description

*(Added 2026-12-12, Ralph — low-severity deferrals of Stories 14.79, 14.81, 14.82, 14.84 and 14.85 in one ticket.)*

Five small faults that the runs of these stories noticed and left. They are fixed together.

## Requirements

1. **R3, R5 — Reproduced first (epic C1):** The plan shall record for each of items A to D whether it reproduces; one
   that does not gets its reason and no fix.

**A. A kept description the inspector cannot show** (14.84)

2. **R5 — Immutable, no dot:** WHILE a change is immutable, its kept description shall set no edited dot.
3. **R5 — Immutable, no question:** WHILE a change is immutable, its kept description shall not count in the question
   about unsaved descriptions.
4. **R5 — Mutable again:** WHEN such a change becomes mutable again while the project is open, the inspector shall show
   the kept description, which then counts again.
5. **R5 — Divergence ended:** WHEN a divergent change is no longer divergent, the inspector shall show the description
   kept for one of its commits under the change.
6. **R5 — Rewritten while divergent:** WHEN a commit of a divergent change gets a new commit id, the inspector shall
   show its kept description under the new commit.
7. **R5 — No clear successor:** IF the app cannot tell which commit followed, THEN the kept description shall move to a
   mutable commit of the same change that the graph shows.
8. **R5 — No text overwritten:** IF the target already has a kept description of its own, THEN both texts shall stay
   kept and count.

**B. Reload's stop** (14.79)

9. **R3 — Offered behind a check:** WHILE a push waits behind the remote check, Reload shall offer "Stop checking the
   remotes", as it does for the Push window's dry runs.

**C. jj's warnings about a project that only joins the list** (14.81)

10. **R3 — Warnings shown:** WHEN a clone, creation or conversion ends and its project only joins the list, the Projects
    window shall show jj's warnings about it.

**D. A stale failure note** (14.82)

11. **R3 — The note goes:** WHEN the leave sheet's Retry starts a failed clone, creation or conversion again, the
    Projects window shall remove the note of that failure.
12. **R3 — A new failure:** IF the retried work fails too, THEN the Projects window shall show the new failure's note.

**E. Docs of the keys** (14.85)

13. **R15 — ↩ and the default button:** The doc of `ZsSelect` and `Link.prompt.md` shall say that ↩ runs the default
    button inside a sheet, dialog or form that has one.
14. **R15 — ⌘↩:** The two comments on ⌘↩ in the default-button code shall name the inspector's forms beside the sheet.

## Invariants & Boundaries

- Must not change: a description of an abandoned change is dropped, one of a change that is only out of view stays
  (Story 14.84); which notes other actions take away; the wording of jj's warnings.
- Non-goal: showing a kept description read-only on an immutable change; keeping descriptions across app starts.

## Verification

| Item | Condition | Expected | Check |
| --- | --- | --- | --- |
| A, immutable | Type a description; the change becomes immutable, then mutable again | Dot and question go, then come back with the text | Test against a real worker, seen failing before the change |
| A, divergent | Type a description on a divergent commit; it is rewritten, or the divergence ends | The text shows under the new id or the change | Test against a real worker, seen failing before the change |
| B | A real push waits behind a held remote check | Reload offers the stop | Widget test, seen failing before the change |
| C | A clone with warnings ends behind an offer | The warnings show, the project is listed | Widget test, seen failing before the change |
| D | A failed creation, then Retry in the leave sheet | The note is gone while it runs | Widget test, seen failing before the change |
| E | The four places | They name the rule | Read them; the plan says that E changes no behaviour |

Verify: Type a description, push the change to an immutable bookmark: the edited dot goes, and closing the project asks
nothing.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R3, R5, R15, C1–C2
- design — _bmad-output/implementation-artifacts/design_system/components/controls/Link.prompt.md
- related — 14.79, 14.81, 14.82, 14.84, 14.85, 14.94

## Notes

- Decision: 2026-12-12 — a kept description of a change that became immutable is kept quietly: no dot, no question,
  back when the change is mutable again; closing the project then drops it without a question (Ralph).
- Decision: 2026-12-12 — a kept description of a divergent commit follows the commit, so no text that could still be
  saved is hidden (Claude's proposal, approved by Ralph with the criteria).
- Item C also covers creations and conversions, because Story 14.94 lets them only join the list too; so 14.94 comes
  first.
- Evidence for item A: Story 14.84's plan, deferred (`_drafts` and `_composerDrafts` in graph_inspector.dart are kept by
  the card's key). Read in the code, not reproduced.
- Evidence for item B: plan-14-79-closing-run.md, deferred; reproduced with a temporary widget test. The place is
  app/lib/src/features/sync/sync_model.dart, which counts the dry runs already.
- Evidence for item C: plan-14-81-closing-run.md, deferred; `ProjectSession._clone` returns `ProjectAdded`, which
  carries neither the warnings nor the trackable remote bookmarks. Read in the code, not reproduced.
- Evidence for item D: plan-14-82-closing-run.md, deferred; `_createAgain` in
  app/lib/src/features/projects/projects_window.dart. Read in the code, not reproduced.
- Evidence for item E: plan-14-85-closing-run.md, deferred, with the four places: `ZsSelect`, `Link.prompt.md`,
  `zs_default_button_scope.dart`, `zs_control_core.dart`.
