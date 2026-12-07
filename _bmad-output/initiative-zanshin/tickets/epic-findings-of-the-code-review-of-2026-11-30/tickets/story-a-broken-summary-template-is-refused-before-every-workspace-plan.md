---
title: 'A broken summary template is refused before every workspace command, as in the CLI'
type: bugfix
ticket: 52
created: '2026-12-06'
status: done
baseline_revision: '10dae864856b1dfb96d4b733f5a46e23658ee964'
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
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-a-broken-summary-template-is-refused-before-every-workspace.md
  - _bmad-output/implementation-artifacts/design/DESIGN-SYSTEM-SYNC.md
warnings: [oversized]
deferred:
  - summary: >-
      The graph's error card has no "Open config file" when a jj config file is not valid TOML.
    evidence: |-
      `file_error` in crates/zanshin-jj/src/config.rs knows the file but no setting, and a `ConfigFault` needs a
      setting. The card shows "The graph could not be loaded", jj's message and the hint "Check the config file: …".
      Settings' Config file page can open and save such a file. The ticket asked for the button only where the setting
      and the file are known.
    location: >-
      crates/zanshin-jj/src/config.rs (file_error, migrate)
    severity: medium
    resolved: >-
      2026-12-07 — handed on (Ralph): Story 14.55.
  - summary: >-
      An `immutable_heads()` that parses but does not resolve shows as a revset error in the search field when the
      working copy is clean, and as the error card when there is something to snapshot.
    evidence: |-
      With a clean tree `LogParse::evaluate` in crates/zanshin-jj/src/graph.rs returns `RevsetError::ResolutionError`,
      which `GraphViewModel._fail` puts into the search field: no setting, no file, although the user's search is not
      at fault. This is older than Story 14.52, whose boundaries keep the search field's revset error.
    location: >-
      crates/zanshin-jj/src/graph.rs (LogParse::evaluate)
    severity: medium
    resolved: >-
      2026-12-07 — fixed (plan-14-52-closing-run, commit 73c82690): the graph reports it as the config error, so the card
      names the setting and its file.
  - summary: >-
      A toast can show the same start-up warning several times.
    evidence: |-
      The reply carries the CLI's template diagnostics with the CLI's count; with an `immutable_heads()` that does not
      resolve these are up to seven times the same text. `toastWithWarnings` prints each one. A deprecated method in
      `templates.op_summary` also adds its warning to every verb's reply, as the CLI prints it every time.
    location: >-
      app/lib/src/features/graph/graph_toasts.dart (toastWithWarnings)
    severity: low
    resolved: >-
      2026-12-07 — fixed (plan-14-52-closing-run, commit 73c82690): a toast shows each warning text once; the reply keeps
      the CLI's count.
  - summary: >-
      Search suggestions that were read while a template was broken stay empty after the repair until the next operation.
    evidence: |-
      `graph_search_controller.dart` keeps a failed read per operation, and repairing a config writes no operation.
      Fixed in the follow-up review pass of 2026-12-07: nothing is left to do for this item.
    location: >-
      app/lib/src/features/graph/graph_search_controller.dart
    severity: low
    resolved: >-
      2026-12-07 — record: fixed in the follow-up review pass (commit c610ce9e).
---

<intent-contract>

## Intent

**Traces:** R2

**Problem:** The CLI parses three templates at the start of every workspace command and refuses the command when one is broken. Zanshin checks only `templates.op_summary`, only for `op restore`, drops jj's hint and the parse diagnostics, and the graph shows a failed load as one line with an error code.

**Approach:** Check the three templates once per call in the step every verb shares, with the CLI's order, message, hint and diagnostics. Send the broken setting, its file and the faulty part with the error. The graph shows every failed load as a card that names the setting and leads to its file in Settings.

## Boundaries & Constraints

**Always:**
- R2. The order is the CLI's (`cli/src/cli_util.rs:2121-2150` @ v0.48.0): type of `templates.commit_summary`, type of `templates.op_summary`, then parse `op_summary`, `commit_summary`, `format_short_change_id_with_change_offset(self)`. It runs after the head load and before the snapshot settings are read.
- A refused call writes no snapshot, no operation and no file.
- Reproduce first (C1); witnesses run against the parity oracle or a real worker (C2); matching the CLI is decided (C3).
- Design-system changes go only to the repo files under `_bmad-output/implementation-artifacts/design_system/`. Sync entry #45 exists already: do not edit it or add another.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**
- Change calls whose CLI command is no workspace command (config calls, init, clone, `op abandon`, bare `workspace root`), what a valid template renders, the revset error in the search field, the stale notice, or the empty graph's words.
- Check twice in one call for the same config, or keep `op restore`'s own check.
- Publish the design system to claude.ai, push, or create a branch. The implementer does not commit: the workflow commits after the review.
- Edit files through Bash (sed, perl, python, heredocs): use Edit and Write. Run a check or a subagent in the background and end the turn to wait for it: run long commands in the foreground with a raised timeout.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R2 | Broken `op_summary` / `commit_summary` | user config, `@` dirty, any write verb | refused like the CLI, op log and working-copy state unchanged | `jj.config_error`, CLI message and hint |
| R2 | Broken alias | `template-aliases."format_short_change_id_with_change_offset(id)"` does not parse | same refusal; the fault names the alias key and its file | as above |
| R2 | Wrong type | `templates.op_summary = 1` | refused, with "Check the config file: …" | `jj.config_error` |
| R2 | Several broken | both, in type and in syntax | the one the CLI names | as above |
| R2 | Reads | graph log, status, op log, `op integrate`, `workspace root NAME`, `update-stale` | refused as the CLI's command is | as above |
| R2 | Config calls | same config; `config set user.name`, file read and file write | succeed; the file write repairs | none |
| R2 | Stale and broken | stale working copy plus a broken template | the template refusal wins | `jj.config_error` |
| R2 | Diagnostic | `templates.op_summary` uses deprecated `tags()` | the verb succeeds and carries `jj.template_diagnostic` with the CLI's text | none |
| R2 | Graph load, file editable | user's or repository's Config-page file sets the value | card with Retry and "Open config file" | card |
| R2 | Graph load, file not editable | `conf.d`, system, workspace or second `JJ_CONFIG` file | card with the path and only Retry | card |
| R2 | Other failure | an error without a fault | "The graph could not be loaded", jj's message, hints, Retry | card |

