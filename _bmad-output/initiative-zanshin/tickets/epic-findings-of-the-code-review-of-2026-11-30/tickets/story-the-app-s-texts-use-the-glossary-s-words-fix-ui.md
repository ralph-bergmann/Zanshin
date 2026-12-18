---
id: 133
type: story
title: "The app's texts use the glossary's words [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R16]
context:
  - _bmad-output/project-context.md
  - _bmad-output/initiative-zanshin/glossary.md
  - _bmad-output/implementation-artifacts/design_system/readme.md
  - _bmad-output/implementation-artifacts/design_system/components/push/PushDialog.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/content/DiffView.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/forms/Checkbox.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/forms/Switch.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/forms/TextField.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/graph/ChangeCard.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/graph/CopyId.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/graph/GraphEdge.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/menus/Menu.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/overlays/DragGhost.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/overlays/PeekCard.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/overlays/Toast.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/search/GraphSearch.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/search/RevsetDialog.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/search/SearchMenu.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/settings/ConfigFilePage.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/settings/ImmutablePage.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/surfaces/Popover.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/window/Window.prompt.md
after: [132]
refined: false
hitl: false
risk: low
---

# The app's texts use the glossary's words [fix] [UI]

## Description

*(Added 2026-12-18, Ralph — the glossary of the same day, read against every text of the app.)*

One thing has several names in the app: a part of a diff is a "part", a "hunk", a "piece" or "work". After this story
the texts below use the glossary's word. Where a text also said something untrue or left out the reason, the new one
puts that right.

## Requirements

All of them belong to R16 (one rule, and what follows it).

- **REQ-01 — The words:** The app shall show each text of the table "Texts" in its new wording.
- **REQ-02 — Plurals:** The plurals, selects and placeholders of a changed text shall stay.
- **REQ-03 — Everything goes:** WHILE nothing is picked on @, the composer's row with all files shall read "Everything".
- **REQ-04 — A new tag:** WHEN the user creates a tag, the toast shall read "Created tag v1.5.0 on ovknlmro" and the
  Edit menu "Undo Create Tag v1.5.0".
- **REQ-05 — A moved tag:** WHEN the user moves a tag, the toast shall read "Moved tag v1.5.0 to ovknlmro" and the Edit
  menu "Undo Move Tag v1.5.0".
- **REQ-06 — Heading "Files":** Beside the heading "Files" the inspector shall show the number of files alone, as "6".
- **REQ-07 — VoiceOver for the number:** VoiceOver shall read this number as "6 files".
- **REQ-08 — Repository config:** WHERE a setting's value comes from the repository, its hint shall read "From repository
  config".
- **REQ-09 — Design system and catalogue:** The design system's cards, components and UI kit, the texts that its rules
  quote, and the app's catalogue shall use the new wording.

### Texts

"…" in a cell stands for words that stay.

**The inspector and the composer**

| Key | Today | New |
| --- | --- | --- |
| `inspectorSelectAll` | Select all | Pick all |
| `inspectorDeselectAll` | Deselect all | Unpick all |
| `inspectorComposerSelected` | Selected | Picked (and "Everything", REQ-03) |
| `inspectorComposerBookmarksStay` | … on this change, with the selected part | … on this change, with what you picked |
| `inspectorModeCheck` | Select the executable bit change | Pick the executable bit |
| `inspectorComposerSummaryAt` | Summary of what you did | Subject: what you did |
| `inspectorComposerSummarySplit` | Summary of the selected changes | Subject: what the picked parts do |
| `inspectorSummary` | Summary | Subject |
| `inspectorSplitAllHint` | Every change is picked — … To describe this change, click its title. | Everything is picked — … To describe this change, click its description. |
| `inspectorChanges` | Changes | Files |
| `inspectorLoadingChanges` | Loading changes | Loading files |
| `inspectorEmptyWorkingCopy` | No changes yet — … | No file changes yet — … |
| `inspectorEmptyMerge` | A merge — no changes of its own. | A merge — no file changes of its own. |
| `inspectorAbsorbNothing` | …: no hunk belongs to an earlier change. | …: no part belongs to an earlier change. |
| `inspectorViewedFolded` | Viewed — diff folded away. Click to show it again. | Viewed — diff collapsed. Click to expand it. |
| `inspectorDescribeHint` (VoiceOver) | Edit description | Describe |
| `inspectorLabel` (VoiceOver) | Change details | Inspector |
| `inspectorCopyIdHint` | Copies the full id | Copies the full ID |
| `inspectorIdCopyFailed` | … Select the id to copy it. | … Select the ID to copy it. |
| `inspectorParentCopy` | Copy change id | Copy change ID |
| `dragDiffHunksOf` | a hunk of {name}, {count} hunks of {name} | a part of {name}, {count} parts of {name} |
| `dragDiffHunksFrom` | {count} hunks from {files} files | {count} parts from {files} files |
| `tipAbsorb` | Moves each piece of this change’s work into … | Moves each part of this change into … |
| `tipDiscard` | Sets the picked work back to … | Sets the picked parts back to … |
| `tipCommit` | Puts the picked work into a change with this description; … | Puts the picked parts into a change with this description; … |
| `tipSplit` | Splits the picked work off into a change of its own, … | Splits the picked parts off into a change of their own, … |
| `settingsDiffContextHint` | Unchanged lines shown around each change. | Unchanged lines shown around each part. |
| `diffOptionsNote` | … A Context lines pick writes jj’s … | … Choosing Context lines writes jj’s … |

