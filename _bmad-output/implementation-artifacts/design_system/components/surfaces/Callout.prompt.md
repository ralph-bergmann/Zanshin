Callout that previews a rail panel on hover (bookmarks, reviews, undo timeline); click the rail button to pin the real panel.

~~~jsx
<Callout icon="branch" title="Bookmarks" count={0}>
  <CalloutText>No bookmarks yet. Create one with <code>jj bookmark create &lt;name&gt;</code>.</CalloutText>
</Callout>
~~~

- The one menu material (13px, `--fl-sheen` over `--fl-bg-solid`, `--shadow-menu`), 290px, the arrow pointing at its button. Opens after `--delay-callout` (90ms), stays `--delay-callout-out` (200ms) after the pointer leaves — long enough to move into it.
- Empty states are one quiet sentence, often with the real command that fixes them.
- Keyboard · VoiceOver · Reduce motion: hover-only preview — the keyboard path is the rail button itself (↩ pins the panel) · not announced; the pinned panel is · fades in (its 4px slide × `--motion`).

Inline, without the arrow (`arrow={false}`): a hint inside a form, no title — one quiet sentence and a quiet button that acts on it, e.g. the inspector's describe form or Squash form when the description changed underneath an edited text (in the Squash form, the combined description jj proposes; pressing Squash shows the hint there under an untouched text too):

~~~jsx
<Callout arrow={false}>
  <CalloutText>The description changed since you opened this. <Button>Load new</Button></CalloutText>
</Callout>
~~~

- As wide as its form, not 290px; it appears in place, without the slide-in.
- Keyboard · VoiceOver: its button is reached by Tab like any form button · a live region (`role="status"`): the sentence is announced when the hint appears, so a Save that writes nothing and only shows the hint is not silent.
