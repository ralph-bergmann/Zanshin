---
id: 108
type: story
title: "The inspector's file menu ignores a file, a kind of file or a folder [feature] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
after: []
refined: true
hitl: false
risk: medium
---

# The inspector's file menu ignores a file, a kind of file or a folder [feature] [UI]

## Description

*(Added 2026-12-14, Ralph — the idea comes from Sourcetree's ignore dialog.)*

To ignore a file, Ralph has to edit an ignore file by hand. In jj that is not even enough: jj tracks new files by itself,
so every file the inspector shows is tracked, and a tracked file stays tracked when a rule matches it. From now on
"Ignore…" in the file's menu does both: it writes the rule and stops tracking the files the user picks.

Three terms:

- The **rule** is the one line the dialog writes.
- A **matched file** is a tracked file in `@` that the rule matches, also one that is not in `@`'s file list because it
  is unchanged.
- A matched file is **committed** when a parent of `@` has it, else it is **new**.

This is a new feature that Ralph added to this epic, so it covers none of its requirements; the ids below are local.

## Requirements

**The menu and the choices**

1. **REQ-01 — Menu row:** The menu of a file or a folder in `@`'s file list shall have "Ignore…", which opens the dialog.
2. **REQ-02 — Other changes:** WHILE the inspector shows another change than `@`, the menu shall not have that row.
3. **REQ-03 — What, for a file:** The dialog shall offer this file, files with this name, files with this extension,
   files with this extension in this folder, the folder, and a typed pattern.
4. **REQ-04 — What, for a folder:** The dialog shall offer the folder and a typed pattern.
5. **REQ-05 — What fits:** The dialog shall leave out a choice that does not fit, such as the extension of `Makefile` or
   the folder of a file in the project's root.
6. **REQ-06 — Where:** The dialog shall offer ".gitignore in the project", ".gitignore in ‹folder›/", "‹path› (not
   committed)" for `info/exclude`, and "Global ignore file (‹path›)".
7. **REQ-07 — Real paths:** The dialog shall show the paths jj reads, from the project's folder or with `~`, cut in the
   middle where one is too long.
8. **REQ-08 — Global file:** The global ignore file shall be `core.excludesFile`, else `$XDG_CONFIG_HOME/git/ignore`, else
   `~/.config/git/ignore`.
9. **REQ-09 — Reach:** Below the place the dialog shall say "Committed with the project.", "Holds in this repository
   only." or "Holds in all repositories on this Mac."
10. **REQ-10 — Open list:** WHEN the user clicks beside the open list of places, the list shall close and the dialog shall
    stay open.

**The rule and the files**

11. **REQ-11 — Rule shown:** The dialog shall show the exact line it will write.
12. **REQ-12 — Escaping:** WHEN a name contains `*`, `?`, `[`, `\`, a leading `#` or `!`, or a trailing space, the rule
    shall match only that name.
13. **REQ-13 — Matched files:** The dialog shall list every matched file in two groups, the new ones and the committed
    ones.
14. **REQ-14 — The user decides:** Each matched file shall have a checkbox that says whether to stop tracking it.
15. **REQ-15 — Whole group:** Each group shall have a checkbox that turns all its files on or off.
16. **REQ-16 — At the start:** New files and the file or folder the menu was opened on shall start checked, other
    committed files unchecked.
17. **REQ-17 — Warning:** WHILE a committed file is checked, the dialog shall warn that others lose it when they pull, and
    that moving to an older change and back deletes it on this disk too.
18. **REQ-18 — Unchecked files:** WHILE a matched file is unchecked, the dialog shall say that jj keeps tracking it
    despite the rule.

**What "Ignore" does**

19. **REQ-19 — Write:** WHEN the user confirms, the app shall append the rule to the chosen file.
20. **REQ-20 — Untrack:** WHEN the rule is written, the app shall run `jj file untrack` on the checked files.
21. **REQ-21 — On disk:** The untracked files shall stay on disk.
22. **REQ-22 — Nothing checked:** WHILE no file is checked, confirming shall only write the rule.
23. **REQ-23 — No duplicate:** IF the file already has that line, THEN the app shall not write it again.
24. **REQ-24 — New file:** IF the ignore file or its folder does not exist, THEN the app shall create it.
25. **REQ-25 — Rest untouched:** The app shall keep the rest of the file byte for byte, and use its line endings for the
    rule.
26. **REQ-26 — Symbolic link:** IF the ignore file is a symbolic link, THEN the app shall write to its target and keep the
    link.
27. **REQ-27 — Refused:** IF jj refuses to untrack, THEN the app shall put the ignore file back as it was.
28. **REQ-28 — Reason:** IF writing or untracking fails, THEN the dialog shall stay open with the reason, jj's word for
    word.
29. **REQ-29 — Toast:** WHEN it is done, a toast shall name the rule and how many files are no longer tracked.
30. **REQ-30 — Undo:** WHEN files were untracked, the toast shall offer Undo, which runs `jj undo`.
31. **REQ-31 — Rule stays:** WHEN the user clicks Undo, the rule shall stay, and the next toast shall say so.
32. **REQ-32 — Design system:** The design system shall describe the dialog, and `Select.jsx` shall close its list on a
    click inside a dialog.

