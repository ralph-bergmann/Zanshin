# Glossary

One name for each thing in Zanshin (Ralph, 2026-12-18). Use it in UI texts, VoiceOver, the design system, tickets,
documents and new code.

1. **jj's word wins.** What jj has a word for is called as in jj's own glossary, `docs/glossary.md` in `../jj` at the
   pinned tag. This file lists a term of jj only where jj has two words for it, or where a Git user expects another one.
   The one exception is the panel with jj's operation log: Undo Timeline also tells a Git user what it is for.
2. **Each part of the UI has one name.**
3. **jj's own text is shown as jj wrote it**, also where it uses another word.

How to read the tables:

- "In the code" names the types that stand for the term, and the components of the design system, marked (design). An
  older name stays until a ticket asks for the change.
- "Not" lists words that must not stand for this thing. They can be right for another one.
- A new thing that the user sees, or that tickets and documents speak of, needs a name here. Propose it to Ralph, and
  use it once he has agreed. A name that only the code uses needs no entry.

## Changes and commits

| Term | Meaning | In the code | Not |
|---|---|---|---|
| change | jj's unit of work, one card in the graph. It keeps its change ID when it is rewritten. For what differs in files, a text says "file changes" or names the files or lines. | `Change`, `ChangeCard` (design) | commit, revision, node |
| commit | One version of a change, with its own commit ID. The word for what is fetched, pushed and signed, and in jj's fixed terms: immutable commits, hidden commits, private commits. | `CommitContent` | revision |
| revision | jj's second word for commit. Only for what the user types to name one, as after `-r`. | `RevisionRef` | |
| change ID, commit ID | Written as jj writes them, with "ID" in capitals. | `ZsChangeId`, `ZsCommitId` | id, hash, SHA |
| description | The whole text of a change. | `CommitContent` | message, commit message |
| subject | The first line of a description. The lines after it are the details. | `InspectorDraft`, field `summary` | summary, title |
| working copy, `@` | The files on disk, and the change they belong to. | | working tree, HEAD |
| hidden commit | A commit that jj no longer shows, because it was abandoned or rewritten. | | deleted commit |
| elided commits | Commits between two shown changes that the revset leaves out. `jj log` prints "(elided revisions)" for them. | `GraphGapKind` | hidden commits |

## Bookmarks, tags and remotes

| Term | Meaning | In the code | Not |
|---|---|---|---|
| bookmark | What Git calls a branch. Only a comparison with Git says "branch". | `Bookmark`, `BookmarkRow` | branch |
| ref | A bookmark or a tag. Only in code and documents: a UI text says "bookmark or tag". | `GraphRef`, `RefKind` | |
| track, untrack | To let a bookmark or tag follow the one of the same name on a remote. In a sentence also "start tracking" and "stop tracking", as jj writes it. | | link, follow, upstream |
| fetch | To get new commits, bookmarks and tags from a remote. | `SyncModel` | pull, sync, update |
| Reload | To read the project and the graph again and ask the remotes what changed there. Nothing is downloaded. | `ProjectRefresh` | refresh, sync |

## The project window

| Term | Meaning | In the code | Not |
|---|---|---|---|
| project window | The window with the graph of the open project. | `HomePage` | main window |
| toolbar | The row of controls at its top. | `ShellTopBar` | top bar, title bar |
| project capsule | The control in the toolbar with the project's name. It opens the Project menu. | `ProjectCapsule` | |
| View options | The button in the toolbar, and its popover, for how the graph looks. | `GraphViewOptionsButton` | graph view, display settings |
| rail | The column of buttons at the left edge. | `ShellRail` | sidebar |
| panel | What a click on a rail button or the bell opens: Bookmarks, Tags, Undo Timeline, Notifications. | `PinnedPanel` | sidebar, pane, flyout |
| preview | The short form of a panel that shows while the pointer rests on its button. | `RailPreview`, `Callout` (design) | callout, flyout |
| inspector | The area at the right with the selected change: its description, files and diff. | `GraphInspector` | details, change details, sidebar |
| composer | The form in the inspector that describes a commit or a split. | `ComposerVerb` | commit form |
| minimap | The small picture of the whole graph. | `GraphMinimap` | overview |
| Undo Timeline | The panel that shows jj's operation log and takes the repository back to an earlier operation. | `UndoTimelinePanel` | history |
| toast | A short message that pops up and goes by itself. A UI text calls it a "message". | `ZsToast`, `ShellToasts` | notification, note |
| Notifications | The panel behind the bell. It keeps the messages of the toasts. | `NotificationsRailItem` | message list |
| notice | A message at the top of the graph that stays until its cause is gone. | `StaleNotice`, `GraphOutOfDateNotice` | banner, hint |
| popover | A small box that opens beside a control or card. | `ZsPopover` | sheet, dialog |
| island | The glass surface of the floating controls. Only in code and documents. | `ZsIsland` | |

