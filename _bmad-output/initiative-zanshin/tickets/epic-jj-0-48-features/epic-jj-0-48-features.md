---
type: epic
title: "Zanshin offers what jj 0.48 added where a GUI has a place for it"
parent: initiative-zanshin
covers: []
sources:
  - ../jj/CHANGELOG.md (v0.48.0)
companions: []
after: []
refined: false
risk: medium
---

# jj 0.48 features

## Description

jj 0.48.0 added features that Story 14.46 (the move to 0.48.0) listed for Ralph and did not build. Ralph picked
three on 2026-12-06: `git.confirm-before-push`, interdiff over revsets of several revisions per side, and graph
lines coloured per lane through `graph line0`..`line11` in `[colors]`, editable in Settings.

## Outcome

Ralph gets jj 0.48's push confirmation setting, interdiff over revsets and coloured graph lines in Zanshin, with the
same behaviour as the jj CLI at the pinned tag.

## Done when

- A push without the Push sheet honours `git.confirm-before-push`, and Settings edits it (15.1).
- `zanshin-jj`'s interdiff takes a revset per side, and the parity oracle matches the stock CLI (15.2).
- The graph paints its lanes in the colours of `graph line0`..`line11`, as the design round settled (15.3), and
  Settings edits those colours (15.4).
- `cargo make test` is green.

## Boundaries

- Non-goal: the other 0.48 features of Story 14.46's list: `jj run --keep-changes`, the template additions, gerrit
  upload, and the two status lines only the terminal CLI prints.
- Non-goal: a screen that picks several revisions per side for interdiff (15.2 is backend only).

## References

- parent — _bmad-output/initiative-zanshin/initiative-zanshin.md
- origin — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-jj-moves-to-0-48-0-chore-plan.md (`deferred:`)
- jj — ../jj at tag v0.48.0: CHANGELOG.md

## Notes

- Decision: 2026-12-06 (Ralph) — one epic for the three 0.48 features, grouped by jj release, not one epic per
  capability.
- Decision: 2026-12-06 (Ralph) — the graph line colours are two stories: 15.3 the design round and the painting,
  15.4 the Settings page, after 15.3.
- Decision: 2026-12-06 (Ralph) — `git.confirm-before-push`: the Push sheet counts as the confirmation; a push
  without it ("Delete and push the deletion") asks first as the setting says; Settings shows and edits it.
- Decision: 2026-12-06 (Ralph) — interdiff over revsets: backend now, a screen later.
- Decision: 2026-12-06 — build order 15.1, 15.2, 15.3, 15.4: the two small stories first, the colours last because
  their design round needs Ralph.
