---
title: 'Reload asks the remotes too, and "Up to date" holds only when they answered'
type: feature
ticket: 67
created: '2026-12-08'
status: built
baseline_revision: 'e2b065373b4da09c89b82f82e0fd88828921f14e'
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
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-reload-asks-the-remotes-too-and-up-to-date-holds-only-when-t.md
warnings: [oversized]
deferred:
  - summary: "Criterion 10 is Ralph's, after the story loop: in the running app with a locked 1Password, run Reload once confirming the dialog, once refusing it and once stopping Reload."
    evidence: 'Ticket 14.67, criterion 10 and the decision of 2026-12-08 (Ralph). Criteria 2, 4 and 6 say what he should see.'
  - summary: 'To watch during criterion 10: after a refused login dialog the app becomes active again, which starts the check in the background (as before this story) and may open a second dialog.'
    evidence: 'app/lib/src/features/home/project_scope.dart: AppLifecycleListener(onResume: () => unawaited(sync.poll())). A resume while a check still runs starts none; one after git has failed does. Read in the code, not tried: it depends on whether the 1Password dialog takes the focus.'
  - summary: >-
      While a check waits at a login dialog, a push or a dry run of the Push window waits behind it, and every later read and change of that project waits behind that one, until the dialog is answered or the check is stopped.
    evidence: |-
      The worker queues network calls per handle, and "Once a command for H waits, every later one for H queues behind it" (_NetworkScheduler). The rule is older than this story, but the check at the opening and in every Reload makes the case more likely. A waiting Reload and a waiting Fetch can be stopped; a Push window opened during a check in the background says only that it loads. Read in the code, not tried. Fits beside Story 14.68 (stopping a push).
    location: >-
      packages/zanshin_core/lib/src/worker/zanshin_worker.dart:5524
    severity: medium
    resolved: >-
      2026-12-08 — handed on: noted on Story 14.68, which settles how a push is stopped.
---

<intent-contract>

## Intent

**Traces:** R18

**Problem:** Reload reads only locally, so "Up to date" says nothing about the remotes; the first remote check comes one full interval after a project opens; a failed check looks like "nothing new"; and a check or a Fetch that waits for a login cannot be stopped.

**Approach:** Reload also runs the read-only remote check (`git ls-remote`), names per remote what changed or why it could not be checked, and says "Up to date" only when every asked remote answered without a change. The check in the background also runs once when a project opens. A second press on Reload or Fetch stops it.

## Boundaries & Constraints

**Always:**

- The ticket's criteria 1–9 hold with their texts, verbatim.
- The check in the background is silent on a failure.
- All user-facing text goes through `app/lib/l10n/app_en.arb` (then `flutter gen-l10n` in `app/`). Comments name no story or ticket.
- Design-system changes go to the repo files under `_bmad-output/implementation-artifacts/design_system/` only.
- Files are edited with Edit/Write, never through sed, perl, python or heredocs in Bash.
- Checks and subagents run in the foreground, in the same turn (raise the timeout); only the catalogue app runs in the background, and it is stopped at the end. The implementer does not commit: the workflow commits at its end, on `main`.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**

- A Reload that fetches, a login dialog of the app's own, a time limit for the check, stopping a running push (14.68), a change of what Fetch downloads or of its other messages, publishing to claude.ai, criterion 10.
- Fixing the five tests of `app/test/features/home/home_page_test.dart` that fail since Story 14.65 (three wait in vain for a Fetch to start, `settle`, line 154; the others report "ActiveGraph was used after being disposed"). No further test there may fail.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R18 | Changes | origin has 4 changed bookmarks, 2 changed tags | "4 bookmarks and 2 tags changed on origin"; badge 4 when the message shows; one of a kind is singular | – |
| R18 | Local result too | the graph moved to a new operation | "The graph is at a new operation · 4 bookmarks changed on origin"; the local result is the one the reads found, not what happened while the check waited | – |
| R18 | Nothing new | every remote answered, nothing local; or no remote at all | "Up to date" | – |
| R18 | One of two fails | origin changed, upstream refuses | warn toast "4 bookmarks changed on origin · Could not check upstream: ‹git's reason›"; upstream keeps its last number, origin's is new | git's whole stderr is readable (lines in the toast, all of it in the tooltip); the wrapper line "External git program failed:" is not shown |
| R18 | Automatic check Off | Reload | remotes asked, badge shows; switching the setting to Off still clears the badge and runs no check in the background | – |
| R18 | A check in the background runs | Reload | no second `remoteChanges` call for a remote it asks, also when it ends during Reload's local reads; Reload reports its result or failure | its failure shows in Reload's message only |
| R18 | A Fetch runs, or starts before the check ends | Reload | local reads only; a local result shows; without one no message from Reload, since the Fetch shows its own; never "Up to date" | a failure of the dropped check is not shown |
| R18 | Stop Reload | second press (pointer, key, VoiceOver) while it waits for the remotes | git is cancelled, button ready, neutral toast "Stopped checking the remotes" (a local result before it) | no warn or error tone, also when another remote failed before |
| R18 | Stop Fetch | second press while fetching | `jj.cancelled` → neutral toast "Fetch stopped"; a fetch the cancel came too late for shows its normal result | a fetch stopped by leaving the project behaves as before |
| R18 | ⌘R / View › Reload while a check waits | – | nothing: no stop, no second check | – |
| R18 | Open a project | remotes exist, setting on | each default fetch remote asked once, silently; Off: none | a failure shows no message |
| R18 | A failed local read | project or remotes unreadable, or the graph ends in an error | today's warning (for the graph error: none) plus what the asked remotes answered; never "Up to date" | unreadable fetch remotes or a stale working copy: none asked |

