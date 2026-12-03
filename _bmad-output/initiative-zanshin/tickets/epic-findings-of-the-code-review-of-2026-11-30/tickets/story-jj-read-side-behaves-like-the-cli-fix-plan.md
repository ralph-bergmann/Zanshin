---
title: 'jj read side behaves like the CLI'
type: bugfix
ticket: '1'
created: '2026-12-03'
status: built
baseline_revision: '13ae53375e7c03c28da0c02e934b705430eccef3'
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
warnings: [oversized]
deferred:
  - summary: >-
      The revset parse context takes `current_time` from the clock and always ignores the `git` remote, where the CLI takes `debug.commit-timestamp` (`JJ_TIMESTAMP`) when set and ignores `git` only for a Git backend.
    evidence: |-
      `frontend/src/workspace_env.rs:133,245-257` @ v0.47.1 builds `current_time` from `settings.commit_timestamp()` when set and `default_ignored_remote` from `default_ignored_remote_name(store)`; `RevsetConfig::parse_context` (`crates/zanshin-jj/src/revset.rs`) uses `jiff::Zoned::now()` and `Some("git")`, as both hand-built contexts did before this story. Date revsets (`author_date(after:"…")`) under a pinned commit timestamp, and a non-Git backend, can differ from the CLI. Pre-existing; found by the review's edge-case lens. A CLI-parity fix (decided, C3) for a later story, with an oracle scenario that sets `debug.commit-timestamp`.
    location: >-
      crates/zanshin-jj/src/revset.rs (RevsetConfig::parse_context)
    severity: low
    resolved: >-
      2026-12-03 — fixed (plan-14-1-closing-run, commit 9206d289): the parse context's "now" follows debug.commit-timestamp like the CLI; the `git`-remote half rejected: not observable, a non-Git repo holds no remote refs.
---

<intent-contract>

## Intent

**Problem:** Five places in `zanshin-jj` keep their own copy of something the jj CLI (v0.47.1) builds once, and the copies drifted (code review 2026-11-30, §2.4): J1 `immutable_heads_expression` lacks `| root()`, so `git push` with `immutable_heads() = none()` on a remote without known refs refuses the root commit; J2 revset parsing passes an empty `FilesetAliasesMap`, so `files(SRC)` ignores `[fileset-aliases]`; J8 `working_copy_status` reads copy records from the first parent of `@` only; J9 Zanshin's builtin config layer sets `revsets.log` to the expanded expression, hiding the CLI's `builtin_log()`; J4 `diff_lines` honours `diff.color-words.max-inline-alternation`, so at `-w`/`-b` with `0` an unchanged line comes back with only its left number.

**Approach:** Reproduce each finding with a witness seen red first (an oracle scenario where the oracle can see it, else a `zanshin-jj` integration test on a real repo), then fix it at the shared place: union `root()` into the heads expression; put the fileset aliases into `RevsetConfig` and build every `RevsetParseContext` through one function; collect copy records from every parent; drop `revsets.log` from the builtin layer (and move `DEFAULT_LOG_REVSET` / Dart `defaultLogRevset` to `builtin_log()`); read `diff_lines` with no inline-alternation limit.

## Boundaries & Constraints

**Always:**
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.
- Reproduce each finding first (epic C1). A finding that does not reproduce gets no fix and is recorded with its reason in `## Auto Run Result`; a defect or result for later goes into frontmatter `deferred:` (map with `summary`, `evidence`).
- CLI parity is decided (C3): match the CLI at v0.47.1, read with `git -C ../jj show v0.47.1:<path>`.
- Under jj's default config the immutable set, the graph and the log revset's commits stay what they are today.
- `revsets.short-prefixes` keeps falling back to the log revset only when ABSENT.
- Edit with Edit/Write only; code comments name no story/epic ids.

