---
title: 'Fetch and Push say "No remote" only when the project has none, and their tooltips never leave the remote''s name empty'
type: bugfix
ticket: '65'
created: '2026-12-08'
status: built
baseline_revision: '514b8985111bc1c9e8bde04d6fa840e2ef32c999'
route: full
route_source: auto
risk: low
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - _bmad-output/project-context.md
warnings: [oversized]
deferred:
  - summary: >-
      A default push remote written while the open Push window is busy (re-planning, pushing, running a fix-it) never
      reaches it, so the window can show one remote as chosen while its command pushes to another.
    evidence: |-
      `PushSheetModel.reloadRemotes` returns while `_busy`, and nothing asks again once the sheet is ready. `_defaults`
      and `_chosen` then both stay `[origin]`, so `_remotesArg` is null and the push runs without `--remote`: jj takes
      the new `git.push`. Older than this story: before it, a write of `git.push` in Settings never reached an open
      Push window. The story closed the case of an idle window only. A `git.push` changed outside the app has the same
      effect on an idle window.
    location: >-
      app/lib/src/features/sync/push_sheet_model.dart:297
    severity: medium
    resolved: >-
      2026-12-08 — fixed (plan-14-65-closing-run, commit 31e14e82): a busy Push window takes the new default once it is
      ready, and a push without `--remote` first checks that jj's default is the one shown.
---

<intent-contract>

## Intent

**Traces:** R18

**Problem:** When jj refuses to read the remotes, the app keeps empty lists and takes them for a project without a remote: Fetch and Push say "No remote", Settings › Project says "No remotes". With no name to show, the tooltips of Fetch and Push have a gap ("bookmarks from ;", "push to ").

**Approach:** Keep "jj refused the read" and "not read yet" apart from "read, and there is none" in `SyncModel` and `SettingsViewModel`, and let each place that shows an empty list say which it is. Tooltips get a wording without a name.

## Boundaries & Constraints

**Always:**
- Texts are fixed (Ralph, 2026-12-08): "The remotes could not be read" · "No remote" · "No default remote to fetch from" · "Downloads new commits and bookmarks; your own changes stay as they are." · "Choose what to push".
- "Working copy is stale" wins over every reason here. When Fetch and Push are enabled does not change.
- `jj.not_a_git_repo` is a project without a remote, not a failed read.
- Strings go through `app/lib/l10n/app_en.arb` + `flutter gen-l10n` (in `app/`); generated files are committed. Comments and ARB descriptions name no story. Edit files with Edit/Write, never sed/perl/python/heredocs.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.
- The graph's error card (14.55, 14.63). Reload asking the remotes and Reload's messages (14.67), except that a project without a Git backend no longer counts as a failed read. Fetching or pushing while jj refuses the config. Publishing the design system to claude.ai. Rust, FFI or `packages/` changes.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R18 | Every read refused | fetch, push and names reads throw `jj.config_error` | Fetch and Push disabled, "The remotes could not be read" | after the graph loads again, both enabled and naming the remote |
| R18 | No remote | all lists read, empty; or every read refuses `jj.not_a_git_repo` | both disabled, "No remote" | none |
| R18 | No default fetch remote | names `[fork, mirror]`, fetch and push lists empty | Fetch disabled, "No default remote to fetch from"; Push enabled, "Choose what to push" | none |
| R18 | Only the fetch default refused | names `[origin]`, fetch read throws | Fetch "The remotes could not be read"; Push enabled | none |
| R18 | Only the names refused | fetch `[]`, names read throws | both "The remotes could not be read" | none |
| R18 | Before the first answer | reads still out | both disabled without a reason, tooltips without a gap | none |
| R18 | Re-read running after a refusal | earlier read refused, next one still out | the reason stays "The remotes could not be read" until the answer | never "No remote" in between |
| R18 | Settings, reads refused | `remotes()` throws | list row, Fetch from and Push to say "The remotes could not be read"; a configured `git.fetch = "origin"` shows "origin", not "origin — not a remote" | shows the remotes once the graph loads again |
| R18 | Settings, no remote | read, empty; or `jj.not_a_git_repo` | "No remotes yet. Fetch and push need one." and "No remotes", as today | none |
| R18 | Settings, no default remote | remotes `[fork, mirror]`, no default, key unset | Fetch from / Push to are selects showing "—" and offering the remotes | none |

</intent-contract>

## Code Map

