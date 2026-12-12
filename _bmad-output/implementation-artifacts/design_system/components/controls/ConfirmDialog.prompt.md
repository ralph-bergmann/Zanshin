Confirmation for the few things `jj undo` can't take back. Local edits never ask: they act and show the undo toast. Pushing has its own sheet (`PushDialog`).

~~~jsx
<ConfirmDialog title="Clear the operation history?" confirmLabel="Clear history" onConfirm={run} onCancel={close} cmd="jj op abandon ..@-">
  Every operation before the current one leaves the operation log. <code>jj undo</code> and the Undo Timeline can’t go back past this point. Your changes stay as they are.
</ConfirmDialog>
~~~

- Title is the question, sentence case, ends with "?". Body says what changes and what can't be recovered; ids and commands in mono. The button repeats the verb ("Clear history", never "OK" or "Yes"). The command well shows the exact command — one real `jj` command, never a sequence the UI made up. The one exception is `choices`: when one decision runs different commands (deleting a bookmark that a remote tracks), each choice row shows its own commands, one per line, in the order they run — each a real `jj` command, and exactly what the choice runs.
- `choices` (Story 10.44): a radio group of rows (padding 10 12, `--radius-card`, `--fl-on` chosen, `--fl-hover` on hover), each the label (500 `--fs-control`, "default" in `--fs-xs` `--text-faint` beside the one chosen at open), its commands (mono `--fs-sm`/1.5, `--text-muted`) and a note on what undo can do (`--fs-id`/1.4, `--text-dim`); a `danger` row (it can't be undone) in `--rem`. Default to the middle, reversible choice; replaces `cmd`.

~~~jsx
<ConfirmDialog title="Delete feature/auth-flow?" confirmLabel="Delete" defaultValue="push" onConfirm={run} onCancel={close}
  choices={[
    { id: "here", label: "Only here — keep it on origin", cmd: ["jj bookmark forget feature/auth-flow"], note: "Undo works. origin keeps it; it stays here as an untracked remote bookmark." },
    { id: "push", label: "Here, and on origin when you push the deletion", cmd: ["jj bookmark delete feature/auth-flow"], note: "Undo works until you push. A plain push skips deletions; the Push sheet offers to push them." },
    { id: "now", label: "Here and on origin now", cmd: ["jj bookmark delete feature/auth-flow", "jj git push --remote origin --bookmark feature/auth-flow"], note: "Can't be undone: origin loses the bookmark.", danger: true },
  ]}>
  The bookmark is also on origin. Where should it go?
</ConfirmDialog>
~~~
- Three buttons (decision 14.d, 2026-12-01): `secondaryLabel` adds a third choice between Cancel and the confirm button, a quiet `Button` like Cancel; the "⌘↩ confirms" hint gives way to it, and the buttons sit right-aligned. `confirmLabel={null}` leaves the confirm button out: the choices are Cancel and the secondary one, focus starts on Cancel; that confirm-less variant has no user in the app now. The leave sheet below uses the three buttons, and leaves out the secondary one when nothing can stop.
- Leaving a project with unsaved descriptions (2026-12-12): closing the project window, switching to another project or quitting while the inspector keeps a description typed in a change's describe form, its composer or the Squash form and not saved asks first, in front of the project window (tone destructive). The describe form and the composer of one change count as two, and the Squash form as one more while its text differs from the combined description it opened with. Its text goes with the form and no longer counts once the form closes: Squash ran, Cancel, Esc, the inspector shows another change or none, a new operation landed (a fetch's too), or the change can no longer be squashed (it became immutable, or the working copy is stale). One: "Discard your unsaved description?", "You typed it in the inspector and haven’t saved it. Cancel keeps it here.", "Discard description". Several: "Discard 2 unsaved descriptions?", "You typed them in the inspector and haven’t saved them. Cancel keeps them here.", "Discard descriptions". There is no Save button. This question comes before the leave sheet below, on a quit too, because the leave sheet goes away by itself when its push or fetch ends. Discard only lets the leaving go on: after a Cancel in the leave sheet the text is still in the inspector (the Squash form's only if no new operation closed the form meanwhile), and the next leaving asks again. Once no unsaved text is left while the question shows (a running Save ended, the change was abandoned, or the Squash form closed), it closes and the leaving goes on.

~~~jsx
<ConfirmDialog title="Discard your unsaved description?" confirmLabel="Discard description" onConfirm={discard} onCancel={close}>
  You typed it in the inspector and haven’t saved it. Cancel keeps it here.
</ConfirmDialog>
~~~
- Leaving a project while a push or fetch runs (2026-12-09): closing the project window, switching to another project or quitting asks this sheet, in front of the project window. The verbs follow the leave: Close, Switch, Quit. Three states, one sheet:
  - **Asking** (tone default): "Close while the push runs?" (one operation) or "Quit while 2 operations run?". The body has one line per operation, the push first: "Pushing to origin. A stopped push may already have reached it." ("them" for several remotes), "Fetching from origin." Buttons: Cancel · "Stop and Close" (secondary) · "Wait and Close" (the gold primary; default, focused).
  - **Waiting** (after Wait and Close, Stop and Close or Retry): the same buttons; the body reads "Waiting for the push to origin…" (or "Waiting for 2 operations…") over a `ProgressBar` with the one operation's progress, indeterminate for two or while it is unknown. A second press of Wait and Close does nothing more. Once every operation ended without a failure, the project closes, switches or quits.
  - **Failed** (tone destructive): "The push failed. Close anyway?" (or "2 operations failed. Quit anyway?"). The body has git's reason in mono, then "jj recorded nothing." when the operation log has nothing of it. Buttons: "Keep Open" (the cancel label; default, focused, ↩ and Esc) · "Retry" (secondary; runs the operation again as it ran and waits) · "Close Anyway" (destructive, ⌘↩).

~~~jsx
<ConfirmDialog title="Close while the push runs?" tone="default" confirmLabel="Wait and Close" secondaryLabel="Stop and Close" onConfirm={wait} onSecondary={stop} onCancel={close}>
  Pushing to origin. A stopped push may already have reached it.
</ConfirmDialog>
<ConfirmDialog title="The push failed. Close anyway?" confirmLabel="Close Anyway" secondaryLabel="Retry" cancelLabel="Keep Open" onConfirm={leave} onSecondary={retry} onCancel={close}>
  <code>Failed to push some refs to 'origin'</code> jj recorded nothing.
</ConfirmDialog>
~~~
- The Projects window's clone or creation (2026-12-09) uses the same sheet. Closing Projects while one runs asks it in front of the Projects window ("Close while the clone runs?", "Close while the project is created?"); quitting asks it too, in front of the Projects window when only the clone or creation runs, else in front of the key window of the two (the project window when neither is key), with every running operation in one sheet ("Quit while 2 operations run?"). The body names the clone as `https://github.com/jj-vcs/jj.git` into `~/code/jj` (both mono) and a creation by its folder (mono). A creation can't be stopped: when it is among the operations, the sheet has no Stop button (Cancel · Wait and Close). Waiting reads "Waiting for the clone into ~/code/jj…" or "Waiting for ~/code/legacy-git to be created…". Failed: "The clone failed." or "Creating the project failed.", jj's reason in mono without "jj recorded nothing."; Retry runs the clone or creation again with the same input.

~~~jsx
<ConfirmDialog title="Quit while the clone runs?" tone="default" confirmLabel="Wait and Quit" secondaryLabel="Stop and Quit" onConfirm={wait} onSecondary={stop} onCancel={close}>
  <code>https://github.com/jj-vcs/jj.git</code> into <code>~/code/jj</code>
</ConfirmDialog>
<ConfirmDialog title="Close while the project is created?" tone="default" confirmLabel="Wait and Close" onConfirm={wait} onCancel={close}>
  <code>~/code/legacy-git</code>
</ConfirmDialog>
~~~
- Opening a project from the Projects window while its clone or creation runs (2026-12-10) asks the same sheet first, in front of the Projects window, with Open verbs: "Open while the clone runs?" or "Open while the project is created?", Cancel · "Stop and Open" (not for a creation) · "Wait and Open" (default). Nothing opens while it asks about a running operation; when every operation ends first, the sheet goes and the open goes on. Wait and Open opens the chosen project once every operation ended without a failure, and a clone that ends meanwhile is only listed. Failed: "The clone failed. Open anyway?" with Keep Open · Retry · "Open Anyway". With a push or fetch of the open project too, one sheet on the Projects window names all of them ("Open while 2 operations run?"). An added folder (Add directory, a drop from Finder) is checked first (2026-12-12): one that is no jj repository gets its offer, and one that is missing or can't be read its note, before this sheet; confirming the offer asks it, and a clone that ends during the check or behind the offer is only listed.

~~~jsx
<ConfirmDialog title="Open while the clone runs?" tone="default" confirmLabel="Wait and Open" secondaryLabel="Stop and Open" onConfirm={wait} onSecondary={stop} onCancel={close}>
  <code>https://github.com/jj-vcs/jj.git</code> into <code>~/code/jj</code>
</ConfirmDialog>
~~~
- ↩ runs the default button wherever the focus is (macOS); Space presses the focused button. destructive: `Button variant="destructive"` is the one primary (gold steps aside); Cancel is the default and has the focus, so ↩ cancels even on the red button; ⌘↩ confirms, Esc cancels. warn/default: the gold primary is the default and has the focus, ↩ confirms from any button (warn adds the `conflict` mark in `--warn` to the title). Without a confirm button Cancel is the default. While `busy` ↩ does nothing.
- In the app (2026-12-10) a confirmation shows in a dialog window of its own: no title-bar buttons, centred over the window it belongs to, above every window of the app while Zanshin is active and at the normal level otherwise, so no other window (Push, jj log Configurations) can cover it. While it is open, the app's other windows take no clicks, and no other window of the app comes to the front or becomes key: a click on one, ⌘` and ⇧⌘`, the Window menu, Mission Control and the Dock menu bring the window it belongs to back in front of the app's other windows of its level (Push and jj log Configurations still float above it) and the confirmation key in front of that; keys typed afterwards (Esc, Tab, Return) reach the confirmation, as before the click. The Window menu's entries for the app's other windows are disabled while it is open. The system draws its corners and shadow: no scrim, no 18px radius, no entrance. When the display is too low for the whole confirmation, its body and command scroll between the title and the footer, and the buttons stay on the screen. When the app quits and several windows ask, the window in front asks first, and each window comes to the front before its question; only the question about unsaved descriptions moves ahead of the leave sheet.
- The catalogue shows it in place: the 18px modal sheet over the blurred scrim; in = `--dur-dialog` glide from 8px below at .985; out = `closing`: the scrim fades, the sheet drops 4px (`--dur-exit-lg`, `--ease-exit`). While it runs: `busy`.
- Keyboard · VoiceOver · Reduce motion: focus starts on Cancel (destructive) or the primary; Tab cycles inside; Esc and Cancel cancel, a click on the scrim or on another window does not cancel; focus returns to the opener · alertdialog, labelled by the title, described by the body · fades only.
