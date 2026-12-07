---
id: 55
type: story
title: "The graph's error card names the setting and the file in the remaining config faults [fix]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R1]
after: []
refined: true
hitl: false
risk: medium
---

# The graph's error card names the setting and the file in the remaining config faults [fix]

## Description


*(Added 2026-12-07, Ralph — deferred by Story 14.52, its closing run and the fix-up run after the loop 14.51–14.54.)*

**Motivation.** Since Story 14.52 the graph's error card names the broken setting and its file, with a button that opens the file. Three faults still get less:
- A config file that is not valid TOML: the card shows jj's message and the hint "Check the config file: …", but no "Open config file". `file_error` (`crates/zanshin-jj/src/config.rs`) knows the file but no setting, and a `ConfigFault` needs a setting.
- A name that does not resolve in an alias that `immutable_heads()` calls. With `immutable_heads() = 'release()'` and `release() = 'gone'` the card leads to the file of `immutable_heads()`. With only `trunk()` or `builtin_immutable_heads()` set by the user there is no `ConfigFault`, so the card has no file and no button. `config_fault::immutable_heads` looks only at the `immutable_heads()` entry, and jj-lib's resolution error has no alias chain. Found by reading the code, not run.
- An `immutable_heads()` that resolves but fails while jj evaluates it, such as `exactly(none(), 1)`: the graph gets a plain jj-lib error without the setting and its file. `blame_immutable_heads` (`crates/zanshin-jj/src/graph.rs`) returns every error that is no `ResolutionError` unchanged. Found by reading the code, not run.

**Scope.**
1. Reproduce the second and the third fault first. One that does not reproduce is recorded with its reason and not fixed.
2. A config file that is not valid TOML: the card has "Open config file" for that file.
3. A name that does not resolve below `immutable_heads()`: the card names the alias that holds the name, and its file.
4. An `immutable_heads()` that fails on evaluation: the card names the setting and its file. An error in the user's own search stays in the search field.
5. Two missing tests beside this code: an ordinary verb refuses a working copy at an operation that exists but cannot be read as a backend error, not as a stale working copy (`handle_stale_working_copy`, `crates/zanshin-jj/src/snapshot.rs`); and `is_caret` and the two arms of `cut` for a mark of one character and a mark that crosses lines (`crates/zanshin-jj/src/config_fault.rs`).

**For the refine.** What the card says when the file has no valid TOML and so no setting to name. Which alias it names when several levels lie between `immutable_heads()` and the missing name.

**Witnesses.**
- Real-worker tests, one per fault: the reply names the setting (where there is one) and the file. Seen failing before the change.
- A widget test: the card of a file that is not valid TOML has "Open config file", and it opens that file. Seen failing before the change.
- The tests of item 5 change no behaviour; each is seen failing with its line taken back.

**Non-goals.** The look of the card. Which errors jj reports.

**Related:** 14.52.


## Requirements

The faults of criteria 3 and 4 are reproduced first against a real worker (C1). One that does not reproduce is recorded
with its reason and not fixed.

1. **A config file that is not valid TOML** (R1)
   **Given** a user or repository config file that is not valid TOML
   **When** the graph's load fails because of it
   **Then** the card's title is "A jj config file is broken"
   **And** below it stands "jj can't read this file, so it refuses every command in this repository. Your changes are
   safe.", then jj's message, then the file's path
   **And** its buttons are "Retry" and, as the primary one, "Open config file"

2. **The button leads to the repair** (R1)
   **Given** that card
   **When** the user presses "Open config file"
   **Then** Settings opens on the Config file page of that file, with its text as it is on disk
   **And** saving the corrected file works, and the graph then loads without Retry
   **And** for a file Zanshin does not edit (a system or workspace file, for example), the card shows its path and only
   "Retry"

3. **A name that does not resolve below `immutable_heads()`** (R1)
   **Given** an `immutable_heads()` that reaches, directly or through other aliases, a name that does not resolve
   **When** the graph's load fails because of it
   **Then** the card names the alias whose own text holds that name, and the file that sets it
   **And** when that alias is one of jj's defaults, it names the nearest alias above it that the user set
   **And** this also holds when the user set only `trunk()` or `builtin_immutable_heads()`

4. **An `immutable_heads()` that fails on evaluation** (R1)
   **Given** an `immutable_heads()` that resolves but fails while jj evaluates it, such as `exactly(none(), 1)`
   **When** the graph's load fails because of it
   **Then** the card names the setting `immutable_heads()` is read from and its file, with "Open config file" as in
   criterion 2

5. **The user's own search keeps its error** (R1)
   **Given** a search that does not resolve or fails on evaluation
   **When** the graph's load fails because of the search
   **Then** the error stays in the search field, also while `immutable_heads()` is broken in another way

6. **Two missing tests** (R1)
   **Given** the code of Story 14.52
   **When** the story lands
   **Then** a test shows that an ordinary verb refuses a working copy at an operation that exists but cannot be read as a
   backend error, not as a stale working copy
   **And** tests cover a mark of one character and a mark that crosses lines in a broken template
   **And** each was seen failing with its line taken back

## Boundaries

- Must not change: jj's messages and hints, which errors jj reports, the look of the card, and the cards of Story 14.52
  for a broken template and a wrong-typed setting.
- Not in this story: how VoiceOver reads a diagram and how a long diagram line shows (Story 14.57).

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md

## Notes

- Decided (Ralph, 2026-12-07): make a ticket.
- Decision: 2026-12-07 (Ralph) — for a file that is not valid TOML the card names the file, with a title and a sentence
  of its own. With several alias levels it names the alias whose own text holds the missing name, or the nearest one
  above it that the user set. Criteria 1–6 approved.