</intent-contract>

## Code Map

App (`app/lib/src/features/`):

- `sync/sync_model.dart` -- the main change. `reload()`, `fetch()`, `poll()`, `_loadRemotes()`, `_schedule()`, `remoteChanges`/`badge`, `_cancelRunning`, `_inFlight`, `_cancelled`, `_reloadReadFailedEntry`, `_fetchFailedEntry` (tooltip pattern for multi-line text). The class doc lists the rules: update it. `_fetches` already drops a check that began before a fetch.
- `sync/sync_island.dart` -- `_ReloadButton`, `_FetchButton`: spinner plus stop while stoppable.
- `home/project_graph_host.dart`, `graph/graph_out_of_date_notice.dart` -- the notice's Reload runs the same `SyncModel.reload`; it stays plain busy while `reloading` (a landed graph removes the notice, so the top bar's button is where a waiting check is stopped).
- `home/project_scope.dart:100` -- `onResume` → `poll()`; unchanged. `syncModel` provider passes `pollChanged: session`.
- `graph/active_graph.dart` (`GraphMenuSync.reload` doc) and `app/lib/src/app/menu/app_menu_model.dart:785` -- the menu already calls `sync.reload()`, which returns while one runs; no change but the doc.
- `shell/shell_toasts.dart` -- `ShellToastKind.syncReloadReadFailed` (reuse for every Reload warning, correct its doc), `toastMostLines`. `ZsToastTone.success` is the neutral tone (no glyph).
- `settings/settings_project_tab.dart:183` -- the setting's row; `settingsRemotePoll` in the ARB.
- `app/lib/l10n/app_en.arb` -- `graphReloadTooltip` (:331, also the notice's), `settingsRemotePoll` (:2395), `syncFetching*` (:2678), `syncReload*` (:2698). Generated `app_localizations*.dart` are committed.

UI package: `packages/zanshin_ui/lib/src/controls/zs_icon_button.dart` -- `busy` makes `ZsControlCore` ignore pointer, keys and VoiceOver. `zs_control_core.dart` needs no change.

Bridge (read-only, no change expected): `crates/zanshin-jj/src/remote_changes.rs` runs git with the same `environment::git_subprocess_options` as the fetch (criterion 5), opens no transaction, has no time limit and reports `External git program failed:\n<stderr>`; `cancel.rs` kills git and its `ssh` children. Worker: reads and mutations run beside a check; network calls of a handle queue; every read queues behind a fetch.

Tests: `app/test/features/sync/sync_model_test.dart` (`_Rig`, groups `reload`, `poll`), `push_sheet_test.dart:2020-2270` (the island's buttons), `remote_sync_test.dart` (real worker, bare `file://` remote), `app/test/conformance/remote_sync_conformance_test.dart` (cancel rules of `FakeRemoteSync`; the check's cancel and a failing check have no case yet), `app/test/helpers/fake_remote_sync.dart` (`changesError` is one error for all remotes; `changesGate`), `features/home/project_graph_host_test.dart:140-310,680-760`, `features/graph/graph_out_of_date_notice_test.dart:29`, `features/settings/settings_window_test.dart:1009`, `app/test/app/menu/app_menu_model_test.dart:333`. The opening check adds a `changes origin` entry to `log` wherever the setting is on.

Catalogue: `app/widgetbook/folders/sync.dart` `_IslandStates` (its models poll at 5 min, so the opening check would put a badge on every one).

Design system: `components/overlays/StaleNotice.jsx:25` (Reload's tooltip; also in `_ds_bundle.js:4333`), `components/actions/IconButton.prompt.md`, "Fetch automatically" rows (`ui_kits/desktop/dialogs.jsx:288`, `components/settings/SettingsGroup.prompt.md:6`, `RemotesGroup.{jsx,d.ts}`), `readme.md:112` (the dated line to follow). How to edit `_ds_bundle.js` and its source hashes: `.claude/skills/design-artifacts/SKILL.md` § E and the readme's earlier entries.

## Tasks & Acceptance

**Execution:**

- [x] baseline -- run `cargo make test-app test/features/home/home_page_test.dart` before any change and note the failing tests by name.
- [x] `app/test/helpers/fake_remote_sync.dart`, `app/test/conformance/remote_sync_conformance_test.dart` -- an error per remote; conformance cases for a check cancelled while git runs (`jj.cancelled`) and for a check that fails with git's stderr (`jj.network_error`, the wrapper line first) -- the witnesses lean on both.
- [x] `packages/zanshin_ui/lib/src/controls/zs_icon_button.dart` + `test/controls/zs_button_test.dart` -- `onStop`: what a press runs while `busy`; with it the spinner shows, pointer, Space/↩ and VoiceOver activate it, the value still reads "busy", and the badge's count does not join the name. Without it busy stays as it is.
- [x] `app/lib/l10n/app_en.arb` -- the new and changed texts (Design Notes).
- [x] `app/lib/src/features/sync/sync_model.dart` -- tracer first: Reload asks the remotes and names the changes; then failures, stop, joining, the fetch rule, Off, the opening check.
- [x] `app/lib/src/features/sync/sync_island.dart` -- the two buttons' stop state.
- [x] `app/lib/src/features/graph/active_graph.dart`, `shell/shell_toasts.dart` -- docs.
- [x] `app/test/…` -- every row of the matrix; existing expectations that the opening check or a new text changes.
- [x] `app/test/features/sync/remote_sync_test.dart` -- real worker, two remotes with `git.fetch` naming the one that is not `origin`: Reload reports that remote's changes and the operation head stays the same.
- [x] `app/widgetbook/folders/sync.dart` -- the island while Reload waits for the remotes; the idle states stay without a badge; a Reload warning with git's lines.
- [x] design system files -- the words and the stop state, and one dated line in `readme.md`.

**Acceptance Criteria:**

- R18: WHEN the user clicks Reload and a remote has changes, the system shall show them in the toast and on the Fetch button (widget test on the island).
- R18: WHEN a check fails during Reload, the system shall show a warning with git's reason and shall not show "Up to date" (widget test).
- R18: WHEN a project opens, the system shall run the check once, and not at all while the setting is Off.
- R18: WHEN a check in the background fails, the system shall show no message.
- R18: WHEN Reload runs against a real remote, the system shall write no operation.
- R18: WHILE Reload waits for the remotes or a Fetch runs, the system shall name the stop in the button's tooltip and VoiceOver name, and a press by pointer, key or VoiceOver shall stop it.
- R18: WHEN ⌘R or View › Reload is used while a check waits, the system shall neither stop it nor start a second one.
- R18: The setting shall be called "Check for remote changes automatically", and Reload's tooltip shall be "Reads the project and the graph again and asks the remotes what changed there. Downloads nothing."

## Implementation Notes

Baseline of `home_page_test.dart` before any change: 56 pass, 5 fail: "a switch and a close during a fetch that never ends return at once and cancel the fetch", "a switch and a close with a refresh waiting behind a fetch or a push cancel it before they wait", "a switch from the capsule menu with the inspector open throws nothing, also after the window closes" (no fetch, and a fetch running), "closing the project with the inspector open throws nothing; the inspector goes with the graph".

## Plan Change Log

## Review Triage Log

### 2026-12-08 — Review pass
- verdicts: 36 findings — high 0, medium 6, low 19, false 11, maybe-false 0
- findings:
  - Blind Hunter
    - `[medium]` `[patch]` With the Push window open, Reload cannot be stopped, and its dry runs hold up the project's reads — the worker queues the dry runs behind the check. Reload now reads the window's remotes after the check and does not wait for it.
    - `[medium]` `[defer]` Only `stopFetch` deals with a call that waits behind a check; a push does not — the worker's older rule; in `deferred`.
    - `[false]` `[reject]` Reload during a running push offers a stop without effect — while a push runs, Reload's own reads wait too, so the stop is not offered and the check is not sent before the push ended.
    - `[low]` `[reject]` A double-click starts and stops the action — criterion 6 asks for exactly that second click, and the toast says what happened; a time guard would add state.
    - `[false]` `[reject]` The network holds back the local result, and ⌘R does nothing meanwhile — criteria 2, 4 and 6 ask for one message and for a ⌘R without effect; the graph itself shows at once.
    - `[false]` `[reject]` Reload in the out-of-date notice spins during the whole check — a graph that lands takes the notice away (`_degraded = null`), and the top bar's button stops the check.
    - `[false]` `[reject]` Reload can report answers from before the press — criterion 7: Reload reports the running check's result or failure, without a second dialog.
    - `[low]` `[patch]` A stop that comes too late for the last remote is reported as a stop — "Stopped checking the remotes" now shows only while an answer is missing.
    - `[false]` `[reject]` A stop hides failures that came before it — criterion 6 asks for a message without a warning.
    - `[low]` `[reject]` Reload, then Fetch, then a stop of the Fetch: no message about the remotes — the user stopped it and reads "Fetch stopped"; nothing false shows.
    - `[low]` `[reject]` While the setting is Off, Reload's badge stays after a `jj git fetch` in the terminal — it goes with the next Reload or Fetch; clearing it at each new operation would also clear a right number after every commit.
    - `[low]` `[reject]` From Off to 5 min, or after a stale opening, the first check comes with the next tick — the criterion asks for the opening; the app turning active checks too.
    - `[low]` `[patch]` `IconButton.prompt.md` describes a state the component has no prop for — it now says so.
    - `[low]` `[patch]` The setting's rename is incomplete — corrected in `projects_settings.dart` (and its generated file) and in the test's title. The prototype under `design/` keeps its own older name.
    - `[low]` `[patch]` A doc comment is over 120 characters — wrapped.
  - Edge Case Hunter
    - `[medium]` `[patch]` Reload with an open Push window and a hanging remote cannot be stopped — fixed with the first row.
    - `[low]` `[reject]` A stop while the next remote's check waits behind a push takes effect when the push ends — needs two remotes and a push started in between; the fix would be a second way to end a call.
    - `[low]` `[reject]` A double-click cancels the action — as above.
    - `[low]` `[reject]` The working copy turns stale while the check waits: the remaining remotes are not asked — the stale notice shows, the toast says nothing false, and the next check repairs the badge.
    - `[low]` `[reject]` A project opened while stale or with unreadable remotes gets its check late — rare, and the timer or the app turning active makes up for it.
    - `[low]` `[reject]` A Fetch that started during the check and was stopped: Reload says nothing about the remotes — as above.
    - `[low]` `[reject]` While Off, the badge can be out of date after a fetch in the terminal — as above.
    - `[medium]` `[patch]` Claim "a press shall stop it" does not hold with the Push window open — fixed with the first row.
  - Verification Gap Reviewer
    - `[medium]` `[patch]` The test for "a poll that began before a fetch drops its result" can no longer fail — it has two remotes now and checks the calls.
    - `[medium]` `[patch]` Stopping a Reload that joined the check in the background is not tested — test added.
    - `[low]` `[patch]` The stop message of a Reload with a Fetch behind it is not tested — test added.
    - `[low]` `[patch]` jj's own refusals and hints in Reload's warning are not tested — test added.
    - `[low]` `[patch]` No test shows that Reload re-reads an open Push window — covered by the new test for the first row.
    - `[low]` `[patch]` The docs of `reloadRemotes` still name View › Reload — corrected.
    - `[low]` `[patch]` The stale test's stand-in answers reads that jj refuses then — it refuses them now, and the test expects the warning the app shows, as before this story.
  - Intent Alignment Auditor (divergences it described)
    - `[false]` `[reject]` The notice's Reload has no stop — the notice goes once the graph lands; see above.
    - `[false]` `[reject]` ⌘R, View › Reload and the notice are not tested up to the remotes — existing tests drive each of them to the same `SyncModel.reload`, which the new tests cover.
    - `[false]` `[reject]` The real-worker test uses a scripted graph — the criterion is about the check, which that test runs against the real worker.
    - `[false]` `[reject]` No new test for the login — nothing changed there: the check and the Fetch share `git_subprocess_options`; criterion 10 is the check with a real dialog.
    - `[false]` `[reject]` Several remotes can each open a dialog — criterion 7 is about a second dialog for the same check; each remote needs its own login, as in a Fetch.
    - `[false]` `[reject]` The start of the app has no test of its own — it opens the project through the same `SyncModel` constructor.

Found beside the lenses while reading the diff, `[medium]` `[patch]`: a reason of a single long line was cut by the toast and had no tooltip. Every Reload warning has its whole text as tooltip now.

### 2026-12-08 — Review pass (follow-up)
- verdicts: 42 findings — high 0, medium 5, low 16, false 21, maybe-false 0
- findings:
  - Blind Hunter
    - `[medium]` `[patch]` With the Push window open Reload can still be impossible to stop — a dry run that waits behind the check holds up Reload's own reads, so `waitsForRemotes` stayed false. Reproduced in three orders: a new operation during Reload, a window opened while the background's check waits, a new choice in the window meanwhile. `waitsForRemotes` now holds then too.
    - `[low]` `[reject]` A tag of a tree or a blob reads "new" on every check, so "Up to date" never shows — true (`docs/ffi-abi.md`), but such tags are rare, and `git ls-remote` does not tell an object's type, so the fix is a new rule in the bridge. In "Known limits".
    - `[false]` `[reject]` A stop that comes too late hides a failure — the contract asks for it: after a stop "no warn or error tone, also when another remote failed before".
    - `[low]` `[reject]` carried: a Fetch that is stopped or fails drops Reload's result — the user reads the Fetch's own message; nothing false shows.
    - `[false]` `[reject]` A success message wider than the toast is cut — it wraps on up to 12 lines: a message over six remotes is painted whole (new test). The comment that said otherwise is corrected.
    - `[low]` `[reject]` "The remotes changed" can be misread beside "1 bookmark changed on fork" — the text is older than this story, both parts are true, and they meet only when the list of remotes changed outside the app; another wording is Ralph's.
    - `[false]` `[reject]` "Up to date" with remotes but no default fetch remote — criterion 3 counts the asked remotes, and criterion 1 asks only the default ones.
    - `[false]` `[reject]` carried: a joined check can report answers from before the press — criterion 7.
    - `[low]` `[reject]` Reload says "The remotes changed" after a read that jj had refused — the comparison with an empty list is unchanged from before this story; the message still names the remotes' changes.
    - `[low]` `[reject]` carried: from Off to 5 min, or after a stale opening, the first check comes with the next tick or the app turning active.
    - `[false]` `[reject]` carried: the notice's Reload has no stop — the notice goes once the graph lands, and the top bar's button stops the check.
    - `[low]` `[patch]` The test "leaving the project … stays open: false" ended before anything could show — it closes the project now, lets the waiting read answer and expects no message.
    - `[false]` `[reject]` A stop is logged as a failure — the line carries the code `jj.cancelled`, so it says what happened; no reader is misled.
    - `[low]` `[reject]` `syncReloadReadFailed` is a narrow name, and a later "Up to date" does not replace a warning — as before for failed reads; the older toast goes by itself after its time.
    - `[low]` `[patch]` carried: the prototype under `design/` keeps its own older name for the setting; nothing changed in this pass.
  - Edge Case Hunter
    - `[false]` `[reject]` A stop that comes too late with a failed remote shows no warning — as above, the contract asks for it.
    - `[medium]` `[patch]` The Push window's new plan during Reload blocks its reads — fixed with the first row.
    - `[low]` `[reject]` carried: a double-click cancels the action — criterion 6.
    - `[low]` `[reject]` A press meant to stop that lands just after the end starts a new run — in "Known limits"; a time guard would add state for a rare press.
    - `[low]` `[reject]` carried: a stop while the next remote's check waits behind a push takes effect when the push ends.
    - `[low]` `[reject]` A `jj git fetch` in the terminal while a joined check waits for its second remote: the first one's answer is out of date — needs three things at once; the next check corrects it.
    - `[low]` `[reject]` carried: a project opened while stale gets its first check late.
    - `[false]` `[reject]` A success message is cut without a tooltip — it wraps, as above.
    - `[false]` `[reject]` Claim "Reload writes no operation" fails with edited files — criterion 1 says it of the check, which opens no transaction and takes no snapshot; the snapshot belongs to the local reads, as before.
  - Verification Gap Reviewer
    - `[medium]` `[patch]` A second press during Reload's own reads is not tested — test added.
    - `[medium]` `[patch]` Unreadable push remotes or remote names: that the fetch remotes are still asked is not tested — two tests added.
    - `[low]` `[patch]` That a long message without a warning is painted whole is not tested — test added.
    - `[low]` `[reject]` The known failing home tests expect a call log without the opening's check — the intent excludes those tests; in "Known limits".
  - Intent Alignment Auditor (divergences it described)
    - `[medium]` `[patch]` Reload cannot be stopped when its reads queue behind a check — fixed with the first row.
    - `[false]` `[reject]` A stopped Reload whose local read failed is a warning — the warning is about that read, as the matrix asks ("today's warning"); the stop itself adds none.
    - `[false]` `[reject]` carried: the notice has no stop.
    - `[false]` `[reject]` The wrapper line shows when git printed nothing — there is no other reason to show, and criterion 4 asks for one.
    - `[low]` `[reject]` carried: the check at the opening can be missing.
    - `[false]` `[reject]` A Reload can record a snapshot — as above.
    - `[false]` `[reject]` Choices the intent leaves open (failures on lines of their own, a stopped Fetch cancels the check before it, "Stopped checking the remotes" when leaving did it) — Design Notes says each, and none contradicts a criterion.
    - `[false]` `[reject]` carried: the real-worker test uses a scripted graph.
    - `[false]` `[reject]` No test stops a real git from the button — the conformance cases show that the stand-in cancels as the real worker does, and the button's tests run on that stand-in.
    - `[false]` `[reject]` carried: ⌘R and View › Reload are tested one layer below, at the `SyncModel.reload` they call.
    - `[false]` `[reject]` carried: the notice's Reload is tested by its callback.
    - `[false]` `[reject]` carried: the opening is mostly tested by building `SyncModel`; `home_page_test.dart` has one case from the session.
    - `[false]` `[reject]` No test goes from the settings control to the badge — each half is tested, and the session between them is older code.
    - `[false]` `[reject]` carried: the login dialog is not exercised — criterion 10.

Found beside the lenses while reading "Witnesses" against the tests, each `[low]` `[patch]`:

- "a stale working copy … once Reload finds it repaired, they are" could not fail on its second rule, that Reload waits for the graph then: the graph always landed first. The graph lands last now.
- Two rules had no test: no further remote is asked once the working copy turns stale, and a Reload does not join a check that leaving cancelled. Tests added.
- Several entries recorded a failure that came from another change, mostly the missing check at the opening. Each was seen failing on its own rule now (`### Verification notes`).

## Design Notes

**One check.** A check keeps, per remote, its answer (the changes) or its failure, and goes on to the next remote after a failure; a cancel or a closed handle ends it. The background's `poll()` and Reload share the one that runs. Reload takes the running check when it is pressed, not after its local reads: a check that fails in between would otherwise be followed by a second login dialog. Remotes in the freshly read default list that this check did not ask are asked by Reload. The local reads and the check run side by side; Reload fixes its local result when the local reads are done.

**Badge.** Each answer replaces that remote's entry, a failed remote keeps its entry. The result of a check that only the background wanted is dropped when the setting was turned Off meanwhile. `remoteChanges` no longer hides findings while Off; turning the setting Off clears them.

**Message.** Parts joined by " · ": the local result or the failed local read, then the changes per remote in the remotes' order, then (last, since git's text has several lines) the failures, each on its own line after the first; or "Stopped checking the remotes" in place of the failures. No part at all: "Up to date", unless a Fetch, a graph error or a stale working copy forbids it; then no toast. Warn tone, `warned` and the Reload kind with a failure or a failed read.

**Leaving the project** cancels the check without the user's stop: Reload then reports as a stopped fetch does, through `_cancelled`, only if the project stays open.

**New words** (the rest is in the ticket): VoiceOver names "Stop checking the remotes" and "Stop the fetch"; tooltips "Asking the remotes what changed there. Click to stop." (no ⌘R beside it, since ⌘R does not stop) and, under "Fetching… N%", "Click to stop."

## Verification

**Commands:**

- `cargo make test-app test/features/sync` / `test/conformance/remote_sync_conformance_test.dart` / `test/features/home` / `test/features/settings` / `test/features/graph/graph_out_of_date_notice_test.dart` / `test/features/graph/graph_toasts_test.dart` / `test/app` / `test/l10n` / `test/architecture` -- expected: green, but for the five known failures of `home_page_test.dart`; then the whole `cargo make test-app` once, with no other new failure
- `flutter test` in `packages/zanshin_ui` -- expected: green
- `cargo make --allow-private test-dart-analyze`, `cargo make --allow-private test-ui-analyze` -- expected: no finding
- `dart format --set-exit-if-changed` over the touched Dart packages -- expected: unchanged

**Manual checks:**

- The catalogue (`flutter run -d macos -t widgetbook/main.dart` from `app/`, Marionette `zanshinCatalogue.open`): the sync island's states, the Reload warning, Settings › Project with the longer row name; compared with the DS cards.

### Verification notes

**Checks**

- `cargo make test-app test/features/home/home_page_test.dart` before any change: 56 passed, 5 failed (Implementation Notes).
- `cargo make test-app` for `test/features/sync`, the conformance test, `test/features/settings`, the notice test, `graph_toasts_test.dart`, `test/app`, `test/l10n` and `test/architecture`: 771 passed, 1 failed (the notice's old tooltip text, then adapted).
- `cargo make test-app test/features/home` plus the notice test: 72 passed, the 5 known failures.
- The whole `cargo make test-app`, after the last change in `app/lib`: 3983 passed, 5 failed, exactly the known five.
- After the last edit of the catalogue and the last witness run: `test/features/sync` plus the conformance test, 317 passed; `test/widgetbook`, `settings_window_test.dart` and the notice test, 662 passed.
- `flutter test` in `packages/zanshin_ui`: 614 passed.
- `test-dart-analyze` and `test-ui-analyze`, at the end: 0 findings each. `dart format --set-exit-if-changed` in `app` and `packages/zanshin_ui`, at the end: 0 changed.
- `node --check` on `_ds_bundle.js`: passes.
- An early test run hung for 10 minutes: the test awaited a fetch behind a held check. It was stopped and the test corrected.
- After the review's fixes: the whole `cargo make test-app`, 3989 passed, 5 failed, again exactly the known five; `flutter test` in `packages/zanshin_settings`, 67 passed (a comment and its generated file changed there); `test-dart-analyze`, `test-ui-analyze` and `test-settings-analyze`, 0 findings; `dart format --set-exit-if-changed` in the three packages, 0 changed.
- In the follow-up review, with its fix: the whole `cargo make test-app`, 4000 passed, 5 failed, again exactly the known five; the conformance test, 34 passed; `test-dart-analyze`, 1 finding (the order of two members in a test), then corrected, 0 findings; `dart format --set-exit-if-changed` in `app`, 0 changed; `test/features/sync` after that last edit, 300 passed. `packages/zanshin_ui` and the other packages did not change in this pass, and neither did anything the catalogue shows, so their checks were not repeated.
- Not run: `cargo make test`, `test-full`, `coverage` (gate rule). No Rust file changed.

**Manual check** in the catalogue, then stopped:

- The sync island: idle without a badge, badge 2, Reload waiting, Fetch running, no remote, no default, unreadable, stale, no project. A click on the waiting Reload and on the running Fetch stopped each.
- The Reload warning: warn tone, git's four lines and its empty line readable, badge 2.
- Settings › Project: "Check for remote changes automatically" fits on one line beside its three choices.
- The DS cards were compared by their source, not rendered: they need a web server, and only the catalogue may run in the background.

**Witnesses**

`sync_island_test.dart` against the unchanged model (35 failed, 7 passed):

- "4 bookmarks changed on origin…" and its five variants: expected that text, actual "Up to date".
- "the local result stands before the remotes, in their order": actual only "The graph is at a new operation".
- "\"Up to date\" shows only once every remote answered…": expected empty, actual "Up to date".
- "a remote that refuses…": badge expected 3, actual null.
- "a git that says nothing still gives a reason": actual "Up to date".
- "a remote added since the last read is asked…": expected `['changes fork', 'changes origin']`, actual `[]`.
- "keeps its warning before what the remotes answered": the remotes' part was missing.
- "a graph that ends in an error…": asked expected 1, actual 0.
- "a stale working copy…": expected empty, actual "Up to date".
- "a click / Space / VoiceOver on Fetch while it fetches…": expected "Stop the fetch", actual "Fetch".
- "a stopped Reload keeps the local result…": StateError, the log was empty.
- "a stop asks no further remote…": expected "Stopped checking the remotes", actual "Up to date".
- "⌘R while Reload waits…": expected `['changes origin']`, actual `[]`.
- "a stopped Fetch that waits behind a check…": busy expected false, actual true.
- "Reload reports the check that already runs…": `changes upstream` missing.
- "a check in the background that fails during Reload's local reads…": actual "Up to date".
- "while a Fetch runs… new operation: false" and "a Fetch that starts before the check ends…" (two): an extra "Up to date".
- "runs once when a project opens…" and "fails without a message and goes on…": expected two calls, actual `[]`.
- "turned Off while it runs…": badge expected 1, actual null. "turned Off between two answers…": expected 4, actual null.
- "leaving the project cancels the check of a Reload…" (two): expected `['changes origin', 'cancel changes origin']`, actual `[]`.

With one rule taken back for one run:

- "a click / Space / VoiceOver on Reload while it waits for the remotes stops the check without a warning" (`stopReload` without its effect): expected `['changes origin', 'cancel changes origin']`, actual `['changes origin']`. "a stopped Reload keeps the local result…" and "a stop asks no further remote…" failed in the same run.
- "the local result is the one the reads found…" (compared after the check): expected "Up to date", actual "The graph is at a new operation".
- "unreadable fetch remotes: none is asked": expected empty, actual two calls.
- "a fetch the stop came too late for shows its result" (the flag not reset): expected the error "Cancelled", actual "Fetch stopped".
- "while Reload waits, a tick or the app turning active starts no check" (no guard): expected one call, actual three.
- "does not run while Off…" (no guard): expected empty, actual two calls.

Other files:

- `remote_sync_test.dart`, real worker, "Reload names what changed on the remote that git.fetch names; it downloads and writes nothing": with the old model the badge was null instead of 2 and the toast "Up to date" instead of "2 bookmarks and 1 tag changed on fork"; with a Reload that fetches, the operation heads differed.
- `zs_button_test.dart`, "busy with onStop: …": `expect(stops, 1, reason: 'the click')` failed while `onStop` was declared but unused.
- `settings_window_test.dart`, "Check for remote changes writes the project entry" (old name in the app): found 0 widgets with "Check for remote changes automatically".
- `graph_out_of_date_notice_test.dart`: the old expectation found 0 widgets with the new tooltip.
- `remote_sync_conformance_test.dart`, "a fetch sent while a check runs waits for it, also once it is cancelled": failed for the old `FakeRemoteSync`, passed for the real worker; the assertion line was not kept.

After the review, `sync_island_test.dart` and `sync_model_test.dart`:

- "with the Push window open Reload can be stopped too…" (before the fix): expected "Stop checking the remotes", actual "Reload".
- "a stop that came too late for the last remote shows its answer" (before the fix): actual "4 bookmarks changed on origin · Stopped checking the remotes".
- "the tooltip has the whole reason: a single line…" (before the fix): tooltip expected, actual null.
- "the tooltip has the whole reason: a refusal of jj's…" (hints taken back): the hint was missing.
- "a poll that began before a fetch drops its result and asks no further remote…" (guard taken back): badge expected null, actual 1.
- "a Reload that joined the check in the background: a stop ends it…" (guard taken back): `changes origin` came a second time.
- "a stopped Reload lets the Fetch that waits behind its check run" (message taken back): "Stopped checking the remotes" was missing.

No witnesses, they hold behaviour that was there before: "a project without a remote is up to date", "while a Fetch runs… new operation: true", and the conformance cases for a cancelled and for a failing check.

In the follow-up review, `sync_island_test.dart`. Before the fix:

- "with the Push window open and the graph at a new operation Reload can be stopped too" and "Reload can be stopped too while a dry run of the Push window waits…" (two): expected "Stop checking the remotes", actual "Reload". The first one also without the sheet's notification: the same line.

With one rule taken back (up to five rules of different tests in one run):

- "a second press during Reload's own reads stops nothing" (the stop offered from the start): expected "Reload", actual "Stop checking the remotes".
- "unreadable default push remotes / remote names: the fetch remotes are asked all the same" (asked only when every read worked): "4 bookmarks changed on origin" was missing.
- "a message wider than the toast shows whole, on several lines" (one line for a success): `didExceedMaxLines` expected false, actual true.
- "a stale working copy…" (Reload does not wait for the graph): expected "…4 bookmarks changed on origin", actual "The remotes changed". The entry above for this test is from before its stand-in refused the reads.
- "asks no further remote once the working copy is stale" (no guard): `changes upstream` came.
- "a Reload after the project stayed open joins no check that leaving cancelled" (no guard; also when leaving does not mark the check): the second `changes origin` was missing.
- "leaving the project cancels the check of a Reload…": `false` without the guard for a closed project: expected no message, actual one. Both without the wait for the switch: expected empty, actual "Stopped checking the remotes".
- "turned Off while it runs…" (the answer counts all the same): badge expected null, actual 1.
- "fails without a message and goes on…" (a failure ends the check): `changes upstream` was missing. "a remote that refuses…" failed in the same run on its second warning, and, when a failed remote loses its number, with badge 4 instead of 6.
- "⌘R while Reload waits…" (no guard): `changes origin` came twice.
- "Reload reports the check that already runs…" and "a check in the background that fails during Reload's local reads…" (Reload never joins): `origin` was asked twice.
- "a Fetch that starts before the check ends…" (two; the check is reported all the same): "4 bookmarks changed on origin" or the warning showed beside "Nothing changed."
- "a stop asks no further remote…" (no guard): `upstream` asked once instead of never.

No witness: the conformance case "a read runs beside a check, but not once a dry run waits behind that check" holds older behaviour. It shows, against the real worker too, the rule the Push window tests lean on.

**Known limits**

- A tag of a tree or a blob reads as new on every check (`docs/ffi-abi.md`): Reload then always names that tag and never says "Up to date".
- A Push window closed while its dry run still waits behind a check: Reload's reads wait for that check too, without a stop on Reload.
- A stopped Reload whose check waits behind a push answers only once that push ends.
- A press that begins on the stop and is released after the run ended starts a new run.
- A project opened with a stale working copy or unreadable remotes gets its first check from the timer or when the app turns active.
- As before this story, a Reload pressed before the remotes were first read says "The remotes changed".
- The five known failing home tests expect a call log without the opening `changes origin`; whoever repairs them must add it.
- The prototype in `_bmad-output/implementation-artifacts/design/` (`settings.jsx`, `remotes.jsx`, `DESIGN-SYSTEM-SYNC.md`) still says "Fetch automatically"; it is outside this plan.

## Auto Run Result

Status: built

**Summary.** Reload also asks the default fetch remotes what changed there and names it per remote, or git's reason when a remote could not be checked. "Up to date" shows only when every asked remote answered without a change. The check in the background also runs once when a project opens and stays silent on a failure. A second press on Reload (while it waits for the remotes) or Fetch stops it. Criterion 10 is Ralph's, in `deferred`.

**Files changed**

- `app/lib/src/features/sync/sync_model.dart` -- the shared check, Reload's message, the stops, the check at the opening, the badge while Off
- `app/lib/src/features/sync/sync_island.dart` -- the stop state of Reload and Fetch
- `packages/zanshin_ui/lib/src/controls/zs_icon_button.dart` -- `onStop`
- `app/lib/l10n/` -- the new and changed texts
- `active_graph.dart`, `graph_out_of_date_notice.dart`, `settings_project_tab.dart`, `settings_view_model.dart`, `shell_toasts.dart`, `projects_settings.dart` (and its generated file) -- comments
- `app/test/` and `packages/zanshin_ui/test/` -- the new `sync_island_test.dart`, a real-worker test, conformance cases, `FakeRemoteSync` with the worker's queue, adapted expectations
- `app/widgetbook/folders/sync.dart` -- the waiting island, the Reload warning
- `_bmad-output/implementation-artifacts/design_system/` -- the words, the stop state, a dated line in `readme.md`; not published

**Review, first pass.** 36 findings from four lenses: 14 patched, 1 deferred, 21 rejected; each rejected one has its reason in `## Review Triage Log`. One more defect was found beside the lenses and patched (the tooltip of a single long line). Patched entries by verdict: medium 4 (with that one), low 9.

**Review, follow-up pass.** 42 findings from four lenses, 15 of them carried from the first pass. Nothing new was deferred, and each rejected finding has its reason in `## Review Triage Log`. One defect in the app: with a dry run of the Push window waiting behind the check, Reload could not be stopped. It can now. The other patches are tests: a second press during Reload's own reads, unreadable push remotes or remote names, a long message, and the project that closes. Reading the witnesses gave three more: a test that could not fail on one of its rules, and two rules without a test. Patched entries by verdict: high 0, medium 3, low 5.

**Follow-up review recommended: false.** This pass patched no `high`.

**Verification.** `### Verification notes` lists every check, its outcome and the witnesses. The app's tests pass except for the five that failed before this story.

**Residual risks.** The "Known limits" above, and the login dialog itself, which nobody has tried yet (criterion 10).
