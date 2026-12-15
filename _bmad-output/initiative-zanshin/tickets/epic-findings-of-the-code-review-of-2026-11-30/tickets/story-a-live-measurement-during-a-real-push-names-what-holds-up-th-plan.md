---
title: 'A live measurement during a real push names what holds up the Push window when it opens'
type: chore
ticket: '101'
created: '2026-12-15'
status: done
baseline_revision: '595c929ed8fbd7845e3cbf808fe11ab079fc4d62'
route: 'oneshot'
route_source: 'auto'
risk: 'low'
review: quick
review_source: pinned
lenses_ran: [quick]
review_loop_iteration: 0
context:
  - _bmad-output/project-context.md
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-a-live-measurement-during-a-real-push-names-what-holds-up-th.md
---

<frozen-after-approval reason="human-owned intent — do not modify unless human renegotiates">

## Intent

**Traces:** R18

**Problem:** After a click on Push, the Push window stands still for about one second before its rows appear. Two causes are suspected (the window hangs while it grows; the dry runs wait for the remote check), and only the running app can tell which one counts.

**Approach:** Measure the opening in a profile build, name the cause with numbers, and propose a fix. The story file's 19 requirements hold, its "Steps" table says what is recorded.

1. **Every measuring point starts as temporary**, as `dart:developer` timeline events (names, counts, sizes and causes only). They are built into the copy and taken out of the tree before the measurement, so the pushed commits cannot contain them.
2. **The copy** is a profile build with its own bundle id and Ralph's real HOME. Computer use drives it.
3. **The recording** joins the Dart timeline and samples of the main thread on one time axis.
4. **After the result**, the points that help with a later report of a slow window become permanent, each with a test seen failing without it. The others stay out.

**Never:** fix the pause, change what the Push window shows or reads, push the small clone, or push the Zanshin repository without Ralph's yes in chat. Raw recordings stay out of the repository.

</frozen-after-approval>

## Implementation Notes

Route oneshot: the temporary points and the few permanent ones are under 100 lines. Most of the work is the measurement.

- Ralph, 2026-12-15: all windows of the copy go on the laptop display; he records the screen with macOS's own recorder. Marionette's `record-video` does not fit: it needs `MarionetteBinding` (debug builds only) and records Flutter's layer, not the window on the screen. `screencapture` has no permission here.
- The push signed the commits, so `174c934c`, on which the copy was built, is now `595c929e` with the same tree. `baseline_revision` names the new one.
- The two permanent records are in `height_following_window.dart` and `zanshin_worker.dart`, their tests in `push_window_test.dart` and `network_operation_test.dart`. Each test was red without its record.
- The temporary points are timeline events named `zp.*`: the click, the create call of the window, its first build, the three reads, each dry run, the wait in the worker, the remote check with its cause, each size call with the old and the new height, and the first frame with rows.

## Measurement

Measured on 2026-12-15 with the profile copy, 117 unsigned of 122 unpushed commits, 6 rows. All times are in ms. "Grow" is the longest size call, "wait" the time the first dry run waited for the remote check, "pause" the time from the first build of the window to the first frame with rows. "Dry runs" is the worker's own time for all dry runs before the rows.

| Trigger, 5 openings each | Openings with a pause of 500 ms or more | Pause | Grow hangs (about 1 s) | Wait | Dry runs |
|---|---|---|---|---|---|
| After 30 s of rest | 0 | 168–207 | 0 | 0 | 110–112 |
| Right after the start | 5 | 580–1353 | 1 | 384–1196 | 109–133 |
| After a switch from another app | 5 | 1252–1533 | 3 | 0–1349 | 109–125 |
| Start, automatic check Off | 0 | 186–196 | 0 | 0 | 115–118 |
| Switch, automatic check Off | 5 | 1195–1287 | 5 | 0 | 115–121 |
| Start, small clone (1 commit, 2 rows) | 5 | 898–1141 | 1 | 701–895 | 119–141 |
| Switch, small clone (1 commit, 2 rows) | 5 | 1280–1484 | 2 | 6–1260 | 96–119 |

