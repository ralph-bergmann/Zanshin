---
title: "Story 10.27 closing: pin a hunk drag's ghost showing the hunk's symbol"
type: 'chore'
created: '2026-11-26'
status: 'done'
baseline_revision: '72b3b3b2454a60085b2ad3c19510f9bc05d6cea8'
review_loop_iteration: 0
followup_review_recommended: false
context: []
warnings: []
deferred:
  - summary: >-
      No test shows that a drag of more than one hunk drops the hunk's symbol and the ghost falls back to the label.
    evidence: |-
      diffDragOf keeps the symbol only when part != null && what.hunks == 1; the Story 10.27 diffDragOf tests never assert symbol is null for a part drag that carries the whole selection, so removing that guard fails nothing.
    location: >-
      app/lib/src/features/graph/graph_inspector.dart:1239
    severity: low
---

<intent-contract>

## Intent

**Problem:** Story 10.27's run deferred item 1: a part box's drag carries its hunk's `Hunk.symbol` (`_PartBox` passes `view.hunk.symbol`, `inspector_diff_hunk.dart:332`) and the ghost shows `symbol ?? label` (`graph_view.dart:645`), but no test runs that chain end to end — the tests call `diffDragOf(..., symbol:)` directly and the ghost test uses a whole-file payload, so a symbol lost in `_PartBox`, in the inspector's part source or in the ghost layer fails nothing.

**Approach:** One widget test that mounts the inspector together with a `GraphView` on the same `GraphViewModel` (the `GraphView` owns the ghost overlay), drags the part box of a hunk whose symbol is set, and finds the symbol inside the `ZsDragGhost`.

## Boundaries & Constraints

**Always:** test-only change in `app/test/features/graph/graph_inspector_test.dart`; reuse the group's `pump`, `settle`, `hunkBox` and `threeHunks` helpers, extending them only by optional parameters with today's defaults.

**Never:** no production code change; no change to other tests' behaviour.

</intent-contract>

## Code Map

- `app/lib/src/features/graph/inspector_diff_hunk.dart:294-332` -- `_PartBox` wraps the part checkbox in `view.partSource?.call(keys, view.hunk.symbol, box)`.
- `app/lib/src/features/graph/graph_view.dart:276-296` -- `dragChanged` inserts `_GraphDragGhostLayer` on the overlay when `drag.ghost` is set; `:641-653` the diff ghost's `label: symbol ?? graphDiffLabel(...)`.
- `app/test/features/graph/graph_inspector_test.dart:577-627` -- `pump`: builds `GraphViewModel graph` and mounts only `GraphInspector` inside `shellHost`; no `GraphView`, so no ghost today.
- `app/test/features/graph/graph_inspector_test.dart:3121-3153` -- `threeHunks` (hunk 2 = section `k2`, a one-part hunk); `hunk(...)` (`:431`) already takes `symbol`.
- `app/test/features/graph/graph_inspector_test.dart:3357-3362` -- existing part-box drag (`hunkBox(1)`, move 6 px, payload `m.txt:5`); mirror it.
- `app/test/features/graph/graph_drag_test.dart:1216-1236` -- existing whole-file ghost test: `find.descendant(of: find.byType(ZsDragGhost), matching: find.text(...))`.

## Tasks & Acceptance

**Execution:**
- `app/test/features/graph/graph_inspector_test.dart` -- add `bool withGraph = false` to `pump` (when true, a `GraphView(model: graph)` fills the host behind the inspector); add `String? symbol` to `threeHunks` for its second hunk; add a testWidgets case in the Story 10.26 group: `m.txt` with `symbol: 'fn two'` on hunk 2, `pump(withGraph: true)`, drag `hunkBox(1)` past 5 px, expect the `ZsDragGhost` to contain `fn two` and not the plain label; Esc ends the drag -- pins the symbol from `_PartBox` to the ghost.

**Acceptance Criteria:**
- Given the inspector beside a graph view, with `m.txt`'s second hunk carrying the symbol `fn two`, when that hunk's part box is dragged past the threshold, then the drag ghost shows `fn two` (dropping `view.hunk.symbol` in `_PartBox` or `symbol ??` in the ghost makes the test fail).

## Spec Change Log

## Review Triage Log

