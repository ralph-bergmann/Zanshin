---
title: "The graph's error card names the setting and the file in the remaining config faults"
type: bugfix
ticket: '55'
created: '2026-12-07'
status: done
baseline_revision: 2ed7c09f98de74bd5104e6e1fcc38e34902df1ce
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
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-the-graph-s-error-card-names-the-setting-and-the-file-in-the.md
warnings: [oversized]
deferred:
  - summary: >-
      One saved search that fails on evaluation, such as `exactly(none(), 1)`, makes every counted row of the graph's
      search menu show its error.
    evidence: |-
      `Search::count` maps an evaluation failure to `RevsetError::JjLibError`, which `call_level` makes an error of the whole `revset_counts` call instead of one entry. `_countBatch` in `graph_search_controller.dart` then puts that error on every expression of the batch. Found by reading the code, not run. `evaluation_error` in `revset.rs` already gives the error of one text.
    location: >-
      crates/zanshin-jj/src/revset_search.rs:178
    severity: medium
    resolved: >-
      2026-12-07 — fixed (plan-14-55-closing-run, commit ac94e96d): the failure is the error of its own entry. It showed
      in the configurations window, not in the search menu.
  - summary: >-
      A project whose jj config file is not valid TOML before it opens does not open, and the message has no button that
      leads to the file.
    evidence: |-
      `Repo::open` reads the config and fails with `RepoError::Config`, which carries jj's text and hints but no `ConfigFault`; `map_repo_err` in `zanshin-ffi/src/repo.rs` writes none. The graph's card shows only when the file breaks while the project is open, so after a restart of the app the user has only jj's text. Found by reading the code, not run.
    location: >-
      crates/zanshin-ffi/src/repo.rs:130
    severity: medium
    resolved: >-
      2026-12-08 — handed on: Story 14.62 (Ralph).
  - summary: >-
      With no search, a `revsets.log` that names a missing revision leaves the graph without a visible error until the
      user opens the search field.
    evidence: |-
      `GraphViewModel._fail` sends `jj.revset_resolution_error` to `revsetError`, which only the search field's popup shows. Since this story a `revsets.log` that fails on evaluation keeps the card; a missing name behaves as before. Found by reading the code, not run.
    location: >-
      app/lib/src/features/graph/graph_view_model.dart:1380
    severity: medium
    resolved: >-
      2026-12-07 — fixed (plan-14-55-closing-run, commit ac94e96d): without a search, a broken `revsets.log` shows the
      graph's error card.
  - summary: >-
      The real-worker test "an untouched composer whose description changed unseen …" failed once on a busy machine.
    evidence: |-
      It failed in one run of `cargo make test-app test/features/graph` while the analyze step and the Rust tests ran beside it, and passed in three runs alone and in two whole runs. The run's output kept only the test's name, not the assertion. The test says that its press must land before the watcher's event reloads the graph, which a slow machine does not guarantee; that this is the cause is a guess.
    location: >-
      app/test/features/graph/graph_real_repo_test.dart:524
    severity: low
    resolved: >-
      2026-12-07 — fixed (plan-14-55-closing-run, commit ac94e96d): the test holds the watcher's events back until it has
      pressed the button.
---

<intent-contract>

## Intent

**Traces:** R1

**Problem:** Three config faults that keep the graph from loading still lead nowhere or to the wrong file: a config file that is not valid TOML, a name that does not resolve in an alias below `immutable_heads()`, and an `immutable_heads()` that resolves but fails on evaluation.

**Approach:** Each of these errors carries a `ConfigFault` that leads to the text the user has to repair. A fault may name a file without a setting; the card has a title and a sentence for that. Two tests missing since Story 14.52 are added.

## Boundaries & Constraints

