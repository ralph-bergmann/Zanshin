---
title: 'Story 13.6 — Smaller functions in `zanshin_core` [lint]'
type: 'refactor'
created: '2026-11-29'
status: 'done'
baseline_revision: 'b4aa7c01ec20bcb02b77228631f72b2fb301c825'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-13-context.md'
  - '{project-root}/_bmad-output/project-context.md'
warnings: ['oversized']
deferred:
  - summary: >-
      The line router's output is pinned byte for byte only by a manual `router_cli check`
      comparison, not by a committed golden, so a changed tie-break that keeps the invariants
      passes the test suite.
    evidence: |-
      `test/graph_layout/router_test.dart` checks invariants, a few exact points on small grids and
      upper bounds on the fuzz cases (:644-680); the layout engine, by contrast, has byte-exact
      goldens and FNV hashes (`test/graph_layout/golden_test.dart`). Story 13.6 split 13
      `route_classes.dart` functions and proved identity only with a scratchpad byte-compare.
    location: >-
      packages/zanshin_core/test/graph_layout/router_test.dart
    severity: low
    resolved: >-
      2026-11-30 — fixed (spec-13-6-closing-router-golden, commit a23f2ca7): `router_golden_test.dart`
      pins an FNV-1a hash and byte length of the full router output for 416 cases, written by
      `router_cli goldens`; the digests equal the same computation at b4aa7c01.
  - summary: >-
      No test asserts the per-command text of the worker's invalid-handle warning, so a wrong
      command-name literal passed to `_withHandle` / `_lookUp` would ship unnoticed.
    evidence: |-
      `rg 'for unknown handleId|onRecord|LogRecord' packages/zanshin_core/test` finds nothing; the
      `ffi.invalid_handle` reply is covered, the log line is not. All 96 literals match their
      handler today (checked by script in review).
    location: >-
      packages/zanshin_core/lib/src/worker/zanshin_worker.dart (_withHandle, _lookUp)
    severity: low
---

<intent-contract>

## Intent

**Problem:** `cargo make --allow-private test-core-analyze` (2026-11-29, after Story 13.5) reports 110 findings in `packages/zanshin_core`, all of the three size rules (`avoid_long_functions` max 50 lines, `avoid_high_cognitive_complexity` max 15, `avoid_high_cyclomatic_complexity` max 20) on 62 functions: 39 in `lib` (`graph_layout` 33, `worker` 3, `ffi` 3) and 23 in `test`. Since decision 13.a the gate fails on every finding.

**Approach:** Shrink each reported function by extracting private functions or methods whose names say what they do, until the package lists no finding of any rule. In the worker's dispatch, collapse the repeated "look up the handle, answer `invalidHandle` or call the adapter" block into one helper and split the one `switch` over all 110 commands into one exhaustive `switch` per command family. The layout code keeps its output and its speed.

## Boundaries & Constraints

