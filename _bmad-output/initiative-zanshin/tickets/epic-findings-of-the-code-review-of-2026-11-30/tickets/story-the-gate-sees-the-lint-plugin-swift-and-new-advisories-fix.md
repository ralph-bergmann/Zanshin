---
id: 8
type: story
title: "The gate sees the lint plugin, Swift and new advisories [fix]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R8]
after: []
refined: true
hitl: false
risk: low
---

# The gate sees the lint plugin, Swift and new advisories [fix]

## Description

*(Added 2026-11-30, Claude — code review; refined 2026-12-02.)*

Four inputs the gate plan does not see (report §2.7, X1–X4): a change in the external lint plugin, the Swift of the `zanshin_shell_macos` plugin, a new advisory while only Dart changes, and coverage lost when a file is renamed. After this story each of them plans the step that checks it, or fails the gate. The gate gets no new step.

## Requirements

1. **A lint-plugin change plans the analyze steps** (R8, X1)
   **Given** a green gate stamp
   **When** the `extra_lints` checkout that `analysis_options.yaml` names gets a new commit, or a changed or new file that git does not ignore
   **Then** the gate plan names every `test-*-analyze` step
   **And** no other step is planned for that change alone.

2. **The stamp tells "no checkout" apart** (R8, X1)
   **Given** the `extra_lints` path does not exist or is not a git checkout
   **When** the gate plans
   **Then** the stamp records that state, so the next plan after the checkout appears names the analyze steps.

3. **A Flutter upgrade plans every step** (R8, X1)
   **Given** a green gate stamp
   **When** the Flutter framework or engine revision (`frameworkRevision`, `engineRevision` of `flutter --version --machine`) differs from the stamp's
   **Then** the gate plans every step, as a change of `rustc -vV` or `dart --version` does today.

4. **Swift in the shell plugin plans the runner** (R8, X2)
   **Given** a green gate stamp
   **When** a file under `packages/zanshin_shell_macos/macos/` changes
   **Then** the plan names `test-runner` besides the steps it named before
   **And** a change elsewhere in `packages/zanshin_shell_macos/` does not plan `test-runner`.

5. **Advisories are checked at least every 7 days** (R8, X3)
   **Given** the stamp records the date of the last run that ran `test-cargo-deny`, and that date is more than 7 days old
   **When** the gate plans, with or without changes, also for a Dart-only or docs-only change
   **Then** the plan names `test-cargo-deny`
   **And** a green run without `test-cargo-deny` keeps the old date, and the 7 days are one named constant in the gate's rules.

6. **A rename does not lower a file's coverage floor** (R8, X4)
   **Given** a coverage run whose report drops a baseline entry and adds a new one
   **When** `coverage-baseline.txt` has no `renamed` or `removed` line for the dropped path
   **Then** the ratchet fails and names the dropped and the new paths
   **And** with a line `renamed <old> <new>`, the new path must reach the old path's baseline value; with a line `removed <old>`, the old path is dropped and the new one needs the floor
   **And** the ratchet removes those lines when it writes the baseline again.

7. **The extern guard sees uninstrumented functions** (R8, X4)
   **Given** an `extern "C" fn` in `crates/zanshin-ffi/src` outside the allow list
   **When** the union lcov has no `FNDA` line with a positive count for it
   **Then** the coverage step fails and names the function.

8. **Each rule has its test** (R8)
   **Given** the gate's own tests
   **When** they run
   **Then** one test per rule above fails without its change; the lint-plugin test uses a scratch git repository, not the real `../lints`
   **And** the extern guard of criterion 7 moves from the coverage task's shell step into the coverage check, so it has a test like the other rules.

## Boundaries

- Must not change: a docs-only change plans nothing except `test-cargo-deny` under criterion 5; every rule that plans the full gate today still does.
- Must not change: a stamp written before this story is read as "no stamp" and plans everything once; it does not crash the gate.
- Touch point: `docs/coverage.md` and `docs/development-setup.md` describe the acknowledgement and the lint-plugin rule.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, Requirements R8
- research — _bmad-output/initiative-zanshin/research/technical-code-review-2026-11-30.md, §2.7

## Notes

- Related: Story 13.11 (the plugin in the gate).
- The rules live in `crates/xtask/src/tasks/gate_plan.rs` and `crates/xtask/src/tasks/coverage_check.rs`; the extern guard is today a shell loop in the `coverage` task of `Makefile.toml`.
- Decision: 2026-12-02 — X3: `test-cargo-deny` is planned when its last run is more than 7 days old; the clock is the last run of cargo-deny, not the last green gate.
- Decision: 2026-12-02 — X4: a removal is acknowledged by a `renamed <old> <new>` or `removed <old>` line in `coverage-baseline.txt`; a renamed file inherits its old value.
- Decision: 2026-12-02 — X1: a change of the Flutter framework or engine revision plans every step, as `rustc` and `dart` do. The stamp holds the two revisions, not the text of `flutter --version`, whose relative times change every hour.