**Always:**
- Reproduce the faults of criteria 3 and 4 first, against a real repository. One that does not reproduce is recorded with its reason under `## Implementation Notes` and not fixed.
- jj's messages and hints stay as they are, word for word (`context`, `hints`).
- UI strings go through `app/lib/l10n/app_en.arb` + `flutter gen-l10n`. Generated files are committed. No story or ticket ids in code comments. Edit files with Edit/Write only, never with sed, perl, python or heredocs. Do not commit; never run a step in the background.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**
- Change which errors jj reports, the look of the card, or the cards of Story 14.52 for a broken template and a wrong-typed setting. How VoiceOver reads a diagram and how a long diagram line shows is Story 14.57.
- Name a backend failure (`RevsetEvaluationError::StoreError`) as a config fault.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R1 | Invalid TOML | `[user` in the user's or repository's file of an open project | Fault: no setting, the file, its scope. Card: title "A jj config file is broken"; "jj can't read this file, so it refuses every command in this repository. Your changes are safe."; jj's message; the path; "Retry", "Open config file" (primary) | `jj.config_error`, jj's text and hint unchanged |
| R1 | Invalid TOML, file not edited by Zanshin | workspace file, `conf.d` file | scope absent: the path and only "Retry" | same |
| R1 | Missing name in an alias | `immutable_heads() = 'release()'`, `release() = 'gone'`, each in another file | Fault names `revset-aliases.release()` and its file, with a clean and with a changed working copy | jj's text unchanged |
| R1 | Missing name in an argument | `immutable_heads() = 'f(gone)'`, `f(x) = 'x'` | Names `immutable_heads()`: its text holds `gone` | same |
| R1 | Name also in a harmless place | `immutable_heads() = 'present(gone) \| release()'`, `release() = 'gone'` | Names `release()` | same |
| R1 | Only a default's part set | only `builtin_immutable_heads() = 'gone'` | Names `builtin_immutable_heads()` | same |
| R1 | Only `trunk()` set, missing name | `trunk() = 'gone'` | jj falls back to `root()` and warns: the graph loads, nothing to fix (verify, record) | none |
| R1 | Fails on evaluation | `immutable_heads() = 'exactly(none(), 1)'` | `jj.config_error` with jj's text; fault names `immutable_heads()` and its file; clean and changed working copy, colocated import too | same |
| R1 | Fails on evaluation below it | set through another alias, or only in `trunk()` / `builtin_immutable_heads()` | Names the outermost alias of the chain that the user set | same |
| R1 | The search is at fault | search `missing` or `exactly(none(), 1)`, with a sound alias and with one broken in another way | Error in the search field, no card | `jj.revset_resolution_error` with its detail |

</intent-contract>

## Code Map