</intent-contract>

## Code Map

CLI sources at v0.48.0: `git -C ../jj show v0.48.0:cli/src/{cli_util,command_error,template_parser,template_builder}.rs`. Crates: `$CARGO_HOME/registry/src/*/jj-{cli,dsl,lib}-0.48.0/`.

**Worker (`crates/zanshin-jj/src/`)**
- `template.rs` -- `Templates::{new, env, load, parse_commit, commit_summary, op_summary, parse_op_summary}`; `parse_error` (:499, hints empty today); `IN_TEMPLATE_EXPRESSION`. `parse_op_summary` drops diagnostics. The module doc says the start-up parse is not ported.
- `snapshot.rs` -- `run` (:518): lock, `load_head`, `SnapshotConfig::load`, `snapshot_locked`; `PreconditionError::Config { reason, hints }` (:201) with its `From` impls.
- `stale.rs` -- `run` (:153), `recover*`. The CLI builds the helper on the working copy's operation, or on the head when that operation is lost (`cli_util.rs:652`).
- `repo.rs` -- `precondition` (:471; op-restore-only check :477-480 and doc :442 go), `start_call` (:517), `op_restore` (:1919, its special mapping and docs), `op_integrate` (:1993), named `resolve_workspace_root` (:2905), `log_defaults` (:1011).
- `drop_actions.rs` -- `row_context` (:317) builds a command's start-up when its config differs from the call's: the only other place that needs the check (warnings dropped there).
- `config.rs` -- `ConfigError::Load { reason, hints }` (:293), `value_error` (:376), `templates_commit_summary` (:2065), `templates_op_summary` (:2076).
- `config_cmd.rs` -- `select_file` (:741) picks the file the Config file page opens but may create it: reuse its choice without creating; `check_wc_author` (:1017) skips a refused snapshot; `file_write_with` (:1112) works on a broken stack.
- `revset.rs` -- `immutable_heads_expression` (:1197), `build_aliases_map` (:1083), `render_span` (:784), `similarity_hint` (:813, capped at 5), `source_hint` (:880). `warning.rs` -- `Warnings`, `WarningKind::TemplateDiagnostic`, `parse_diagnostics`.
- `workspace_add.rs`, `workspace_ops.rs` `workable_env`, `creation.rs`, `convert.rs` build `CommandEnv` again: no second check.

**FFI** -- `schemas/envelope.fbs` (`FfiError` :47, new field LAST; `ConfigScope` :1424); `crates/zanshin-ffi/src/envelope.rs` (`CallReport` with its `revset` detail is the precedent; `map_precondition_err` :641, `build_ffi_error` :1466); `graph.rs` `map_topology_err` (:38); `log_defaults.rs` `map_config_err` (:21).

**Dart bridge (`packages/zanshin_core/lib/src/`)** -- `worker/worker_response.dart` `ZanshinFfiException` (:102, `withReport`); `ffi/precondition.dart` `decodeEnvelopeErrorInternal` (hints :215).

**App (`app/lib/src/features/`)**
- `graph/graph_view.dart` -- `_GraphCaption` (:588), `showsCaption` (:186), `_GraphBody` (:490, insets from `ShellScope`), `_focusChanged` (:413), Esc (:318). The caption sits inside the graph's `Focus`/`Listener`: a press there focuses the graph, so the card goes outside.
- `graph/graph_view_model.dart` -- `_fail` (:1328), `_land` (:1224), `_run` (:1121, reads `logDefaults()` first), `actionsEnabled` (:326), `retry`, `configChanged`.
- `graph/stale_notice.dart` (:47) -- live-region semantics; `graph/graph_search_field.dart` (:914) -- the dim pattern `IgnorePointer > ExcludeFocus > Opacity(disabledOpacity)`.
- `window/app_window_actions.dart` -- `openSettings({target})`, `SettingsTarget` (:25); `app/lib/src/app/app_window_coordinator.dart` (:169); `settings/settings_window_state.dart` `show` (:79), `openPage`.
- `settings/settings_config_file_page.dart` -- a save already calls `configChanged()` on the graph; wavy underline in `_ConfigEditingController.buildTextSpan` (:143).
- `list_rail_item.dart` (:358), `list_model.dart` (:214), `undo_timeline_rail_item.dart` (:211, :380) -- keep their error line after the repair: they re-read only on a new operation.
- `app/lib/l10n/app_en.arb` -- `graphLoadFailed` (:279), `graphRetry`, `graphEmpty`.
- Parts: `ZsGlass(radius: radiusIsland)`, `ZsConfirmDialog`'s layout as the model, `ZsButton` quiet/primary, `ZI.alert`, `ZsColors.error`, `ZsScrollArea`, mono `ZsType.id`, `canvasBase`.

**Tests** -- oracle: `crates/zanshin-parity/tests/oracle/{scenarios,main,hints,refusal_order}.rs` (`user_config`; existing op-restore scenario ~:1814). Rust tests whose meaning changes: `tests/it/op_restore_revert.rs:151`, `drop_actions.rs:1498`, `push.rs:2050`, `templates.rs:451`, `api_stability.rs`. App: `app/test/features/graph/`, `app/test/features/settings/`, `app/test/app/app_window_coordinator_test.dart`, fakes in `app/test/helpers/`; `AppWindowActions` is also implemented in `app_menu_model_test.dart`, `home_page_test.dart`, `app/widgetbook/demo_projects_window.dart`. Widgetbook model: 'Stale notice' (`app/widgetbook/folders/graph.dart:472`).

## Tasks & Acceptance

