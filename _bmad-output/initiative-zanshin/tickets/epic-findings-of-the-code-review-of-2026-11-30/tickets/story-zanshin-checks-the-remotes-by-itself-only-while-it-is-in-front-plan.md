---
title: 'Zanshin checks the remotes by itself only while it is in front'
type: bugfix
ticket: '110'
created: '2026-12-14'
status: built
baseline_revision: 'c3a97fc088979d001d0ad3556a52ff40f7ed6b2e'
route: full
route_source: auto
risk: medium
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/project-context.md'
  - '{project-root}/_bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-reload-asks-the-remotes-too-and-up-to-date-holds-only-when-t.md'
warnings: [oversized]
deferred:
  - summary: >-
      The check with a locked 1Password is Ralph's, after the story loop: lock 1Password, work in another app for longer
      than the interval, then go back to Zanshin.
    evidence: |-
      Ticket 14.110, Verification (hitl). Expected: the 1Password icon in the menu bar showed no waiting request from
      Zanshin, and the dialog comes at once. Zanshin's log then has "a check of the remotes starts: the app turned
      active" and no start by the timer from the time in the background.
---

<intent-contract>

## Intent

**Traces:** R18

**Problem:** The automatic check asks ssh for a login also while another app is in front. 1Password then suppresses its dialog and gives up after 60 seconds; the check at the return to Zanshin is skipped in that minute, and a Reload joins the one that waits. The release log says neither what started a check nor why it failed.

**Approach:** Start no automatic check while Zanshin is not the app in front; the check at the return, which exists, then does the work. Log each start with its cause, a Reload that joins, and a failure's error code, at levels the release app writes.

## Boundaries & Constraints

**Always:**

- "Active" means Zanshin is the app in front. "The automatic check" is the one that the timer, an opened project or the return to Zanshin starts.
- Story 14.67's criteria hold: Reload joins a running check, a second click stops Reload, a login has no time limit, the automatic check shows no message when it fails.
- The setting "Check for remote changes automatically", its values and texts stay; Off still means no automatic check at all. Fetch, Push and what the app reads from disk while it is not active stay.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.
- Edit files with Edit/Write only, never through Bash. No inline scripts (`python -c`, heredocs into an interpreter). Run every check in the foreground.

**Never:**

- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.
- No Reload that stops a running check and asks anew, no second ask on return by a check that waits (both dropped by Ralph, 2026-12-14). No cancel when Zanshin turns inactive.
- No URL, no remote's name and no text of git in a log record. No edit of git config or a ticket file, no commit.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R18 | Not in the background | the app turns inactive (then hidden), the interval passes twice | no remote is asked | none |
| R18 | At once on return | then the app turns active | each default fetch remote is asked once | as today |
| R18 | Opens in the background | a project opens while the app is inactive; then it turns active | no call, then one check | none |
| R18 | The timer in front | the app stays active, the interval passes | one check per interval | as today |
| R18 | A check that runs goes on | the check hangs at the first of two remotes, the app turns inactive, the remote answers | no cancel; the second remote is asked too; the badge shows both answers | none |
| R18 | The log names the start | a check from the timer, the app turning active, a project that opens, Reload | one record each at INFO or above that names the start | none |
| R18 | The log names a join | Reload while a check runs | a record says that it joined, none says that a new check started | none |
| R18 | The log names the failure | a check fails with a URL in git's text | a record at INFO or above with the error code; no record holds the URL or git's text, also not in `error` | no toast for the automatic check |

</intent-contract>

## Code Map

- `app/lib/src/features/sync/sync_model.dart` -- the only production file with logic to change.
  - `poll()` (line 455) is the one way into an automatic check. Callers: `_open()` (639, a project that opens), `_schedule()`'s `Timer.periodic` (1180), and `project_scope.dart:109` (the app turned active). About 50 test calls use the public `poll()`, so keep it without parameters as "the app turned active" and give the other two their cause through a private method.
  - `_checkForReload()` (664) decides between joining the running check and starting a new one.
  - `_ask()` (706) logs a failure with `_log.fine`, which the release log drops. `_log.warning('the fetch failed: ${error.code}')` in `_fetchFailed` (867) is the form to follow. `ZanshinFfiException.context` and `hints` hold git's text and URLs: log `error.code` only.
  - The class comment's **Poll** and **Reload** bullets (138–151) and `poll()`'s comment describe the rule.
