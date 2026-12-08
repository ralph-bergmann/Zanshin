---
title: 'Story 14.65 closing run: the Push window never pushes to a remote it does not show as chosen'
type: bugfix
ticket: ''
created: '2026-12-08'
status: built
baseline_revision: '5592412e26e0e27061620cca170c4583e54db938'
route: oneshot
route_source: auto
risk: medium
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: true
context:
  - _bmad-output/project-context.md
warnings: []
deferred: []
---

<intent-contract>

## Intent

**Problem:** Story 14.65 deferred one item. (1) A default push remote (`git.push`) written while the open Push window is busy (re-planning, pushing, running a fix-it) never reaches it. The window then shows one remote as chosen, but its command has no `--remote`, so jj pushes to the new default. A `git.push` changed outside the app has the same effect on an idle window.

**Approach:** (1) A reload of the remotes that comes while the window is busy is no longer dropped: it runs at once while the window re-plans or runs a fix-it, and after a push that leaves the window open. Before a push without `--remote`, the window reads the default push remotes once more. If they are not the ones it shows, it pushes nothing, reads the remotes again and shows the new choice.

## Boundaries & Constraints

**Always:**
- Work off only this item. Change Story 14.65's code only as far as the item needs.
- The command the window shows is the command it runs. A reload keeps the chosen remotes while neither the remotes nor the default push remotes changed, else it takes the defaults.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**
- A new text or a new control in the Push window. Rust, FFI or `packages/` changes.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

</intent-contract>

## Implementation Notes

- **Route:** oneshot, because the change stays in three methods of `PushSheetModel` (`app/lib/src/features/sync/push_sheet_model.dart`) and its tests.
- **The item is real:** `reloadRemotes` returns while `_busy`, and no path asks again. `push` takes `_remotesArg`, which is null while the chosen remotes equal the defaults the window read last, and never compares those with jj's current ones. The real worker shows it: the window said `origin`, and the push went to `mirror`.
- `reloadRemotes` loads at once while the window re-plans or runs a fix-it. During a push it sets `_reloadDue`, which a failed push follows. After a full success the window closes, and after a partial one only Done is left.
- `load` now makes the window busy before it reads and drops the plans still in flight, so no Push starts between the old plans and the new remotes.
- `push` first asks jj for the default push remotes when its command has no `--remote` (`_goesElsewhere`). If they differ from the shown ones, it loads again and pushes nothing. The tail of a failed push moved to `_pushFailed`, because the analyzer limits the length of `push`.
- `_reading` marks the newest `load` while it reads. An older `load` then changes nothing, and a fix-it that lands leaves the re-plan to the `load`. `_cancelled` stops a push that still reads the default remotes when the project is left.
- `FakeRemoteSync` follows the worker's rule now: a read of the remotes waits behind a running fetch, push, dry run or gated track.
- **Found, not part of this run:** five tests in `app/test/features/home/home_page_test.dart` fail since Story 14.65 (see Verification).

## Plan Change Log

## Review Triage Log