- `app/lib/src/features/sync/sync_model.dart` -- `_fetchRemotes`, `_pushRemotes`, `_remoteNames`, `_remotesFailed` (101-107), getters (132-160), `reload` (189-239), `poll` (296), `_loadRemotes` (482), `_read` (524: any refusal becomes an empty list). `_graphChanged` already reads again once the graph loads after a refusal.
- `app/lib/src/features/sync/sync_island.dart` -- `_disabledReason` (85), `_FetchButton`, `_PushButton`; class doc lists the reasons. A non-null `disabledReason` disables a `ZsControlCore`, so it must be null whenever the button is enabled.
- `app/lib/src/features/settings/settings_view_model.dart` -- `remoteList`, `fetchDefault`, `pushDefault` (125-137), `configFileSaved` (342), `_load` resets (558), `_readRemotes` (649: a refusal only logs), `_written` (691).
- `app/lib/src/features/settings/settings_remotes_group.dart` -- `_Rows` (186), the empty row.
- `app/lib/src/features/settings/settings_project_tab.dart` -- `_RemoteDefaultRow` (291), `_RemoteSelect` (345). `ZsSelect` shows "—" for a value no option has.
- `app/lib/src/features/graph/active_graph.dart` -- `GraphMenuSync.reloadRemotes`, how Settings tells the project window's sync.
- `app/lib/l10n/app_en.arb` -- near `syncFetchTooltip` (2660) and `settingsNoRemotes` (2387).
- `app/test/helpers/fake_remote_sync.dart` -- `remotesError` refuses all reads, `namesError` the names only, `fetchRemotesGate` holds one. `app/test/helpers/fake_settings_reads.dart` -- its defaults ignore `remoteList`; jj keeps only defaults that exist.
- Tests: `app/test/features/sync/push_sheet_test.dart` (island tests from 1756, `_Rig`), `sync_model_test.dart`, `remote_sync_test.dart` (real worker), `app/test/features/settings/settings_remotes_group_test.dart` (`_pump`, `SettingsRig`).
- `app/widgetbook/folders/sync.dart` (`_DemoSync` 259, `_IslandStates` 531), `app/widgetbook/folders/windows.dart` (Settings use cases 153, `_OpenSettingsWindow`, `_DemoSettingsReads`, `_DemoSettingsModel`).
- Checked, no change needed: the Push sheet shows jj's error (`planError`); `worker_project_repos.dart` rethrows anything but `jj.not_a_git_repo`; the tag popover has its own unread state; bookmark rows take remotes from the bookmark list.

## Tasks & Acceptance

**Execution:**
- [x] `app/test/features/sync/push_sheet_test.dart`, `sync_model_test.dart` -- red first: the sync rows of the matrix, read from the buttons (enabled, hint, tooltip in the semantics node) -- the witnesses
- [x] `app/test/features/sync/remote_sync_test.dart` -- real worker: a broken repo config refuses all three reads with a code other than `jj.not_a_git_repo` and they answer again after the repair; two remotes without `origin` give names and empty defaults; a repository without a remote gives empty lists -- shows that the stand-in's states are jj's
- [x] `app/lib/l10n/app_en.arb` + generated -- the four new texts
- [x] `app/lib/src/features/sync/sync_model.dart` -- hold the three answers as one value set at once, null = refused, the whole null before the first read; expose why Fetch or Push has no remote; a refused fetch read keeps the poll's findings
- [x] `app/lib/src/features/sync/sync_island.dart` -- map that to the reason; tooltips without a name when the list is empty
- [x] `app/test/helpers/fake_settings_reads.dart`, `settings_remotes_group_test.dart` -- the defaults keep only remotes that exist; red first: the Settings rows of the matrix
- [x] `app/lib/src/features/settings/settings_view_model.dart`, `settings_remotes_group.dart`, `settings_project_tab.dart` -- tell read, refused and not read yet apart; nothing is claimed before the first answer; a write of `git.fetch` / `git.push` and a saved config file reload the project window's remotes, so the reason on Fetch stays true
- [x] `app/widgetbook/folders/sync.dart`, `windows.dart` -- `_DemoSync`'s defaults follow `names`; island states for refused and no default; a Settings use case whose remotes jj refuses -- for the visual check
- [x] `_bmad-output/implementation-artifacts/design_system/components/settings/RemotesGroup.prompt.md`, `readme.md` -- the new texts, as a dated "from the app" entry like its neighbours

**Acceptance Criteria:**
- R18: WHILE jj refuses the reads of an open project's remotes, the Fetch and Push buttons shall be disabled with "The remotes could not be read".
- R18: WHEN jj reads the remotes again, Fetch and Push shall be enabled and name the remote without a restart.
- R18: WHILE a project has no remote, Fetch and Push shall be disabled with "No remote".
- R18: WHILE a project has remotes but no default remote to fetch from, Fetch shall be disabled with "No default remote to fetch from".
- R18: WHILE there is no name to show, the tooltips of Fetch and Push, also to VoiceOver, shall have no gap.
- R18: WHILE the remotes could not be read, no row of Settings › Project shall claim that there is none or that a configured one is not a remote.
- R18: WHEN Settings writes `git.fetch` or `git.push`, or saves a config file, the buttons shall follow the new default.

