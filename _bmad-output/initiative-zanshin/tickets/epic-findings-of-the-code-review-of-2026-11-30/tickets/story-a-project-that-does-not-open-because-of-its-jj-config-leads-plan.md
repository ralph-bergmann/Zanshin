---
title: 'A project that does not open because of its jj config leads to the file'
type: bugfix
ticket: '62'
created: '2026-12-08'
status: built
baseline_revision: cabb26a17709ce8d38d944c53b5d5956496996a3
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
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-a-project-that-does-not-open-because-of-its-jj-config-leads.md
  - _bmad-output/implementation-artifacts/design_system/components/settings/ConfigFilePage.prompt.md
warnings: [oversized]
deferred: []
---

<intent-contract>

## Intent

**Traces:** R1

**Problem:** When a jj config file is not valid TOML before a project opens, the project does not open and the Projects window shows jj's text, but nothing leads to the file. `RepoError::Config` drops the `ConfigFault` (the file to repair) that `ConfigError` already carries.

**Approach:** Keep the fault through the open, init, clone and conversion errors up to the message in the Projects window. The message gets "Open config file", which shows exactly that file in Settings, also for a project that is not open. Saving the repaired file opens the project when no other project is open.

## Boundaries & Constraints

**Always:**

- Reproduce first against a real worker, with an invalid user file and an invalid project file (C1). A case that does not reproduce is recorded in `## Auto Run Result` with its reason and not fixed.
- jj's messages, hints and which errors jj reports stay as they are. An invalid config still keeps a project from opening.
- The message keeps its title ("Could not open ‹name›", …) and jj's text, and names the file's path.
- Never show project B's config file when the message is about project A.
- Unsaved edits on a Config file page are never lost without the existing Discard question.
- Edit files with Edit/Write only. Git commits need `--no-gpg-sign`; the implementation subagent does not commit.

Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**