**The graph, its cards and the search**

| Key | Today | New |
| --- | --- | --- |
| `gapTitleIndirect` | Commits hidden between these changes | Commits elided between these changes |
| `gapTitleHiddenMerge` | A hidden merge sits below this change | An elided merge sits below this change |
| `gapHiddenCommits` | Hidden commits | Elided commits |
| `gapDescHiddenMerge` | The only parent is hidden and is itself a merge, … | The only parent is elided and is itself a merge, … |
| `gapLegendTitle` | This revset hides part of the history | This revset leaves out part of the history |
| `gapLegendDashedText` | commits in between are hidden | commits in between are elided |
| `graphViewTitle` | Graph view | View options |
| `peekHintMutable` | Click: details · Double-click: jj edit | Click: select · Double-click: jj edit |
| `peekHintImmutable` | Click: details | Click: select |
| `peekHintWorkingCopy` | Working copy (@) · Click for details | Working copy (@) · Click: select |
| `cardAddBookmark` | Add bookmark | Create or move a bookmark here |
| `cardAddTag` | Add a tag | Create or move a tag here |
| `cardMenuCopyChangeId` | Change id | Change ID |
| `graphSearchDefault` | Default search: {name} | Default configuration: {name} |
| `graphSearchBackToDefault` | Back to the default search — {name} | Back to the default configuration — {name} |
| `revsetConfigsDefaultSearch` | Default search | Default configuration |
| `graphSearchScopePlaceholderShort` | Change ID or hash | Change or commit ID |
| `graphSearchNotInView` | not in view | not in the graph |
| `graphSearchSwitches` | Not in this view — … | Not in the graph — … |
| `tipLogVariant` | Shows these commits in the graph. | Shows these changes in the graph. |
| `tipFilter` | Shows only the commits this filter matches. | Shows only the changes this filter matches. |
| `revsetConfigsNoFilters` | No filters — shows every commit ({expression}). | No filters — shows every change ({expression}). |
| `revsetConfigsDiscardTitle`, `revsetConfigsDiscard` | Discard changes?, Discard changes | Discard your edits?, Discard edits |
| `undoTimelineNoRunner` | Available once the commit graph is shown | Available once the graph is shown |
| `dragBackwardsWarning` | Moves the bookmark back. A push drops the later commits from the shared branch. | The bookmark leaves commits behind. A push takes them off the remote’s bookmark too. |

**Push, Fetch and leaving**

| Key | Today | New |
| --- | --- | --- |
| `refDeleteOnPushNote` | … the Push sheet offers to push them. | … the Push window offers to push them. |
| `pushSheetNothingToPush` | Nothing to push. Tick a bookmark. | Nothing to push. Pick a bookmark. |
| `pushSheetNothingToPushOrChange` | Nothing to push. Tick a bookmark, or … | Nothing to push. Pick a bookmark, or … |
| `tipPushNotCreated` | … by itself. Tick the box to create it. | … by itself. Pick this line to create it there. |
| `pushSheetTrackedTooltip` | … — on any branch, not only up to @. | … — also those outside @’s history. |
| `pushHelpNoDescription`, `pushHelpNoDescriptionWorkingCopy` | jj won’t push a commit without a message. … | jj won’t push a commit without a description (Git: commit message). … |
| `pushSheetSigning`, `pushSheetSigningPlan` | … the pushed ids can differ … | … the pushed commit IDs can differ … |
| `pushStopped` | … may already have taken some refs; … | … may already have taken some bookmarks or tags; … |
| `pushStoppedLater` | … may already have taken more refs; … | … may already have taken more bookmarks or tags; … |
| `pushSheetStoppedAt` | The push stopped at {remote}. origin already got its refs. | The push stopped at {remote}. The push to origin is done. (several: The pushes to origin and github are done.) |
| `pushSheetStoppedAtFirst` | The push stopped at {remote}. No remote got its refs. | The push stopped at {remote}. Nothing was pushed. |
| `leaveTitle`, `leaveFailedTitle`, `leaveWaiting` | {count} operations … | {count} actions … |
| `statusSyncing` | syncing | fetching or pushing |
| `toastUntrackedHelp` | …; jj links a local bookmark to its remote one only once you track it — then … | …; in jj a local bookmark does so only once you track it — then … |