- `crates/zanshin-jj/src/config_fault.rs` -- `ConfigFault` (`setting: String` becomes `Option<String>`), `SettingText::user_fault`, `alias::<RevsetParseError>(config, id)` finds an alias's entry from the id jj prints; `faulty_text` is the same walk for parse errors (argument = the caller's text). `cut` / `is_caret` need the two missing tests.
- `crates/zanshin-jj/src/config.rs:365` `file_error` -- knows the file of a `ConfigLoadError::Parse`; sets `fault: None` today. `edit_scope` gives the scope.
- `crates/zanshin-jj/src/graph.rs` `LogParse` -- `evaluate` maps evaluation errors with `jj` (plain text, no blame); `blame_immutable_heads` only looks at `ResolutionError` and compares texts (its `shortcut:`). It drops the caller's texts and the `StackedConfig` after `new`. Also used by `topology.rs`.
- `crates/zanshin-jj/src/snapshot.rs` -- `CommandEnv` (built only in `load`), `CommandEnv::resolve_immutable` attaches the fault; `commit_snapshot` (:886) evaluates the immutable set and maps to `Backend`; `import_export_git_refs` (:1007) passes it to `rebase_descendants_with_options`, which evaluates it inside jj-lib (`BackendError`); `handle_stale_working_copy` (:1027), last arm, has no test for an ordinary verb. `import_git_head`'s deleted-HEAD arm and the finish of the refs import go through `mutate::finish_transaction`, whose `MutateError::Config` has no fault: check whether a graph load reaches it.
- `crates/zanshin-jj/src/revset.rs` -- `RevsetConfig` (private `aliases_map`, `parse_context`), `parse_raw`, `resolve_for_evaluation`, `evaluate_revset`, `resolution_detail`, `RevsetErrorKind::Other`.
- `crates/zanshin-jj/src/repo.rs:588` `fall_back_on_trunk` -- why a `trunk()` that does not resolve never reaches the graph's load.
- jj-lib 0.48 (`git -C ../jj show v0.48.0:<path>`): `dsl/src/revset_parser.rs` `parse_program`, `ExpressionKind` (`AliasExpanded(AliasId, node)`), `dsl/src/dsl_util.rs` `expand_aliases`, `AliasId` (its `Display` is the id in errors); `lib/src/revset.rs` `parse`, `RevsetEvaluationError::{StoreError, Other}`. `exactly` fails in `evaluate()` with `Other`.
- `crates/zanshin-ffi/src/envelope.rs` `build_config_fault` and its test; `schemas/envelope.fbs` (comments at :48 and :1431); `docs/ffi-abi.md` § `FfiError.config_fault`; `docs/rust-error-codes.md` `jj.config_error`, `jj.revset_resolution_error`, `jj.jj_lib_error`.
- `packages/zanshin_core/lib/src/ffi/config_fault.dart` -- `setting` becomes `String?`; `worker_response.dart:186` doc.
- `app/lib/src/features/graph/graph_error_card.dart` -- title and sentence by fault; `graph_view.dart` `_openConfigFile` works from the scope alone already. `graph_view_model.dart:1379` sends only `jj.revset_parse_error` / `jj.revset_resolution_error` to the search field: a search that fails on evaluation (`jj.jj_lib_error`) lands on the card today.
- Tests: `crates/zanshin-jj/tests/it/broken_templates.rs` (fixture `fx`, `own_process!`), `workspace_update_stale.rs:320-345` (an unreadable operation for the recovery), `snapshot_precondition.rs:600-620` (`OperationNotFound` for a verb), `api_stability.rs:450`, `packages/zanshin_core/test/worker/error_reports_test.dart:190-220`, `app/test/features/graph/graph_error_card_test.dart`, `graph_error_real_worker_test.dart`.
- Catalogue `app/widgetbook/folders/graph.dart` `_LoadErrors`; DS `_bmad-output/implementation-artifacts/design_system/components/overlays/graph-error.card.html` and `readme.md:100`.

## Tasks & Acceptance

**Execution:**
- [x] `crates/zanshin-jj/tests/it/broken_templates.rs` -- write the matrix's rows as tests and run them red; note per row what reproduced -- reproduce first
- [x] `crates/zanshin-jj/src/config_fault.rs`, `config.rs` -- a fault for a file alone; `file_error` sets it for a parse error -- criterion 1
- [x] `crates/zanshin-jj/src/` (new module for the walk), `revset.rs`, `graph.rs`, `snapshot.rs` -- find the text at fault as in Design Notes; replace the text comparison in `blame_immutable_heads`; an evaluation failure of the caller's `revset` becomes a `ResolutionError` of kind `Other` with jj's text -- criteria 3 to 5
- [x] `crates/zanshin-ffi/`, `schemas/envelope.fbs`, `cargo make codegen`, `docs/` -- `setting` is absent for a file; the docs say what is true now -- wire
- [x] `packages/zanshin_core/` -- nullable `setting`; a worker test per fault in `error_reports_test.dart` -- real-worker witnesses
- [x] `app/lib/` (card, ARB, generated strings) -- title and sentence for a file -- criterion 1
- [x] `app/test/features/graph/` -- widget test: the card of a broken file, its order, both buttons, the button opens that file, no button without a scope. Real-worker tests: a project open, its repository file broken, the card, "Open config file", the page shows the file's text as on disk, saving the repaired text loads the graph without Retry; the same for the user's file if the test environment allows it; a search that fails on evaluation stays in the field with a sound and a broken alias -- criteria 2 and 5
- [x] `crates/zanshin-jj/src/config_fault.rs`, `tests/it/snapshot_precondition.rs` -- the two missing tests, each seen red with its line taken back -- criterion 6
- [x] `app/widgetbook/folders/graph.dart`, DS card and `readme.md` -- the card of a broken file beside the others -- catalogue and design system follow the app

