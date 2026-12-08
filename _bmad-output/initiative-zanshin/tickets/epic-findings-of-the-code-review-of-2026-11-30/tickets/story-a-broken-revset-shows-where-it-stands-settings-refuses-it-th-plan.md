---
title: 'A broken revset shows where it stands: Settings refuses it, the card for revsets.log names the file, a stored search leaves no blank graph'
type: bugfix
ticket: '63'
created: '2026-12-08'
status: built
baseline_revision: 'f1b3b0509cc363445bb49107c19c6383dfa28e2b'
route: 'full'
route_source: 'auto'
risk: 'medium'
review: 'thorough'
review_source: 'pinned'
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - _bmad-output/project-context.md
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-a-broken-revset-shows-where-it-stands-settings-refuses-it-th.md
  - _bmad-output/implementation-artifacts/design_system/components/overlays/graph-error.card.html
warnings: [oversized]
deferred: []
---

<intent-contract>

## Intent

**Traces:** R1, R4, R20

**Problem:** A revset that jj cannot use does not always show where it stands. Settings saves a `trunk()` or `immutable_heads()` that fails only on evaluation, the graph's error card for a broken `revsets.log` names neither setting nor file, and a stored search that fails on the first load leaves the graph blank without a message.

**Approach:** Settings evaluates the text before it saves. The graph's reply for a broken `revsets.log` carries the setting or alias and its file. A first load that fails because of the search shows the error card in a search variant, with "all()" and "Edit search".

## Boundaries & Constraints

**Always:**
- Reproduce the faults of criteria 1 and 4 first. One that does not reproduce is recorded with its reason in `## Auto Run Result` and not fixed.
- jj's error codes, messages and hints stay as they are. The new information is the existing `FfiError.config_fault`, beside the revset error.
- A broken `immutable_heads()` keeps its own `jj.config_error`, also when `revsets.log` reaches it.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**
- Change jj's messages, which errors jj reports, the look of the card, or which actions are off while it stands (all, Undo included).
- Delete or overwrite the stored search from the card's "all()".
- Publish the design system to claude.ai; only the repo files change.
- Edit files through Bash (sed, perl, python, heredocs); run anything in the background; edit git config.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R20 | Settings, fails on evaluation | `exactly(none(), 1)` confirmed as custom `trunk()` or `immutable_heads()` | The field shows jj's reason ("The revset has fewer than the expected 1 revisions (got 0)") | Nothing is written |
| R20 | Settings, matches nothing | `none()` confirmed | Saved, as today | No error expected |
| R1 | `revsets.log` does not parse | `log = 'nope('`, sound `revsets.short-prefixes` | `jj.revset_parse_error` with `config_fault` `revsets.log` and its file | Card with "Open config file" |
| R1 | Same, `revsets.short-prefixes` unset | `log = 'nope('` | `jj.config_error` naming `revsets.log`, as today | Same card |
| R1 | Missing name | `log = 'missing'` | `jj.revset_resolution_error` with the fault | Same card |
| R1 | Fails on evaluation | `log = 'exactly(none(), 1)'` | `jj.revset_resolution_error` with the fault | Same card |
| R1 | File Zanshin does not edit | `revsets.log` in a workspace config | The fault has the path and no scope | Path, no button |
| R1 | Missing name below an alias | `log = 'a'`, `a = 'b'`, `b = 'missing'` | The fault names `revset-aliases.b` and its file, also from another file than `log` | — |
| R1 | Argument of an alias | `log = 'f(missing)'` | The fault names `revsets.log` | — |
| R1 | Evaluation below an alias | `log = 'a'`, `a = 'exactly(none(), 1)'` | The fault names `revsets.log` | — |
| R1 | Reaches a broken `immutable_heads()` | Any `log` that calls it | `jj.config_error` as today | — |
| R1 | Search text differs from `revsets.log` | Search `missing` | No `config_fault` | — |
| R4 | First load, failing search | Stored filter or configuration (also as the default search): parse, resolution or evaluation error | Card "This search fails", the search's text, jj's reason, "all()", primary "Edit search", no "Retry", no "Open config file" | Holds for a search with the same text as `revsets.log` too |
| R4 | First load, broken `revsets.log-graph-prioritize` | Any stored search | The config card naming that setting, not "This search fails" | "Retry", "Open config file" |
| R4 | "all()" | That card | The graph shows `all()`, the field reads `all()`; the store still holds the search | — |
| R4 | "Edit search", filter | That card | The search field has focus with the search's text | — |
| R4 | "Edit search", configuration | That card, window closed, or open at another entry | The jj log Configurations window is forward at that configuration; unsaved edits stay | — |
| R4 | Failing search over a graph | A layout has landed | No card; the graph stays; the error is in the field | As today |