**Ignore, projects and settings**

| Key | Today | New |
| --- | --- | --- |
| `toastNoIgnoreFile` | No ignore file can take the rule | Nothing ignored — every .gitignore here is a link, and jj skips those. |
| `ignoreKept` | jj keeps tracking the files without a check, … | jj keeps tracking the files you don’t pick, … |
| `projectsAddDirectory` | Add directory | Add folder |
| `dropToAddDirectory` | Drop to add directory | Drop to add folder |
| `treeEmpty` | … Add a directory or drop a folder here. | … Add a folder or drop one here. |
| `settingsConfigIntroProject` | … They win over your user file. | … They win over your user config. |
| `settingsImmutableIntro` | jj won’t rewrite these changes or … | jj won’t rewrite these commits or … |
| `settingsImmutableCountSuffix` | change is immutable, changes are immutable | commit is immutable, commits are immutable |
| `settingsRemoteReservedHelp` | … Pick another name. | … Choose another name. |

## Invariants & Boundaries

- Must not change: jj's own words, shown as jj wrote them, and every command.
- Must not change: "6 files" in the composer, which uses the same key as the heading (`inspectorFileCount`).
- Must not change: "pull" in `ignoreWarnOne` and `ignoreWarnMany`. It is about other people, who may use Git.
- Must not change: "work" for all of a change or all that the user did (`tipSquash`, `tipCommitAll`).
- Must not change: names in the code, keys of texts, and identifiers that tests use. REQ-03 to REQ-05 may add keys.
- Out of scope: the Push window's notes on a remote that gets nothing. They are a bug of their own.
- Out of scope: old words in comments and in the prose of the design rules, except the app's texts that they quote.

## Verification

| Case / ID | Input / Condition | Expected Observable Output | Check Method |
| --- | --- | --- | --- |
| REQ-01, 02 | Each key of the table | The new wording | Reading the table against the file; the widget tests that quote a text, changed first and seen failing |
| REQ-01 | The longer texts at the least width of their window or popover, Night and Paper | No text is cut off | Pictures of the catalogue |
| REQ-03 | @ with nothing picked, then with one file picked | "Everything", then "Picked" | Widget test, seen failing first |
| REQ-04, 05 | A tag is created, another one moved | The toasts and the Edit menu as above | Widget test, seen failing first |
| REQ-06, 07 | A change with 1 and with 6 files | "Files" and "1", "6"; VoiceOver "1 file", "6 files" | Widget test, seen failing first |
| REQ-08 | A setting from the repository's config | "From repository config" | Widget test, seen failing first |
| REQ-09 | The changed cards and the UI kit in Night and Paper | The new texts | Bundle check and render checks in the repo |

Verify: the inspector's list is headed "Files", its checkbox says "Pick all", and no text says "hunk".

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R16
- glossary — _bmad-output/initiative-zanshin/glossary.md
- design — the cards in `context:`, and _bmad-output/implementation-artifacts/design_system/readme.md, "CONTENT
  FUNDAMENTALS"
- architecture — _bmad-output/initiative-zanshin/architecture-zanshin/architecture-zanshin.md, AD-12

## Notes

- Decision: the app's texts take the words of the glossary (Ralph, 2026-12-18).
- Decision: the heading reads "Files" with the number alone beside it (Ralph, 2026-12-18).
- Decision: the peek's hint says "Click: select", in the design rules too (Ralph, 2026-12-18).
- `dragBackwardsWarning` also shows for a sideways move (`bookmark_ops.rs:1321-1323`), so "back" was not always true.
- `cardAddBookmark` and `cardAddTag` open a popover that also moves an existing one (`graph_card_menu.dart:300-307`,
  `349-356`).
- REQ-03: on @ with nothing picked, all files go into the commit ("Commit all"), and the row lists them
  (`graph_inspector.dart:667`, `7292`).
- REQ-04, 05: `GraphTagSet` knows through `allowMove` which of the two it is (`graph_actions.dart:685-703`). The keys
  today are `toastTagSet` and `menuTagSet`.
- REQ-06: the number comes from `inspectorFileCount` (`graph_inspector.dart:6044-6054`).
- `pushSheetStoppedAt` replaces a wording of Story 14.128 (its BUG-04 and BUG-05).
- The card `PushDialog.prompt.md` wants the Git term beside jj's in the help texts ("Help for Git switchers").
- Old words also stand in the catalogue: `app/widgetbook/folders/controls.dart:1028`, `1277` and `materials.dart:103`.
- The design rules quote four of these texts: `readme.md:195`, `203`, `205`, and the peek's hint at `211`.
- Size: about 80 texts with the tests and cards that quote them, little code. It stays whole, because the texts share
  files and tests.