**Acceptance Criteria:**
- R1: WHEN the graph's load fails on a config file that is not valid TOML, the card shall show the title, sentence, message, path and buttons of the matrix, in that order.
- R1: WHEN the user presses "Open config file" on that card, Settings shall open on the Config file page of that file with its text as it is on disk.
- R1: WHEN the user saves the corrected file there, the graph shall load without Retry.
- R1: WHEN a name that `immutable_heads()` reaches does not resolve, the card shall name the alias whose own text holds the name, or the nearest alias above it that the user set, and its file.
- R1: WHEN `immutable_heads()` fails on evaluation, the card shall name the setting `immutable_heads()` is read from and its file, with "Open config file".
- R1: WHEN the caller's search is at fault, the error shall show in the search field and no card shall show.
- R1: A test shall show that an ordinary verb refuses a working copy at an operation that exists but cannot be read as `PreconditionError::Backend`.
- R1: Tests shall cover a mark of one character and a mark that crosses lines in a broken template.

## Implementation Notes

**What reproduced** (real repositories, `broken_templates.rs`, before the change):

| Row | Before the change |
|-----|-------------------|
| Invalid TOML (every file) | reproduced: `fault: None` |
| Missing name in an alias, name also in a harmless place | reproduced: the fault named `immutable_heads()` in the user's file, not `release()` |
| Missing name in an argument | did not reproduce: `immutable_heads()` was named already. Its row stays as a guard for the new walk |
| Only `builtin_immutable_heads()` set | reproduced: `fault: None` |
| Only `trunk()` set, missing name | nothing to fix: jj falls back to `root()` and warns (`TrunkAliasUnresolved`), the graph loads with a clean and a changed working copy |
| Fails on evaluation, also below `immutable_heads()` | reproduced: `JjLibError` with a clean working copy, `Precondition(Backend)` with a changed one, "Failed to evaluate short-prefixes disambiguation revset" for a search by id prefix |
| Fails on evaluation at the colocated import | reproduced for a new branch, a deleted branch with descendants and an unborn HEAD: `Precondition(Backend)` |
| The search is at fault | reproduced for `exactly(none(), 1)`: `JjLibError`, so the card showed it |

**Where the change sits.** The walk is `crates/zanshin-jj/src/alias_trace.rs`. `LogParse` and `CommandEnv` each hold one `AliasTrace`.

**`finish_transaction` is reached by a graph load** (the question in the Code Map): by the unborn-HEAD arm of `import_git_head` and by the finish of the refs import. `FinishCtx` therefore has an optional `trace`. Only the pre-verb snapshot sets it; a verb's own finish, clone, conversion and `workspace add` keep their `Backend` error.

**jj 0.48 names the backend variant** `RevsetEvaluationError::Backend`, not `StoreError`. It stays `jj.jj_lib_error`.

**`prioritize` and anchors** that fail on evaluation for a reason of their own stay `jj.jj_lib_error`: the search field does not show those texts.

**The user's file has no real-worker app test.** The test tasks pin `JJ_CONFIG=""`, so there is no user file, and Dart cannot change the environment of its own process. `the_fault_has_a_scope_only_for_a_file_the_app_edits` covers the user's file in Rust, and a widget test covers the button that leads to it.

## Plan Change Log

## Review Triage Log

