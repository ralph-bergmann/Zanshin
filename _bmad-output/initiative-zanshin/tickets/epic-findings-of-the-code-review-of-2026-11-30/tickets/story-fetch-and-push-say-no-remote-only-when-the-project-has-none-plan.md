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
followup_review_recommended: true
context:
  - _bmad-output/project-context.md
warnings: [oversized]
deferred: []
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
- A poll without a known fetch remote reads all the remotes again and keeps the answer, so a config file repaired outside the app enables Fetch and Push at the next poll.
- `FakeSettingsReads` now keeps only defaults that exist, as jj does, and can refuse the default fetch remotes alone. `FakeRemoteSync` can refuse the fetch remotes alone or the push config alone.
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
  - `push_sheet_model_test.dart`, "a sheet whose config jj refused chooses the default once reloadRemotes reads it" (the guard for an empty choice taken back): expected `[origin]`, actual `[]`.

**Tests that passed before the change too** (they pin what stays, or show what jj answers):
- "a stale working copy is the reason, also while jj refuses the remotes"; the two Settings tests of the empty row ("no remotes", "no Git backend").
- `remote_sync_test.dart`, real worker, four tests: a broken template in the repo config refuses all three reads with `jj.config_error`, and they answer again after the repair; `git.fetch = 1` refuses only the default fetch remotes; `fork` and `mirror` give names and no defaults, and a written `git.fetch` counts at once; a repository without a remote gives empty lists.

## Auto Run Result

Status: built

**Summary:** Fetch and Push say "No remote" only when jj read the remotes and there is none. While jj refuses the read, they and Settings › Project say "The remotes could not be read"; with remotes but no default, Fetch says "No default remote to fetch from" and Push stays enabled. The tooltips leave the name out when there is none. The buttons follow a default remote written in Settings or a saved config file at once, and a repair outside the app at the next poll.

**Files changed:**
- `app/lib/l10n/app_en.arb`, `app_localizations.dart`, `app_localizations_en.dart` — the four new texts
- `app/lib/src/features/sync/sync_model.dart` — jj's answers as one record, `fetchMissing` / `pushMissing`, the poll keeps what it reads
- `app/lib/src/features/sync/sync_island.dart` — the reasons and the tooltips without a name
- `app/lib/src/features/sync/push_sheet_model.dart` — a reload keeps the chosen remotes while nothing about them changed
- `app/lib/src/features/settings/settings_view_model.dart` — `remotesRead`, defaults read apart from the remotes, the re-reads after a write
- `app/lib/src/features/settings/settings_remotes_group.dart`, `settings_project_tab.dart` — the rows' texts and the select with "—"
- `app/test/features/sync/` (`push_sheet_test.dart`, `push_sheet_model_test.dart`, `sync_model_test.dart`, `remote_sync_test.dart`), `app/test/features/settings/` (`settings_remotes_group_test.dart`, `settings_window_test.dart`) — the tests
- `app/test/helpers/fake_remote_sync.dart`, `fake_settings_reads.dart` — the stand-ins follow jj's rule for defaults and can refuse single reads
- `app/widgetbook/folders/sync.dart`, `windows.dart` — the new states
- `_bmad-output/implementation-artifacts/design_system/readme.md`, `components/settings/RemotesGroup.prompt.md` — the new texts

**Review findings:** 34 findings. 20 of them are patched, as 8 entries: 3 medium (a refused default hid the remotes in Settings; the choice in the Push window was reset; the poll dropped the remotes it read) and 5 low (Trunk choices, the design system's text, the `git.push` test, the doc of `SyncIsland`, the test of the reset at a project switch). Nothing deferred. 14 rejected, with the reasons in the triage log:
- Old remotes stay in Settings after a later refusal (2 findings): practically unreachable, and the rows claim nothing false.
- jj's reason is missing in the message: the texts are fixed, the graph's card shows the reason.
- "The remotes changed" after a recovery: unchanged here, 14.67 rewrites the message.
- `git.fetch = ""` (2 findings): showed a blank name before too; nobody writes it in everyday use.
- No catalogue state with "—": a widget test reads it.
- A Settings window closed during a save: was so before; the next poll, operation or Reload recovers.
- Not real (6 findings): an older read overwriting a newer one, "No default remote" for `git.fetch = "gone"`, the repeated error code, "Up to date" without a Git backend, the badge on a disabled Fetch, no reason before the first answer.

**Follow-up review recommended:** true. Patched: high 0, medium 3, low 5. The risk: no reviewer has seen the three medium patches — the poll that now stores the remotes it reads, the Push sheet that keeps its choice over a reload, and the Settings read that takes a refused default as none.

**Verification:** see Verification Notes. All targeted tests pass, the analyzer has no finding, the format is clean.

**Residual risks:**
- The full gate and the coverage did not run (gate rule of the loop).
- With the poll Off, a config file repaired outside the app enables the buttons only when the graph loads again, at a new operation or on Reload.
- The visual check was in the dark theme only and before the review's patches, which change no look.