- `app/lib/src/features/home/project_scope.dart:108-109` -- the `AppLifecycleListener` whose `onResume` calls `sync.poll()`. Right as it is.
- `app/lib/src/features/graph/graph_view.dart:426` and `projects_tree.dart:571` -- the app's way to ask whether it is active: `WidgetsBinding.instance.lifecycleState` is null (no state reported yet) or `resumed`. `handleAppLifecycleStateChanged` sets the state before its observers run, so `onResume` already sees `resumed`.
- `app/lib/main.dart:45` forwards every record to Rust, whose log file keeps INFO and above. Neither the worker nor the Rust side logs git's text for a check above debug: no change there.
- `app/test/features/home/project_graph_host_test.dart` -- group "sync wiring (Story 11.8)" (712): `mount()` builds the real `ProjectScope` over a `FakeRemoteSync`; the test at 772 sends lifecycle states through `tester.binding`.
- `app/test/features/sync/sync_model_test.dart` -- `_Rig`, `_rigTest`, `FakeRemoteSync` (`log`, `changesGates`, `changesErrors`, `gitRefusal`). The timer's check is covered at 580–607. `push_sheet_test.dart:886` shows how a test collects log records.

## Tasks & Acceptance

**Execution:**
- [x] `app/test/features/home/project_graph_host_test.dart` -- first, two widget tests, run red: not in the background, then at once on return, with two default fetch remotes; a project that opens in the background. Restore the lifecycle state in a teardown -- the defect is in the wired project, so the test runs there.
- [x] `app/test/features/sync/sync_model_test.dart` -- first, the log tests, run red; and the test that a running check goes on, which guards behaviour that is right today -- the rest of the matrix.
- [x] `app/lib/src/features/sync/sync_model.dart` -- skip an automatic check while the app is not active; log the start with its cause, the join and the failure's code; correct the comments -- one guard in the one way in covers the timer and an opened project.
- [x] This plan, `## Verification` -- record "Witnesses" and "Checks run".

**Acceptance Criteria:**
- R18: The existing tests of Reload, Fetch, Push and the timer shall pass unchanged.

## Implementation Notes

- All three automatic starts go through `SyncModel._startAutomatic(cause)`, which holds the guard. `poll()` keeps its signature and means "the app turned active".
- The start is logged when a check asks its first remote, so a project without a default fetch remote leaves no record.
- The review's corrections were made in the main session, because the implementing subagent could not be continued synchronously.
- No visible change: no window was looked at in the running app, and the design system needs no edit.

## Plan Change Log

## Review Triage Log