**Execution:**
- [x] `crates/zanshin-parity/tests/oracle/{scenarios,main,hints}.rs` -- add scenarios: broken `op_summary`, broken `commit_summary`, broken alias, wrong type, several broken, message and hint text, `tags()` diagnostic; run them red first -- the ticket's witnesses
- [x] `crates/zanshin-jj/src/template.rs`, `revset.rs` -- port `template_parse_error_hint` into `parse_error`; add the start-up check that reports diagnostics; build the fault -- one home for template faults
- [x] `crates/zanshin-jj/src/config.rs`, `snapshot.rs` -- carry an optional boxed `ConfigFault` on `ConfigError::Load` and `PreconditionError::Config`; fill it in `value_error`, `immutable_heads()`, `revsets.short-prefixes` and `revsets.log` faults -- jj's message names neither setting nor file
- [x] `crates/zanshin-jj/src/snapshot.rs`, `stale.rs`, `repo.rs`, `drop_actions.rs` -- call the check where the Code Map says; remove op restore's own check and mapping; fill the fault's edit scope in one place -- once per call
- [x] `crates/zanshin-jj/tests/it/` -- matrix rows for writes, reads, `op integrate`, named root, `update-stale`, stale plus broken, config calls; adapt tests whose meaning changes -- real-repo witnesses
- [x] `schemas/envelope.fbs`, `crates/zanshin-ffi/src/{envelope,graph,log_defaults}.rs`, generated files -- send the fault as the last field of `FfiError`; `cargo make codegen` -- wire
- [x] `packages/zanshin_core/lib/src/` -- decode it into `configFault` on `ZanshinFfiException`, with a real-worker test -- bridge
- [x] `app/lib/src/features/window/`, `settings/`, `app/lib/src/app/` and fakes -- add Settings targets for the user's and the project's Config file page -- criterion 4
- [x] `app/lib/src/features/graph/` (new card file), `app/lib/l10n/` -- build the card, place it outside the graph's focus, dim and block the old graph, close an open menu, peek or drag, disable actions while the error stands; `flutter gen-l10n` -- criteria 3 to 7
- [x] rail panels (files in the Code Map) -- re-read when the graph's error clears -- no stale error line after the repair
- [x] `app/test/`, `app/widgetbook/` -- widget tests, a real-worker test from broken template to repaired graph, catalogue use cases -- witnesses at the surface
- [x] `_bmad-output/implementation-artifacts/design_system/` -- readme Sync bullet naming #45 ("not yet published"), words on failures, card page plus manifest entry -- criterion 7
- [x] `docs/rust-error-codes.md`, `docs/ffi-abi.md`, affected doc comments -- describe the refusal and the fault; remove the diagnostics gap this closes -- criterion 8

**Acceptance Criteria:**
- R2: WHEN a workspace verb runs with one of the three templates broken, the system shall refuse it with the stock CLI's message and hint and leave the operation log, the working copy's state and all files unchanged.
- R2: WHEN the graph's load is refused by a template, the app shall show a card with, top to bottom, the error glyph beside "A setting in your jj config is broken", "jj can't read `{setting}`, so it refuses every command in this repository. Your changes are safe.", the template's text with the faulty part marked, jj's reason, jj's hint and the file's path.
- R2: WHEN the user presses "Open config file", the app shall open Settings on the Config file page of the file that sets the value.
- R2: WHEN the user saves the corrected file there, the app shall save it and load the graph without Retry.
- R2: IF Zanshin cannot edit the file, THEN the card shall show its path and only "Retry".
- R2: WHEN the load fails for another reason that showed the old line, the card shall show "The graph could not be loaded", jj's message, its hints and "Retry", and for a known setting and file also their names and "Open config file".
- R2: WHILE the card covers a graph loaded before, the app shall dim that graph and ignore pointer and keyboard input to it.
- R2: WHILE the card shows in Paper or Night in an 880x560 window, it shall stay inside the visible graph area and scroll a long message.
- R2: WHEN the card appears, VoiceOver shall be given its title and reason, and Tab shall reach each button.

## Implementation Notes

- **The check** is `Templates::check_startup` (`template.rs`), called through `CommandEnv::check_templates` from `snapshot::run`, `Repo::start_call`'s calls without a snapshot, `stale::run` and `drop_actions`' `row_context`. `op restore`'s own check is gone.
- **The fault** has its own module, `config_fault.rs`. The FFI error carries it for a refusal at the call's start, for the graph's topology and for the log defaults. An error raised later in a verb has only text and hints, as before.
- **Three parity divergences are closed.** With an `immutable_heads()` that does not resolve, the CLI warns while it parses these templates. Zanshin now warns the same, so `new_`, `bookmark_create_` and `undo_unresolvable_immutable` left the oracle's ledger.
- **Cost** (`cargo bench -p zanshin-jj --bench get_change`, large-10k-commits, min / median in ms). The check adds about 2 ms per verb, as the CLI pays too.

  | | before | after, run 1 | after, run 2 |
  |---|---|---|---|
  | `status`, loose | 2.786 / 2.909 | 4.635 / 5.207 | 4.810 / 5.544 |
  | `status`, packed | 2.665 / 2.783 | 4.662 / 4.907 | 4.801 / 5.026 |
  | `get_change`, loose | 4.281 / 4.505 | 7.671 / 8.071 | 6.380 / 7.894 |
  | `get_change`, packed | 4.236 / 4.402 | 6.122 / 6.449 | 6.494 / 6.771 |

- **While the card shows**, the minimap and its day labels are dimmed too and scroll nothing, and the @ pill hides. Disabled actions name "The graph could not be loaded" as their reason, where they said "Another action is running". No go-to (search, rail, parent link) changes the selection, the scroll position, the view or Recent; the rail's rows and the inspector's title are off with the same reason.
- **After the repair** the lists, the undo timeline, Fetch / Push, an open Push sheet, an open Settings window, the search suggestions and an inspector that holds an error read again, because a repaired config writes no operation.
- **A fault on white space** marks the last visible character before it: the catalogue showed that Flutter draws no underline under a space at the end of a line, and the card does not show a marked blank inside the text either.
- **A broken `remotes.<name>.*` pattern** from the config carries its fault too. Clone's own `-b` and `-t` arguments are parsed elsewhere and carry none.
- **Design system:** a card page from existing parts, no new component, as sync #45 says. Not published.

## Plan Change Log

## Review Triage Log