## Implementation Notes

- `SyncModel` holds the record of the Design Notes and says why a button has no remote with `fetchMissing` and `pushMissing` (`MissingRemote`: `none`, `noDefault`, `unreadable`). `SyncIsland` maps that to the text.
- `SettingsViewModel.remotesRead` is true after a list, false after a refusal, null before the first answer. A select marks a name "not a remote" only while it is true.
- The text "The remotes could not be read" is one string, `remotesUnreadable`, for the island and Settings.
- A write of `git.fetch` or `git.push` and a saved config file call the project window's `reloadRemotes`, as the remote verbs do. An open, idle Push sheet keeps the remotes chosen in it while neither the remotes nor the default push remotes changed.
- A write of `git.fetch` or `git.push` also re-reads the remotes in Settings, so Trunk offers the bookmarks of the new default remote.
- In Settings only a refusal of the remotes themselves counts as "could not be read". A default or the Trunk bookmarks that jj refuses read as none and hide nothing else.
- A poll without a known fetch remote, or after jj refused any of the three reads, reads all the remotes again and keeps the answer, so a config file repaired outside the app enables Fetch and Push at the next poll.
- The Push sheet takes what it reads of the remotes and the config at once. A load jj refuses half-way leaves the lists the choice was made from, so the next load sees what changed.
- Fetch from and Push to write the remote's name as a TOML string: jj would store a remote named `1` as a number and then refuse the default remotes.
- `FakeSettingsReads` now keeps only defaults that exist, as jj does, and can refuse the default fetch remotes, the default push remotes or a remote's bookmarks alone. `FakeRemoteSync` can refuse the fetch remotes, the push remotes or the push config alone.
- The new catalogue use case is `windows/settings-window/remotes-not-read`.

## Plan Change Log

## Review Triage Log

### 2026-12-08 — Review pass
- verdicts: 34 findings — high 0, medium 12, low 16, false 6, maybe-false 0
- findings:
  - Blind Hunter
    - `[medium]` `[patch]` Settings says "The remotes could not be read" when jj refuses only one default — real: one `try` held the remotes, the defaults and the Trunk bookmarks. `_readRemotes` now reads the defaults and the bookmarks through `_namesOrNone`; only a refusal of the remotes sets `remotesRead` to false.
    - `[medium]` `[patch]` A pick of Fetch from or a saved config file resets the remotes chosen in an open Push window — real: `PushSheetModel.load` always took the defaults. It now keeps the choice while the remotes and the defaults are unchanged.
    - `[low]` `[patch]` Trunk keeps the old remote's bookmarks after a pick of Fetch from — real; `_written` now re-reads the remotes in Settings too.
    - `[low]` `[patch]` `RemotesGroup.prompt.md` says all three rows show the message whenever jj refuses, but remotes read before stay — real; the text now says both.
    - `[low]` `[reject]` Settings shows the old remotes after a later refusal without a sign — real but unlikely: Settings re-reads at a new operation, which lands only when the graph loads, and then jj reads the remotes too. The rows claim nothing false. A sign would need a new element.
    - `[low]` `[reject]` The message does not give jj's reason — the texts are fixed by the story's criteria, and the graph's card shows the reason.
    - `[medium]` `[patch]` A poll learns the fetch remotes but Fetch stays disabled — real: `poll` used the answer and dropped it. It now goes through `_loadRemotes`.
    - `[false]` `[reject]` An older read of the remotes can overwrite a newer one — the worker answers the calls of one handle in the order they arrive, and each load sends its reads one after the other, so the older load ends first.
    - `[false]` `[reject]` "No default remote to fetch from" is wrong for `git.fetch = "gone"` — there is no existing default remote to fetch from; Settings shows "gone — not a remote".
    - `[low]` `[reject]` Reload says "The remotes changed" when jj reads them again after a refusal — unchanged by this story, pinned by an existing test; 14.67 rewrites the message.
    - `[low]` `[reject]` An empty `shown` is the same as `git.fetch = ""` — the select showed a blank name for it before. Nobody writes that value in everyday use, and the fix is another branch.
    - `[low]` `[patch]` No test picks Push to — real; "a picked default push remote is named by Push" added.
    - `[low]` `[patch]` The doc of `SyncIsland` quotes a tooltip text that no longer exists — real; corrected.
    - `[false]` `[reject]` The literal `jj.not_a_git_repo` is repeated — error codes are compared as literals throughout the app; the finding names no place that would diverge.
    - `[low]` `[reject]` The catalogue has no Settings state with "—" — a widget test reads it; the state would need another parameter in the demo.
  - Edge Case Hunter
    - `[medium]` `[patch]` A refusal of one default hides the remotes in Settings — fixed with the first finding.
    - `[low]` `[patch]` Settings does not re-read its own remotes after a write of a default — fixed with the Trunk finding.
    - `[medium]` `[patch]` The choice in the Push sheet is reset — fixed as above.
    - `[medium]` `[patch]` `poll` drops the remotes it read — fixed as above.
    - `[low]` `[reject]` A Settings window closed while a config file is being written does not tell the project window — that was so before for the graph too; the next poll, operation or Reload reads the remotes. Unlikely, and the fix reorders the save.
    - `[low]` `[reject]` `git.fetch = ""` looks like no default — as above.
  - Verification Gap
    - `[low]` `[patch]` The `git.push` half of the write is untested — test added, seen failing without that half.
    - `[medium]` `[patch]` A refusal of one default is untested in Settings — test added with the fix.
    - `[low]` `[patch]` The reset of `remotesRead` at a project switch is untested — added to "a switch to no project drops everything the project read", seen failing without the reset.
    - `[medium]` `[patch]` Other: a refusal of one default shows as all refused — fixed as above.
    - `[low]` `[patch]` Other: Trunk choices stay old — fixed as above.
    - `[medium]` `[patch]` Other: the choice in the Push window is reset — fixed as above.
  - Intent Alignment Auditor
    - `[low]` `[reject]` Settings keeps the remotes it read before a refusal, the buttons do not — as the fifth finding of the Blind Hunter.
    - `[medium]` `[patch]` A partial refusal reads differently in the top bar and in Settings — fixed as above.
    - `[medium]` `[patch]` "WHEN jj reads the remotes again" does not cover a repair outside the app that the graph does not notice — the poll now covers it.
    - `[medium]` `[patch]` Effect: the Push window's choice is reset — fixed as above.
    - `[false]` `[reject]` Effect: Reload in a project without a Git backend says "Up to date" — intended: such a project has no remotes, so no read failed.
    - `[false]` `[reject]` Effect: the badge stays on a disabled Fetch — intended by the plan: a refused read does not say that the findings are gone.
    - `[false]` `[reject]` Effect: no reason before the first answer — intended: nothing is known yet, and "No remote" may only be said when there is none.

