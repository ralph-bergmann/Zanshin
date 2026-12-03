---
id: 1
type: story
title: "jj read side behaves like the CLI [fix]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R1]
after: [21]
refined: true
hitl: false
risk: low
---

# jj read side behaves like the CLI [fix]

## Description

*(Added 2026-11-30, Claude — code review.)*

**Motivation.** Five places where `zanshin-jj` keeps its own copy of something the CLI builds once, and the copies drifted (report §2.4).

**Scope.**
1. J1: `immutable_heads_expression` returns the heads with `root()`, as `parse_immutable_heads_expression` does (`frontend/src/revset_util.rs:57-58` @ v0.47.1); `git push` with `immutable_heads() = "none()"` on a remote without known refs then pushes. `immutable_expression` then only adds `.ancestors()` and builds the same set as today. The doc comment at `revset.rs:1176-1178` is corrected with it.
2. J2: revset parsing uses the loaded `[fileset-aliases]`. One function builds the `RevsetParseContext` for `revset.rs` and `template.rs`.
3. J8: `working_copy_status` reads copy records from every parent of `@`.
4. J9: the builtin layer no longer sets `revsets.log`; jj-cli's default `builtin_log()` applies.
5. J4: `diff_lines` reads with no inline-alternation limit, so a requested line keeps both numbers.

**Non-goals.** The write verbs (14.2). Splitting `config.rs` (14.11).

**Depends on.** Nothing.

**Witnesses.**
- A test or oracle scenario per item that fails before the change.
- `cargo make test` is green.

**Related:** 14.2, 14.11.


## Requirements

Each criterion's witness is seen failing before the change (C2) and is an oracle scenario where the
oracle can see the case (C3).

1. **Push with an empty set of immutable heads** (R1, J1)
   **Given** a repo whose `immutable_heads()` is `none()`, a remote with no known refs, and a bookmark on a new change
   **When** Zanshin pushes that bookmark
   **Then** the push goes through, as `jj git push` does
   **And** with the default config the immutable set is the same as before (root, trunk and its ancestors)

2. **Fileset aliases in revsets** (R1, J2)
   **Given** `[fileset-aliases]` defines `SRC` as `glob:src/**` and a commit changes `src/a.rs`
   **When** the graph evaluates the revset `files(SRC)`
   **Then** it returns that commit, as `jj log -r 'files(SRC)'` does
   **And** a template that uses the same alias gives the same result as before

3. **Copy records from every parent of the working copy** (R1, J8)
   **Given** `@` is a merge and a file is copied or renamed relative to its second parent
   **When** the working-copy status is read
   **Then** the entry shows the copy or rename with its source, as `jj status` does

4. **The CLI's default log revset** (R1, J9)
   **Given** a user config that redefines the alias `builtin_log()` and leaves `revsets.log` unset
   **When** the log defaults are read, and the short prefixes fall back to them
   **Then** the log revset is `builtin_log()` and evaluates to the user's alias, as `jj log` does
   **And** with no user config the graph shows the same commits as before

5. **Diff lines keep both numbers** (R1, J4)
   **Given** `diff.color-words.max-inline-alternation` set to `0` and a change that whitespace-ignoring (`-w` or `-b`) folds into an unchanged block
   **When** `diff_lines` reads the file with whitespace ignored
   **Then** each unchanged line carries its left and its right line number

## Boundaries

- Must not change: the graph and the immutable set under jj's default config.
- Must not change: template parsing (it already reads `[fileset-aliases]`).
- Must not change: `revsets.short-prefixes` falls back to the log revset only when it is absent.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md
