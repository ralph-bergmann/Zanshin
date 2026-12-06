The undo toast that follows every graph edit (drop, squash, split, commit, abandon, push), plus its refusal and failure variants.

~~~jsx
<Toast onUndo={undo} onClose={dismiss}>Moved <ChangeId id="ovknlmro" length={8}/> onto <ChangeId id="vruxwmqv" length={8}/></Toast>
<Toast tone="warn" onClose={dismiss}>Can’t move <ChangeId id="ovknlmro" length={8}/> onto its own descendant</Toast>
<Toast tone="error" action={{ label: "Retry", onClick: retry, title: "jj git fetch" }} onClose={dismiss}>Fetch failed — origin is unreachable</Toast>

<div className="zs-toasts" role="region" aria-label="Notifications">
  <div className="zs-toasts-hd"><button>Dismiss all</button></div>
  <Toast tone="warn" onClose={dismiss}>Pushed 3 bookmarks to origin · Skipped signing 6 immutable commits</Toast>
  <Toast tone="error" action={{ label: "Retry", title: "jj git fetch" }} onClose={dismiss}>Fetch failed — upstream is unreachable</Toast>
  <Toast onUndo={undo} onClose={dismiss}>Committed <ChangeId id="qkynoyuu" length={8}/> · “fix the peek position”</Toast>
</div>
~~~

- Past-tense verb first, then the ids: "Squashed … into …", "Inserted … after …", "Abandoned …", "Committed … · “msg”", "Pushed 2 bookmarks to origin". Refusals say what didn't happen and why; failures say what failed — no "please", no exclamation marks.
- 36px glass pill (`--control-lg`), bottom centre, 20px from the edge; Undo / Redo / Retry are 26px quiet pills (`--control-sm`; hover `--fl-on`, pressed `--fl-press`), × dismisses.
- **Several lines** (`multiline`): the pill is 36px high on one line. A report of several lines, such as "Skipping 1 revisions that are already hidden." followed by "Abandoned …", or a refusal with jj's hints, keeps its line breaks and the pill grows with them, at most 12 lines: line height 1.35, 8px above and below, the corners of the one-line pill (half of `--control-lg`), the buttons centred.
- **Colour by tone** (sync #35): success stays neutral. Warn takes `--warn-bg` as a tint and `--warn` at 62 % as its edge, with the `conflict` glyph in `--warn`; error takes `--rem-bg` and `--rem` the same way, with the `alert` glyph in `--rem` and role alert. Not gold: gold means @ and the one primary action.
- **Timing:** success and refusals (warn, nothing happened) hide after `--dur-toast-hold` (6.5s, paused while hovered). Toasts with jj's warnings (warn, done with warnings, e.g. "Pushed 3 bookmarks · Skipped signing 6 immutable commits") and errors stay until × or their action.
- **The stack** (`.zs-toasts`): a newer toast never pushes one that stays away. They pile up bottom centre, the newest lowest, 8 apart; three show, the rest wait behind an "N more" pill above them; from two on, a "Dismiss all" pill sits beside it (`.zs-toasts-hd`, 24 high, the same glass). A repeat of the same kind (a second failed fetch) replaces its earlier toast in place. A fourth toast that stays sends the oldest shown one behind "N more" at once, without its exit (it is still there, not dismissed). "N more" shows the whole stack, at most half the window high; beyond that it scrolls, the newest in view (sync #41). Success and refusals keep one slot below the stack, and a new one replaces the current one and restarts the timer.
- Motion: in = rise 10px + fade (`--dur-slide`, glide). Out = 8px down + fade (`--dur-exit-lg`, `--ease-exit`). A replaced toast fades in place (`--dur-exit`). Reduce motion: fades only (the distances × `--motion`).
- **After a conversion** (sync #19): when local bookmarks have an untracked remote counterpart (the CLI's post-`jj git init` hint), the "Opened" toast takes the warn tone and names them (*main@origin isn't tracked* / *3 remote bookmarks aren't tracked*; jj's hint and a plain explanation as tooltip) with one action: **Track** (`jj bookmark track main@origin`) or **Track all** (the CLI's single `jj bookmark track a@origin b@origin …`).
- **Undo, three places.** The toast's Undo takes back the operation it reports, and shows only while that operation is still the current one: once a newer operation exists, a toast in the stack loses its Undo (the Undo Timeline still has it). **⌘Z** (Edit › "Undo ‹action›", the item names it) takes back Zanshin's own last operation — only while it is still the current one; then a toast "Undid … · Redo" (⇧⌘Z redoes). ⌘Z never goes further back and never over someone else's operation (the CLI, another workspace). Everything older is the **Undo Timeline**, where you see what you take back. Undoing a push warns as the CLI does: *Undoing a push operation often leads to conflicted bookmarks.* · Redo.
- Keyboard · VoiceOver · Reduce motion: not in the Tab order while you work — ⌘Z is its key; Undo and × are buttons when reached with Tab (F6 moves to the toast region) · status (alert for errors), announced once · fades only.