### 2026-11-26 — Review pass
- verdicts: 9 findings — high 0, medium 0, low 4, false 5, maybe-false 0 (verification-gap layer reported no gaps)
- findings:
  - `[false]` `[reject]` (blind) the negative label check hard-codes English, so another locale would make it vacuous — `shellHost` resolves English: sibling ghost tests assert `_en.dragHintDiff` through the same host (`graph_drag_test.dart:1235`); the positive `fn two` check is the pin either way.
  - `[low]` `[patch]` (blind) no end-to-end test of the ghost's fallback for a part whose hunk has no symbol — the test now also drags `hunkBox(0)` (k1, no symbol) and expects the label, not `fn two`.
  - `[false]` `[reject]` (blind) a whole-file drag could leak the hunk's symbol into the ghost untested — the file row's drag source calls `diffDragOf(path)` with no symbol at all, and `diffDragOf` keeps it only when `part != null` (`graph_inspector.dart:1239`); there is nothing to leak.
  - `[low]` `[defer]` (blind) the "one hunk only carries the symbol" rule (`what.hunks == 1`, `graph_inspector.dart:1239`) has no test — pre-existing gap in Story 10.27's `diffDragOf` tests, not the ghost chain this item names; deferred and mirrored into deferred-work.md.
  - `[low]` `[patch]` (blind) the `withGraph` comment says GraphView owns the overlay; the overlay comes from `shellHost` — reworded to "it inserts the drag ghost into the overlay".
  - `[false]` `[reject]` (blind) the dropped state's ghost (`_payload ?? _dropped`) is not shown to keep the symbol — `_dropped` is the same `GraphDiffDrag` object and the ghost layer reads the same `symbol` field from it (`graph_view.dart:641-645`); no separate path can lose it.
  - `[low]` `[defer]` (edge-case) a symbol-bearing part dragged while its file holds picks (more than one hunk) never shows the ghost falling back — same root cause as the `what.hunks == 1` row above; same deferral.
  - `[low]` `[patch]` (edge-case) the symbol-less part's fallback is never checked — same root cause and fix as the fallback row above.
  - `[false]` `[reject]` (intent-alignment) the test drags only one of `_PartBox`'s two build sites (`inspector_diff_hunk.dart:799`, `:946`) and runs in a hand-built Stack, not the app shell — both sites build the same `_PartBox`, whose `build` passes `view.hunk.symbol` (`:332`); the item's ledger asks for exactly a GraphView-plus-inspector widget test. Otherwise the auditor found the diff implements the item's only defensible reading (test-only).

## Verification

**Commands:**
- `flutter test test/features/graph/graph_inspector_test.dart` (in `app/`) -- expected: all pass.
- `cargo make --allow-private test-dart-analyze` -- expected: clean.
- `dart format --set-exit-if-changed test/features/graph/graph_inspector_test.dart` (in `app/`) -- expected: 0 changed.

## Auto Run Result

Status: done

**Items:**
1. fixed (e6bbbafb54410928d81cc389e787137256e2f5d7) — real: no test ran a part-box drag through to the ghost. `graph_inspector_test` can now mount a `GraphView` behind the inspector (`pump(withGraph: true)`); a new case drags the part box of `m.txt`'s second hunk (symbol `fn two`) and finds `fn two` in the `ZsDragGhost`, not the label, then drags the symbol-less first hunk and finds the label. No production code changed.

**Files changed:**
- `app/test/features/graph/graph_inspector_test.dart` — `pump(withGraph:)`, `threeHunks(symbol:)` and the new test case.

**Review:** 2 low entries patched (the symbol-less fallback, found by two layers; the `withGraph` comment wording). 1 low entry deferred and mirrored into deferred-work.md: no test pins that a drag of more than one hunk drops the symbol (`graph_inspector.dart:1239`, pre-existing, outside this item). 5 rejected as false (locale of the negative check, whole-file symbol leak, dropped-state ghost, the two `_PartBox` sites and the harness; reasons in the triage log). Follow-up review: false (patched: 0 high, 0 medium, 2 low).

**Verification (targeted, per the run's gate rule; no `cargo make test`):**
- `flutter test test/features/graph/graph_inspector_test.dart` (in `app/`) — 195 passed, before and after the review patches.
- Mutation check (implementer): with `view.hunk.symbol` replaced by `null` in `_PartBox` the new test failed ("Found 0 widgets with text 'fn two'"); reverted.
- `cargo make --allow-private test-dart-analyze` — 0 findings in code changed after `b07be97b`.
- `dart format --set-exit-if-changed test/features/graph/graph_inspector_test.dart` — 0 changed.

**Residual risk:** the drag's look in the running app is still unchecked (already in deferred-work.md under Story 10.27).
