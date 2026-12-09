---
title: 'A running push can be stopped, and the message says that the server may already have taken it'
type: feature
ticket: 68
created: '2026-12-09'
status: done
baseline_revision: '1260dba06a36f6dacf799ce52c1fcbfe50bb289f'
route: full
route_source: auto
risk: medium
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - _bmad-output/project-context.md
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-a-running-push-can-be-stopped-and-the-message-says-that-the.md
  - _bmad-output/implementation-artifacts/design_system/components/push/PushDialog.prompt.md
warnings: [oversized]
deferred:
  - summary: >-
      Question for Ralph: the approved stop text reads "A Fetch shows what origin and upstream has." with two or more remotes; keep it, or say "have" (an ICU plural on the number of remotes) or reword it.
    evidence: |-
      Ticket 14.68, criterion 3, fixes the words verbatim (decision of 2026-12-09), so the run kept them. Two review lenses flagged the grammar with several remotes. The text is `pushStopped` in app/lib/l10n/app_en.arb; the Push window's note and the island's toast both use it.
    location: >-
      app/lib/l10n/app_en.arb (pushStopped)
    severity: low
    resolved: >-
      2026-12-09 — decided (Ralph): an ICU plural, "has" for one remote, "have" for several; fixed after the loop.
---

<intent-contract>

## Intent

**Traces:** R18

**Problem:** A running push cannot be stopped: the Push window's Cancel and Esc do nothing while it runs, and a push the delete sheet runs "now" has no stop either. A push that waits for a login dialog or a slow server holds the window until git gives up, and nothing tells the user that a remote may already have taken refs that jj never recorded.

**Approach:** While the window's push runs, Cancel reads "Stop" and Cancel or Esc stops it through the existing cancel (`NetworkOperation.cancel`); the window goes back to ready, plans again, and shows a note naming the remotes the push reached, with a Fetch from those remotes. The island's Push button stops a push that runs without the window, like Fetch in Story 14.67, and the toast gives the same words.

## Boundaries & Constraints

**Always:**

- The ticket's criteria 1–7 hold with their texts, verbatim (R18).
- A remote counts as reached when its `PushRemote.finished` is true or its `PushRemote.error` is set (git ran for it and was killed); no other remote is named.
- A stop the bridge got too late (the push ends without `PushFailureKind.cancelled`) is no stop: the push reports as today.
- A cancel that is not the user's (leaving the project, dispose) behaves as today.
- All user-facing text goes through `app/lib/l10n/app_en.arb` (then `flutter gen-l10n` in `app/`; for `zanshin_ui` its own ARB if a string is added there). Comments name no story or ticket.
- Design-system changes go to the repo files under `_bmad-output/implementation-artifacts/design_system/` only.
- Files are edited with Edit/Write, never through sed, perl, python or heredocs in Bash.
- Checks and subagents run in the foreground, in the same turn (raise the timeout); only the catalogue app runs in the background, and it is stopped at the end. The implementer does not commit: the workflow commits at its end, on `main`.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**

