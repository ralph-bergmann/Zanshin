---
id: 7
type: story
title: "Bridge and FFI — close order, guards and what the log says [fix]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R7]
after: []
refined: true
hitl: false
risk: low
---

# Bridge and FFI — close order, guards and what the log says [fix]

## Description

*(Added 2026-11-30, Claude — code review.)*

**Motivation.** Eight low-severity findings in `packages/zanshin_core` and `crates/zanshin-ffi` (report §2.5), and five of the third pass (D1–D3, D5, D6, report §10.2). None is a known failure; several remove an assumption that only a comment holds.

**Scope.**
1. B1: `_doClose` clears the event sink before it kills the worker.
2. B2: every C-string adapter rejects an interior NUL on the calling side; the dispatch log names the error's type and leaves its text out.
3. B3: a compile-time check that `RepoSession` is `Send`; the SAFETY comments name the per-handle scheduler. `ZanshinBuf`'s `Send`/`Sync` impls go, or their comment is corrected.
4. B4: a panic hook logs location and message. (B5 moved to 14.10, Ralph, 2026-12-04.)
5. B6: the watcher keeps one pending flag per event kind in place of its 256-event queue, so no kind is lost (Ralph, 2026-12-04).
6. B7: the decoders materialise their lists. B8: `_lastPreconditions` and unattached cancel tokens are released.
7. D1: `diffLines` returns its lines with the call's warnings (`WarnedList<HunkLine>`), like every other handle verb; its one caller follows. D2: `abandon` rejects an interior NUL, with the other verbs of item 2 (the third-pass reports list them).
8. D3: a cancel remembered for a queued network call is forgotten when that call never starts. D6: `zanshin_git_push` and `zanshin_fix` release their cancel token when the request reader refuses; passing the token as a scalar argument, as `zanshin_git_remote_changes` does, is one way.
9. D5: an unknown `ResolveTool` is refused with `ffi.invalid_argument`, as the sibling readers do; the wrapper's error list names the case.

**Non-goals.** The request-reader and error-constructor helpers (14.10).

**Depends on.** Nothing.

**Witnesses.**
- A test per item where one can be written; B3 fails to compile when `RepoSession` holds an `Rc`.
- `cargo make test` is green, coverage included.

**Related:** 14.3, 14.10.


## Requirements

Each finding is reproduced first (C1); its witness is seen failing before the change (C2). A finding
that does not reproduce gets no fix: the plan's `## Auto Run Result` names it with the reason.

1. **Close clears the sink first** (R7, B1)
   **Given** an open repository with a live event sink
   **When** the bridge closes it
   **Then** no event reaches the sink after the close began
   **And** the worker is ended after the sink is cleared, in the order `_onWorkerDeath` uses

2. **An interior NUL is refused on the calling side** (R7, B2, D2)
   **Given** a string argument with an interior NUL to `openRepo`, `detect`, `convert`, `getChange`, `abandon` or any other adapter the third-pass reports list
   **When** the adapter is called
   **Then** it refuses with the error its siblings give for that case, before any native call
   **And** no adapter cuts the string off silently

3. **The dispatch log leaves the refused value out** (R7, B2)
   **Given** a verb that fails, for example `describe` with its whole message
   **When** the dispatcher logs the failure
   **Then** the log line names the error's type
   **And** it holds neither the refused value nor the error's text

4. **`RepoSession` is checked to be `Send`** (R7, B3)
   **Given** `RepoSession` with a field that is not `Send` (an `Rc`)
   **When** the crate is compiled
   **Then** the compile fails
   **And** the SAFETY comments name the per-handle scheduler, not "the one worker isolate"
   **And** `ZanshinBuf`'s `Send`/`Sync` impls are removed, or their comment states the assumption that holds today

5. **A panic reaches the log** (R7, B4)
   **Given** a panic inside an FFI call
   **When** it is caught
   **Then** the log file holds its location and its message

6. **The watcher loses no kind of event** (R7, B6)
   **Given** an op-heads change, a working-copy heartbeat and a watch error that arrive while the dispatch thread is busy, after a burst of heartbeats
   **When** the dispatch thread runs again
   **Then** it delivers one op-heads event, one heartbeat event and one error event with the latest message
   **And** the 256-event queue, its "channel full" branch and its warning are gone
   **And** `project-context.md` and the architecture's watcher section describe the flags, without "drop-oldest"

7. **Decoded lists do not hold the response buffer** (R7, B7)
   **Given** a decoded result with a list field
   **When** the decoder returns it
   **Then** the list is a plain Dart list, not a lazy view into the response buffer

8. **Closed and unstarted calls release what they hold** (R7, B8, D3, D6)
   **Given** a repository closed with a precondition recorded, a network call cancelled while queued that never starts, and a `zanshin_git_push` or `zanshin_fix` whose request reader refuses
   **When** each of these ends
   **Then** `_lastPreconditions` holds no entry for the closed repository
   **And** no cancel token stays registered, on the Dart side or in Rust

9. **`diffLines` carries its warnings** (R7, D1)
   **Given** a diff call whose envelope holds warnings
   **When** `RepoHandle.diffLines` returns
   **Then** it returns a `WarnedList<HunkLine>` with those warnings, like every other handle verb
   **And** its one caller in the app reads the lines from it

10. **An unknown resolve tool is an invalid argument** (R7, D5)
    **Given** a resolve request with a `ResolveTool` value the reader does not know
    **When** `zanshin_resolve` reads it
    **Then** it refuses with `ffi.invalid_argument`
    **And** the wrapper's error list names that case

11. **A call on a closed handle is caught everywhere** (note of 2026-12-03)
    **Given** every product caller of `repo.handle.*` besides `ProjectSession`'s serial queue and `UndoTimelineModel`
    **When** its handle is closed while the call is on its way
    **Then** the caller catches the `StateError` and shows nothing broken
    **And** the plan lists each caller traced, with the test of each one that needed a fix

## Boundaries

- Must not change: what any verb does with a valid argument.
- Must not change: the name and code of any FFI export (decision 14.f).
- Not in this story: the one call shell, the request reader and the span per call (B5): 14.10.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md
- research — _bmad-output/initiative-zanshin/research/technical-code-review-2026-11-30.md, §2.5 and §10.2
- architecture — _bmad-output/initiative-zanshin/architecture-zanshin/architecture-zanshin.md, the watcher's channel-full rule

## Notes

- Decision: 2026-12-04 — B6: one pending flag per event kind replaces the queue (Ralph). No consumer reads an event's paths; every consumer re-requests per kind, so a burst carries nothing a flag loses, and a full queue could drop a whole kind.
- Decision: 2026-12-04 — B5 goes to 14.10, whose call shell is where the span belongs (Ralph).

- How the graph, bookmarks and settings code takes a repo.handle call after close is not traced — deferred by Story 14.24's closing run (medium, unverified): ProjectSession's serial queue and UndoTimelineModel catch the StateError a closed handle raises; the other product callers of repo.handle.* were not checked (Ralph, 2026-12-03).