### 2026-12-08 — Review pass (follow-up)
- verdicts: 41 findings — high 0, medium 5, low 31, false 5, maybe-false 0
- witnesses: every entry was read against its test and can fail on its change. Two changes of behaviour had no test (the two gaps of the Verification Gap lens), and two had one only at the model (the last two rows of the Intent Alignment Auditor). All four are patched.
- findings:
  - Blind Hunter
    - `[medium]` `[patch]` A half-failed load of the Push sheet leaves a removed remote chosen — real: `load` stored the names before the next read was refused, so the next load saw no change and kept the old choice. The three answers are now set at once; the guard for an empty choice is no longer needed and is gone.
    - `[low]` `[patch]` The same half-failed load leaves the sheet on "checking" — real: a new default without the new choice changed the command without a check. Fixed with the first finding.
    - `[medium]` `[defer]` A default push remote written while the sheet is busy is dropped; the window then shows one remote and pushes to another — real, and older than this story: before it, such a write never reached an open sheet. See `deferred`.
    - `[low]` `[reject]` `load` does not mark the sheet busy while it reads, so a Push pressed then is overwritten by the re-plan — real and older; it takes a click in the Push window within the short reads after a write in Settings. The fix is another guard.
    - `[low]` `[patch]` The poll does not read again when only the names were refused — real: the condition asked only for the fetch remotes. It now also holds after any refused read.
    - `[low]` `[reject]` Settings does not recover with the buttons after a repair outside the app — real only when the graph never noticed the broken config: else Settings reads again when the graph loads. Opening Settings again reads too. The fix needs a new link from the sync to Settings. With the poll Off the buttons wait too: a named residual risk.
    - `[low]` `[reject]` The user never learns why the remotes could not be read — carried: the texts are fixed by the story's criteria, and the graph's card shows the reason.
    - `[low]` `[reject]` Settings gives no sign that its list is old after a refused re-read — carried: the rows claim nothing false; a sign would need a new element.
    - `[low]` `[reject]` `_namesOrNone` turns a refusal into "none"; a refused read of the bookmarks clears the Trunk choices — a default jj refuses alone has a value of a wrong type, and the row then shows that value, not "—". Bookmarks refused while the remotes are read were not shown to happen; the next read brings them back. The fix adds a state.
    - `[false]` `[reject]` Overlapping `_readRemotes` calls can finish out of order because one has a fourth read — for the two to differ, the older call must have its differing answer before the newer call is sent. It is then at least one read ahead, has at most three reads left, and the newer call has three. The worker answers a handle's calls in order, so the older one ends first.
    - `[low]` `[reject]` Reload says the remotes changed when they only became readable — carried: pinned by an existing test; 14.67 rewrites the message.
    - `[low]` `[patch]` Picking a remote whose name parses as TOML writes the wrong type — real: a picked remote `1` was stored as a number, and Fetch then said "The remotes could not be read". The pick now writes a TOML string (`setString`), as Trunk does.
    - `[low]` `[reject]` `RemotesGroup.jsx` cannot show the states its prompt describes — real; the readme entry says that no component changed, as its neighbours do. The fix is a new property and a new card.
  - Edge Case Hunter
    - `[medium]` `[patch]` A half-failed load keeps the old choice — fixed with the first finding.
    - `[medium]` `[defer]` A reload is dropped while the sheet is busy — deferred with the finding above.
    - `[low]` `[patch]` The poll never asks again after only the names or the push defaults were refused — fixed with the poll's condition.
    - `[low]` `[reject]` Reload's toast after a refused read — carried, as above.
    - `[low]` `[reject]` Settings keeps "could not be read" after a repair the graph did not notice — as above.
    - `[low]` `[reject]` Overlapping reads: an older answer overwrites a newer one, or sets `remotesRead` to true after a refusal — the first half is false, as above. The second needs the config to break between two reads of one load; the rows then show the remotes just read. Nobody meets it, and the fix is a serial number.
    - `[low]` `[reject]` `git.fetch = ""` shows a blank select — carried: it did before; nobody writes that value in everyday use.
    - `[low]` `[reject]` Trunk loses its choices after one refused read — as above.
    - `[low]` `[reject]` A config page closed during its save does not tell the buttons — carried: it was so before for the graph too; the next poll, operation or Reload reads the remotes.
  - Verification Gap
    - `[low]` `[patch]` No test refuses only the default push remotes in Settings — two tests added, for the push default and for the remote's bookmarks; both seen failing without their change.
    - `[low]` `[patch]` No test lets a refusal arrive after a project switch — test added, seen failing without the guard.
    - `[medium]` `[patch]` Other: the Push sheet keeps a remote that no longer exists after a half-failed reload — fixed with the first finding.
  - Intent Alignment Auditor
    - `[low]` `[reject]` Settings keeps old remotes after a refusal, the buttons do not — carried, as above.
    - `[low]` `[patch]` The poll is a new way to recover, but not when only the names were refused — the way is intended; the gap is fixed with the poll's condition.
    - `[false]` `[reject]` `PushSheetModel.load` changed, though the intent names only two models — intended by the first pass: without it the new reloads would reset the choice. View › Reload gains the same.
    - `[false]` `[reject]` A write also refreshes the Trunk choices — intended by the first pass; the old remote's bookmarks would be wrong there.
    - `[low]` `[reject]` Settings takes a refused default as none — as above.
    - `[low]` `[reject]` Save and close — carried, as above.
    - `[false]` `[reject]` The app menu's Fetch and Push give no reason — the criteria name the buttons; the menu items claim nothing about the remotes.
    - `[low]` `[reject]` No test runs from a broken config through the real worker to the button — real; the two halves meet at `RemoteSync`, and the stand-in's states are shown against the real worker. A test of the whole path would add no new evidence for this change.
    - `[false]` `[reject]` No new test hovers and reads the visible tooltip — `ZsTooltip` draws the same `message` that the semantics node carries.
    - `[low]` `[reject]` "Only the names refused" has no real-worker case — jj reads the names in every one of the three reads, so this state needs the config to change between two of them.
    - `[low]` `[reject]` No test drives `RepoSettingsReads` under a refusal — it calls the same methods of the handle that `remote_sync_test.dart` shows being refused.
    - `[low]` `[patch]` It is not shown that jj lists the config while it refuses the remotes — assertion added to the real-worker test of the broken config.
    - `[low]` `[patch]` No real-worker case has a `git.push` that differs from jj's default — the real-worker test of a wrong type now runs for both keys and ends with a default that is not `origin`.
    - `[low]` `[reject]` The saved config file's effect is scripted in the test — the real effect of a written default is shown in `remote_sync_test.dart`.
    - `[low]` `[patch]` The poll's recovery is read only from the model — test at the buttons added, for each of the three refusals.
    - `[low]` `[patch]` The kept choice of the Push sheet is read only from the model — widget test added: it taps the chip and reads the command.