- A real click into the inactive copy only brings it to the front. The second click, about 0.65 s later, opens the window; the remote check starts with the first one. Tries in which the window did not open, or a moved mouse stopped the run, were repeated and do not count.
- The story counts a pause from the window's first frame, this table from its first build. The first frame came 3 to 11 ms later, so the shortest pause is 573 ms instead of 580, and no count changes.
- **Not measured:** five openings after rest in the small clone (requirement 8). One trial opening there after rest showed its rows 160 ms after the first build, without a pause.
- `sample` slows the app: an opening after rest took 1193 ms with it instead of about 200 ms. Its stacks count, its times do not.

### The steps of three openings (requirement 14)

Times in ms after the click. The heights are the window's content height.

| Step | No pause (rest 4) | Waits for the check (start 2) | Hangs and waits (switch 5) |
|---|---|---|---|
| Remote check starts | none | −704, the project opened | −651, the app turned active |
| Window's first build | 24 | 35 | 24 |
| Window's first frame | 27 | 41 | 33 |
| Window's first sizes, 116 and 279 | 24, 37 | 35, 50 | 24, 43 |
| Read the remotes | 0–21 | 0–24 | 0–22 |
| Read the default push remotes | 21–43 | 24–46 | 22–46 |
| Read the push config | 43–67 | 46–85 | 46–1168 |
| Size call 279 → 360 | 43–57 | 72–85 | **47–1143**, next frame 1164 |
| Dry run "bare", sent to answered | 67–93 | 85–1012 | 1168–1381 |
| Dry run "tracked" | 67–117 | 85–1040 | 1168–1406 |
| Dry run "all" | 67–143 | 85–1066 | 1168–1431 |
| Dry run "deleted" | 67–153 | 85–1076 | 1168–1440 |
| Wait of the four for the remote check | 0 | **880** | 186 |
| Size call 360 → 398 | 70–77 | 98–108 | 1189–1196 |
| Remote check ends | none | 966 | 1354 |
| Dry run of the change row | 153–178 | 1076–1099 | 1440–1463 |
| Size call 398 → 740 | 183–193 | 1109–1122 | 1468–1477 |
| First frame with 6 rows | 193 | 1122 | 1477 |

A size call returns once a frame of its size is there, so its end is that frame, except in a hang. The four dry runs are sent together and run one after the other, so each also waits for those before it.

The recording does not hold the number of commits per dry run. It was the same for all openings of one repository: 122 unpushed commits in Zanshin, 1 in the small clone.

### The main thread (requirement 15)

- **While the window hangs**, it stands in `DialogWindowControllerMacOS.setSize` → `-[FlutterView setFrameSize:]` → `ResizeSynchronizer.beginResize` (687 samples of that one call in one sampled hang). The engine waits there for a frame of the new size, gives up after 1.0 s and logs "Resize timed out". The engine only handles its own messages in that time. In 10 of the 12 hangs not even a frame began, and an answer that is already there waits too: the read of the push config ended only after the hang.
- **While the dry runs wait**, the main thread is free. The window draws and answers.

### The causes (requirement 16)

| Suspected cause | Result | Numbers |
|---|---|---|
| The window hangs while it grows | **Proven** | 12 of the 35 openings. With the check Off, 5 of 5 openings after a switch still paused for 1.2–1.3 s, all because of it |
| The dry runs wait for the remote check | **Proven** | After a start, 5 of 5 openings paused; with the check Off, 0 of 5. The longest wait was 1196 ms after a start and 1349 ms after a switch |
| The number of commits | **Ruled out** | 117 commits to sign or 1: the same pauses |
| The dry runs themselves | **Ruled out** | All dry runs of an opening took 96–141 ms together |

