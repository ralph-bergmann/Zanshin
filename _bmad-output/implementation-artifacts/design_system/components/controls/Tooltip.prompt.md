Tooltip for controls — "verbs first, jj underneath". Use instead of the HTML `title`.

~~~jsx
<Tooltip label="Starts an empty change on top of @." shortcut="⌘N" cmd="jj new">
  <Button variant="primary" size="lg" icon="plus">New change</Button>
</Tooltip>
<Tooltip placement="right" label="Bookmarks"><IconButton size="lg" icon="bookmark" label="Bookmarks" /></Tooltip>
~~~

- Material: solid `--tooltip-bg`, 1px `--tooltip-border`, radius 7, `--shadow-tooltip`; 5 × 8px padding, max 300px. Label 11.5/500 `--text`, shortcut plain text in `--text-dim` (faint steps up on the tooltip: 4.8:1), command mono 11 `--text-dim`.
- Placement: 8px from the control — below for the top bar, right for the rail, above near the window's bottom edge. **Flip and clamp:** if the preferred side would leave the window it flips to the opposite side, then it shifts along its axis to stay 8px inside the window edges; it never covers its control.
- **What it says** (sync #35, Story 11.35): on a control that runs a jj command, first a plain sentence about what happens to the user's work ("Takes back the last operation"), then the command on the command line. Never the control's label again, never a command or flag alone. Where a Git user would look for a Git term, the sentence names it next to the jj term. A control disabled with a reason keeps the reason as its sentence, with the command under it.
- Timing: `--delay-tooltip` (700ms) of rest; at once while warm (`--dur-tooltip-warm`, 600ms since the last one closed). It hides by itself after `hold` (5s), and a tooltip that hid by itself shows again only after the pointer left and came back. Both are settings (sync #35, Story 11.32) — the last two rows of Settings › General › Appearance: "Show tooltips after" (0.3 · 0.5 · **0.7** · 1 · 1.5 · 2 s) and "Hide tooltips after" (3 · **5** · 10 · 30 s · Never). In: fade + 2px on `--ease-glide` (`--dur-hover`); out: fade (`--dur-exit`). Pressing the control hides it. When the list the control sits in scrolls, the tooltip hides at once, without its fade (it would slide with the row over the list's header), and the warm window ends, so the rows passing under the pointer wait the full delay (sync #41).
- Menu rows: a row's tooltip says what it does in a sentence (its command is already the row's hint), or why it is off (sync #41: the inspector's Squash menu).
- A control disabled with a reason keeps its tooltip: wrap it — the anchor takes the hover while the control takes none.
- `mono`: the label is jj's own text, verbatim — an error toast's full refusal with its `Caused by:` caret diagram and hints, or the whole message of a Bookmarks or Tags note that shows only jj's reason. Mono 11 `--text`, lines and spaces kept (`white-space:pre-wrap`), so the caret sits under the column it points at; still max 300px, longer lines wrap.
- Keyboard · VoiceOver · Reduce motion: keyboard focus shows it after the same delay; Esc hides it · it describes the control (`aria-describedby`) while shown — VoiceOver users get the reason as the control's help · fades only (the 2px drift × `--motion`).
