---
title: 'Story 14.48 closing run: Show in all() finds a hidden parent by its commit id, the catalogue inspector reads real parents'
type: bugfix
ticket: ''
created: '2026-12-06'
status: built
baseline_revision: 'de38b8ea0771f8d3222475954eb9c45218d99d7c'
route: oneshot
route_source: auto
risk: low
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context: []
warnings: []
deferred: []
---

<intent-contract>

## Intent

**Problem:** Story 14.48 deferred two items. (1) `GraphViewModel.showGap` keeps a `show` parent as hidden only when `old.indexOfKey(changeId)` finds nothing, and keeps it open and reveals it by its change id. A hidden parent whose change has another, shown commit (a rewritten change: the shown commit is keyed by the change id) is left out of `keepOpenKeys` and the reveal falls back to the gap's child, while the gap callout (Story 14.48) lists it. A hidden divergent parent is listed, but keyed by its change id, which names no node in `all()` (jj keys a divergent commit by its commit id), so it is neither kept open, revealed nor flashed. (2) The catalogue's inspector stand-in `_DemoDetails.show` (`app/widgetbook/folders/graph.dart`) answers parents from the shown layout's edges: `design-default`'s Missing parent of `wqnwkozp` drops out and an Indirect edge would name the nearest shown ancestor, so the catalogue never shows an absent parent in the meta line. `FakeGraphSource.show` already reads `design-all`, which holds every parent, so it follows jj's rule.

**Approach:**
1. `showGap` finds hidden parents as the callout does, `old.indexOfCommitId(parentCommitIds[i]) == null`, and keeps each one's change id and commit id. `keepOpenKeys` carries both (by the key rule exactly one names the parent's node: the change id for a plain commit, the commit id for a hidden or divergent one). `_gapLanding` finds each start with `layout.indexOfCommitId(commit)`, exact for every kind of commit. The reveal set before landing is the first hidden parent's commit id, so a parent `all()` lacks never reveals another commit of its change.
2. `_DemoDetails.show` reads the parents from `_allParents()` (the `design-all` recording, as `FakeGraphSource.parentsLayout` does) with `fakeShowParents`, change ids and commit ids from that layout. Story 14.48's exact case (another commit of the parent's change on screen) needs a divergent or rewritten change, which the recordings do not have; its meta-line look is the same as any absent parent's, which the catalogue now shows.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Change Story 14.48's code only as far as an item needs. No new recordings and no made-up divergent commits in the catalogue. No Rust, FFI or schema change.

</intent-contract>

## Implementation Notes

Oneshot: two small items, about 100 changed lines over four files (`app/lib/src/features/graph/graph_view_model.dart`, `app/test/features/graph/graph_view_model_test.dart`, `app/widgetbook/folders/graph.dart`, `app/test/widgetbook/catalogue_smoke_test.dart`).

Witnesses to write first (red before the change):
- View model, group "Story 10.19: Show in all()": (a) a rewritten parent: the shown layout keys `pchange` (commit `pnew`), the gap child `c`'s `show` parent is (`pchange`, `pold`), `all()` lacks `pold`: the `all()` request keeps `pold` open and the reveal is not `pchange`. (b) a divergent parent: the shown layout has `p1` keyed by its commit id (change `pchange`), the parent is (`pchange`, `p2`), `all()` has `p2` keyed `p2`: `keepOpenKeys` holds `p2`, the reveal is `p2`, `p2` flashes.
- Catalogue smoke test: `graph/floating-shell/controls`, select `wqnwkozp`: `inspector-parent-0` is plain text `ttnlkwrs` with the tooltip "Parent ttnlkwrs is not in the shown graph".

