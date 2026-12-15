---
id: 101
type: story
title: "A live measurement during a real push names what holds up the Push window when it opens [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R18]
context:
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-zanshin-checks-the-remotes-by-itself-only-while-it-is-in-front.md
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-a-push-or-settings-window-that-grows-keeps-its-buttons-on-th.md
after: []
refined: true
hitl: true
risk: low
---

# A live measurement during a real push names what holds up the Push window when it opens [UI]

## Description

*(Added 2026-12-13, Ralph — seen in a screen recording of pushing the Zanshin repository with Zanshin.)*

After a click on Push, the Push window shows up and then stands still for about one second before its rows appear. This story measures that in the running app, names the cause with numbers and proposes a fix. It does not fix it.

**Two suspected causes.** The number of commits is not one of them: all dry runs together took about 120 ms for 45 commits.
- **The window hangs while it grows** (likely, not proven). Flutter on macOS blocks the main thread for up to 1.0 s when no frame of the new size arrives, and then logs "Resize timed out". The gaps in the app's log were 1119 ms and 1062 ms.
- **The dry runs wait for the remote check** (measured in a test). With a check of 3 s, a dry run took 3079 ms instead of 9 ms.

**When to run it.** As the last story of a day, while the day's commits are not pushed yet. After the push that state is gone. It needs Ralph at the Mac, so it does not run in a `/story-loop`.

**Words used below.**
- **Pause:** at least 500 ms between the window's first frame and its first frame with rows.
- **Opening:** one click on Push until the rows show, closed with Cancel.
- **Trigger:** what happened before the click. There are three: right after the app's start, after 30 seconds of rest, and right after a switch from another app.
- **The copy:** a profile build of Zanshin with its own bundle id and Ralph's real HOME.
- **The small clone:** a fresh clone of the Zanshin repository from GitHub with one commit to push.

## Requirements

**What the app records**

1. **R18 — The click:** WHEN the user clicks Push, the app shall record the time of the click.
2. **R18 — The steps:** WHILE the Push window opens, the app shall record the start and the end of every step listed under "Steps".
3. **R18 — One time axis:** The app's records, the Dart timeline and the samples of the main thread shall share one time axis.
4. **R18 — Nothing private:** The new records shall hold only step names, counts, sizes, times and error codes.

**The measurement**

5. **R18 — 1Password first:** Ralph shall approve the copy in 1Password before the first recorded opening.
6. **R18 — Openings:** The builder shall record five openings per trigger in the Zanshin repository, with the copy.
7. **R18 — Counter-check:** IF an opening shows a pause, THEN the builder shall record five openings of that trigger with the automatic remote check Off.
8. **R18 — Comparison:** IF an opening shows a pause, THEN the builder shall record the openings of requirement 6 in the small clone too.
9. **R18 — No pause:** IF none of the 15 openings shows a pause, THEN the plan shall say so with the number of openings.

**The real push**

10. **R18 — Ralph's yes:** WHEN the openings are recorded, the builder shall ask Ralph before the real push of the Zanshin repository.
11. **R18 — Recorded:** WHEN the real push runs, the builder shall record the times of the signing, the transfer and the result.
12. **R18 — Clean commits:** The pushed commits shall contain no temporary measuring point.
13. **R18 — A push that fails:** IF the real push fails, THEN the builder shall stop and show Ralph jj's text.

**The result**

14. **R18 — The times:** The plan shall show the times of all steps for one opening with a pause and one without.
15. **R18 — The main thread:** The plan shall say what the main thread did during a recorded pause.
16. **R18 — The causes:** The plan shall mark each suspected cause as proven, ruled out or undecided, with the numbers behind it.
17. **R18 — Small projects:** The plan shall say why a small push does not show the pause, or that it does.
18. **R18 — The proposal:** The plan shall propose a fix and what the window shows while it loads.
19. **R18 — Clean up:** WHEN the result is written, the builder shall remove every measuring point that does not help with a later report of a slow window.

**Steps**

| Step | With |
| --- | --- |
| Click on Push | the trigger |
| The window opens, until its first frame | its size |
| Each read before the plans: the remotes, the default push remotes, the push config | |
| Each dry run, from sent to answered | the number of commits |
| Each dry run's wait for the remote check | |
| The remote check | what started it |
| Each change of the window's size, until the first frame of that size | the old and the new size |
| The first frame with rows | the number of rows |

## Invariants & Boundaries

- Must not change: what the Push window shows, reads and pushes, its size and place, and when the remote check runs.
- Must not change: Ralph's saved window frames and the settings of his own Zanshin.
- The small clone is never pushed.
- The raw recordings stay outside the repository; only the numbers go into the plan.
- Computer use only. No Marionette in profile builds.
- Non-goals: the fix, the loading display and faster signing. Ralph decides on them after the result.