### 2026-12-07 — Review pass
- verdicts: 33 findings — high 0, medium 10, low 22, false 1, maybe-false 0
- findings:
  - Blind Hunter
    - `[medium]` `[defer]` A config file that is no TOML gets the hint with its path, but no "Open config file" — real (`file_error` has no fault). Criterion 5 asks for the button only where the setting and the file are known.
    - `[medium]` `[patch]` The inspector keeps a refused `show` after the repair — `_graphChanged` returned early at the same operation. It now reads again once.
    - `[low]` `[patch]` The inspector's title opens its form while nothing can be saved — it is now off with the reason. The open form and its draft stay on purpose.
    - `[medium]` `[patch]` A pick in the rail still moves the old graph — `pickBlocked` checked only `stale`. Every go-to is blocked while the failed load stands.
    - `[low]` `[reject]` Fetch and Push stay enabled when the remotes were read before the failure — a click gets jj's own refusal and changes nothing. They are no input to the old graph, and a block would need its own reason texts.
    - `[low]` `[patch]` A recovery at a new operation reads the remotes twice — now one read per notification.
    - `[low]` `[reject]` Any load error disables Undo — as planned: no verb acts on a graph that may be old. An operation that makes the graph unloadable is rare, Retry stays, and an exception adds a branch to the runner.
    - `[low]` `[reject]` A repair outside Zanshin is not noticed — the ticket gives Retry for that and asks for a load without Retry only after a save in Settings.
    - `[low]` `[reject]` Retry gives no feedback when the load fails again — as before this change; the card stays correct. A busy state is an addition.
    - `[low]` `[reject]` `snapshot.auto-track` is named although the fault is in a fileset alias — needs a broken `fileset-aliases` entry used by that one setting, and jj's message names the alias. The fix adds a third error language.
    - `[medium]` `[patch]` A broken `remotes.<name>.auto-track-bookmarks` carries no fault — the configured remote patterns now carry it.
    - `[low]` `[reject]` `template-aliases` that is no table and non-template settings get the general text — criterion 5 gives them the general title.
    - `[low]` `[reject]` The path shows twice for a wrong type — jj's hint and the path line are both asked for.
    - `[low]` `[reject]` Path and message cannot be copied — an addition nobody asked for.
    - `[low]` `[defer]` Start-up warnings can repeat in a toast — real: the CLI repeats them too, and the reply must match. How the toast shows equal texts is a question of its own.
    - `[false]` `[reject]` The cost of the check is not measured — it is, under Implementation Notes: about 2 ms per verb on the 10k-commit fixture.
    - `[low]` `[reject]` Focus does not move to the card or back to the graph — Tab reaches the buttons. Taking the focus would pull it out of a field the user types in.
    - `[low]` `[patch]` Long doc comments and a kept story reference — wrapped and dropped.
  - Edge Case Hunter
    - `[low]` `[patch]` A failed load that turns stale leaves Fetch and Push disabled — `SyncModel` now tracks both as refused.
    - `[medium]` `[patch]` A pick beyond the view switches the repaired graph to `all()` — blocked with the go-to fix.
    - `[medium]` `[patch]` A refused `show` is never read again — fixed with the inspector's read above.
    - `[low]` `[patch]` A mark on a space shows nothing — it falls back to the last visible character.
    - `[low]` `[reject]` `templates = 1` names no setting — jj reports the value as not found, which the card shows. Rare, and the fix adds a search for the shadowing parent.
    - `[low]` `[reject]` Init, clone and conversion do not check the templates although the CLI does — the ticket's boundaries exclude them by name.
  - Verification Gap Reviewer
    - `[low]` `[reject]` `workspace add` reports a diagnostic once, the CLI twice — the ticket's boundary: the check must run once per call.
    - `[medium]` `[patch]` No test of the fault of a real non-template refusal — a table test with six settings.
    - `[medium]` `[patch]` The wiring of the graph into the Undo Timeline is untested — a test over the project component.
    - `[medium]` `[defer]` With a clean working copy an `immutable_heads()` that does not resolve shows as a revset error in the search field — older than this change, and the boundaries keep that error.
  - Intent Alignment Auditor
    - `[low]` `[reject]` Reads pinned to an operation (`revset_counts`, `find_changes`, `commit_contents`) are not refused — they have no start-up step and write nothing. The reads the ticket names are refused, and they decide what the app shows.
    - `[medium]` `[patch]` The old graph can be moved from outside the canvas — fixed with the go-to fix.
    - `[low]` `[reject]` Fetch and Push do not follow the block — as above.
    - `[low]` `[reject]` Init and clone follow the boundary, not the CLI — as above.
    - `[low]` `[reject]` Some expectations are tested on assembled surfaces, not in the running app — a description. The real-worker test joins card, file page and graph; the coordinator test covers the window.