**Never:**
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.
- Not the write verbs (14.2: J3, J5, J6, J7); not splitting `config.rs` / `repo.rs` (14.11); no change to template parsing behaviour (it already reads `[fileset-aliases]`).
- No new crate dependency; no FFI or schema change.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| J1 push | BASE + bare remote, repo config `revset-aliases.'immutable_heads()' = none()`, `push -b b-mark` | push goes through on both sides (today Zanshin refuses: root "has no description") | — |
| J1 default | default config | immutable set `::(trunk() \| tags() \| … \| root())` unchanged | — |
| J2 read | `fileset-aliases.SRC = 'glob:src/**'`, C changes `src/a.rs`, revset `files(SRC)` | Zanshin's `eval_revset` returns C, as `jj log -r 'files(SRC)'` | — |
| J2 broken table | `fileset-aliases = 1` | revset parse refuses `Config error` (the CLI loads the table at start-up for every command) | ConfigError::Load |
| J8 merge `@` | `@` = merge(C, P2), P2 holds `d/x.txt`, `@` deletes `d/` and adds `y.txt` (same bytes) | status lists `R {d/x.txt => y.txt}`, as `jj status` | — |
| J9 alias | repo config redefines `builtin_log()` = `b-mark`, `revsets.log` unset | `log_defaults().log == "builtin_log()"`; it evaluates to B only, as `jj log` | — |
| J9 default | no config | `log_defaults().log == "builtin_log()"`, short-prefixes fall back to it, same commits as before | — |
| J4 | repo config `diff.color-words.max-inline-alternation = 0`, `-w`, `a\n  b\nc\nd` → `a\nb\nc\nD` | every returned line has both numbers (2 ↔ 2) | — |

</intent-contract>

## Code Map

