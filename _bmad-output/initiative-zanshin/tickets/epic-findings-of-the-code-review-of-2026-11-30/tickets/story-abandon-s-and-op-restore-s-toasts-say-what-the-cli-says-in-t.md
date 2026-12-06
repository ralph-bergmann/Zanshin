---
id: 50
type: story
title: "Abandon's and op restore's toasts say what the CLI says in the remaining cases [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R17]
after: []
refined: true
hitl: false
risk: low
---

# Abandon's and op restore's toasts say what the CLI says in the remaining cases [fix] [UI]

## Description

*(Added 2026-12-06, Ralph — residual risks of Story 14.17's closing run.)*

**Motivation.** Two gaps left after 14.17's closing run, both against the jj CLI at the pinned tag:
- An abandon with hidden and visible targets succeeds, and its toast has no "Skipping {n} revisions that are already hidden." line. The CLI prints it before the abandon (`cli/src/commands/abandon.rs`). The closing run covered only the no-op toast.
- The `op restore` toast renders the operation summary with the built-in template; a user's own `templates.op_summary` is ignored (a `shortcut:` comment in `graph_toasts.dart`). The CLI renders the configured template.

**Scope.**
1. The success toast of an abandon that skipped hidden revisions shows the CLI's Skipping line, from `skipped_hidden` (Story 14.17's closing run).
2. The `op restore` toast renders `templates.op_summary` as the CLI does, the user's setting included.

**Witnesses.**
- A real-worker test: abandon of one hidden and one visible revision; the toast holds the Skipping line. Seen failing before the change.
- A real-worker test with a custom `templates.op_summary` in the user config: the toast shows its rendering. Seen failing before the change.

**Related:** 14.17.


## Requirements

Both cases are reproduced first (C1); their witnesses run against a real worker (C2). The CLI reference is the
pinned tag: `cli/src/commands/abandon.rs` and `cli/src/commands/operation/restore.rs` @ v0.48.0.

1. **A mixed abandon's toast starts with the Skipping line** (R17, C3)
   **Given** a repository with one hidden and one visible revision
   **When** the user abandons both
   **Then** the success toast's first line is "Skipping 1 revisions that are already hidden."
   **And** the toast's abandon text follows on the next line, as today

2. **An abandon that skipped nothing shows no Skipping line** (R17)
   **Given** only visible revisions
   **When** the user abandons them
   **Then** the toast has no Skipping line, as today

3. **op restore's toast renders the user's `templates.op_summary`** (R17, C3)
   **Given** a user config whose `templates.op_summary` differs from jj's default
   **When** the user restores an operation
   **Then** the toast reads "Restored to operation: " followed by that template's rendering of the target operation,
   as `jj op restore` prints it
   **And** a user override of `format_timestamp` changes the toast's time the same way

4. **With jj's default template the toast reads as today** (R17)
   **Given** no `templates.op_summary` in the user's config
   **When** the user restores an operation
   **Then** the toast's text is the same as today's
   **And** the op id is set in mono, as today

## Boundaries

- Must not change: the no-op toasts of abandon and op restore (Story 14.17's closing run), the other verbs' toasts.
- Not in this story: colours or labels of the template's output. With a user's own template the whole rendering is
  plain text.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md
- related — Story 14.17's closing run (`skipped_hidden`, the no-op toasts)

## Notes

- Decided (Ralph, 2026-10-23): behave like the CLI. Ticket made at Ralph's request, 2026-12-06.
- The `shortcut:` comment on the op summary in the graph's toasts goes with criterion 3. `zanshin-jj` already
  depends on `jj-cli` and has a template module; the rendering belongs there, not in Dart.
- Decision: 2026-12-06 (Ralph) — the op id stays in mono with jj's default template; a user's own template renders
  as plain text. Criteria 1–4 approved.
