---
title: 'The Push window opens without a pause, shows the bookmarks at once and can push before the dry run answers [UI]'
type: feature # feature | bugfix | refactor | chore
ticket: '118' # the entry id from the ticket tree, or the story file's stem when the entry has no id; empty outside it
created: '2026-12-16'
status: done
baseline_revision: '38487422ecef7b056c306a749bb86ad950c5e432' # the commit the work starts from, set before any code change
route: 'full' # oneshot | full — set by step-02
route_source: 'auto' # pinned | auto — set with route by step-02
risk: 'medium' # low | medium | high — set by step-02; a CI process can read it to decide how much review the change gets
review: 'thorough' # none | quick | thorough — set by step-04
review_source: 'pinned' # pinned | auto — set with review by step-04
lenses_ran: ['blind-hunter', 'edge-case-hunter', 'verification-gap', 'intent-alignment'] # ids of the lenses launched, set by step-04
review_loop_iteration: 0 # incremented by step-04 before each review loopback
followup_review_recommended: false # set by step-04 at Finalize — true if the LLM decided another review pass is worthwhile
context:
  - _bmad-output/project-context.md
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-the-push-window-opens-without-a-pause-shows-the-bookmarks-at.md
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md
  - _bmad-output/implementation-artifacts/design_system/components/push/PushDialog.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/controls/Skeleton.prompt.md
