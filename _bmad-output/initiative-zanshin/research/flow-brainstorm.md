# Flow button: brainstorm (paused 2026-11-26)

**Status:** paused, nothing decided yet. Ralph wants to sleep on the options below before we write a design or stories. This note is not a design, just where the conversation stopped.

## What Ralph actually needs

The 2026-11-26 feedback asked for a "Flow" button: pick Git Flow or GitHub Flow once, then start, finish and pause features, hotfixes and releases. When we talked it through, the real need turned out much smaller:

- His team names feature branches `feature/…`. Twice a colleague pointed out that one of Ralph's branches lacked the prefix.
- His workflow is: "Create bookmark here…" in the card or bookmark menu, paste the JIRA title (ticket number included), Enter. The name sheet starts empty, so the prefix gets left out.
- The goal is that this same motion (click, ⌘V, Enter) produces a `feature/…` name without him having to remember it.

**Proposed non-goal (Ralph has not objected):** a full Git Flow or GitHub Flow assistant (finishing a feature with a merge, releases, hotfixes, pull requests). GitHub Flow would also need a GitHub connection, which Zanshin does not have.

## Facts found

- The bookmark name sheet sends exactly the field text: `jj bookmark create <name> -r <id>` (`_createBookmarkRequest`, `app/lib/src/features/graph/graph_card_menu.dart`).
- jj parses a bookmark name as a revset symbol (`parse_bookmark_name` → `revset::parse_symbol`, `cli/src/revset_util.rs` @ v0.47.0). An unquoted name with spaces does not parse.
- The push sheet's change row names a new bookmark from `templates.git_push_bookmark` (default `push-<change id>`; Story 9.51). Setting it to `'"feature/" ++ change_id.short()'` in the repo config gives prefixed names with no code, but the names are not readable. That path is not how Ralph creates his branches.

## Options on the table

- **A. Prefix pre-filled in the name field** (Claude's pick). The field starts as `feature/` with the cursor after it, so a paste lands behind the prefix. It is the smallest change and the name sent to jj stays the field text. Weak spots: ⌘A then ⌘V wipes the prefix, and names like `main` or `release/1.2` need the prefix deleted by hand.
- **B. Prefix picker in front of the field** (`[feature/ ▾]` plus the name). A paste cannot remove it, and switching to `bugfix/` or no prefix takes one click. It needs more UI and a new composition in the design system.
- **C. Warn only.** If the prefix is missing, the sheet shows a hint with an "Add prefix" action. This stops the mistake but saves no time.

For every option, the proposal is one prefix setting **per project** in Settings › Project, where empty keeps today's behavior. The team repo wants `feature/`, Ralph's own repos probably do not.

## Open questions for the next session

1. Which of A, B or C?
2. Is `feature/` the only prefix, or are `bugfix/` and `hotfix/` needed too? More than one prefix favors B.
3. Does the pasted JIRA text contain spaces? If it does, jj refuses the name, and the sheet may also need to turn spaces into `-`.

Once these are answered, the result is most likely one story (Settings field plus name-sheet behavior), not an epic.
