---
title: 'Story 13.11 closing run — clamp the spawn guard scanner''s string-literal end'
type: 'bugfix'
created: '2026-11-30'
status: 'done'
baseline_revision: '48096c78492a4fde968e90c9fdd2890557ddd5db'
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

**Problem:** One item Story 13.11's run deferred, verified against the current code: (1) in `app/test/process_spawn_guard_test.dart`, `_stringLiteral` steps `j += 2` over a backslash, so an unclosed non-raw string whose last character is `\` returns `end == source.length + 1`, and `_blank` then reads `source[source.length]` and throws a `RangeError`.

**Approach:** Clamp the returned `end` with `math.min(j, source.length)`, as the ledger follow-up says, and add a matcher test that feeds a source ending in an unclosed `"…\`.

## Boundaries & Constraints

**Always:** The new test passes `cargo make --allow-private test-dart-analyze` with no new finding in `app`; `dart format` the touched file.

**Never:** Change the scanner's behaviour for any closed literal; touch other helpers or existing assertions; add an `// ignore`, `ignore_for_file` or `exclude`.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Unclosed string ends in `\` | `'Process.run("x", []);\nfinal s = "a\\'` (source ends with a backslash) | `[(line: 1, reason: 'Process.run')]` | no `RangeError` |
| Closed literals | the existing matcher tests | unchanged results | — |

</intent-contract>

## Code Map

