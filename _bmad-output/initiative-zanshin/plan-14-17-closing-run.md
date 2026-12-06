---
title: 'Story 14.17 closing run: op restore summary, abandon skips hidden, palette New change here on the right card'
type: bugfix
ticket: ''
created: '2026-12-06'
status: built
baseline_revision: '0bb7f58d87fd5d786d61ec5502492aff2d6d95d9'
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
      project-context.md's pin-bump checklist names `_noOpText`'s lines as rebase's skipped line and op restore's
      line, but not abandon's new "Skipping {n} revisions that are already hidden." line.
    evidence: |-
      `_bmad-output/project-context.md:256` reads "(`_noOpWords`, `_nothingChanged`, `_noOpText`: rebase's skipped
      line, op restore's line)"; this run added abandon's skipped-hidden line to `_noOpText`
      (app/lib/src/features/graph/graph_toasts.dart). The next pin bump would not re-check that string. The fix edits
      the agent rules file, which this workflow defers.
    location: >-
      _bmad-output/project-context.md:256
    severity: low
    resolved: >-
      2026-12-06 — fixed (Ralph's yes, by the story loop): abandon's line added to the pin-bump checklist.
---

<intent-contract>

## Intent

**Problem:** Three items Story 14.17 deferred. (1) The `op restore` toast says "Restored to operation: ‹id›" where the CLI prints its `templates.op_summary` (short id, end time, first description line), because `GraphOpRestore` carries only the id. (2) `zanshin-jj`'s `abandon` abandons a hidden target commit (named by its commit id) and writes an operation, where `jj abandon` skips hidden targets with "Skipping {n} revisions that are already hidden." and, when none is left, writes nothing and says "No revisions to abandon."; the app's no-op toast lacks the first line because `MutationResult` has no count. (3) The search palette's New change here on a bookmark row hangs its pending card and the selection follow on the bookmark's change id: wrong for a bookmark on one commit of a divergent change and for a bookmark whose name a tag shares (jj starts on the tag's commit), and the palette row shows no tag hint.

**Approach:** (1) `GraphOpRestore` carries the `Operation` row and the toast renders the CLI's default `op_summary`. (2) `zanshin-jj` abandon keeps only visible targets as the CLI does and reports the skipped count in a new `MutationResult.skipped_hidden`, through schema, FFI and bridge, following Story 14.17's `skipped_rebases`; the no-op toast shows both CLI lines. (3) The palette's bookmark and tag refs use the layout key of their target commit (`targetCommitId`), a bookmark ref knows the tag that shares its name, New change here hangs on that tag's card when there is one, and the row shows the bookmarks panel's tag hint.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

Read the CLI at v0.48.0 (`git -C ../jj show v0.48.0:<path>`): `cli/src/commands/operation/restore.rs:60-66`, `cli/src/commands/abandon.rs:72-110`, `cli/src/config/templates.toml` (`op_summary`, `format_timestamp`). Change Story 14.17's code only as far as an item needs. Under `## Auto Run Result`, list every item by its number with its outcome: fixed (commit hash), rejected (reason) or deferred (what Ralph must decide). Design-system changes go to the repo files only; publishing to claude.ai is Ralph's.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

No first line on a success toast (abandon's skip line, like rebase's skipped count, shows only on the no-op toast). No change to the undo or redo toasts. No honouring of a user's `templates.op_summary` or `format_timestamp` override. No change to the bookmarks panel.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R1 | op restore toast | restore to a non-root op, end time 2026-01-02 03:04:05 local, description "describe commit x\nmore" | "Restored to operation: ‹12 hex› (2026-01-02 03:04:05) describe commit x", then "Nothing changed." on a no-op | No error expected |
| R1b | empty description | same op, description "" | "Restored to operation: ‹12 hex› (2026-01-02 03:04:05)" (no trailing space) | No error expected |
| R2 | abandon only hidden | one hidden commit, named by commit id | no operation written; `skipped_hidden` 1; same as `jj abandon` of it | No error expected |
| R2b | abandon hidden + visible | one hidden, one visible | only the visible one abandoned, op description names it only; `skipped_hidden` 1 | No error expected |
| R2c | no-op abandon toast | no-op result, `skippedHidden` 2 | "Skipping 2 revisions that are already hidden.\nNo revisions to abandon." | No error expected |
| R3 | palette New on divergent bookmark | bookmark on the second-drawn commit of a divergent change | pending card and selection follow on that commit's card | No error expected |
| R3b | palette New, tag twin | bookmark `v1` and tag `v1` on another commit | pending card on the tag's card; row shows the `--warn` tag glyph with the `bookmarksTagTwin` tooltip and VoiceOver sentence | A conflicted tag gives no twin |

</intent-contract>

## Code Map

- `app/lib/src/features/graph/graph_actions.dart:789-800` -- `GraphOpRestore`; `:1185` runs `handle.opRestore(operation)`. Keep an `operation` getter (12-hex short id) so `:1185`, `app_menu_model.dart:202` patterns still match.
- `app/lib/src/features/graph/graph_view_model.dart:634,1494` -- `restoreOperation(String)` and the `UndoTimelineActions` interface.
- `app/lib/src/features/undo_timeline/undo_timeline_rail_item.dart:259-260,536,561` -- the Restore to here button; `shortOperationId` in `undo_timeline_model.dart:212`.
- `app/lib/src/features/graph/graph_toasts.dart:351-385` -- `_noOpWords` (its shortcut comment goes), `_noOpText`; `:606-624` `opVerb`.
- Test stand-ins taking `restoreOperation(String)`: `app/test/helpers/fake_undo_timeline.dart:397`, `app/widgetbook/folders/undo_timeline.dart:425`; callers in `app/test/app/menu/app_menu_model_test.dart:712`, `graph_view_model_test.dart:1479-1488`, `graph_actions_test.dart:1518-1530,1982`, `graph_toasts_test.dart:688-704,786-826` (its `_Actions` fake at `:831-869` sets `skippedRebases` only for a rebase; add `skippedHidden` only for an abandon).
- `crates/zanshin-jj/src/mutate.rs:1542-1570` `plan_abandon` (shared with `drop_actions.rs:709`), `:1593-1652` `abandon`, `:1687-1706` `no_op_result`, `:136-139` `skipped_rebases` doc (pattern for the new field); every `MutationResult` literal: `mutate.rs`, `crates/zanshin-jj/tests/it/api_stability.rs`, `crates/zanshin-ffi/src/{repo,snapshot,git,envelope}.rs`; `repo.rs:1727` `Repo::abandon` docs.
- `schemas/envelope.fbs` `table MutationResult` (after `skipped_rebases`); `crates/zanshin-ffi/src/envelope.rs:897` `build_mutation_result` and its test at `:1767-1779`; FFI docs at `crates/zanshin-ffi/src/repo.rs:1404-1421`.
- `packages/zanshin_core/lib/src/ffi/mutation_result.dart:192,252,270` -- `skippedRebases` pattern; worker tests in `packages/zanshin_core/test/worker/mutate_test.dart` (`abandon_wc_mints_its_replacement` at `:219`).
- `crates/zanshin-parity/tests/oracle/scenarios.rs:957-1005` abandon scenarios; `cli_value` (`:101`), `cli_caused_by` (`:6524`) show how a value from the CLI's output is compared; `State::commit_arg` only knows visible commits, so reach the hidden commit through `at_operation(@-, …)` (zanshin side: `repo.eval_revset(...)` gives `Change.commit_id`).
- `app/lib/src/features/graph/graph_search_index.dart:32-51,111-135,227-262,364-378` -- build, ref rows, `GraphSearchRef`, `newAction` (its shortcut comment goes); `app/lib/src/features/graph/graph_search_field.dart:1753-1792` `_BookmarkRowContent`, `:2104-2110` `_recentRow`.
- Reuse from Story 14.17: `GraphLayout.indexOfCommitId` (`graph_layout.dart`), `graphShortIdOf` (`graph_card.dart:321`), the panel's twin rule in `app/lib/src/features/bookmarks/list_model.dart` `_tagTwin` (same name and same remote; none for a conflicted tag), its glyph in `bookmark_row_tile.dart` (`ZI.tag`, `colors.warn`, `ZsTooltip`, `ExcludeSemantics`, the sentence in the row's label), the string `bookmarksTagTwin`.
- Design system kit: `_bmad-output/implementation-artifacts/design_system/ui_kits/desktop/search.jsx:62-66,86,239` (bookmark rows), the matching block in `_ds_bundle.js` (`r.kind === "bookmark"` near `:14416`), `.zk-rt-warn` in `kit.css`, change log in `design_system/readme.md` (Story 14.17's 2026-12-06 entry is the pattern).

## Tasks & Acceptance

**Execution:**
- [x] `crates/zanshin-parity/tests/oracle/scenarios.rs` -- add `abandon_hidden_only` and `abandon_hidden_with_visible` (setup hides a described commit, e.g. `new -m H`, `abandon`); zanshin side abandons the hidden commit id (plus a visible change), CLI side `abandon 'at_operation(@-, subject(exact:"H"))'` (plus the visible one); compare `skipped_hidden` with the n of the CLI's "Skipping {n} revisions that are already hidden." line (0 when absent) through `cli_value` -- R2/R2b witness, red first.
- [x] `crates/zanshin-jj/src/mutate.rs` -- `plan_abandon` keeps the targets inside `::visible_heads()` (evaluated on `tx.base_repo()`), guards rewritability on those only, and returns the skipped count; `abandon` returns `no_op_result` with that count when none is left, else sets it on the result; add `skipped_hidden: u32` to `MutationResult` (doc as `skipped_rebases`, citing `abandon.rs:101-110` @ v0.48.0); fix every literal; update `Repo::abandon` and the FFI docs.
- [x] `schemas/envelope.fbs`, `crates/zanshin-ffi/src/envelope.rs`, `packages/zanshin_core/lib/src/ffi/mutation_result.dart` -- the field `skipped_hidden: uint` / `skippedHidden`; `cargo make codegen`; extend the envelope test; a worker test in `mutate_test.dart` abandons a commit id made hidden by a describe and reads `skippedHidden` 1 and an unchanged `newOpId`.
- [x] `app/lib/src/features/graph/graph_toasts.dart` -- `_noOpText`: abandon with `skippedHidden > 0` puts "Skipping {n} revisions that are already hidden." first; drop the shortcut comment; `opVerb`: the op summary (Design Notes).
- [x] `app/lib/src/features/graph/graph_actions.dart`, `graph_view_model.dart`, `undo_timeline_rail_item.dart` and the stand-ins and callers in the Code Map -- `GraphOpRestore(Operation)`, `restoreOperation(Operation)`.
- [x] `app/test/features/graph/graph_toasts_test.dart` -- R1, R1b, R2c expectations, red first.
- [x] `app/lib/src/features/graph/graph_search_index.dart`, `graph_search_field.dart` -- ref keys from the target commit, the tag twin, `newAction.revsetTarget`, the row hint (Design Notes).
- [x] `app/test/features/graph/graph_search_index_test.dart` and a palette widget test (where palette New change here is already tested, e.g. `graph_search_field_test.dart`) -- R3/R3b: tap the row's New change here (`graph-search-new-<i>`) and read the action's `pendingKeys`/the pending card; read the glyph's tooltip and the row's semantics. Red first.
- [x] Design system kit files -- the palette's bookmark row shows the same `--warn` tag glyph and sentence when a tag shares its name (the kit has bookmark `v1` and tag `v1`); bundle block by hand; a dated readme entry.

**Acceptance Criteria:**
- WHEN Restore to here runs, the toast's first line shall be "Restored to operation: " and the CLI's default `op_summary` of that operation.
- WHEN abandon names only hidden commits, `zanshin-jj` shall write no operation and the toast shall read the CLI's two lines.
- WHEN the palette runs New change here on a bookmark row, the pending card and the selection follow shall sit on the card of the commit `jj new <name>` starts from.

## Implementation Notes

**Decisions**
- Item 2: `plan_abandon` evaluates `commits(ids) & ::visible_heads()` on `tx.base_repo()`; the skipped count is the number of distinct named commits minus the visible ones (the CLI counts the evaluated target set, which holds each commit once). `drop_actions`' abandon row ignores the count, but answers `no_op` when the plan holds no commit (every target hidden), as the absorb row does with its empty plan (review pass).
- Item 1: `shortOperationId` moved from `undo_timeline/undo_timeline_model.dart` to `graph/graph_actions.dart`. `GraphOpRestore` needs it for its `operation` getter, and `undo_timeline` already imports `graph`, so the old place would have made an import cycle between feature folders. Callers and two test imports follow it. `GraphOpRestore.op` holds the `Operation`; `operation` stays the 12-hex getter, so the patterns in `graph_actions.dart` and `app_menu_model.dart` match unchanged.
- Item 1: the toast message is `'Restored to operation: $s0$s1'`: the short id in mono, then plain text ` (YYYY-MM-DD HH:MM:SS) first line`, or ` root()` for the root operation; empty parts are dropped (`separate`). The root case gets an expectation too.
- Item 3: the palette maps commit ids to nodes once per index build (`_RefCards`, a map over the non-stack nodes), not by `indexOfCommitId` per ref. The twin is read from the raw tag list with the Bookmarks panel's rule (same name and remote; none without a target or for a conflicted tag); a tag ref has none. The hint glyph sits in the row's meta before the change id (`graph-search-tag-<i>`), inside `ZsTooltip` → `Semantics(label: sentence)` → `ExcludeSemantics`, so the sentence joins the row's merged label.
- The `test/helpers/fake_undo_timeline.dart` stand-in still records the short id in `restored`, so the rail item tests keep their expectations.
- DS kit: `search.jsx` finds the tag of a bookmark's name in `buildIndex` and shows the ref tree's `.zk-rt-warn` glyph and sentence in the row's meta. The bundle's search block was edited by hand to match. No remote-row rule: the kit's data has no remote bookmarks.

**Files touched**
- Rust: `crates/zanshin-jj/src/{mutate,repo,drop_actions}.rs`, `crates/zanshin-jj/tests/it/{api_stability,drop_actions}.rs`, `crates/zanshin-ffi/src/{envelope,git,repo,snapshot}.rs`, generated `crates/zanshin-ffi/src/envelope_generated.rs` and `crates/zanshin-ffi/include/zanshin_ffi.h`, `crates/zanshin-parity/tests/oracle/{scenarios,main}.rs`, `schemas/envelope.fbs`.
- Dart core: `packages/zanshin_core/lib/src/ffi/mutation_result.dart`, generated `envelope_zanshin.ffi_generated.dart` and `bindings.dart`, `packages/zanshin_core/test/worker/mutate_test.dart`.
- App: `app/lib/src/features/graph/{graph_actions,graph_view_model,graph_toasts,graph_search_index,graph_search_field}.dart`, `app/lib/src/features/undo_timeline/{undo_timeline_model,undo_timeline_rail_item,operation_changes_model}.dart`, `app/widgetbook/folders/undo_timeline.dart`, tests `app/test/features/graph/{graph_toasts,graph_search_index,graph_search_field,graph_actions,graph_view_model}_test.dart`, `app/test/features/undo_timeline/{operation_changes_model,undo_timeline_model}_test.dart`, `app/test/app/menu/app_menu_model_test.dart`, `app/test/helpers/fake_undo_timeline.dart`.
- DS: `_bmad-output/implementation-artifacts/design_system/{ui_kits/desktop/search.jsx,_ds_bundle.js,readme.md}`.
- Docs: `docs/ffi-abi.md` (`MutationResult.skipped_hidden` paragraph, review pass).

**Surprises**
- `every_scenario_has_a_test` pins the scenario count; it went from 543 to 545 with the two new scenarios.
- The jj 0.48 crates are not in the local cargo registry (only 0.46/0.47), so the jj-lib reads used `git -C ../jj show v0.48.0:…`.
- The kit page loads both `_ds_bundle.js` and `search.jsx`, and the search code it runs comes from `search.jsx`. The hand-edited bundle block was only syntax-checked (`node --check`), not rendered.

## Plan Change Log

## Review Triage Log

### 2026-12-06 — Review pass
- verdicts: 24 findings — high 0, medium 0, low 20, false 4, maybe-false 0
- findings:
  - `[low]` `[reject]` (blind) A mixed hidden + visible abandon's success toast lacks the CLI's "Skipping {n} …" line and names the skipped hidden key under "Abandoned". — Real since `zanshin-jj` now skips the hidden one. The intent's item 2 is the no-op toast only ("work off exactly these items"); the mixed case needs a hidden card and a visible card abandoned together (multi-select across a hidden card), and the fix is more than a direct correction: the success toast has no first-line slot, and `abandonedChangeIds` are change ids, not the card keys the toast names. Named under residual risks.
  - `[low]` `[patch]` (blind) `drop_actions`' abandon row answers Available when every target is hidden, though the verb then writes nothing. — Row now sets `no_op` from the empty plan, as the absorb row does; new test, see Witnesses.
  - `[low]` `[patch]` (blind) `docs/ffi-abi.md` describes `skipped_rebases` but not `skipped_hidden`. — Paragraph added.
  - `[low]` `[defer]` (blind) project-context.md's pin-bump checklist lists `_noOpText`'s lines as "rebase's skipped line, op restore's line" and misses abandon's. — Real; the fix edits the agent rules file, so deferred (frontmatter `deferred`).
  - `[low]` `[patch]` (blind) Abandon's CLI line citations are inconsistent; `abandon.rs:112-115` is wrong at v0.48.0 and one sentence still cites v0.47.1. — Citations corrected to v0.48.0.
  - `[low]` `[reject]` (blind) No `zanshin-jj` integration test for `skipped_hidden` (mixed case, a hidden id named twice). — The parity oracle runs both cases against the pinned CLI (the level the witness rule asks for) and the real-worker test covers the FFI path; a duplicate id is deduplicated by a `HashSet` before counting, as the CLI's evaluated set is. Adding a second copy of the oracle's checks adds no evidence.
  - `[low]` `[patch]` (blind) The op summary rebuilds jj's default `op_summary`/`format_timestamp`; a user override is not honoured, and no `shortcut:` comment names it. — Honouring overrides needs the template engine in `zanshin-jj` (not a direct fix; rare config); a `shortcut:` comment now names the limit and the upgrade.
  - `[false]` `[reject]` (blind) The `root()` branch of the op summary is unreachable. — `GraphOpRestore` is a public action that can carry any `Operation`; the branch renders the CLI's template correctly for it. That the Undo Timeline hides Restore on the root row is not a defect of the branch.
  - `[low]` `[reject]` (blind) The palette's `_RefCards.tagTwin` copies the Bookmarks panel's `_tagTwin` rule. — A shared helper means moving code between the bookmarks and graph features (not a direct fix); both copies cite the same jj rule and both have tests.
  - `[low]` `[patch]` (blind) The search index tests miss the remote-twin branch and the tag rows' card key. — Grouped with the verification-gap rows below; tests added.
  - `[false]` `[reject]` (blind) The hand-edited `_ds_bundle.js` block cannot be checked. — Checked: `git diff` of `_ds_bundle.js` holds exactly the `search.jsx` changes compiled (the `Icon` import, `tag` in `buildIndex` and `suggest`, `tagTwin`, the meta), and `node --check` passed.
  - `[low]` `[reject]` (edge) Mixed abandon's success toast drops the "Skipping" line. — Same as the first blind row.
  - `[low]` `[reject]` (edge) A conflicted tag of the bookmark's name gives no hint, and New hangs on the bookmark's card although `jj new <name>` refuses. — As the Bookmarks panel decided in Story 14.17 (no twin for a conflicted tag); jj's refusal toast follows at once. Warning about it or disabling New is new UX, not a direct fix.
  - `[low]` `[patch]` (edge) `drop_actions` abandon row ignores the empty plan. — Same as the blind row; patched.
  - `[low]` `[patch]` (edge) An op description with `\r\n` keeps the `\r` in the toast, where jj's `first_line()` (Rust `str::lines`) drops it. — Split on `\r?\n`; toast test added, see Witnesses.
  - `[low]` `[patch]` (verification-gap) No test pins that a remote bookmark's twin is only a tag on the same remote. — Two index tests added (remote bookmark with a local tag: no twin; with a remote tag on origin: twin and New on its card).
  - `[low]` `[patch]` (verification-gap) No test pins that tag rows key the card of the tag's commit. — Index test added: a tag on the divergent change's second card keys that card and its New hangs there.
  - `[low]` `[patch]` (verification-gap, other) `drop_actions` abandon row Available on an all-hidden plan. — Same as the blind row; patched.
  - `[low]` `[reject]` (intent) Item 1 follows the default template, not a user's override (reading 1b, not 1c). — Same as the blind template row; `shortcut:` comment added.
  - `[low]` `[reject]` (intent) Mixed abandon on screen differs from the CLI. — Same as the first blind row.
  - `[low]` `[patch]` (intent) The pick change and tag/remote branches of the palette lack tests. — Grouped with the verification-gap rows; tests added. The palette widget test reads the action's `pendingKeys`, which is what the pending card and `_followBorn` read.
  - `[low]` `[reject]` (intent) Off the layout, the palette falls back to the change id where the panel falls back to the change's first card. — Unchanged from before this run (the palette always used the change id); it matters only when a divergent change's target commit is not drawn while another of its commits is.
  - `[false]` `[reject]` (intent) `## Auto Run Result` has no commit hashes. — Written at Finalize, after the commit.
  - `[false]` `[reject]` (intent) The witness runs cannot be confirmed from the diff. — They are recorded under Witnesses with the failure lines; not a defect in the code.

## Design Notes

**Op summary** (`templates.toml` @ v0.48.0): `separate(" ", id.short(), if(root, "root()", "(" ++ format_timestamp(end) ++ ")"), description.first_line())`, `format_timestamp` = `timestamp.local().format("%Y-%m-%d %H:%M:%S")`. In Dart: `shortOperationId(id)`, `DateTime.fromMillisecondsSinceEpoch(timestampMillis)` (local) zero-padded by hand (no locale digits), `description.split(RegExp(r'\r?\n')).first` (Rust's `str::lines` behind `first_line()` drops a `\r` before the `\n` too), empty parts dropped. The id stays `toastMono`; the rest is plain text after it. Tests build the expected time from a local `DateTime(2026, 1, 2, 3, 4, 5)`, so they pass in every time zone.

**Palette ref keys:** in `GraphSearchIndex.build`, a ref's `key` becomes the layout key of the node `layout.indexOfCommitId(targetCommitId)` when the layout has it, else the target change id as today. This one change moves the go-to, `ix.change(key)`, the recent rows and `revsetTarget` onto the bookmark's own card. A bookmark ref carries its twin: the first `Tag` with the same name and remote (null for local), with a target and not conflicted, mapped the same way to `(key, shortId)`, `shortId` = `graphShortIdOf(key:, changeId:, prefix: layout prefix or 2)`. `newAction.revsetTarget` = twin key ?? key. The twin is read from the raw tag list, not the filtered tag rows (a synced remote tag is still jj's reading of `name@remote`).

**Palette hint:** on a bookmark row with a twin, the `ZI.tag` glyph in `colors.warn`, size sm, in the row's meta before the change id, tooltip `bookmarksTagTwin(name, shortId)`, the glyph itself excluded from semantics and the sentence added to the row's VoiceOver label; the row keeps its height.

## Verification

**Commands:**
- `cargo test -p zanshin-parity --test oracle` -- expected: all pass, the two new scenarios included
- `cargo test -p zanshin-jj` and `cargo test -p zanshin-ffi` -- expected: all pass
- `cargo clippy -p zanshin-jj -p zanshin-ffi -p zanshin-parity --all-targets -- -D warnings`; `cargo fmt --all --check` -- expected: clean
- `cargo make codegen` -- expected: generated files committed, no diff after
- `cd packages/zanshin_core && flutter test test/worker/mutate_test.dart` (or `dart test`, as the package runs) -- expected: pass
- `cd app && flutter test test/features/graph test/features/undo_timeline test/app/menu` -- expected: pass
- `cargo make --allow-private test-dart-analyze` and `test-core-analyze`; `dart format --set-exit-if-changed` on touched Dart files -- expected: clean

**Checks run (2026-12-06):**
- `cargo test -p zanshin-parity --test oracle abandon_hidden` (red, before the `zanshin-jj` change): both failed, see Witnesses. After: `cargo test -p zanshin-parity --test oracle abandon`: 20 passed.
- `cargo test -p zanshin-parity --test oracle` (all): 623 passed, 1 failed (`every_scenario_has_a_test`: `left: 545, right: 543`, the pinned count). Count raised to 545, then that test passed.
- `cargo test -p zanshin-jj`: 472 + 1645 passed (1 ignored, already there). `cargo test -p zanshin-ffi`: 249 + 421 passed.
- `cargo clippy -p zanshin-jj -p zanshin-ffi -p zanshin-parity --all-targets -- -D warnings`: clean. `cargo check --workspace --all-targets`: clean. `cargo fmt --all --check`: clean after `cargo fmt -p zanshin-parity`.
- `cargo make codegen`: run after the schema change and again after the FFI doc change. The generated files (`envelope_generated.rs`, `zanshin_ffi.h`, `envelope_zanshin.ffi_generated.dart`, `bindings.dart`) are in the working tree for the parent's commit.
- `dart test test/worker/mutate_test.dart` in `packages/zanshin_core`, with the `test-core` environment: red first (see Witnesses), then 35 passed.
- `flutter test test/features/graph test/features/undo_timeline test/app/menu test/l10n test/architecture`: all passed (1671, 3 skipped, already there). After the analyzer fixes, the touched graph and undo-timeline files were run again: 189 passed.
- `cargo make --allow-private test-dart-analyze`: first 8 findings (type annotations, a repeated expression, a doc reference), fixed, then 0 findings. `test-core-analyze`: 0 findings.
- `dart format --set-exit-if-changed` on every touched Dart file: clean after one formatting pass.
- DS kit: `node --check _ds_bundle.js` passed. `design-system-preview` served `ui_kits/desktop/index.html`; typing `v1` in the graph search showed the `--warn` tag glyph on the `v1` bookmark row before `lpmxnvqr`, with the image label "A tag is named v1 too. …". The server was stopped afterwards.
- Not run: the Flutter catalogue or the app with Marionette (project-context's visual check of a UI change). The palette glyph is checked by the widget test and the kit only.
- Review pass (targeted only, the full verification runs on the reviewer's side):
  - `cargo test -p zanshin-jj --test it drop_actions::` gave 44 passed. The new test was red first (see Witnesses).
  - `cargo clippy -p zanshin-jj --all-targets -- -D warnings` and `cargo fmt -p zanshin-jj --check` were both clean.
  - `flutter test test/features/graph/graph_toasts_test.dart test/features/graph/graph_search_index_test.dart` gave 63 passed, after the red runs listed under Witnesses.
  - `dart format --set-exit-if-changed` on the four touched Dart files reformatted one line in `graph_toasts.dart` (the page width is 120).
  - `cargo make --allow-private test-dart-analyze` reported 0 findings.
- Final pass after the review patches (orchestrator, 2026-12-06):
  - `cargo fmt --all --check`: clean. `cargo clippy -p zanshin-jj -p zanshin-ffi -p zanshin-parity --all-targets -- -D warnings`: clean.
  - `cargo test -p zanshin-jj`: 472 + 1646 passed (1 ignored, already there). `cargo test -p zanshin-ffi`: 249 + 421 passed.
  - `cargo test -p zanshin-parity --test oracle`: 624 passed.
  - `cargo make codegen`: no drift.
  - `dart test test/worker/mutate_test.dart` in `packages/zanshin_core`: 35 passed. `test-core-analyze` and `test-dart-analyze`: 0 findings. `dart format --set-exit-if-changed` on the touched Dart files: 0 changed.
  - `flutter test` on `graph_toasts`, `graph_search_index`, `graph_search_field`, `graph_view_model`, `test/features/undo_timeline` and `test/app/menu`: 331 passed. `graph_actions_test.dart` (real repo): 72 passed.

**Witnesses** (each seen failing without its change):
- `abandon_hidden_only` (parity oracle): `UNEXPECTED value  zanshin: 0  cli: 1`.
- `abandon_hidden_with_visible` (parity oracle): `UNEXPECTED op descriptions  zanshin: abandon commit commit:~H/… and 1 more  cli: abandon commit commit:B` and `UNEXPECTED value  zanshin: 0  cli: 1`.
- `abandon_of_a_hidden_commit_id_skips_it_and_writes_nothing` (`packages/zanshin_core/test/worker/mutate_test.dart`, real worker), red while the Dart decode did not read the field yet: `Expected: <1>  Actual: <0>` at `expect(result.skippedHidden, 1)`.
- `a rebase already in place and an op restore to the shown operation show both lines of the CLI` (`graph_toasts_test.dart`, R1): `Expected: 'Restored to operation: 1a2b3c4d5e6f (2026-01-02 03:04:05) describe commit x\n…'  Actual: 'Restored to operation: 1a2b3c4d5e6f\n…'`.
- `an abandon of hidden commits only shows both lines of the CLI` (`graph_toasts_test.dart`, R2c): `Expected: 'Skipping 2 revisions that are already hidden.\n…'  Actual: 'No revisions to abandon.'`.
- `the Undo Timeline: … a restore "Restored to operation: ‹op summary›" with Undo` (`graph_toasts_test.dart`, R1b and root): `Expected: 'Restored to operation: 1a2b3c4d5e6f (2026-01-02 03:04:05)'  Actual: 'Restored to operation: 1a2b3c4d5e6f'`.
- `a bookmark on the second card of a divergent change keys that card; New starts there` (`graph_search_index_test.dart`, R3): `Expected: '6f0da20758eb…'  Actual: 'xsytzwlpqyyr…'`.
- `a bookmark whose name a tag shares knows the tag's card; New starts on the tag's commit` (`graph_search_index_test.dart`, R3b): `Expected: (key: pxnqtknr…, shortId: pxnqtknr)  Actual: <null>`.
- `New on a bookmark row hangs on the card jj new starts from: …` (`graph_search_field_test.dart`, R3/R3b widget test, taps `graph-search-new-0`). Red three ways: before the row hint, `Bad state: No element` when reading the glyph (`graph-search-tag-0`). With `revsetTarget` put back to the ref's own key for one run: `Expected: Set:['pxnqtknr…']  Actual: Set:['xtozqkmp…']`. With the ref key put back to the change id for one run: `Expected: Set:['6f0da20758eb…']  Actual: Set:['xsytzwlpqyyr…']`.
- `the_abandon_row_of_a_hidden_commit_id_is_a_no_op` (`crates/zanshin-jj/tests/it/drop_actions.rs`, review pass), red before the `drop_actions` change: `left: Row { status: Available, … }  right: Row { status: NoOp, … }`.
- `a remote bookmark has no twin in a local tag of its name; New starts on its own card` (`graph_search_index_test.dart`, review pass), red with the remote bookmark's `tagTwin` lookup given `null` instead of `remoteName` for one run: `Expected: null  Actual: (key: pxnqtknr…, shortId: pxnqtknr)`.
- `a remote bookmark knows the tag of its name on its remote; New starts on the tag's card` (`graph_search_index_test.dart`, review pass), red in the same run: `Expected: (key: pxnqtknr…, shortId: pxnqtknr)  Actual: <null>`.
- `a tag on the second card of a divergent change keys that card; New starts there` (`graph_search_index_test.dart`, review pass), red with the local tag's key put back to the change id for one run: `Expected: '6f0da20758eb…'  Actual: 'xsytzwlpqyyr…'`.
- `the Undo Timeline: … a restore "Restored to operation: ‹op summary›" with Undo` (`graph_toasts_test.dart`, CRLF case, review pass), red before the `\r?\n` split: `Expected: '… describe commit y'  Actual: '… describe commit y\r'`.
- Guards, not witnesses: `a conflicted tag gives no twin: jj refuses it as a revision` (`graph_search_index_test.dart`) also passed before the change, because no twin existed then. The envelope test `ok_mutation_result_produces_mutation_result_envelope` now also asserts `skipped_hidden` (the field's wire round trip). The signature changes to `GraphOpRestore` and `restoreOperation` are refactorings with no change of behaviour beyond the toast.

## Auto Run Result

Status: built

All three deferred items of Story 14.17 are fixed, test-first. The targeted checks are green; the full gate runs at the end of the story loop.

**Items:**
1. The op restore toast shows the CLI's `op_summary`: **fixed** (df6104a5). `GraphOpRestore` and `restoreOperation` carry the `Operation`. The toast renders the short id, `root()` or the local end time, and the first description line.
2. Abandon skips hidden targets as the CLI does: **fixed** (df6104a5). The new field `skipped_hidden` / `skippedHidden` runs through the schema, the FFI and the bridge. The no-op toast shows "Skipping {n} revisions that are already hidden." before "No revisions to abandon.". The drop-actions abandon row of a hidden commit id is a no-op.
3. The palette's New change here on a bookmark hangs on the right card: **fixed** (df6104a5). This is the bookmark's own commit on a divergent change, or the tag twin's commit when a tag shares the name. The row shows the `--warn` tag glyph with its tooltip and semantics label. The DS kit got the same change.

**Files changed:** `schemas/envelope.fbs`; `crates/zanshin-jj/src/{mutate,drop_actions,repo}.rs` and its tests; `crates/zanshin-ffi/src/{envelope,git,repo,snapshot}.rs` and the generated files; the parity oracle (`scenarios.rs`, `main.rs`); `docs/ffi-abi.md`; `packages/zanshin_core` (`mutation_result.dart`, the generated files, `mutate_test.dart`); `app/lib/src/features/graph/{graph_actions,graph_view_model,graph_toasts,graph_search_index,graph_search_field}.dart`; `app/lib/src/features/undo_timeline/*`; their tests and stand-ins; the widgetbook folder; the DS kit (`search.jsx`, `_ds_bundle.js`, `readme.md`).

**Review:** four lenses, 24 findings. 9 were patched (low), 1 was deferred, the rest were rejected or false (see the Review Triage Log).
- Deferred: the pin-bump checklist in `project-context.md:256` does not name abandon's Skipping line. Ralph decides whether to add it; it is a docs change to the canonical ruleset.
- Follow-up review recommended: false.

**Verification:** see Verification, "Checks run" and "Witnesses". All targeted checks passed.

**Residual risks:**
- A mixed abandon (hidden and visible targets) succeeds without the Skipping line in its toast. The item covered only the no-op toast.
- No visual check in the Flutter catalogue or the app with Marionette. The palette glyph is checked by the widget test and the DS kit preview.
- `_ds_bundle.js` was edited by hand.
- A user's own `templates.op_summary` override is not honoured (shortcut comment in `graph_toasts.dart`).
