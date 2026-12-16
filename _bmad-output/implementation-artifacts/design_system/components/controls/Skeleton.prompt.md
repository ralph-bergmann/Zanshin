Pending placeholder for cards and rows whose shape is known while jj answers (a change being created, a file list loading).

~~~jsx
<Skeleton kind="card" />   {/* jj new — the card exists before its id does */}
<Skeleton kind="row" width={180} />
~~~

- `--skeleton` bars with a `--skeleton-hi` sweep every `--dur-shimmer` (1.6s, linear); the card keeps the real card's material and border. Reduce motion: no sweep.
- The sweep's band enters and leaves the bar whole (`background-position` 200% → −100%), so a new loop never jumps.
- Show it only after ~150ms; if the data arrives sooner, nothing flashes. One exception: the Push window waits 300 ms from its first rows, and again after another choice of remotes (its dry runs mostly answer sooner), then fills the empty places of all its rows at once. The places are there from the first frame, so no row moves.
- Inspector while `jj show` reads a change: the real frame (the "Changes" heading, the files pane, the divider, the diff box with its header line) with `row` skeletons in the files pane and code-line bars in the diff box, following the settings already known: the file list flat or as a tree (folder rows without a stat, files indented 14px per level), the diff unified or side by side (two halves, a line between), the files beside or above the diff; once the files are there, the diff box shows the same code lines until the focused file's diff arrives; the frame stays when the content arrives. Not the Nami loader: its gold reads as @ and it marks the app itself, not a pane.
- Keyboard · VoiceOver · Reduce motion: not focusable · hidden; the region is `aria-busy` · pulses instead of sweeping.
