---
id: 70
type: story
title: "The notifications list names the bookmarks and tags that Fetch and Reload found changed [feature] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R19]
after: []
refined: true
hitl: false
risk: low
---

# The notifications list names the bookmarks and tags that Fetch and Reload found changed [feature] [UI]

## Description


*(Added 2026-12-08, Ralph.)*

**Motivation.** After a Fetch or a Reload the message says only how many bookmarks changed ("Fetched from origin · 4 bookmarks changed", "4 bookmarks changed on origin"). The tooltip of the Fetch button names the bookmarks that a check found, but only until the next Fetch. The toast goes by itself, so it stays short; the list behind the bell is there to read later and has room for the names. When a Fetch changed only tags, the message is just "Fetched from origin" and nothing says what changed.

**Scope.**
1. In the notifications list, the message of a Fetch and of a Reload also names each changed bookmark and tag, one per line: its name, its remote, and whether it is new, updated or deleted.
2. The toasts keep their text and their height.
3. A folded row shows the message and the first name; the rest is behind the "Show more" that the list already has.
4. Tags are named too, also when a Fetch changed only tags.
5. The names stay in the list as they were when the message came, also after a later Fetch and after the project was closed.
6. VoiceOver reads the names in the list.
7. The design system gets the same rule: `Notifications.prompt.md`, the component and the bundle.

**What is there.** Both results already hold the names and the kind of change, so no Rust or FFI change is expected: `GitFetchResult.changedBookmarks` and `changedTags` (`GitRefUpdate`), and `RemoteRefChange` for Reload's check. `_fetchedEntry` and `_reloadedEntry` (`app/lib/src/features/sync/sync_model.dart`) use only their number. A row of the list reads the same `ZsToast` as the toast (`ShellToastEntry.build`, `app/lib/src/features/shell/shell_toasts.dart`), so a text for the list alone is new.

**For the refine.** The exact form of a line (example: `main@origin updated`), and how close it stays to what `jj git fetch` prints. How a bookmark and a tag are told apart. The order of the lines. Whether very many names need a limit. Where the names stand beside jj's warnings and beside the reason why a remote could not be checked. Whether the callout of the bell shows them too.

**Witnesses.**
- A widget test: after a Fetch with changed bookmarks and tags, the unfolded row names each with its kind of change, and the toast shows the same text as before. Seen failing before the change.
- A widget test: the same for a Reload whose check found changes on two remotes.
- A widget test: a Fetch that changed only tags names them in the list.
- A widget test: a later Fetch does not change the names of an earlier row.

**Non-goals.** Names that open the commit in the graph: after a Reload the commits are often not fetched yet. A message from the check in the background: it stays silent, and the number and the tooltip of the Fetch button stay as they are. The messages of a push.

**Related:** 14.54, 14.64, 14.67.


## Requirements

1. **A Fetch names what it changed** (R19)
   **Given** a Fetch that changed bookmarks or tags
   **When** its message shows in the notifications list
   **Then** below the message stands one line per changed ref, in mono, as `jj git fetch` prints it:
   `bookmark: main@origin [updated] tracked`, `tag: v1@origin [new] untracked`
   **And** the kinds are jj's words: `new`, `updated`, `deleted`
   **And** the order is jj's: bookmarks first, then tags, each by name

2. **A Reload names what its check found** (R19)
   **Given** a Reload whose check found changes on one or more remotes
   **When** its message shows in the notifications list
   **Then** below the message stands one line per changed ref in the same form, without the tracked part:
   `bookmark: main@origin [updated]`
   **And** a created ref reads `[new]`, a moved one `[updated]`, a deleted one `[deleted]`
   **And** the order is: by remote as the message names them, then bookmarks before tags, each by name

3. **Tags only** (R19)
   **Given** a Fetch that changed only tags
   **When** its message shows in the notifications list
   **Then** the list names those tags as in criterion 1

4. **At most 20 names** (R19)
   **Given** a message with more than 20 changed refs
   **When** its row is unfolded
   **Then** the row shows the first 20 lines and then "… and ‹n› more"

5. **Where the names stand** (R19)
   **Given** a message with names, jj's warnings, or reasons why a remote could not be checked
   **When** its row is unfolded
   **Then** the order is: the message as today, the names, then the warnings and the reasons
   **And** a folded row shows the message and the first name, and "Show more" opens the rest

6. **The toasts stay as they are** (R19)
   **Given** a Fetch or a Reload with changed refs
   **When** its toast shows
   **Then** the toast has the same text and the same height as before this story

7. **The names stay as they were** (R19)
   **Given** a row with names
   **When** a later Fetch or Reload runs, or the project is closed and opened again while the app runs
   **Then** the row keeps the names it had when the message came

8. **The bell's callout and VoiceOver** (R19)
   **Given** a message with names
   **When** it shows in the bell's callout, or VoiceOver reads its row
   **Then** the callout shows the same row as the list, folded as in criterion 5
   **And** VoiceOver reads the names of the row, also while it is folded

9. **The design system says the same** (R19)
   **Given** the repo-kept design system
   **When** the story lands
   **Then** `Notifications.prompt.md`, the component and the bundle show a row with names as in criteria 1, 4 and 5

## Boundaries

- Must not change: the text and the height of the toasts, the number and the tooltip of the Fetch button, the silence
  of the check in the background on a failure.
- Not in this story: names that open the commit in the graph, a message from the check in the background, the
  messages of a push.

## Verification

- A widget test: after a Fetch with changed bookmarks and tags, the unfolded row names each with its kind, in jj's
  order, and the toast shows the same text as before. Seen failing before the change.
- A widget test: the same for a Reload whose check found changes on two remotes. Seen failing before the change.
- A widget test: a Fetch that changed only tags names them in the list. Seen failing before the change.
- A widget test: 25 changed refs show 20 lines and "… and 5 more".
- A widget test: a row with names and a warning shows the names before the warning; folded, it shows the message and
  the first name.
- A widget test: a later Fetch does not change the names of an earlier row.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md
- design — _bmad-output/implementation-artifacts/design_system/components/overlays/Notifications.prompt.md
- jj — `git -C ../jj show v0.48.0:cli/src/git_util.rs`, `print_imported_changes` (the line form)

## Notes

- Decided (Ralph, 2026-12-08): the toast stays as it is, the notifications list gets the names; Fetch and Reload, bookmarks and tags.
- Decision: 2026-12-09 (Ralph) — a name line is jj's line, in mono; Reload's lines end after the bracket, since its
  check has no tracked flag.
- Decision: 2026-12-09 (Ralph) — at most 20 names per row, then "… and ‹n› more": about 320 px, under half the
  notifications panel on a laptop.
- Decision: 2026-12-09 (Ralph) — the names stand between the message and the warnings; the bell's callout shows them in
  the same row.
- What is there: a list row reads the same `ZsToast` as the toast (`_Row`, `notifications_rail_item.dart`), so a text
  for the list alone is new. Reload's `RemoteRefChange` has no remote field; the remote is the key of its map.
- Decision: 2026-12-09 (Ralph) — criteria 1–9 approved, with their texts.
