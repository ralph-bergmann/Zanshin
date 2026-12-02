---
id: 21
type: story
title: "The parity oracle compares what its scenarios claim [fix]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R21]
after: []
refined: true
hitl: false
risk: low
---

# The parity oracle compares what its scenarios claim [fix]

## Description

*(Added 2026-11-30, Claude — code review, third pass; refined 2026-12-02.)*

The oracle's machinery has no fault that makes a scenario pass by construction, but its captured state leaves out what some scenarios are named for (D35–D43, report §10.6), and no scenario states the outcome it expects (T20–T24, report §11.5). Every CLI-parity fix of this epic gets a scenario (constraint C3), so the oracle must fail where a scenario's name says it would. Each finding is reproduced first (C1); one that does not reproduce gets no fix and is recorded in the plan with its reason. A new difference the added aspects show is fixed, or recorded in the oracle's own ledger (`ledger.rs`) with a reason.

## Requirements

1. **Remote refs and local tags are compared** (R21, D35)
   **Given** a scenario that changes a remote bookmark, a remote tag, their tracking state or a local tag
   **When** the oracle compares the two sides
   **Then** a difference in any of these fails the scenario
   **And** with `op_revert --what remote-tracking` made to leave `b-mark@origin` untracked, `op_revert_what_remote_tracking` fails.

2. **Conflict labels are compared on every conflicted commit** (R21, D36)
   **Given** a conflicted commit that is not the working copy's `@`
   **When** the oracle compares the two sides
   **Then** a difference in its conflict labels fails the scenario
   **And** with the label text in `revert.rs` changed, `revert_conflict` fails
   **And** the label strings set by hand in `squash_split.rs` and `select_tree.rs` match the CLI's, checked in the same change.

3. **A squash and a split that end in a conflict** (R21, T23)
   **Given** one scenario each for a squash and a split whose result is conflicted
   **When** the oracle runs them
   **Then** both sides produce conflict labels and the oracle compares them (needs criterion 2).

4. **The working copy's operation is compared** (R21, T20)
   **Given** any scenario
   **When** the oracle captures the state of each side
   **Then** the operation the working copy is recorded at is part of it
   **And** with the working-copy update skipped after one verb's transaction, a scenario of that verb that does not read the operation back fails.

5. **Each scenario states the outcome it expects** (R21, T21)
   **Given** every scenario has an expected outcome: done, no-op or refused
   **When** both sides agree on a different outcome
   **Then** the scenario fails
   **And** with the expected outcome of `revert_root_merge_refused` set to refused, it fails, because both sides succeed
   **And** the field is filled for all 511 scenarios from what they do today, and every scenario whose name and outcome disagree is listed in the plan for Ralph.

6. **Return values are compared where a scenario exists for them** (R21, T22)
   **Given** the colocation status scenarios and the two short-prefix interdiff scenarios
   **When** the oracle compares the two sides
   **Then** the returned value is compared, not only whether an error came
   **And** the fifth scenario that report §11.5 (T22) counts without naming it is found and compared too, or the plan says why none fits.

7. **Timestamps and trailers can differ** (R21, D37, T24)
   **Given** `metaedit_update_author_timestamp` and `metaedit_author_timestamp` start from a fixed author timestamp, and `describe_environment_trailers` describes a commit that is immutable or the working copy
   **When** the oracle runs them
   **Then** with Zanshin's author-timestamp update dropped, `metaedit_update_author_timestamp` fails
   **And** the two aspects of `describe_environment_trailers` can read differently on a wrong build.

8. **Scenario names and rows say what they check** (R21, D38)
   **Given** `refusal_order.rs` has three root-merge rows that check the same as the row before them
   **When** the story is done
   **Then** those rows are rewritten to check that a merge with the root commit succeeds on both sides, and the file's header says jj 0.47.1 no longer refuses it
   **And** `revert_root_merge_refused` is renamed to say that both sides succeed.

9. **The harness guards itself** (R21, D39, D43, D40, D42)
   **Given** the oracle's driver and test helpers
   **When** the oracle runs
   **Then** a test fails when the scenario table and the id list differ in length
   **And** `creation_read_back` fails when `jj bookmark list` did not run
   **And** the helper builds a conflicted ref without removes, as jj does
   **And** the driver and `pin_test_env` remove `JJ_EDITOR`, `JJ_TIMESTAMP`, `JJ_OP_TIMESTAMP` and `JJ_RANDOMNESS_SEED` from the environment.

10. **Every jj crate is on the pinned version** (R21, D41)
    **Given** the workspace pins `jj-lib` and `jj-cli` exactly
    **When** cargo resolves the workspace
    **Then** every other `jj-*` crate in `Cargo.lock` is pinned exactly to the same version in `[workspace.dependencies]` and is a direct dependency of a workspace crate, so the pin takes effect
    **And** the pin-bump steps in `project-context.md` name every one of these crates.

11. **Each witness was seen failing** (R21)
    **Given** the witnesses in criteria 1, 2, 4, 5 and 7
    **When** the story is done
    **Then** each was run once by hand and reverted, and the plan's notes say so.

## Boundaries

- Must not change: a scenario that passes today and whose name matches its outcome still passes.
- Must not change: the oracle still runs the stock CLI at the `jj-cli` pin.
- Not in this story: commit predecessors, signatures, operation hostname and username, the kind of a refusal beyond criterion 5, the executable bit in every scenario (T25), and scenarios for verbs and options that have none (report §11.5). Propose them after criterion 1 shows what a new aspect costs in ledger entries.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, Requirements R21, Constraints C1–C3
- research — _bmad-output/initiative-zanshin/research/technical-code-review-2026-11-30.md, §10.6 and §11.5

## Notes

- Related: 14.1, 14.2 (their scenarios use criterion 1 and the expected-outcome field), 14.16.
- Decision: 2026-12-02 — D41: the jj crates below `jj-lib` and `jj-cli` get exact pins and direct dependencies, because a pin in `[workspace.dependencies]` alone has no effect on a crate no member uses.
- Decision: 2026-12-02 — D38: the three root-merge rows of `refusal_order.rs` are rewritten to check that the merge succeeds, not deleted.
- Decision: 2026-12-02 — the story stays one story.