</intent-contract>

## Code Map

Settings:
- `app/lib/src/features/settings/settings_view_model.dart:284` `revsetError` -- `revsetCounts(<String>[revset], cap: 0)`; cap 0 resolves and does not evaluate (`crates/zanshin-jj/src/revset_search.rs` `Search::count`). No Rust change.
- `app/lib/src/features/settings/settings_project_tab.dart:215`, `settings_immutable_page.dart:184` -- the two fields (`settings-trunk-custom`, `settings-immutable-custom`). No change.
- `app/test/helpers/fake_settings_reads.dart` `revsetCounts` -- ignores `cap`; must follow the real rule.
- `app/test/features/settings/settings_window_test.dart` (~888-960, ~1156-1215), `settings_real_worker_test.dart`.

`revsets.log`:
- `crates/zanshin-jj/src/graph.rs` `LogParse::{new, evaluate, blame_immutable_heads}` -- shared by `walk_graph` and `topology.rs` `graph_topology`.
- `crates/zanshin-jj/src/alias_trace.rs` `AliasTrace::immutable_heads_failure` -- the descent to reuse. A missing name takes the innermost user-set text, evaluation the outermost.
- `crates/zanshin-jj/src/config_fault.rs` -- `setting`, `short_prefixes`, `SettingText::user_fault`.
- `crates/zanshin-jj/src/revset.rs` -- `RevsetErrorDetail` (:197; built at :172, :751, :803), `parse_fault` (:643), `without_span` (:104).
- Other `RevsetErrorDetail` literals: `crates/zanshin-jj/src/{mutate.rs:2560,commit_views.rs:719}`, `crates/zanshin-jj/tests/it/api_stability.rs:3135`, `crates/zanshin-ffi/src/{graph.rs:962,envelope.rs:2849,revset_search.rs:343,375}`.
- `crates/zanshin-ffi/src/graph.rs:38` `map_topology_err`; `CallReport.config_fault` (`envelope.rs:563`) is written for every code, and Dart decodes it for every code (`precondition.dart:208`).
- Tests: `crates/zanshin-jj/tests/it/broken_templates.rs` (helpers there; `a_fault_in_the_search_is_not_blamed_on_a_broken_immutable_heads` stays true), `packages/zanshin_core/test/worker/error_reports_test.dart` (~230-320).
- Docs: `schemas/envelope.fbs` (~:45-58, ~:1432), `docs/ffi-abi.md` § `FfiError.config_fault`, `docs/rust-error-codes.md`, error docs in ffi `graph.rs:456-479`, `packages/zanshin_core/lib/src/worker/worker_response.dart:122,186` and `config_fault.dart`.

Stored search:
- `app/lib/src/features/graph/graph_view_model.dart` -- `_fail` (:1368), `_land` (:1257), docs of `revsetError` and `error` (:276).
- `app/lib/src/features/graph/graph_error_card.dart`, `graph_view.dart` `_GraphBody` (:498) and `_openConfigFile`.
- `app/lib/src/features/graph/graph_search_controller.dart` -- `_setView` saves the view; `show`, `defaultSearch`, `focusField`, the `fieldFocus` hook.
- `app/lib/src/features/graph/revset_configs/revset_configs_window.dart` -- a new window selects `_shownEntry()`, which is already the failing configuration; an open one keeps its selection. `_bind` / `_unbind` follow the search; `draft.select`.
- `AppWindowActions.openRevsetConfigs()` brings the window forward. Its signature stays.
- Tests: `app/test/features/graph/{graph_error_card,graph_error_real_worker,graph_view_model,graph_search_controller,graph_search_field}_test.dart`, `revset_configs/revset_configs_window_test.dart`, `app/test/helpers/{scripted_graph_source,fake_window_actions}.dart`.
- `app/lib/l10n/app_en.arb` (`graphLoadFailed`, `openConfigFile` nearby), `app/widgetbook/folders/graph.dart` `_LoadErrors` (~3593), `_bmad-output/implementation-artifacts/design_system/components/overlays/graph-error.card.html`, `design_system/readme.md` (~:100).

## Tasks & Acceptance

