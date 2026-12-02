---
title: 'Story 14.8 closing run: move off the yanked pin-project-lite 0.2.17'
type: chore
ticket: ''
created: '2026-12-02'
status: built
baseline_revision: '5ef7dc4ed7400dbb482ae0d1a91723d9b794f300'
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

**Problem:** One item Story 14.8 deferred. `Cargo.lock` pins `pin-project-lite 0.2.17`, which crates.io has yanked, so the gate step `test-cargo-deny` (`cargo deny --workspace check advisories bans`) fails with `error[yanked]` and the story loop's final gate is red.

**Approach:** `cargo update -p pin-project-lite` moves the lock to the current non-yanked release, which is semver-compatible with every dependent; commit only `Cargo.lock`.

</intent-contract>

## Tasks & Acceptance

- [x] `Cargo.lock` -- run `cargo update -p pin-project-lite`; confirm the diff touches only the `pin-project-lite` entry (version and checksum).

**Acceptance Criteria:**
- Given the updated lock, when `cargo deny --workspace check advisories bans` runs, then it reports `advisories ok, bans ok` and no `error[yanked]`.
- Given the updated lock, when the workspace builds (`cargo check --workspace --all-targets`), then it compiles.

## Implementation Notes

Oneshot: a lock-file bump of one transitive crate, no source change.

- Item 1 verified real: the gate's own step, `cargo deny --workspace check advisories bans`, failed on the baseline with `error[yanked]: detected yanked crate (try cargo update -p pin-project-lite)` / `advisories FAILED, bans ok`.
- `cargo update -p pin-project-lite` moved it `0.2.17 -> 0.2.19` (highest compatible). The diff touches only that entry's version and checksum in `Cargo.lock`.

## Plan Change Log

## Review Triage Log

### 2026-12-02 — Review pass
- verdicts: 7 findings — high 0, medium 0, low 0, false 7, maybe-false 0
- findings:
  - `[false]` `[reject]` (blind-hunter) The yank reason of 0.2.16–0.2.18 is not recorded — `cargo deny --workspace check advisories bans` reports `advisories ok` after the bump, so no RustSec advisory covers the crate; Zanshin ships no released binaries, so no built artefact carries 0.2.17. A missing note is no defect in the lock.
  - `[false]` `[reject]` (blind-hunter) No tests ran against 0.2.19 — the run's gate rule forbids the full gate; the loop's final gate runs the suites on this lock. No workspace crate uses `pin-project-lite` directly (reviewer confirmed), and `cargo check --workspace --all-targets` compiled every dependent.
  - `[false]` `[reject]` (blind-hunter) Plan file untracked, task unticked, status trailing — names no code defect; Finalize ticks the task, sets the status and commits the plan.
  - `[false]` `[reject]` (intent-alignment) Final gate not exercised end to end — excluded by the intent's own gate rule; the gate step's exact command, `cargo deny --workspace check advisories bans`, went red to green.
  - `[false]` `[reject]` (intent-alignment) Bare `cargo deny check` (licenses, sources) not run — the failing gate step checks only advisories and bans (`Makefile.toml` `test-cargo-deny`); the license findings of a bare run predate this change and the bump does not touch them.
  - `[false]` `[reject]` (intent-alignment) `## Auto Run Result` missing at review time — written at Finalize, as the workflow orders.
  - `[false]` `[reject]` (intent-alignment) Moved to 0.2.19, not the nearest non-yanked version — 0.2.18 is yanked too (blind-hunter's index check), so 0.2.19 is the nearest non-yanked release and what the intent's `cargo update -p` produces.

## Verification

**Commands:**
- `cargo deny --workspace check advisories bans` -- expected: `advisories ok, bans ok`, before the change `error[yanked]` for `pin-project-lite`.
- `cargo check --workspace --all-targets` -- expected: success.

**Verification notes:**
- `cargo deny --workspace check advisories bans` on the baseline: `advisories FAILED, bans ok` with `error[yanked]` for `pin-project-lite` (seen red).
- Same command after the update: `advisories ok, bans ok`, exit 0.
- `cargo check --workspace --all-targets`: finished, no errors.
- Full gate not run, per the loop's gate rule.

**Witnesses:** no behaviour change (a lock-file bump of a transitive crate); the `cargo deny` run above, red on the baseline and green after, is the check that witnesses the fix.

## Auto Run Result

Status: built

**Items:**
1. Fixed (`306566ce12a5a9625e1910aeb5d2953d1e4dac56`): the yanked `pin-project-lite 0.2.17` was real and failed the gate step's `cargo deny --workspace check advisories bans`; `cargo update -p pin-project-lite` moved the lock to 0.2.19 (0.2.18 is yanked too).

**Files changed:** `Cargo.lock` -- `pin-project-lite` version and checksum only.

**Review:** four lenses, 7 findings, all `false` and rejected (reasons in the Review Triage Log); no patches, nothing deferred. Follow-up review recommended: false (0 patched).

**Verification:** `cargo deny --workspace check advisories bans` red on the baseline (`error[yanked]`), green after (`advisories ok, bans ok`); `cargo check --workspace --all-targets` succeeded. Full gate not run, per the loop's gate rule.

**Residual risk:** no test suite ran against 0.2.19 in this run; the loop's final gate covers it.