## Design Notes

One record in `SyncModel` replaces three lists and a flag, so no moment shows a half-read state:

```dart
/// What jj last answered, null before the first answer; a read it refused is null.
({List<String>? fetch, List<String>? push, List<String>? names})? _remotes;

MissingRemote? get fetchMissing => switch (_remotes) {
  null || (fetch: [_, ...], push: _, names: _) => null,
  (fetch: _, push: _, names: []) => MissingRemote.none,
  (fetch: [], push: _, names: [_, ...]) => MissingRemote.noDefault,
  _ => MissingRemote.unreadable,
};
```

A closed handle leaves the record as it was. "The remotes changed" after a Reload that can read again stays: an existing test pins it, and 14.67 rewrites that message. Settings needs only one `bool?` (read, refused, not yet), because its lists are already set at once and a refused re-read keeps them.

## Verification

**Commands:**
- `cargo make test-app test/features/sync` -- expected: all pass
- `cargo make test-app test/features/settings` -- expected: all pass
- `cargo make test-app test/conformance test/l10n test/architecture` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `dart format --set-exit-if-changed lib test widgetbook` in `app/` -- expected: no change

**Manual checks (if no CLI):**
- The catalogue's `sync/sync-island/states` and the new Settings use case, opened through Marionette: the buttons' disabled look, the Settings rows' text.

