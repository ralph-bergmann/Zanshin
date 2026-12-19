Hover card that opens beside a change after a 450ms rest — enough to decide without opening the inspector.

~~~jsx
<PeekCard id="plkmnvxo" commit="3c4d5e6f" commitPrefix={3} subject="feat(onboarding): swipe gestures + haptic feedback"
  description="Pages can now be swiped; each page change triggers a light haptic." author="Ralph Stein" date="3h"
  files={{ a: 1, m: 3, d: 0 }} added={142} removed={18}
  hint="Click: select · Double-click: jj edit"/>
~~~

- 340px on the one menu material (`--fl-sheen` over `--fl-bg-solid`, 1px `--fl-border`, radius 13, `--shadow-menu`); flips left near the right edge; opens after `--delay-peek` (450ms; a stack's list after `--delay-stack-list`, 380ms).
- **Both ids copy themselves** (`CopyId`): the change id with `jj` after it, the commit id with `git`. A click puts the full id into the clipboard; the pointer can move from the card onto the peek to reach them. Pass the change id's `prefix` (length of the unique prefix) and, when the change is divergent or hidden, its `offset` (`/n`), and the commit id's `commitPrefix`.
- The hint line teaches the gestures in the client's exact wording; @ uses "Working copy (@) · Click: select"; an immutable change leaves out "Double-click: jj edit".
- **Immutable** (`immutable`, `immutableWhy`): an eyebrow above the subject — `HatchSwatch` + **IMMUTABLE** in the caps label style (`--type-caps`, `--text-muted`), then the reason in 11.5 `--text-dim` ("below trunk() · main"). The reason drops to its own line as a whole when it doesn't fit, and ellipsizes beyond that (its `title` keeps it whole). Not for root().
- **Parent peek** (sync #37): the inspector's parent id is a link (`ChangeId link`); resting on it opens this card for the parent, right-aligned to the id so it grows leftwards over the graph, below the id (above when there is no room). No `files`, no `hint`: `descLines={2}`, `distance` ("3 days earlier · 17 changes between them in the graph" — the cards the graph shows between child and parent; "right below" for none) and `action` = one `Button size="sm"` at the right end: **Select parent** (`parent`). Stays open while the pointer is on the id or the card, closes 150 ms after it leaves. A click on the parent id selects the parent; its change id is copied with a click on it in this card or from the parent id's menu. A parent the revset hides gets no card — only the tooltip "Parent … is not in the shown graph". Merge: each parent id its own card.

  ~~~jsx
  <PeekCard id="ptvqkmrs" commit="c81d04aa" commitPrefix={2} subject="feat(onboarding): swipe gestures + haptic feedback"
    description={"Pages can now be swiped; each page change triggers a light haptic.\nThe dots below follow the swipe."} descLines={2}
    author="Ralph Stein" date="Nov 24, 16:52" immutable immutableWhy="below trunk() · main"
    distance="3 days earlier · 17 changes between them in the graph"
    action={<Button size="sm" icon="parent">Select parent</Button>}/>
  ~~~
- Never opens while dragging, scrolling, or while a menu is up.
- Keyboard · VoiceOver · Reduce motion: hover-only (after `--delay-peek`); keyboard users get the same facts in the inspector · not announced · fades in. The parent peek also opens when the parent link takes focus (same delay); Tab moves on to its change id, its commit id and Select parent, Enter or Space on one of its ids copies it and the peek stays; Enter on the parent link selects, the context-menu key, ⇧F10 or VoiceOver's "Show menu" opens its menu and closes the peek, Esc closes; the link reads "Parent ptvqkmrs, feat(onboarding)…, press to select it".