### 2026-12-07 — Review pass
- verdicts: 32 findings — high 0, medium 9, low 13, false 10, maybe-false 0
- findings:
  - Blind hunter
    - `[medium]` `[patch]` Without a search, a `revsets.log` that fails on evaluation moved from the card into the search field, where nobody sees it — `GraphViewModel._fail` keeps it on the card while the model has no revset of its own; a search that fails the same way stays the field's.
    - `[medium]` `[patch]` `import_export_git_refs` traces the alias over the repository before the import, but jj evaluates it after — reproduced with `exactly(visible_heads(), 1)` and a second head made by Git. Both states are traced now.
    - `[medium]` `[defer]` One saved search that fails on evaluation fails the whole `revset_counts` batch, so every row of the search menu shows its error — `Search::count` and `_countBatch` read so before this change.
    - `[low]` `[reject]` A file that cannot be read (no permission, I/O error) gets no fault — the ticket is about invalid TOML, and Ralph approved the card's words for that; "Open config file" could not read such a file either.
    - `[low]` `[patch]` No direct test for "a parse error names its file, a read error none" — the unit test in `config.rs` that builds both errors now checks the fault of each.
    - `[low]` `[patch]` The error docs of `zanshin_graph_topology` still described the old split — corrected; `bindings.dart` regenerated.
    - `[low]` `[patch]` Two places in `docs/ffi-abi.md` and `docs/rust-error-codes.md` still said "does not resolve" only — corrected.
    - `[false]` `[reject]` `ConfigFault` can hold neither setting nor path, and the card would then name no file — the only maker of a fault without a setting, `of_file`, takes a path, so the card never gets one.
    - `[false]` `[reject]` An evaluation failure sends the user to the outermost alias they set — that is criterion 4: "the setting `immutable_heads()` is read from".
    - `[low]` `[reject]` An alias that fails on evaluation after a verb's start stays `jj.jj_lib_error` — as before this change, and not part of the graph's load. It needs an alias that breaks between a verb's snapshot and its finish, or a verb without changes to record.
    - `[medium]` `[patch]` Parts of `alias_trace.rs` have no test, the fallback to a backend error first of all — `a_damaged_commit_is_not_blamed_on_immutable_heads` covers it. The `at_operation` limit is a stated shortcut, and jj's defaults alone cannot fail.
    - `[low]` `[reject]` The text "Invalid `revset-aliases.immutable_heads()`: " is built in one more place — `assert_the_graph_names` compares the same text with a clean and a changed working copy, so the copies cannot drift unseen.
    - `[low]` `[patch]` The real-worker test finds the path in jj's hint too, so it would pass without the card's own path line — it looks for the path as a text of its own now.
    - `[low]` `[patch]` An empty line above the hint, because jj's TOML message ends with a line break — the card drops white space at the end of the message; jj's words stay. The path below the message is criterion 1.
  - Edge case hunter
    - `[medium]` `[patch]` `import_export_git_refs` traces only the base repository — the same defect as above.
    - `[medium]` `[patch]` A configured `revsets.log` that fails on evaluation lands in the search field — the same defect as above.
    - `[low]` `[reject]` A config migration that fails has the file but no fault — as before this change; only a deprecated setting with a wrong type gets there, and the fix needs the setting's name from jj's migration rules.
    - `[medium]` `[patch]` The claim "the card names the setting when `immutable_heads()` fails on evaluation" does not hold at the Git import — the same defect as above.
  - Verification gap
    - `[medium]` `[patch]` No test shows that a damaged commit store is not blamed on a sound `immutable_heads()` — `a_damaged_commit_is_not_blamed_on_immutable_heads`, seen red with the backend arm of `failure_of` merged into the other one.
  - Intent alignment (descriptive; each divergence judged as a finding)
    - `[low]` `[reject]` The user's file has no real-worker test in the app — the test tasks pin `JJ_CONFIG=""`. The Rust test covers its fault and scope, the widget test its button.
    - `[false]` `[reject]` No test goes from the press through the real Settings window — `app_window_coordinator_test.dart` covers what the coordinator does with both targets; this change leaves it as it was.
    - `[low]` `[reject]` A system file is not tested — every file but the user's and the repository's takes the same branch of `edit_scope`, which the workspace, `conf.d` and second `JJ_CONFIG` file cover.
    - `[low]` `[reject]` No app test shows the card with a nested alias — the card shows whatever setting the fault names; the worker tests prove that name.
    - `[false]` `[reject]` No row has a missing name inside one of jj's defaults — their own texts hold no name that can be missing, and an argument is the caller's text.
    - `[false]` `[reject]` The button is not pressed on the card of an evaluation failure — it is the same button with the same scope as in the tests that press it.
    - `[false]` `[reject]` The faults were reproduced in Rust tests on real repositories and not through a worker — the worker tests failed the same way with the Rust change taken back (Witnesses).
    - `[medium]` `[defer]` A project whose file is broken before it opens does not open, so the card never shows — true, and older than this change: `RepoError::Config` has no fault. The ticket speaks of the graph's load.
    - `[false]` `[reject]` With a changed working copy a broken `immutable_heads()` wins over a faulty search — the load then fails because of the alias, before jj reads the search; criterion 5 is about a load that fails because of the search.
    - `[false]` `[reject]` Failures while the result streams and those of `prioritize` or an anchor stay `jj.jj_lib_error` — jj reports a faulty revset in `evaluate()`; what streams is commits. The user writes neither of the two texts in the search.
    - `[low]` `[reject]` `revset_counts` and `find_changes` report an evaluation failure the old way — no graph load; the part with a visible effect is deferred above.
    - `[false]` `[reject]` Other verbs get the more precise fault too — they share the snapshot, and the fault is right for them as well.
    - `[false]` `[reject]` The `at_operation` limit — stated in the code; the text that calls `at_operation` is named, which is where the repair starts.

