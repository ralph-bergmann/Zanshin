Count badge — on an `IconButton` (`badge` prop) or at the end of a nav row.

~~~jsx
<IconButton icon="fetch" label="Fetch" badge={3} title="Fetch — jj git fetch · 3 new changes on origin" />
<IconButton icon="bell" label="Notifications" size="lg" badge={2} badgeTone="error" />
<Badge count={12} tone="neutral" />
~~~

- 15px pill, mono 9.5/700 tabular, cut out of the island by a 2px `--fl-bg-solid` ring. Accent = something to act on (incoming changes); neutral = a plain count, without the ring.
- **Warn and error** (sync #43): unseen jj warnings and failures on the bell (`Notifications`). `--warn`, or `--rem` as soon as one failure is among them, with `--fl-bg-solid` as ink and no edge. Never gold: gold means @ and the one primary action.
- Motion: appears .6 → 1 + fade; a changed number rises 5px into place (`--dur-toggle`, glide); 0 → shrinks out (`--dur-exit`). Reduce motion: fades only.
- Keyboard · VoiceOver · Reduce motion: not focusable — the count belongs in its button's label · read with that label · fades only (its scale and rise × `--motion`).