- Both causes are independent. When they fall together, the pause is not their sum, because the check goes on while the window hangs.
- All 12 hangs were in the first size call, 279 → 360, which began 33 to 66 ms after the click. The later calls (360 → 398 and up to the rows' height) never hung.
- In 10 of the 12, no frame began during the call. In the other 2, frames went on, but a second size call had already run inside the first one, so no frame had the size the first call waited for.
- **Undecided:** why no frame begins in those 10. A vsync signal still on its way does not explain it: 98 quick calls had the same state.

### Small projects (requirement 17)

A small push shows the pause too: 10 of 10 openings in the small clone. Only the remote and the trigger count. Why Ralph's other projects do not show it was not measured. From the table, a project shows none when the app has been in front for a while (after 30 s of rest, 0 of 5), or after a start when its automatic check is Off (0 of 5). A remote that answers fast should shorten the wait in the same way.

### The real push (requirement 11)

Pushed on 2026-12-15 at 23:40 from the copy, after Ralph's yes: `main`, 122 commits. GitHub's `main` is `595c929e`. Its tree equals `174c934c`, the commit before signing.

| Step | Time |
|---|---|
| Signing 117 commits (about 74 ms each, through 1Password) | 8.7 s |
| Push, from the end of signing to the result, transfer included | 5.8 s |
| From the push call to the result | 14.5 s |

**Requirement 11 is met only in part:** the transfer has no time of its own. The times come from jj's operation log and the app's log. The timeline's ring buffer had already dropped the events of the push when it was read, so the first progress event, and with it the start of the transfer, is not known.

### Proposal (requirement 18)

1. **No size call before the rows.** The window opens at the height it keeps while it loads, and gets one size call when the rows are there. Today it has two before that, and the first one is the one that hangs. Whether the remaining call can hang when it is the first one is not known, so the fix must repeat the five openings after a switch. If it still hangs, the window opens at its last height and does not grow at all.
2. **A dry run does not wait for the automatic remote check.** `_NetworkScheduler._waits` holds back every network call while a check runs. A dry run returns its plan before anything goes to the remote (`crates/zanshin-jj/src/push.rs`), and reads and changes already run beside a check. The real push goes on waiting.
3. **While it loads**, the window shows its header, its footer with Push off, and placeholder rows with "Checking…" in the list's place. With 1 and 2 that is about 0.2 s; it matters when a remote or a disk is slow.

### What stays in the code (requirement 19)

One record per proven cause, each only from 500 ms on and at `info`, so it is in Zanshin's log file:

- A size call of a window that follows its content (Push, Settings) that blocks: its time and both heights. Until now only the engine said so, outside the log file.
- A command that waited behind a remote check: its kind and its time.

## Plan Change Log

## Review Triage Log

- **medium, patch** — The plan said the log already shows the wait for a check. It does not: at `info` only the check's start is there, and no dry run. Fixed with the second record and its test.
- **medium, no fix here** — Requirement 8: no openings after rest in the small clone, except one trial. Now in the plan. A new measurement needs Ralph at the Mac.
- **low, patch** — The table of steps lacked the first frame and the single dry runs. Added from the recordings.
- **low, patch** — The pause was measured from the first build, not the first frame. The difference is in the plan; no count changes.
- **medium, no fix** — Requirement 11: the transfer has no time of its own. Now said plainly. The push cannot be repeated.
- **low, patch** — The main-thread section spoke for all 12 hangs where only 10 had no frame. Reworded.
- **low, patch** — No test had a URL in its input. The test of the second record has a remote name, a URL and a bookmark name; the size record only gets two sizes.

## Verification

**Commands:**
- `cargo make test` -- expected: green, with the permanent measuring points in the tree
- `git diff <baseline_revision> -- app packages crates` -- expected: only permanent measuring points and their tests

**Manual checks:**
- One trial opening in the copy: every step of the story's table has a start and an end, in the order they ran, and one step is found in the main-thread samples by its time.
- The result below answers requirements 14 to 18 with numbers.