Implementation:
- Item 1 verified real. Divergence is repo-wide (`TopologyMeta.divergent`: the change id resolves to more than one visible commit), so the change-id lookup goes wrong in two ways: a rewritten parent (a hidden card's older parent commit, its change's visible commit keyed by the change id) is dropped from `hidden`; a hidden divergent parent stays in `hidden`, but under its change id, which names no node in `all()` (jj keys it by its commit id), so it was neither kept open, revealed nor flashed. `showGap` now keeps `(change, commit)` pairs found with `old.indexOfCommitId`; `keepOpenKeys` carries both ids (`buildStackInput` resolves only the one the key rule allows, the other names nothing); `_gapLanding` finds starts with `layout.indexOfCommitId`; the reveal set before landing is the first hidden parent's commit id. In real jj `all()` holds no hidden commit, so for a rewritten parent "Show in all()" keeps nothing useful open and reveals nothing; the change makes sure it no longer reveals the parent's other, shown commit.
- Item 2 verified real for `_DemoDetails.show` (the catalogue inspector): it answered the shown layout's edges, so `design-default`'s Missing parent of `wqnwkozp` (`ttnlkwrs`, change id `rtmswzvk` in the recordings) dropped out. It now reads the parents from `design-all` through the new `_realParents` helper (no parents for a commit `design-all` lacks, such as a stack node's synthetic id). `FakeGraphSource.show` already reads `design-all` (`parentsLayout`), which has no Missing or Indirect edge (`goldens/design/design-all.json`), so it is unchanged. The recordings hold no divergent or rewritten change, so Story 14.48's exact case (another commit of the parent's change on screen) stays out of the catalogue; its meta-line look is the same as the absent parent now shown.
- The witness first expected the key `ttnlkwrs`; the meta line shows the change id, which the recordings derive separately (`rtmswzvk`), so the expectation was corrected to the change id.
- A helper `_realParents` keeps `_DemoDetails.show` within the 50-line `avoid_long_functions` limit.

Files: `app/lib/src/features/graph/graph_view_model.dart`, `app/test/features/graph/graph_view_model_test.dart`, `app/widgetbook/folders/graph.dart`, `app/test/widgetbook/catalogue_smoke_test.dart`.

## Plan Change Log

## Review Triage Log

### 2026-12-06 — Review pass
- verdicts: 22 findings — high 0, medium 0, low 15, false 7, maybe-false 0 (the intent-alignment lens's divergences a–f are counted as findings)
- findings:
  - `[low]` `[patch]` (blind-hunter) a rewritten parent's change id in `keepOpenKeys` resolves in `all()` to the change's other, visible commit and forces its run open. — Patched: the change id goes to `keepOpenKeys` only while the shown layout keys no node by it. New assertion `isNot(contains('pchange'))` in the rewritten-parent test, red before the patch (`Expected: not contains 'pchange' Actual: Set:['pold', 'pchange']`, graph_view_model_test.dart:1741).
  - `[low]` `[reject]` (blind-hunter) a hidden (rewritten) parent that `all()` lacks ends with nothing revealed. — True, but no fix helps: a visible child's parents are all visible, so this parent's child is itself hidden and `all()` lacks it too; the old fallback to the gap's child revealed a key that named nothing as well. Recorded under Auto Run Result.
  - `[false]` `[reject]` (blind-hunter) `_DemoDetails.show`'s merge flag and file count read the shown layout while the parents come from design-all. — `parentCountOf` is the commit's real parent count, Missing parents included (graph_layout.dart:85), the same in both recordings; the flag and the parent list agree.
  - `[false]` `[reject]` (blind-hunter) the two catalogue `show` fakes disagree (`indexOfKey` vs `indexOfCommitId`, throw vs empty), so key-versus-commit-id cases go wrong in the catalogue's "Show in all()". — In the recordings the commit id is the key (`RecordedGraphLayout.commitIdOf` falls back to the key, recorded_graph_layout.dart:264), so no such case exists; `FakeGraphSource.show` is unchanged.
  - `[low]` `[reject]` (blind-hunter) the hidden-parent filter is written twice (`showGap` and `graphGapHiddenParents`). — Two three-line loops over different layouts, tied by a comment; a shared helper would reach into Story 14.48's callout code beyond what item 1 needs.
  - `[low]` `[patch]` (blind-hunter) the record type is spelled out four times. — Patched: private `typedef _HiddenParent`.
  - `[low]` `[patch]` (blind-hunter) the `keepOpenKeys` and `_gapLanding` loops are hard to read. — Patched with the typedef: plain `for (final _HiddenParent p in …)` loops.
  - `[low]` `[patch]` (blind-hunter) no test pins the ordinary case (a visible parent keyed by its change id, whose commit id differs). — Patched: new test "a Missing parent keyed by its change id is kept open by it, found by its commit id, revealed and flashed" (pins existing behaviour; green).
  - `[low]` `[patch]` (blind-hunter) the rewritten-parent test checks neither the flash nor the stray keep-open key. — Patched: `expect(model.flash.value, isNull)` and the keep-open assertion above.
  - `[low]` `[patch]` (edge-case-hunter) same as the first blind-hunter row (stray change id in `keepOpenKeys`). — Same patch.
  - `[low]` `[reject]` (edge-case-hunter) every hidden parent missing from the landed layout leaves the reveal on a key naming nothing; fall back to the gap's child. — Same as the second blind-hunter row: the child is missing from `all()` too.
  - `[false]` `[reject]` (edge-case-hunter) `parentCommitIds` shorter than `parents` throws a RangeError. — The one producer (`zanshin-jj`'s `Change` construction, Story 14.48) always writes `parent_commit_ids` in the order and length of `parents`; the callout indexes the same way.
  - `[low]` `[patch]` (edge-case-hunter) the rewritten-parent test leaves the stray `pchange` keep-open key unchecked. — Same patch as the keep-open row.
  - `[low]` `[patch]` (edge-case-hunter) `_DemoDetails`'s doc still says "the layout's direct parents". — Patched: "`jj show`'s real parents (from design-all)".
  - `[low]` `[patch]` (verification-gap) no test covers an ordinary hidden parent whose change id, commit id and key differ. — Same new test as above.
  - `[low]` `[patch]` (verification-gap, other) the stray change-id keep-open key on the rewritten parent's other commit is unpinned. — Same patch as the keep-open row.
  - `[low]` `[reject]` (intent-alignment a) for the item's literal case (a rewritten parent) the visible result in real jj is the same before and after; the real change is in the divergent case. — True and recorded under Auto Run Result; nothing better is reachable because `all()` holds no hidden commit.
  - `[false]` `[reject]` (intent-alignment b) the witnesses are view-model tests, not a tap on the callout's button. — The defect is in the model's request (`keepOpenKeys`) and reveal, which no control shows; the canvas callout only calls `showGap`. The red assertions are `contains('pold')`, `contains('p2')` and the keep-open one, not `isNot('pchange')`.
  - `[low]` `[reject]` (intent-alignment c) item 2's change is in `_DemoDetails`, not `fake_graph_source.dart`, and Story 14.48's exact case stays out of the catalogue. — `FakeGraphSource.show` already reads design-all, which has no Missing or Indirect edge; the exact case needs a divergent or rewritten change the recordings lack. Recorded under Auto Run Result.
  - `[false]` `[reject]` (intent-alignment d) the catalogue witness selects through `model.select`, not a tap. — The defect is in the meta line's content, which the test reads from the control; selection is not under test.
  - `[false]` `[reject]` (intent-alignment e) the inspector's parents and merge flag can come from different layouts. — Same refutation as the merge-flag row.
  - `[false]` `[reject]` (intent-alignment f) the Auto Run Result, the Witnesses list and the item outcomes are missing. — Written at Finalize, after this diff was taken.

## Verification

**Commands:**
- `cd app && flutter test test/features/graph/graph_view_model_test.dart test/features/graph/graph_gaps_test.dart test/widgetbook/catalogue_smoke_test.dart` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` -- expected: no findings
- `cd app && dart format --set-exit-if-changed lib test widgetbook` -- expected: exit 0

**Checks run (final tree):**
- `flutter test test/features/graph/graph_view_model_test.dart test/features/graph/graph_gaps_test.dart test/features/graph/graph_search_controller_test.dart test/features/graph/graph_view_test.dart test/features/graph/graph_inspector_test.dart test/widgetbook/catalogue_smoke_test.dart` (in `app/`) -- 980 passed.
- `cargo make --allow-private test-dart-analyze` -- 0 findings (one `avoid_long_functions` finding on `_DemoDetails.show` along the way, fixed with the `_realParents` helper).
- `dart format --set-exit-if-changed lib test widgetbook integration_test` (in `app/`) -- 0 changed.
- No Rust, FFI or schema change: no cargo checks, codegen or parity oracle needed. The full gate was not run (gate rule).

**Witnesses:**
- `graph_view_model_test.dart` "Story 10.19: Show in all() a hidden parent whose change has another, shown commit is kept open by its commit id, and that other commit is not revealed" -- before the change: `Expected: contains 'pold'` (`:1740`); before the review patch: `Expected: not contains 'pchange' Actual: Set:['pold', 'pchange']` (`:1741`).
- `graph_view_model_test.dart` "Story 10.19: Show in all() a hidden divergent parent is kept open, revealed and flashed by its commit id" -- `Expected: contains 'p2' Actual: Set:['pchange']` (`:1770` at the time).
- `catalogue_smoke_test.dart` "graph/floating-shell/controls: the inspector's meta line shows a Missing parent as not in the shown graph, as jj show names it" -- with the `_DemoDetails` change taken back: `Bad state: No element` at `tester.widget<Text>(parent)` (`:329`), no `inspector-parent-0`.
- "a Missing parent keyed by its change id is kept open by it, found by its commit id, revealed and flashed" pins unchanged behaviour (green before and after).

## Auto Run Result

Status: built

**Items:**
1. Fixed (aaacc62d2c16f118b85d452e7220b7bb84620ccf). `showGap` finds hidden parents by commit id, as the callout does, and `_gapLanding` finds them in `all()` by commit id. `keepOpenKeys` carries the commit id and the change id, the change id only while the shown layout keys no other commit of that change. Effect in real jj: a hidden divergent parent is now kept open, revealed and flashed (before, its change id named nothing in `all()`). For the item's literal case, a rewritten parent (an older commit whose change's newer commit is shown), "Show in all()" now lists the same parent as the callout and no longer opens the newer commit's run, but nothing is revealed: jj's `all()` holds no hidden commit, and the gap's child is hidden too.
2. Fixed (aaacc62d2c16f118b85d452e7220b7bb84620ccf) for the stand-in that was wrong, rejected for the rest. `_DemoDetails.show` (the catalogue inspector) answered the shown layout's edges; it now reads `jj show`'s real parents from design-all, so the catalogue shows `wqnwkozp`'s Missing parent as "not in the shown graph". `FakeGraphSource.show` / `fakeShowParents` already read design-all, which has no Missing or Indirect edge, so that part of the claim is false and the file is unchanged. Story 14.48's exact case (another commit of the parent's change on screen) is rejected for the catalogue: it needs a divergent or rewritten change, which the recordings do not have, and its meta-line look is the same as the absent parent now shown.

**Files changed:**
- `app/lib/src/features/graph/graph_view_model.dart` -- `showGap`, `_gapLanding` and `keepOpenKeys` work by commit id; `_HiddenParent` typedef.
- `app/test/features/graph/graph_view_model_test.dart` -- three "Show in all()" tests (rewritten parent, ordinary parent with distinct ids, divergent parent).
- `app/widgetbook/folders/graph.dart` -- `_DemoDetails.show` reads parents from design-all (`_realParents`); doc updated.
- `app/test/widgetbook/catalogue_smoke_test.dart` -- the catalogue witness for the absent parent in the meta line.

**Review:** 22 findings; 6 entries patched (all low: the stray change-id keep-open key, the typedef and loops, the ordinary-case test, the test assertions, the stale doc); 0 deferred; rejected: 3 low (unreachable reveal for a hidden parent `all()` lacks, the duplicated filter, item 2's divergent case without recordings) plus intent-alignment a and c as recorded, and 7 false (merge flag, fake disagreement, RangeError, witness surface, selection by `select`, missing result section). Follow-up review recommended: false (no high, no medium patched).

**Residual risks:** a rewritten parent's "Show in all()" still reveals nothing; that is jj's `all()` semantics, not a defect this run can fix.
