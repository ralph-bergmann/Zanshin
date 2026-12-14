Renders a jj change id the way jj does — the unique prefix bold (`prefix`, its length, 2 by default), the rest faint, written as one word with no gap between them. No ◆ for immutable (retired): the card's hatch says it.

~~~jsx
<ChangeId id="kmnvxoqp" />          {/* kmnvx — "km" bold, "nvx" faint */}
<ChangeId id="wlyrtqpz" length={8} />
<ChangeId id="xsytzwlp" length={8} offset={1} />   {/* xsytzwlp/1 — "xs" and "/1" bold */}
~~~

**`/n`** (sync #44): a divergent or hidden change shows jj's offset right after the id, bold like the prefix, because both are what you type (`xs/1`). It shows wherever the id shows, and VoiceOver reads it. 0 is the change's newest commit, so `/n` moves when the change is edited: it is for reading, and the app runs its verbs with the commit id. Any other change has no `/n`. When the unique prefix is unknown (`prefix={0}`) nothing is bold, `/n` included.

**As plain text:** `ChangeId.text({ id, length, prefix, offset })` gives the characters `ChangeId` shows (`xsytz/1`), for a spoken label or a tooltip, which carry no weight. Never cut an id by hand, except in the text of a jj command.

The inspector header has a copy variant (Story 10.30; ui kit `ZKCopyId`): the short change id (max(prefix, 8)) with a faint, lowered `jj` subscript beside the short commit id with `git`. A click copies the **full** id, a divergent or hidden change's with its `/n` — tooltip "Click to copy" over the full id (mono), "Copied" for a moment; a failed clipboard write opens a small popover with the full id as selectable text until a click outside or Esc. Graph cards and the peek keep click = select.

**Parent link** (sync #37, replaces the parents' copy-on-click and the jump button beside them): `<ChangeId id={p} length={8} link/>` in the meta line — dotted underline, solid `--accent` while hovered or while its parent peek is open (`.is-open`). On macOS the app draws the dotted line twice as thick as the font asks: thinner dots cannot be seen there. A click selects the parent; resting on it opens the parent peek (`PeekCard` with `distance` and `actions`: Copy change id · Select parent). The right-click menu keeps "Copy change id". A parent the revset hides stays plain (no link), tooltip "Parent … is not in the shown graph".
