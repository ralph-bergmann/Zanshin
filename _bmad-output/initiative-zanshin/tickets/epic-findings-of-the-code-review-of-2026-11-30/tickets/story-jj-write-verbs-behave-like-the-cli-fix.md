---
id: 2
type: story
title: "jj write verbs behave like the CLI [fix]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R2]
after: [21]
refined: true
hitl: false
risk: low
---

# jj write verbs behave like the CLI [fix]

## Description

*(Added 2026-11-30, Claude — code review.)*

**Motivation.** Four small differences from `jj` in the write path; none changes repository data (report §2.4).

**Scope.**
1. J3: `abandon` builds its targets from the evaluated revset, so the op description and `abandoned_change_ids` follow the CLI's order and hold no duplicate.
2. J6: `git remote add` / `remove` / `rename` write `RemoteName::as_symbol()` into the op description.
3. J7: `resolve` checks in the v0.47.1 order (not normal files, executable bit, then sides).
4. J5: `bookmark_create`, `bookmark_delete`, `file_track`, `file_untrack` and `abandon(&[])` refuse a missing argument before the pre-verb snapshot (`with_checked_verb`).

**Non-goals.** Refactoring the verb wrappers beyond item 4 (14.11).

**Depends on.** Nothing.

**Witnesses.**
- An oracle scenario for a multi-target abandon in ancestor-first order, and for a remote name that needs quoting.
- A test that an empty argument writes no operation on a dirty working copy.

**Related:** 14.1.


## Requirements

Each criterion's witness is seen failing before the change (C2) and is an oracle scenario where the
oracle can see the case (C3).

1. **Abandon with several targets** (R2, J3)
   **Given** three changes in a line, named in descendant-first order with one named twice
   **When** Zanshin abandons them
   **Then** the operation description lists them in the order `jj abandon` writes, each once
   **And** `abandoned_change_ids` holds the same changes in the same order, each once

2. **A remote name that needs quoting** (R2, J6)
   **Given** a remote name that jj quotes as a symbol (for example one with a `.` or `-` in it)
   **When** Zanshin adds, renames and removes that remote
   **Then** each operation description writes the name as `jj git remote add` / `rename` / `remove` do

3. **Resolve refuses in the CLI's order** (R2, J7)
   **Given** a conflict that fails more than one of resolve's checks (not a normal file, the executable bit, the number of sides)
   **When** Zanshin resolves it
   **Then** it refuses with the message `jj resolve` gives at v0.47.1

4. **A missing argument writes no operation** (R2, J5)
   **Given** a working copy with an unsnapshotted edit
   **When** `bookmark_create` or `bookmark_delete` gets no name, `file_track` or `file_untrack` no path, or `abandon` no revision
   **Then** the verb refuses
   **And** the operation log has no new operation and the edit is still unsnapshotted

## Boundaries

- Must not change: what each verb does to the repository when its arguments are complete.
- Must not change: the order and text of single-target op descriptions.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md
