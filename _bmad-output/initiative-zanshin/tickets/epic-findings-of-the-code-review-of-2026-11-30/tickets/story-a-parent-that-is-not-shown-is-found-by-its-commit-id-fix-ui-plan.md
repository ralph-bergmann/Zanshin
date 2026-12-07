---
title: 'A parent that is not shown is found by its commit id'
type: bugfix
ticket: '48'
created: '2026-12-06'
status: done
baseline_revision: '9a2009fb224d5cae66bab82a1f54a930668719cb'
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
warnings: [oversized]
deferred:
  - summary: 'Catalogue look for Ralph: the inspector meta line''s parent links (a merge, a parent outside the shown graph, a divergent parent) in the running catalogue. This run may start no app, Marionette or backgrounded process.'
    evidence: 'Widget witnesses in `app/test/features/graph/graph_inspector_test.dart` (group "Story 10.54: the parent id is a link with a peek") read each `inspector-parent-$i` control: link or plain muted text with its tooltip.'
    resolved: >-
      2026-12-07 — checked in the running app (Claude, Marionette): the parents of a merge and a divergent parent
      (with its /n) are links, the divergent one selects its own commit; a parent outside the graph is plain text with
      Copy change id.
  - summary: '`GraphViewModel.showGap` (`app/lib/src/features/graph/graph_view_model.dart`, the `hidden` list) still looks a `show` parent up by its change id with `old.indexOfKey(parent)`: a hidden parent whose change has another, shown commit is left out of `keepOpenKeys` and the reveal falls back to the gap''s child. Out of scope here (Never: other places that look a parent up by its change id); the fix is `old.indexOfCommitId(parentCommitIds[i])`, keeping the key for the reveal.'
    evidence: 'Found while correcting the `ScriptedGraphSource.parentsOf` stand-in its tests use (`graph_view_model_test.dart` "Show in all()" group); its parents there are keys equal to change and commit ids, so no test sees it.'
    resolved: >-
      2026-12-06 — fixed (plan-14-48-closing-run, commit aaacc62d): showGap finds hidden parents by commit id, as the callout does; a rewritten parent is listed alike, though jj's all() holds no hidden commit to reveal.
  - summary: >-
      The widgetbook stand-ins answer `show` from the layout's edges: a Missing parent drops out and an indirect
      edge names the nearest shown ancestor, so the catalogue cannot show a hidden parent (this story's case) for
      the catalogue look.
    evidence: |-
      `fakeShowParents` in `app/widgetbook/graph/fake_graph_source.dart` (used by `app/widgetbook/folders/graph.dart`
      too) walks `layout.parentEdges(node)` only; the edge-based answer predates this story.
    location: >-
      app/widgetbook/graph/fake_graph_source.dart
    severity: low
    resolved: >-
      2026-12-06 — fixed (plan-14-48-closing-run, commit aaacc62d): the catalogue inspector stand-in (_DemoDetails.show) reads jj show's real parents; the fakeShowParents claim was false, and the divergent/rewritten case is rejected (no recording has one).
  - summary: >-
      Question for Ralph: the absent row of a hidden parent whose change has another commit on screen shows and
      copies the change id, which names the shown commit; should that row offer Copy commit id (or name the commit
      in its tooltip)?
    evidence: |-
      The story locks what the meta line displays for a parent; the row's only menu item is Copy change id
      (`_AbsentParent`, `app/lib/src/features/graph/graph_inspector.dart`), and its tooltip "Parent ‹id› is not in
      the shown graph" stands beside a card showing that same id.
    location: >-
      app/lib/src/features/graph/graph_inspector.dart
    severity: low
    resolved: >-
      2026-12-07 — covered (Story 14.53): the row shows and copies the change id with its /n, which names exactly the
      parent.
---

<intent-contract>

## Intent

**Traces:** R17

**Problem:** `graphShownParentOf` finds a parent by its change id, falling back to the node keyed by that change id. A hidden parent whose change has another, shown commit (a divergent change, or a rewritten one) then links the shown commit in the inspector's meta line, and the gap callout leaves the parent out of its hidden list. `Change` carries no parent commit ids, so the exact lookup is impossible.

**Approach:** `Change` gains `parent_commit_ids` (hex, in the order of `parents`), filled by the one Rust construction site, carried through the FlatBuffers schema, the FFI and the Dart bridge (`Change.parentCommitIds`). The meta line and the gap callout find a parent with `layout.indexOfCommitId(<parent commit id>)`; `graphShownParentOf` and its `shortcut:` comment go.

## Boundaries & Constraints

**Always:**
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.
- Reproduce first (C1): the widget witness of criterion 2 runs against today's code and fails before the app change. Witness fixtures have change id, commit id and key all different (T12).
- `Change.parents` stays the parents' change ids; the commit ids are a new field beside it, read fresh with every read (no cache), as `Bookmark.target_commit_id`.
- What the meta line and the callout display for a parent does not change (short change id, prefix, muted absent form, tooltip, Copy change id copies the change id); only how the parent is found.
- Stand-ins that answer `show` (`_Details` in `graph_inspector_test.dart`, `ScriptedGraphSource` / `showEntryOf`, widgetbook `fake_graph_source.dart` and `folders/graph.dart`) follow jj's rule: `parents` are change ids (never layout keys), `parentCommitIds` the parents' commit ids.

**Never:**
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.
- No `flutter run`, Marionette or backgrounded process: the catalogue look at the inspector's parent links goes to `deferred:` for Ralph.
- Other places that look a parent up by its change id are out of scope (the review found none besides these).
- No jj verb changes; the parity oracle need not run.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R17 | merge read | real repo, merge of commits A and B; read via `get_change`, `eval_revset` / `show` | `parent_commit_ids == [A.commit_id, B.commit_id]`, order of `parents` | none |
| R17 | parent rewritten | `describe` A (not `@`), re-read the merge | first parent commit id is A's new commit id | none |
| R17 | hidden parent, change shown elsewhere | parent commit P not shown; another commit P' of P's change is a card | meta line: P's short change id, muted, "not in the shown graph" tooltip, no link to P'; callout lists P's change id "parent, not in revset" | none |
| R17 | two parents of one divergent change | merge of D1 (shown) and D2 (hidden), one change id | meta: D1 links its card, D2 absent; callout lists only D2 | none |
| R17 | shown parents | direct edge, or a divergent parent keyed by its commit id | each links its own card, as today; no `show` entry: layout's direct parents, as today | none |

</intent-contract>

## Code Map

- `schemas/envelope.fbs:1714-1726` -- `table Change`: add `parent_commit_ids: [string];` (hex, order of `parents`). Regenerate with `cargo make codegen` (flatc Rust + Dart, cbindgen, ffigen); commit the generated files.
- `crates/zanshin-jj/src/change.rs:80-109` -- `pub struct Change`: add `pub parent_commit_ids: Vec<CommitId>` with doc. `change_from_commit` `:238-294` is the ONE construction site (used by `get_change`, `eval_revset`, show/evolog); fill from `commit.parent_ids()` hex in the existing parent loop.
- `crates/zanshin-ffi/src/change.rs:80-126` -- `change_offset` (one builder for top-level and nested `ShowEntry`/`EvologEntry`): write the vector. Test literals: `make_change` `:197`, `crates/zanshin-ffi/src/commit_views.rs:506` `sample_change`; extend the round-trip test `:240` to read `parent_commit_ids`.
- `crates/zanshin-jj/tests/it/change.rs:430` -- `change_on_merge_in_medium_fixture_has_three_parents`: add the oracle's parent commit ids and assert `parent_commit_ids` (zanshin-jj witness).
- `packages/zanshin_core/lib/src/ffi/change.dart:46-170` -- `Change.parentCommitIds` (required), `mapChangeTable` decodes it (the one mapper for top-level and nested).
- `packages/zanshin_core/test/worker/change_test.dart` -- real-cdylib worker witness: init repo, build two parents and a merge (`newChange([a, b])`), `getChange` and `show(revset:)` give `parentCommitIds` == the parents' `commitId`s in order; `describe` the first parent (not `@`), re-read: new commit id.
- `app/lib/src/features/graph/graph_layout.dart:405-418` -- remove `graphShownParentOf` and its `shortcut:` comment; `indexOfCommitId` (`:136`, backend override `backend_graph_layout.dart:209`) is the lookup.
- `app/lib/src/features/graph/graph_inspector.dart:3845-3867` -- `_metaParents`: iterate `entry.change.parents` by index, look up `entry.change.parentCommitIds[i]` with `layout.indexOfCommitId`; the absent form keeps the change id (`short`, `full`).
- `app/lib/src/features/graph/graph_gap_callout.dart:40-56` -- `graphGapHiddenParents`: keep the change id of each parent whose commit id `indexOfCommitId` does not find.
- Stand-ins to correct (jj's rule, see Always): `app/test/features/graph/graph_inspector_test.dart` `_Details.entryOf` `:276-290` (`parents` map holds keys/change ids; add the parent commit ids — `'$_commit$key'` for a `_keys` card, the key itself for a `_commitKeyed` card, an id no card has for an outside parent such as `_elided`; tests that override `details.parents` give commit ids too); `app/test/helpers/scripted_graph_source.dart` `show` / `showEntryOf` `:150-170` and its `parentsOf` users (`graph_gaps_test.dart` `:212,454,681,707`, `graph_view_test.dart:1477`, `graph_search_controller_test.dart:150`, `graph_view_model_test.dart:1640-1793`); `app/widgetbook/graph/fake_graph_source.dart:116` and `app/widgetbook/folders/graph.dart:1470` (`parents` from `changeIdOf`, not `keyOf`; `parentCommitIds` from `commitIdOf`); `app/widgetbook/folders/undo_timeline.dart:169`, `app/test/helpers/fake_undo_timeline.dart:358`, `app/integration_test/glass_profile_test.dart:283` (no parents: `const []`).
- Existing tests to keep green: inspector group "Story 10.54: the parent id is a link with a peek" (`graph_inspector_test.dart:1620-1700`: outside parent, hidden card `_hid` → `_elided`, divergent parent link) and "a merge: the flag, both parents in the meta" (`:1160`); gap test "a stub's hidden parents leave out a divergent parent shown under its commit id" (`graph_gaps_test.dart:199`).

## Tasks & Acceptance

**Execution:**
- [x] `app/test/features/graph/graph_inspector_test.dart` -- FIRST (C1): add the stand-in's `parentCommitIds` minimally and widget witnesses for criteria 2 and 4 (a shown change whose parent commit is hidden while another commit of that parent's change is a card; a merge of two commits of one divergent change, one shown, one hidden) that read the meta line's controls (`inspector-parent-$i`: link vs plain muted text, tooltip); run red against today's `graphShownParentOf`.
- [x] `app/test/features/graph/graph_gaps_test.dart` -- widget witness for criterion 3 (and 4's callout half): open the Missing edge's callout and read its rows: the hidden parent's change id with "parent, not in revset"; only the hidden one for the divergent merge. Red before the app change.
- [x] `crates/zanshin-jj/tests/it/change.rs`, `packages/zanshin_core/test/worker/change_test.dart` -- Rust and real-worker witnesses for criterion 1; red (compile error does not count: run once with the field present but not filled).
- [x] `schemas/envelope.fbs`, `crates/zanshin-jj/src/change.rs`, `crates/zanshin-ffi/src/change.rs` (+ `commit_views.rs` test literal), `packages/zanshin_core/lib/src/ffi/change.dart` -- add and fill the field; `cargo make codegen`; commit generated files.
- [x] `app/lib/src/features/graph/{graph_layout,graph_inspector,graph_gap_callout}.dart` -- the commit-id lookup; remove `graphShownParentOf`.
- [x] Stand-ins and remaining `Change(` / `showEntryOf` sites listed in the Code Map -- follow jj's rule.

**Acceptance Criteria:**
- R17: WHEN the worker reads a merge of two parents (`get_change`, a revset read, `show`), the system shall list each parent's commit id in the order of `parents`.
- R17: WHEN a parent is rewritten by `describe` and the merge is read again, the system shall give the parent's new commit id.
- R17: WHILE a shown change's parent commit is not shown and another commit of the parent's change is a card, the inspector's meta line shall show the parent absent (short change id, muted, "not in the shown graph" tooltip) and shall not link that card.
- R17: WHEN that change's Missing-edge callout reads its hidden parents, the callout shall list the parent's change id with "parent, not in revset".
- R17: WHEN a merge's two parents are commits of one divergent change, one shown and one hidden, the meta line shall link the shown one and show the hidden one absent, and the callout shall list only the hidden one.
- R17: WHILE parents are shown as cards (direct edge or keyed by commit id), the meta line shall link each to its own card; WHILE no `show` entry exists, it shall list the layout's direct parents.

## Implementation Notes

- `parent_commit_ids` is appended as the last field of `table Change` (a new vtable slot; both sides regenerated).
- Stand-ins: `_Details` keeps `_parents` as layout keys and derives each parent's (change id, commit id) from them, `$_commit$key` for a `_keys` card, the key for a `_commitKeyed` card; its per-test `parents` overrides and `ScriptedGraphSource.parentsOf` / `showEntryOf` take (change id, commit id) pairs. The gap tests' `_withMissing` now keeps its base layout's change and commit ids (it dropped them, so every card's ids fell back to its key). The widgetbook sources answer `parents` with `changeIdOf` and `parentCommitIds` with `commitIdOf`; `folders/graph.dart` collects the parent nodes once (it hit `avoid_long_functions` / `avoid_high_cognitive_complexity` with two loops).
- Criterion 3's gap witness keys the shown card by its change id, as jj keys a card that is not divergent (one visible commit of the change): that is the case the change-id lookup got wrong. Change id and commit id differ in every witness fixture.
- Found and deferred (frontmatter): `GraphViewModel.showGap` still finds a parent by its change id.
- Review patches (applied in the main session; the implementer's reply would arrive asynchronously): `_metaParents` uses the `show` entry only while its commit is the node's commit, else the layout's direct parents, so a rewrite whose re-read is pending shows no parent as absent; the inspector stand-in `_Details` answers `show` with the commit id it was asked for (it always said `c<key>`, also after `_commit` moved on or for `hugeStackLayout`'s keys); the criterion 4 and 5 witnesses use a divergent card keyed by its commit id; the widgetbook stand-ins answer a folded stack's parent with its run's newest commit (`fakeShowParents` in `fake_graph_source.dart`, used by both); the worker witness re-reads `show` after the `describe`; two stale comments.

## Plan Change Log

## Review Triage Log

### 2026-12-06 — Review pass
- verdicts: 24 findings — high 0, medium 4, low 14, false 6, maybe-false 0
- findings:
  - `[medium]` `[defer]` (blind-hunter) `GraphViewModel.showGap` still finds hidden parents by change id, so the callout and its Show in all() disagree for the case this story fixes — the story's Boundaries exclude other change-id lookups; already in `deferred:` from implementation (`graph_view_model.dart:432-435`).
  - `[medium]` `[patch]` (blind-hunter) after an operation the old `show` entry stays until the re-read lands, and its parent commit ids, gone after a rewrite, show the parents absent — verified in `_graphChanged` (`_entry` kept when only the op changes); patched: `_metaParents` uses the entry only while `entry.change.commitId == layout.commitIdOf(node)` (a parent rewrite rewrites the child too), else the layout's direct parents; witness "after a rewrite, until jj's show answers again, …" red before the guard.
  - `[false]` `[reject]` (blind-hunter) nothing checks that `parents` and `parentCommitIds` have the same length — both come from one loop in `change_from_commit`, the schema and both generated sides ship together, and every hand-built `Change` states both lists; the mismatch is unreachable.
  - `[low]` `[reject]` (blind-hunter) `_makeChangeBuilder` hard-codes two parent commit ids — its callers pass zero or two parents; the fix adds a parameter for a case no test has.
  - `[low]` `[defer]` (blind-hunter) the widgetbook stand-ins answer `show` from the layout's edges, so Missing parents drop out and an indirect edge names the nearest shown ancestor; the catalogue cannot show this story's case — pre-existing (the edge-based answer predates this change); deferred.
  - `[low]` `[defer]` (blind-hunter) the absent row of a hidden parent whose change is on screen copies a change id that names the shown commit — the story locks the display ("must not change"); a question for Ralph (Copy commit id on that row), deferred.
  - `[low]` `[reject]` (blind-hunter) migrated fixtures with change id = commit id = key (`hugeStackLayout`, `parentsOf` pairs) — they follow their layouts, whose ids are equal; `hugeStackLayout` is shared and the `parentsOf` users exercise `showGap`, which is deferred.
  - `[low]` `[patch]` (blind-hunter) the criterion 5 "divergent parent" test names a card keyed by its change id with a commit id of its own, which jj never builds — patched: the parent is `_div` (key = commit id); it is now red against the baseline lookup.
  - `[low]` `[patch]` (blind-hunter) stale comment `crates/zanshin-jj/src/change.rs:249` (step 4 names only change ids) — patched.
  - `[low]` `[patch]` (blind-hunter) `_Details.entryOf` comment "the ids [_layout] gives its card" does not hold for `_elided` — patched.
  - `[low]` `[reject]` (blind-hunter) the plan's Witnesses number the criteria one higher than the story — a plan-only finding with no code defect; the numbering is corrected anyway.
  - `[false]` `[reject]` (edge-case-hunter) `_metaParents` throws `RangeError` when `parentCommitIds` is shorter — unreachable, as above.
  - `[false]` `[reject]` (edge-case-hunter) `graphGapHiddenParents` swallows a `RangeError` on the same mismatch — unreachable, as above.
  - `[false]` `[reject]` (edge-case-hunter) `mapChangeTable` lets a payload without `parent_commit_ids` through — every `Change` the cdylib writes carries the vector (`change_offset` always sets it).
  - `[low]` `[patch]` (edge-case-hunter) the widgetbook stand-ins answer a folded stack's `stack:` key as a parent commit id, so a stack's child shows its parent absent in the catalogue — patched: `fakeShowParents` maps a stack node to its run's newest member; catalogue smoke test green.
  - `[medium]` `[defer]` (verification-gap, other) `showGap` still looks parents up by change id — same entry as the first row.
  - `[low]` `[reject]` (intent-alignment) the witness is split over the inspector and gaps files instead of one scenario — each half reads its own control at the level of the defect; the inspector's merge has no Missing edge to open.
  - `[low]` `[patch]` (intent-alignment) criterion 4's fixtures key the shown commit by its change id, not as a divergent card — patched with the criterion 5 row's root cause: the inspector merge uses `_div`, the gap test keys its card `cp1`; both red against the baseline.
  - `[low]` `[patch]` (intent-alignment) after the rewrite only `getChange` is re-read, not `show` — patched: the worker witness also re-reads `show(revset:)`.
  - `[low]` `[reject]` (intent-alignment) the "muted" colour of the absent parent is not asserted — `_AbsentParent` is unchanged and shared; the existing outside-parent tests cover it.
  - `[false]` `[reject]` (intent-alignment) C1 cannot be shown because the witnesses need the new field — the witnesses were run red with the field present and the old lookup (`Witnesses` lists each assertion).
  - `[low]` `[reject]` (intent-alignment) the folded-stack test uses equal ids (T12) — same as the `hugeStackLayout` row.
  - `[medium]` `[defer]` (intent-alignment) `showGap` disagrees with the callout — same entry as the first row.
  - `[false]` `[reject]` (intent-alignment) the direct-edge preference is gone — the commit id is exact; no node other than the parent's own can match it.

## Design Notes

- No helper replaces `graphShownParentOf`: with the exact commit id, `layout.indexOfCommitId` is the whole lookup (exact for divergent and hidden cards, finds members of a collapsed stack as `indexOfKey` did). The direct-edge loop only disambiguated change ids and goes with it.
- Lookups pair `parents[i]` with `parentCommitIds[i]`; the two lists come from one loop in Rust, so their lengths match.
- `showEntryOf` in the scripted source takes the parents as change id + commit id pairs (or a parallel list); pick the form that keeps call sites short, but every caller states both ids.

## Verification

**Commands:**
- `cargo test -p zanshin-jj --test it change::` -- expected: pass
- `cargo test -p zanshin-ffi` -- expected: pass (incl. `ffi_abi_doc_sync`)
- `cargo test -p zanshin-mcp` -- expected: pass (it consumes `zanshin-jj`)
- `cargo clippy -p zanshin-jj -p zanshin-ffi -p zanshin-mcp --all-targets -- -D warnings`, `cargo fmt --all --check` -- expected: clean
- `cargo make codegen` then `git status` -- expected: generated files committed, no drift
- `cd packages/zanshin_core && flutter test test/worker/change_test.dart test/ffi/change_test.dart` (build the cdylib first as the package's tests need) -- expected: pass
- `cd app && flutter test test/features/graph/` plus every test file touched -- expected: pass
- `cargo make --allow-private test-core-analyze`, `cargo make --allow-private test-dart-analyze` -- expected: no findings
- `dart format --set-exit-if-changed` on `app` and `packages/zanshin_core` -- expected: no changes

**Manual checks (if no CLI):**
- Catalogue look at the inspector's parent links: deferred to Ralph (no app run in this loop).

**Results (2026-12-06):**
- `cargo test -p zanshin-jj --test it change::` -- pass: 13. Also `--lib` 474, `--test it api_stability` 48, `commit_views::` 34, `revset::` 42 (1 ignored, as before).
- `cargo test -p zanshin-ffi` -- pass: 249 unit, 421 integration.
- `cargo test -p zanshin-mcp` -- builds; the crate has no tests (0 run).
- `cargo clippy -p zanshin-jj -p zanshin-ffi -p zanshin-mcp --all-targets -- -D warnings` -- clean, after fixing `redundant_closure_for_method_calls` and an unused `ControlFlow` in `tests/it/change.rs`.
- `cargo fmt --all --check` -- clean, after `cargo fmt --all`.
- `cargo make codegen` -- ran after the schema change (Rust + Dart accessors regenerated; header and `bindings.dart` unchanged); a second run at the end left the working tree as it was (no drift).
- `cargo make --allow-private test-core` (`packages/zanshin_core`, pinned environment) -- pass: 1252.
- `cargo make test-app` (all of `app`, pinned environment) -- pass: 3424, run again after the last code change.
- `cargo make --allow-private test-dart-analyze`, `test-core-analyze` -- 0 findings each, after moving `entry.change` into a pattern (`prefer_moving_to_variable`) and shortening the widgetbook `show` (`avoid_long_functions`, `avoid_high_cognitive_complexity`, `omit_obvious_local_variable_types`).
- `dart format --set-exit-if-changed` on `app` and `packages/zanshin_core` -- clean, after formatting `graph_gaps_test.dart`.
- Not run, by the gate rule: `cargo make test`, `test-full`, `coverage`; no parity oracle (no jj verb changed).

**Witnesses** (each seen failing without its change; where the test came after the change, the change was taken back for one run):
- Criterion 1, `change::change_on_merge_in_medium_fixture_has_three_parents` (zanshin-jj, field present but not filled) -- "parent commit ids must match oracle in the order of parents", left `[]`, right the three oracle commit ids.
- Criteria 1 and 2, `a_merge_lists_its_parents_commit_ids_in_order_and_a_rewritten_parents_new_one` (`packages/zanshin_core/test/worker/change_test.dart`, real worker, field present but not filled) -- "get_change: the commit ids in the order of parents", Expected the two parents' commit ids, Actual `[]`. The same test reads `show(revset:)` and re-reads the merge after `describe` of its first parent (not `@`).
- Wire, `change::tests::change_to_envelope_conflicted_roundtrips_all_fields` (zanshin-ffi; `change_offset` taken back to `parent_commit_ids: None`) -- panicked at `change.rs:276` "parent_commit_ids must be present".
- Wire, `decodes fully-populated Change with Conflicted state` (`packages/zanshin_core/test/ffi/change_test.dart`; `mapChangeTable` taken back to `const []`) -- Expected `['c0ffee111', 'c0ffee222']`, Actual `[]` (line 69).
- Story criterion 2, inspector "a hidden parent whose change has another, shown commit: plain text, not that commit's link" -- `expect(link, findsNothing)` (`:1688`): Found 1 widget.
- Story criterion 4, inspector "a merge of two commits of one divergent change, one shown, one hidden: the shown one links its card, the hidden one is plain text" (review patch: the shown parent is now the divergent card `_div`, keyed by its commit id) -- red against the baseline lookup at `:1703` (the shown commit is no link: its change id names no card key).
- Story criterion 3, gaps "a stub's callout finds a parent by its commit id a hidden parent whose change is shown elsewhere is listed by its change id" -- Expected `['pchangei']`, Actual `[]` (`:632`).
- Story criterion 4 (callout half), gaps "… of two parents from one change, the shown one is left out and the hidden one listed" (review patch: the shown card is keyed by its commit id `cp1`, as jj keys a divergent card) -- Expected `['pchangei']`, Actual `[]` (`:641`).
- Story criterion 5, inspector "a parent shown under its commit id (a divergent one) links its card with its shown id" (review patch: the parent is `_div`, whose key is its commit id, not a change-id-keyed card with a commit id of its own) -- red against the baseline lookup: `expect(link, findsOneWidget)` found 0 (`:1732`).
- Review patch, inspector "after a rewrite, until jj's show answers again, the link follows the layout's parent" (the meta line drew the old entry's parent commit ids over the new layout) -- red before the `_metaParents` guard: `expect(link, findsOneWidget, reason: "the old entry's parent commit is gone; …")` found 0 (`:1789`). Green against the baseline lookup (the change-id lookup survived a rewrite): the regression was this story's.
- Story criterion 5's other halves are kept by the existing tests (group "Story 10.54", "a merge: the flag, both parents in the meta", "while stale the link follows the layout's parent", the folded-stack link, the gap test "a stub's hidden parents leave out a divergent parent shown under its commit id"), green before and after.
- The review's three baseline witness runs above were one run of `graph_inspector_test.dart` + `graph_gaps_test.dart` with the three `app/lib/src/features/graph/` files checked out at the baseline: 5 failures, exactly these tests; the files were then restored.

**Review patch checks (2026-12-06):**
- `cargo fmt --all --check`, `cargo clippy -p zanshin-jj --all-targets -- -D warnings` -- clean (comment change only).
- `flutter test test/worker/change_test.dart` (`packages/zanshin_core`) -- pass: 5 (the merge test now also re-reads `show` after the `describe`).
- `flutter test test/features/graph/` (`app`) -- pass: 1582 (3 skipped, as before).
- `flutter test test/widgetbook/catalogue_smoke_test.dart` -- pass: 493 (the widgetbook stand-ins changed).
- `cargo make --allow-private test-dart-analyze`, `test-core-analyze` -- 0 findings each (the shared `fakeShowParents` keeps the widgetbook `show` under the length and complexity limits).
- `dart format --set-exit-if-changed` on `app` (lib, test, widgetbook) and the touched `packages/zanshin_core` test -- clean.
- The widgetbook stand-ins' folded-stack parent is catalogue-only: no witness beyond the catalogue smoke test, which builds every use case.

## Auto Run Result

Status: built

**Summary.** `Change` carries its parents' commit ids (`parent_commit_ids`, in the order of `parents`), from `zanshin-jj`'s one construction site through the FlatBuffers schema, the FFI and the Dart bridge (`Change.parentCommitIds`), read fresh with every read. The inspector's meta line and the gap callout find a parent with `layout.indexOfCommitId`; `graphShownParentOf` and its `shortcut:` comment are gone. A parent whose commit is not shown is absent (meta line) or hidden (callout), even when another commit of its change is a card; two parents from one divergent change are told apart. The meta line uses a `show` entry only while it is of the node's commit, so a rewrite whose re-read is pending shows no parent as absent.

**Files changed.**
- `schemas/envelope.fbs`, `crates/zanshin-ffi/src/envelope_generated.rs`, `packages/zanshin_core/lib/src/ffi/envelope_zanshin.ffi_generated.dart` -- `Change.parent_commit_ids` and its regenerated accessors (`cargo make codegen`; header and `bindings.dart` unchanged).
- `crates/zanshin-jj/src/change.rs` -- the field, filled in `change_from_commit`.
- `crates/zanshin-ffi/src/change.rs`, `crates/zanshin-ffi/src/commit_views.rs` -- written by `change_offset`; test literals and round-trip.
- `packages/zanshin_core/lib/src/ffi/change.dart` -- `Change.parentCommitIds`, decoded in `mapChangeTable`.
- `app/lib/src/features/graph/graph_layout.dart` -- `graphShownParentOf` removed.
- `app/lib/src/features/graph/graph_inspector.dart` -- `_metaParents` by commit id, with the entry-of-this-commit guard.
- `app/lib/src/features/graph/graph_gap_callout.dart` -- `graphGapHiddenParents` by commit id.
- Tests: `crates/zanshin-jj/tests/it/{change,api_stability}.rs`, `packages/zanshin_core/test/{ffi,worker}/change_test.dart`, `app/test/features/graph/{graph_inspector,graph_gaps,graph_view_model,graph_view,graph_search_controller}_test.dart`.
- Stand-ins: `app/test/helpers/{scripted_graph_source,fake_undo_timeline}.dart`, `app/widgetbook/graph/fake_graph_source.dart` (`fakeShowParents`), `app/widgetbook/folders/{graph,undo_timeline}.dart`, `app/integration_test/glass_profile_test.dart`.

**Review findings.** 24 findings (thorough review, four lenses): 0 high, 4 medium, 14 low, 6 false. Patched 7 entries (1 medium: the pending re-read after a rewrite; 6 low: the divergent fixtures of criteria 4 and 5, the widgetbook stack parent, the `show` re-read after `describe`, two stale comments). Deferred: `GraphViewModel.showGap`'s change-id lookup (medium, outside the story's Boundaries), the widgetbook stand-ins' edge-only parents (low, pre-existing), a question for Ralph on Copy commit id for an absent parent whose change is on screen (low), and the catalogue look. Rejected: the length-mismatch findings (unreachable: one Rust loop fills both lists, the schema and both generated sides ship together), the `_makeChangeBuilder` constant ids (no caller needs other counts), equal-id fixtures of shared layouts (they follow their layouts), the split of the joined witness (each half reads its control), the unasserted muted colour (`_AbsentParent` unchanged), the C1 doubt (witnesses ran red with the field present), the removed direct-edge preference (the commit id is exact), and the plan's criterion numbering (plan only; corrected).

**Follow-up review recommended:** false (one medium and six low entries patched on a first pass; no high).

**Verification.** Recorded under `## Verification` (Results, Witnesses, Review patch checks): Rust tests, clippy and fmt clean; codegen without drift; `packages/zanshin_core` 1252 and `app` 3424 tests green before the review, the touched suites green after it; both analyze steps 0 findings; dart format clean. Not run by the gate rule: `cargo make test`, `test-full`, `coverage`; no parity oracle (no jj verb changed).

**Residual risks.** `showGap` keeps a parent whose change is shown elsewhere out of the reveal (deferred). The catalogue look at the inspector's parent links is Ralph's. The full gate and the coverage ratchet run at the end of the story loop.