### 2026-12-14 — Review pass
- verdicts: 25 findings — high 0, medium 0, low 23, false 2, maybe-false 0
- findings:
  - `[false]` `[reject]` (blind) A running check asks its next remote while the app is in the background — the story requires it: "the app shall let that check finish", and the ask again on return was dropped.
  - `[low]` `[patch]` (blind) A cancelled check is logged as a warning that it failed — fixed: the record is written for real failures only; a new test stops a Reload and reads the log.
  - `[low]` `[patch]` (blind) The log says that a check starts when no remote is asked — fixed: the record is written before the first remote is asked; a new test covers a project without a default fetch remote.
  - `[low]` `[reject]` (blind) No record of how a check ended — the story lists what the log must name, and the end is not in it.
  - `[low]` `[reject]` (blind) Skipped checks leave no trace — same reason.
  - `[low]` `[reject]` (blind) A failure record does not say which remote — the story asks for the error code; a remote's name is the user's data and stays out of the log.
  - `[low]` `[reject]` (blind) The test for URLs in the log covers the automatic check only — a Reload's failure is logged by the same line.
  - `[low]` `[patch]` (blind) The log tests compare the records of every logger — fixed: they read the sync's logger; the URL test still reads all.
  - `[low]` `[reject]` (blind) A tick can follow the return's check within seconds — it did before this change, and the story says "as today" for both.
  - `[low]` `[patch]` (blind) "While another app is in front" leaves out the app without a visible window, the setting's ARB description says "in the background", and the lifecycle test stands in three places — fixed: both comments and the description. The one-line test stays as it is in the other two files.
  - `[low]` `[patch]` (edge) Start record by the timer or the return without a default fetch remote — same root as the third row, fixed there.
  - `[low]` `[patch]` (edge) Start record by Reload without a remote to ask — same.
  - `[low]` `[patch]` (edge) `jj.cancelled` as a warning — same root as the second row, fixed there.
  - `[low]` `[patch]` (edge) A start record, but no reason when jj refuses to read the remotes — same root as the third row: no remote is asked then, so no start is recorded.
  - `[false]` `[reject]` (edge) An app that is already active when the engine is created misses "will become active" and counts as inactive in front — tried with a small AppKit app started twice through LaunchServices: `NSApp.isActive` is already true in `applicationDidFinishLaunching`, where the runner creates the engine, but the notification comes after it, so the engine gets it.
  - `[low]` `[patch]` (verification) `_restoreLifecycle` guards against a leak that `postTest` already prevents (`resetInternalState` sets the state back to null) — fixed: the helper and both its calls are gone, and the teardown in the model test.
  - `[low]` `[patch]` (verification) Start record without a remote — same root as the third row.
  - `[low]` `[patch]` (verification) A stop logged as a failure — same root as the second row.
  - `[low]` `[reject]` (verification) An app in front without a visible window runs no automatic check — the Fetch button's number is not visible then, and a check runs at once when a window shows. Telling the two apart needs a state of its own from the runner.
  - `[low]` `[reject]` (intent) `resumed` is narrower than "in front" — same claim as the row above, same reason.
  - `[low]` `[reject]` (intent) No lifecycle state yet counts as in front — it holds only until the engine's first message, and the app's other two readers do the same.
  - `[low]` `[patch]` (intent) Start record without a remote — same root as the third row.
  - `[low]` `[patch]` (intent) Cancels logged as failures — same root as the second row.
  - `[low]` `[reject]` (intent) A failure record names neither the remote nor the start — same as the sixth row.
  - `[low]` `[reject]` (intent) The log file, the forwarder and a Reload's failure are not covered by the log tests — the forwarder and the file's level have tests of their own; a Reload's failure is logged by the same line.

## Design Notes

- `SyncModel` asks for the lifecycle state when a check is about to start. It needs no listener and no new constructor parameter, and the timer keeps running: its ticks in the background start nothing.
- The engine reports `hidden`, not `resumed`, for an app in front without a visible window. No automatic check runs then either; the state turns `resumed` when a window shows, which runs the check at once.

## Verification

**Commands:**
- `cargo make test-app test/features/sync test/features/home test/app test/features/projects test/features/settings test/features/window` -- expected: all pass
- `cargo make test-app test/l10n test/architecture` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `dart format --output=none --set-exit-if-changed app/lib/src/features/sync app/test/features/sync app/test/features/home` -- expected: no file changed

**Witnesses** (2026-12-14; run before the change in `sync_model.dart`, the last one excepted):

`app/test/features/home/project_graph_host_test.dart`, group "sync wiring (Story 11.8)":
- "no remote is asked while another app is in front; the return asks each once, then the timer goes on" -- `Expected: empty, Actual: ['changes origin', 'changes upstream']` (reason: inactive).
- "a project that opens while another app is in front asks its remotes at the return" -- `Expected: empty, Actual: ['changes origin']`.

