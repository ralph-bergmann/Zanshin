An id that copies itself: a change id with a faint, lowered `jj` after it, a commit id with `git`. The inspector's header and every peek (`PeekCard`) show their two ids with it.

~~~jsx
<CopyId id="xsytzwlp" prefix={3} offset={1} tool="jj" />   {/* xsytzwlp/1 jj */}
<CopyId id="3c4d5e6f" prefix={3} tool="git" />             {/* 3c4d5e6f git */}
~~~

- **Look:** `ChangeId` draws both kinds, so the two ids side by side look the same: the unique prefix bold (700) in `--text`, the rest in `--text-faint`, at least 8 characters. 11.5px; 12px in the inspector's header.
- **A click copies the full id**, a divergent or hidden change's with its `/n`. The tooltip says "Click to copy" over the full id (mono). "Copied" shows under the id for 1.3 s; in the app it goes at once when another id takes the place, as after another change is selected.
- **A failed clipboard write** opens a small popover with the full id as selectable text, 8px under the id. A click outside or Esc closes it. The app opens it above the id where the window ends, and it stays there when the peek around the id closes; in this component it is always under the id and goes with the peek.
- Keyboard · VoiceOver · Reduce motion: a Tab stop, Enter and Space copy; the peek beside a card is for the pointer alone, so its ids are no Tab stops and are not announced (`tabIndex={-1}`). Reads the change id as shown and the commit id whole, "copies the full ID"; "Copied" or the failure is announced. "Copied" fades in.

A graph card's id does not copy: a click there selects the change.