warnings: [oversized]
deferred: # append-only machine-readable deferred review findings; each item carries summary/evidence and optional location/severity
  - summary: >-
      The measured openings of the Push window (the story's `hitl` step) are still to do; they need Ralph at the Mac.
    evidence: |-
      Ralph decided on 2026-12-16 that the story loop runs without them. To do, as the story's "Verify" says: with the
      isolated copy and the triggers of Story 14.101 (30 s of rest, after the start, after a switch from another app),
      five openings each. No opening may have 500 ms or more between the window's first frame and its rows. The log must
      have no record of a blocked size call (`a size call blocked for … ms`) and none of a wait behind a remote check
      (`… waited … ms behind a remote check`). Not measured either: how long jj takes to read the bookmarks and tags.
    severity: medium
    resolved: >-
      2026-12-16 — measured with Ralph at the Mac: 15 openings, 67 to 87 ms from the window's first frame to its rows;
      neither record in the log. The numbers are under "Measured openings".
  - summary: >-
      After a refused push, jj's text stays at the top of the Push window, also when the user has changed the command
      since and its dry run has passed.
    evidence: |-
      Only `push()` and `replanFailed()` clear `_pushError`. It was so before this story, but a refused push is more
      likely now, as Push no longer waits for the dry run. Clearing it whenever the command changes is wrong: the
      command can change by itself when the dry runs answer, and jj's text must stay over their rows then. So each of
      the user's choices would have to clear it, and the leave sheet's Retry reads the same field.
    location: >-
      app/lib/src/features/sync/push_sheet_model.dart, `_pushError`
    severity: low
    resolved: >-
      2026-12-16 — fixed (plan-14-118-closing-run, commit 1aa2fe9d): the text goes with the user's next choice in the
      window and with a fix-it that landed; it stays when only the preview reads again.
  - summary: >-
      `project-context.md` still says that a poll holds all network calls of its handle; the story loop changes the
      sentence after its gate.
    evidence: |-
      The story's Notes have the new sentence. It names the fetch, `fix` and close; the next poll waits too, as it did
      before. So the list should read: the handle's fetch, `fix`, next poll and close.
    location: >-
      _bmad-output/project-context.md:149
    severity: low
    resolved: >-
      2026-12-16 — record: the story loop applies the sentence after its green gate, with the next poll added to the list.
---

<intent-contract>

## Intent

**Traces:** R18

**Problem:** After a click on Push the window stands still for up to 1.5 s: its first size change blocks the app for about 1 s, and the dry runs wait for the automatic remote check. Meanwhile it shows only "Checking…" and Push is off, although `jj git push` on the console needs no dry run first.

**Approach:** The window opens at its last size and never changes it because of its content. The worker runs dry runs and pushes beside a remote check. The window lists the bookmarks and tags that differ from a chosen remote as soon as the remotes are read, as a preview, and Push runs the shown command before its dry run answers. The design system's files describe and show the same.

## Boundaries & Constraints

**Always:**

- Must not change: a refusal that the shown command's dry run has reported turns Push off, with its reason.
- Must not change: a running fetch or fix-it holds Push, and an empty choice turns it off.
- Must not change: what the window shows once the dry run has answered, apart from the order of the rows.
- Must not change: the window's minimum (560 × 360 × zoom), its level, and that it opens centred over the project window.
- Must not change: a fetch, `jj fix` and closing the project still wait for a running check.
- Must not change: when the automatic check runs, and what Reload's message says about a remote nobody pushed to.
- Must not change: the Settings window, whose height goes on following its tab.
- The rule "the early rows are a preview, the dry run's rows count" is written down in the code and in the design system.
- A stand-in follows the rule of what it stands in for: `FakeRemoteSync` and its conformance test change together.
- Files are edited with Edit and Write only: no `sed`, `perl`, `python`, heredocs or inline scripts. Long commands run in the foreground with a raised timeout; every server, app and watcher started for a check is stopped again. Code comments name no story, epic or ticket.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**

- Choosing a mode, a remote or a row before the first dry runs answer; faster signing; why Flutter hangs when a window grows.
- Work of later tickets: Settings opens at its last size (14.120), the look of commit ids and the click on an id in a peek (14.119), when the automatic check runs (14.110).
- `_bmad-output/project-context.md`: the story loop applies the sentence in the story's Notes after its gate. No publishing to claude.ai (Ralph does it).
- A command that differs from the one the footer shows, for example an added `--remote`.
- A commit, a branch, a push or a change of git's config by the implementer.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| REQ-01 | Last size | A size saved under the key `push`, also one the old position-only window saved | The window opens at that size, centred over the project window | A saved size below the minimum or above the screen: as for jj log Configurations today |
| REQ-02 | First size | No saved size | 560 × 640 (× zoom) | No error expected |
| REQ-03, 04 | Content higher than the window | A short list, then a dry run that brings 30 rows | No size call; the list scrolls; footer and Push stay in view | No error expected |
| REQ-05, 06 | A check is held open | A dry run, then a push, both with arguments that are not jj's defaults | Both answer before the check ends. A read behind the push leaves no "behind a remote check" record | A fetch, `fix` and close still wait |
| REQ-07 | Push during the automatic check | The window's push, and the push without the window | The check's running call is cancelled; it asks no further remote | An answer that comes in spite of the cancel: REQ-09 |
| REQ-08, 09 | Push to `origin` during a Reload's check of `origin` and `upstream` | `origin` not answered yet | The check goes on. `origin` is neither counted nor named: not on the badge, not in the message, not as "Up to date". `upstream` is | An answer for `origin` from before the push stays |
| REQ-10, 11 | Remotes read, dry runs out | Moved, new, deleted, conflicted, untracked and unchanged refs | The refs the four modes' dry runs name; each with name, TAG mark and, per chosen remote, `from <id>` and `to <id>` as far as that side exists | A conflicted side has no id: the line shows none |
| REQ-12, 19 | Early row | — | No checkbox, kind or refusal, also in the semantics; VoiceOver reads the name | No error expected |
| REQ-13, 14 | 299 ms, 300 ms after the opening | Dry runs out | Both places empty, then a Skeleton in both; no row changes its height. Dry runs that answer sooner: no Skeleton ever | No error expected |
| REQ-15 | Order | `ui.bookmark-list-sort-keys` or plans in another order | Bookmarks before tags, each as `jj bookmark list` / `jj tag list` orders them, before and after the dry runs and after the push | Read refused: bookmarks before tags, each in plan order |
| REQ-16 | First dry runs answer | Other rows than the early ones | Exactly the dry runs' rows | All four refused: no rows, jj's text as today |
| REQ-17 | Read of the bookmarks or of the tags refused | — | No early rows at all; the dry runs' rows come | Logged by its code only |
| REQ-18 | The @ row | Its dry run is out | At its place, checkbox off and disabled | No error expected |
| REQ-20 to 23 | Dry run never answers | ↩ or a click on Push | The footer shows `jj git push`, and exactly that is sent at once | `git.push` changed since the remotes were read: nothing is pushed, the window loads again, as today |
| REQ-24 | A mode, remote, row, allow or name is changed | The new command's dry run is out | Push stays on and sends the new command | Nothing chosen: Push is off |
| REQ-25 | Dry runs answer while the push runs | — | The progress stays; Stop stops the push | No error expected |
| REQ-26 | jj refuses an early push | E.g. `--named` with a name that exists | The window stays, jj's text above the dry run's rows; no "Checking…" that never ends | — |
| REQ-27 | An early push sends nothing | jj answers "nothing changed" without a failure | The window stays and shows its "Nothing to push" line; no toast, `onPushed` is not called | — |
| REQ-28 | ↩ held down while the window opens | Key repeats only | No push | — |

</intent-contract>

## Code Map

**Worker (`packages/zanshin_core`)**
- `lib/src/worker/zanshin_worker.dart`, `_NetworkScheduler` (5568–5753) and `_isNetwork` -- `_waits`: while a handle is in `_polling`, a `GitPushCommand` (a dry run is one too) no longer waits. Fetch, fix, another poll and close do. Arrival order behind a queued call stays. `_heldByPoll` starts a watch for every command queued while a poll runs: with a push beside the poll it must not count commands that wait for that push. Fix the class docs, the comments of `_busy`/`_polling`/`run`/`_waits`, `_runOnHelper` and `_gitRemoteChanges`, and `lib/src/worker/repo_handle.dart:895`. Progress needs no change: `_networkOperation` filters by `operation` (`push` / `remote_changes`) and handle.
- `test/worker/network_operation_test.dart` -- 338–470: pattern for a poll held open (slow-git wrapper with a marker file). The test at 389 uses a dry run as the call the poll holds back: use a fetch.

**Sync (`app/lib/src/features/sync`)**
- `remote_sync.dart` -- add `bookmarks()` (`RepoHandle.bookmarks(allRemotes: true)`) and `tags()` (`RepoHandle.tags()`) to the interface and `RepoRemoteSync`, and the raw value of `git.push` to `PushConfig`.
- `push_sheet_model.dart` -- `load`, `_replan`, `_planModes`, `_planChange`, `_applyPlans`, `_recheck`, `push`, `_goesElsewhere`, `_pushFailed`, `_pushEnded`, `_stoppedAt`, `canPush`, `empty`, `checking`. See Design Notes. `_rows` also gives the order of `tracks` and of the `--bookmark`/`--tag` names.
- `push_sheet.dart` -- `_SheetWindow` (`fill` goes: it always fills), `_Body`, `_Rows`, `_RowShell` (reuse for the early row), `_RemoteLine`, `_idSpans` (reuse for the ids), `_Name`, `_resultRows`, `_Footer` (shows the command only outside `loading`), `_FooterActions` ("Checking…" stays). `ZsDefaultButtonScope` already ignores key repeats, and a `ZsButton` inside it leaves ↩ to it.
- `push_window.dart` (+ `push_window.factory.dart`) -- drop `HeightFollowingWindow`, `NaturalHeight`, the `settings` dependency and what only the following needed. Keep the close handler and the rules of closing.
- `sync_model.dart` -- `_RemoteCheck` (55–125), `waitsForRemotes` (314), `_readsWaitForCheck`, `_pushesBehind`, `_sheetDryRuns`, `_sheetDryRunSent`, `_addSheetDryRuns`, `_waitingChanged` (unused after this: remove, with the sheet model's `onDryRun`), `_pushSent` (1236, called for both pushes), `_ask` (730), `_reportReload` (825), the comment in `reload` (381) and the class docs.

**Windows**
- `app/lib/src/features/window/app_windows.dart:643` -- `pushWindowSpec` like `revsetConfigsWindowSpec`: size 560 × 640, minimum 560 × 360, frame `full` (the default), level as now. `pushWindowMinimum` goes if nothing uses it. `AppWindows` already scales size and minimum with the zoom. Users: `app_window_coordinator.dart:164`, `app_menu_model_test.dart:1053`, `sheet_windows_test.dart:268`, `catalogue_windows_test.dart`.
- `app/macos/Runner/WindowFrameStore.swift` -- `restore` with `full` already brings back a saved size, and every frame was saved all along. Comments at 95 and near it call Push position-only. `RunnerTests.swift:606` covers a full dialog's saved size.
- `app/lib/src/features/settings/height_following_window.dart`, `settings_height_follower.dart` -- only Settings uses them afterwards. Remove a parameter or comment that only Push needed; Settings must not change.

**Stand-ins, catalogue, design system**
- `app/test/helpers/fake_remote_sync.dart` -- `_queue`/`_operation`: a push or dry run does not wait for a running poll; a fetch and a poll wait for every call. The new reads wait for `handleFree`; `pushConfig` does not, as the worker's config read does not.
- `app/test/conformance/remote_sync_conformance_test.dart` -- `callCases` run against the fake and the real worker.
- `app/widgetbook/folders/sync.dart` (`_DemoSync`, `_SheetModel._checked`: `canPush` no longer says that the dry run passed; use `checking`), `folders/windows.dart:916–960`.
- `packages/zanshin_ui/lib/src/controls/zs_skeleton.dart` -- waits `--delay-skeleton` (150 ms) itself before it paints; the Push window needs it without a wait of its own.
- `_bmad-output/implementation-artifacts/design_system/` -- `components/push/PushDialog.{jsx,d.ts,prompt.md}`, `push.css`, `push.card.html`, `push-paper.card.html`, `components/controls/Skeleton.*`, `readme.md` (Sync section's dated entries; window list at 326), `ui_kits/desktop/app.jsx:421–440, 619–626`, `_ds_bundle.js`, `_ds_manifest.json`. Rules and checks: `.claude/skills/design-artifacts/SKILL.md` C and E (not A, B).

## Tasks & Acceptance

**Execution:** (in this order; each test first, seen red)
- [x] `packages/zanshin_core` worker, its docs and `network_operation_test.dart` -- a dry run and a push run beside a poll -- REQ-05, 06
- [x] `remote_sync.dart`, `fake_remote_sync.dart`, the conformance test -- the two reads, `git.push`, the order of calls of the worker; the new cases seen red against the old stand-in -- the later tests lean on it
- [x] `app/lib/src/features/sync/push_early_rows.dart` (new) and its test against a real worker -- the pure rule that makes the early rows out of bookmarks, tags and the chosen remotes; compared with the names the dry runs of all four modes give, with one and with two remotes -- REQ-10, 11
- [x] `push_sheet_model.dart` + `push_sheet_model_test.dart`, `push_sheet_real_worker_test.dart` -- the model of the Design Notes -- REQ-10, 15 to 18, 20 to 27
- [x] `sync_model.dart` + `sync_model_test.dart`, `sync_island_test.dart`, `leave_sheet_model_test.dart` -- cancel, dropped answers, removal of what is unused -- REQ-07 to 09
- [x] `zs_skeleton.dart` + test; `push_sheet.dart` + `push_sheet_test.dart` -- early rows, places, command at once, always filling -- REQ-03, 04, 11 to 16, 18 to 22, 27, 28
- [x] `push_window.dart`, `app_windows.dart`, the two height files, injection code (build_runner), `WindowFrameStore.swift` and its tests -- last size, no size call -- REQ-01 to 04
- [x] `app/widgetbook/` -- a use case with the dry runs held out, and the window at its new spec -- visual check
- [x] design system files, render checks, bundle -- the early state (Skeleton and the first 300 ms), Push on, "Checking…", the order, the size rules, the preview rule, the exception to the 150 ms, a dated readme entry; kit window 560 × 640 -- REQ-29
- [x] this plan -- verification notes with "Witnesses", checks and their outcome

**Acceptance Criteria:**
- REQ-01: WHEN the window is created, its plan shall have frame mode `full` and the key `push`.
- REQ-07: WHEN the user pushes while no check runs, the app shall cancel nothing.
- REQ-22: WHEN a push is sent, its command shall equal the text of the footer at that moment, tracking lines included.
- REQ-25: IF a re-plan ends while the push runs, THEN the window shall neither enable a choice nor start a second push.
- REQ-26, 27: WHEN an early push was refused or sent nothing, the window shall read its dry runs again and become usable.
- REQ-29: WHEN `bundle_check.js` and `render_check.js` run, they shall end with `differing 0, stale hashes 0` and `0 failed`, in Night and Paper without a console error.

## Implementation Notes

- The Push window's root no longer says `sizeToContent` (`app_module.dart`): the Code Map did not name this place, but with it the root still took its content's size.
- `pushWindowMinimum` is gone, and the two height files lost the `minimum` and `maxHeight` parameters that only Push used. Three tests of the follower that only the Push window's test had are now tests of the Settings window; its behaviour is the same.
- `ZsSkeleton` has a parameter `waits`: a caller that waited itself turns the built-in 150 ms off.
- An early push compares the raw `git.push` value. It misses a default remote that moved without `git.push`, for example because a jj command on the console removed a remote. A `shortcut:` comment in `push_sheet_model.dart` says so.
- Design system: `PushDialog` has the new props `preview`, `skeletons` and `checking`. It keeps its own layout (the commits before the kind); the app shows the kind first. The kit's dry runs answer after 700 ms, so both the empty places and the Skeleton show. Both Push cards are now 1800 × 3550, as they have two more cells.
- `render_check.js`: 12 new checks. The check "no id is covered" now scrolls each id into view first, because the window has a fixed height. `SKILL.md` names the new number of checks.
- An early push that sends nothing reports through `onPushed` after all once its project was left: nobody sees the sheet that would say so.
- `checking` says that the command is not checked, not that a dry run is out: after an early push no dry run of the command follows. The footer therefore shows no text while such a push runs, in the app and in `PushDialog`.
- The stand-in runs a track, a tag track and a rename in their turn, as the worker does. So Push on a row just ticked sends the tracking at once, and the push only once the check ended.
- `PushSheet.width` is gone; the tests use `pushWindowSpec`'s width.
- Seen, not changed: while the new dry runs are out, `explicitRefusalOf` and `rejectionOf` still read the plans of a remote that is no longer chosen. The rows take no choice until those dry runs answered, so this can only show a refusal, or keep an `--allow-…` flag the user chose, a moment too long.
- Seen, not changed: jj's error for a name that exists carries only the bookmark's name (`main`), so the window shows `main` and jj's hint instead of the line "Bookmark already exists: main". Other windows show it the same way.

## Plan Change Log

## Review Triage Log

### 2026-12-16 — Review pass
- verdicts: 42 findings — high 0, medium 9, low 25, false 6, maybe-false 2
- note: the diff the lenses read left out this plan, `_ds_bundle.js` and `_ds_manifest.json`. The bundle is compiled from sources that the diff had, and `bundle_check.js` compares it with them.
- findings, Blind Hunter:
  - `[medium]` `[patch]` An early push can track a ref on a remote that was just unticked — `untrackedOf` read the plans of the old remotes. It now skips remotes that are not chosen; model test.
  - `[low]` `[patch]` The footer says "Checking…" for the rest of an early push — no dry run of the command follows once the plans landed. The footer shows no text then, in the app and in `PushDialog`; widget test.
  - `[low]` `[defer]` jj's text of a refused push stays after the command changed — real and there before; see the second `deferred` item for why the plain fix is wrong.
  - `[low]` `[reject]` A Reload waits for an answer that it throws away — REQ-08 lets Reload's check go on beside the push. Cancelling one call of a check is a new mechanism.
  - `[low]` `[reject]` One remote, a push during Reload: no message — the plan's matrix says that the pushed remote is neither counted nor named; the push reports by itself.
  - `[low]` `[reject]` A push ends the automatic check and nothing makes up for it — REQ-07 asks for exactly this when a push starts. The next interval or the next switch to Zanshin checks again.
  - `[low]` `[patch]` `replanFailed()` answers true while a check is out — it now answers `canPush && !checking`; model test.
  - `[low]` `[reject]` The early row of a conflicted bookmark looks like a deletion — a conflicted side has no id, and an early row says nothing about the kind of move. A marker would be a new state in the design.
  - `[low]` `[reject]` Nothing says that the early rows are a preview — Ralph's decision of 2026-12-16 (variant C): "Checking…" stands in the footer and the list gets no line of its own.
  - `[low]` `[patch]` Two doc comments have the worker's old rule — both now name the calls that wait for a poll.
  - `[maybe-false]` `[defer]` Every re-plan reads all bookmarks and tags, and nobody measured it — the rows need the order (REQ-15). Whether it costs anything shows only in a measurement; the first `deferred` item already lists it. If true: medium (unverified).
  - `[low]` `[patch]` No test presses Push against the real worker before the first dry runs answer — added: a bare push, then origin has `main`.
  - `[maybe-false]` `[reject]` The poll tests depend on limits of 500 ms and 1 s — a failure under a loaded gate would settle it. They passed twice while the app's suite ran beside them. If true it is low: a test that fails without a defect.
  - `[low]` `[reject]` The ids keep their place only for "move forward" — the kind of move is unknown before the dry run. The requirement is the same height; a comment says so.
- findings, Edge Case Hunter:
  - `[medium]` `[patch]` Tracking on an unticked remote — same entry as Blind Hunter's first.
  - `[low]` `[patch]` A changed choice while the leave sheet's Retry waits — same entry as `replanFailed()` above.
  - `[low]` `[reject]` A remote added or removed outside the app, `git.push` unchanged — a `shortcut:` comment says so. No read of the remotes works without the handle, and waiting for it breaks REQ-23.
  - `[low]` `[patch]` An early push that sends nothing after the project was left reports to nobody — it now reports through `onPushed`; model test.
  - `[false]` `[reject]` Another error of `bookmarks()` or `tags()` leaves "Checking…" forever — the finding shows no input that leads there. The dry runs handle the same two types, and an unknown error is loud in both places.
  - `[low]` `[reject]` A Reload stopped too late says "Stopped checking" — it needs a push, a stop and an answer that cross; a guard would change the text for remotes that failed.
  - `[low]` `[reject]` Two records "a check of the remotes starts" — only when the first remote's answer is dropped. The second record is harmless, and a flag would be new state.
  - `[low]` `[reject]` The check is ended also when jj refuses the push — REQ-07, see above.
  - `[false]` `[reject]` `pushNow` without remotes does not mark the pushed remote — its only caller in the app, the delete flow, always names the remotes (`refDeleteSteps`).
  - `[low]` `[patch]` `PushSheet.width` is used by tests only — removed; the tests use the window's spec.
  - `[false]` `[reject]` An early push is only queued behind the dry runs — the story's Notes say so: what is sent first ends first, and Push no longer waits for the user's side of it.
  - `[low]` `[reject]` `leave_sheet_model_test.dart` has no change although the plan names it — a flaw of the plan's task line only. The cases stand in `sync_model_test.dart`, `sync_island_test.dart` and `push_sheet_model_test.dart`.
- findings, Verification Gap:
  - `[low]` `[patch]` No test closes the handle at the bookmark and tag lists — added; the stand-in's two errors take any error now.
  - `[medium]` `[patch]` No test ticks another remote when the first has nothing to push — added (REQ-24).
  - `[medium]` `[patch]` No test pins that the config is read before the default remotes — added: a change between the two reads stops the early push.
  - `[medium]` `[patch]` No test pushes from the window to a remote that is not the default during Reload's check — added in `sync_island_test.dart`.
  - `[medium]` `[patch]` `fix` and a second poll beside a running poll are untested — added in `network_operation_test.dart` and as a conformance case.
  - `[medium]` `[patch]` Tracking on an unticked remote — same entry as Blind Hunter's first.
  - `[low]` `[patch]` Two waits in `remote_sync_test.dart` use `canPush` as "checked" — they wait for `!model.checking` now.
  - `[low]` `[patch]` No test sets `bookmarksError` — a refused bookmark list is tested beside the refused tag list now (REQ-17).
- findings, Intent Alignment:
  - `[medium]` `[patch]` The stand-in runs a track beside a dry run, the worker does not, and a widget test leans on it — the stand-in runs a track, a tag track and a rename in their turn now, with conformance cases against the real worker. The widget test says what the worker does: the tracking at once, the push after the check.
  - `[false]` `[reject]` "Push before the dry run answers" is shown as sent, not as started — that is what the story asks for; its Notes say that a dry run already sent ends first.
  - `[medium]` `[defer]` The pause itself is tested nowhere — the story's `hitl` step, the first `deferred` item.
  - `[low]` `[reject]` The log can no longer name a blocked size call of the Push window — the window makes none of its own any more. The measurement has to look at the time to the rows as well; see the residual risks.
  - `[low]` `[patch]` Inputs of some tests differ from the requirement's row — the refused bookmark list (REQ-17) and the early push against the real worker (REQ-26) are added. The other three (REQ-01, REQ-13 and 14, REQ-28) are tested in parts, each at its own level; a test across two real windows needs the running app.
  - `[false]` `[reject]` The diff chose where the intent is silent (no message, jj's order in results and commands, Skeleton only where the ref differs, the body scrolls, ids in the spoken label) — descriptions of allowed choices, no bad outcome.
  - `[false]` `[reject]` The design system draws the kind after the ids, the app before them — the two differed before this story; the Implementation Notes say so.
  - `[low]` `[defer]` `project-context.md` has the old sentence — the story loop changes it after its gate; the third `deferred` item.

## Design Notes

**Which refs the dry runs name** (`crates/zanshin-jj/src/push.rs:483`, `plan_bulk_remote`): `--all` names every ref whose local target differs from the remote's *tracked* target; the other modes name a subset. So per chosen remote R and name: with a row on R, it is named when `!row.synced` and the ref is present locally or tracked on R; without one, when it is present locally. An equal but untracked ref is therefore named. Every named ref has a local row, so the local rows give the order. `synced` already compares conflicts; do not compare ids.

**One line of an early row** has the height of the dry run's line: `[remote, with several]  [place of the kind, fixed width]  from <id> to <id>`. The place holds the Skeleton and stands where jj's words ("move forward") come. "from" and "to" are jj's words, ids as `_idSpans` draws them. A remote the ref does not differ on keeps its line without ids. The place of the checkbox has the checkbox's size. One timer of the window (300 ms from its opening) fills all places at once.

**The sheet's state.** Today `_phase` mixes two things, and a re-plan that ends writes `ready` over `pushing`. Split it: whether the sheet loads, and whether it pushes or is done; `phase` is derived and a running push wins.
- `_planned`: the remotes the applied plans are for, null before the first. Early rows exist only while it is null. In a bulk mode `empty` is known only when it equals the chosen remotes; until then the choice does not count as empty.
- `canPush`: remotes and config read and not being read, no push, not done, no fix-it, no fetch, not `empty`, no `checkError`. That the dry run is out does not matter.
- `_replan` sends the two reads, then the four modes' dry runs and the change row's together, so that an early push cannot come between them. The reads' order is used for the rows once the plans are in.
- A push is *early* when a plan or the command's dry run is out as it starts. An early push that is refused or sends nothing plans again; the second does not call `onPushed`. All other ends stay as they are.

**`git.push` changed outside the app.** Today Push first reads the default remotes on the handle and loads again when they changed. That read waits behind a dry run that is out, so an early push must not use it (REQ-23). It compares the raw `git.push` value instead, read through the config, which needs no handle. A push that is not early keeps today's read.

**The check.** When a push is sent (not when the button is pressed), the sync model gets the remotes it goes to. An automatic check is cancelled like at leaving. In every running check the remotes not answered yet are noted as pushed to: not asked any more, an answer on its way is thrown away, they count as settled but not as answered.

## Verification

**Commands:**
- `cargo make test-core test/worker/network_operation_test.dart`, then `cargo make test-core test/worker` -- expected: pass
- `cargo make test-app <path>` for `test/features/sync`, `test/features/settings`, `test/features/window`, `test/features/graph`, `test/features/home`, `test/features/projects`, `test/app`, `test/conformance`, `test/widgetbook`, `test/l10n`, `test/architecture`, `test/macos` -- expected: pass
- `flutter test` in `packages/zanshin_ui` -- expected: pass, `ds_bundle_test.dart` included
- `cargo make --allow-private test-dart-analyze`, `test-core-analyze`, `test-ui-analyze` -- expected: 0 findings
- `dart format --set-exit-if-changed` on `app`, `packages/zanshin_core`, `packages/zanshin_ui` (lib, test, widgetbook) -- expected: no change
- `cargo make --allow-private test-runner` when `app/macos/` changed -- expected: pass

**Manual checks (if no CLI):**
- The catalogue's Push window, dry runs held out and answered, in Night and Paper, beside the design system's card: same places, no jump in height when the Skeletons come. Use a copy of the app with its own bundle id (or a picture from a temporary widget test), never the normal bundle: it would overwrite Ralph's window frames.
- `bundle_check.js` and `render_check.js` on the `design-system-preview` page.

### Verification notes

The full gate did not run, as the gate rule says. All checks ran on 2026-12-16.

**Witnesses** (test, then the failure seen without the change)

Worker, `network_operation_test.dart`:
- "a dry run and a push run beside a poll; a read behind the push waits for the push alone" -- `TimeoutException after 0:00:10.000000: Future not completed`
- "a fetch that waits for a poll and then for a push counts only the poll" -- `Expected: true Actual: <false> git runs`
- Both again with only the record's rule taken back -- `Expected: empty Actual: […StatusCommand waited 1199 ms behind a remote check…] the read waited for the push, not for the check` and `Expected: empty Actual: […GitFetchCommand waited 2168 ms behind a remote check…]`
- Gap: "a running poll lets reads through and holds fix and the close", with only a fetch and the close waiting for a poll -- `Expected: empty Actual: ['fix'] fix and the close wait for the poll`
- Gap: "… holds the next poll and the close", the same line -- `Expected: ['the next poll', 'close'] Actual: ['close', 'the next poll']`

Stand-in, `remote_sync_conformance_test.dart` (the real worker's side passed each time):
- "FakeRemoteSync: … a dry run and a push answer beside a running check" -- `TimeoutException after 0:00:10.000000` against the old stand-in
- "FakeRemoteSync: … a track sent while a dry run is out answers after it" and "… a rename sent …" -- `Expected: ['dry run', 'call'] Actual: ['call', 'dry run']`
- Gap: "FakeRemoteSync: … a check sent while a check runs waits for it", with a poll that does not wait for a poll -- `Expected: empty Actual: ['second'] the first check still runs`

Early rows, `push_early_rows_test.dart` (real worker; run against an empty rule):
- "the early rows for … name what the four modes' dry runs name" (origin, upstream, both) -- `Expected: Set:[(origin, … clash), …] Actual: Set:[]`
- "each early row has its move per remote…" -- `Expected: ['bookmark same | upstream ->A', …] Actual: []`
- "the row order is the order of the lists…" -- `Expected: ['bookmark same', …] Actual: []`

Model, `push_sheet_model_test.dart`:
- "the refs that differ are listed in jj's order…" -- `Expected: [zeta, wip, main, v1] Actual: []`
- "the change's dry run is sent with the modes'…" -- the list lacks `'jj git push --change @ --dry-run'`
- "a tag list jj refuses…" -- `Expected: an object with length of <1> Actual: []`
- "dry runs jj refuses leave no row…" -- `Expected: non-empty Actual: []`
- "Push sends the shown command at once…" -- `Expected: (true, false, false) Actual: (false, false, true)`
- "an early push that succeeds…" -- `Bad state: No element`
- "a git.push changed since the remotes were read…" -- `Expected: ([upstream], ready, true) Actual: ([origin], …)`
- "jj refuses an early push…" -- `Expected: (Bookmark already exists, false, 0) Actual: (null, false, 0)`
- "an early push that sends nothing…" -- `Expected: length of <1> Actual: []`
- "Push is off while the remotes are read…" -- `Expected: true Actual: <false>`
- "another choice leaves Push on while its dry run is out…" -- `Expected: (jj git push --tracked, true) Actual: (…, false)`
- "the result's rows, the tracking and the named refs stand in jj's order" -- `Expected: 'jj git push --bookmark wip --bookmark main --bookmark docs' Actual: 'jj git push --bookmark docs --bookmark main --bookmark wip'`
- "a remote unticked while the dry runs are out: the footer and Push track nothing on it any more" -- `Expected: ['side@origin'] Actual: ['side@origin', 'side@upstream']`
- "replanFailed answers false when another choice, not checked yet, replaced the command it waited for" -- `Expected: false Actual: <true>`
- "reports an early push that sends nothing: nobody sees the sheet that would say so" (dispose) -- `Expected: [true] Actual: []`
- Gap: "a bookmark list jj refuses…" and "a tag list jj refuses…", with a refused list read as an empty one -- `Expected: empty Actual: [(key: (tag, v1), …)]` and `Actual: [(key: (bookmark, zeta), …), …]`
- Gap: "at the bookmark and tag lists: ready with the rows in plan order…" (closed handle), with the closed handle rethrown -- `ParallelWaitError(2 errors): Bad state: RepoHandle is already closed`
- Gap: "a remote with nothing to push, then another one ticked: Push is on while their dry runs are out", with `empty` known from any plan -- `Expected: (false, true) Actual: (true, false)`
- Gap: "a git.push changed between the reads of the config and of the default remotes counts as changed", with the two reads swapped -- `Expected: empty Actual: ['jj git push']`

Model against a real worker, `push_sheet_real_worker_test.dart`:
- the early push of a name that exists (`--named`), with `&& !checking` put back into `canPush` -- `Expected: 'jj.bookmark_exists' Actual: <null>`
- Gap: "Push before the first dry runs answer runs the bare command the footer shows: origin has main", with Push off until the plans are in -- `Expected: empty Actual: [(bookmark, main)] no dry run answered`

Push beside a check, `sync_island_test.dart` (each for the window's push and for the push without the window):
- "…ends the check in the background, which asks no further remote…" -- `Expected: contains 'cancel changes origin' Actual: ['changes origin', 'jj git push …', 'changes upstream']`
- "…to origin during a Reload's check…", origin answers with a change -- `Expected: <null> Actual: <4>` and `Expected: <2> Actual: <6>`
- the same without a change -- `Expected: [] Actual: [(success, Up to date)]`
- the same with a failure -- `Actual: [(warn, Could not check origin: …)]`
- "a check that a push ended still waits for jj as a Reload starts its own: a second push's remote counts for neither", with only the current check noted -- `Expected: null Actual: <4>`
- Gap: "the Push window's push to upstream alone, which is not the default, during Reload's check of both remotes: origin's answer counts, upstream is not asked any more", with the default remotes reported in place of the chosen ones -- calls to origin and upstream `Expected: (1, 0) Actual: (1, 1)`

Skeleton and sheet, `zs_skeleton_test.dart`, `push_sheet_test.dart`:
- "one whose caller waited itself is painted in its first frame" -- `It painted nothing.`
- "the window lists what differs by name…" -- `Expected: ['push-early-bookmark-zeta', …] Actual: []`
- "an early row claims nothing…" -- `Finder returned no matching elements`
- "for 300 ms the places … then they show the Skeleton…" and "the row of @ is at its place…" -- the early row is not found
- "a click on Push sends at once exactly the command that the footer shows" and "↩ sends at once…" -- `Bad state: No element`
- "a list higher than the window scrolls; the footer stays in view at the bottom…" -- `Expected: be in range from 330 to 360 Actual: <146.0>`
- no "Checked with --dry-run" during an early push -- `Expected: no matching candidates Actual: Found 1 widget with text "Checked with --dry-run"`
- with `&& !checking` put back into `canPush`, 14 tests fail, among them "a ↩ held down since before the window opened pushes nothing; a new press does", "an early push that sends nothing…" (`Expected: length <1> Actual: []`), "jj refuses an early push…" (no `push-error`) and the test of Push on a row just ticked (`Actual: []`)
- "Push on a row just ticked: the tracking is sent at once, the push once the check ended" replaces a test that expected both at once; that one failed against the corrected stand-in -- `Expected: ['track side@origin', 'jj git push …'] Actual: ['track side@origin']`
- "while the push runs the footer says what was checked, never "Checking…" (pushed before the dry runs answered: true)" -- `Expected: no matching candidates Actual: Found 1 widget with text "Checking…"`
- Gap: the same for a checked command (`…answered: false`), with no text during every push -- `Expected: exactly one matching candidate Actual: Found 0 widgets with text "Checked with --dry-run"`

Window, `push_window_test.dart`, `app_window_coordinator_test.dart`, `zanshin_app_test.dart`:
- "Push opens one floating window at its last size, first at 560 × 640…" -- `Expected: (Size(560.0, 640.0), true) Actual: (null, true)`
- "its content never sizes the window…" -- `Expected: in range 1 to 30 Actual: <-124.0> the footer is at the bottom`; with the new first size but the follower still there `Expected: empty Actual: [Size(560.0, 640.0), Size(560.0, 740.0)] it asks for no size of its own as it opens`
- "the graph builds the Push window under its root over the graph and the windows" -- `Expected: null Actual: <true> the content never sizes the window`

Design system, `render_check.js`, step "Push, before the dry runs answer", against the bundle of the baseline commit: 7 of its 9 checks fail, for example `Push: an early row claims nothing: got 14, want 0` and `Push: the command, its check, Push on: got ["jj git push","Checked with --dry-run",false], want ["jj git push","Checking…",false]`.

Without a red run, because they show behaviour that was there before: the runner test for a position-only Push frame opened as a full one (`RunnerTests.swift`), and the three tests of the Settings window's follower.

**Checks and their outcome**

| Check | Outcome |
|---|---|
| `cargo make test-core test/worker` | 470 passed |
| `cargo make test-app test/features/sync test/features/settings test/conformance` | 842 passed, 2 failed: the set-up of `push_early_rows_test.dart` named a commit by its bookmark, which `tagSet` does not take; fixed, then 5 passed |
| `cargo make test-app test` (the whole suite, after that fix) | 5122 passed |
| `flutter test` in `packages/zanshin_ui`, with `ds_bundle_test.dart` | 679 passed |
| `cargo make --allow-private test-runner` | passed |
| `cargo make --allow-private test-dart-analyze`, `test-core-analyze`, `test-ui-analyze` | 0 findings each |
| `dart format --set-exit-if-changed --line-length 120` on `app`, `packages/zanshin_core`, `packages/zanshin_ui` | 774 files, 0 changed |
| `dart run build_runner build` in `app` | passed; only the two injection files changed |
| `bundle_check.js` | `blocks 77, differing 0, stale hashes 0` |
| `render_check.js` | first 272 passed, 1 failed ("no id is covered": the row of @ was scrolled under the footer); check adapted, then 273 passed, 0 failed |
| Push cards and UI kit in Night and Paper, in the browser | no console error of these pages; the kit's window is 560 × 640, its rows stand by name |
| Catalogue, pictures from a temporary widget test (deleted) in Night and Paper | early state at 0 ms and after 300 ms: same places, no row moves; the answered state shows the dry run's rows in the same order |

After the review's fixes, only the tests that cover the files they touched:

| Check | Outcome |
|---|---|
| `cargo make test-core test/worker/network_operation_test.dart` | 24 passed |
| `cargo make test-app` for `test/features/sync`, `test/conformance/remote_sync_conformance_test.dart` and the other test files that use `FakeRemoteSync` | 1395 passed |
| `flutter test test/design/ds_bundle_test.dart` in `packages/zanshin_ui` | 2 passed |
| `cargo make --allow-private test-dart-analyze`, `test-core-analyze` | 0 findings each |
| `dart format --line-length 120` on the 13 touched Dart files | no change left |
| `bundle_check.js` | `blocks 77, differing 0, stale hashes 0` |
| `render_check.js` | 272 passed, 1 failed ("drop menu › squash into the parent: a bookmark one ahead has diverged") while the app's tests ran beside it; alone, 273 passed, 0 failed |
| `PushDialog`'s footer in the browser | ready and unchecked "Checking…", pushing and unchecked no text, pushing and checked "Checked with --dry-run"; the same height each time |

Full run over the patched tree, after the review's fixes:

| Check | Outcome |
|---|---|
| `cargo make test-core test/worker` | 472 passed |
| `cargo make test-app test` (the whole suite) | 5139 passed |
| `flutter test` in `packages/zanshin_ui` | 679 passed |
| `cargo make --allow-private test-dart-analyze`, `test-core-analyze`, `test-ui-analyze` | 0 findings each |
| `dart format --set-exit-if-changed --line-length 120` on `app`, `packages/zanshin_core`, `packages/zanshin_ui` | 785 files, 0 changed |
| `bundle_check.js` | `blocks 77, differing 0, stale hashes 0` |
| `render_check.js` | `render checks: 273 passed, 0 failed` |
| `test-runner` | not repeated: `app/macos/` has not changed since it passed |

No Rust file changed, so no cargo tests, clippy, codegen or parity oracle ran. The app itself was not started.

### Measured openings (2026-12-16, after the story loop)

No opening has a pause any more. Measured with Ralph at the Mac, in a profile copy with its own bundle id, built from `c9850470` with temporary timeline events, in the Zanshin repository: 15 unpushed commits, 6 rows. All times are in ms. "Pause" is the time from the window's first frame to the first frame with rows, the other times count from the click.

| Trigger, 5 openings each | Pause | First frame | Rows | Dry runs' rows | Pause in Story 14.101 |
|---|---|---|---|---|---|
| After 30 s of rest | 67–76 | 30–34 | 96–110 | 204–220 | 168–207 |
| Right after the start | 67–86 | 33–39 | 101–124 | 217–232 | 580–1353 |
| After a switch from Finder | 68–87 | 17–30 | 86–114 | 189–212 | 1252–1533 |

- **The remote check:** in all 10 openings after a start or a switch it was running at the click, for another 1.3 to 1.7 s. No dry run waited for it, and the log has no such record.
- **The reads:** the bookmarks took 10 to 23 ms, the tags 20 to 32 ms. They run together.
- **The Skeleton** had no time to show: the dry runs' rows came before its 300 ms.
- **Different from Story 14.101:** the window was on the large external display instead of the laptop's, 15 commits were unpushed instead of 122, and after a switch the click came 0.3 s after the app turned active instead of about 0.65 s. Story 14.101 counted its pause from the first build, which is 3 to 11 ms earlier than the first frame.
- **Not measured:** a push before the dry run answers.

## Auto Run Result

Status: built

The Push window opens at its last size (first 560 × 640) and never asks for a size of its own. It lists the bookmarks and tags that differ at once, from jj's lists, with their ids. Push and ↩ send the command of the footer without waiting for its dry run. A dry run and a push no longer wait for a running check of the remotes.

**Files changed**
- `packages/zanshin_core/lib/src/worker/`: a running check holds back only the next check, a fetch, `fix` and the close; the record of a long wait counts only that check. `docs/ffi-abi.md` says the same.
- `app/lib/src/features/sync/push_early_rows.dart` (new): which refs differ per remote, from the bookmark and tag lists.
- `push_sheet_model.dart`, `push_sheet.dart`: the early rows, jj's order, Push on before the check, the end of an early push, the scrolling body over a fixed footer.
- `sync_model.dart`, `remote_sync.dart`: a push ends the automatic check, and a check drops the answer of a remote that was pushed to; the new lists and `git.push`.
- `push_window.dart`, `app_windows.dart`, `app_module.dart`, `features/settings/*height*.dart`, `WindowFrameStore.swift`: a window with a fixed size and a kept frame; the height follower serves only Settings.
- `packages/zanshin_ui/lib/src/controls/zs_skeleton.dart`: `waits` turns the built-in wait off.
- `app/widgetbook/`: the early state and the new window size.
- Design system: `PushDialog` (`preview`, `skeletons`, `checking`), its cards, prompts and readme, the kit, the bundle, and 12 render checks.
- Tests and stand-ins beside each of these; the witnesses are listed above.

**Review:** 42 findings, 4 lenses. Patched: 6 entries of medium and 9 of low. Four of the medium ones were missing tests, one was the stand-in's order, one a defect: an early push could track a ref on an unticked remote. Deferred: 3 items, see `deferred` in the frontmatter. Rejected findings have their reason in the triage log; the ones with a real effect are:
- A Reload waits for an answer it drops, and says nothing when the only remote was pushed to (REQ-08, matrix).
- The automatic check ends also when jj refuses the push (REQ-07).
- An early push misses a default remote that moved without `git.push`.
- The early row of a conflicted bookmark looks like a deletion until the dry run answers.

**Follow-up review:** not recommended. Six medium entries were patched, but each fix was seen red without its change, the whole suites passed afterwards, and no specific unverified risk is left that a second review could settle. What is open needs the running app.

**Verification:** see "Verification notes". Over the patched tree: 472 worker tests, 5139 app tests, 679 `zanshin_ui` tests, 0 findings in three analyze steps, format unchanged, bundle in step, 273 render checks. The full gate did not run (the story loop runs it).

**Residual risks**
- Settled on 2026-12-16, see "Measured openings": nobody had seen the pause gone in the running app; the measured openings were deferred to Ralph. The record of a blocked size call cannot appear for the Push window any more, as the window makes no such call. So its absence proves nothing: the time from the first frame to the rows must be measured.
- Where the Push window was open before this change, its frame is stored already: the first opening then takes that size, not 560 × 640 (runner test).
- Two worker tests measure real time against the 500 ms of the log record. They passed under load, but a very slow machine could fail them.
- The changed design system is not published to claude.ai; Ralph does that.