`app/test/features/sync/sync_model_test.dart`:
- "each start is one record that names what started it" -- `Expected: ['a check of the remotes starts: the project opened'], Actual: []`.
- "a Reload while a check runs says that it joined, not that a check starts" -- `Expected: ['Reload joins the check of the remotes that runs'], Actual: []`.
- "a failure is a record with its error code; no record holds git's text or a URL" -- `Expected: contains 'checking a remote failed: jj.network_error', Actual: []`.
- "a check that runs when another app comes to the front goes on with its next remote" guards behaviour that was right before, so it passed before the change. With a temporary stop of the check while inactive in `_ask` it failed: `Expected: ['changes origin', 'changes upstream'], Actual: ['changes origin']`. The temporary stop is taken back.

Added in the review, in the same file, run before the corrections:
- "without a default fetch remote nothing is asked, so no record says that a check starts" -- `Expected: empty, Actual: ['a check of the remotes starts: the timer', '… the app turned active', '… Reload']`.
- "a Reload the user stops is no failure in the log" -- `Expected: ['a check of the remotes starts: Reload'], Actual: [that record, 'checking a remote failed: jj.cancelled']`.

**Checks run** (2026-12-14, after the review's corrections):
- `cargo make test-app test/features/sync test/features/home test/l10n test/architecture` -- 692 passed
- `cargo make test-app test/app test/features/projects test/features/settings test/features/window` -- 1058 passed
- `cargo make --allow-private test-dart-analyze` -- first 1 finding (`_ask` too complex); the start's record moved into a method of its own, then 0 findings
- After that move: `cargo make test-app test/features/sync test/features/home/project_graph_host_test.dart test/l10n test/architecture` -- 528 passed. The other folders were not run again.
- `dart format --output=none --set-exit-if-changed app/lib/src/features/sync app/test/features/sync app/test/features/home app/lib/l10n` -- 0 of 27 files changed
- `flutter gen-l10n` in `app/` after the edit of the ARB description -- one comment changed in `app_localizations.dart`
- Not run: the full gate (gate rule) and the running app.

**Manual checks (if no CLI):**
- With Ralph, after the story loop (deferred, hitl): lock 1Password, work in another app for longer than the interval, go back to Zanshin. The 1Password icon in the menu bar showed no waiting request from Zanshin, and the dialog comes at once.

## Auto Run Result

Status: built

While Zanshin is not in front, it starts no automatic check of the remotes. The check runs at once when Zanshin turns active, also for a project that opened in the background. A check that already runs goes on. The release log names what started each check, a Reload that joins one, and the error code of a failure, without a URL or git's text.

**Files changed:**
- `app/lib/src/features/sync/sync_model.dart` -- the guard in the one way into an automatic check, and the log records
- `app/lib/l10n/app_en.arb`, `app/lib/l10n/app_localizations.dart` -- the description of the setting for translators; no text of the app changed
- `app/test/features/home/project_graph_host_test.dart` -- two widget tests over the wired project
- `app/test/features/sync/sync_model_test.dart` -- a running check that goes on, and five tests of the log

**Review:** 25 findings from four reviewers.
- Patched: 13 findings (5 entries, all low) -- no start record when no remote is asked, a cancel is no failure, the log tests read the sync's logger only, comments and the ARB description, a needless test teardown.
- Deferred: none from the review. The check with Ralph is in `deferred`.
- Rejected: 12; the triage log gives each reason. Two are false: a running check that goes on is required, and the engine does learn at launch that the app is active. Ten are low: no record of a check's end or of a skipped check, no remote's name in a failure record (twice), a Reload's failure not tested on its own (twice), a tick soon after the return, an app in front without a visible window (twice), no lifecycle state yet.

**Follow-up review:** not recommended. Patched entries: high 0, medium 0, low 5.

**Verification:** the affected app tests, the analyze step and the format check pass; see "Checks run".

**Residual risks:**
- The tests send the lifecycle states themselves. That the dialog comes at once with a locked 1Password is Ralph's check.
- While Zanshin is in front but shows no window (all minimised), the timer's check waits until a window shows.
- A check that starts in front and still waits for a login when the user switches away goes on, as decided; a Reload then joins it.