## Design Notes

**Finding the text.** jj-lib's resolution and evaluation errors name no alias, but the parsed tree does. Parse the text (`parse_program`), expand it (`expand_aliases`), and descend from the root: go into the first child that fails on its own with the same error, until no child does. Each `AliasExpanded` node on the way pushes the alias's entry; `AliasId::Parameter` pops to the caller, as `faulty_text` does. A child that does not fail itself is never entered, so `present(gone)`, `bookmarks(gone)` and other branches need no rules of their own. `lower_expression`'s context is private in jj-lib; `revset::parse("x", ctx)` with `local_variables = {x: node}` lowers an already expanded node. A failure is (resolution or evaluation, jj's text); a `StoreError` counts as none.

**Whose error it is.** Walk the caller's own text (`revset`, `prioritize`, or `short_prefixes` without a prefix context when the prefix set is what failed to load; keep that check from `blame_immutable_heads`). The alias is at fault when the way to the failure passes through `immutable_heads()`. For the immutable set itself walk the text `immutable_heads()`. This replaces the comparison of texts, so its `shortcut:` comment goes: a search that happens to fail with the alias's own text stays the search's error.

**Which entry to name**, from `immutable_heads()` downwards: for a missing name the last one the user set (the text that holds it, or the nearest above); on evaluation the first one the user set. That is `immutable_heads()` itself when the user set it, as criterion 4 says.

**Reason text.** Resolution keeps `resolve_immutable`'s text and the error's hints. Evaluation keeps jj's text as it is, without a prefix, because jj adds none.

Known limit, to be marked with `shortcut:`: inside `at_operation(op, x)` a child is tried at the current operation, so an alias in `x` that fails only at `op` is not entered; the text that calls `at_operation` is named.

## Verification

**Commands:**
- `cargo test -p zanshin-jj --lib` and `cargo test -p zanshin-jj --test it` -- expected: all pass
- `cargo test -p zanshin-ffi` -- expected: all pass
- `cargo test -p zanshin-parity --test oracle` -- expected: all pass
- `cargo clippy -p zanshin-jj -p zanshin-ffi --all-targets -- -D warnings`, `cargo fmt --all --check` -- expected: clean
- `cargo make test-core test/worker/error_reports_test.dart`, `cargo make test-app test/features/graph`, `cargo make test-app test/l10n`, `cargo make test-app test/widgetbook` -- expected: all pass
- `cargo make --allow-private test-core-analyze`, `cargo make --allow-private test-dart-analyze`, `dart format --set-exit-if-changed` for the touched packages -- expected: clean

**Manual checks (if no CLI):**
- The catalogue's "Load error / Variants" in Paper and Night: the new card next to the design system's card page.

**Checks run (2026-12-07), last after the review's patches:**

| Check | Outcome |
|-------|---------|
| `cargo test -p zanshin-jj --lib` | 479 passed |
| `cargo test -p zanshin-jj --test it` | 1679 passed, 1 ignored |
| `cargo test -p zanshin-ffi` | 250 + 422 passed |
| `cargo test -p zanshin-parity --test oracle` | 643 passed |
| `cargo clippy -p zanshin-jj -p zanshin-ffi --all-targets -- -D warnings`, `cargo fmt --all --check` | clean |
| `cargo make codegen` | ran; only comments changed in the generated files |
| `cargo make test-core test/worker/error_reports_test.dart` | 11 passed |
| `cargo make test-app test/features/graph` | 1703 passed. A run before it, beside other checks, had one failure in `graph_real_repo_test.dart` (an untouched composer whose description changed unseen); that file then passed three times alone |
| `cargo make test-app test/l10n` | 7 passed |
| `cargo make test-app test/widgetbook` | 569 passed |
| `cargo make --allow-private test-core-analyze`, `test-dart-analyze` | no findings |
| `dart format --output=none --set-exit-if-changed .` in `app` and `packages/zanshin_core` | clean |

