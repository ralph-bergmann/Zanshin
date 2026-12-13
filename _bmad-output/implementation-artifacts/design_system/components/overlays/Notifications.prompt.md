The bell bottom left and its list: every message a toast showed, so a toast may go by itself and nothing is lost (sync #43).

~~~jsx
<Island shape="rail"><IconButton icon="bell" label="Notifications" size="lg" badge={2} badgeTone="error" /></Island>

<Callout className="is-corner" icon="bell" title="Notifications" count={7}>
  <Notifications messages={messages} limit={3} onMore={pin} />
</Callout>

<Notifications messages={[
  { id: 2, tone: "error", text: "Fetch failed — origin is unreachable", when: "2 min ago", times: 3, isNew: true, actions: [{ label: "Retry", title: "jj git fetch" }] },
  { id: 1, text: "Pushed 2 bookmarks to origin", when: "14 min ago" },
  { id: 0, tone: "warn", text: "Fetched from origin · 1 bookmark changed", when: "1 h ago",
    names: ["bookmark: main@origin [updated] tracked", "tag: v1@origin [new] untracked"], after: <span className="zs-notif-warn">Failed to import some Git refs</span> },
]} />
~~~

- **The bell** is a rail button in an island of its own, 12 from the window's left and bottom edge. The rail above holds what belongs to the repository (Bookmarks, Tags, Undo Timeline); the bell holds what the app reported. In calm scrolling it steps aside with the rail.
- **The badge** (`Badge` warn / error) counts the unseen jj warnings and failures whose toast is gone: while a toast shows, it says it itself. A plain success or refusal never counts. `--warn`, or `--rem` as soon as one failure is among them. Opening the list clears it, a look at the callout does not; × or an action on a toast counts as seen.
- **The callout** (hover) is 320 wide, its bottom edge 12 above the window's, the arrow at the bell (`.zs-callout.is-corner`). It shows the newest three and "+N more", which pins the list.
- **The list** (click) takes the rail panels' place, "Clear" beside the close button (`.zs-notif-clear`, 26 high). Newest first; a message not seen before is semibold while the list stays open. Without messages it says what it is for, and "Clear" is not there.
- **A row** is the glyph of its tone, the toast's text and a footer with the time and the buttons. More than two lines fold behind "Show more". A push's row shows every warning of jj's, also where its toast sums them up (`Toast`). A repeat of the same failure replaces its earlier row and counts: "2 min ago · 3×". The footer stays on one line; time and count end in an ellipsis where the buttons leave too little room.
- **Names** (`names`, `.zs-notif-names`): a Fetch's and a Reload's row names each bookmark and tag it changed, one of jj's lines each, in mono (`--type-id`) below the text, in jj's order: `bookmark: main@origin [updated] tracked`, `tag: v1@origin [new] untracked`. A Fetch pads each name to the widest of its kind across its remotes, as jj does; a Reload pads per kind within each remote. Reload's lines end after the bracket: its check has no tracked part. A folded row shows the text and the first name; unfolded, at most 20 names, then "… and 5 more", then `after`: jj's warnings in `--warn` (`.zs-notif-warn`) or why a remote could not be checked, in mono. The toast keeps its short text. The names stay as they were when the message came; in the app VoiceOver reads every line, folded too.
- **A diagram of jj's** (`.zs-notif-dia` around its drawn lines): unfolded, it is mono, its lines never wrap, and it scrolls sideways, so the marker `^---^` stays under the part it marks. In the app it opens with the marker in view, and while it scrolls it is a Tab stop named "Diagram"; this component opens at its start and has no name. The words around it wrap as usual. In the app VoiceOver says jj's reason in words, folded and unfolded, not the drawing.
- **Buttons** are the toast's, while they work: Retry, and Undo while its operation is still the current one. After the project was closed a row has only its text.
- **One list per project**, kept until Zanshin quits: closing a project keeps its list, and a result that arrives late joins the list of its own project.
- Keyboard · VoiceOver · Reduce motion: the bell is a Tab stop after the rail, Space / ↩ pins the list, Esc closes it; the callout is not in the Tab order · the count is in the bell's label, a repeated row says "Happened 3 times", "Show more" says expanded or collapsed · the badge and the panel only fade.
