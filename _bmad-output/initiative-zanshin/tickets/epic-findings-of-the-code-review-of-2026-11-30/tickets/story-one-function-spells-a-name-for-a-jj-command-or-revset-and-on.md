---
id: 117
type: story
title: "One function spells a name for a jj command or revset, and one a name@remote [fix]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R19]
after: [114]
refined: true
hitl: false
risk: low
---

# One function spells a name for a jj command or revset, and one a name@remote [fix]

## Description

*(Added 2026-12-15, Ralph — found in the refinement of Story 14.114.)*

The app spells a bookmark or tag for a jj command or revset in two parallel ways. One takes only ASCII names as plain, the other follows jj's grammar. So Settings writes `ümlaut@origin`, and the Track command shows `"ümlaut"@origin`. After this story one function spells a name, a second joins name and remote from it, and one function quotes a string.

## Requirements

- **REQ-01 — jj's spelling (R19):** The app shall spell a bookmark or tag in commands and revsets as jj 0.48 prints it in `jj bookmark list`.
- **REQ-02 — Names outside ASCII:** WHEN jj prints a name outside ASCII without quotes, the app's commands shall hold it without jj's quotes.
- **REQ-03 — One function per job:** The app's code shall hold one function for a single name, one for name and remote, and one for a quoted string.
- **REQ-04 — Regression tests:** WHEN the test suite runs, the new tests for REQ-02 shall fail without the change and pass with it.

## Invariants & Boundaries

- Must not change: the spelling of a name that is ASCII only, in every command and revset.
- Must not change: the shell's quotes around an argument, which the terminal needs.
- Must not change: `exact:` before a name with a glob character.
- Must not change: how the interface shows a name (14.114).
- Out of scope: the stricter spelling that `jj op show` prints, and the spelling of file paths in filesets except for the shared quoting of a string.

## Verification

| Case / ID | Input / Condition | Expected Observable Output | Check Method |
| --- | --- | --- | --- |
| REQ-01 | `main`, `foo--bar`, `c++20`, `fix/#123`, a name with a double quote | Today's spelling | Unit test |
| REQ-02 | Track `ümlaut` on `origin` | `jj bookmark track 'ümlaut@origin'` | Unit test, seen failing first |
| REQ-02 | `ümlaut@origin` given to jj for Track, and `ümlaut` for Rename and Delete | jj acts on that bookmark | Test against a real worker |
| REQ-03 | A search through `app/lib` for the old functions | None left | Recorded in the plan |

Verify: the trunk choice in Settings and the Track command show the same name for `ümlaut` on `origin`.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R19

## Notes

- Decided (Ralph, 2026-12-15): make this a story.
- The pairs on 2026-12-15: `_revsetSymbol` and `revsetSymbol` (`graph_actions.dart`) beside `jjRevsetSymbol` (`graph_layout.dart`); `remoteBookmarkSymbol` (`graph_actions.dart`) beside `trunkChoice` (`settings_view_model.dart`); `_stringLiteral` (`graph_actions.dart`) beside `revsetStringLiteral` (zanshin_core). The last two differ for the control characters NUL and DEL; zanshin_core's follows jj's `format_string`.
- Checked on 2026-12-15 with jj 0.48.0 in a throwaway repository: track, untrack, rename, delete, create and `jj log -r` all take such names without quotes.
- Two things from 14.114: (1) The push sheet's Rename mine… chip shows its command from the raw name (push_sheet.dart, _Blocked renameCommand), so fix/#123 shows jj bookmark rename 'fix/#123' …, which jj refuses because rename reads its arguments as revset symbols; GraphBookmarkRename spells them right. This ASCII spelling must change too. (2) Copy name (copiedRefName) uses the same spelling functions: a copied ümlaut loses its quotes with this ticket; add a test for it.