**Manual check, done in part.** The catalogue was not started, because this run starts nothing in the background. Instead a temporary widget test, deleted again, rendered the card for a broken file and the card for `immutable_heads()` with the app's fonts in Paper and Night: title, sentence, message with its caret diagram, path and buttons are as in the matrix. The design system's card page was not seen rendered: it needs a web server for its scripts. Seen in the render: jj's TOML message ends with a line break, which showed as an empty line above the hint. The review removed that line; the card was not rendered again after it.

**Witnesses** (test, then the failure seen without the change):

Rust, `crates/zanshin-jj/tests/it/`:
- `broken_templates::the_fault_has_a_scope_only_for_a_file_the_app_edits` -- `left: None`, `right: Some(ConfigFault { setting: None, path: …/config.toml, scope: Some(Repo) … })`
- `broken_templates::the_graph_names_the_alias_that_holds_a_missing_name` -- the fault named `revset-aliases.immutable_heads()` instead of `release()`; `fault: None` for `builtin_immutable_heads()`
- `broken_templates::the_graph_names_an_immutable_heads_that_fails_on_evaluation` -- `JjLibError("The revset has fewer than the expected 1 revisions (got 0)")`, with a changed file `Precondition(Backend(…))`
- `broken_templates::an_immutable_heads_that_fails_on_evaluation_is_named_at_the_git_imports_too` -- `Precondition(Backend("The revset has fewer than …"))` for all three changes
- `broken_templates::a_fault_in_the_search_is_not_blamed_on_a_broken_immutable_heads` -- `exactly(none(), 1): JjLibError(…)` instead of `ResolutionError`
- `broken_templates::the_fault_names_the_setting_and_its_faulty_part`, the row with one character -- without the `is_caret` arm of `cut`: `faulty: "x ++ \"y\""` instead of `"x"`
- the same test, the row that crosses lines -- without the cut at the line break: `faulty: "\"a\" ++\n\"b\", \"c\")"` instead of `"\"a\" ++"`
- `snapshot_precondition::a_working_copy_at_an_unreadable_operation_is_a_backend_error` -- with the last arm of `handle_stale_working_copy` taken back: `Precondition(StaleWorkingCopy { cause: OperationNotFound, … })`

Real worker, `packages/zanshin_core/test/worker/error_reports_test.dart`:
- `a_file_that_is_no_toml_is_named_without_a_setting` -- `Expected: (null, …/config.toml, ConfigScope.repo, null)`, `Actual: (, …)`
- `a_broken_immutable_heads_names_the_alias_to_repair` (Rust change taken back) -- `Expected: jj.config_error`, `Actual: jj.revset_resolution_error`
- `a_search_that_cannot_be_evaluated_is_a_revset_error` (Rust change taken back) -- `Expected: jj.revset_resolution_error`, `Actual: jj.jj_lib_error`

App, `app/test/features/graph/`:
- `graph_error_card_test.dart`: "a broken user file …", "a broken repo file …", "a broken file Zanshin does not edit …" -- `Found 0 widgets with text containing A jj config file is broken` (the first two stopped at the missing title)
- `graph_error_real_worker_test.dart`: "an open project's file that is no TOML any more …" -- the same missing title
- `graph_error_real_worker_test.dart` (Rust change taken back): "an immutable_heads() that fails on evaluation is the card's …" -- `Found 0 widgets with text containing jj can't use the setting revset-aliases.immutable_heads()`; "with a sound immutable_heads(), a search that fails on evaluation is the field's too" -- the search field never got the error