## The graph

| Term | Meaning | In the code | Not |
|---|---|---|---|
| graph | The view of the changes in the project window. | `GraphView` | commit graph, log, history |
| card | The box of one change in the graph. | `GraphCard`, `ChangeCard` (design) | node |
| card menu | The menu of a change, opened with a right-click, with the context-menu key or ⇧F10, or with VoiceOver's "Show menu". | `GraphCardMenu` | context menu, right-click menu |
| peek | The box beside a card with the main facts of its change. It shows while the pointer rests there. | `GraphPeek`, `PeekCard` (design) | hover card, callout |
| stack | A run of changes that is collapsed into one card. | `GraphStackCard`, `StackCard` (design) | group, run |
| gap | The place in the graph where commits are elided, or where history goes on outside the revset. | `GraphGap` | break, cut |
| chip | The label of a bookmark or tag. | `BookmarkChip` (design) | pill, badge, flag |
| @ pill | The button that scrolls to the working copy. | `AtPill` | locator |
| day axis | The dividers and labels of the days in the layout Free. | `DayAxis` (design) | |
| hatch | The pattern on the card of an immutable commit. | `HatchSwatch` | |

## Diff and search

| Term | Meaning | In the code | Not |
|---|---|---|---|
| part | The least of a diff that can be picked: a run of changed lines. | `HunkKey`, `InspectorPartSource` | hunk, section, piece, work |
| pick, unpick | To choose with a checkbox what an action takes: files and parts in the inspector, rows in the Push window. | `InspectorCheck` | select, tick, check |
| select | To make a change the one that the inspector shows, or to select text. | | pick |
| Viewed | The mark on a file that the user has looked at. | `InspectorViewedStore` | read, reviewed |
| file mask | A pattern that hides files in the inspector. | `FileMaskMatcher` | filter, glob |
| search | What the user types in the search field. It filters the graph or goes to a change. | `GraphSearchController` | query |
| configuration | An entry of the window jj log Configurations, built in or made by the user: a named revset for the graph. The default configuration is the one the search field returns to. | `GraphConfigView` | variant, view, default search |

## Windows

| Term | Meaning | In the code | Not |
|---|---|---|---|
| dialog | A window that asks or says one thing and closes with a button. It belongs to another window and stays in front of it. | `ZsConfirmDialog`, `ZsSheet`, `ConfirmDialog` (design) | sheet, confirmation, alert |
| Push window | The window that sends bookmarks and tags to remotes. | `PushWindow`, `PushSheet`, `PushDialog` (design) | Push sheet, Push dialog |
| jj log Configurations | The window with the configurations. | `RevsetConfigsWindow`, `RevsetDialog` (design) | revset dialog |
| Projects window | The window with the list of projects. Not the project window. | `ProjectsWindow` | project list |
| Settings window | Zanshin's settings, with one tab for all projects and one for the open project. | `SettingsWindow` | Preferences |

## Projects and files

| Term | Meaning | In the code | Not |
|---|---|---|---|
| project | A folder with a jj repository that Zanshin lists and opens. | `ProjectSession` | repository, workspace |
| repository | jj's or Git's repository itself: where it is created, cloned, converted or configured. | `RepoHandle` | project |
| folder | A folder on disk, as macOS calls it. | | directory |
| user config, repository config | jj's config files for all repositories and for one. | `ConfigScope` | user file, project config |

## Actions

| Term | Meaning | In the code | Not |
|---|---|---|---|
| action | What the user starts in Zanshin with a click, a key, a menu item or a drop. | `GraphAction`, `DropAction` | operation, verb |
| command | The `jj` command line that an action runs. | | |
| verb | A call of `zanshin-jj` that changes something, as one jj command does. Only in code and documents. | `SelectTreeVerb` | action, command |
| operation | An entry in jj's operation log. | `Operation` | a running push, fetch or clone |
| Create | To make a new bookmark or tag: `jj bookmark create`, `jj tag set`. | | add, set |
| Move | To put a change, bookmark or tag elsewhere: `jj rebase`, `jj bookmark move`, `jj tag set --allow-move`. | | rebase, set |
| Describe | To write the description of a change: `jj describe`. | | edit description |
| Discard | To set the picked parts back to the parent's content: `jj restore`. Also for typed text that is not saved. | | restore, revert, reset |
| Revert | To make a new change that undoes another: `jj revert`. In the config editor, as on the Mac: back to the saved file. | | undo |
| Restore | To take the repository back to an earlier operation: `jj op restore`. | | reset |
| expand, collapse | To open or close what stays as one line or card: a stack, a file's diff, a group. Show and Hide are for what goes away. | | fold, unfold |
