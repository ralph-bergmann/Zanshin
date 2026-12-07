Hover card that opens beside a change after a 450ms rest — enough to decide without opening the inspector.

~~~jsx
<PeekCard id="plkmnvxo" commit="3c4d5e6f" subject="feat(onboarding): swipe gestures + haptic feedback"
  description="Pages can now be swiped; each page change triggers a light haptic." author="Ralph Stein" date="3h"
  files={{ a: 1, m: 3, d: 0 }} added={142} removed={18}
  hint="Click: details · Double-click: jj edit · Drag: onto another change · Right-click: actions"/>
~~~

- 340px on the one menu material (`--fl-sheen` over `--fl-bg-solid`, 1px `--fl-border`, radius 13, `--shadow-menu`); flips left near the right edge; opens after `--delay-peek` (450ms; a stack's list after `--delay-stack-list`, 380ms).
- The id is drawn by `ChangeId`: pass its `prefix` (length of the unique prefix) and, when the change is divergent or hidden, its `offset` (`/n`).
- The hint line teaches the gestures in the client's exact wording; @ uses "Working copy (@) · Click for details"; an immutable change leaves out "Double-click: jj edit".
- **Immutable** (`immutable`, `immutableWhy`): an eyebrow above the subject — `HatchSwatch` + **IMMUTABLE** in the caps label style (`--type-caps`, `--text-muted`), then the reason in 11.5 `--text-dim` ("below trunk() · main"). The reason drops to its own line as a whole when it doesn't fit, and ellipsizes beyond that (its `title` keeps it whole). Not for root().
- **Parent peek** (sync #37): the inspector's parent id is a link (`ChangeId link`); resting on it opens this card for the parent, right-aligned to the id so it grows leftwards over the graph, below the id (above when there is no room). No `files`, no `hint`: `descLines={2}`, `distance` ("3 days earlier · 17 changes between them in the graph" — the cards the graph shows between child and parent; "right below" for none) and `actions` = two `Button size="sm"`: **Copy change id** (`copy`; "Copied" with `check` and `--add` for a moment) and **Select parent** (`parent`, sits right). Stays open while the pointer is on the id or the card, closes 150 ms after it leaves. A click on the id selects the parent; copying lives here and in the id's right-click menu. A parent the revset hides gets no card — only the tooltip "Parent … is not in the shown graph". Merge: each parent id its own card.

  ~~~jsx
  <PeekCard id="ptvqkmrs" commit="c81d04aa" subject="feat(onboarding): swipe gestures + haptic feedback"
    description={"Pages can now be swiped; each page change triggers a light haptic.\nThe dots below follow the swipe."} descLines={2}
    author="Ralph Stein" date="Nov 24, 16:52" immutable immutableWhy="below trunk() · main"
    distance="3 days earlier · 17 changes between them in the graph"
    actions={<><Button size="sm" icon="copy">Copy change id</Button><Button size="sm" icon="parent">Select parent</Button></>}/>
  ~~~
- Never opens while dragging, scrolling, or while a menu is up.
- Keyboard · VoiceOver · Reduce motion: hover-only (after `--delay-peek`); keyboard users get the same facts in the inspector · not announced · fades in. The parent peek also opens when the parent link takes focus (same delay); Tab moves into its buttons, Enter on the id selects, Esc closes; the link reads "Parent ptvqkmrs, feat(onboarding)…, press to select it".