- Taking back refs a server already has; any change in `crates/` (the bridge already cancels a push and records nothing for it); stopping Reload or Fetch differently (Story 14.67); a change to what a push that is not stopped does and says, or to Cancel and Esc while no push runs; publishing to claude.ai.
- Fixing the five known failures of `app/test/features/home/home_page_test.dart` (see the 14.67 plan's Implementation Notes). No further test there may fail.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test it <module>::`), `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and for each touched Dart package: tests (`cargo make test-app <path>` for `app`, `cargo make test-core <path>` for `packages/zanshin_core`, `flutter test` for others), the analyze step `cargo make --allow-private test-<pkg>-analyze` (`<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`), and `dart format --set-exit-if-changed`. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R18 | Stop while git runs | window push to origin and upstream; origin done, git runs for upstream; Cancel (pointer, Space/↩, VoiceOver) or Esc | push cancelled; window ready, plans again; note "Push stopped. origin and upstream may already have taken some refs; jj recorded none of them. A Fetch shows what origin and upstream has." | no error note, no `pushError` |
| R18 | Stop at the first remote | git runs for origin, upstream not reached | note names origin only | – |
| R18 | Stop before git ran | push waits behind a check (or still reads the default push remotes, or runs its tracks) | push never starts; note "Push stopped. Nothing was sent." | tracking that ran stays |
| R18 | While pushing | – | Cancel reads "Stop", VoiceOver name "Stop the push"; ⌘W and the red button do nothing | – |
| R18 | Stop too late | push finished before the cancel landed | as today: full success closes the window, partial shows done | – |
| R18 | Fetch from the note | note names origin and upstream | `jj git fetch --remote origin --remote upstream` through the project's fetch (progress, toast, stop); the window plans again after it | its failure shows as a fetch failure does |
| R18 | Push without the window | delete sheet's "now" push runs | island Push busy; tooltip "Pushing…" then "Click to stop.", name "Stop the push"; press (pointer, key, VoiceOver) stops it; neutral toast with the criterion 3 or 4 text | no warn or error tone |
| R18 | Real worker | two remotes r1, r2, git slow for r2; stop while r2's git runs | note names r1 and r2; r1 has the ref; no operation recorded | – |

</intent-contract>

## Code Map

App, `app/lib/src/features/sync/`:

- `push_sheet_model.dart` -- `cancel()` (:565, returns while pushing), `cancelRunning()` (:586, `_cancelled`), `push()` (:506; the `_cancelled` check after `_goesElsewhere`, none after the tracks), `_pushFailed`, `_replan`/`load`, `_fetch` (AsyncCallback, the Fetch fix-it `fetchAndReplan`), `_fix`. A cancelled push answers data: `result.failure?.kind == PushFailureKind.cancelled`; today it goes to `PushSheetPhase.done`.
- `push_sheet.dart` -- `_Body` notes (:397-401, `push-error`), `_DoneNote`, `_Footer` (:1289), `_FooterActions` (:1391; Cancel `push-cancel` disabled while pushing), Esc binding (:90 → `model.cancel`), `_Note`. Class docs (:20-25) and `push_window.dart` docs (:32-33) state the old rule: update them.
- `push_window.dart:118` -- close handler (⌘W, red button) calls `_sheet?.cancel()`: must do nothing while pushing once `cancel` stops.
- `sync_model.dart` -- `pushNow` (:452; cancelled → `_cancelled(_pushRefusedEntry)`), `stopFetch` (:397, the pattern), `fetch()` (:346; `canFetch` needs `fetchRemotes`), `openPush` builds the sheet with `fetch: fetch`, `_fetchFailedEntry` Retry, `_fetchStoppedEntry` (neutral toast pattern). Class doc lists the rules: update it.
- `sync_island.dart` -- `_PushButton` (:146); `_FetchButton` is the stop pattern (`busy`, `onStop`, label, tooltip lines).
- `remote_sync.dart` -- `RemoteSync.fetch()` / `RepoRemoteSync.fetch()`; `RepoHandle.gitFetch(remotes: NamedFetchRemotes(patterns))` (bare words are globs: pass `exactNamePattern` names, `graph_actions.dart`).
- `shell/shell_toasts.dart:895` -- `toastList` joins spans with `toastListComma`/`toastListAnd`; a plain-string twin fits beside it.
- `app/lib/l10n/app_en.arb` -- `pushSheetCancel` (:2897), `syncClickToStop`/`syncFetchStop` (:2685), `menuFetch`.

UI package: `packages/zanshin_ui/lib/src/controls/zs_button.dart:139` -- semantics label is `label`; the Stop button needs a VoiceOver name other than its text (an optional semantic label).

Bridge, read only: `crates/zanshin-jj/src/push.rs:2400-2466` (checkpoint before each remote, a killed git is `Cancelled`, nothing recorded), `:2236` (`finished`/`error` per remote); `crates/zanshin-jj/tests/it/network_cancel.rs:366-489`. Worker: a cancel of a queued push starts it with a cancelled token (`_NetworkScheduler.cancel`, `zanshin_worker.dart:5597`); signing before the push may still write "sign commits before push".

Tests: `app/test/helpers/fake_remote_sync.dart` (`push` cancel answers `pushResult({})`: no remote reached even while git "runs" — the real push names the running remote; `fetch()` logs `fetch`), `app/test/conformance/remote_sync_conformance_test.dart` (`callCases`, slow-git wrapper, `_ralphsRepo`), `push_sheet_test.dart` (`_Rig`, `open`; :475 "Esc while pushing … do nothing" changes), `push_window_test.dart:183` (changes: Esc stops, red button still nothing), `push_sheet_model_test.dart:147-152` ("inert while pushing" changes), `sync_island_test.dart:416-482` (stop group, `rig.heard`, `rig.said`), `remote_sync_test.dart` (real worker, `repo(remotes:)`, `opHeads()` at :227), `push_sheet_real_worker_test.dart`. Every `PushSheetModel(…, fetch: () async {})` site follows a changed `fetch` type.

Catalogue: `app/widgetbook/folders/sync.dart` (`_SheetModel` :727, `_IslandStates` :581).

Design system: `components/push/PushDialog.prompt.md`; `readme.md`'s dated lines.

## Tasks & Acceptance

**Execution:**

- [x] baseline -- run `cargo make test-app test/features/home/home_page_test.dart` before any change and note the failing tests by name.
- [x] `app/test/helpers/fake_remote_sync.dart`, `app/test/conformance/remote_sync_conformance_test.dart` -- conformance cases "a push cancelled while git runs reaches the remote git ran for" (reached = `['origin']`) and "a push cancelled while it waits behind a check reaches no remote" (real side: a held check, the push queued behind it, cancel both); correct the fake (a running push's cancel answers the request's plan with the remote git ran for marked `error`, earlier remotes `finished` per a fake knob; a waiting one reaches none); `fetch({remotes})` logged with its remotes. See the first case fail against the old fake.
- [x] `packages/zanshin_ui/lib/src/controls/zs_button.dart` + its test -- an optional VoiceOver name in place of `label`.
- [x] `app/lib/l10n/app_en.arb` -- the texts (Design Notes), `flutter gen-l10n`.
- [x] `app/lib/src/features/sync/remote_sync.dart`, `sync_model.dart` -- `fetch` with optional remotes (exact patterns); `stopPush`, the pushing state the island reads, the neutral stop toast; class doc.
- [x] `app/lib/src/features/sync/push_sheet_model.dart` -- the stop: `cancel` while pushing, the reached remotes, the note's state, back to ready and plan again, the note's Fetch; a `_cancelled` check before the push starts after the tracks.
- [x] `app/lib/src/features/sync/push_sheet.dart`, `push_window.dart` -- Stop button, the note with its Fetch above the buttons, ⌘W/red button inert while pushing; docs.
- [x] `app/lib/src/features/sync/sync_island.dart` -- the Push button's stop state.
- [x] `app/test/…` -- every row of the matrix; the widget tests drive the controls (tap, Space/↩, VoiceOver `SemanticsAction.tap`, Esc) and read them; adapt the existing tests that pinned the inert Cancel/Esc.
- [x] `app/test/features/sync/remote_sync_test.dart` -- real worker: two remotes r1, r2 (`git.push = ["r1", "r2"]`, `--all`), a slow `git.executable-path` wrapper that marks and sleeps only for r2; `PushSheetModel.cancel()` once r2's git runs: phase ready, note names r1 and r2, the op heads unchanged, r1's bare repo has `main`.
- [x] `app/widgetbook/folders/sync.dart` -- a Push window state with the stop note, and the island while a push runs.
- [x] design system -- `PushDialog.prompt.md`: the Stop state and the note; one dated line in `readme.md`.

**Acceptance Criteria:**

- R18: WHILE the window's push runs, the system shall label Cancel "Stop" with the VoiceOver name "Stop the push", and a press by pointer, keyboard or VoiceOver, or Esc, shall stop the push.
- R18: WHILE the window's push runs, ⌘W and the red window button shall do nothing.
- R18: WHEN a stopped push ends, the system shall make the window ready, plan again, and allow another push without closing the window.
- R18: WHEN a push the user stopped had reached remotes, the system shall show the criterion 3 note naming exactly those remotes; WHEN it had reached none, "Push stopped. Nothing was sent."
- R18: WHEN the user clicks the note's Fetch, the system shall fetch from the named remotes as the island's Fetch does and plan the window again.
- R18: WHEN a push is stopped, jj shall record no operation for it (real worker).
- R18: WHILE a push without the window runs, the island's Push button shall be busy, say "Click to stop." in its tooltip and stop the push on a press; the toast shall be neutral with the criterion 3 or 4 text.

## Implementation Notes

- **Sheet** (`push_sheet_model.dart`): `cancel()` while pushing sets `_stopping` and calls `cancelRunning()`. `push()` resets `_stopping` and `stopped`, and throws `jj.cancelled` after the tracks too (`_throwIfCancelled`). The user's stop ends in `_stoppedAt(reached)`: phase ready, `stopped` set, then `_reloadDue ? load() : _replan()`. That covers both a `PushFailureKind.cancelled` result and the sheet's own `jj.cancelled` before the push (reached = none). The same result without `_stopping` keeps today's path. The end of `push()` moved to `_pushEnded` (lint: `push` was over 50 lines). `reachedRemotes(result)` is the one helper both surfaces use. `fetchStopped()` runs the sheet's fetch with the remotes in `stopped`.
- **Fetch type:** the sheet's fetch is now `ProjectFetch = Future<void> Function({List<String>? remotes})`. `RemoteSync.fetch({remotes})` passes `NamedFetchRemotes(remotes.map(exactNamePattern))`, else `DefaultFetchRemotes`. `fetchCommand(remotes)` builds the shown command. `SyncModel.fetch({remotes})` needs no default fetch remote when it has remotes, and its failure's Retry fetches the same remotes with the same command.
- **Sync model:** `pushing` (the push without the window runs), `stopPush()` (cancels it and marks the user's stop). A cancelled result after that shows a neutral toast (`ZsToastTone.success`, as the Fetch stop does) with `pushStoppedText`. Without the user's stop the leaving path is unchanged.
- **View:** while pushing, Cancel reads "Stop", has the VoiceOver name "Stop the push" (new `ZsButton.semanticLabel`) and stays enabled. The note `push-stopped-note` sits in the footer above the buttons, with a `push-stopped-fetch` chip when remotes were reached. The tooltip is `syncFetchTooltip` over `jj git fetch --remote …`. The window's close handler does nothing while pushing. The island's Push button is `busy` with `onStop: stopPush`, named "Stop the push", tooltip "Pushing…" / "Click to stop." over `jj git push`.
- **Strings:** `pushSheetStop`, `pushStopName`, `pushStopped`, `pushStoppedNothing`, `syncPushing`; `toastListText` (plain-string twin of `toastList`) in `shell_toasts.dart`.
- **Fake:** a held push's cancel answers the request's plan: the first `pushRemotesDone` remotes that send something are `finished`, the next has `error`, nothing is recorded. One cancelled while it waits for its turn reaches none. `fetch({remotes})` logs `fetch <remotes>`.
- **Catalogue:** push-sheet states `Pushing` and `Stopped` (origin and upstream; the demo push runs until it is stopped, then answers with origin finished and upstream killed). The island states got a row whose push without the window runs.
- **Review fixes:** the cancel check also runs before each track, so a stop during the first track runs no later track. A fetch from named remotes clears only those remotes' changes from the badge (`_changesBesides`). The conformance repo builder takes `moreRemotes`; the real call cases get `upstream`. The fake answers a fetch from named remotes with those remotes.
- **Side effect to know:** the after-tracks `_cancelled` check also applies to `cancelRunning()` from leaving the project. A push the project left while its tracks ran now stops before git instead of running on after the leave. It ends in `_pushFailed` with `jj.cancelled`, as the existing check after the default remotes already does.

## Plan Change Log

## Review Triage Log

### 2026-12-09 — Review pass
- verdicts: 29 findings — high 0, medium 9, low 17, false 3, maybe-false 0
- findings:
  - `[medium]` `[patch]` (blind) A Stop during the first of several tracks lets the later tracks run and write operations; the cancel is checked only after the loop — fixed: `push()` checks for the cancel before each track too; witness "a stop during the first of two Tracks: the second Track and the push never run" (red: `Actual: ['track side@origin', 'track docs@origin']`)
  - `[low]` `[reject]` (blind) The stop note stays after its own Fetch — the Design Notes keep the note until the next push on purpose: its text stays true (jj recorded none), and a fetch that fails must not drop it; the fetch's own toast reports its result.
  - `[medium]` `[patch]` (blind) A fetch from named remotes clears the badge counts of every remote — fixed: a fetch with remotes drops only their entries (`_changesBesides`); witness "a fetch from named remotes clears only their changes: the badge keeps the others" (red: `Expected: ['upstream'] Actual: []`)
  - `[low]` `[reject]` (blind) The island's stop toast has no Fetch action — criterion 7 asks only for the message of criterion 3 or 4; the Fetch button sits beside it.
  - `[low]` `[reject]` (blind) `sync_model.dart` imports `push_sheet.dart` for `pushStoppedText` — same feature folder, `layers_test.dart` passes; no caller breaks.
  - `[low]` `[reject]` (blind) The note's Fetch chip can look enabled while `SyncModel` refuses — needs a stale working copy while the sheet is ready; a push without the window cannot run while the sheet is open (`_pushNowDeclined`); rare, and the fix needs new plumbing.
  - `[low]` `[reject]` (blind) "A Fetch shows what origin and upstream has" — the ticket fixes the words verbatim (Ralph's decision of 2026-12-09); named as a residual risk for Ralph.
  - `[low]` `[reject]` (blind) The island's Push hides the running command and progress — criterion 7 asks for busy and "Click to stop."; the tooltip keeps `jj git push` as before.
  - `[low]` `[reject]` (blind) The real-worker slow-git wrapper may leave `sleep` behind — test-only; the cancel kills git's process group (`crates/zanshin-jj/src/cancel.rs`), the Rust tests use the same wrapper shape, and the test passed in time.
  - `[low]` `[reject]` (blind) A pressed Stop gives no feedback; a second press cancels again — the cancel is idempotent, Fetch's stop of Story 14.67 behaves the same.
  - `[medium]` `[patch]` (blind) Leaving the project while tracks run is a changed behaviour with no test — fixed: test in `push_sheet_model_test.dart` (leaving while a track runs: no push, ready, `pushError` `jj.cancelled`, no note), red with the check taken back
  - `[low]` `[reject]` (blind) The "closing never stops a push" rule lives in the window's close handler — it is the only caller that closes; Esc and Cancel are meant to stop.
  - `[low]` `[reject]` (blind) `toastListText` test sits between `setUp` and `tearDown` — cosmetic.
  - `[low]` `[reject]` (blind) `({remotes}) async {}` written over three lines in one test — `dart format`'s output; cosmetic.
  - `[low]` `[reject]` (blind) `@syncPushing` names its one caller — accurate today; cosmetic.
  - `[medium]` `[patch]` (edge) Same as the first: tracks after a Stop — fixed: `push()` checks for the cancel before each track too; witness "a stop during the first of two Tracks: the second Track and the push never run" (red: `Actual: ['track side@origin', 'track docs@origin']`)
  - `[medium]` `[patch]` (edge) Same badge clearing on a named fetch — fixed: a fetch with remotes drops only their entries (`_changesBesides`); witness "a fetch from named remotes clears only their changes: the badge keeps the others" (red: `Expected: ['upstream'] Actual: []`)
  - `[low]` `[reject]` (edge) Fetch chip enabled while `SyncModel` refuses — as above.
  - `[low]` `[reject]` (edge) "has" with two remotes — as above, verbatim text.
  - `[medium]` `[patch]` (verification-gap) `RepoRemoteSync.fetch(remotes:)` is never run against the real worker — fixed: conformance call case "a fetch from a named remote fetches only that remote" on both sides; the fake was wrong (`Actual: ['origin']`) and now answers with the named remotes
  - `[medium]` `[patch]` (verification-gap) The island's "Push stopped. Nothing was sent." toast is never exercised — fixed: test "stopPush while the push waits behind a check: the neutral toast says nothing was sent" (red: `Expected: ZsToastTone.success Actual: <null>`)
  - `[false]` `[reject]` (intent) The window's stop is tested against the fake only — the fake's push-cancel rule has conformance cases run against the real worker too ("reaches the remote git ran for", "reaches no remote"), and the real-worker model test covers two remotes.
  - `[low]` `[reject]` (intent) "sign commits before push stays" has no test — bridge behaviour this change does not touch (`crates/` untouched); Rust tests own it.
  - `[false]` `[reject]` (intent) Criterion 4's Given is tested only in the window against the fake — the conformance case "a push cancelled while it waits behind a check reaches no remote" runs against the real worker; the window test reads the text.
  - `[medium]` `[patch]` (intent) The island's "Nothing was sent" toast is untested — fixed: test "stopPush while the push waits behind a check: the neutral toast says nothing was sent" (red: `Expected: ZsToastTone.success Actual: <null>`)
  - `[low]` `[reject]` (intent) ⌘W has no own test — it runs the same close handler as the red button (`AppWindows.setCloseHandler`), which is tested.
  - `[low]` `[reject]` (intent) No test changes the choices before pushing again — the sheet is ready and `toggle`/`setMode` only check `_busy`; the push-again test shows it is ready.
  - `[medium]` `[patch]` (intent) Leaving while tracks run changed without a test — fixed: test in `push_sheet_model_test.dart` (leaving while a track runs: no push, ready, `pushError` `jj.cancelled`, no note), red with the check taken back
  - `[false]` `[reject]` (intent) Extra surfaces (`ZsButton.semanticLabel`, Retry with named remotes) — not defects; both serve criteria 1 and 5.

### 2026-12-09 — Review pass (follow-up: the Witnesses against their tests)
- verdicts: 26 findings — high 0, medium 2, low 23, false 1, maybe-false 0
- findings:
  - `[low]` `[reject]` (blind) "A Fetch shows what origin and upstream has" — carried: the ticket fixes the words verbatim; the question for Ralph stays in `deferred`.
  - `[low]` `[reject]` (blind) `sync_model.dart` imports `push_sheet.dart` for `pushStoppedText` — carried: same feature folder, `layers_test.dart` passes.
  - `[low]` `[reject]` (blind) The island's stop toast has no Fetch action — carried: criterion 7 asks only for the text.
  - `[low]` `[reject]` (blind) The note is a warn note, the toast uses `ZsToastTone.success`, the docs say "neutral" — the toast follows the Fetch stop of Story 14.67 (`_fetchStoppedEntry`, same tone); `ZsToastTone` has no neutral tone, and "neutral" in the docs means no warn or error tone; no user meets a defect.
  - `[low]` `[reject]` (blind) The island's tooltip keeps `jj git push` while a longer command runs — carried: criterion 7 asks for busy and "Click to stop."; the tooltip is as before.
  - `[low]` `[reject]` (blind) Nothing shows that a stop is under way; a second Esc after the stop ended closes the window — carried in part (the cancel is idempotent, Fetch's stop behaves the same); Esc in a ready window closes it, as it always did.
  - `[false]` `[reject]` (blind) A stop that comes too late is ignored without a word — the intent asks for exactly that: "the push reports as today" (Boundaries, matrix row "Stop too late").
  - `[low]` `[reject]` (blind) The note hides that Tracks were recorded — the text is the ticket's, verbatim; "none of them" refers to the refs, and the sheet plans again after the stop, so the Tracks show.
  - `[low]` `[reject]` (blind) The note stays after its own Fetch — carried: kept until the next push on purpose.
  - `[low]` `[reject]` (blind) The slow-git wrapper may leave `sleep 30` behind — carried: test-only.
  - `[low]` `[reject]` (blind) The named-fetch conformance case may only echo the request; the exact pattern is untested with glob characters — the real side failed with `DefaultFetchRemotes` (`Actual: ['origin']`), so it reads what was fetched; git's ref-name rules forbid `*`, `?` and `[` in a remote name, so a bare and an exact pattern fetch the same remotes and no test can tell them apart.
  - `[low]` `[patch]` (blind) Behaviour without a test: the note's Fetch chip off while a fetch runs, `fetchStopped`'s guards, `stopPush` with no push, the close handler outside pushing, a toast naming several remotes — patched the chip: "the note's Fetch …" now holds the fetch and reads the chip off (red with `!model.fetching` taken back: `Expected: null Actual: <Closure: (bool) => void>`). The rest is no finding: `fetchStopped`'s guards cannot be reached through the chip (off while busy or fetching, absent with no remote), `stopPush` with no push changes nothing a test could read (the next `pushNow` resets the flag), "the red button cancels" (`push_window_test.dart`) pins the handler outside pushing, and `toastListText` is tested for several names.
  - `[low]` `[reject]` (blind) `toastListText` repeats `toastList`'s loop; the island tooltip joins with commas — cosmetic; the test pins that both agree, and the comma tooltip is older code.
  - `[low]` `[reject]` (edge) A Stop while `_goesElsewhere` reads `git.push`, after `git.push` changed outside the app, plans again with stale defaults — needs both within one short config read; the next Push runs `_goesElsewhere` again and loads; the fix adds a branch.
  - `[low]` `[reject]` (edge) The island's stop toast has no Fetch action — carried, as above.
  - `[low]` `[reject]` (edge) A `stopPush`, then leaving before the push ends, shows the stop toast during the switch — the Fetch stop of Story 14.67 does the same (`_fetchStopped` shows at once); the user did stop it, and `_show` passes `live: !_disposed`.
  - `[low]` `[reject]` (edge) The note's Fetch chip looks enabled while `SyncModel` refuses (stale working copy) — carried.
  - `[medium]` `[patch]` (verification-gap) The too-late tests answer with a recorded success, so neither can fail on the `PushFailureKind.cancelled` check — patched: "a stop that comes too late on a partial push is no stop: the sheet shows the partial push" (`push_sheet_model_test.dart`) and "a stopPush that comes too late on a failed push changes nothing: the error toast" (`sync_model_test.dart`), both red with the kind check taken back.
  - `[low]` `[reject]` (intent) Leaving while tracks run now stops before git, against "a cancel that is not the user's behaves as today" — known side effect, tested ("leaving while a Track runs …") and named to Ralph as a residual risk; going back would run tracks and git after the project was left.
  - `[medium]` `[patch]` (intent) Same as the verification-gap finding: the too-late tests cannot fail on the kind check — patched with the same two tests.
  - `[low]` `[patch]` (intent) `push_window_test.dart` "while pushing Esc stops the push …" is listed with no failure seen — patched: seen red with `cancel()` inert while pushing (`Expected: contains 'cancel jj git push'`); recorded under Witnesses.
  - `[low]` `[patch]` (intent) The Stop group in `push_sheet_test.dart` failed only at the shared label assertion; no press path was seen failing on its own — patched: with the label kept and the button's press doing nothing, the click, Space and VoiceOver cases fail at `rig.sync.log[before]` (`RangeError … 0..12: 13`) while Esc passes; with `cancel()` inert, Esc fails too; recorded under Witnesses.
  - `[low]` `[reject]` (intent) `exactNamePattern` has no witness — as the blind finding above: no remote name can hold a glob character, so nothing observable changes.
  - `[low]` `[patch]` (intent) The `!_disposed` guard in the push's catch (a Stop, then dispose) has no test — patched: "after a Stop while a Track runs: no note and nothing planned any more" (`push_sheet_model_test.dart`, dispose group), red without the guard (`Expected: null Actual: []`).
  - `[low]` `[reject]` (intent) `fetchStopped`'s guard (nothing while busy or fetching) has no test — not reachable through the chip, which is off then (now witnessed for fetching).
  - `[low]` `[reject]` (intent) Surfaces: the real-worker test reads `model.stopped`, not the note; ⌘W and ↩ are not driven; the island is tested against the fake — the note's text for two remotes is read in the widget tests, whose fake rule has conformance cases against the real worker; ⌘W shares the red button's handler (carried); ↩ is a named residual risk.

## Design Notes

**One stop, two surfaces.** The sheet keeps whether the user stopped (apart from `_cancelled`, which leaving sets too). A push result with `PushFailureKind.cancelled` after the user's stop, or the `jj.cancelled` the sheet throws itself before the push, ends in ready with the note; the same result without the user's stop keeps today's path. After the stop the sheet plans again as `_pushFailed` does (`_reloadDue ? load() : _replan()`): signing or tracking may have written an operation. The note stays until the next push.

**Reached remotes**, one helper both surfaces use: `result.remotes` where `finished || error != null`, in result order; joined "a, b and c" through `toastListComma`/`toastListAnd`.

**Fetch from the note** goes through the sheet's `fetch` callback, which takes optional remotes (`SyncModel.fetch(remotes:)`); a fetch with remotes needs no default fetch remote, and its Retry fetches the same remotes. `SyncModel.fetch` already plans the open sheet again in its `finally`.

**New words:** "Stop" (Cancel while pushing), "Stop the push" (VoiceOver name of that button and of the island's Push while it runs), "Pushing…" (the island tooltip's first line, then `syncClickToStop`), "Push stopped. {remotes} may already have taken some refs; jj recorded none of them. A Fetch shows what {remotes} has.", "Push stopped. Nothing was sent.", the note's button "Fetch" (`menuFetch`), its tooltip command `jj git fetch --remote …`.

## Verification

**Commands:**

- `cargo make test-app test/features/sync` / `test/conformance/remote_sync_conformance_test.dart` / `test/features/home` / `test/widgetbook` / `test/l10n` / `test/architecture` -- expected: green, but for the five known failures of `home_page_test.dart`; then the whole `cargo make test-app` once, with no other new failure
- `flutter test` in `packages/zanshin_ui` -- expected: green
- `cargo make --allow-private test-dart-analyze`, `cargo make --allow-private test-ui-analyze` -- expected: no finding
- `dart format --set-exit-if-changed` over `app` and `packages/zanshin_ui` -- expected: unchanged

**Manual checks:**

- The catalogue (`flutter run -d macos -t widgetbook/main.dart` from `app/`, Marionette `zanshinCatalogue.open`): the Push window with the stop note and the Stop button, the island while a push runs; compared with the DS push card.

### Verification notes

**Baseline:** `cargo make test-app test/features/home/home_page_test.dart` before any change: 61 tests, all passed. The five known failures did not occur.

**Checks (2026-12-09, all after the last code change unless noted):**

- `cargo make test-app test/features/sync test/conformance/remote_sync_conformance_test.dart test/features/home test/widgetbook test/l10n test/architecture test/features/shell/shell_toasts_test.dart`: 1083 passed. The first run failed in `test/widgetbook/catalogue_smoke_test.dart` "sync/push-sheet/stopped builds …" (a pending `Future.delayed` timer in the demo). The fix: the demo waits for its push to start. Then `cargo make test-app test/widgetbook`: 595 passed. `test/features/sync` again after the last test was added: 320 passed.
- `cargo make test-app` (whole suite): 4039 passed, no failure.
- `flutter test` in `packages/zanshin_ui`: 615 passed.
- `cargo make --allow-private test-dart-analyze`: 0 findings (after moving `_pushEnded`/`_throwIfCancelled` below the public methods for `member_ordering`). `cargo make --allow-private test-ui-analyze`: 0 findings.
- `dart format --set-exit-if-changed app packages/zanshin_ui`: 0 changed.
- `crates/` untouched (`git diff --quiet -- crates`).
- Manual check: ran the catalogue (`flutter run -d macos -t widgetbook/main.dart`) and used Marionette `zanshinCatalogue.open`.
  - `sync/push-sheet/stopped`: the warn note above Cancel/Push reads "Push stopped. origin and upstream may already have taken some refs; jj recorded none of them. A Fetch shows what origin and upstream has.", with a quiet Fetch chip. Cancel is back, and the command is unchanged.
  - `sync/push-sheet/pushing`: the progress bar, "Pushing to origin, upstream…", Stop (enabled) beside the busy gold Push, and the chips off.
  - `sync/sync-island/states`: the new row shows Push busy (spinner) with Fetch off, like the Fetch-busy row above it.
  - The layout matches the DS push card's footer (note → buttons). The DS card has no stop state of its own. `PushDialog.prompt.md` now describes it.
  - The app was stopped afterwards.

**Re-run by the workflow after the handoff (2026-12-09):** `cargo make test-app test/features/sync test/conformance/remote_sync_conformance_test.dart test/features/shell/shell_toasts_test.dart`: 404 passed; `cargo make test-app test/widgetbook test/l10n test/architecture test/features/home`: 680 passed; `test-dart-analyze` and `test-ui-analyze`: 0 findings; `dart format --set-exit-if-changed` in `app` (lib, test, widgetbook) and `packages/zanshin_ui`: 0 changed; `flutter test` in `packages/zanshin_ui`: 615 passed. Matrix audit: every row has a covering test that ran.

- Review fixes: `cargo make test-app test/conformance/remote_sync_conformance_test.dart test/features/sync/push_sheet_model_test.dart test/features/sync/sync_model_test.dart`: 180 passed; `sync_model_test.dart` again after the lint refactor: 74 passed. `test-dart-analyze`: 0 findings. `dart format --set-exit-if-changed app`: 0 changed.

**Witnesses** (each seen failing without its change; the change was then put back):

- `packages/zanshin_ui/test/controls/zs_button_test.dart` "a semanticLabel is the VoiceOver name in place of the label, which it still shows": compile error "No named parameter with the name 'semanticLabel'".
- `remote_sync_conformance_test.dart` "a push cancelled while git runs reaches the remote git ran for" and "a push cancelled while it waits behind a check reaches no remote", against the old fake: `Expected: ['origin'] Actual: []`. The real worker passed both. They pass against the corrected fake.
- `push_sheet_model_test.dart` group "Stop (Cancel or Esc while the push runs)", with the old inert `cancel()`:
  - "stops the push: …": `Expected: PushSheetPhase.ready Actual: PushSheetPhase.pushing`.
  - "a remote git finished counts as reached …": `Expected: ['origin', 'upstream'] Actual: <null>`.
  - "a stop while a Track runs …": `Expected: empty Actual: ['jj git push --bookmark side']`.
  - "the note's Fetch fetches …": `Expected: 'fetch origin upstream' Actual: 'cancel jj git push …'`.
  - "a stop while the default push remotes are read …": `Expected: PushSheetPhase.ready Actual: PushSheetPhase.pushing`.
- The same "a stop while a Track runs …", with only the after-tracks `_cancelled` check removed: `Expected: empty Actual: ['jj git push --bookmark side']`.
- `push_sheet_model_test.dart` "Push runs the command once; a full success finishes and reports" (it pinned the inert Cancel): failed with the new `cancel()` (`Bad state: No element`). Adapted: the cancel lines are gone.
- `push_sheet_test.dart` group "Stop (the running push)", with the old inert Cancel button (`onPressed: pushing ? null : …`, no Stop label):
  - "a click on Stop / Esc / Space on Stop … stops the push": `Found 0 widgets with text "Stop"`.
  - "VoiceOver stops the push …": failed (no "Stop the push" node).
  - "a push that waits behind a check …": `Expected: PushSheetPhase.ready Actual: PushSheetPhase.pushing`.
  - "the note's Fetch …": `Found 0 widgets with text containing Push stopped. origin and …`.
  - The old test "Esc while pushing … do nothing" failed with the new behaviour. It is replaced by "a click in the project window while pushing does nothing; …" plus the group.
- `push_window_test.dart` "while pushing the red button does nothing; …", with the old close handler: `Expected: not contains 'cancel jj git push'`. The old "while pushing Esc and the red button do nothing" failed with the new behaviour. "while pushing Esc stops the push: the window stays open with the note" was added.
- `sync_island_test.dart` "a click / Space / VoiceOver on Push while a push without the window runs stops it; …", without the island's pushing state: `Expected: true Actual: <false>` (busy).
- `sync_model_test.dart`:
  - "stopPush stops it: a neutral toast …", without the stopped branch: `Expected: ZsToastTone.success Actual: <null>`.
  - "a fetch from named remotes runs without a default fetch remote; …", with `_sync.fetch()` not passing remotes: `Expected: 'fetch origin upstream' Actual: 'fetch'`.
- `remote_sync_test.dart` (real worker) "Stop while git runs for the second remote: …" (r1, r2, `git.push = ["r1", "r2"]`, `--all`, slow git for r2), with the old inert `cancel()`: after 30 s the push ran on and reported, so `onPushed` failed with "a stopped push reports nothing".
- Review fixes (2026-12-09):
  - `push_sheet_model_test.dart` "a stop during the first of two Tracks: the second Track and the push never run" (test first, before the cancel check inside the tracks loop): `Expected: an object with length of <1> Actual: ['track side@origin', 'track docs@origin']`.
  - `sync_model_test.dart` "a fetch from named remotes clears only their changes: the badge keeps the others" (test first, before the fix): `Expected: ['upstream'] Actual: []`.
  - `push_sheet_model_test.dart` "leaving while a Track runs: the push never starts; the sheet is ready with jj.cancelled, no note", with the after-tracks check taken back: `Expected: empty Actual: ['jj git push --bookmark side']`.
  - `remote_sync_conformance_test.dart` "a fetch from a named remote fetches only that remote": the fake side failed before the fake was corrected (`Expected: ['upstream'] Actual: ['origin']`). The real side failed with `DefaultFetchRemotes` in place of `NamedFetchRemotes`: `Expected: ['upstream'] Actual: ['origin']`.
  - `sync_model_test.dart` "stopPush while the push waits behind a check: the neutral toast says nothing was sent", with the stopped-toast branch taken back: `Expected: ZsToastTone.success Actual: <null>`.
- Not seen red, written after their code:
  - `shell_toasts_test.dart` "toastListText joins a plain list …" (a new helper, no behaviour of its own; the note witnesses cover its output).
  - `sync_model_test.dart` "a stopPush that comes too late changes nothing …" and `push_sheet_model_test.dart` "a stop that comes too late is no stop …": these pin today's behaviour, which the change must keep.

**After the review's patches (workflow re-run, 2026-12-09):** `cargo make test-app test/features/sync test/conformance/remote_sync_conformance_test.dart test/features/shell/shell_toasts_test.dart test/widgetbook test/l10n test/architecture test/features/home`: 1090 passed; `test-dart-analyze`: 0 findings; `dart format --set-exit-if-changed` in `app`: 0 changed. `packages/zanshin_ui` did not change in the patches (its 615 tests, analyze and format passed before them).

**Follow-up review pass (2026-12-09): the Witnesses read against their tests.** Only tests changed; the production code is as built.

- Witnesses added in this pass (each seen failing with the named change taken back, then put back; `git diff -- app/lib` empty afterwards):
  - `push_sheet_model_test.dart` "a stop that comes too late on a partial push is no stop: the sheet shows the partial push", with `_pushEnded`'s condition narrowed to `if (_stopping)`: `Expected: PushSheetPhase.done Actual: PushSheetPhase.ready`.
  - `sync_model_test.dart` "a stopPush that comes too late on a failed push changes nothing: the error toast", with `pushNow`'s branch narrowed to `else if (_pushStopped)`: `Expected: ZsToastTone.error Actual: ZsToastTone.success`.
  - `push_sheet_model_test.dart` "after a Stop while a Track runs: no note and nothing planned any more" (dispose group), without `!_disposed` in the push's catch: `Expected: null Actual: []`.
  - `push_sheet_test.dart` "the note's Fetch fetches …" (now holds the fetch and reads the chip), without `!model.fetching` in the chip's `onChanged`: `Expected: null Actual: <Closure: (bool) => void>`.
- Witnesses recorded in this pass for tests the build added:
  - `push_window_test.dart` "while pushing Esc stops the push: the window stays open with the note", with `cancel()` returning while pushing (the old inert rule): `Expected: contains 'cancel jj git push'`.
  - `push_sheet_test.dart` group "Stop (the running push)", the press paths on their own: with the Stop label kept and `onPressed: pushing ? () {} : model.cancel`, "a click on Stop", "Space on Stop" and "VoiceOver" fail at `rig.sync.log[before]` (`RangeError (length): Invalid value: Not in inclusive range 0..12: 13`), Esc passes; with `cancel()` inert while pushing, "Esc stops the push" fails the same way.
- Checks after the last change: `cargo make test-app test/features/sync test/conformance/remote_sync_conformance_test.dart test/features/shell/shell_toasts_test.dart test/widgetbook test/l10n test/architecture test/features/home`: 1093 passed. `cargo make --allow-private test-dart-analyze`: 0 findings. `dart format --set-exit-if-changed lib test widgetbook` in `app`: the first run formatted `push_sheet_test.dart` (the new chip assertion), the second 0 changed. `packages/zanshin_ui` and `crates/` untouched.

## Auto Run Result

Status: built

**Summary.** A running push can now be stopped. In the Push window, Cancel reads "Stop" while the push runs (VoiceOver: "Stop the push"); Stop or Esc cancels it through the existing cancel, ⌘W and the red button stay inert. The window goes back to ready, plans again, and a note above the buttons names the remotes the push reached ("Push stopped. ‹remotes› may already have taken some refs; jj recorded none of them. A Fetch shows what ‹remotes› has.") with a Fetch from exactly those remotes, or says "Push stopped. Nothing was sent." A push without the window (delete on the remote "now") makes the island's Push button busy; a press stops it and a neutral toast gives the same text. jj records nothing for a stopped push (bridge unchanged; shown against the real worker with two remotes).

**Files changed:**
- `app/lib/src/features/sync/push_sheet_model.dart` -- the stop (`cancel` while pushing), `stopped`, `fetchStopped`, cancel checks before each track and before the push, `reachedRemotes`.
- `app/lib/src/features/sync/push_sheet.dart` -- Stop button, the stop note with its Fetch chip, `pushStoppedText`.
- `app/lib/src/features/sync/push_window.dart` -- close handler inert while pushing.
- `app/lib/src/features/sync/sync_model.dart` -- `fetch(remotes:)`, `pushing`, `stopPush`, the neutral stop toast, badge kept for remotes a named fetch did not fetch.
- `app/lib/src/features/sync/sync_island.dart` -- Push button's busy/stop state.
- `app/lib/src/features/sync/remote_sync.dart` -- `fetch({remotes})` with exact name patterns, `fetchCommand`.
- `app/lib/src/features/shell/shell_toasts.dart` -- `toastListText`.
- `app/lib/l10n/app_en.arb` + generated `app_localizations*.dart` -- the new texts.
- `packages/zanshin_ui/lib/src/controls/zs_button.dart` -- optional `semanticLabel`.
- `app/test/helpers/fake_remote_sync.dart` -- the stand-in reports the remotes a cancelled push reached and fetches named remotes, as the worker does (conformance cases on both sides).
- Tests: conformance, push sheet model/widget/window, sync model, island, real-worker `remote_sync_test.dart`, `shell_toasts_test.dart`, `zs_button_test.dart`.
- `app/widgetbook/folders/sync.dart` -- Pushing and Stopped Push window states, island row with a push running.
- Design system repo files: `components/push/PushDialog.prompt.md`, `readme.md` (dated line).

**Review findings:** 29 findings (high 0, medium 9, low 17, false 3). Patched: 5 entries (all medium) — later tracks ran after a Stop; a named fetch cleared every remote's badge; leaving during tracks had no test; `RepoRemoteSync.fetch(remotes:)` had no real-worker case (the fake was wrong too); the island's "Nothing was sent" toast had no test. Deferred: 1 (the grammar of the approved stop text, a question for Ralph). Rejected: 17 low and 3 false findings, each with its reason in the Review Triage Log (note kept after its Fetch by design; toast without Fetch action; model importing the sheet file; chip enabled while stale; island tooltip without the running command; slow-git `sleep`; no feedback after Stop; close rule in the window; ⌘W sharing the red button's handler; three cosmetic nits; and others).

**Follow-up review recommended: true** (5 medium entries patched on a first pass). The unverified risk: the two code patches — the cancel check inside the tracks loop and `_changesBesides` for the badge — were reviewed only by the triage, not by a fresh lens pass; in particular how the per-track check behaves when leaving the project during a multi-track push.

**Follow-up review pass (2026-12-09).** Four lenses (blind, edge case, verification gap, intent) read the diff and the Witnesses against their tests. 26 findings: high 0, medium 2, low 23, false 1. Patched, tests only (`app/test/features/sync/push_sheet_model_test.dart`, `sync_model_test.dart`, `push_sheet_test.dart`):
- medium (one entry, two lenses): the too-late tests answered with a recorded success, so neither could fail on the `PushFailureKind.cancelled` check. Two new tests (a partial push in the sheet, an unrecorded failure in `pushNow`) were seen red with the check taken back.
- low: the `!_disposed` guard after a Stop got a test; the note's Fetch chip being off while a fetch runs got an assertion; the window's "Esc stops the push" and the Stop group's press paths (click, Space, VoiceOver separately from Esc) were seen red and recorded.
- Rejected: 20 (1 false: a too-late stop reports as today by intent; the rest low, each with its reason in the Review Triage Log, ten of them carried from the first pass). Deferred: none new.
- Follow-up review recommended for this pass: **false** (no high patched; the patches add tests only).

**Verification:** see "Verification notes" above — targeted `cargo make test-app` runs green (1090 after the patches; the whole suite, 4039, before them), `flutter test` in `packages/zanshin_ui` green (615), both analyze steps 0 findings, `dart format` unchanged, `crates/` untouched, catalogue checked under Marionette. Every behaviour change has a witness seen failing (listed under Witnesses).

**Residual risks:**
- The approved text reads "what origin and upstream has" with several remotes (deferred question).
- Leaving the project while tracks run now stops the push before git (it ran on before); tested, but a change Ralph may want to know about.
- ↩ on Stop and on the island button was not tested separately from Space; the DS push card has no rendered stop state (only the prompt describes it), so publishing it is Ralph's.
- The "five known failures" of `home_page_test.dart` did not occur in this run.