### Verification Notes

**Checks run (2026-12-08):**
- `cargo make test-app test/features/sync` -- 212 passed
- `cargo make test-app test/features/settings` -- 176 passed
- `cargo make test-app test/conformance test/l10n test/architecture` -- 56 passed
- `cargo make test-app test/widgetbook test/app` -- 770 passed
- `cargo make --allow-private test-dart-analyze` -- first run 8 findings, all in lines of this change; fixed, then 0 findings
- `dart format --set-exit-if-changed lib test widgetbook` in `app/` -- no change
- Not run, by the gate rule: the full gate and the coverage. No Rust, FFI or `packages/` file changed.

**Checks run after the review's patches (2026-12-08):**
- `cargo make test-app test/features/sync test/features/settings` -- 393 passed
- `cargo make test-app test/conformance test/l10n test/architecture` -- 56 passed
- `cargo make test-app test/widgetbook test/app` -- 770 passed (before two type annotations and one more test were added)
- `cargo make --allow-private test-dart-analyze` -- first run 2 findings in patched lines; fixed, then 0 findings
- `dart format --set-exit-if-changed lib test widgetbook` in `app/` -- one test file formatted, then no change
- The visual check was not repeated: the patches change no look and no text.

**Checks run in the follow-up review (2026-12-08):**
- `cargo make test-app test/features/sync test/features/settings` -- 401 passed
- `cargo make test-app test/conformance test/l10n test/architecture` -- 56 passed
- `cargo make test-app test/widgetbook test/app` -- 770 passed (before one assertion was added to `remote_sync_test.dart`)
- `cargo make --allow-private test-dart-analyze` -- 0 findings
- `dart format --set-exit-if-changed lib test widgetbook` in `app/` -- no change
- Not run, by the gate rule: the full gate and the coverage. No Rust, FFI, schema or `packages/` file changed. The visual check was not repeated: no look and no text changed.

**Visual check (2026-12-08, dark theme only):**
- `sync/sync-island/states`, a Marionette screenshot: without a remote and with refused reads both buttons are dimmed; without a default only Fetch is dimmed.
- `windows/settings-window/remotes-not-read`: the list row and Push to say "The remotes could not be read", Fetch from shows "origin". Marionette's screenshot has only the main window, so the picture of the Settings window came from Flutter's widget inspector.
- Not seen in the running app: the tooltips (Marionette cannot hover) and the selects showing "—". The widget tests read both.
- Not compared with the DS cards: no card shows these states.

**Witnesses** (each seen failing without its change):
- `push_sheet_test.dart`, group "why Fetch or Push is disabled":
  - "jj refuses every read": expected "The remotes could not be read", actual "No remote"; the tooltip had the gap "bookmarks from ;".
  - "the project has no remote", "the project has no Git backend": the tooltip had the gap "bookmarks from ;".
  - "the project has remotes, none of them the default": expected "No default remote to fetch from", actual "No remote".
  - "jj refuses only the default fetch remotes", and "jj refuses only the remotes' names" without and with a default: expected "The remotes could not be read", actual "No remote".
  - "before the first answer neither gives a reason…": expected no reason, actual "No remote"; the tooltip had the gap.
  - "a refusal stays the reason until the read after it answers…": expected "The remotes could not be read", actual "No remote".
- `sync_model_test.dart`:
  - "a project without a Git backend has no remotes, which is no failed read": expected "Up to date", actual "Reload could not read the remotes".
  - "a refused read of the fetch remotes keeps the poll findings": expected `{origin: [main]}`, actual `{}`.