- `crates/zanshin-jj/src/revset.rs` -- `RevsetConfig` (`:388`, holds `aliases_map`, `user_email`), `revset_config` (`:414`), `parse_revset_in` (`:594`, builds `RevsetParseContext` with an empty `FilesetAliasesMap` at `:602`/`:655`), `build_aliases_map` (`:1070`, generic; `fileset-aliases` already loaded through it in `template.rs`, `snapshot.rs`, `wc_ops.rs`, `fix.rs`), `immutable_expression` (`:1140`), `immutable_heads_expression` (`:1187`, doc `:1176-1186` wrong: it is the CLI's only once it unions `root()`), `DEFAULT_LOG_REVSET` (`:39`). CLI references @ v0.47.1: `frontend/src/revset_util.rs:47-59` (`parse_immutable_heads_expression` unions root), `cli/src/commands/git/push.rs:812-879` (push's commit checks use `immutable_heads_expression()` = heads ∪ root).
- `crates/zanshin-jj/src/push.rs:1660-1671` -- the one production caller of `immutable_heads_expression` besides `immutable_expression`; its commit checks range from `known ∪ immutable_heads`.
- `crates/zanshin-jj/src/template.rs:144-245` -- `Env` (owns its own `fileset_aliases`), `Templates::load`, `parse_commit` builds the second `RevsetParseContext` (`:233`). After the change `Env` reads the aliases from `env.revset`.
- `crates/zanshin-jj/src/status.rs:97-183` -- `working_copy_status`; copy records from `wc_commit.parent_ids().first()` only (`:116-146`). CLI: `cli/src/commands/status.rs:97-103` @ v0.47.1 adds records of every parent. `parent_change_id` stays the first parent's.
- `crates/zanshin-jj/src/config.rs:183-216` -- `BUILTIN_CONFIG_TOML` `[revsets] log = …` (drop it; jj-cli's `cli/src/config/revsets.toml` layer, already in `CLI_DEFAULTS` below it, supplies `log = "builtin_log()"` and the `builtin_log()` alias) and its doc (`:183-184`); `log_defaults` (`:1591`); unit tests `every_jj_cli_default_layer_sits_below_the_builtin_layer` (`:2794`, finds the builtin layer by its `revsets.log` value — needs another key) and `short_prefixes_falls_back_to_the_log_revset_only_when_absent` (`:2850`).
- `crates/zanshin-jj/src/hunks.rs` -- `diff` (`:383`), `DiffReader::new` (`:640`, reads `config::diff_color_words`), `diff_lines` (`:505`, calls `diff` with unlimited context), `Walk::diff_lines` (`:1286`, `can_inline`). Also `DiffReader::new` at `:368`.
- `crates/zanshin-jj/tests/it/diff.rs:1214-1250` -- `diff_lines_ignoring_whitespace_return_whitespace_only_pairs`: model for the J4 witness (add `.jj/repo/config.toml` as other `write_repo_config` helpers do, e.g. `tests/it/commit_views.rs:74`).
- `crates/zanshin-jj/tests/it/status.rs` -- home of a `zanshin-jj` J8 test if wanted besides the oracle scenario.
- `crates/zanshin-parity/tests/oracle/` -- `git_scenarios.rs` `push(...)` helper (`:468`), `REMOTE` (`:385`), push scenarios (`:489-972`); `scenarios.rs` `BASE` (`:46`), `Scenario`/`simple` (`:79-122`), `cli_stdout` (`:5671`), value scenarios (`cli_value: Some(...)`, e.g. `:3346`), `scenarios()` (`:894`, chains the per-area lists at `:3190`); `main.rs` `parity!` list (`id => Done|NoOp|Refused`) and the count in `every_scenario_has_a_test` (`:611`, 514); `driver.rs` `Step` (`Write`, `RemoveDir`, `Jj`, `Git`).
- `packages/zanshin_core/lib/src/ffi/graph_topology_view.dart:35-58` -- Dart `defaultLogRevset` mirrors `DEFAULT_LOG_REVSET`; `packages/zanshin_core/test/worker/log_defaults_test.dart:55` asserts the real worker's `log` equals it.
- Literal pins of the old log string to update with J9: `crates/zanshin-jj/tests/it/api_stability.rs:540`, `crates/zanshin-jj/tests/it/graph.rs:1099-1127` (doc + message), `crates/zanshin-jj/README.md:130`, `crates/zanshin-jj/src/repo.rs:1211,1455` (docs). `app/lib/src/features/graph/graph_search_field.dart:54-558` already expects `builtin_log()` — no app change.

## Tasks & Acceptance

**Execution:**
- [x] `crates/zanshin-parity/tests/oracle/git_scenarios.rs`, `main.rs` -- J1 witness: push scenario `push_immutable_heads_none` (REMOTE + `config set --repo "revset-aliases.'immutable_heads()'" "none()"`, `push -b b-mark`), expected `Done`; seen red before the fix.
- [x] `crates/zanshin-jj/src/revset.rs` -- J1: `immutable_heads_expression` returns `heads.union(root())`; `immutable_expression` only adds `.ancestors()`; correct both doc comments (cite `frontend/src/revset_util.rs:47-59` @ v0.47.1).
- [x] `crates/zanshin-parity/tests/oracle/scenarios.rs`, `main.rs` -- J2 witness: value scenario `eval_revset_fileset_alias` (setup: `Write src/a.rs`, `new -m D` so C holds it, `config set --repo fileset-aliases.SRC 'glob:src/**'`; Zanshin `eval_revset("files(SRC)")` → the description first lines; CLI `log --no-graph -r 'files(SRC)' -T 'description.first_line() ++ "\n"'`; compare as `value`). Add a guard (passes before and after) that a template using the alias renders the same on both sides, e.g. a push `-c @` scenario with `templates.git_push_bookmark` using `self.contained_in("files(SRC)")`.
- [x] `crates/zanshin-jj/src/revset.rs`, `template.rs` -- J2: `RevsetConfig` owns the `FilesetAliasesMap` (loaded in `revset_config` through `build_aliases_map(config, "fileset-aliases")`, warnings recorded under `Load::FilesetAliases`); one function (e.g. `RevsetConfig::parse_context(locals, extensions, workspace_ctx)`) builds the `RevsetParseContext` for `parse_revset_in` and `Templates::parse_commit`; `Env` drops its own `fileset_aliases`.
- [x] `crates/zanshin-parity/tests/oracle/scenarios.rs`, `main.rs` -- J8 witness: value scenario `status_merge_copy_from_second_parent` (setup on BASE: `new root() -m P2`, `Write d/x.txt`, `new <C> <P2> -m M` (by revset, e.g. `subject(exact:"C")`), `RemoveDir d`, `Write y.txt` with the same bytes; Zanshin `repo.status()` rendered as `jj status`'s summary lines (`A/M/D <path>`, `R {from => to}`, `C {from => to}`), CLI `status` stdout filtered to those lines). Optionally a `zanshin-jj` test in `tests/it/status.rs`.
- [x] `crates/zanshin-jj/src/status.rs` -- J8: add the copy records of every parent of `@` (root fallback kept); replace the "first parent only" WHY comment.
- [x] `crates/zanshin-parity/tests/oracle/scenarios.rs`, `main.rs` -- J9 witness: value scenario `log_default_builtin_log_alias` (setup `config set --repo "revset-aliases.'builtin_log()'" b-mark`; Zanshin reads `log_defaults().log` and evaluates it with `eval_revset` → description first lines; CLI `log --no-graph -T 'description.first_line() ++ "\n"'`).
- [x] `crates/zanshin-jj/src/config.rs`, `revset.rs`, `graph_topology_view.dart` + the literal pins listed in the Code Map -- J9: drop `log` from `BUILTIN_CONFIG_TOML` and fix its doc; `DEFAULT_LOG_REVSET` and Dart `defaultLogRevset` become `"builtin_log()"` with docs that say so; update the unit tests to find the builtin layer by another feature and expect `builtin_log()`.
- [x] `crates/zanshin-jj/tests/it/diff.rs` -- J4 witness: `diff_lines_without_an_inline_limit_keep_both_numbers` (repo config `[diff.color-words] max-inline-alternation = 0`, `-w`), asserts every line's `(left, right)` pair; seen red first.
- [x] `crates/zanshin-jj/src/hunks.rs` -- J4: `diff_lines` reads through `diff` with the inline limit off (still reading and validating the configured value, so a malformed key refuses as `diff` does); `diff` keeps its behaviour.
- [x] this plan -- `## Verification` → "Witnesses" lists each witness and its red line; record every check run.

**Acceptance Criteria:**
- Given a repo with `immutable_heads() = none()`, a remote with no known refs and `b-mark` on a described change, when Zanshin pushes `b-mark`, then the push goes through as `jj git push` does; and with the default config every existing immutability test and oracle scenario still passes.
- Given `fileset-aliases.SRC = 'glob:src/**'` and a commit changing `src/a.rs`, when `files(SRC)` is evaluated, then that commit is returned as `jj log -r 'files(SRC)'` does; a template using the alias renders as before.
- Given a merge `@` whose file is renamed relative to its second parent, when the working-copy status is read, then the entry is a rename with its source, as `jj status` shows.
- Given a user config redefining `builtin_log()` with `revsets.log` unset, when the log defaults are read and evaluated, then `log` is `builtin_log()` and yields the user's alias's commits as `jj log`; with no user config the graph shows the same commits as before and short prefixes fall back to `builtin_log()`.
- Given `max-inline-alternation = 0` and a `-w` read whose unchanged block holds a whitespace-only pair, when `diff_lines` reads it, then each line carries both its left and right number.

## Implementation Notes

- All five findings reproduced (each witness red before its fix); none was dropped.
- J2: `revset_config` loads `[fileset-aliases]` before `[revset-aliases]`, the CLI's start-up order, so `CommandEnv::load` (`snapshot.rs`) no longer loads the table itself; `Templates`' `Env` reads it from `RevsetConfig`. `RevsetConfig::parse_context` builds the one `RevsetParseContext`.
- J8: copy records come from every parent of `@`; `parent_change_id` stays the first parent's; the root fallback stays.
- J9: `every_builtin_key_repeats_jj_clis_default` lost its `revsets.log` exception (now dead); the builtin layer is found by its own TOML in `every_jj_cli_default_layer_sits_below_the_builtin_layer`.
- J4: `diff` keeps its behaviour; a private `read_diff` takes an `inline_limit` flag that `diff_lines` turns off after the reader has read and validated the configured value.
- Oracle driver: `Step::Write` now creates the file's directories (`src/a.rs`, `d/x.txt`).

## Plan Change Log

## Review Triage Log

### 2026-12-03 — Review pass
- verdicts: 23 findings — high 0, medium 0, low 14, false 9, maybe-false 0
- findings:
  - `[false]` `[reject]` (intent) J1 scenario pushes the existing `b-mark`, not a bookmark on a new change — `b-mark`'s change is new to a remote with no known refs, which is the condition the requirement names; the commit checks run over `::b-mark` either way.
  - `[false]` `[reject]` (intent) J2 witnesses use `eval_revset` / `resolve_revset`, not the graph — `walk_graph` / `graph_topology` parse through the same `parse_revset_in` → `RevsetConfig::parse_context`, the one place the fix changed.
  - `[false]` `[reject]` (intent) a non-table `fileset-aliases` now refuses every revset parse — the CLI loads the table in `WorkspaceCommandEnvironment::new` for every workspace command (`cli/src/cli_util.rs:992` @ v0.47.1); it is the plan's matrix row "J2 broken table".
  - `[false]` `[reject]` (intent) the template path now records fileset-alias warnings before revset-alias warnings — that is the CLI's order (`cli_util.rs:992-993`); `tests/it/warnings.rs:205-237` pins it.
  - `[low]` `[reject]` (intent) J8 covers only the rename case, not a copy — the copy and rename cases share the code path changed (records from every parent); adding a scenario is more than a direct correction for a case users would rarely meet differently.
  - `[low]` `[reject]` (intent) the short-prefix fallback is not evaluated against a user's `builtin_log()` — the fallback is the same `builtin_log()` text the log scenario evaluates through the same parser; a second scenario adds nothing a regression would not already break.
  - `[false]` `[reject]` (intent) the default-config clause has no new witness — the existing graph, graph_topology, config and log_defaults suites run the default log revset, now `builtin_log()`, and passed (1614 + 25 + 468).
  - `[false]` `[reject]` (intent) the public `DEFAULT_LOG_REVSET` / Dart `defaultLogRevset` changed beyond scope — they are documented as "the jj CLI's default `revsets.log`", which at v0.47.1 is `builtin_log()`; `log_defaults_test.dart:55` asserts the worker's value equals the Dart constant, so they must move together.
  - `[false]` `[reject]` (intent) J4's witness is not an oracle scenario — per-line left/right numbers of `diff_lines` are not CLI output; the oracle cannot see the case (C3 "where the oracle can see it").
  - `[low]` `[patch]` (verification-gap) `diff_lines_are_the_context_lines_of_an_unlimited_diff` doc overclaims after J4 — doc qualified.
  - `[low]` `[reject]` (verification-gap) `graph_search_field.dart:53` cites `revsets.toml @ v0.46.0` — outside the diff, pre-existing, and `builtin_log()` is still the default there; cosmetic.
  - `[low]` `[patch]` (blind) `revset_config` doc cites `workspace_env.rs` for the load order — now cites `cli/src/cli_util.rs:992-993` @ v0.47.1.
  - `[low]` `[patch]` (blind) `BUILTIN_CONFIG_TOML` doc calls its `[revset-aliases]` table verbatim, but it lacks `builtin_log()` — doc says the table leaves `builtin_log()` to `CLI_DEFAULTS`.
  - `[low]` `[reject]` (blind) `wc_ops.rs:216` and `fix.rs:350` still build the fileset alias map themselves — they parse filesets (auto-track, fix patterns), not revsets, and have no `RevsetConfig` at hand; the ticket asks for one `RevsetParseContext` builder, which exists. Sharing them is a refactor, not a direct correction.
  - `[low]` `[patch]` (blind) `parse_revset_with` doc omits the fileset aliases — added.
  - `[false]` `[reject]` (blind) the new fileset-alias warning path on revset reads has no test — `tests/it/warnings.rs:205-237` checks the fileset-alias warning, its order and record-once on the status and `walk_graph` paths (verification-gap lens).
  - `[false]` `[reject]` (blind) three changes are pinned only by the parity oracle — the witness rule asks for the oracle for what jj reads or writes; the oracle runs in the gate.
  - `[low]` `[patch]` (blind) `log_defaults().log` now shows `builtin_log()` and the Dart doc is clumsy — the value is the CLI's and the app's search field already treats `builtin_log()` as the default; the Dart doc was rewritten.
  - `[low]` `[patch]` (blind) `read_diff(..., bool)` and the public `Repo::diff_lines` doc does not say the inline limit is ignored — `Repo::diff_lines` doc now says so; the boolean stays (private, two call sites, documented).
  - `[low]` `[patch]` (blind) `tests/it/graph.rs` doc comment line past 100 columns — reflowed.
  - `[low]` `[reject]` (blind) `a_fileset_alias_expands_inside_a_revset` uses `all()` as the alias body — the oracle scenario `eval_revset_fileset_alias` checks a subset alias (`glob:src/**`) against the CLI.
  - `[low]` `[patch]` (edge-case) `RevsetConfig::parse_context` doc claims it is built as the CLI's `revset_parse_context`, which takes `current_time` from `debug.commit-timestamp` and sets the ignored remote only for a git backend — doc no longer claims equality; the pre-existing behaviour difference is deferred.
  - `[low]` `[patch]` (edge-case) start-up order cited in the wrong file — same fix as the blind lens's citation finding.

## Design Notes

- J2 consolidation: two hand-built `RevsetParseContext`s exist (`revset.rs`, `template.rs`); the ticket asks for one builder. Put it on `RevsetConfig` since it already owns the alias map and email; the template's `Env` keeps `revset: RevsetConfig` and its `extensions`/`path_converter`.
- J4: prefer a flag into `DiffReader::new` (or a private sibling of `diff`) that clears `max_inline_alternation` after reading it, over adding a config layer — a layer would hide a malformed user value that `jj diff` refuses.
- J9: after dropping the key, `config get revsets.log` and `config list --include-defaults` show `builtin_log()`, as the CLI; the app's search field already treats `builtin_log()` as the default.

## Verification

**Commands:**
- `cargo test -p zanshin-parity --test oracle` -- expected: all pass, incl. the new scenarios (each seen red before its fix; run single scenarios by name while iterating).
- `cargo test -p zanshin-jj --test it` and `cargo test -p zanshin-jj --lib` -- expected: pass.
- `cargo test -p zanshin-ffi --test it log_defaults_ffi:: graph_ffi::` -- expected: pass (they read `DEFAULT_LOG_REVSET` / log defaults).
- `cargo clippy -p zanshin-jj -p zanshin-parity -p zanshin-ffi --all-targets -- -D warnings`; `cargo fmt --all --check` -- expected: clean.
- `cd packages/zanshin_core && dart test test/worker/log_defaults_test.dart` (then the package suite), `cargo make --allow-private test-core-analyze`, `dart format --set-exit-if-changed packages/zanshin_core` -- expected: pass/clean.

**Witnesses** (each run red before its fix, green after):
- J1 `push_immutable_heads_none` (oracle) -- red: `UNEXPECTED outcome zanshin: refused / cli: ok` (Zanshin refused the root commit; nothing reached `remote.git`).
- J2 `eval_revset_fileset_alias` (oracle) -- red: `UNEXPECTED value zanshin: "" / cli: C`.
- J2 `revset::a_fileset_alias_expands_inside_a_revset` (zanshin-jj) -- red: `left: [] right: [<the three changes>]`.
- J2 `revset::a_non_table_fileset_aliases_key_is_a_config_error` (zanshin-jj) -- red: `a non-table fileset-aliases must yield RevsetError::Config, got: Ok([...])`.
- J2 guard `push_change_template_fileset_alias` (oracle) -- passed before and after (templates already read `[fileset-aliases]`; it holds that they still do through `RevsetConfig`).
- J8 `status_merge_copy_from_second_parent` (oracle) -- red: `UNEXPECTED value zanshin: D d/x.txt, A y.txt / cli: R {d/x.txt => y.txt}`.
- J9 `log_default_builtin_log_alias` (oracle) -- red: `UNEXPECTED value zanshin: C, B, A, (root) / cli: B`.
- J4 `diff::diff_lines_without_an_inline_limit_keep_both_numbers` (zanshin-jj) -- red: `left: [(Some(1), None), (Some(2), None), (Some(3), None)]`.

**Checks run (2026-12-03):**
- `cargo test -p zanshin-jj --lib` -- 468 passed.
- `cargo test -p zanshin-jj --test it` -- 1614 passed, 1 ignored (pre-existing).
- `cargo test -p zanshin-parity --test oracle` -- 598 passed (the five new scenarios included; `every_scenario_has_a_test` at 519).
- `cargo test -p zanshin-ffi --test it -- log_defaults_ffi:: graph_ffi::` -- 25 passed; `cargo test -p zanshin-ffi --lib log_defaults` -- 3 passed.
- `cargo clippy -p zanshin-jj -p zanshin-parity -p zanshin-ffi --all-targets -- -D warnings` -- clean; `cargo fmt --all --check` -- clean.
- `cargo make --allow-private test-core` (the whole `packages/zanshin_core` suite with the pinned test environment) -- 1235 passed. A bare `dart test` there fails 15 worker tests on the unpinned environment (`XDG_CONFIG_HOME is not pinned — run via cargo make`), not on this change.
- `dart test test/worker/log_defaults_test.dart` (zanshin_core, real worker) -- passed; `cargo make --allow-private test-core-analyze` -- 0 findings; `dart format --set-exit-if-changed packages/zanshin_core` -- clean.

**Checks re-run by the orchestrator (2026-12-03, after the review's doc patches):**
- `cargo fmt --all --check`, `cargo clippy -p zanshin-jj -p zanshin-parity -p zanshin-ffi --all-targets -- -D warnings` -- clean.
- `cargo test -p zanshin-jj --lib` -- 468 passed; `cargo test -p zanshin-jj --test it` -- 1614 passed, 1 ignored; `cargo test -p zanshin-ffi --test it -- log_defaults_ffi:: graph_ffi::` -- 25 passed (before the doc-only patches).
- `dart format --set-exit-if-changed` on `graph_topology_view.dart` -- clean; `cargo make --allow-private test-core-analyze` -- 0 findings.
- `cargo test -p zanshin-parity --test oracle` on the final tree -- 598 passed (376 s).

## Auto Run Result

Status: built

**Summary.** All five findings of R1 reproduced and are fixed in `zanshin-jj`, each with a witness seen failing before its fix:
- J1: `immutable_heads_expression` unions `root()`, as the CLI's `parse_immutable_heads_expression`; `immutable_expression` only adds `.ancestors()` (same set). A push with `immutable_heads() = none()` to a remote without known refs now goes through.
- J2: `RevsetConfig` owns the `[fileset-aliases]` map (loaded before `[revset-aliases]`, the CLI's start-up order); `RevsetConfig::parse_context` builds the one `RevsetParseContext` for revsets and templates. `files(SRC)` now expands the alias; a non-table `fileset-aliases` refuses the parse, as every CLI command does.
- J8: `working_copy_status` adds the copy records of every parent of `@`.
- J9: the builtin layer no longer sets `revsets.log`; jj-cli's `builtin_log()` applies. `DEFAULT_LOG_REVSET` and Dart `defaultLogRevset` are `builtin_log()`.
- J4: `diff_lines` reads with no inline-alternation limit (the configured value is still read and validated).

**Files changed.**
- `crates/zanshin-jj/src/revset.rs` -- J1 root union; J2 fileset aliases in `RevsetConfig`, `parse_context`; `DEFAULT_LOG_REVSET`.
- `crates/zanshin-jj/src/template.rs`, `snapshot.rs` -- J2: the template context and `CommandEnv` take the aliases from `RevsetConfig`.
- `crates/zanshin-jj/src/status.rs` -- J8.
- `crates/zanshin-jj/src/config.rs` -- J9 builtin layer and its unit tests.
- `crates/zanshin-jj/src/hunks.rs`, `repo.rs` -- J4 (`read_diff` with `inline_limit`; `Repo::diff_lines` doc).
- `crates/zanshin-jj/tests/it/{diff,revset,graph,api_stability}.rs` -- witnesses and updated pins of the old log string.
- `crates/zanshin-parity/tests/oracle/{scenarios,git_scenarios,main,driver}.rs` -- five scenarios (four witnesses, one template guard), count 519; `Step::Write` creates directories.
- `packages/zanshin_core/lib/src/ffi/graph_topology_view.dart` -- `defaultLogRevset`.
- `crates/zanshin-jj/README.md` -- the log default.

**Review.** 23 findings (thorough: blind, edge-case, verification-gap, intent-alignment): 0 high, 0 medium, 14 low, 9 false. Patched 9 low (all doc comments: citations, overclaims, a 100-column reflow). Deferred 1 (pre-existing: the parse context's `current_time` / ignored remote differ from the CLI under `debug.commit-timestamp` or a non-Git backend). Rejected 13: 9 false and 4 low (copy-case scenario, short-prefix evaluation against a user alias, `graph_search_field.dart`'s old citation, the `all()` alias body in one test, the two remaining fileset-alias loaders in `wc_ops.rs` / `fix.rs`), each with its reason in the Review Triage Log.

**Follow-up review recommendation:** false -- no `high` and no `medium` entry was patched (patched: 9 low).

**Verification.** See `## Verification` (Witnesses, checks run by the implementer, checks re-run by the orchestrator). The full gate was not run (gate rule of this run).

**Residual risks.**
- `Repo::log_defaults().log` and `jj config get revsets.log` now read `builtin_log()` instead of the expanded expression; the app's graph search field already treats `builtin_log()` as the default and now shows its plain-language detail instead of the expression.
- A malformed `[fileset-aliases]` table now refuses every revset read, matching the CLI.