- No change to the graph's error card (Story 14.55), no watching for a config file repaired outside Zanshin, no opening of a project despite an invalid config.
- Saving never repeats a clone, a creation or a conversion.
- No publishing of the design system to claude.ai; only its repo files change.
- No edits to ticket files. No lowering of `coverage-baseline.txt`.

Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R1 | Project file is no TOML | open of the project | `jj.config_error` with jj's text and hint, fault = {path, scope repo} | Message with path and button |
| R1 | User file is no TOML | open, init, clone, conversion | the same with scope user | Message with path and button |
| R1 | File Zanshin does not edit (scope null) | open | Message names the path | No button |
| R1 | Any other failure (no fault) | open | Message as today | No button |
| R1 | Button, project file, no project open | press | Settings › Config file of that project, text as on disk, project named | — |
| R1 | Button, project A's file, project B open | press | The page shows A's file and names A, never B's | — |
| R1 | Button while another config page has edits | press | The existing Discard question first; Cancel keeps the edits | — |
| R1 | Save, no project open, file repaired | Save | Project opens, message goes; "Saved" and later edits on the page survive | — |
| R1 | Save, no project open, still fails (other file broken too) | Save | Message stays with the new reason (and that reason's file) | A further save of the same file tries again |
| R1 | Save refused (text is still no TOML) | Save | The page's existing error; nothing opens, message stays | — |
| R1 | Save, another project open | Save | Message goes, the other project stays open; picking the repaired one opens it | — |
| R1 | Save after a failed clone, init or conversion | Save | Message goes, nothing is repeated, a filled clone form stays | — |
| R1 | Save of a file the message is not about | Save | Message stays, nothing opens | — |
| R1 | Message dismissed, or project removed from the list, before the save | Save | Nothing opens | — |

</intent-contract>

## Code Map

**Rust**
- `crates/zanshin-jj/src/config_fault.rs` -- `ConfigFault {setting, path, scope, template}`; scope is User, Repo or None (a file Zanshin does not edit). Read-only.
- `crates/zanshin-jj/src/config.rs:365` -- `file_error` already sets the fault and the hint `Check the config file: <path>`. Read-only.
- `crates/zanshin-jj/src/repo.rs:105,140,314` -- `RepoError::Config {reason, hints}`; `From<ConfigError>` drops the fault.
- `crates/zanshin-jj/src/creation.rs:123,659`, `convert.rs:523,815` -- conversions: `PreconditionError::Config` has a fault to keep; `MutateError::Config` has none.
- Constructions and patterns to follow: `convert.rs:892-912`, `creation.rs:958`, `tests/it/api_stability.rs:469`, `tests/it/creation_warnings.rs:676`, `zanshin-ffi/src/repo.rs:2155-2163`.
- `crates/zanshin-ffi/src/repo.rs:47-137` -- `map_repo_err`: hints already cross (the ticket's claim is wrong there), the fault does not. `envelope.rs:641` `map_config_err` writes code, context, hints and fault: reuse it. `envelope.rs:629` `with_report` keeps a fault.
- `config_file_read` / `config_file_write(root, path, text)` (`zanshin-ffi/src/config_cmd.rs:473,490`) need no open repo and work with a broken file. Read-only.

**Dart core** -- `ZanshinFfiException.configFault` is already decoded; no change in `lib/`. Pattern for a test: `packages/zanshin_core/test/worker/error_reports_test.dart` (`a_file_that_is_no_toml_is_named_without_a_setting`).

**App**
- `app/lib/src/features/projects/project_session.dart` -- `_open`, `_create`, `_clone`, `_switchTo`, `_failed` (builds `ProjectOpenFailed`), `failedOpen` / `reportFailedOpen` / `takeFailedOpen`, `_serial`, `_target(path)`.
- `app/lib/src/features/projects/projects_window.dart` -- `_Notice` (:183), `_note`, `_dismissNotice`, `_handle`, `_noteFailed`, `_opened`, `_failedOpen`, `_sessionChanged`, `removeProject`, `_Main` (:1296), `_NoticeBlock` (:1903). All four places of criterion 1 end in `_noteFailed`.
- `app/lib/src/features/window/app_window_actions.dart`, `app/lib/src/app/app_window_coordinator.dart` -- `AppWindowActions`, `SettingsTarget`, `openSettings`.
- `AppWindowActions` implementers: the coordinator, `app/test/helpers/fake_window_actions.dart`, `app/test/features/home/home_page_test.dart:69`, `app/test/app/menu/app_menu_model_test.dart:75`, `app/widgetbook/demo_projects_window.dart:335`.
- `app/lib/src/features/settings/` -- `settings_window_state.dart` (`show`, `_go`, `_leave`, `windowClosed`), `settings_window.dart` (`_windowTitle`, `_pageShown`, scope line, Discard sheet), `settings_config_file_page.dart` (reads and writes with `vm.root`, intro uses `vm.projectName`; `save()`), `settings_view_model.dart`.
- Page constructors to follow: `app/widgetbook/folders/windows.dart:722`, `app/test/helpers/settings_rig.dart:189`, `app/test/features/graph/graph_error_real_worker_test.dart:119`; generated `*.factory.dart` and `*.inject.dart` come from build_runner and are committed.
- `app/lib/src/features/graph/graph_view.dart:553`, `graph_error_card.dart` -- model for the button and for trimming the trailing line break of jj's TOML message.
- Stand-in with a wrong rule: `app/test/helpers/fake_projects_environment.dart` ignores `workspaceRoot` for the repo scope in `configPath` / `configFileRead` / `configFileWrite` (one project file for all projects). jj has one per project. Its conformance file: `app/test/conformance/projects_environment_conformance_test.dart`.

## Tasks & Acceptance

**Execution:**
- [x] `crates/zanshin-jj/tests/it/`, `crates/zanshin-ffi/tests/it/` -- tests first, red: open with an invalid project file; open, init, clone and convert with an invalid user file (`own_process!`) give an error whose fault names path and scope; text and hints unchanged -- reproduction (C1).
- [x] `packages/zanshin_core/test/worker/error_reports_test.dart` -- a failed `openRepo` with an invalid project file carries `configFault` (real worker), red first.
- [x] `crates/zanshin-jj/src/{repo,creation,convert}.rs`, `crates/zanshin-ffi/src/repo.rs` -- `RepoError::Config` gets `fault: Option<Box<ConfigFault>>`, kept by every conversion that has one; `map_repo_err` maps the arm through `map_config_err`.
- [x] `docs/ffi-abi.md` § `FfiError.config_fault`, `docs/rust-error-codes.md`, the comment in `schemas/envelope.fbs` -- name the open, init, clone and conversion as carriers where the text lists them; `cargo make codegen`.
- [x] `app/test/conformance/projects_environment_conformance_test.dart`, `app/test/helpers/fake_projects_environment.dart` -- case "each project has its own config file", red against the old stand-in; then make the stand-in per root.
- [x] `app/lib/src/features/projects/project_session.dart` + test -- `ProjectOpenFailed.configFault`; the pending repair and `configFileSaved(file)` (Design Notes).
- [x] `app/lib/src/features/window/app_window_actions.dart`, the coordinator and all implementers -- an action that opens a given project's config file by root, file and project name.
- [x] `app/lib/src/features/settings/*` + tests -- the Config file page for a project that is not open (Design Notes); `save()` tells the session after a successful write.
- [x] `app/lib/src/features/projects/projects_window.dart`, `app/lib/l10n/app_en.arb` + tests -- the message's path, button and end.
- [x] `app/test/features/projects/` (real worker) -- one test through the Projects window and Settings for a project file: button, text as on disk, save, project opens. One for a user file, in its own test file if the environment must be adopted there.
- [x] `app/widgetbook/`, `_bmad-output/implementation-artifacts/design_system/` (readme log, `ConfigFilePage.prompt.md`, the Projects message) -- show and describe the new button and page state.
- [x] Visual check of the message and of the page in light and dark: render through a temporary widget test (nothing may run in the background), look at the images, delete the test.

**Acceptance Criteria:**
- R1: WHEN a project does not open because a user or project config file is not valid TOML, the Projects window's message shall keep its title and jj's text, name the file's path and show "Open config file".
- R1: The message shall be the same for an open from the Projects window, File › Open Recent, the project menu's recent projects, and the last project at the start of the app.
- R1: WHEN the user presses "Open config file", Settings shall open on the Config file page of exactly that file, with its text as it is on disk.
- R1: WHILE another project is open, the page opened for a project file shall name the project the file belongs to and shall not show the open project's file.
- R1: IF the file is one Zanshin does not edit, THEN the message shall have no button.
- R1: WHEN the user saves the corrected file opened through the message WHILE no project is open, the project shall open and the message shall go.
- R1: IF the project still does not open after the save, THEN the message shall stay and show the new reason.
- R1: WHEN the user saves the corrected file WHILE another project is open, the message shall go, the other project shall stay open, and the repaired project shall open when the user picks it.
- R1: WHEN a clone, a new project or a conversion fails because a config file is not valid TOML, its message shall have the same button, and saving the corrected file shall not repeat the action.

## Implementation Notes

- Both cases reproduced against a real worker: an invalid user file and an invalid project file. The hints already crossed the FFI; only the fault was missing.
- Only "Open config file" starts a repair. A file repaired through Settings without that button leaves the message and opens nothing.
- If the Projects window was closed and the project still does not open after a save, the new reason waits in `failedOpen` and shows when Projects opens next. Nothing brings the window up.
- The user's Config file page is keyed by its file, so it now keeps its edits when a project opens or closes. Before, a project switch dropped them without a question.
- "Open config file" is a quiet button: "Add directory" is the Projects window's one primary action. The design system says so too.
- `FakeProjectsEnvironment` now has one config file per project and none without a project, as jj does. The conformance file covers both rules.

- Corrections from the review: closing the Projects window now ends the repair, so no new reason waits for its next opening. And before this change a switch away from an open project did ask before it dropped the user page's edits; only an open with no project open dropped them without a question.

## Plan Change Log

## Review Triage Log

### 2026-12-08 — Review pass
- verdicts: 35 findings — high 0, medium 1, low 21, false 13, maybe-false 0
- findings:
  - Blind hunter
    - `[low]` `[patch]` Closing the Projects window leaves the repair pending, so a later save opens the project unasked — real once the other project closes too. `dispose` now drops the repair.
    - `[low]` `[reject]` After the save the project window comes forward and takes the keyboard from Settings — real, and what every open does; "opens by itself" names no other window order. Keeping Settings in front needs a branch in the coordinator.
    - `[low]` `[reject]` A project switch still asks about edits on General's config page, which now survives the switch — the question was there before and its answer is honoured. Asking only when quitting needs a second kind of guard.
    - `[low]` `[reject]` After "Discard edits" the draft is gone even if the switch then fails — the user agreed to lose it.
    - `[low]` `[reject]` Removing the project while the repair's open runs brings it back — needs a confirmed removal within the open's fraction of a second; the fix adds a check inside the shared open.
    - `[low]` `[patch]` With another project open, saving the first file removes a message that is by now about a second file — `_repairChanged` now compares the file.
    - `[low]` `[reject]` With another project open the message goes after any accepted save, also one with a wrong-typed value — a file that is no TOML is never saved, so criterion 4 holds; picking the project shows the next reason.
    - `[low]` `[reject]` A failed config migration names its file but has no fault — not invalid TOML, and rejected before in Story 14.55 for the same reason.
    - `[false]` `[reject]` Config errors late in a clone or conversion lose the fault — a file jj cannot read is refused at the start, with its fault. The late ones are a setting that does not resolve, and the design text promises the button only for a file jj can't read.
    - `[low]` `[patch]` `docs/rust-error-codes.md` promises `config_fault` for every error of the four calls — it now says "when the error is about a single one".
    - `[low]` `[patch]` Removing a project clears its message only when a config file caused it — it now goes by the message's project, which also made the separate `dropRepair` unnecessary.
    - `[low]` `[reject]` The repair's group can be deleted before the save — the tree shows a project with an unknown group at the top level, so it is not lost; the fix adds a check for a rare case.
    - `[low]` `[reject]` The real-worker helper cleans up only when the test passes — it affects only a run that is already red; closing from a teardown needs the test's zones rebuilt.
    - `[false]` `[reject]` Tests are missing where the parts meet — `app_window_coordinator_test.dart` covers "a project opened there opens the project window, then Projects closes", the FFI test reads the fault from the envelope, and `broken_templates.rs` covers a broken setting.
    - `[low]` `[patch]` Doc comments on `scope`, `path` and `ProjectSession.repair` no longer match — corrected.
  - Edge case hunter
    - `[low]` `[patch]` Projects closed with a repair pending — the same defect as the blind hunter's first; fixed there.
    - `[low]` `[reject]` The same path fails again as another kind or into another group, and the button is not pressed again — needs a folder that changes from Git to jj between two attempts, or two places for one new project; the project can still be opened by hand.
    - `[low]` `[reject]` A file repaired without the message's button leaves the message — criterion 3 is about "the file opened through that message", and a repair outside Zanshin is excluded. The project opens by hand.
    - `[low]` `[reject]` Project removed while its open runs — as the blind hunter's fifth.
    - `[low]` `[reject]` Deleted group — as the blind hunter's twelfth.
    - `[low]` `[reject]` Projects closes under an unanswered sheet when the save opens the project — nothing was started yet, so only the question is lost; the fix adds a waiting state.
  - Verification gap
    - `[medium]` `[patch]` No test for an enclosing repository that opens after the repair — test added.
    - `[low]` `[patch]` The index a project was dropped at is never observed after a repair — session test extended, window test with a drop between rows added.
    - `[low]` `[patch]` No test that `SettingsTarget.general` stays on a project's file with edits — test extended.
  - Intent alignment (descriptive; each point checked as a possible gap)
    - `[false]` `[reject]` File › Open Recent and the project menu are tested at `openRecentProject` — both rows call exactly that function, and their own tests cover the press.
    - `[false]` `[reject]` The start of the app is tested with Projects already mounted — "a pending one shows when the window mounts" and the coordinator's "a reopen that fails" cover the rest.
    - `[false]` `[reject]` Button and Settings are joined through a stand-in for the coordinator — the coordinator's own test covers the same call into the same state.
    - `[false]` `[reject]` A project file with another project open is shown only on the fake environment — its rule "each project has its own config file" is checked against the real worker.
    - `[false]` `[reject]` No case for a system file — the scope is null for every file that is not the first user file or the project's; the workspace file shows it.
    - `[false]` `[reject]` "Still does not open" is tested through the session, not through Save — that Save calls the session is tested on its own.
    - `[false]` `[reject]` The project window after a repair is tested as a callback — see the coordinator test above.
    - `[false]` `[reject]` Criterion 4 is tested in two halves — both halves meet in `configFileSaved`.
    - `[false]` `[reject]` Criterion 5 has no real-worker window test — the real errors are tested through the FFI, the messages in the window.
    - `[false]` `[reject]` The user's Config file page now survives a project switch — needed so a save that opens the project keeps "Saved" and later edits; tested.
    - `[false]` `[reject]` Trailing white space is trimmed from every failure message — jj's words stay; only an empty last line goes.

## Design Notes

**The pending repair lives in `ProjectSession`**, because the Projects window, Settings and the open itself all meet there. The button sets it (a `ValueListenable`): the project's path as `_target(path)`, the file, the group and index to open into, and whether saving opens the project (true only for an open). `configFileSaved(file)` runs inside `_serial`:
- no repair, or another file: nothing.
- not an open, or another project is open: clear the repair. The message goes.
- else `_open`. Success clears the repair. Failure reports the new reason through `reportFailedOpen`; the repair stays, so a further save of that file tries again. Pressing the button of the new message replaces it.

`_switchTo` clears a repair, dismissing the message or removing the project drops it. The repair goes with the message it belongs to, and the window must also close as after any open when the repaired project opened (`_opens.report`).

**Settings.** `SettingsWindowState` holds the project file it shows (root, file, project name) as a page that does not depend on the open project; back leads to General. Another file counts as another page: it asks before edits go, and it is cleared on leaving, on a tab change and on close. The scope line, intro, Discard question and the read/write root come from that file, not from `vm.root` / `vm.projectName`. Key a config page by its own file, not by the open project's root: else the automatic open after the save rebuilds the page and loses "Saved" and later edits. Call the session right after the successful write, before the page's `_disposed` check, so closing Settings at once still opens the project.

**Message.** Lines stay jj's context (trailing white space trimmed), hints and warnings. The path gets its own line only if no line already names it; normally the hint `Check the config file: <path>` does. The button shows for scope user or repo. A wrong-typed setting that fails the open carries its fault too and gets the same message: the same rule, no extra code.

**Strings.** Rename the ARB key `graphOpenConfigFile` to `openConfigFile` and use it in both places; same words, one entry.

## Verification

**Commands:**
- `cargo test -p zanshin-jj`, `cargo test -p zanshin-ffi`, and the dependents' affected tests -- expected: green
- `cargo test -p zanshin-parity --test oracle` -- expected: green (which errors jj reports did not change)
- `cargo clippy -p zanshin-jj -p zanshin-ffi --all-targets -- -D warnings`, `cargo fmt --all --check` -- expected: no finding
- `cargo make codegen` -- expected: only intended changes
- `cargo make test-core test/worker/error_reports_test.dart` -- expected: green
- `cargo make test-app test/features/projects`, `test/features/settings`, `test/features/graph`, `test/app`, `test/conformance`, `test/features/home` -- expected: green
- `cargo make --allow-private test-dart-analyze`, `test-core-analyze` -- expected: no finding
- `dart format --set-exit-if-changed` on the touched packages -- expected: no change

**Manual checks (if no CLI):**
- The rendered message and Config file page match the design system in light and dark.

**Checks run (2026-12-08):**
- `cargo test -p zanshin-jj`, `cargo test -p zanshin-ffi`, `cargo test -p zanshin-parity --test oracle` -- exit 0
- `cargo clippy -p zanshin-jj -p zanshin-ffi --all-targets -- -D warnings`, `cargo fmt --all --check` -- exit 0
- `cargo make codegen` -- only the changed schema comment in the two generated envelope files
- `cargo make test-core test/worker/error_reports_test.dart` -- 12 passed
- `cargo make test-app` on `test/features/{projects,settings,graph,home}`, `test/app`, `test/conformance`, `test/l10n`, `test/architecture`, `test/widgetbook` and the three guard tests directly under `test/` -- 3117 passed
- `cargo make --allow-private test-dart-analyze`, `test-core-analyze` -- exit 0
- `dart format --set-exit-if-changed` on `app/{lib,test,widgetbook}` and `packages/zanshin_core/{lib,test}` -- 0 of 597 files changed
- Visual check in night and paper through a temporary widget test (deleted): the message (title, jj's text with its diagram, the hint with the path, the button) and the page (scope line with the project's name and path, Back to General, text as on disk) match the design system.
- Not run, by the gate rule: the full gate and the coverage ratchet.

**Checks run again by the orchestrating session:**
- Before the review: `cargo test -p zanshin-jj` (479 + 1681 passed, 1 ignored), `cargo test -p zanshin-ffi` (250 + 423 passed), the parity oracle (643 passed), clippy, `cargo fmt --all --check`, `cargo make codegen` (no further change), `error_reports_test.dart` (12 passed), both analyze steps (0 findings), `dart format` (0 changed).
- App tests before the review: graph, home, l10n, architecture, widgetbook 2398 passed. Projects, settings, app and conformance failed once, in the `setUpAll` and `tearDownAll` of `remote_sync_conformance_test.dart`, while the Rust suites and the oracle ran beside it; its log was cut, so the cause is not known. Run alone, conformance (45) and projects, settings, app (657) passed.
- After the review's patches (Dart and one line in `docs/`): projects, settings, app, conformance, home 780 passed; widgetbook, l10n, architecture 591 passed; analyze 0 findings; format 0 changed. The graph tests and the Rust suites were not run again: nothing they cover changed.

**Witnesses** (the failure seen with the change missing or taken back):

Rust and core
- `repo_config_ffi::a_failed_open_init_clone_and_conversion_name_the_broken_config_file`: "the error names the file to repair".
- `broken_templates::a_refused_open_creation_or_conversion_names_the_file_to_repair`: "expected a config fault, got Err(Config { … fault: None })".
- `error_reports_test.dart`, `a_project_that_does_not_open_names_its_broken_config_file`: Expected `(null, …/config.toml, ConfigScope.repo)`, Actual `(null, null, null)`.

Stand-in
- Conformance, "each project has its own config file": Expected not '/Users/me/.config/jj/repos/abc/config.toml', Actual the same path. Red for `FakeProjectsEnvironment` only, green on the real worker.

Coordinator (`app_window_coordinator_test.dart`)
- "a project's config file opens by itself, with another project open": Expected `(configFile, (file: /c/broken.toml, …))`, Actual `(configFile, null)`.
- The same "with no project open": Expected 'Config file', Actual 'General'.

Session (`project_session_test.dart`, "the repair of a broken config file")
- "a failed open, conversion, init and clone name the file": Expected `(/c/user.toml, ConfigScope.user)`, Actual `(null, null)`.
- "a save of the file opens the project at its placement and ends the repair": the repair was still set.
- "a save that does not repair it reports the new reason…": Expected '/c/user.toml', Actual null.
- "a message dismissed while the project is being opened does not come back": Expected null, Actual a `ProjectOpenFailed` for /r/a.
- "a save of another file, and one without a repair, open nothing" and "a save ends the repair of a creation, which is not repeated": Expected empty, Actual `[detect /r/a, open /r/a, read /r/a]`.
- "with another project open, a save ends the repair and leaves that project open": Expected empty, Actual `[detect /r/a, open /r/a, read /r/a, close /r/b]`.
- "a project that opens ends a repair: a later save opens nothing": Expected null, Actual the repair.

Settings (`settings_config_file_page_test.dart`)
- "a project's file is a page of its own: another file asks first…": Expected empty, Actual `[false]` (left without the question).
- "a project's file goes when its page is left…": Expected `(null, null)`, Actual the broken file.
- "the open project's page, dropped with edits by a project switch, reports no edits": Expected false, Actual true.
- "the user's page keeps its edits when a project closes, unless the close discarded them": edits lost with the page keyed by the project; edits kept after Discard without `_discards`.
- "a project's own file shows as on disk and names its project": `StateError` (no editor) with no project open; Expected '[ui]…', Actual '# zanshin' with another project open.
- "edits of another file stay until Discard…": the Discard question was not found.
- "a save that opens the project keeps the page, its "Saved" and what is typed after it": "Saved" was not found with the page keyed by the open project.
- "a refused save opens nothing and keeps the repair": Expected null, Actual the opened project /r/broken.
- "a save that lands after the window closed still opens the project": Expected '/r/broken', Actual null.

Projects window (`projects_window_test.dart`, "a broken config file")
- "an open … keeps its title and jj's text…" (from Projects, from the recent projects, at the start of the app): no button without the fault; 2 path lines instead of 1 with the path always added; height 38 instead of 19 without the trim.
- "the button leads to the user's file…": no button without the fault.
- "a file Settings does not edit is named without a button…": the path was not found.
- "saving the repaired file opens the project…": Expected length 1, Actual `[]` without the `repaired` listener; the message gone after a save of another file without the file check.
- "a project that still does not open shows the new reason…": no button without the fault; `(2, 0)` instead of `(1, 0)` with the path always added.
- "with another project open the message goes…": Expected …/api-server, Actual …/code/top.
- "a new project keeps its place…": Expected 'g1', Actual null.
- "after the message was dismissed / replaced by one about another project, a save opens nothing": Expected empty, Actual open calls.
- "… gone with its project, which was removed from the list …" and "removing a project takes a message nobody acted on away with it": the message was still there.
- "a failed conversion / new project leads to the file…": the message stayed.
- "a failed clone …": Expected empty, Actual repeated calls.
- "without window actions there is no button" is a guard; it was not seen red.

Real worker
- `broken_project_config_real_worker_test.dart` and `broken_user_config_real_worker_test.dart`: no button without the fault; also red with the path shown twice.

From the review
- "with another project open, a save of the first file leaves a message about a second one": Expected exactly one, Actual found 0 widgets with text containing /c/config.toml.
- "after the message was gone with its window, a save opens nothing": Expected empty, Actual open calls.
- "removing a project takes its message away, whether about anything else": Expected no matching candidates, Actual found 1.
- "an enclosing repository that did not open opens once its file is repaired" (rule taken back for one run): Expected …/root, Actual null.
- "a folder dropped between rows keeps its place…" (rule taken back): Expected (1, 2), Actual (3, 1).
- "a save of the file opens the project at its placement…" (index taken back): Expected (g1, 0), Actual (g1, 1).
- "an entry point staying on the page does not ask…" (rule taken back): Bad state: asked.

## Auto Run Result

Status: built

**Summary.** When a jj config file that is not valid TOML keeps a project from opening, the message in the Projects window names the file and has "Open config file". The button shows exactly that file in Settings, also for a project that is not open. Saving the repaired file opens the project when no project is open; with another project open, only the message goes. A failed clone, new project or conversion gets the same button and is never repeated.

**Reproduction (C1).** Both cases reproduced against a real worker: an invalid user file and an invalid project file. The ticket is wrong in one point: jj's hints already reached the app, only the file to repair was missing.

**Files changed**
- `crates/zanshin-jj/src/{repo,creation,convert}.rs`, `crates/zanshin-ffi/src/repo.rs`: `RepoError::Config` keeps the fault, and it crosses the FFI.
- `schemas/envelope.fbs` and the two generated envelope files (comment only), `docs/ffi-abi.md`, `docs/rust-error-codes.md`: which calls carry the fault.
- `app/lib/src/features/projects/{project_session,projects_window}.dart`: the pending repair; the message's path, button and end.
- `app/lib/src/features/settings/*`, `app/lib/src/features/window/app_window_actions.dart`, `app/lib/src/app/app_window_coordinator.dart`: the Config file page for a project that is not open.
- `app/lib/l10n/*`, `graph_error_card.dart`: the string key is now `openConfigFile`.
- `app/widgetbook/*`, the design system's `readme.md`, `Window.prompt.md`, `ConfigFilePage.prompt.md`: the new states. Not published.
- Tests in `zanshin-jj`, `zanshin-ffi`, `zanshin_core` and `app`; `FakeProjectsEnvironment` now has one config file per project, with a conformance case.

**Review.** 35 findings from four lenses. Patched entries: 1 medium, 7 low. Deferred: none. Rejected: 13 low and 13 false, each with its reason in the triage log. The orchestrating session made the patches itself, because resuming the implementing subagent would have run it detached.

**Follow-up review recommended:** false. No high and one medium entry were patched; the medium one was a missing test.

**Verification.** See "Checks run" and "Witnesses" above. All targeted checks pass.

**Residual risks**
- The full gate and the coverage ratchet did not run, by the gate rule.
- The real app was not started. The message and the page were checked as rendered images.
- After the save the project window comes forward, so typing that goes on in Settings at that moment lands there.
- "without window actions there is no button" is a guard that was not seen red.
- One unexplained failure of `remote_sync_conformance_test.dart` under parallel load, green when run alone.