## Invariants & Boundaries

- The rule's effect is what jj makes of it: which files match and whether a file is ignored comes from the reader of
  ignore files that jj's snapshot uses, not from a matcher of our own.
- `jj file untrack` behaves as today, also its refusals and warnings.
- Non-goals: an editor for ignore files; removing rules; `!` rules other than by hand as a pattern; jj's
  `snapshot.auto-track`, which Git does not know; `info/exclude` per worktree.

## Verification

A witness is a test seen failing before the change. "Real repository" means a Rust test in which jj reads the rule.

| Requirement | Condition | Expected | Check |
| --- | --- | --- | --- |
| 01, 02 | A file and a folder in `@`; the same in another change | The row is there; it is missing | Widget test, witness |
| 03–05 | `build/out.log`, `Makefile`, a folder | The choices that fit, and the rule for each | Widget test |
| 06–08, 19 | Each place; colocated and not; `core.excludesFile` set and not | The rule stands in the file jj reads, and jj ignores a new matching file | Real repository |
| 09, 10 | Each place; a click beside the open list | The right line; only the list closes | Widget test |
| 12 | `a[1].txt`, `*.txt`, `#x`, `!x`, a trailing space | Only that file is ignored | Real repository |
| 13 | `*.log` with a new, a changed and an unchanged committed file | All three, in the right group | Real repository and widget test |
| 14–16, 18 | Opened on a new and on a committed file | The checkboxes start as required; a group's checkbox turns all on and off | Widget test |
| 17 | A committed file is checked, then unchecked | The warning shows, then goes | Widget test |
| 20–22 | One of two committed files is checked | `@` deletes only that one; both are on disk | Real repository |
| 23–26 | The line exists; no file; CRLF and no last line break; a symbolic link | As required | Rust test |
| 27, 28 | A later `!` rule takes the file back; the file is read-only | The file is as before; the dialog shows the reason | Real repository and widget test |
| 29–31 | Two files untracked, then Undo | The toast says so; the files are tracked again; the second toast names the rule | Widget test |
| 32 | — | The design system's checks in the gate are green | Gate |

Verify: Ignore `build/out.log`, new in `@`, by its extension in the project's `.gitignore`. The rule stands in the file,
the file leaves `@` and stays on disk, and a new `.log` file does not show up. A committed `logs/server.log` is listed
unchecked; checked, the dialog warns.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md
- design — _bmad-output/implementation-artifacts/design/Ignore Study.html, variant A, with the checkboxes
- design — _bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md

## Notes

- Decision: 2026-12-14 — "Ignore…" also stops tracking, with a warning for a committed file (Ralph). He wants to try it in
  the running app and may change his mind then.
- Decision: 2026-12-14 — variant A of the study, one row that always opens the dialog (Ralph).
- Decision: 2026-12-14 — no "Only me" for the last two places (Ralph). It sounds odd, and a global ignore file can be
  checked in, as dotfiles are. Not "Local ignore file" either: it does not say where the file is, so the choice shows the
  path. `info/exclude` is not called `.gitignore`, as that is not its name. Without colocation its path is
  `.jj/repo/store/git/info/exclude`.
- Decision: 2026-12-14 — when jj refuses the untrack, the rule goes again and the dialog stays open with jj's text (Ralph).
- Decision: 2026-12-14 — the dialog lists every matched file, and the user decides for each what happens to it; the app
  offers all ways and decides nothing for the user (Ralph).
- Decision: 2026-12-14 — REQ-16: only new files and what the user clicked start checked, so nothing committed is deleted
  that the user did not pick (Claude's proposal, approved by Ralph).
- Decision: 2026-12-14 — each group of matched files can be folded (Ralph; he saw the dialog while it was built: a rule
  such as `*.g.dart` can match hundreds of files). The heading keeps its checkbox and count while folded. The groups start
  unfolded if both fit into the list without scrolling, else folded. The file the menu was opened on stands first in its
  group. No search field for now. The story's closing run builds this, not the story run.
- In the study a click beside the open "Add to" list does not close it: the design system's `ConfirmDialog` and `Dialog`
  stop the mouse press, and `Select` listens for it on the document. `ZsSelect` in the app closes on a click outside and
  has a test for it, but not inside a dialog.
- Risk medium: untracking a committed file deletes it for others after a push.
- Tried with jj 0.48.0 on 2026-12-14, colocated and not: a rule alone changes nothing for a tracked file; `info/exclude`
  works in both; after untracking a committed file, `jj edit @-` and back deleted it from disk; `jj undo` after the
  untrack brings the tracking back and leaves the rule, also in `.gitignore`; `jj file untrack` refuses `a[1].txt` with an
  unescaped rule and takes it with an escaped one.
- What is there: `inspectorPathMenu` in app/lib/src/features/graph/graph_inspector.dart builds the menu. `fileUntrack`
  goes down to `crates/zanshin-jj/src/wc_ops.rs`, where `base_ignores` already finds the global file and `info/exclude`.
  New: writing the rule and listing the files a rule matches. No app code calls `fileUntrack` yet.