## Verification

| Requirement | Input / Condition | Expected output | Check method |
| --- | --- | --- | --- |
| 1, 2 | One opening in the copy | Every step of the table has a start and an end, in the order they ran | Read from the recording before the first counted opening |
| 2, 4 | A measuring point that stays in the code, with a bookmark name and a URL in its input | The record has the step and its time, not the name or the URL | Automated test, seen failing without the point |
| 3 | One opening in the copy | A step of the app can be found in the main-thread samples by its time | Read from the recording |
| 6–9 | The recorded openings | 15 in the Zanshin repository, or more under 7 and 8 | The table of openings in the plan |
| 10, 13 | The real push | Ralph's yes comes before it; a failure is not tried again | Ralph, during the run |
| 11 | The real push | The times of the signing, the transfer and the result | The plan |
| 12, 19 | `git diff` of the pushed commits, and of the tree at the end | No temporary measuring point | Read before the push and at the end |
| 14–18 | The plan | Each answer is there, with its numbers | Ralph reads the plan |
| Must not change | The Push window's existing tests | Green, unchanged | `cargo make test` |

Verify: The story's plan shows the times of one opening with the pause and names its cause with evidence from the running app, or says after how many openings the pause did not show up. The day's commits are on GitHub either way.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R18, C1, C4
- story — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-zanshin-checks-the-remotes-by-itself-only-while-it-is-in-front.md, what starts a remote check and what the log may hold
- story — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-a-push-or-settings-window-that-grows-keeps-its-buttons-on-th.md, how the window grows
- related — 14.67, 14.77, 14.83

## Notes

- Decision: 2026-12-13 (Ralph) — a story of its own, called last on a day: more log calls where needed, a trace like FlutterDriver.traceAction, profile mode, then push the Zanshin repository and analyse what happens.
- Decision: 2026-12-13 (Ralph) — computer use only, no Marionette. So app/lib/main.dart stays as it is, and the clicks go through the real macOS window.
- Decision: 2026-12-15 (Ralph) — the story measures and proposes; the fix becomes a ticket of its own.
- Decision: 2026-12-15 (Ralph) — only the measuring points that also help with the next report of a slow window stay in the code.
- Decision: 2026-12-15 (Ralph) — a pause starts at 500 ms, and five openings per trigger are enough.
- Decision: 2026-12-15 (Ralph) — the comparison runs in the small clone, not in one of Ralph's projects. Same remote and same repository, so only the size of the push and the number of rows differ.
- The steps for Ralph (hitl): push nothing before the measurement, quit his own Zanshin, allow computer use for the copy, approve the copy in 1Password, say yes to the real push. The switch between two apps may need full-screen control; else Ralph does it.
- Why 1Password comes first: it sees the copy as a new app and asks at the first remote check. An opening during that dialog would measure the dialog, not the app.
- The copy needs an own bundle id, so that Ralph's saved window frames stay as they are, but his real HOME. With a scratch HOME jj finds neither his config nor his signing key, and the real push would not be signed. The own bundle id also means own app settings: the copy starts without a project.
- Trace: FlutterDriver.traceAction only starts and reads the timeline of the VM service, which every profile build has. Reading it directly needs no Flutter Driver extension in the app. The timeline does not show what native code does on the main thread; `sample` or `xctrace` (Time Profiler) does.
- Computer use knows the time of a click only roughly, so the app itself must record the click.
- Start points: `SyncModel.openPush` in app/lib/src/features/sync/sync_model.dart; PushSheetModel.load in app/lib/src/features/sync/push_sheet_model.dart; `_waits` in packages/zanshin_core/lib/src/worker/zanshin_worker.dart (a dry run counts as a network call, so it waits for the remote check); `_windowChanged` in app/lib/src/features/settings/height_following_window.dart; the didResize observer in app/macos/Runner/WindowFrameStore.swift, which sets the frame again while the window resizes; Flutter's ResizeSynchronizer.swift (timeout 1.0 s).
- Evidence (2026-12-13): the app's log of 02:45:18 UTC has the remotes read at 18.200 and 18.220, the first dry run at 19.339 and the last at 19.459. An opening at 02:45:02 with the same build had no gap. `git ls-remote origin` took 1.7 to 1.9 s. Signing 45 commits took 2.7 s. The log cannot show a pause after the last dry run.
- State of 2026-12-15: 121 commits are not pushed. Since the evidence, Story 14.110 changed when the remote check runs: only while Zanshin is in front.
