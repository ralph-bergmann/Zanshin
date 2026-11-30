---
title: 'Story 13.6 closing run — a committed golden for the line router'
type: 'chore'
created: '2026-11-30'
status: 'done'
baseline_revision: 'd1d6fdeb50d8e2b7123ab65628bc7679c0efb42e'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-13-context.md'
  - '{project-root}/_bmad-output/project-context.md'
warnings: []
deferred: []
---

<intent-contract>

## Intent

**Problem:** Item 1 of Story 13.6's deferred list: the line router (`RouteClasses` + `RouteGeometry`) has no committed byte-exact golden. `router_test.dart` checks invariants, a few exact points on small grids and upper bounds on the fuzz cases, so a changed tie-break that keeps the invariants passes. Worse than the ledger says: `router_cli check` prints only counts (point-count histogram, reports, card hits), so Story 13.6's "byte-identical `check` output" proved equal counts, not equal routes.

**Approach:** Pin the router's full output by FNV-1a 64 hash and byte length, as the layout goldens do for the fuzz cases. A test support file builds a canonical byte form of every output array of `RouteClasses` and `RouteGeometry`, and the digests of all golden cases (the router test's recordings at every card size of the line gate, both modes; the 100 layout fuzz cases at the default card size, both modes). A new `router_cli goldens` command writes them to a committed `expected.json`; a new test compares. The goldens are produced from the current tree and checked equal to the same computation at `b4aa7c01` (before Story 13.6), so Story 13.6's identity claim is proven for the real output.

## Boundaries & Constraints

**Always:**
- The canonical bytes cover every public output array and count of `RouteClasses` (`maxRow`, `columns`, `unit`, `slots`, `deep`, `firstParents`, `goesOn`, `columnStarts`, `columnNodes`, `columnPos`) and `RouteGeometry` (`pointStarts`, `points`, `portStarts`, `portXs`, the `vertical*` and `horizontal*` run arrays, `behindEdges`, `sharedEdges`, `behindCards`, `sharedStretches`, `tightFans`, `unavoidableCrossings`, `unsettledPorts`), each array prefixed by its length, in a fixed order. Doubles go in as their exact 64-bit pattern.
- Hash = the existing `fnv1a64Hex` (`test/graph_layout/support/spec_json.dart`); goldens file format follows `goldens/fuzz/expected.json` (`fnv1a64`, `bytes` per entry).
- One source of truth for the router test's recordings, card sizes and helpers: move `_Recording`, `_recordings`, `_parentCounts`, `_route` and the line gate's card-size list out of `router_test.dart` into the new support file (public names) and use them from both tests and the CLI. No test's expectation changes.
- The goldens are regenerated only by `router_cli goldens`; `test/graph_layout/goldens/README.md` documents it.
- Every touched file lists no analyzer finding; `dart format` the touched files.

**Never:** Change `lib/` (router, layout, any product code), an existing golden, or an existing test's assertions. Read a file outside `packages/zanshin_core` from a test. Add an `// ignore`, `ignore_for_file` or `exclude`. Pin the 13.6 deferred item 2 (invalid-handle log text) — not in this run.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Unchanged router | current tree | `router_golden_test` passes | — |
| Changed tie-break, invariants kept | any edit that moves one point, port or run | the test fails naming the case key(s) whose digest differs | — |
| Regenerate | `dart run benchmark/router_cli.dart goldens` from `packages/zanshin_core` | rewrites `test/graph_layout/goldens/router/expected.json`, exit 0 | extra arguments → usage error, exit 2 |

</intent-contract>

## Code Map

- `packages/zanshin_core/test/graph_layout/router_test.dart` -- `_Recording` typedef (:868), `_recordings` (:910), `_parentCounts` (:947), `_route` (:955); the line gate's card-size list (:624-631) and its users (:361-388, :588, :620-655). These move to the support file; call sites switch to the public names.
- `packages/zanshin_core/test/graph_layout/support/router_scan.dart` -- existing support for the router tests and `router_cli` (pattern for a public support file shared with `benchmark/`).
- `packages/zanshin_core/test/graph_layout/support/spec_json.dart:391` -- `fnv1a64Hex`; `parseSpecInput`, `parseSpecStackRequest`.
- `packages/zanshin_core/test/graph_layout/golden_test.dart:98-113` -- the layout fuzz-hash test to mirror; `goldens/fuzz/cases.jsonl` (100 inputs) is the fuzz input set.
- `packages/zanshin_core/lib/src/graph_layout/route_classes.dart:303-670` -- `RouteClasses`, `RouteMetrics`, `RouteGeometry` public fields (read-only).
- `packages/zanshin_core/benchmark/router_cli.dart` -- add the `goldens` command (`_usage`, the `switch` in `main`); it already imports `test/graph_layout/support/`.
- `packages/zanshin_core/test/graph_layout/goldens/README.md` -- add a `router/` entry.