### 2026-12-07 — Follow-up review pass
- verdicts: 58 findings — high 0, medium 11, low 43, false 4, maybe-false 0
- findings:
  - Blind Hunter
    - `[medium]` `[defer]` carried — a config file that is no TOML gets the hint with its path, but no "Open config file". Already in `deferred`, not added again.
    - `[medium]` `[patch]` An open Push sheet stays refused after the repair — real: only a new operation re-planned it, and a repair writes none. It plans again when the graph loads again; a sheet whose remotes were refused reads them too.
    - `[low]` `[reject]` carried — Fetch, Push and the poll stay enabled when the remotes were read before the failure.
    - `[low]` `[reject]` A search pick during a failed load closes the list and drops the typed text without a word — real, but it needs a search behind the error card, and it costs a few typed characters. The fix adds disabled rows with a reason.
    - `[low]` `[reject]` carried — the path shows twice for a wrong type.
    - `[low]` `[reject]` carried — non-template settings get the general text.
    - `[low]` `[reject]` carried — `snapshot.auto-track` is named although the fault is in a fileset alias.
    - `[low]` `[reject]` For an `immutable_heads()` that does not resolve, the fault names the top definition, not the alias below it — jj's resolution error has no alias chain to follow, and its message names the missing revision. Needs a nested user alias, or a redefined `builtin_immutable_heads()`, which jj warns against.
    - `[false]` `[reject]` carried — the cost of the check is not measured; it is, under Implementation Notes.
    - `[low]` `[patch]` The schema and `configFault` say too little about when the fault is absent, and `docs/ffi-abi.md` names too few calls — all three corrected, bindings generated again.
    - `[low]` `[reject]` carried — path and message cannot be copied.
    - `[low]` `[reject]` VoiceOver hears the reason in the card's label and again at its text — the criterion asks for title and reason in the announcement. Without the text's own node, the reason would be missing between the template and the hint.
    - `[low]` `[reject]` carried — Retry gives no feedback when the load fails again.
    - `[low]` `[reject]` The reason for the block is chosen in five places — they differ: each has its own words for a running action, and two leave that case out. A shared getter would need all of these as options.
  - Edge Case Hunter
    - `[low]` `[reject]` A template that fails in a revset alias names the template, not the alias — jj's reason on the card shows the alias. Needs an own summary with `contained_in` or `immutable` over a broken own alias; the fix adds a second error chain.
    - `[medium]` `[patch]` An open Push sheet keeps the refusal — fixed with the Push sheet above.
    - `[low]` `[reject]` The inspector does not read its summary diff or previews again when only these were refused — the config would have to break between two reads of one refresh. The fix adds a flag to both.
    - `[low]` `[reject]` A search pick closes the list and reverts the text — as above.
    - `[low]` `[reject]` carried — init, clone, conversion and the second helper of `workspace add` do not check: excluded by the ticket.
    - `[low]` `[reject]` carried — `template-aliases = 1` gets the general title.
    - `[low]` `[reject]` With divergent operation heads a refused call still writes jj's reconcile operation — true, and the CLI does the same: the intent puts the check after the head load.
  - Verification Gap Reviewer
    - `[medium]` `[patch]` Search suggestions refused during a failed load stay empty after the repair — the known limit of the first pass. The fix is one condition, so it is made: `prepare` reads nothing while the failed load stands.
    - `[medium]` `[patch]` An open Settings window keeps "No remotes yet" after the graph recovers — the project's reads now run again once the graph loads.
    - `[medium]` `[patch]` No test pins the templates before the snapshot settings — an oracle row and a check of `update-stale`.
    - `[medium]` `[patch]` The third template never refuses alone in a test — an oracle row and a fault row whose commit summary does not call the alias.
    - `[low]` `[patch]` The hint of a template that fails on another setting is untested — an oracle row with `diff.git.context`.
    - `[medium]` `[patch]` No test runs an action, undo or redo on the real view model during a failed load — the stale test now runs for both causes.
  - Intent Alignment Auditor, behaviour
    - `[low]` `[reject]` carried — reads pinned to an operation are not refused.
    - `[low]` `[reject]` The reconcile operation on divergent heads — as above.
    - `[low]` `[patch]` Errors raised later in a verb drop the fault, and the schema does not say so — fixed with the texts above.
    - `[false]` `[reject]` A `conf.d` file that is the only user file gets the button — `edit_scope` takes the first of `user_edit_candidates`, as `select_file` does, so the Config file page opens exactly this file and can repair it.
    - `[low]` `[reject]` carried — every failed load disables all actions.
    - `[low]` `[reject]` carried — Fetch and Push do not follow the block.
    - `[low]` `[reject]` carried — `template-aliases = 1` gets the general title.
    - `[false]` `[reject]` More warnings on valid configs — they are the CLI's own, and matching the CLI is decided.
  - Intent Alignment Auditor, surfaces
    - `[false]` `[reject]` Message and hint are compared with the CLI for `describe` and `op log` only — every snapshotting verb gets them from the same call in `snapshot::run`; six verbs are compared by outcome.
    - `[low]` `[reject]` The graph's log and `workspace root NAME` are not compared with the CLI — they call the check that the oracle compares.
    - `[low]` `[reject]` Stale plus broken is checked on the API only — the order is the code's; the API test now covers `update-stale` too.
    - `[low]` `[reject]` "Nothing written" is checked in a repository that is not colocated — the check runs before every Git step.
    - `[low]` `[patch]` The diagnostic's kind is not asserted — now it is.
    - `[low]` `[reject]` The system's file has no test — `edit_scope` compares with two files, and the test shows three others without a scope.
    - `[low]` `[reject]` carried — the button and the Settings window are tested in two halves.
    - `[low]` `[reject]` carried — the save is tested with the repository's file only.
    - `[low]` `[reject]` carried — the insets at 880 × 560 are written in the test, not taken from the shell.
    - `[low]` `[reject]` carried — the card's tests use scripted errors.
    - `[low]` `[reject]` carried — VoiceOver is checked in the semantics tree, not by ear.
  - Witness audit (this run's extra task: the Witnesses entries against their tests)
    - `[medium]` `[patch]` The alias tests cannot fail without the third parse — confirmed by a run without it. Fixed with the rows above.
    - `[low]` `[patch]` The minimap test cannot fail without the dimmed day labels, because it put the opacities in a set — now a list of two.
    - `[low]` `[patch]` The last line of the undo timeline's test checks nothing — it now fails and repairs the graph after the dispose and counts the reads.
    - `[medium]` `[patch]` The fault from `zanshin_log_defaults` has no test, although a wrong-typed `revsets.log` reaches the card only there — a real-worker test, which also covers `zanshin_bookmarks` and `zanshin_tags`.
    - `[low]` `[patch]` The fault of `snapshot.max-new-file-size` has no test — a row.
    - `[low]` `[patch]` The fault of `immutable_heads()` at the Git import has no test — a test with a branch made by Git.
    - `[medium]` `[patch]` The template card for a broken alias has no test — added.
    - `[low]` `[patch]` A click that waits for its double click when the load fails has no test — added.
    - `[low]` `[patch]` The empty graph's words behind the card have no test — added.
    - `[low]` `[patch]` The fault's wire format is tested, but not listed — listed.
    - `[low]` `[patch]` The start-up warnings of an unresolvable `immutable_heads()` are tested, but not listed — listed.
    - `[low]` `[patch]` Config faults at the refresh and a head-load failure for the named root are tested, but not listed — listed.

## Design Notes

- **Place.** `snapshot::run` checks after `load_head` and before `SnapshotConfig::load`. The calls without a snapshot (`op integrate`, named root) check after their own head load; `stale::run` checks on the repo the CLI uses. The CLI prints a diagnostic again where it builds a second helper (auto-update-stale, `workspace add`); the ticket says once per call, so Zanshin reports it once.
- **Hint.** A port, not a reuse of the capped helper: `NoSuchKeyword` lists every candidate in the given order, functions and methods are capped at 5, `InvalidArguments` and `Expression` look into the source error (fileset, revset parse, revset resolution, string pattern).
- **Fault.** `setting` (dotted, `templates.op_summary` or `template-aliases.<declaration>`), `path`, `scope` (user, repo or unspecified), and for a template `text_before`, `text_faulty`, `text_after`, `reason`. Three strings avoid converting byte offsets to UTF-16. Widen an empty faulty part to one character.
- **Which setting.** Follow the error chain: `InAliasExpansion` enters that alias's definition, `InParameterExpansion` returns to the caller's text. Name the deepest text that a non-default layer sets. A user's `op_summary` that calls a built-in alias wrongly is named, not the built-in alias.
- **Edit scope.** Compare the fault's path with the file the Config file page opens for User and Repo, without creating it. Anything else has no scope.
- **Variants.** The setting's prefix (`templates.`, `template-aliases.`) picks the template card; every other error uses the general card. A TOML syntax error has no setting and shows the general card.
- **Cost.** The check fills the id-prefix context per verb, as the CLI does. Measure one verb on the large fixture before and after and record it in the notes.

## Verification

**Commands:**
- `cargo test -p zanshin-jj`, `cargo test -p zanshin-ffi`, `cargo test -p zanshin-parity --test oracle` -- expected: pass
- `cargo clippy -p <crate> --all-targets -- -D warnings` for each touched crate, `cargo fmt --all --check` -- expected: clean
- `cargo make codegen`, then `git status` -- expected: generated files committed, second run changes nothing
- `flutter test`, `dart format --set-exit-if-changed .` and `cargo make --allow-private test-<pkg>-analyze` for `app` (`dart`) and `packages/zanshin_core` (`core`) -- expected: pass

**Manual checks (if no CLI):**
- In the running catalogue, open the card's use cases in Paper and Night and at the smallest size, and compare them with sync #45 and the design system's card page.

### Verification notes

**Witnesses** (test, and the failure seen without the change)

Parity oracle, written first:
- `describe_broken_op_summary`, `new_broken_commit_summary`, `abandon_broken_change_id_alias`, `status_wrong_typed_op_summary`, `op_integrate_broken_op_summary`, `update_stale_broken_commit_summary`: `ledger.rs:50` "UNEXPECTED outcome / zanshin: ok / cli : refused"; `new` also "ops written 2 vs 0", `update_stale` "ops written 10 vs 0".
- `describe_diagnosed_op_summary`: "UNEXPECTED warnings / zanshin: 0 / cli : 1".
- `hints::a_broken_template_refuses_with_the_cli_error_and_hint` (13 configs, several broken ones included): `expect_err` got `MutationResult { … committed: true … }`.
- `hints::a_diagnosed_op_summary_warns_with_the_cli_text`: left `""`, right "Warning: In template expression … operation.tags() is deprecated; use .attributes() instead".

`zanshin-jj`, seen red with `check_startup` cut short, then put back:
- `broken_templates::every_workspace_call_is_refused_and_writes_nothing`: `unwrap_err()` on `Ok(MutationResult { committed: true … })`.
- `broken_templates::config_calls_succeed_and_repair_the_template`, `::the_fault_names_the_setting_and_its_faulty_part`, `::the_fault_has_a_scope_only_for_a_file_the_app_edits`: "expected a config fault, got Ok(MutationResult …)".
- `broken_templates::a_broken_template_wins_over_a_stale_working_copy`: "expected a config fault, got Err(Precondition(StaleWorkingCopy …))".
- `drop_actions::a_broken_commit_summary_refuses_the_rows_and_the_verb_alike`: `expect_err` got `ChangeActions { … Available … }`.
- `push::a_broken_commit_summary_template_refuses_the_push`, `op_restore_revert::op_restore_with_a_broken_op_summary_refuses_before_the_snapshot`: `MutateError::Config` from later in the verb instead of the refusal at the start.
- `config_fault::tests::the_cut_marks_at_least_one_character`, the row with a space at the end, written first: left `" "`, right `"+ "`.

`zanshin_core`, real worker:
- `error_reports_test`, `a_broken_template_names_its_setting_file_and_faulty_part`: "Null check operator used on a null value".

App:
- `app_window_coordinator_test`, "a target names the user's or the project's Config file page": expected 'Config file', actual 'General'.
- `graph_error_card_test`, 13 tests against the old line: "Found 0 widgets with text …" for the card's texts; the dimmed graph "Bad state: No element"; the open menu and peek: expected nothing, found 1 `GraphPeek`; VoiceOver and Tab "Finder returned no matching elements". Its 14th, "the @ pill, which scrolls the old graph, goes while the failed load stands": found 1 widget with text "Working copy".
- `graph_minimap_test`, "behind a failed load the strip is dimmed and scrolls nothing until a load lands": expected 10567.0, actual 13431.5.
- `list_rail_item_test` (the disabled buttons, and the confirm that cannot run), `undo_timeline_rail_item_test` "Undo on the newest row…", `graph_search_field_test` "while a failed load stands the buttons are disabled and name it": expected 'The graph could not be loaded', actual 'Another action is running'.
- `sync_model_test`, "a project opened while jj refuses every command: Fetch and Push come back when the graph loads": expected (null, true, true), actual (null, false, false).
- `undo_timeline_model_test`, "a read refused while the graph could not load runs again once the graph loads": expected (null, 3, 2), actual (jj.config_error…, 0, 1).
- `list_model_test`, "a read refused with the graph runs again once the graph loads, at the same operation": expected (null, null), actual (jj.config_error…, null).
- `graph_error_real_worker_test`, real worker, "a project with a broken template opens, the card leads to its file, and saving it loads the graph": written after the change. Red with the timeline's second read taken back (the wait at :119 fails) and with the card taken back for config faults (the wait at :100 fails); both put back.

After the review, written first unless noted:
- `list_rail_item_test`, "while a failed load stands a pick of a shown row changes nothing and names the reason": selected expected k2, actual k1, with a pulse. The same for "a hidden row": expected (k2, 2 requests), actual (hid, 3 requests).
- `graph_search_field_test`, "while a failed load stands a pick of a shown change changes nothing": selected expected k1, actual k2, with a pulse. The same for "a hidden change": expected (k1, 2 requests), actual (hid1, 3 requests).
- `graph_inspector_test`, group "a failed load of the graph":
  - "a click on the parent link changes nothing": selected expected mmmmmmmmmmmm, actual gggggggggggg, with a pulse.
  - "a refused show is read again once the graph loads, at the same operation; the draft stays": expected (null, mmmmmmmmmmmm), actual (jj.config_error…, null).
  - "a refused file diff is read again once the graph loads; one that was read is not": expected (null, src/a.dart), actual (jj.config_error…, null).
  - "the title opens no form and names the reason; a running action leaves it on": expected 'The graph could not be loaded', actual null.
- `sync_model_test`, "a failed load that turns stale reads no remotes; they are read once the first layout lands": reads expected 1, actual 2. "a graph that loads again at a new operation reads the remotes once": expected 1, actual 2.
- `project_graph_host_test`, "the Undo Timeline reads again when the scope's graph loads after a failed load", over the project component: written after the change. With `graph: graph` dropped from `ProjectModule.undoTimeline`: reads expected 1, actual 0.
- `config_fault::tests::the_cut_marks_at_least_one_character`, the row `description.match(regex: "x")`: left `" "`, right `":"`.
- `broken_templates::a_broken_setting_that_is_no_template_is_named_with_its_file`: the row `remotes."my.fork".auto-track-bookmarks`, in a colocated repository, was red first (fault `None`). The rows `revsets.log`, `revsets.short-prefixes`, `snapshot.auto-track`, `ui.conflict-marker-style` and `immutable_heads()` were each seen with fault `None` while their fault was taken back.

Follow-up review, defects, written first:
- `sync_model_test`, "a Push sheet opened while jj refuses every command reads its remotes and plan once the graph loads": expected (null, null), actual (null, jj.config_error…).
- `settings_remotes_group_test`, "remotes refused while the graph could not load show once it loads, at whatever operation": found 0 widgets `settings-remote-origin`.
- `graph_search_controller_test`, "a field opened while the graph could not load has its suggestions once it loads, at the same operation": expected length 1, actual `[]`.

Follow-up review, tests for changes that had none or a test that could not fail. Each was seen red with its change taken back, then the change was put back:
- `hints::a_broken_template_refuses_with_the_cli_error_and_hint`, three rows:
  - the broken alias with `templates.commit_summary = 'commit_id'`, without the third parse: `expect_err` got `MutationResult { … committed: true … }`. The older alias rows stayed green in that run.
  - `diff.git.context = 'x'`, without the config branch of `source_hint`: left no hint, right "Check the config file: …".
  - a broken `op_summary` beside `snapshot.max-new-file-size = true`, with the order swapped in `snapshot::run`: left "Invalid type or value for snapshot.max-new-file-size…", right "Failed to parse template: Syntax error…".
- `hints::a_diagnosed_op_summary_warns_with_the_cli_text`, the kind: left `ConfigAliasInvalid`, right `TemplateDiagnostic`.
- `broken_templates::the_fault_names_the_setting_and_its_faulty_part`, the same alias row, without the third parse: "expected a config fault, got Ok(MutationResult …)".
- `broken_templates::a_broken_template_wins_over_a_stale_working_copy`, now with a broken snapshot setting: left `"snapshot.max-new-file-size"` with the order swapped in `snapshot::run`; no template fault from `workspace_update_stale` with it swapped in `stale::run`.
- `broken_templates::a_broken_setting_that_is_no_template_is_named_with_its_file`, the row `snapshot.max-new-file-size`: fault `None`.
- `broken_templates::an_unresolvable_immutable_heads_is_named_at_the_git_import_too`: "expected a config fault, got Err(… fault: None)".
- `error_reports_test`, `a_broken_template_names_its_setting_file_and_faulty_part`, its parts for `logDefaults()`, `bookmarks()` and `tags()`: "Null check operator used on a null value", each with its mapper taken back.
- `graph_view_model_test`, "failed: run, undoLast and redoLast are disabled with the reason and touch no port": expected `GraphActionDisabled`, actual `GraphActionDone`.
- `graph_error_card_test`, "a broken alias is a broken template…": found 0 widgets with the title. "a click still waiting for its double click selects nothing once the load failed": expected null, actual 'c'.
- `graph_view_test`, "a failed load's Retry requests again; an empty graph shows its caption": found 1 widget "No changes match this revset.".
- `graph_minimap_test`, "behind a failed load the strip is dimmed…", for the day labels: expected [0.4, 0.4], actual [0.4].
- `undo_timeline_model_test`, "a read refused while the graph could not load…", for the dispose: "A UndoTimelineModel was used after being disposed".

Tests of the first pass that this list did not name (found by the follow-up review, which did not run them against the old code):
- The fault on the wire beside the verb's report: `zanshin-ffi`, `a_config_fault_is_written_with_the_verbs_report`.
- The start-up warnings with an `immutable_heads()` that does not resolve: oracle `new_`, `bookmark_create_` and `undo_unresolvable_immutable`, which were ledger entries before.
- Config faults at the refresh and a head-load failure for the named root arrive as `Precondition`: `arg_refusals::a_config_that_no_longer_reads_refuses_before_a_clap_refusal`, `workspace::root_with_a_name_on_a_corrupt_repo_is_a_backend_error`.

**Checks** (2026-12-07, before the review)
- `cargo test -p zanshin-jj`: 478 unit and 1656 integration tests pass, 1 ignored. `cargo test -p zanshin-ffi`: 250 and 421 pass.
- `cargo test -p zanshin-parity --test oracle`: 640 pass.
- `cargo clippy --all-targets -- -D warnings` for `zanshin-jj`, `zanshin-ffi`, `zanshin-parity`, and `cargo fmt --all --check`: clean.
- `cargo make codegen`: a second run changes nothing.
- `packages/zanshin_core`: 1253 tests pass, format clean, `test-core-analyze` 0 findings.
- `app`: `cargo make test-app` 3498 tests pass, format clean, `test-dart-analyze` 0 findings.
- Not run, by the gate rule: `cargo make test`, `test-full`, `coverage`.

**Checks** (2026-12-07, after the review fixes)
- `cargo test -p zanshin-jj`: 478 and 1657 pass, 1 ignored. `cargo test -p zanshin-ffi`: 250 and 421 pass. Parity oracle: 640 pass.
- Clippy for the three crates, `cargo fmt --all --check` and `cargo make codegen` (no change): clean.
- `cargo make test-app`: 3509 pass. `cargo make --allow-private test-core`: 1253 pass. Both analyze steps: 0 findings. Format clean.

**Checks** (2026-12-07, after the follow-up review)
- `cargo test -p zanshin-jj`: 478 and 1658 pass, 1 ignored. `cargo test -p zanshin-ffi`: 250 and 421 pass. Parity oracle: 640 pass.
- Clippy for `zanshin-jj`, `zanshin-ffi` and `zanshin-parity`, and `cargo fmt --all --check`: clean. `cargo make codegen`: a second run changes nothing.
- `cargo make test-app`: 3515 pass. `cargo make --allow-private test-core`: 1253 pass.
- `test-dart-analyze` had 4 findings in `settings_view_model.dart` (a doc comment at the wrong method, a repeated expression). After their fix: 0 findings, and the tests of Settings and sync with the real-worker test pass again (332). The whole app suite did not run again after that fix. `test-core-analyze`: 0 findings. Format clean in both packages.
- No visual check: the follow-up changes no pixel.
- Not run, by the gate rule: `cargo make test`, `test-full`, `coverage`.

**Visual check.** The running catalogue, "Load error / Variants" and "Load error / Over the graph", in Paper and Night, against sync #45 and the rendered card page. It led to two changes: the sentence takes the body type, since the control type set its two lines too close, and the mark at the end of a template. The smallest size was seen as a card with little room in the catalogue; the whole view at 880 × 560 is covered by the widget test in both themes, not by a look at the app's window.

## Auto Run Result

Status: built

**Summary.** Every workspace call now checks the CLI's three start-up templates once, before it writes anything, and refuses with the CLI's message and hint. A template that parses with a diagnostic adds `jj.template_diagnostic` to the reply. The error names the setting, its file and the faulty part. The graph shows every failed load as a card that names the setting and opens its file in Settings; saving the fix there loads the graph. The old graph stays behind the card, dimmed and without input.

**Files changed**
- `crates/zanshin-jj/src/`: `template.rs` (the check and the hint), `config_fault.rs` (new: setting, file, faulty part), `snapshot.rs`, `stale.rs`, `repo.rs`, `drop_actions.rs` (where the check runs), `config.rs`, `revset.rs`, `wc_ops.rs` (the faults of other settings); the other files follow the new error field.
- `schemas/envelope.fbs`, `crates/zanshin-ffi/src/`, `packages/zanshin_core/lib/`: `FfiError.config_fault`, read in Dart as `ZanshinFfiException.configFault`.
- `app/lib/src/features/graph/`: `graph_error_card.dart` and `graph_behind_error.dart` (new), the view, its model, search, inspector, minimap, @ pill and toasts.
- `app/lib/src/features/`: Settings targets for the two Config file pages; lists, sync, undo timeline, and since the follow-up review the Push sheet, Settings and the search suggestions read again after the repair.
- Tests: `broken_templates.rs`, oracle scenarios and hints, `graph_error_card_test.dart`, `graph_error_real_worker_test.dart` and the tests of the touched app models. Catalogue: "Load error".
- `docs/rust-error-codes.md`, `docs/ffi-abi.md`, the design system's readme, card page and manifest.

**Follow-up review.** 58 findings from the four reviewers and an audit of the Witnesses entries. Patched: 18 entries (high 0, medium 8, low 10).
- Three defects, all reads that stayed refused after the repair: an open Push sheet, an open Settings window and the search suggestions.
- Two listed tests could not fail on their change (the third template, the minimap's day labels), and one assertion checked nothing. They can fail now.
- Ten new checks for behaviour without a test, among them the order before the snapshot settings, the card for a broken alias and the fault from `zanshin_log_defaults`.
- The texts about when `config_fault` is absent, and three tests missing from the Witnesses list.

Nothing new is deferred; the deferred item on search suggestions is done. Rejected, besides the findings carried over from the first pass:
- A search pick behind the card drops the typed text: rare, and it costs a few characters.
- A fault below `immutable_heads()` or in a revset alias that a template uses names the outer setting: rare, and jj's message shows the cause.
- VoiceOver can read the reason a second time at its place in the card: the announcement needs it, and so does the reading order.
- The block's reason is chosen in five places: their words and cases differ.
- The inspector's summary diff refused alone: the config would have to break between two reads.
- A reconcile operation on divergent heads before the refusal: as in the CLI, and in the order the intent sets.
- The button for a `conf.d` file that is the only user file: correct, the page opens that file.
- The CLI's additional warnings on valid configs: matching the CLI is decided.
- Calls not compared with the CLI one by one, no colocated repository for "nothing written", no system file: the same shared check covers them.

**First review.** 33 findings from four reviewers. Patched: 9 entries (high 0, medium 5, low 4). Deferred: 3 from the review and the known limit on search suggestions, in the frontmatter. Rejected, each with its reason in the triage log:
- Fetch and Push stay enabled (two reports): jj's own refusal answers the click.
- Undo is off after any load error: no verb acts on a graph that may be old.
- A repair outside Zanshin needs Retry: as the ticket says.
- Retry without a busy state, text that cannot be copied, focus that does not move to the card: additions.
- A fault in a fileset alias, and `templates = 1`: rare, and jj's message shows.
- The general text for non-template settings, and the path beside jj's hint: as the criteria say.
- Init, clone and conversion without the check (two reports): excluded by the ticket.
- `workspace add` reports a diagnostic once, the CLI twice: the ticket asks for one check per call.
- Reads pinned to an operation are not refused: they have no start-up step and write nothing.
- The cost was said to be unmeasured: it is measured.
- Tests on assembled surfaces: a description, not a defect.

**Follow-up review recommended:** false. The follow-up pass patched no high entry (medium 8, low 10).

**Verification.** See the verification notes: all targeted checks pass after the follow-up fixes. By the gate rule the full gate and coverage did not run.

**Residual risks**
- The fault from `zanshin_graph_topology`, `zanshin_revset_counts` and `zanshin_find_changes` beyond a call's start has no test with a real fault. They use the same mapper as the tested calls.
- About 2 ms more per verb on the 10k-commit fixture.
- A search pick or a click on the parent link does nothing during a failed load and says nothing; the pick also closes the list and drops the typed text.
- The app's real window at 880 × 560 and real VoiceOver speech were not checked.
- During the verification one run of the app's tests went without the pinned environment. It left four config folders of deleted test repositories in `~/.config/jj/repos` (`9da291d3d27bc1bb75f5`, `76eb64ab028343b0dc5d`, `9071909ec1fb94c542fd`, `57309407a27cc3bbb5df`). They are harmless and were not deleted; `jj config gc` finds them.
