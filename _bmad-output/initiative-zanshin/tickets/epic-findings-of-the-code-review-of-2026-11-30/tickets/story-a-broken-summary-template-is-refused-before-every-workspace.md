---
id: 52
type: story
title: "A broken summary template is refused before every workspace command, as in the CLI [fix]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R2]
after: []
refined: true
hitl: false
risk: medium
---

# A broken summary template is refused before every workspace command, as in the CLI [fix]

## Description

*(Added 2026-12-06, Ralph — deferred by Story 14.50.)*

**Motivation.** The CLI parses `templates.op_summary` and `templates.commit_summary` at the start of every workspace command, before it changes anything, and refuses the command when one is broken (`WorkspaceCommandHelper::new`, `cli/src/cli_util.rs:2129-2147` @ v0.48.0). It also prints the parse diagnostics. Zanshin checks only `op_summary`, only for `op restore` (Story 14.50), and drops the diagnostics.

**Scope.**
1. Every verb that is a workspace command in the CLI refuses a broken `templates.op_summary` or `templates.commit_summary` with the CLI's error, before it writes anything.
2. The refine settles with Ralph what reads do (opening a project, the graph's log), where the CLI refuses too, and where the parse diagnostics show. `docs/rust-error-codes.md` lists template diagnostics as a known gap.

**Witnesses.**
- Parity-oracle scenarios with a broken `op_summary` and a broken `commit_summary` in the user config: the CLI and Zanshin both refuse, and no operation is written. Seen failing before the change.

**Related:** 14.50.


## Requirements

Reproduced first (C1); the witnesses run against the parity oracle or a real worker (C2). The CLI reference is
`WorkspaceCommandHelper::new`, `cli/src/cli_util.rs:2129-2148` @ v0.48.0. It parses three templates, in this order:
`templates.op_summary`, `templates.commit_summary`, and `format_short_change_id_with_change_offset(self)`, which a user
can break through `template-aliases`.

1. **A broken template refuses every verb that is a workspace command** (R2, C3)
   **Given** a user config in which one of the three templates does not parse, or one of the two settings is no string
   **When** the user runs a verb whose CLI command is a workspace command
   **Then** it is refused as `jj.config_error` with the CLI's message and its hint, such as "Did you mean `short`?"
   (`template_parse_error_hint`, `cli/src/command_error.rs:1169` @ v0.48.0; Zanshin drops it today)
   **And** nothing is written: no snapshot, no operation, no file
   **And** with several broken templates, the error names the one the CLI names

2. **Reads refuse too** (R2, C3)
   **Given** the same config
   **When** the app reads through a workspace command (the graph's log, the status, the operation log)
   **Then** the read is refused with the same error, as `jj log` is

3. **A card says which setting is broken** (R2)
   **Given** the graph's load was refused because of one of the three templates
   **When** the graph shows the failure
   **Then** a card in the middle of the graph replaces today's line "The graph could not be loaded ({code})."
   **And** it shows, from top to bottom: the title "A setting in your jj config is broken" with the error glyph; "jj can't
   read `{setting}`, so it refuses every command in this repository. Your changes are safe."; in a mono box the
   template's text with the faulty part marked, jj's reason and jj's hint; the path of the file that sets it
   **And** its buttons are "Retry" and, as the primary one, "Open config file"

4. **The card leads to the repair** (R2, C3)
   **Given** that card
   **When** the user presses "Open config file"
   **Then** Settings opens on the Config file page of the file that sets the broken value: General for the user's file,
   Project for the repository's
   **And** saving the corrected file works while the template is broken, as `jj config edit` does, and the graph then
   loads without Retry
   **And** when Zanshin cannot edit that file (a system or workspace file, for example), the card shows its path and only
   "Retry"

5. **Every other failed load uses the same card** (R2)
   **Given** the graph's load failed for another reason that shows today's line
   **When** the graph shows the failure
   **Then** the card shows the title "The graph could not be loaded", jj's message and its hints, and "Retry"
   **And** for a `jj.config_error` whose setting and file Zanshin knows, such as a broken `immutable_heads()`, it names
   them and has "Open config file" as in criterion 4

6. **An old graph does not look current** (R2)
   **Given** a graph that was loaded before and whose reload failed
   **When** the card shows
   **Then** the old graph stays behind it, dimmed, and takes no input until a load succeeds

7. **The card in both themes, by keyboard and by VoiceOver** (R2)
   **Given** Paper or Night, and a window at its smallest size
   **When** the card shows
   **Then** it is built from the design system's parts, stays inside the visible graph area and scrolls a long message
   **And** its buttons are Tab stops, and VoiceOver announces the title and the reason
   **And** the design system describes the card (sync #45)

8. **Parse diagnostics are reported** (R2, C3)
   **Given** one of the three templates parses with a diagnostic
   **When** a verb runs
   **Then** its reply carries the warning `jj.template_diagnostic` with the CLI's text, where the CLI prints it
   **And** `docs/rust-error-codes.md` no longer lists this as a gap

## Boundaries

- Must not change: verbs and calls whose CLI command is no workspace command (the config calls, init, clone), and what
  a valid template renders; the revset error in the search field and the stale working copy's notice; the empty graph's
  words.
- The check must run once per call, in the step every verb shares. `op restore`'s own check goes.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md

## Notes

- Decided (Ralph, 2026-12-06): make a ticket. Behaving like the CLI is decided (Ralph, 2026-10-23).
- Decision: 2026-12-06 (Ralph) — reads refuse too, as in the CLI, and the graph then shows a card that names the broken
  setting and leads to its file, after he asked what the user sees and whether it helps and looks good. Criteria 1–8
  approved.
- jj's own message names neither the setting nor the file, so the worker has to send both with the error.