### 2026-12-08 — Review pass
- verdicts: 40 findings — high 0, medium 16, low 20, false 4, maybe-false 0
- findings:
  - `[low]` `[reject]` (intent-alignment) After a change of `git.push` outside the app, an idle window shows the old remote until Push is pressed — nothing reports an outside change, so showing it earlier needs a watcher or polling. Push checks first and sends nothing to the new remote.
  - `[low]` `[reject]` (intent-alignment) A re-plan after an outside change shows the new default's rows beside the old chip — Push still finds the difference and pushes nothing. A reload at every new operation would reset the chosen remotes, which `SyncModel` avoids on purpose.
  - `[low]` `[reject]` (intent-alignment) A push that the check stops shows no message — the window shows the new remote before anything is sent, as it does after a write in Settings. The plan allows no new text.
  - `[low]` `[reject]` (intent-alignment) `git.push` can change between the check and the push — it needs a write in the moments after Push is pressed. Pinning the remotes would run another command than the one shown.
  - `[false]` `[reject]` (intent-alignment) The test of a reload during a push names its remotes, so it does not show where a bare push goes — it shows the reload after a refusal, which is the same for both commands. The tests of an outside change and the real-worker test cover the bare command.
  - `[medium]` `[patch]` (intent-alignment) A failed fix-it's text goes when a reload follows it — `load` re-plans with `keepFixError`.
  - `[medium]` `[patch]` (intent-alignment) A fix-it that lands can make the window ready while `load` still reads — `_fix` leaves the re-plan to a `load` that still reads.
  - `[low]` `[reject]` (intent-alignment) Only the Track fix-it is tested with a reload — Rename and Fetch run through the same `_fix`, and no branch tells them apart.
  - `[medium]` `[patch]` (intent-alignment) `cancelRunning` during the new read cancels nothing, and the push starts afterwards — `_cancelled` stops it.
  - `[low]` `[reject]` (intent-alignment) No new test writes the default through the Settings control — "a picked default push remote is named by Push" and "reloadRemotes re-reads an open, idle Push sheet" cover that path, which did not change.
  - `[low]` `[reject]` (intent-alignment) The test starts the re-plan by a method, not a control — a re-plan comes from a new operation, which has no control in the window.
  - `[low]` `[reject]` (intent-alignment) The fake logs `jj git push`, not the remote it reached — the real-worker test reads the remote that was pushed to.
  - `[low]` `[reject]` (intent-alignment) The real-worker test drives the model without a widget — the window reads the chips and the command from the same model, and the widget tests cover that part.
  - `[low]` `[reject]` (intent-alignment) The busy states are not run against a real worker — the conformance cases pin the order of the worker's answers, which is what these states depend on. Named as the risk for a follow-up review.
  - `[false]` `[reject]` (intent-alignment) An idle window now turns Push off while it reads the remotes again — intended: otherwise Push could start between the old plans and the new remotes.
  - `[false]` `[reject]` (intent-alignment) Two old test names are narrower than the code — both are still true.
  - `[medium]` `[patch]` (blind-hunter) A fix-it that lands during a reload makes the window ready with the old remotes — the same entry as above.
  - `[medium]` `[patch]` (blind-hunter) Two overlapping `load` calls are not ordered — only the newest one (`_reading`) changes the window.
  - `[low]` `[patch]` (blind-hunter) `_goesElsewhere` reads `_defaults` after the await — it reads them before it now. With the entry above, nothing can change them in between any more.
  - `[medium]` `[patch]` (blind-hunter) Leaving the project right after Push no longer cancels the push — the same entry as `cancelRunning` above.
  - `[low]` `[reject]` (blind-hunter) A window disposed during a track still runs the other tracks and the push — older than this change and outside the item. Tracks are short local operations.
  - `[medium]` `[patch]` (blind-hunter) A reload that jj refuses drops the re-plan and leaves the old check valid — the refusal clears the check, so the command is checked again before Push.
  - `[medium]` `[patch]` (blind-hunter) A fix-it that fails during a reload loses its text — the same entry as above.
  - `[low]` `[reject]` (blind-hunter) A push that the check stops gives no reason — see the row on the missing message.
  - `[low]` `[patch]` (blind-hunter) `load` starts dry runs after the window is disposed — it ends after its reads now.
  - `[low]` `[patch]` (blind-hunter) The fake holds the handle only for a gated bookmark track, its doc says more — the doc of `trackGate` names the limit.
  - `[medium]` `[patch]` (verification-gap) No test leaves the project while Push reads the default remotes — added; the code was wrong, see `cancelRunning` above.
  - `[medium]` `[patch]` (verification-gap) The test of a failed fix-it does not look at its text — it does now; the code was wrong, see above.
  - `[low]` `[patch]` (verification-gap) No test shows that a stopped push tracks nothing — added; the code was right.
  - `[low]` `[patch]` (verification-gap) No test reloads while a partial push waits for Done — added; the code was right.
  - `[medium]` `[patch]` (edge-case-hunter) A fix-it's re-plan or an older `load` ends while a newer `load` reads — the same entry as the overlapping loads.
  - `[medium]` `[patch]` (edge-case-hunter) A `load` that ends during a push overwrites the pushing state — the same entry: the window is not ready before the `load` ended, so no push starts.
  - `[low]` `[patch]` (edge-case-hunter) `_defaults` is read after the await — the same entry as above.
  - `[low]` `[reject]` (edge-case-hunter) `git.push` changes after the check, while tracks run or the push waits behind a poll — see the same finding above.
  - `[medium]` `[patch]` (edge-case-hunter) `cancelRunning` during the check — the same entry as above.
  - `[medium]` `[patch]` (edge-case-hunter) A refused reload after a dropped re-plan leaves Push on with an old preview — the same entry as the refused reload.
  - `[medium]` `[patch]` (edge-case-hunter) A name typed during a reload that jj refuses is never checked, and Push stays off — the same entry: the refusal starts the check.
  - `[medium]` `[patch]` (edge-case-hunter) A reload during a fix-it that fails clears its text — the same entry as above.
  - `[low]` `[reject]` (edge-case-hunter) Any other error of a read leaves the window loading — only a dead worker isolate throws one, and then nothing in the project works.
  - `[false]` `[reject]` (edge-case-hunter) The plan says that a reload runs after a push that leaves the window open, but a partial push never reloads — after a partial push the window can only close, so no remote it shows can be pushed to.