From the review:
- `broken_templates::an_immutable_heads_that_fails_on_evaluation_is_named_at_the_git_imports_too`, the row "second head" -- `Precondition(Backend("The revset has more than the expected 1 revisions"))`
- `broken_templates::a_damaged_commit_is_not_blamed_on_immutable_heads`, with the backend arm of `failure_of` taken back -- `Err(Config(Load { reason: "Unexpected error from commit backend", … fault: Some(ConfigFault { setting: Some("revset-aliases.immutable_heads()") …`
- `graph_error_card_test.dart`: "a broken user file …" and "a broken repo file …", before the message lost its last line break -- `Found 0 widgets with text "Configuration cannot be parsed as TOML document …`
- `graph_error_card_test.dart`: "jj's own log revset that fails on evaluation gets the card …", with the condition in `_fail` taken back -- `Found 0 widgets with text containing The revset has fewer than …`
- The fault checks added to the unit test in `config.rs` and the stricter path check in `graph_error_real_worker_test.dart` change no behaviour and were not seen red.

`broken_templates::the_graph_loads_with_a_trunk_that_does_not_resolve` and `revset::tests::a_backend_failure_on_evaluation_is_no_revset_error` are no witnesses: they hold behaviour that did not change.

## Auto Run Result

Status: built

**Summary.** The graph's error card now leads to the repair for the three remaining config faults. A config file that is not valid TOML has a title and a sentence of its own and "Open config file". A missing name below `immutable_heads()` is named by the alias whose text holds it. An `immutable_heads()` that fails on evaluation is named by the outermost alias the user set. A search that fails on evaluation shows its error in the search field.

**Not reproduced, so not fixed.** With only `trunk()` set to a name that does not resolve (criterion 3), the graph does not fail: like the CLI, Zanshin warns and goes on with `root()`. `broken_templates::the_graph_loads_with_a_trunk_that_does_not_resolve` holds this. A `trunk()` that fails on evaluation does reproduce and is named.

**Files changed**
- `crates/zanshin-jj/src/alias_trace.rs` (new): finds the alias at fault after the parse
- `crates/zanshin-jj/src/graph.rs`, `snapshot.rs`, `mutate.rs`, `revset.rs`, `topology.rs`, `repo.rs`: use it in the graph's load and in the snapshot before a verb
- `crates/zanshin-jj/src/convert.rs`, `creation.rs`, `workspace_add.rs`, `lib.rs`: the new field of `FinishCtx` and the module
- `crates/zanshin-jj/src/config.rs`, `config_fault.rs`: a fault may name a file alone
- `crates/zanshin-ffi/src/envelope.rs`, `graph.rs`, `schemas/envelope.fbs`, the generated files, `docs/ffi-abi.md`, `docs/rust-error-codes.md`: the same on the wire and in the docs
- `packages/zanshin_core/lib/src/ffi/config_fault.dart`, `worker_response.dart`: `setting` may be null
- `app/lib/src/features/graph/graph_error_card.dart`, `graph_view.dart`, `graph_view_model.dart`, `app/lib/l10n/`: the card of a broken file; a `revsets.log` that fails on evaluation keeps the card
- `app/widgetbook/folders/graph.dart` and the design system's card, manifest and readme: the new card; publishing is Ralph's
- Tests in `crates/zanshin-jj/tests/it/`, `packages/zanshin_core/test/worker/` and `app/test/features/graph/`

**Review.** 32 findings from four lenses. Patched: 8 entries (3 medium, 5 low; 12 findings). Deferred: 2 findings, in the frontmatter's `deferred` list with two more results of this run. Rejected: 18 findings, each with its reason in the Review Triage Log.

**Follow-up review:** not recommended. Three medium entries were patched, but each has a test that was seen failing without its patch, so no specific unverified risk is left to name.

**Verification.** All targeted checks of the gate rule pass; see Verification for each outcome. The full gate and the coverage were not run, as the gate rule says.

**Residual risks**
- The catalogue was not started, and the design system's card page was not seen rendered.
- The coverage of `alias_trace.rs` is first measured by the loop's final gate.
- Inside `at_operation(op, x)` an alias that fails only at `op` is not found; the text that calls `at_operation` is named.