- `settings_remotes_group_test.dart`:
  - "remotes jj refuses to read: the three rows say so, until the graph loads again": expected "The remotes could not be read" three times, found none.
  - "a configured remote is not called "not a remote" while jj refuses the remotes": no "origin" in the select.
  - "remotes read before stay when jj refuses the next read; a name not among them is not judged": no "fork" in the select.
  - "before the first answer no row claims anything about the remotes": no "origin" in the select.
  - "remotes without a default: both selects show — and offer them; a pick enables Fetch": no "—"; with the selects changed but without the reload after the write, Fetch still said "No default remote to fetch from".
  - "a saved config file that names the default remote enables Fetch": Fetch still said "No default remote to fetch from".
- From the review's patches:
  - `settings_remotes_group_test.dart`, "jj refuses only the default fetch remotes: the remotes and Push to show as ever": expected no "The remotes could not be read", found 2.
  - `settings_remotes_group_test.dart`, "remotes without a default…", its new Trunk part: expected "main@mirror" once, found none.
  - `settings_remotes_group_test.dart`, "a picked default push remote is named by Push" (the `git.push` half taken back): expected "Choose what to push to mirror", actual "Choose what to push".
  - `settings_window_test.dart`, "a switch to no project drops everything the project read" (the reset taken back): `remotesRead` expected null, actual true.
  - `sync_model_test.dart`, "remotes jj refused: a tick asks again and leaves the badge; once jj answers, Fetch and Push are enabled": expected `(true, true, 2)`, actual `(false, false, 2)`.
  - `push_sheet_model_test.dart`, "reloadRemotes keeps the chosen remotes while the remotes and the default stay, else starts over": expected `[origin, upstream]`, actual `[origin]`.
  - `push_sheet_model_test.dart`, "a sheet whose config jj refused chooses the default once reloadRemotes reads it" (the guard for an empty choice taken back): expected `[origin]`, actual `[]`. The follow-up review replaced the guard by setting the lists at once; the test stays for that.
- From the follow-up review's patches, red before the change:
  - `push_sheet_test.dart`, "a reload keeps the chosen remotes; one that is gone leaves them, also when jj refused a read between": expected `jj git push`, actual `jj git push --remote origin --remote upstream`. Its first half (the kept choice, taken back for one run): expected `jj git push --remote origin --remote upstream`, actual `jj git push`.
  - `push_sheet_test.dart`, "jj refused only the remotes' names: the next poll reads again…": expected Push enabled, actual disabled with "The remotes could not be read".
  - `push_sheet_test.dart`, "jj refused only the default push remotes: the next poll reads again…": expected "Choose what to push to origin", actual "Choose what to push".
  - `settings_remotes_group_test.dart`, "remotes without a default…" and "a picked default push remote is named by Push": expected `set repo git.fetch "mirror"` and `set repo git.push "mirror"`, actual without the quotes.