## Verification

**Commands:**
- `cargo make test-app test/features/sync test/features/settings` -- expected: all pass
- `cargo make test-app test/conformance test/app test/features/home test/widgetbook` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` -- expected: 0 findings
- `dart format --output=none --set-exit-if-changed .` in `app` -- expected: 0 changed

**Checks run (2026-12-08), repeated after the review's patches:**
- `cargo make test-app test/features/sync test/features/settings test/conformance test/app test/widgetbook test/l10n test/architecture test/features/home`: 1317 passed, 5 failed. All five are in `test/features/home/home_page_test.dart` and are not caused by this run (see below).
- `cargo make --allow-private test-dart-analyze`: 0 findings
- `dart format --output=none --set-exit-if-changed .` in `app`: 0 changed
- Not run: the full gate and coverage (gate rule), the Rust checks and the parity oracle (no Rust and no jj verb changed), the running app

**Five home tests fail since Story 14.65.** They fail the same way at the baseline `5592412e` without this run's changes. With `app` at `514b8985`, the commit before Story 14.65, all 61 tests of the file pass. So `f234afba` or `5592412e` broke them. The status never turns to syncing within 10 s, or "ActiveGraph was used after being disposed" is thrown. The cause is not diagnosed, and the fix is outside this run's item. The tests:
- "a switch and a close during a fetch that never ends return at once and cancel the fetch"
- "a switch and a close with a refresh waiting behind a fetch or a push cancel it before they wait"
- "a switch from the capsule menu with the inspector open throws nothing, also after the window closes (a fetch running)"
- the same test "(no fetch)"
- "closing the project with the inspector open throws nothing; the inspector goes with the graph"

**Witnesses**, each seen failing without its change:
- `push_sheet_test.dart`, group "`git.push` changes from origin to upstream while the window is open":
  - during a re-plan, during a fix-it that lands, during a fix-it that fails: expected `['upstream', 'jj git push']`, actual `['origin', 'jj git push']`
  - during a fix-it that fails, its text: expected one widget with "Failed to parse…", found 0
  - Push is off while an idle or a re-planning window reads the remotes again: expected no push, actual `['jj git push --remote origin --remote upstream']`
  - during a push that jj refuses: actual `['origin', 'upstream', 'jj git push --remote origin --remote upstream']`
  - outside the app, and outside the app to a value jj refuses: expected no push, actual `['jj git push']`
- `remote_sync_test.dart` (real worker, `git.push = mirror`, `--all`), "a git.push written while the Push window is open: Push goes only to the remote the window shows": expected no push, actual `['mirror']`
- `push_sheet_model_test.dart`:
  - "a fix-it that lands while the remotes are read again leaves the sheet busy until they are": `ready` expected false, actual true
  - "of two overlapping reloads the older one does not make the sheet ready, also when jj refuses it": `ready` expected false, actual true
  - "a reload jj refuses during a re-plan checks the command again before Push": expected `('Invalid type or value', false)`, actual `(null, true)`
  - "cancelRunning right after Push, before the default remotes are read: nothing is pushed", and the same for dispose: expected no push, actual `['jj git push']`
  - "a push that finds another default remote tracks nothing either" (the check moved behind the tracks for one run): the log held `track main@origin`
  - "a reload during a push that ends in part, and one after it, keep the result until Done" (the `done` condition taken back for one run): phase expected `done`, actual `ready`
  - "while the remotes are read: nothing is planned any more" (the `_disposed` condition taken back for one run): expected an empty log, actual dry runs
- `remote_sync_conformance_test.dart`, "the reads of the remotes sent after a dry run / a track answer after it", against the fake before its correction: expected `['call', 'fetch', 'push', 'names']`, actual `['fetch', 'push', 'names', 'call']`. The real worker passes both.
- No witness: `_goesElsewhere` reads `_defaults` before the await. No path can change them during it, so no behaviour changed.

## Auto Run Result

Status: built

**Items**
1. Fixed (31e14e82). The Push window takes a default push remote that is written while it re-plans or runs a fix-it, and after a push that jj refused. Before a push without `--remote` it reads jj's default push remotes once more. If they are not the ones it shows, it pushes nothing and shows the new ones, so a `git.push` changed outside the app is covered too.

**Files changed**
- `app/lib/src/features/sync/push_sheet_model.dart` -- the reload while busy, the check before a push without `--remote`, the order of overlapping reads, the cancel during the check
- `app/lib/src/features/sync/sync_model.dart` -- the doc of `reloadRemotes`
- `app/test/features/sync/push_sheet_test.dart`, `push_sheet_model_test.dart`, `remote_sync_test.dart` -- the tests under Witnesses
- `app/test/conformance/remote_sync_conformance_test.dart` -- the order of the reads, for the fake and the real worker
- `app/test/helpers/fake_remote_sync.dart` -- the reads wait for a running call, as the worker's do

**Review:** 40 findings from four lenses, 22 of them patched as nine entries: medium 4 (overlapping reads, the cancel during the check, the refused reload, the lost fix-it text), low 5. Nothing deferred. 18 findings rejected:
- An outside change shows only when Push is pressed, and a re-plan before that mixes the old chip with the new rows: nothing reports an outside change, and Push sends nothing then.
- A stopped push gives no message (two findings): the window shows the new remote before anything is sent.
- `git.push` changes between the check and the push (two findings): it needs a write in the moments after Push is pressed.
- A window disposed during a track runs on: older than this change and outside the item.
- Any other error of a read leaves the window loading: only a dead worker throws one.
- Seven remarks on the tests' surface (explicit remotes, Rename and Fetch, the Settings control, the re-plan's start, the fake's log, the model without a widget, the busy states without a real worker): other tests cover those parts, or they share one path.
- Push off while an idle window reads, two old test names, the plan's wording on a partial push: no bad outcome.

**Follow-up review:** recommended (patched: high 0, medium 4, low 5). The unverified risk: no reviewer has seen the patches for overlapping reads (`_reading`) and for the cancel during the check (`_cancelled`), and their tests run only against `FakeRemoteSync`, not a real worker.

**Verification:** the targeted checks above. Analyze and format are clean; the only failing tests are the five home tests that fail since Story 14.65.

**Residual risks**
- The loop's final gate will be red until the five home tests are fixed.
- A `git.push` written between the check and the push still sends a bare push to the new remote.
- A push that the check stopped shows the new remote without a message.
- The change was not looked at in the running app.