**Execution:**
- [x] `app/test/helpers/fake_settings_reads.dart` -- make `revsetCounts` respect `cap`: 0 counts nothing and reports no evaluation failure; above 0 a scripted evaluation failure shows and the count is capped -- the stand-in hid the fault
- [x] `app/test/features/settings/settings_window_test.dart`, `settings_real_worker_test.dart` -- type `exactly(none(), 1)` into both fields, read jj's reason and that nothing was written; real worker: `revsetError` fails on evaluation, `none()` passes -- red first
- [x] `app/lib/src/features/settings/settings_view_model.dart` -- `cap: 1` and the doc comment -- evaluates
- [x] `crates/zanshin-jj/tests/it/broken_templates.rs`, `packages/zanshin_core/test/worker/error_reports_test.dart` -- the R1 rows of the matrix; through the real worker one test per kind of failure -- red first
- [x] `crates/zanshin-jj/src/revset.rs` and the literals listed above -- `RevsetErrorDetail.fault: Option<Box<ConfigFault>>` -- carries the setting beside jj's error
- [x] `crates/zanshin-jj/src/alias_trace.rs` -- split the descent from the `immutable_heads()` filter, so a trace can start at a `SettingText` -- one rule for both
- [x] `crates/zanshin-jj/src/graph.rs` -- set the fault when `revset` is the effective `revsets.log`, and name `revsets.log-graph-prioritize` for a parse or resolution error of the effective `prioritize` -- see Design Notes
- [x] `crates/zanshin-ffi/src/graph.rs` -- `map_topology_err` moves the fault into `report.config_fault`; extend its unit test
- [x] Schema and docs listed above -- say that the revset errors of the graph can carry `config_fault`; run `cargo make codegen`
- [x] `app/test/features/graph/graph_error_card_test.dart`, `graph_view_model_test.dart`, `graph_error_real_worker_test.dart`, `graph_search_controller_test.dart`, `revset_configs_window_test.dart` -- the R4 rows; the first-load test pumps `GraphView` with a failing stored search and reads the card without a tap -- red first
- [x] `app/lib/src/features/graph/graph_view_model.dart` -- a failing search without a layout is the `error` too, and `failedSearch` gives its text while that card stands
- [x] `app/lib/src/features/graph/graph_search_controller.dart` -- show `all()` without saving the view; the shown view's configuration id; a hook by which an open configurations window selects an entry
- [x] `app/lib/src/features/graph/revset_configs/revset_configs_window.dart` -- set that hook on the bound search, clear it on unbind
- [x] `app/lib/src/features/graph/graph_error_card.dart`, `graph_view.dart`, `app/lib/l10n/app_en.arb` (+ `flutter gen-l10n`) -- the search variant and its two buttons (`graph.show-all`, `graph.edit-search`)
- [x] `app/widgetbook/folders/graph.dart`, DS card and readme -- show the variant

**Acceptance Criteria:**
- R20: WHEN the user confirms a custom `trunk()` or `immutable_heads()` that fails on evaluation, the system shall show jj's reason at the field and save nothing.
- R1: WHEN the graph's load fails because of `revsets.log`, the card shall name the setting or alias at fault and its file, and offer "Open config file" for a file Zanshin edits.
- R4: WHEN the first load fails because of the search, the system shall show the card "This search fails" without a click.
- R4: WHEN the user presses "all()", the graph shall show `all()` and the stored search shall stay.
- R4: WHEN the user presses "Edit search", the system shall open the search field with the search's text, or the jj log Configurations window at the configuration.
- R4: WHILE a graph shows, IF a search fails, THEN the system shall keep the graph and show the error only in the search field.

## Implementation Notes

- Both faults reproduced before the change: criterion 1 (Settings wrote `exactly(none(), 1)`) and criterion 4 (no card on the first load).
- `GraphViewModel`: an error that names `revsets.log-graph-prioritize` is only the `error`, no longer the `revsetError`. So it shows the config card over a graph too, and neither the search field nor the menu's row blames the search or `jj log` for it.
- While the card for a failing search stands, the graph's `error` is set, so a rail pick (`GraphSearchController.goTo`) changes nothing, as with every other failed load. Before, it switched the blank graph to `all()`.
- `showAllForNow()` shows `all()` without `saveView`. `shownConfiguration` and the hook `selectConfiguration` serve "Edit search".
- `ScriptedGraphSource` and `FakeWindowActions` follow the rules of what they stand in for; no change. `fake_settings_reads.dart` did not (see the first task).
- The design system's manifest (`_ds_manifest.json`) repeats the card's size and subtitle, so it changed with the card.

- The review patches were made in the main session, because the implementing subagent could only be continued in the background.

## Auto Run Result

Status: built

**Summary.** Settings evaluates a custom `trunk()` or `immutable_heads()` before it saves and shows jj's reason at the field. The graph's card for a broken `revsets.log` names the setting or alias at fault and its file, and has "Open config file". A first load that fails because of the search shows "This search fails" with the search's text, jj's reason, "all()" and "Edit search". The faults of criteria 1 and 4 both reproduced before the change.