- From the follow-up review, for changes of the first passes, each taken back for one run:
  - `push_sheet_test.dart`, "jj refused every read: the next poll reads again…" (the poll's read taken back): expected Fetch enabled, actual disabled with "The remotes could not be read".
  - `settings_remotes_group_test.dart`, "jj refuses only the default push remotes: the remotes and Fetch from show as ever": expected no "The remotes could not be read", found 2.
  - `settings_remotes_group_test.dart`, "jj refuses only the remote's bookmarks: the remotes and Fetch from show as ever": expected no "The remotes could not be read", found 3.
  - `settings_remotes_group_test.dart`, "a refusal that arrives after the project was left says nothing about the next one" (the guard taken back): `remotesRead` expected null, actual false.

**Tests that passed before the change too** (they pin what stays, or show what jj answers):
- "a stale working copy is the reason, also while jj refuses the remotes"; the two Settings tests of the empty row ("no remotes", "no Git backend").
- `remote_sync_test.dart`, real worker, five tests: a broken template in the repo config refuses all three reads with `jj.config_error` while jj still lists `git.fetch`, and they answer again after the repair; `git.fetch = 1` refuses only the default fetch remotes and `git.push = 1` only the default push remotes, while `"1"` names the remote `1`; `fork` and `mirror` give names and no defaults, and a written `git.fetch` counts at once; a repository without a remote gives empty lists.

## Auto Run Result

Status: built

**Summary:** Fetch and Push say "No remote" only when jj read the remotes and there is none. While jj refuses the read, they and Settings › Project say "The remotes could not be read"; with remotes but no default, Fetch says "No default remote to fetch from" and Push stays enabled. The tooltips leave the name out when there is none. The buttons follow a default remote written in Settings or a saved config file at once, and a repair outside the app at the next poll.

**Files changed:**
- `app/lib/l10n/app_en.arb`, `app_localizations.dart`, `app_localizations_en.dart` — the four new texts
- `app/lib/src/features/sync/sync_model.dart` — jj's answers as one record, `fetchMissing` / `pushMissing`, the poll keeps what it reads
- `app/lib/src/features/sync/sync_island.dart` — the reasons and the tooltips without a name
- `app/lib/src/features/sync/push_sheet_model.dart` — a reload keeps the chosen remotes while nothing about them changed, and takes jj's answers at once
- `app/lib/src/features/settings/settings_view_model.dart` — `remotesRead`, defaults read apart from the remotes, the re-reads after a write
- `app/lib/src/features/settings/settings_remotes_group.dart`, `settings_project_tab.dart` — the rows' texts, the select with "—", a pick written as a TOML string
- `app/test/features/sync/` (`push_sheet_test.dart`, `push_sheet_model_test.dart`, `sync_model_test.dart`, `remote_sync_test.dart`), `app/test/features/settings/` (`settings_remotes_group_test.dart`, `settings_window_test.dart`) — the tests
- `app/test/helpers/fake_remote_sync.dart`, `fake_settings_reads.dart` — the stand-ins follow jj's rule for defaults and can refuse single reads
- `app/widgetbook/folders/sync.dart`, `windows.dart` — the new states
- `_bmad-output/implementation-artifacts/design_system/readme.md`, `components/settings/RemotesGroup.prompt.md` — the new texts

**Review findings, follow-up pass:** 41 findings. 14 of them are patched, as 8 entries: 1 medium (a load of the Push sheet that jj refuses half-way left a removed remote chosen) and 7 low (the poll did not ask again after a refusal of only the names or the push default; a picked remote was not written as a TOML string; the missing tests of a refused push default or bookmarks read, of a refusal that arrives late, of the poll at the buttons, of the kept choice at the chips; two facts not shown against the real worker). 1 entry deferred (2 findings, medium): a default push remote written while the Push window is busy does not reach it. 25 rejected, with the reasons in the triage log:
- Carried from the first pass (8 findings): jj's reason is missing in the message, old remotes stay in Settings (2), Reload's "The remotes changed" (2), `git.fetch = ""`, a config page closed during its save (2, one of them from the Intent Alignment Auditor).
- A Push pressed while the sheet reads the remotes again: older, a window of a few reads, and the fix is another guard.
- Settings does not recover with the buttons after a repair the graph did not notice (2): narrow; opening Settings again reads.
- A refused default or bookmarks read counts as none in Settings (3): the row shows the wrong value itself; no false claim.
- Overlapping reads in Settings (2): the older one ends first.
- `RemotesGroup.jsx` has no such states: the design system's entry says so.
- Evidence the auditor missed (5): one test of the whole path, a hover over the tooltip, "only the names refused" in real jj, `RepoSettingsReads` under a refusal, the scripted effect of a saved file. The existing tests show each part.
- Intended (3): the change in the Push sheet's model, the refreshed Trunk choices, the app menu without a reason.

**Review findings, first pass:** 34 findings. 20 of them are patched, as 8 entries: 3 medium (a refused default hid the remotes in Settings; the choice in the Push window was reset; the poll dropped the remotes it read) and 5 low (Trunk choices, the design system's text, the `git.push` test, the doc of `SyncIsland`, the test of the reset at a project switch). Nothing deferred. 14 rejected, with the reasons in the triage log:
- Old remotes stay in Settings after a later refusal (2 findings): practically unreachable, and the rows claim nothing false.
- jj's reason is missing in the message: the texts are fixed, the graph's card shows the reason.
- "The remotes changed" after a recovery: unchanged here, 14.67 rewrites the message.
- `git.fetch = ""` (2 findings): showed a blank name before too; nobody writes it in everyday use.
- No catalogue state with "—": a widget test reads it.
- A Settings window closed during a save: was so before; the next poll, operation or Reload recovers.
- Not real (6 findings): an older read overwriting a newer one, "No default remote" for `git.fetch = "gone"`, the repeated error code, "Up to date" without a Git backend, the badge on a disabled Fetch, no reason before the first answer.

**Follow-up review recommended:** false. This pass patched: high 0, medium 1, low 7.

**Verification:** see Verification Notes. All targeted tests pass, the analyzer has no finding, the format is clean.

**Residual risks:**
- The full gate and the coverage did not run (gate rule of the loop).
- With the poll Off, a config file repaired outside the app enables the buttons only when the graph loads again, at a new operation or on Reload.
- A default push remote written while the Push window is busy does not reach it (deferred).
- The visual check was in the dark theme only and before the patches of both reviews, which change no look.
