Bookmark label — `legend` rides a card's top edge with the ticket id leading; `tag` lists the full name with its sync state.

~~~jsx
<BookmarkChip name="feature/ZAN-412_onboarding-swipe-gestures" more={1} />
<BookmarkChip variant="tag" name="main" state="ahead" />
~~~
- `tag` in the inspector shows the state the Bookmarks panel shows for the same bookmark, with its mark, colour and spoken words. The bookmark list decides, not the graph:
  - **With a tracked remote:** `✓` in sync · `↑n` ahead (`--add`) · `↓n` behind (`--rem`; this component draws `↓` without the count) · `↕` both · `*` differs, distance unknown · `↑` not pushed yet (`--add`).
  - **Without a tracked remote:** the word `local`, never `✓`.
  - **On a divergent change:** the word `divergent`, in place of `local` and of every mark above.
  - **A remote or a conflicted bookmark:** the word `remote` or `conflicted` (`--conflict`).
  - **While the list is not read or lacks the name:** the name alone, no state.
  - **Only the app draws** `*`, `↑` without a count, `divergent` and `conflicted`; this component has no `state` for them.
- Keyboard · VoiceOver · Reduce motion: part of its card (the card is the Tab stop); dragging starts from the pointer only · `legend` is read as "bookmark feature/ZAN-412", `tag` as its name and the panel's words, such as "main, ahead of origin by 1" · static.