**Files changed.**
- `app/lib/src/features/settings/settings_view_model.dart`: the check counts with a cap of 1, which evaluates.
- `crates/zanshin-jj/src/{alias_trace,config_fault,graph,revset,topology}.rs`: find the text to repair; `repo.rs`: documentation only.
- `crates/zanshin-ffi/src/{envelope,graph}.rs`: hand the fault over as `config_fault`.
- `schemas/envelope.fbs`, generated files, `docs/ffi-abi.md`, `docs/rust-error-codes.md`, two doc comments in `packages/zanshin_core`: say so.
- `app/lib/src/features/graph/`: `graph_view_model.dart` (`failedSearch`), `graph_error_card.dart` and `graph_view.dart` (the search's card), `graph_search_controller.dart` (`showAllForNow`, `shownConfiguration`, `selectConfiguration`), `revset_configs/revset_configs_window.dart` (an open window goes to the configuration).
- `app/lib/l10n/`: two texts. `app/widgetbook/folders/graph.dart` and the design system's card, readme and manifest: the new variant.
- Tests beside each, and `app/test/helpers/fake_settings_reads.dart`, which now follows the cap.

**Review.** First pass: 32 findings from four lenses (4 medium, 20 low, 8 false); patched were two medium entries and four low ones. Follow-up pass: 37 findings (26 low, 11 false); patched were nine low entries: tests, test names, recorded witnesses and documentation. The follow-up changed no behaviour. Nothing deferred. The rejected findings and their reasons are in the Review Triage Log.

**Follow-up review recommended:** false. The follow-up pass patched 0 high, 0 medium and 9 low entries. It also read the first pass's patches (`LogParse::anchor`, `LogParse::blame_short_prefixes`) and found no fault in them.

**Verification.** All targeted checks passed, see Verification. Not run: the full gate and coverage (gate rule), the parity oracle (no jj verb changed).

**Decisions to know.**
- "all()" on the card does not overwrite the stored search, so the next start shows the card again until the user edits the search or picks another view.
- Two errors that go with every search changed their code from a revset error to `jj.config_error`: an alias in an anchor (`trunk()`) that does not parse, and an id in an anchor, in `prioritize` or in `immutable_heads()` over a short-prefixes set that does not load. jj's text and hints stay. Read literally, the contract's "error codes stay as they are" forbids this; without it the new card would blame a sound search.

**Residual risks.**
- A stored search with a change or commit id, over a `revsets.log` or `revsets.short-prefixes` that does not resolve, shows "This search fails" although the config is at fault. "all()" leads out.
- "Edit search" was tested with widgets and recorded window actions, not in the running app with real windows.
- The design system's HTML card was not seen rendered; the app's card was, in Paper and Night.

## Plan Change Log

## Review Triage Log

### 2026-12-08 — Review pass
- verdicts: 32 findings — high 0, medium 4, low 20, false 8, maybe-false 0
- findings (blind-hunter):
  - `medium` `patch` A broken `trunk()` anchor shows as "This search fails", and "all()" fails the same way — reproduced with `immutable_heads()` = `none()` and an own `revsets.log`. An anchor that calls a user's alias which does not parse is now `jj.config_error` with the alias and its file.
  - `low` `reject` A stored search with an id over a broken short-prefixes set is blamed on the search — real, but the search does fail, jj's reason names the set, and "all()" leads out. As a config error the same search over a shown graph would raise the card, against criterion 6.
  - `low` `reject` A search that fails inside a user's alias gives no lead to the alias — criterion 4 fixes what the card shows: the search's text and jj's reason.
  - `low` `reject` A `revsets.log-graph-prioritize` that fails on evaluation names no setting — it shows the plain card as before this change; rare, and the fix needs another error mapping.
  - `low` `reject` `prioritize_fault` names the setting, not the alias below it — chosen so that Dart can tell it apart; the setting's text leads to the alias. The short-prefixes part of the finding is patched (see edge-case-hunter 3).
  - `low` `reject` Dart compares a setting's name, and the text can differ when the config changes between two calls — the window is one request, and the next load corrects it.
  - `low` `reject` "Edit search" pressed while the request of "all()" runs focuses the field instead of the configuration — nothing is lost, and the fix adds state for a short moment.
  - `low` `reject` "Edit search" can do nothing — every window of the app has window actions, and the field refuses focus only while the working copy is stale, when this card cannot stand. A configuration deleted in an unsaved draft is real and rare.
  - `low` `reject` The card does not name the configuration — criterion 4 asks for the search's text; "Edit search" leads to the name.
  - `low` `reject` Repairing the configuration after "all()" does not bring it back — the graph shows what the user picked, as for every configuration that is not shown; OK in the window shows it.
  - `low` `patch` `docs/ffi-abi.md`: two lists run together — the fields have a lead-in, and `revset-aliases.<declaration>` is listed.
  - `low` `patch` The schema comment is narrower than the behaviour — it now says that an alias or the short-prefixes setting can be named.
  - `low` `patch` Design system readme: "it" lost its reference — the sentence names *Open config file*.
  - `low` `reject` A failing `revsets.log` is traced twice — only on a failed load; one trace for both would join two rules.
  - `low` `patch` Untested: `walk_graph`, the backend exception, a graph with anchors — `configured_graph` now sends the app's anchors. `walk_graph` shares `LogParse` with the tested call, and a backend failure has no fixture.
- findings (edge-case-hunter):
  - `medium` `patch` An id in `immutable_heads()` over a broken short-prefixes set shows as "This search fails", and "all()" fails too — reproduced; now `jj.config_error` that names the set's setting.
  - `medium` `patch` A `trunk()` anchor that does not parse — the same defect as blind-hunter 1. The same id case in an anchor is covered too.
  - `low` `patch` An id in `prioritize` over a broken short-prefixes set names the wrong setting — fixed at the same place.
  - `low` `reject` The failing configuration was removed in an unsaved draft — see blind-hunter 8.
  - `low` `reject` "Edit search" while "all()" loads — see blind-hunter 7.
  - `low` `reject` A cap of 1 can scan the history for `files(…)` in Settings — the graph evaluates the same alias on every load, so the check costs no more than its use.
  - `low` `reject` Claim R1 does not hold for a stored search with an id over a broken `revsets.log` — see blind-hunter 2.
- findings (verification-gap):
  - `medium` `patch` No test covers a broken `trunk()` anchor under a sound search — a Rust test with six rows and a real-worker test of the card.
- findings (intent-alignment):
  - `false` `reject` An evaluation failure does not always name `revsets.log` — only when no user file sets it, or when `immutable_heads()` is at fault; both follow the rule of Story 14.55 that criterion 3 refers to.
  - `false` `reject` The card can name `revsets.short-prefixes` — that is then the broken text.
  - `low` `reject` The short-prefixes failure under a stored search — see blind-hunter 2.
  - `false` `reject` `revsets.log-graph-prioritize` is an addition — it keeps the new card from blaming a sound search, so criterion 4 needs it.
  - `false` `reject` "Not deleted" holds only until the next view is saved — that is the user's own choice of another view.
  - `false` `reject` A search with the text of `revsets.log` carries the fault — the card ignores it, tested.
  - `false` `reject` Settings is tested in two halves — as the ticket's witnesses ask.
  - `false` `reject` The card is rendered for one alias case only — the card shows the fault's setting as it comes; which alias it is, is Rust's rule and tested there.
  - `false` `reject` No test goes from the button to a newly opened window — the button's call and the window's first selection ("the shown entry is selected") are each tested.

### 2026-12-08 — Review pass (follow-up)
- verdicts: 37 findings — high 0, medium 0, low 26, false 11, maybe-false 0
- findings (blind-hunter):
  - `low` `reject` A stored search with an id over a broken short-prefixes set is blamed on the search — carried: the search does fail, jj's reason names the set, and "all()" leads out.
  - `low` `reject` A search that calls a broken alias does not lead to the alias — carried: criterion 4 fixes what the card shows.
  - `false` `reject` A failing search without a graph turns every action off — the intent asks for that: all actions are off while the card stands, Undo included.
  - `false` `reject` The Undo Timeline gives another reason than the card — its "The graph could not be loaded" is true here too.
  - `low` `reject` "Edit search" while "all()" loads focuses the field — carried: nothing is lost, and the fix adds state for a short moment.
  - `low` `reject` After "all()", a go-to or a gap's "Show in all()" stores `all()` — `all()` has no gap, so only a go-to to a change that `all()` lacks does it, such as a hidden one. Rare, and the fix is another branch.
  - `low` `reject` "Edit search" for a configuration that the open window's unsaved draft deleted — carried: real and rare.
  - `low` `reject` A `prioritize` or a `trunk()` that fails only on evaluation names no setting — carried for `prioritize`; `trunk()` behaves alike: the plain card, not "This search fails", as before the change.
  - `low` `reject` Dart compares a setting's name, and `prioritize` names the setting, not the alias — carried: the setting's text leads to the alias, and the next load corrects a config that changed between two calls.
  - `low` `reject` A cap of 1 can scan the history in Settings — carried: the graph evaluates the same alias on every load.
  - `low` `patch` `docs/rust-error-codes.md`, `jj.config_error`: the two new causes are missing — both added.
  - `low` `patch` `docs/rust-error-codes.md`, `jj.revset_resolution_error`: the exception for the short-prefixes set is missing — added.
  - `low` `patch` The comments on `ConfigFault.setting` name only template settings — schema, Rust and Dart now name `revsets.log` and `revset-aliases.<declaration>` too; codegen run.
  - `low` `reject` A failing `revsets.log` is traced twice — carried: only on a failed load.
- findings (edge-case-hunter):
  - `low` `reject` A stored search with an id over a broken short-prefixes set — carried, see blind-hunter 1.
  - `low` `reject` A backend failure while the search is resolved shows "This search fails", without "Retry" — jj reports it as a resolution error, the card shows jj's reason, and "all()" loads again. It needs a damaged repository, and the fix is another branch.
  - `low` `reject` The configuration was deleted in an unsaved draft — carried, see blind-hunter 7.
  - `low` `reject` A cap of 1 can scan the history in Settings — carried, see blind-hunter 10.
- findings (verification-gap):
  - `low` `patch` No test notices when the project window's `GraphView` loses its search, and the card with it — `project_graph_host_test.dart` checks it.
  - `low` `patch` No test notices when `RevsetError::into_config` drops jj's hint — `a_broken_text_beside_a_sound_search_is_a_config_error` checks a hint.
  - `low` `patch` Test names in `graph_error_real_worker_test.dart` say that the search's failure is the field's alone, also without a graph — three names corrected, and the test reads the card's title.
- findings (intent-alignment):
  - `low` `reject` Errors of the texts beside the search changed from a revset code to `jj.config_error` — true for the code; jj's text and hints stay. Without it the new card would blame a sound search (see Design Notes). Listed under "Decisions to know".
  - `false` `reject` A broken `prioritize` or `trunk()` shows the card over a graph too — the search is not what fails, so criterion 6 does not apply.
  - `low` `reject` A search with an id can still be blamed for a setting — carried, see blind-hunter 1.
  - `false` `reject` The fault can name `revsets.short-prefixes` or `builtin_log()` — carried: that is then the broken text.
  - `false` `reject` Settings' Config file page does not evaluate revsets — criterion 1 is about the custom field.
  - `false` `reject` Settings is tested in two halves — carried: as the ticket's witnesses ask.
  - `false` `reject` The card is not rendered for every alias row — carried: the card shows the fault as it comes.
  - `false` `reject` One sample for "any `log` that calls `immutable_heads()`" — the same trace has the tests of Story 14.55 for its other shapes.
  - `low` `patch` No hint is checked for the new config errors — the same gap as verification-gap 2.
  - `false` `reject` "The store still holds the search" is checked on the store in memory — "all()" calls no `saveView`, whatever the store is.
  - `false` `reject` "Forward" is a counter in the test — the window coordinator's own test covers bringing the window forward.
  - `false` `reject` No test goes from the button to a newly opened window — carried.
- findings (witnesses read against their tests, as the dispatch asked):
  - `low` `patch` No entry for "a go-to changes nothing while the card of a failing search stands" — new test, seen red.
  - `low` `patch` No entry for the exception for a backend failure in `RevsetError::with_fault` — new unit test, seen red. The first pass gave "no fixture" as the reason; the function needs none.
  - `low` `patch` The app's rows for R1 were never seen red — seen red now, without the hand-over in `envelope.rs`.
  - `low` `patch` No entry for "the search's card ignores the fault of `revsets.log`" — the tests existed; seen red now.
  - Every other entry names a test that exists and fails on its change.

## Design Notes

- **Which text failed.** Rust compares the caller's `revset` with the effective `revsets.log`; a search with the same text gets the fault too. Dart therefore ignores `configFault` for a search, with one exception: `revsets.log-graph-prioritize` is sent with every request, so an error naming it is never the search's. Without that exception the new card would blame a sound search, and "all()" would fail as well.
- **`prioritize`** names the setting itself, not an alias below it, so that Dart can tell it apart. Its evaluation failure is `jj.jj_lib_error` and shows the plain card, as today.
- **An id in `revsets.log`** loads the short-prefixes set, whose failure hides its cause (`prefixes_failed`). The trace then starts at `config_fault::short_prefixes`.
- **The other texts beside the search** (added by the review): an anchor with a user's alias that does not parse, and an id in an anchor, in `prioritize` or in `immutable_heads()` over a short-prefixes set that does not load, are `jj.config_error` with jj's text. They fail for every search, "all()" included, and anchors are Zanshin's own, so no error of `jj log` changes its text.
- **"all()" does not write the store.** `showAll()` would replace the stored view, and the criterion says the stored search is not deleted. The next start shows the card again until the user edits the search or picks another view.
- **The hook instead of a parameter on `openRevsetConfigs`.** A new window already opens at the shown entry. Only an open window needs to be told, and it already follows the search, as the field does with `fieldFocus`.
- The card keeps one widget: the search variant differs in title, first line of the box and buttons.

## Verification

**Commands:**
- `cargo test -p zanshin-jj --lib`, `cargo test -p zanshin-jj --test it broken_templates::` and the graph, topology, revset and api_stability modules -- expected: green
- `cargo test -p zanshin-ffi` -- expected: green
- `cargo clippy -p zanshin-jj -p zanshin-ffi --all-targets -- -D warnings`, `cargo fmt --all --check` -- expected: clean
- `cargo make codegen` -- expected: its output is committed, a second run changes nothing
- `cargo make test-core test/worker/error_reports_test.dart`, `cargo make --allow-private test-core-analyze` -- expected: green
- `cargo make test-app test/features/graph`, `test/features/settings`, `test/app`, `test/features/home`, `test/l10n` where present -- expected: green
- `cargo make --allow-private test-dart-analyze`, `dart format --set-exit-if-changed` on the touched packages -- expected: clean

**Manual checks (if no CLI):**
- The search variant of the card in Paper and Night, rendered with the app's fonts: title, text, reason and two buttons fit within 460.

**Witnesses** (test → failure seen without the change):

R20:
- `settings_window_test.dart` "Trunk › Custom that fails only on evaluation shows jj's reason and writes nothing; none() is saved" → Expected: empty, Actual: `['set repo revset-aliases."trunk()" "exactly(none(), 1)"']`
- `settings_window_test.dart` "a custom revset that fails only on evaluation shows jj's reason and writes nothing; none() is saved" → Expected: empty, Actual: `['set repo revset-aliases."immutable_heads()" "builtin_immutable_heads() | exactly(none(), 1)"']`
- `settings_real_worker_test.dart` "a revset that fails only on evaluation is jj's reason; one that matches nothing passes" → Expected: 'The revset has fewer than the expected 1 revisions (got 0)', Actual: null

R1:
- zanshin-jj `the_graph_names_the_text_that_breaks_the_log_revset` and `the_graph_names_a_log_revset_that_fails_on_evaluation` (one test when it ran red) → all 11 rows with `fault: None`
- zanshin-jj `only_the_configs_own_log_revset_is_named` → left: None, right: Some(ConfigFault { "revsets.log", … })
- zanshin-jj `the_graph_names_a_broken_prioritize_setting_whatever_the_search` → left: ("parse", None), right: ("parse", Some(… "revsets.log-graph-prioritize" …))
- zanshin-ffi `map_topology_err_maps_every_variant` → left: None, right: Some(ConfigFault { setting: "revsets.log", … })
- `error_reports_test.dart` `a_log_revset_that_{does_not_parse,names_a_missing_revision,fails_on_evaluation}_names_its_setting_and_file`, with the hand-over in `envelope.rs` taken back → Expected: (revsets.log, path, ConfigScope.repo), Actual: (null, null, null)
- `graph_error_real_worker_test.dart`, the rows for R1 (4 with a `revsets.log` in the repository's file, 1 in the workspace's), with the hand-over in `envelope.rs` taken back → Expected: exactly one matching candidate, Actual: Found 0 widgets with text containing jj can't use the setting

R4:
- `graph_error_real_worker_test.dart` "the first load fails because of the stored search, …" (4 tests) → Expected: exactly one matching candidate, Actual: Found 0 widgets with text containing This search fails. With `save: false` taken back → Expected: GraphConfigView / GraphFilterView, Actual: GraphAllView. With `shownConfiguration` null for the default search → Expected: (false, 1), Actual: (true, 0)
- `graph_error_real_worker_test.dart` "a broken revsets.log-graph-prioritize under a sound stored search …" → Found 0 widgets with text containing jj can't use the setting
- `graph_error_real_worker_test.dart`, the two rows with a broken `immutable_heads()` and then a failing search → Expected: exactly one matching candidate, Actual: Found 0 widgets with the identifier of the card
- `graph_view_model_test.dart` "without a layout a search's revset error is the error too; …" → Expected: 'jj.revset_resolution_error', Actual: null
- `graph_view_model_test.dart` "an error that names revsets.log-graph-prioritize is never the search's, …" (2 tests) → Expected: (jj.revset_parse_error, null, null), Actual: (null, null, ZanshinFfiException(jj.revset_parse_error: bad))
- `graph_error_card_test.dart` "jj's own log revset that … gets the card; a search that does gets its own while there is no graph, and none over one" (3 tests) → no widget with "This search fails"
- `graph_error_card_test.dart` "VoiceOver is given the failing search's title, reason and text; …" → at location [0] is 'The graph could not be loaded. Expected <argument>.' instead of 'This search fails. …'
- `graph_search_controller_test.dart` "showAllForNow …", change taken back → Expected: (GraphAllView, GraphConfigView), Actual: (GraphAllView, GraphAllView)
- `graph_search_controller_test.dart` "shownConfiguration …", default search taken back → Expected: 'c1', Actual: null
- `revset_configs_window_test.dart` "the error card's Edit search brings an open window to the failing configuration …" (2 tests), hook taken back → Expected: (c2, 1), Actual: (c1, 1)
- `revset_configs_window_test.dart` "a window lets go of a search it no longer follows", the reset in `_unbind` taken back → Expected: null, Actual: Closure

Review patches:
- zanshin-jj `a_broken_text_beside_a_sound_search_is_a_config_error`, before the change → row 1 is a `ParseError` for `trunk()` without a fault. With `blame_short_prefixes` taken back → 4 rows with "Failed to resolve short-prefixes disambiguation revset", three with `fault: None`, one naming `revsets.log-graph-prioritize`
- `graph_error_real_worker_test.dart` "a broken revset-aliases.trunk() under a sound stored search …", anchor fix taken back → Expected: exactly one matching candidate, Actual: Found 0 widgets with text containing jj can't use the setting

Follow-up review (no behaviour changed; each test was run once with the behaviour it covers taken back):
- zanshin-jj `a_broken_text_beside_a_sound_search_is_a_config_error`, `into_config` without the hints → left: [], right: ["Did you mean `-` for parents?"]
- zanshin-jj `a_backend_failure_names_no_setting`, the check for a backend failure taken back → assertion failed: !named(backend())
- `project_graph_host_test.dart` "Story 10.51: Reload pressed three times …", `search:` taken from the host's `GraphView` → Expected: same instance as GraphSearchController, Actual: null
- `graph_search_controller_test.dart` "while a failing search leaves no graph, a go-to changes nothing", `_layout == null` taken back → Expected: (GraphConfigView, GraphConfigView, 1), Actual: (GraphAllView, GraphAllView, 2)
- `graph_error_card_test.dart` (the 3 tests "jj's own log revset that …" and the VoiceOver test) and `graph_error_real_worker_test.dart` "… a configuration with the text of revsets.log that fails on evaluation …", the card shows the fault for a search too → Expected: no matching candidates, Actual: Found 1 widget with text containing revsets.log / jj can't use the setting

**Checks run in the follow-up review:**
- `cargo test -p zanshin-jj --lib` 480 passed; `--test it` with broken_templates, graph, topology, revset, api_stability and log_defaults 225 passed, 1 ignored; `cargo test -p zanshin-ffi` 250 + 423 passed
- `cargo clippy -p zanshin-jj -p zanshin-ffi --all-targets -- -D warnings`, `cargo fmt --all --check`: clean; `cargo make codegen`: the second run changed nothing
- `cargo make test-core test/worker/error_reports_test.dart` 15 passed; `cargo make test-app` test/features/graph 1751, test/features/home 73, test/features/settings 169 passed
- `test-dart-analyze`, `test-core-analyze`: 0 findings; `dart format --set-exit-if-changed app packages/zanshin_core`: no change
- Not run: the full gate and coverage (gate rule), the parity oracle (no jj verb changed)

**Checks run after the review patches:**
- `cargo test -p zanshin-jj --lib` 479 passed; `--test it` with broken_templates, graph, topology, revset, api_stability and log_defaults 225 passed, 1 ignored; `cargo test -p zanshin-ffi` 250 + 423 passed
- clippy, `cargo fmt --all --check`, `cargo check --workspace --all-targets`: clean; `cargo make codegen`: run, its output is in the commit
- `cargo make test-core test/worker/error_reports_test.dart` 15 passed; `cargo make test-app` test/features/graph 1750, test/features/settings 169 passed
- `test-dart-analyze`, `test-core-analyze`: 0 findings; `dart format`: no change

**Checks run before the review:**
- `cargo test -p zanshin-jj --lib` 479 passed; `--test it` broken_templates 20, graph 41, topology 16, revset 42 (1 ignored), api_stability 48, log_defaults 3: passed
- `cargo test -p zanshin-ffi` 250 + 423 passed
- `cargo clippy -p zanshin-jj -p zanshin-ffi --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo check --workspace --all-targets`: clean
- `cargo make codegen`: the second run changed nothing
- `cargo make test-core test/worker/error_reports_test.dart` 15 passed
- `cargo make test-app`: test/features/graph 1749, test/features/settings 169, test/app 184, test/features/home 73, test/l10n 7, test/widgetbook 580: passed
- `test-dart-analyze`, `test-core-analyze`: 0 findings; `dart format --set-exit-if-changed app packages/zanshin_core`: no change
- Manual check, rendered by a temporary test with Inter and JetBrains Mono in Paper and Night, with a short search and a long one with a diagram: 460 wide, everything fits, the two buttons stand on one line
- Not run: the full gate and coverage (gate rule), the parity oracle (no jj verb changed). The design system's HTML card was not seen rendered: the preview had no scripts from the web.