**Always:**
- No change of behaviour: same replies, same reply order, same log messages (text included), same thrown errors and their order (e.g. `rejectInteriorNuls` argument order in `gitPush`), same layout and route output. Existing tests change only where a test-helper function itself is split; test count stays at the baseline count of `cargo make --allow-private test-core` (1225, run at `b4aa7c01`).
- A closure or local function counts toward the function around it (lints README), so an extracted piece is a private top-level function, a private method, or a private static method — never a nested closure.
- Every `switch` over commands stays exhaustive (compile-time checked): add `sealed` family classes in `worker_command.dart` between `WorkerCommand` and its commands (each command's `extends WorkerCommand` → `extends <Family>`; `HandleScopedCommand` and every constructor stay as they are), and dispatch first over the families, then over each family's commands. Families are named for what their commands do (for example `ConfigCommand` for the `repo_ffi_config` commands) and follow the FFI module each command calls; a family whose switch would break a size rule is split further.
- The handle helper keeps the exact log text `'Worker: <CommandName> for unknown handleId $handleId'` — the command's class name passed as a string literal, not `runtimeType`.
- Layout and router code (`lib/src/graph_layout/**`): extracted pieces take what they need as parameters (typed-data arrays stay typed data), allocate nothing new per loop iteration (no records, lists or closures created inside a hot loop), and keep the order of every computation and every tie-break.
- Place new members where `member_ordering` wants them; give a function type used as a parameter the typedef rule of project-context.md (zanshin_core's own set lives in `lib/src/void_callback.dart`).
- `dart format` the touched files.

**Never:** Change the layout algorithm, a constant, the wire format, a public or barrel-exported API, `HandleScopedCommand`, a command's fields or constructor, or a test's expectation. Add an `// ignore:` or `ignore_for_file`, or an `exclude` / `ignored-names` entry. Touch files outside `packages/zanshin_core` (spikes, docs and other packages included) or code that has no finding, beyond the family `extends` clauses and what an extraction from a reported function needs. Lower a finding by deleting a test, an assert or a check.

</intent-contract>

## Code Map

Findings list: `cargo make --allow-private test-core-analyze` (prints `file:line - '<name>' has … - <rule>`, then `dart analyze: N findings.`). At baseline: 110 findings, 62 functions. Rule definitions: `../lints/README.md` (`avoid_long_functions`, `avoid_high_cognitive_complexity`, `avoid_high_cyclomatic_complexity` — a `switch` statement adds 1 per `case`, `&&`/`||`/`??`/`?.` add 1 each).

**`lib/src/worker/` (3 functions)**
- `zanshin_worker.dart:3848` `_workerEntry` — 1725 lines, cognitive 417, cyclomatic 217. Holds the handle table (`handles`, `sessionToId`, `nextHandleId`), `registerEventSink`, the handshake, the local `dispatch` closure with one `switch` over all 110 commands (~92 of them repeat the `handles[handleId]` lookup → `_invalidHandleEnvelope` → `responseSP.send` block), the `_NetworkScheduler` and the `commandPort.listen`. Move the state and `dispatch` into a private class (for example `_WorkerDispatcher` with fields for the ports, logger, tables and scheduler); `_workerEntry` keeps only the init order (fault injection, `initLogForwarding`, sink registration before the handshake, handshake, scheduler, listen). Existing helpers to reuse: `_replyRepoOp`, `_invalidHandleEnvelope`, `_dispatchErrorEnvelope`, `_cloneOnHelper`, `_rawEventToRepoEvent`. The `try`/`catch` around dispatch that answers `internal.dispatch_error` stays around every command.
- `worker_command.dart` — `sealed class WorkerCommand` (:32) and its 110 direct subclasses; the families go here (a `sealed` class's subclasses must sit in its library). Not exported by the barrel `lib/zanshin_core.dart`.
- `zanshin_worker.dart:136` `ZanshinWorker.start` (107 lines) — extract e.g. the spawn, the handshake race and the wiring of the live worker; the order of port closes, `cancel`s, `kill` and `developer.log` calls stays.
- `zanshin_worker.dart:1232` `gitPush` (57 lines).

**`lib/src/ffi/` (3)** — `git_push_result.dart:39` `zanshinGitPush` (51 lines); `graph_topology_view.dart:181` `fromEnvelope` (66 lines); `revset_search.dart:283` `_kind` (cyclomatic 21).

**`lib/src/graph_layout/` (33)**
- `graph_grid_view.dart` — `:177` `fromBytes` (118 lines, cognitive 40, cyclomatic 38), `:454` `writeGraphGrid`, `:533` `writeStackGrid`.
- `input_builder.dart` — `:26` `buildLayoutInput`, `:105` `buildStackInput`, `:163` `_priorities`.
- `layout_engine.dart` — `:244` `chooseColumns` (107 lines, cognitive 49), `:424` `_prep`, `:510` `_freeRows`.
- `layout_input.dart` — `:118` `validateStackInput`, `:162` `validateLayoutInput` (keep the order of the checks: the first failing check names the error).
- `route_classes.dart` — `:88` `compute` (155 lines), `:456` `bridges`, `:664` `_CrossingIndex` (constructor), `:1026` `_freeLevel`, `:1205` `_mergeShape`, `:1270` `_takeDetours`, `:1394` `_tracks`, `:1516` `_placeCluster` (139 lines, cognitive 108, cyclomatic 55), `:1728` `_place`, `:1822` `_banCollisions` (cognitive 61), `:1924` `_gutterSlots`, `:2016` `_runIndexes` (119 lines), `:2213` `_shared`.
- `sort.dart` — `:16` `sortIndicesStable`, `:73` `sortIndicesStableByDouble` (hand-written stable sorts on the hot path).
- `stack_layout.dart` — `:179` `_runs`, `:262` `_state`, `:349` `_graph`, `:432` `_rows` (125 lines, cognitive 63), `:614` `_segmentConstraints`, `:653` `_route`, `:712` `_buckets`.

**`test/` (23)** — `test/ffi/graph_test.dart:394` `_envelope`, `:474` `_expectMatchesAccessors`; `test/graph_layout/invariants.dart` `randomGraph`, `randomTopology`, `invariantFailures`, `naiveBranches`, `naiveBranchColumns`, `branchFailures`; `router_test.dart` `_allPairs`, `_byRunOrder`, `_strictCrossings`; `stack_invariants.dart` `naiveRuns`, `stackInvariantFailures` (233 lines), `randomStackGraph` (keep the order of every `Random` draw, so the seeded graphs stay the same), `_groupedBranchFailures`; `support/router_scan.dart` `cardHits`, `polylineFailures`, `sharedStretchOracle`, `lineFailures`, `_crosses`; `support/spec_json.dart` `parseSpecInput`, `canonicalOutput` (also imported by `benchmark/graph_layout_cli.dart`); `support/topology_envelope.dart` `topologyEnvelope`. A test's top-level `main` is exempt from the rules.

**Output oracles (read-only, outside the package).** `spikes/graph-layout-ab/inputs/synth-10k.json` and `fixture-large-all.json` drive `benchmark/graph_layout_cli.dart` and `benchmark/router_cli.dart`. Baseline outputs and binaries, built from `b4aa7c01` before any change: `/private/tmp/claude-502/-Users-ralph-bergmann-development-projects-privat-Zanshin/067e42ba-d84c-401d-8ad6-4644336869bc/scratchpad/base/` (`<input>.<mode>.json` from `layout`, `<input>.<mode>.router.txt` from `check --width 1200 --height 800`, binaries `layout_cli`, `router_cli`). If that folder is gone, rebuild it from `git worktree` / `git stash` of `b4aa7c01` the same way. Baseline AOT medians (synth-10k, free, 20 runs, 5 warm-up): layout total 1.12 ms (layering 0.46, lanes 0.54); router class 0.79 ms, geometry 10.0 ms.

## Tasks & Acceptance

**Execution:**
- `packages/zanshin_core/lib/src/worker/worker_command.dart` -- add the sealed command families; re-parent each command -- keeps the dispatch exhaustive after the split.
- `packages/zanshin_core/lib/src/worker/zanshin_worker.dart` -- dispatcher class, handle helper, one switch per family; split `start` and `gitPush` -- the three worker findings.
- `packages/zanshin_core/lib/src/ffi/{git_push_result,graph_topology_view,revset_search}.dart` -- split the three functions.
- `packages/zanshin_core/lib/src/graph_layout/*.dart` -- split the 33 functions under the layout rules above.
- `packages/zanshin_core/test/**` (the files in the Code Map) -- split the 23 helper functions.
- `dart format packages/zanshin_core`.

**Acceptance Criteria:**
- Given `packages/zanshin_core` after the change, when `cargo make --allow-private test-core-analyze` runs, then it reports no finding at all (exit 0).
- Given the package, when `cargo make --allow-private test-core` runs, then every test passes and the test count equals the baseline run's.
- Given the four inputs (synth-10k and fixture-large-all, modes compact and free), when the rebuilt `graph_layout_cli layout` and `router_cli check --width 1200 --height 800` run, then their output files are byte-identical to the baseline outputs.
- Given the rebuilt AOT benchmarks on synth-10k free (20 runs, 5 warm-up), when compared with the baseline medians, then no phase median is slower by more than 10% (re-run once on a miss; a confirmed miss is a finding to fix, not to record).
- Given the diff, when read, then it adds no `// ignore`, `ignore_for_file`, `exclude` or `ignored-names`, and the barrel `lib/zanshin_core.dart` is unchanged.
- Given `dart format --set-exit-if-changed packages/zanshin_core`, then nothing changes.

## Spec Change Log

## Review Triage Log

### 2026-11-30 — Review pass
- verdicts: 25 findings — high 0, medium 4, low 13, false 8, maybe-false 0
- findings:
  - `[medium]` `[patch]` (blind) `revset_search.dart` `_kind`/`_parseKind` end in `_` arms, so the old enum switch's compile-time exhaustiveness is gone and a new wire kind throws a misleading `StateError` — real (the enum is append-only); a third or-pattern arm would put `_kind` at cyclomatic 21, so the patch rewords the `StateError` to "not mapped" and adds a test that every `fbs.RevsetErrorKind.values` entry decodes to the same-named `RevsetErrorKind`.
  - `[low]` `[patch]` (blind) the git-push NUL guard is now two helpers with nine positional `List<String>` parameters; a swapped argument would report the wrong list name — real but both call sites are correct today; grouped with the verification-gap row below; patch adds the name assertions to `test/ffi/push_test.dart` (named parameters would push `gitPush` back over 50 lines).
  - `[low]` `[reject]` (blind) layout helpers take runs of positional ints/doubles and `_offerDetour` recomputes `y[p]` / `2 * nodeCols[p]` — the values equal the caller's (byte-compare identical); re-plumbing parameters is more than a direct correction for a cosmetic risk.
  - `[low]` `[reject]` (blind) `_keepNodeParents`, `_validateParents`, `_markOtherWorkingCopies`, `_checkRuns` take `n` from a scratch array's length — each array is allocated with exactly `n` entries (also traced by the edge layer); the harm needs a future change that resizes them.
  - `[low]` `[reject]` (blind) `GraphGridView._located` trusts `_checkHeader` already ran and derives `stacked` from the header size; its doc hard-codes 140/192 — `_located` is private and called only after `_checkHeader`; output identical; cosmetic.
  - `[low]` `[reject]` (blind) the 13-array count layout is written as `_arrayCounts` in the writer and as a conditional in `_locateArrays` — a duplicated source of truth only bites when a grid array is added, which is rare; the reader rewrite is more than a direct correction on the decode path.
  - `[low]` `[defer]` (blind) no test pins the 93 command-name literals passed to `_withHandle`/`_lookUp` — grouped with the verification-gap row; all literals verified to match their handler by two layers' scripts; the same per-case literal risk existed inline before.
  - `[false]` `[reject]` (blind) `_scheduler` is now `late final` and built on the first command — `_NetworkScheduler`'s constructor only stores two callbacks and initialises empty collections (`zanshin_worker.dart:5435`), so nothing observable moves.
  - `[low]` `[patch]` (blind) `epic-13-context.md` dropped two Marionette notes used by the later `[UI]` stories — the file is this run's recompiled epic context (step 1, planning docs newer than the cache), not the implementation; the two notes (`zanshinCatalogue.open`, "cannot hover") are restored and the file is committed separately from the code.
  - `[false]` `[reject]` (blind) the spec at `in-review` records no evidence — written at Finalize; the fix is a spec edit.
  - `[low]` `[reject]` (blind) `invariants.dart` passes a `_Check` callback while `stack_invariants.dart` uses a top-level `_check(fails, …)` — test-helper style only; no harm named.
  - `[low]` `[reject]` (blind) `StackLayout._firstAbove` could be static; `_takeDetour`/`_outOfOrder` lack `///` docs — cosmetic.
  - `[medium]` `[patch]` (edge) same claim as the first row (wildcards replace the exhaustive enum switch) — same group, same patch.
  - `[medium]` `[patch]` (verification-gap) no test walks `fbs.RevsetErrorKind.values`; only 6 of 21 kinds are asserted — pre-verified; same group, the table test is the patch.
  - `[low]` `[patch]` (verification-gap) the nine push NUL expectations assert no `ArgumentError.name`; the worker-side `gitPush` guard has no test — pre-verified; patch adds the `.having(name)` checks; the worker-side calling test covers a guard that was untested before this story and is left out.
  - `[low]` `[defer]` (verification-gap) router output is pinned byte for byte only by the manual `router_cli check` comparison, not by a committed golden — pre-verified; pre-existing gap, new test infrastructure (frontmatter `deferred`).
  - `[low]` `[defer]` (verification-gap) the per-command text of the invalid-handle warning is asserted nowhere — pre-verified; grouped with the blind row above (frontmatter `deferred`).
  - `[medium]` `[patch]` (verification-gap, other) `_parseKind`'s fallback message claims a mapping that does not exist — same group as the first row; the message is reworded.
  - `[false]` `[reject]` (intent) the spec raises the witness from "no size-rule finding" to "no finding at all" — the epic's house rule says a story "adds no finding of any rule, since the gate counts them all"; zero findings is that rule.
  - `[false]` `[reject]` (intent) verification outcomes are not recorded — written at Finalize (spec edit).
  - `[false]` `[reject]` (intent) the byte-compare and benchmark baselines live in the session scratchpad — the outcome and the rebuild recipe go into the spec at Finalize (spec edit); in-repo goldens stay untouched and green.
  - `[false]` `[reject]` (intent) the worker dispatch rewrite adds no test — the 1225-test suite (21 worker test files hit `invalid_handle`) passes, and the edge and verification layers compared all 110 old cases with the new handlers by script: same adapters, arguments, lookups and log names.
  - `[low]` `[reject]` (intent) 16 public `sealed` family types go beyond "extract private functions or methods" — they are not exported by the barrel and are the only way found to keep the dispatch compile-time exhaustive under the cyclomatic limit; the intent does not forbid new internal types.
  - `[false]` `[reject]` (intent) `epic-13-context.md` is out of scope — it is the workflow's recompiled context, not part of the change; committed separately.
  - `[false]` `[reject]` (intent) the diff is oversized — descriptive only; size is not part of the intent.

## Design Notes

**Worker dispatch shape** (illustrative; names are the implementer's):

```dart
void _dispatch(WorkerCommand msg) {
  try {
    switch (msg) {
      case RepoLifecycleCommand c: _repoLifecycle(c);
      case ConfigCommand c: _config(c);
      // … one case per family
    }
  } catch (e, st) { /* unchanged dispatch_error reply */ }
}

void _withHandle(int commandId, int handleId, String command, _HandleCall call) {
  final int? raw = _handles[handleId]; // lookup — never remove
  if (raw == null) { /* unchanged warning + invalidHandle reply */ return; }
  _responseSP.send((commandId, BufferResult(call(raw))));
}
```

Commands whose reply is not a plain `BufferResult` (`CloseRepoCommand` removes the handle, the graph commands send `TransferResult`/`GraphLayoutResult`, the network commands go through the scheduler) keep their own body as a private method.

**Hot paths.** `sortIndicesStable*`, the router stages and the lane assignment run on every layout. Passing an `Int32List` or `Float64List` to a private top-level function costs nothing measurable in AOT; creating a closure or record per element does. The byte-compare and the benchmark AC are the checks.

## Verification

**Commands** (from the repo root; the story loop's gate rule: no `cargo make test` / `test-full` / `coverage`):
- `cargo make --allow-private test-core-analyze` -- expected: exit 0, `dart analyze: 0 findings` (or no findings line).
- `cargo make --allow-private test-core` -- expected: all tests pass, count equal to the baseline run.
- `dart format --set-exit-if-changed packages/zanshin_core` -- expected: no change.
- From `packages/zanshin_core`: `dart compile exe benchmark/graph_layout_cli.dart -o <scratch>/new/layout_cli` and the same for `router_cli`; run `layout` and `check` on the four input/mode pairs and `cmp` against the baseline files -- expected: identical.
- `<scratch>/new/layout_cli bench --mode free --runs 20 --warmup 5 spikes/graph-layout-ab/inputs/synth-10k.json` and `router_cli bench --mode free --width 1200 --height 800 --runs 20 --warmup 5 …` -- expected: medians within 10% of the baseline.
- `dart analyze app` (from the repo root) -- expected: no `error` diagnostic (warnings of other stories' rules stay). The app reaches `zanshin_core` only through the barrel and the generated `*.inject.dart` imports of `src/worker/zanshin_worker.dart` (for `ZanshinWorker`, unchanged), so `cargo make --allow-private test-flutter` is not needed.

## Auto Run Result

Status: done (2026-11-30, one review pass, one patch round).

**Summary.** `packages/zanshin_core` lists no analyzer finding: the 110 size-rule findings on 62 functions are gone, and no `// ignore`, `ignore_for_file`, `exclude` or `ignored-names` was added. The worker's one 1725-line `_workerEntry` became a private `_WorkerDispatcher` class: 16 `sealed` command families in `worker_command.dart` (not exported), one exhaustive `switch` per family, one method per command, and a `_withHandle` / `_lookUp` helper for the handle lookup with the old log text per command. `start` and `gitPush` were split. The 33 `graph_layout` functions, 3 `ffi` functions and 23 test helpers were split into private functions and methods with explicit parameters; layout and router output is byte-identical.

**Files changed.**
- `lib/src/worker/worker_command.dart` — 16 sealed families; each command re-parented, constructors and fields unchanged.
- `lib/src/worker/zanshin_worker.dart` — `_WorkerDispatcher`, `_withHandle`, `_lookUp`, `_HandleCall`; `start` → `_StartupPorts`, `_spawn`, `_abortStartup`, `_wireUp`; `gitPush` → `_rejectPushNuls`.
- `lib/src/ffi/{git_push_result,graph_topology_view,revset_search}.dart` — split; `_kind` → `_kind` + `_parseKind`.
- `lib/src/graph_layout/{graph_grid_view,input_builder,layout_engine,layout_input,route_classes,sort,stack_layout}.dart` — the 33 functions split.
- `test/ffi/graph_test.dart`, `test/graph_layout/{invariants,router_test,stack_invariants}.dart`, `test/graph_layout/support/{router_scan,spec_json,topology_envelope}.dart` — the 23 helpers split; `Random` draw order kept.
- `test/ffi/revset_search_test.dart` (review patch) — every `fbs.RevsetErrorKind` decodes to the same-named kind.
- `test/ffi/push_test.dart` (review patch) — the nine NUL guards assert the parameter name.
- `_bmad-output/implementation-artifacts/epic-13-context.md` — recompiled by this run's step 1 (epics.md was newer); committed separately.

**Review breakdown.** 25 findings: 4 medium, 13 low, 8 false. Patched: 1 medium entry (the revset kind switch lost compile-time exhaustiveness — `StateError` reworded, table test added; 4 rows), 1 low entry (push guard parameter names now asserted; 2 rows), 1 low entry (two Marionette notes restored in the recompiled epic context). Deferred: 2 low entries (no committed router golden; the invalid-handle log text is untested), mirrored into `deferred-work.md`. Rejected with reasons in the triage log: 7 low (positional helper parameters, `n` from array lengths, `_located`'s contract, the duplicated array-count layout, test-helper style, `_firstAbove`/docs, the public family types) and 8 false. Patched counts by verdict: high 0, medium 1, low 2. Follow-up review recommendation: false — one medium entry patched, no high.

**Verification** (targeted, per the loop's gate rule; no full gate):
- `cargo make --allow-private test-core-analyze`: `dart analyze: 0 findings.` (110 at baseline), after the patch.
- `cargo make --allow-private test-core`: 1225 tests passed before the patch (baseline 1225 at `b4aa7c01`); 1226 passed after it — the one added test is the review's revset table test.
- `dart format --set-exit-if-changed packages/zanshin_core`: 0 changed, after the patch.
- `dart analyze app`: 0 `error` diagnostics.
- Byte-compare: `graph_layout_cli layout` and `router_cli check --width 1200 --height 800` rebuilt from the tree (`dart compile exe`) on `spikes/graph-layout-ab/inputs/{synth-10k,fixture-large-all}.json`, modes compact and free: all 8 files identical to the `b4aa7c01` outputs. SHA-256 of the baseline outputs: `synth-10k.compact.json` 2f689d89…, `synth-10k.free.json` 9b753b3b…, `fixture-large-all.compact.json` be0d32ab…, `fixture-large-all.free.json` 34af2255…, router `synth-10k.{compact,free}` 8ce4b0a7… / 6a649dfe…, `fixture-large-all.{compact,free}` 82e0f909… / 131e3ac8…. To rebuild: `git worktree add <dir> b4aa7c01`, compile both CLIs there, run the same commands.
- Benchmarks (AOT, synth-10k free, 40 runs, 10 warm-up, base and new alternated, nothing else running), base → new medians: layering 0.421 → 0.435 ms, lanes 0.471 → 0.478, blocked 0.043 → 0.042, total 0.955 → 0.988 (+3.5%), router class 0.725 → 0.748, geometry 9.40 → 9.16. `routing` 16.5 → 18.5 µs (+12%) in this run and +5–7% in the implementer's; its code (`route()` / `_routesFrom`) is unchanged by the diff, and in compact mode (200 runs) it is equal (19.5–20.1 vs 19.8 µs; fixture-large-all 13.3 vs 13.3 µs), so the 2 µs gap is heap or cache state after the earlier phases, not the phase. Every other phase is within 10%.

**Residual risks.** The free-mode `routing` phase median (≈18 µs of a ≈1 ms layout) reads up to 12% slower although its code did not change; the total stays within 4%. Router output identity rests on this run's byte-compare (no committed router golden, deferred). The invalid-handle log text per command is checked by script, not by a test (deferred).
