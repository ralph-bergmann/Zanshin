Renders a jj change id the way jj does — the unique prefix bold (`prefix`, its length, 2 by default), the rest faint, written as one word with no gap between them. No ◆ for immutable (retired): the card's hatch says it.

~~~jsx
<ChangeId id="kmnvxoqp" />          {/* kmnvx — "km" bold, "nvx" faint */}
<ChangeId id="wlyrtqpz" length={8} />
<ChangeId id="xsytzwlp" length={8} offset={1} />   {/* xsytzwlp/1 — "xs" and "/1" bold */}
~~~

**`/n`** (sync #44): a divergent or hidden change shows jj's offset right after the id, bold like the prefix, because both are what you type (`xs/1`). It shows wherever the id shows, and VoiceOver reads it. 0 is the change's newest commit, so `/n` moves when the change is edited: it is for reading, and the app runs its verbs with the commit id. Any other change has no `/n`. When the unique prefix is unknown (`prefix={0}`) nothing is bold, `/n` included.

**As plain text:** `ChangeId.text({ id, length, prefix, offset })` gives the characters `ChangeId` shows (`xsytz/1`), for a spoken label or a tooltip, which carry no weight. Never cut an id by hand, except in the text of a jj command.

**A commit id** of 8 characters is drawn here too: `<ChangeId id={commit} length={8} prefix={commitPrefix}/>`, its own unique prefix bold, the rest faint, no `/n`. It shows so in the inspector's header, in the peeks, in a search hit by commit id and in the Undo Timeline. The toasts and the Push window name a commit by 12 plain characters, as jj does. jj's own sentences show as jj wrote them.

**Where a click copies** the id (the inspector's header and the peeks), use `CopyId`. Graph cards keep click = select.

**Parent link** (sync #37, replaces the parents' copy-on-click and the jump button beside them): `<ChangeId id={p} length={8} link/>` in the meta line — dotted underline, solid `--accent` while hovered or while its parent peek is open (`.is-open`). On macOS the app draws the dotted line twice as thick as the font asks: thinner dots cannot be seen there. A click selects the parent; resting on it opens the parent peek (`PeekCard` with `distance` and `action`: Select parent). A right-click, the context-menu key (on the Mac ⌃↩, from macOS 15), ⇧F10 or VoiceOver's "Show menu" opens its menu, "Copy change ID" and "Select parent", and closes the peek. A parent the revset hides stays plain (no link), tooltip "Parent … is not in the shown graph".
