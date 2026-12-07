---
title: 'Story 14.52 closing run: an immutable_heads() that does not resolve is a config error of the graph, and a toast says a warning once'
type: bugfix
ticket: ''
created: '2026-12-07'
status: built
baseline_revision: '2ef1d524fb13fbce148de7ff45b9d54719dae6ec'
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
warnings: [multiple-goals, oversized]
deferred:
  - summary: >-
      When the name that does not resolve is in an alias that `immutable_heads()` calls, the error card names `immutable_heads()` and its file, or no setting at all.
    evidence: |-
      `config_fault::immutable_heads` looks only at the `immutable_heads()` entry, and jj-lib's resolution error has no alias chain to follow.
      With `immutable_heads() = 'release()'` and `release() = 'gone'`, the card leads to the file of `immutable_heads()`.
      With only `trunk()` or `builtin_immutable_heads()` set by the user, `immutable_heads()` is jj's default: no `ConfigFault`, so the card has no file and no button to open it.
      Found by reading the code, not by running it. The pre-verb snapshot has had the same limit since Story 14.52; the fix belongs in the function both use.
    location: >-
      crates/zanshin-jj/src/config_fault.rs (immutable_heads)
    severity: medium
    resolved: >-
      2026-12-07 — handed on (Ralph): Story 14.55.
---

<intent-contract>

## Intent

**Problem:** Story 14.52 deferred two items.
1. An `immutable_heads()` that parses but does not resolve shows as a revset error in the search field when the working copy is clean, and as the graph's error card when there is something to snapshot. The search is not at fault, and the field names neither the setting nor its file.
2. A toast can show the same jj warning several times: the reply carries the CLI's count, up to seven times one text.

**Approach:**
1. `LogParse::evaluate` reports a failure that comes from `immutable_heads()` as the config error the snapshot step already gives: same text, same `ConfigFault`. The graph's card then shows it in both cases.
2. The toast says each warning text once. The reply keeps the CLI's count.

## Boundaries & Constraints

