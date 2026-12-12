Icon-only button for island toolbars, the rail and panel close buttons.

~~~jsx
<IconButton icon="fetch" label="Fetch — jj git fetch" />
<IconButton icon="branch" label="Bookmarks" size="lg" active />
<IconButton icon="close" label="Close" size="sm" />
~~~

- Always pass `label`; tooltips name the action and its jj command ("Push — jj git push").
- `badge` is a count on the corner, `badgeTone` its tone (`Badge`): accent by default, warn or error on the bell.
- In the app only (the component has no prop for it): while its action runs, a `Spinner` takes the icon's place and presses do nothing. Where the action can be stopped, a press stops it instead: the button keeps its normal cursor and hover, `label` names the stop without the badge count, and the tooltip says what runs and how to stop it. The top bar has two: Reload while it waits for the remotes (label "Stop checking the remotes", tooltip "Asking the remotes what changed there. Click to stop.", no ⌘R, which does not stop it) and Fetch ("Stop the fetch", "Fetching… 40%", below it "Click to stop.", over `jj git fetch`). VoiceOver hears "busy" as the value in both cases.
- Keyboard · VoiceOver · Reduce motion: a Tab stop (the rail: its focus ring inside); Space / ↩ (inside a sheet, dialog or form with a default button ↩ runs that default) · button with `label`, toggles `aria-pressed`, the badge count in the label ("Fetch, 3 new") · colour only.
