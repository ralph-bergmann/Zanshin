Renders a jj change id the way jj does — the unique two-character prefix bold, the rest faint, written as one word with no gap between them. No ◆ for immutable (retired): the card's hatch says it.

~~~jsx
<ChangeId id="kmnvxoqp" />          {/* kmnvx — "km" bold, "nvx" faint */}
<ChangeId id="wlyrtqpz" length={8} />
~~~

The inspector header has a copy variant (Story 10.30; ui kit `ZKCopyId`): the short change id (max(prefix, 8)) with a faint, lowered `jj` subscript beside the short commit id with `git`. A click copies the **full** id — tooltip "Click to copy" over the full id (mono), "Copied" for a moment; a failed clipboard write opens a small popover with the full id as selectable text until a click outside or Esc. Graph cards and the peek keep click = select.

**Parent link** (sync #37, replaces the parents' copy-on-click and the jump button beside them): `<ChangeId id={p} length={8} link/>` in the meta line — dotted underline, solid `--accent` while hovered or while its parent peek is open (`.is-open`). A click selects the parent; resting on it opens the parent peek (`PeekCard` with `distance` and `actions`: Copy change id · Select parent). The right-click menu keeps "Copy change id". A parent the revset hides stays plain (no link), tooltip "Parent … is not in the shown graph".