**Always:**
- The revset error in the search field for a fault in the user's own search must not change. `missing` and `missing | mutable()` stay `jj.revset_resolution_error` even while `immutable_heads()` is broken, as `jj log -r` names `missing` first.
- With a clean and with a dirty working copy, the same broken alias gives the same `context` and the same `ConfigFault`.
- Change Story 14.52's code only as far as an item needs.
- Comments say why, in Plain Language, without story or item numbers.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**
- Drop or merge warnings in the reply, in Rust or in `zanshin_core`: their count is the CLI's. A deprecated method in `templates.op_summary` keeps warning on every verb, as the CLI prints it every time.
- Change `revset_search.rs` (the search field does not show a count's error), the operation changes panel, what `revsets.log` or `revsets.log-graph-prioritize` report for a missing name of their own, or the card and search field widgets.
- Edit files through Bash (sed, perl, python, heredocs, redirects): use Edit and Write. Do not commit, push, create a branch or edit git config: the workflow commits after the review. Do not run a check or a subagent in the background.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

User config `revset-aliases.'immutable_heads()' = 'nope'`, clean working copy, short prefixes `builtin_log()`:

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| 1a | Default log | `builtin_log()` (fails while the revset resolves) | card names `revset-aliases.immutable_heads()` and its file | `RevsetError::Config` with the fault |
| 1b | Search that does not use the alias | `all()` (fails at the immutable set) | as 1a | as 1a |
| 1c | Search through the alias | `mutable() \| missing` | as 1a | as 1a |
| 1d | Search by a real id prefix | the first digits of `@`'s change id (jj cannot load the short-prefixes set) | as 1a | as 1a |
| 1e | Alias names an id-shaped text | `'immutable_heads()' = 'abc'`, `builtin_log()` | as 1a | as 1a |
| 1f | Own fault | `missing`, `missing \| mutable()` | search field says `missing` | `RevsetError::ResolutionError`, symbol `missing` |
| 1g | Own fault, alias fine | `missing`, no broken alias | as today | as today |
| 2a | Verb with one text three times and another once | warnings A, A, B, A | "‹outcome› · A · B" | none |
| 2b | Verb without an outcome toast | warnings A, A | "A" | none |
| 2c | "Opened ‹name›" tooltip | warnings A, A | A once | none |

</intent-contract>

## Code Map

- `crates/zanshin-jj/src/graph.rs` -- `LogParse` (:179), `new` (:203, holds `config`), `evaluate` (:266). Both graph reads use it: `walk_graph` and `topology.rs` `graph_topology`. Three steps can fail through the alias: the log revset (:268), the prioritised set (:272), the immutable set (:274).
- `crates/zanshin-jj/src/op_support.rs` -- `resolve_immutable` (:87): the CLI's check without an id-prefix context; its `MutateError::Config { reason, hints }` is the text to reuse: "Invalid `revset-aliases.immutable_heads()`: " and then the `RevsetError`'s own `Display`.
- `crates/zanshin-jj/src/snapshot.rs` -- `CommandEnv::resolve_immutable` (:479): the precedent that adds `config_fault::immutable_heads(config).user_fault()`.
- `crates/zanshin-jj/src/revset.rs` -- `RevsetError` (:46), `RevsetErrorKind::Other` (jj-lib's kind when the short-prefixes set does not load), `resolve_for_evaluation` (:1038).
- `crates/zanshin-ffi/src/graph.rs` -- `map_topology_err` (:38) already sends `RevsetError::Config` as `jj.config_error` with its fault. Only the doc of `zanshin_graph_topology` (:466) changes; cbindgen and ffigen copy it, so `cargo make codegen` follows.
- `app/lib/src/features/graph/graph_view_model.dart` -- `_fail` (:1331): `jj.config_error` goes to the card. No change.
- `crates/zanshin-jj/tests/it/broken_templates.rs` -- `fx()`, own-process tests that set the user config; the new Rust test goes here.
- `app/test/features/graph/graph_error_real_worker_test.dart` -- the card on the real worker; `graph_search_field_test.dart` shows how to host the search field.
- `app/lib/src/features/shell/shell_toasts.dart` -- `toastWithWarnings` (:832), used by the graph's, the sync and the "Opened" toasts. `toastLines` needs no change.
- `app/lib/src/features/home/open_report_toast.dart` -- `_openReportTooltip` (:77) lists the same warnings again.
- `app/test/features/graph/graph_toasts_test.dart` -- :312 expects the repeated text today; `app/test/features/home/home_page_test.dart` -- :724 reads the tooltip.

## Tasks & Acceptance

**Execution:**
- [x] `crates/zanshin-jj/tests/it/broken_templates.rs` -- rows 1a–1f through `graph_topology`, one through `walk_graph`; compare 1a's reason and fault with the refusal of the same call on a changed file -- red first
- [x] `crates/zanshin-jj/src/graph.rs` -- keep the alias's `SettingText` in `LogParse`; in `evaluate`, turn a resolution error that comes from the alias into `RevsetError::Config`; update the `# Errors` docs here, in `topology.rs` and in `repo.rs` (`walk_graph`, `graph_topology`)
- [x] `app/test/features/graph/graph_error_real_worker_test.dart` -- a clean repository with the broken alias: the card names the setting and its file, the search field shows no error; typing `missing` then shows the field's error -- the defect as the user sees it
- [x] `docs/rust-error-codes.md`, `crates/zanshin-ffi/src/graph.rs` -- one sentence each at `jj.config_error`, then `cargo make codegen`
- [x] `app/test/features/graph/graph_toasts_test.dart`, `app/test/features/home/home_page_test.dart` -- rows 2a–2c; the :312 test uses two different warnings where it is about the separator -- red first
- [x] `app/lib/src/features/shell/shell_toasts.dart`, `app/lib/src/features/home/open_report_toast.dart` -- each warning text once, in the order of its first occurrence

**Acceptance Criteria:**
- WHEN the graph loads with a clean working copy and an `immutable_heads()` that does not resolve, the system shall show the error card with the setting's name and its file, and no error in the search field.
- WHILE `immutable_heads()` does not resolve, WHEN the user searches for a name that does not exist, the system shall show that name's error in the search field.
- WHEN a reply carries one warning text several times, the toast shall show it once.

## Implementation Notes

- **Narrower than the Design Notes.** `RevsetErrorKind::Other` is also jj-lib's kind for an unknown operation in `at_operation()`. The kind alone would blame the alias for a fault in the user's own search, which the contract forbids. `blame_immutable_heads` therefore loads the short-prefixes set again and compares the error's text.
- **"Typing `missing`" is not possible in the app.** The search field turns typed text into an author, file or description filter or a go-to, never into a raw revset. The widget test picks a `jj log` configuration whose rule is `missing` in the field's menu, which is how such a revset reaches jj.
- **Changed by the review:** the check compares the cause behind a failed short-prefixes load, not only that it failed, and the config error keeps the CLI's hint with similar names. The session applied the review's patches itself: the implementing subagent could only be resumed in the background, which this run forbids.
- **Known limit, from the text comparison the plan asks for:** a search for the very name the broken alias uses (`nope`) shows the card, because jj gives both the same error.

## Plan Change Log

## Review Triage Log

### 2026-12-07 — Review pass
- verdicts: 34 findings — high 0, medium 3, low 22, false 6, maybe-false 3
- findings (blind-hunter 16, edge-case-hunter 6, verification-gap 3, intent-alignment 9; the auditor's four process notes name no divergence):
  - `[low]` `[patch]` Blind: a short-prefixes set that fails for its own reason is blamed on a broken alias — real when both settings are broken. `blame_immutable_heads` now compares the cause behind the load error; test row added.
  - `[medium]` `[defer]` Blind: a fault in an alias that `immutable_heads()` calls names the wrong setting, or none — real: `config_fault::immutable_heads` looks at that one entry, and a resolution error has no alias chain to follow. The snapshot had this limit before, and the search field named no setting at all.
  - `[low]` `[patch]` Blind: "the error then names the setting and its file" is too strong — the fault is absent for jj's own defaults. The FFI doc now says "when the user set the alias"; bindings regenerated.
  - `[low]` `[patch]` Blind: the check depends on Zanshin's own "cannot resolve revset: " label — it now compares jj-lib's text alone.
  - `[low]` `[reject]` Blind: a store read failure can be reported as a config error — needs a broken store that fails the same way for the search and the alias. The CLI and the snapshot also report every failure to resolve the alias as this config error. A guard is not worth it.
  - `[low]` `[patch]` Blind: a search that fails with the alias's own text counts as the alias's error — the code comment now states the limit. The behaviour stays: the alias is broken too, the card names it, and jj-lib does not say which text a name comes from.
  - `[low]` `[patch]` Blind: the "Did you mean …?" hint is lost — real: the search field showed the first hint. The config error now keeps the error's hints; test added.
  - `[low]` `[patch]` Blind: the `prioritize` step has no test — row added for the alias's fault and for a missing name of its own.
  - `[low]` `[patch]` Blind: the alias `abc` can be a commit id prefix by chance — real, as commit ids differ per run. The test now uses 15 hex digits.
  - `[low]` `[reject]` Blind: no FFI test for the new result — `map_topology_err` has unit tests for `RevsetError::Config`, and the widget test runs the whole path on the real worker in the gate's pinned environment. A third test would repeat them.
  - `[low]` `[patch]` Blind: the docs of `jj.revset_resolution_error` contradict the code — corrected in `docs/rust-error-codes.md`, `docs/ffi-abi.md` and `repo.rs`.
  - `[low]` `[patch]` Blind: counts and lookups keep the old code and the docs do not say so — said in the same sentence of `docs/rust-error-codes.md`.
  - `[low]` `[patch]` Blind: the Dart doc of `graphTopology` does not list `jj.config_error` — added.
  - `[maybe-false]` `[reject]` Blind: the Projects window's notice can repeat a warning — not shown that a creation's reply repeats a text; a real conversion with repeated warnings would settle it. Low if true, older than this change, and the notice is not a toast.
  - `[low]` `[patch]` Blind: the tooltip's second set has no test — jj gives the linked-worktree warning once (`convert.rs`), so the set was not needed and is gone.
  - `[low]` `[reject]` Blind: "each text once" is written three times — two one-line set literals are left; a helper would be longer.
  - `[low]` `[patch]` Edge: a search for the alias's missing name becomes the config error — same entry as the blind finding on equal texts: limit stated, behaviour kept.
  - `[low]` `[patch]` Edge: a short-prefixes set with its own fault is blamed on the alias — same entry as the first row.
  - `[low]` `[reject]` Edge: with an id in `immutable_heads()`, a broken short-prefixes set shows in the search field for `all()` — older than this change, and the CLI's `immutable` keyword resolves with the id-prefix context too (`cli/src/commit_templater.rs:496-506` @ v0.48.0). The suggested fix would accept what the CLI refuses.
  - `[medium]` `[defer]` Edge: an alias in another file holds the missing name and the card opens the wrong file — same entry as the nested alias above.
  - `[low]` `[reject]` Edge, claim: an id-shaped name that does not exist shows the card, not that name's error — jj stops at the short-prefixes set before it looks the name up, so the field never showed that name's error either. Rare, and more than a direct correction.
  - `[medium]` `[defer]` Edge, claim: a user-set `builtin_immutable_heads()` gives an error without a `ConfigFault` — same entry as the nested alias above; the doc's claim is corrected.
  - `[low]` `[patch]` Verification gap: the `prioritize` step's attribution has no test — rows added, the first seen red with the mapping taken out.
  - `[maybe-false]` `[reject]` Verification gap, other: the Projects window's notice lists repeats — as above.
  - `[low]` `[patch]` Verification gap, other: the `jj.revset_resolution_error` row is out of date — as above.
  - `[low]` `[patch]` Intent 3.1: the same missing name in the search and in the alias leaves the field — as above: limit stated, behaviour kept.
  - `[false]` `[reject]` Intent 3.2: a search for `missing` shows the field's error on a clean tree and the card on a dirty one — wanted: the boundary keeps the search's own error, and the snapshot refuses before any search is read.
  - `[false]` `[reject]` Intent 3.3: some variants are tested in Rust only — the widget test covers both outcomes the user sees; the Rust rows differ only in the failing step.
  - `[false]` `[reject]` Intent 3.4: the test picks a configuration instead of typing — typed text never reaches jj as a raw revset, so the menu is the control to use.
  - `[false]` `[reject]` Intent 3.5: the toast tests use made-up repeats — the defect is in how the toast draws a list, and the tests read the toast. The repeats stand for the reply the item describes: the same text several times.
  - `[false]` `[reject]` Intent 3.6: refused verbs do not show warnings — correct and unchanged; nothing repeats there.
  - `[maybe-false]` `[reject]` Intent 3.7: the Projects notice and the operation changes panel list every warning — as above; neither is a toast.
  - `[low]` `[reject]` Intent 3.8: sync and stale-recovery toasts have no test of their own — they call the same tested function without a branch of their own.
  - `[false]` `[reject]` Intent 3.9: `toastWithWarnings` is in `shell_toasts.dart` — only the item's location was out of date.

## Design Notes

**Whose fault is it?** Only on an error path, resolve the immutable set the CLI's way (`resolve_immutable`). If it resolves, the error stays. If it does not, the alias is to blame when the error is the alias's own (same `Display` text), or when jj could not load the short-prefixes set (`RevsetErrorKind::Other`): that set uses the alias by default, and the user's id is fine. Any other error is the caller's. A valid graph pays nothing.

Resolving the immutable set first would be shorter, but a misspelled search would then show the card instead of its own error.

The stock CLI at v0.48.0 refuses `jj log` for every row: ``Revision `nope` doesn't exist`` for 1a and 1c, "Failed to parse template … Failed to evaluate revset" for `-r @` and 1b, ``Revision `missing` doesn't exist`` for 1f. So the refusal itself stays.

## Verification

**Commands:**
- `cargo test -p zanshin-jj` -- expected: green
- `cargo test -p zanshin-ffi --test it graph` -- expected: green
- `cargo test -p zanshin-parity --test oracle` -- expected: green
- `cargo clippy -p zanshin-jj -p zanshin-ffi --all-targets -- -D warnings`, `cargo fmt --all --check` -- expected: clean
- `flutter test` in `app/` -- expected: green
- `cargo make --allow-private test-dart-analyze`; after codegen also `test-core-analyze` -- expected: no finding
- `dart format --output=none --set-exit-if-changed` on the touched Dart files -- expected: no change

**Verification notes (2026-12-07):**
- `cargo test -p zanshin-jj` -- green: 478 unit, 1660 integration, 1 ignored
- `cargo test -p zanshin-ffi --test it graph` -- green: 21; `--lib graph` -- green: 16
- `cargo test -p zanshin-parity --test oracle` -- green: 640
- `cargo clippy -p zanshin-jj -p zanshin-ffi --all-targets -- -D warnings`, `cargo fmt --all --check` -- clean
- `cargo make codegen` -- only the changed doc comment in `zanshin_ffi.h` and `bindings.dart`
- `cargo make test-app` (all of `app/`) -- green: 3518, none skipped. It replaces the plain `flutter test`, which skips the real-worker tests because the jj config is not pinned. Only comments changed after this run.
- `test-dart-analyze`, `test-core-analyze` -- 0 findings; `dart format` -- no change
- Not run: the full gate and coverage (gate rule), a visual check in the running app

**After the review's patches (2026-12-07):**
- `cargo test -p zanshin-jj` -- green: 478 unit, 1661 integration, 1 ignored
- `cargo test -p zanshin-ffi --test it graph` -- green: 21; `--lib graph` -- green: 16
- `cargo test -p zanshin-parity --test oracle` -- green: 640
- `cargo clippy -p zanshin-jj -p zanshin-ffi --all-targets -- -D warnings`, `cargo fmt --all --check` -- clean
- `cargo make codegen` -- only the changed doc comment
- `cargo make test-app` -- green: 3518
- `dart test` in `packages/zanshin_core`, the five graph test files with the `test-core` environment -- green: 76. The whole suite was started and stopped before it ended: only comments changed in that package.
- `test-dart-analyze`, `test-core-analyze` -- 0 findings; `dart format` on the six touched Dart files that are not generated -- no change

**Witnesses:**
- `the_graph_names_an_unresolvable_immutable_heads_as_the_snapshot_does` (`broken_templates.rs`), red before the change: `nope: [("builtin_log()", ResolutionError { reason: "Revision `nope` doesn't exist", …` for all four searches. The run stopped there, so the hex alias and `walk_graph` were not seen red on their own. The `heads(mutable())` row came with the review, red with the mapping of the prioritised step taken out: `nope: [ … "heads(mutable())", … reason: "Revision `nope` doesn't exist"`
- `the_graph_keeps_the_hint_for_a_misspelled_immutable_heads` (`broken_templates.rs`), red before the review's change: `left: [], right: ["Did you mean `main`?"]`
- `a_fault_in_the_search_is_not_blamed_on_a_broken_immutable_heads` (`broken_templates.rs`) guards what must not change, so it is green without the change. Seen red with the check weakened to the error's kind: `at_operation(missing, @): Config(Load { reason: "Invalid `revset-aliases.immutable_heads()`: …`. The row with a short-prefixes set of its own fault was red before the review's change: `sqmyms: Config(Load { reason: "Invalid `revset-aliases.immutable_heads()`: …`. The row with `missing` in `prioritize` is a guard and was not seen red.
- `with nothing to snapshot, an immutable_heads() that does not resolve is the card's, not the search field's; …` (`graph_error_real_worker_test.dart`), red with the Rust change taken back: `Expected: no matching candidates, Actual: Found 1 widget with a semantics identifier named "graph-search-error"`
- `a warning jj gives several times shows once, where it came first, with and without an outcome` (`graph_toasts_test.dart`), red before the change: `Found 0 widgets with text "Abandoned ovknlmro · Name and email not configured. · …"`. The run stopped there, so the toast without an outcome was not seen red on its own.
- `the open toast and its tooltip say a warning jj gives twice once` (`home_page_test.dart`), red before the change for the message (`Actual: (Opened git · Name and email not configured. · Name and email not configured., …`), and again for the tooltip alone once the message was fixed

## Auto Run Result

Status: built

**Items:**
1. Fixed (73c826906c506312f22753fc1e3c64782dee159c). With a clean working copy, an `immutable_heads()` that does not resolve now shows in the graph's error card, with the same text, setting and file as with a changed one. The CLI's hint with similar names stays. A fault in the user's own search stays in the search field, with one exception: a search for the very name the alias misses shows the card.
2. Fixed (73c826906c506312f22753fc1e3c64782dee159c). A toast and the tooltip of "Opened ‹name›" show each warning text once. The reply keeps the CLI's count. A deprecated method in `templates.op_summary` still warns on every verb, because the CLI does too.

**Files changed:**
- `crates/zanshin-jj/src/graph.rs` -- `LogParse::evaluate` asks `blame_immutable_heads` whose error a failed resolution is.
- `crates/zanshin-jj/src/{repo,topology}.rs`, `crates/zanshin-ffi/src/graph.rs`, `docs/ffi-abi.md`, `docs/rust-error-codes.md`, `packages/zanshin_core/lib/src/worker/repo_handle.dart` -- docs of the two error codes; `zanshin_ffi.h` and `bindings.dart` regenerated.
- `app/lib/src/features/shell/shell_toasts.dart`, `app/lib/src/features/home/open_report_toast.dart` -- each warning text once.
- `crates/zanshin-jj/tests/it/broken_templates.rs`, `app/test/features/graph/{graph_error_real_worker_test,graph_toasts_test}.dart`, `app/test/features/home/home_page_test.dart` -- the witnesses above.

**Review:** 34 findings from four lenses.
- Patched, 16 findings, all low: the cause of a failed short-prefixes load is compared; the hint with similar names stays; tests for the prioritised step; a hex alias that cannot match a commit id by chance; an unneeded set in the tooltip removed; the stated limit; the docs.
- Deferred, 3 findings, one entry, medium: a fault in an alias that `immutable_heads()` calls names the wrong setting, or none.
- Rejected, 15 findings. The triage log has the full reason for each:
  - A store read failure reported as a config error: needs a broken store, and the CLI reports it the same way.
  - No FFI test of its own: the unit tests and the real-worker widget test cover the path.
  - A shared helper for "each text once": longer than the two lines it replaces.
  - An id in `immutable_heads()` with a broken short-prefixes set: older than this change and the CLI's behaviour.
  - An id-shaped name that does not exist shows the card: jj stops at the short-prefixes set before it looks the name up.
  - Repeats in the Projects window's notice or the operation changes panel (three findings): not shown to happen, and neither is a toast.
  - Sync and stale-recovery toasts without a test of their own: they call the same tested function.
  - Six notes of the intent audit (3.2 to 3.6 and 3.9): they describe wanted behaviour or name no defect.

**Follow-up review:** not recommended. Patched entries: high 0, medium 0.

**Verification:** see the verification notes and witnesses above. All targeted checks are green. The full gate and coverage were left to the end of the loop.

**Residual risks:**
- The check compares jj's error texts, because jj-lib does not say which text an unknown name comes from.
- Nobody looked at the card or the toasts in the running app.
