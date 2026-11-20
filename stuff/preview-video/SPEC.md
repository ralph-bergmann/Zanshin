# Spec: Zanshin preview film

The director's brief with numbers. Build from it, check against it, change it when a review changes the film.
The story is in `DREHBUCH.md`.

```text
GOAL:    A developer watches a repository grow from one change to a release over six weeks, sees that Zanshin
         shows and reshapes it, and remembers the name for when it ships. A Git user learns in passing what
         Jujutsu is.
OUTPUT:  HyperFrames, 1920 x 1080, 30 fps, stereo sound (voice, music and effects).
TIME:    67 s x 30 = 2010 frames. The music is the clock: 100 BPM, 18 frames a beat, 72 a bar (2.4 s);
         bar(n) in lib/film.js. Fixed by the music: the hit at 38.4 s (bar 17), the lift at 45.6 s (bar 20),
         the last chord at 60.0 s (bar 26).
LOOK:    Terminal: ground #080a12, ink #e7e9f2, prompt #6b7391, caret gold #dca85b; JetBrains Mono 500, 44 px.
         Graph and app: the app's night canvas (--canvas), standing still behind everything. Cards, window and
         inspectors are the design system's UI kit as HTML, laid out at 1920 x 1080; the inspector is 800 px
         wide and dragged out to 1320 px.
         Gold #dca85b / #f4cf80: the working copy, the line to it, the text lines, the week marks, the tag,
         the mark. Moon blue #aebcec: the ring of a change by someone else. Conflict: the kit's amber #fbbf24
         on the cards; the film's flash and the "Conflict" line go from amber to red (#e5484d).
         Text lines: one gold pill (#f6d68e -> #dca85b), radius 26, 86 px high, top at 884 px; Inter 650,
         44 px, ink #12162a. The first stands from frame 0.
         The flight: the plane tilted 44-54 deg under a 1500 px lens, turned about -17 deg, more toward a
         branch; dots every 55 px on the ground; haze over the top 46 % of the frame; week marks left of the
         trunk (Inter 600, 20 px, capitals, gold).
         Depth of field in the flight: sharp within 150 px beyond and 130 px before the point the camera
         looks at; blur grows to 5 px over the next 420 px into the distance and to 7 px over the next
         170 px toward the camera (plane pixels, drawn at twice the size). What lies 250-400 px behind that
         point fades out. Cards, lines and week marks all follow it.
OBJECTS: terminal line, change cards (the kit's own), lines (the app's own paths, drawn on), week marks,
         bookmark and tag legends, conflict flags, the drag ghost, the drop menu with its jj command, the
         inspector in six states (diff, side by side, viewed, next file, conflict, fixed), the pointer (76 px
         arrow, constant size on screen), the Nami mark, the wordmark, 残心, the sea (26 rows of the mark's
         three golds, fog from 5 to 40 units).
MOTION:  flight: the camera looks at a change 0.7-0.95 s after it has landed, so the newest land in the
         distance; between keys it moves evenly, corners rounded over 0.7 s; zoom 3.3 falling to 2.05.
         Landing 1.6 s, power3.inOut.
         a line draws in 0.4 s and ends 0.04 s before its card lands; a card lands in 0.36 s (back.out 1.6),
         starting 0.1 s before its beat; its ring fades over 0.9 s.
         app camera power3.inOut, 0.65-0.9 s; shift and zoom are interpolated, not the centre.
         the inspector's edge is dragged out over 0.9 s (power2.inOut); the file list keeps its share.
         cards glide 0.42 s expo.out; flags slam from 3x in 0.3 s, 0.12 s apart; they leave 0.3 s apart.
         the hit: zoom +4.5 %, shake 9 px, amber flash, all over 0.6-0.9 s.
         pointer moves power3.out or power2.inOut with a 6 % arc; a click presses it 12 % for 0.24 s.
         text lines: pill back.out 0.3 s, words blur 8 px -> 0 in 0.2 s, 0.06 s apart; "Conflict" lands from
         1.5x in 0.22 s.
SHOTS:   0.0- 4.8   terminal: the command is typed (0.4-1.8), jj answers (2.4).
         4.8- 9.6   the first card, empty, on the plane, "Week 1" beside it; its description is typed (7.3-8.8).
         9.6-14.4   week 1: a change every two beats (9.6, 10.8, 12.0, 13.2, 14.4).
         15.0-18.6  weeks 2-3: a change every beat; charts forks and merges; Jonas joins.
         18.9-24.0  weeks 3-6: a change every half beat (18 of them); forecast and units fork.
         24.3-25.9  the camera rises; the window appears (from 25.2).
         26.4-28.8  click on Noor's change; inspector at 800 px, zoom 1.7.
         28.8-30.0  the edge is dragged out to 1320 px; camera at zoom 1.34.
         30.0-33.0  side by side; push to zoom 1.8-1.9 on the diff.
         33.0-35.9  "Viewed" (33.0): the diff folds; next file (34.2); close (35.85).
         36.0-38.4  drag forecast onto main; menu at 37.6; release at 38.4.
         38.4-41.1  cards glide; flags; push to zoom 2.3 on the three conflicted cards.
         42.0-45.2  double-click; inspector: conflict markers, then (44.4) the fixed file.
         45.6-47.9  flags leave (45.6, 45.9, 46.2).
         48.0-52.8  release card (48.0); new working copy, main moves (49.2); tag at zoom 2.3 (50.4).
         52.8-55.2  pull back to the whole window; it tips 64 deg and sinks; the sea rises.
         55.2-67.0  mark (from 54.85), wordmark (55.3), 残心 and "the remaining mind" (57.6), "A Jujutsu
                    client" (60.0), "Coming soon" (61.7, on the voice), the jj line (62.7), black (65.1-66.6).
SOUND:   voice 0.85 (mastered to -15.4 LUFS); music 0.9, taken down to 0.45-0.5 of that under the voice
         (volume lane), up for the hit and the lift; a soft thump per landing card 0.3 (first 0.4, tag 0.8),
         in the fast part only on the beats at 0.22; typing 1.2; clicks 2.4; the hit 0.6 on the music's own;
         wind on the two big camera moves. Each effect starts on its picture (data-media-start skips the
         file's silence). The finished film: -14.1 LUFS, true peak -1.0 dB.
BANNED:  the defaults of the HyperFrames spec (glow for its own sake, particles, three cards in a row, a title
         over a dimmed screenshot, the logo docked in a corner), plus for this film:
         - the app small in a mostly empty frame: the whole window shows only for the half second before it sinks;
         - product UI tilted while it must be read: the plane is tilted in the flight, where the film is about
           growth; reading (inspector, menu, flags, tag) happens flat;
         - blur on anything that must be read: only the flight has depth of field;
         - a sea that reads as mountains or runs behind text;
         - jokes at Git's expense; any claim the script's source table does not carry.
QA:      0.0 s   prompt and "It began with an idea" (the still in a feed)
         8.9 s   first card on the plane, "Week 1", description typed
         15.8 s  "Week 2", the gold line turning to the first branch
         21.4 s  "Week 4" and "Week 5", sharp cards in the middle, soft ones far and near
         23.3 s  forecast and units, bookmarks readable
         26.2 s  landed: window, three columns, 31 changes
         27.6 s  inspector: "station: reconnect with backoff", Noor Haddad, the diff
         31.6 s  the diff side by side, readable
         33.3 s  "Viewed" on, the diff folded, "1/2 viewed"
         34.9 s  the second file's diff
         38.1 s  drop menu, "Move here" on, command "jj rebase -s kvnwlwlz -o xmquvpon"
         38.5 s  the hit: flash, cards on their way, "Conflict"
         41.6 s  three flags at zoom 2.3
         43.6 s  conflict markers in the diff; 44.9 s the fixed line
         46.3 s  flags gone from the lower two cards
         50.8 s  tag v1.0.0 on "release: 1.0.0"
         54.6 s  window sinking over the sea
         62.5 s  end card complete
```
