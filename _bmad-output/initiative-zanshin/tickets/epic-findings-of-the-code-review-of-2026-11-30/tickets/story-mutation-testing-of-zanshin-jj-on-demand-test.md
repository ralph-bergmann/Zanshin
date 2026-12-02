---
id: 23
type: story
title: "Mutation testing of `zanshin-jj`, on demand [test]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R23]
after: []
refined: true
hitl: false
risk: low
---

# Mutation testing of `zanshin-jj`, on demand [test]

## Description

*(Added 2026-12-01, Claude — decision 14.k; refined 2026-12-02.)*

About 80,000 lines of Rust tests are unread (report §12.8), and a green test does not prove the argument it is named for (T54). `cargo-mutants` changes the production code in small steps and reports each change no test notices. This story builds a repeatable `cargo make mutants` task for `zanshin-jj`, runs it on a sample of verb modules, closes what the sample finds, and measures what a full run would cost. The full run is Ralph's, later.

## Requirements

1. **One task runs the mutants** (R23)
   **Given** `cargo-mutants` is installed
   **When** `cargo make mutants` runs, with or without an argument that names one file or module of `zanshin-jj`
   **Then** it mutates `zanshin-jj` (or only the named part) and ends with the caught and the missed mutants listed by file
   **And** a second run needs no manual step in between.

2. **The settings live in the repo** (R23)
   **Given** the task's settings file
   **When** the task runs
   **Then** the time limit per mutant and the excluded paths (the FFI of the cancel module) come from that file, not from the command line.

3. **A missing tool says how to get it** (R23)
   **Given** `cargo-mutants` is not installed
   **When** `cargo make mutants` runs
   **Then** it stops with a non-zero exit and names the install command `cargo install --locked cargo-mutants`, the way `gate-sweep` names the install command for `cargo-sweep`
   **And** `docs/development-setup.md` names the tool and its install command.

4. **The gate does not run it** (R23)
   **Given** the gate's rules
   **When** `cargo make test` or `cargo make test-full` runs, or only the settings file changed
   **Then** no mutation run starts, and the gate plan for a change of the settings file alone names no test step.

5. **A sample of verbs is mutated and closed** (R23)
   **Given** three to five verb modules of `zanshin-jj`, for example revert, squash and split, and tag operations
   **When** the task runs on each of them
   **Then** each missed mutant that would change what a verb writes, refuses or returns gets a test that catches it
   **And** each other missed mutant gets one line in the plan that says why it does not matter.

6. **The cost of a full run is known** (R23)
   **Given** the sample runs
   **When** the story is done
   **Then** the plan records how long each sample module took and the number of mutants a full run of `zanshin-jj` would test, with an estimate of its duration.

7. **A removed assertion shows up** (R23)
   **Given** a mutant the sample caught
   **When** one assertion is removed by hand from the test that caught it, and the task runs again on that module
   **Then** the mutant is reported as missed; the change is reverted, and the plan's notes say so.

8. **How to run and read it is written down** (R23)
   **Given** a new page in `docs/`
   **When** someone reads it
   **Then** it says how to run the task on all of `zanshin-jj` or one module, how long the sample took and what a full run would take, and how to read the result.

## Boundaries

- Not in this story: the full run of `zanshin-jj` and the tests it would ask for (Ralph starts it later; its findings become a story of their own), a threshold in the gate, and `zanshin-ffi`, `xtask` or the Dart packages.
- Must not change: production code of `zanshin-jj`; only tests and test helpers change.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, Requirements R23, Decision 14.k
- research — _bmad-output/initiative-zanshin/research/technical-code-review-2026-11-30.md, §12.8

## Notes

- Related: 14.10, 14.11, 14.21, 14.22.
- The gate's first matching rule wins, and the `.cargo/` prefix plans every step today; a settings file there needs its own rule before that one.
- Decision: 2026-12-02 — Ralph installs `cargo-mutants` (`cargo install --locked cargo-mutants`) before the story runs; the story run installs nothing.
- Decision: 2026-12-02 — the story runs a sample of three to five verb modules and estimates the full run; the full run of `zanshin-jj` is Ralph's, later, and its findings get a story of their own. This narrows item 4 of the entry ("the first run covers `zanshin-jj`").