## Tasks & Acceptance

**Execution:**
- `packages/zanshin_core/test/graph_layout/support/router_cases.dart` (new) -- the moved recordings/helpers/card sizes, `routeBytes(RouteGeometry)` and `routerDigests()` (case key → `{fnv1a64, bytes}`) -- shared by the test and the CLI.
- `packages/zanshin_core/test/graph_layout/router_test.dart` -- delete the moved helpers, import the support file, rename call sites -- one source of truth.
- `packages/zanshin_core/benchmark/router_cli.dart` -- `goldens` command writing `test/graph_layout/goldens/router/expected.json`, one entry per line, keys in case order -- reproducible regeneration.
- `packages/zanshin_core/test/graph_layout/goldens/router/expected.json` (generated) -- the committed digests.
- `packages/zanshin_core/test/graph_layout/router_golden_test.dart` (new) -- compares `routerDigests()` with the committed file; a second test that one moved point changes the digest -- the pin and its sanity check.
- `packages/zanshin_core/test/graph_layout/goldens/README.md` -- document `router/` and its regeneration.

**Acceptance Criteria:**
- Given the current tree, when `cargo make --allow-private test-core` runs, then every test passes, the count is the baseline plus the new golden tests, and `router_golden_test` covers 216 recording entries (6 recordings × 2 modes × 18 card sizes) and 200 fuzz entries.
- Given the same digest computation run on a `b4aa7c01` worktree, when its output is compared with the committed `expected.json`, then they are identical.
- Given `cargo make --allow-private test-core-analyze` and `dart format --set-exit-if-changed packages/zanshin_core`, then both report nothing.

## Spec Change Log

## Review Triage Log

### 2026-11-30 — Review pass
- verdicts: 21 findings — high 0, medium 0, low 12, false 9, maybe-false 0
- findings:
  - `[low]` `[patch]` (blind) the digest assertion gives no hint how to regenerate after an intended change — added a `reason:` naming `dart run benchmark/router_cli.dart goldens` and asking for a review first.
  - `[low]` `[reject]` (blind) the goldens use host byte order, unchecked — Zanshin is macOS-only (arm64 and x64, little-endian) and `routeBytes`' doc says so; no supported host can meet it.
  - `[low]` `[reject]` (blind) `router_cli goldens` run outside `packages/zanshin_core` crashes with exit 255 instead of exit 2 — a developer tool; the exception names the missing path and the README says where to run it; the fix is a new guard.
  - `[false]` `[reject]` (blind) only a `points` change is proven to reach the digest — every listed field is in `routeBytes`, and dropping one changes the bytes of every case, so the golden test fails on it.
  - `[low]` `[reject]` (blind) the field list is hand-maintained, a future output array would be left out — Dart has no reflection here; new router output arrays are rare and a review sees them.
  - `[low]` `[reject]` (blind) case keys omit `pad`, fuzz keys omit the card size — no case varies `pad`, the fuzz size is fixed and documented; a collision would fail the length check loudly.
  - `[low]` `[reject]` (blind) `router_test.dart` keeps its own `_goldens` constant — the same per-file constant exists in `golden_test.dart`; the path is fixed by the package layout.
  - `[low]` `[reject]` (blind) the golden test routes the cases a second time — the whole `zanshin_core` suite ran in about 5 minutes before and after; the router part is seconds.
  - `[low]` `[reject]` (blind) no CLI test for the success path — the test compares the committed file with `routerGoldensJson`, the writer `goldens` uses; a write test would need a settable output path.
  - `[false]` `[reject]` (blind) the spec paperwork is missing from the diff — written and committed at Finalize.
  - `[low]` `[reject]` (blind) `bytes` adds little for the recordings — true and harmless; it guards array counts, as for the layout goldens.
  - `[low]` `[reject]` (edge) `goldens` from another cwd raises an uncaught `FileSystemException` — same as the blind row above.
  - `[low]` `[reject]` (edge) a failed write crashes with a stack trace — a developer tool on a writable checkout; the trace names the cause.
  - `[false]` `[reject]` (edge) the sanity test throws `RangeError` if the first recording has no point — the recording is a committed fixture with routed edges (its digest is 4479 bytes), and a `RangeError` still fails the test.
  - `[false]` `[reject]` (verification-gap, not checked) `Process.runSync` with a relative path may fail when the coverage step starts the suite elsewhere — every golden test already reads `test/graph_layout/goldens/…` relative to the package root, so the suite always runs there.
  - `[false]` `[reject]` (intent) the diff pins `routeBytes`, not `router_cli check` output — `check` prints counts computed only from `RouteClasses`/`RouteGeometry` fields that `routeBytes` hashes, so pinning them pins `check`; a counts golden would miss a tie-break that keeps the counts.
  - `[low]` `[reject]` (intent) `fixtures/tiny-all` is not a case — the router test never used it; three commits leave no tie-break to pin.
  - `[false]` `[reject]` (intent) `RouteGeometry.bridges` is not hashed — it is a window query over the hashed run arrays, and `per_window_bridges_equal_the_all_pairs_oracle_on_random_grids_and_windows` compares it exactly with an all-pairs oracle.
  - `[false]` `[reject]` (intent) `route_classes.dart` untouched although listed — the item is a test gap; no product change is needed.
  - `[false]` `[reject]` (intent) host byte order is a portability bound — descriptive; same as the blind row.
  - `[false]` `[reject]` (intent) the per-item result and deferred-work mirroring are not in the diff — written at Finalize; this run defers nothing new, so `deferred-work.md` gets no entry.