- `app/test/process_spawn_guard_test.dart:225-238` -- `_stringLiteral`: the escape step at :234 overshoots; the return at :237 is where `end` gets clamped. Needs `import 'dart:math' as math;` (the `as math` prefix is the app tests' convention, e.g. `app/test/features/graph/graph_card_test.dart:3`).
- `app/test/process_spawn_guard_test.dart:194-200` -- `_blank` indexes `source[i]` for `i < to`; read-only.
- `app/test/process_spawn_guard_test.dart:54-67` -- the "ignores comments and string contents" test; the new test goes after it in the `the spawn matcher` group.

## Tasks & Acceptance

**Execution:**
- `app/test/process_spawn_guard_test.dart` -- clamp `end` in `_stringLiteral` with `math.min(j, source.length)`; add a matcher test for a source ending inside an unclosed string on a backslash -- item 1.

**Acceptance Criteria:**
- Given the tree, when `cargo make --allow-private test-flutter test/process_spawn_guard_test.dart` runs, then all tests pass, the new one included, and the new test fails with a `RangeError` against the unclamped code.
- Given `cargo make --allow-private test-dart-analyze` and `dart format --set-exit-if-changed .` in `app`, then `app` reports no finding and nothing changes.

## Spec Change Log

## Review Triage Log

### 2026-11-30 — Review pass
- verdicts: 14 findings — high 0, medium 0, low 3, false 11, maybe-false 0
- findings:
  - `[low]` `[reject]` (blind) the escape step also jumps a `\n` after a backslash in a single-quoted literal, so the scan runs into the next line and could blank a spawn there — pre-existing (not caused by the clamp), reachable only through Dart that does not compile (a backslash-newline ends no single-line string), which the gate's analyze step refuses first; the fix adds a branch to the scanner loop.
  - `[low]` `[patch]` (blind) the new test covers only a single-quote `"` literal, not an unclosed triple-quoted one — added a `"""a\` case to the same test.
  - `[false]` `[reject]` (blind) `dart:math` imported for one call — the ledger's follow-up names `math.min`, and `import 'dart:math' as math;` is the app tests' convention (`graph_card_test.dart:3` and four more); no harm named.
  - `[false]` `[reject]` (blind) the spec's Code Map line numbers are pre-change — they cite the baseline the implementer worked from; the fix would edit this build's spec.
  - `[false]` `[reject]` (blind) no evidence the new test fails without the clamp — the implementer ran it red first (`RangeError (index): Invalid value: Not in inclusive range 0..34: 35`), recorded under Auto Run Result.
  - `[false]` `[reject]` (blind) the ledger bullet at `deferred-work.md:3716` is not closed — the story loop closes ledger items after a closing run (`.claude/skills/story-loop/SKILL.md` step for `chore(ledger): close Story <id> deferrals`, as `99faa4c5` did); build-auto does not edit it.
  - `[false]` `[reject]` (blind) the spec drops the ledger's reachability note — a spec-only edit; the note is kept in the Auto Run Result.
  - `[low]` `[reject]` (edge) a backslash right before a newline in an unclosed single-quote literal skips the line break — same as the first blind row.
  - `[false]` `[reject]` (intent) the diff fixes instead of rejecting as unreachable, without saying why — the intent says "fix it if it is real", and it is real at the scanner (red test); the reason is recorded under Auto Run Result.
  - `[false]` `[reject]` (intent) no `## Auto Run Result` with the item's outcome — written at Finalize.
  - `[false]` `[reject]` (intent) the verification outcomes are not recorded — written at Finalize.
  - `[false]` `[reject]` (intent) the red-before-clamp run is not evidenced — same as the blind row; recorded at Finalize.
  - `[false]` `[reject]` (intent) no commit exists yet — Finalize commits the code before the spec.
  - `[false]` `[reject]` (intent) the clamp sits at the return, not in the loop's escape step — same observable result on every input; it is the ledger's named fix.

## Verification

**Commands** (story-loop gate rule: no `cargo make test` / `test-full` / `coverage`):
- `cargo make --allow-private test-flutter test/process_spawn_guard_test.dart` -- expected: all pass.
- `cargo make --allow-private test-dart-analyze` -- expected: 0 findings in `app`.
- `dart format --set-exit-if-changed .` in `app` -- expected: no change.

## Auto Run Result

Status: done (2026-11-30, one review pass, one patch entry).

**Items.**
1. Fixed (334923ec3ee71c62ed821fd242746dcce406140e). Verified real: for a source ending in `"a\`, the escape step sets `j` to `source.length + 1` and `_blank` throws `RangeError (index): Invalid value: Not in inclusive range 0..34: 35`. The ledger notes the analyzer refuses such a file first, so the tree scan cannot meet it; it is still a crash in the scanner and the fix is one clamp, so it is fixed rather than rejected. `_stringLiteral` now returns `end: math.min(j, source.length)`; closed literals never reach `j > source.length`, so their result is unchanged. The new matcher test `survives an unclosed string that ends on a backslash` feeds `"a\` and `"""a\` after a `Process.run` and expects only that violation.

**Summary.** One line of scanner change plus one test, all in the guard's test file. No `// ignore` or `exclude` added; no existing assertion changed.

**Files changed.**
- `app/test/process_spawn_guard_test.dart` — `dart:math` import, the clamp in `_stringLiteral`, the unclosed-backslash test.

**Review breakdown.** 14 findings: 3 low, 11 false. Patched: 1 entry, low (a triple-quoted `"""a\` case in the new test). Deferred: none, so `deferred-work.md` gets no new entry. Rejected with reasons in the triage log: low — backslash before a newline in a single-quote literal ×2 (pre-existing, reachable only through non-compiling Dart, fix adds a loop branch); false — the `dart:math` import, Code Map line numbers, red-run evidence ×2, the ledger close (the story loop's step), the reachability note, fix vs reject, the missing result section, verification outcomes, the missing commit, clamp at the return vs in the loop. Patched counts by verdict: high 0, medium 0, low 1. Follow-up review recommendation: false.

**Verification** (targeted, per the loop's gate rule; no full gate):
- Red run: the `"a\` case against the unclamped `_stringLiteral` failed with the `RangeError` above.
- `cargo make --allow-private test-flutter test/process_spawn_guard_test.dart`: 5 passed (baseline 4 + 1), after the review patch.
- `cargo make --allow-private test-dart-analyze`: 0 findings, after the review patch.
- `dart format --set-exit-if-changed .` in `app`: 372 files, 0 changed.

**Residual risks.** A backslash right before a newline in an unclosed single-quote literal still carries the scan into the next line, as before (rejected in the triage log; only non-compiling Dart reaches it).