## Design Notes

Host byte order for the typed-array bytes is acceptable: Zanshin is macOS-only (arm64 and x64, both little-endian). Case keys read like `stacks/design-default.json compact W160 H40 gapX56 gapY48` and `fuzz 17 free`, so a failing diff names the case.

## Verification

**Commands** (story-loop gate rule: no `cargo make test` / `test-full` / `coverage`):
- `cargo make --allow-private test-core` -- expected: all pass.
- `cargo make --allow-private test-core-analyze` -- expected: 0 findings.
- `dart format --set-exit-if-changed packages/zanshin_core` -- expected: no change.
- In a `git worktree add <scratch>/base b4aa7c01` with the new support file and `router_cli.dart` copied in: `dart run benchmark/router_cli.dart goldens`, then `cmp` its `expected.json` with the committed one -- expected: identical.

## Auto Run Result

Status: done (2026-11-30, one review pass, one patch).

**Items.**
1. Fixed (a23f2ca79758dcb4d27d344180e7e9f06331a818). The item was real and larger than filed: `router_cli check` prints only counts, so Story 13.6's byte-compare of its output proved equal counts, not equal routes. The router's full output is now pinned by a committed golden, and the digests equal the same computation at `b4aa7c01`, so 13.6's identity claim now holds for the full output.

**Summary.** A test support file serializes every output array and report count of `RouteClasses` and `RouteGeometry` (`routeBytes`) and hashes it with the existing FNV-1a 64. `routerDigests()` covers 416 cases: the router test's 6 recordings × 2 modes × 18 line-gate card sizes, and the 100 layout fuzz cases × 2 modes at W 240, H 62. `router_cli goldens` writes them to `goldens/router/expected.json`; `router_golden_test.dart` compares digests and the file text and checks the CLI's argument error. No product code changed.

**Files changed** (under `packages/zanshin_core/`).
- `test/graph_layout/support/router_cases.dart` (new) — recordings, parent counts, `routeGrid` and the line-gate card sizes moved from `router_test.dart`; `routeBytes`, `routeDigest`, `routerDigests`, `routerGoldensJson`, `routerGoldensPath`.
- `test/graph_layout/router_test.dart` — uses the moved helpers; no assertion changed.
- `test/graph_layout/router_golden_test.dart` (new) — 3 tests: digests and file text equal the golden; one moved point changes the hash; `goldens extra` exits 2.
- `benchmark/router_cli.dart` — `goldens` command.
- `test/graph_layout/goldens/router/expected.json` (generated) — 416 digests.
- `test/graph_layout/goldens/README.md` — the `router/` entry and how to regenerate it.

**Review breakdown.** 21 findings: 12 low, 9 false. Patched: 1 low (the digest assertion names the regenerate command; applied directly, since a resumed implementer's reply cannot be awaited in this unattended run). Deferred: none, so `deferred-work.md` gets no new entry. Rejected with reasons in the triage log: 11 low (host byte order, `goldens` outside the package dir and a failed write, the hand-kept field list, keys without `pad`, a second `_goldens` constant, double routing cost, no CLI success-path test, `bytes` adding little, `tiny-all` not a case) and 9 false. Patched counts by verdict: high 0, medium 0, low 1. Follow-up review recommendation: false.

**Verification** (targeted, per the loop's gate rule; no full gate):
- `cargo make --allow-private test-core`: 1229 passed (1226 before, plus the 3 new tests), before and after the patch.
- `cargo make --allow-private test-core-analyze`: `dart analyze: 0 findings.`, after the patch.
- `dart format --set-exit-if-changed packages/zanshin_core`: 0 changed, after the patch.
- `b4aa7c01` worktree with the new support file and `router_cli.dart` copied in, `dart run benchmark/router_cli.dart goldens`, `cmp` with the committed `expected.json`: identical (implementer's run; worktree removed).
- `dart benchmark/router_cli.dart goldens` on the tree rewrote `expected.json` with no change; `goldens extra` exits 2 with the usage text.

**Residual risks.** The goldens assume a little-endian host (every Mac Zanshin runs on). A new output array added to the router later must be added to `routeBytes` by hand.
