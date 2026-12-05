---
id: 17
type: story
title: "Card, bookmark and ref actions reach the commit the user picked [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R17]
after: [46]
refined: true
hitl: false
risk: low
---

# Card, bookmark and ref actions reach the commit the user picked [fix] [UI]

## Description

*(Added 2026-11-30, Claude — code review, second pass.)*

**Motivation.** Four findings of the second pass where an action names its target by something that can mean another commit (report §9.2): typed text the backend reads as an id (N1), a commit id the pre-verb snapshot has just replaced (N2), the first shown ancestor in place of the parent (N4), a symbol jj resolves as a tag first (N5). Two reviewers also found a node key read as a change id in five places (report §9.4).

**Scope.**
1. N1: `bookmark move --to` takes a revset through schema, FFI, `zanshin-jj`, handle and action, as `jj bookmark move --to` does and as `new` already takes `revsets`. A drag keeps sending the card's key. (The "Move to…" sheet's `--allow-backwards` was dropped 2026-12-05: jj 0.48.0, Story 14.46.)
2. N2: reproduce first; the report rates it plausible. If it reproduces, a verb on the working-copy card of a divergent change acts on `@` as it is after the pre-verb snapshot. Propose one of two ways before building: the UI sends `@` for that card, or the adapter maps the replaced commit id to its successor.
3. N4: the destination of `jj squash -r X` comes only from a direct first-parent edge of a node with one parent. Without one there is no flash and no selection move, and the toast says "into its parent".
4. N5 (decision 14.j): jj's rule stays, so "New change here" on a bookmark row keeps sending the name and means the tag when one has that name. The row shows a hint when a tag has the bookmark's name (or `name@remote`), decided in the design round of 2026-12-01: the `tag` glyph in `--warn` at the row's end, without changing its height, with the tooltip "A tag is named ‹name› too. jj reads the name as the tag, so New change here starts on the tag's commit, ‹change id›." VoiceOver reads that sentence with the row. The DS's ref-tree kit says so (`design-artifacts`).
5. A parent shown under its commit id (divergent or hidden) is found by the inspector's meta line, the move picker's row and the gap callout. A toast shortens such a key as `graphShortIdOf` does.
6. Moved to Story 14.45 (Ralph, 2026-12-05): the small items of the same files (report §9.4).
7. T2 (decision 14.h): the note in the menu of an immutable card reads "Immutable · ‹reason›", as Story 10.15 and the design system's card show (`card-menu.card.html:51`). The reason is the one `ImmutableReasonBuilder` gives the card's flag; until it has loaded, the note reads "Immutable". The test that expects the bare word changes (`graph_card_menu_test.dart:155`, `:174`).
8. Moved to Story 14.45 (Ralph, 2026-12-05): the stand-ins and fixtures of the card-menu tests (T10–T12, T46).
9. Three reports of a reviewer; reproduce first. P3: the Undo and Redo toasts cut a commit-id key too; today they cut only ids of 32 letters (`graph_toasts.dart:517-524`), and the test expects a full id that its ten-letter fixture ids let through (`graph_toasts_test.dart:345`; T35). P4: `GraphRevert` and `GraphNew()` without a target send `@`, as the command they show does, not the change id read from `status()` (`graph_actions.dart:963`, `:1053`). P9: the inspector asks `changeActions` with the same id it runs the verbs with.
10. P11 (decision 14.l): for a bookmark on a divergent change, the row's pick selects the card of the commit the bookmark points at, and New's pending card hangs on that card. Today both use the first commit of that change in the layout. `Bookmark.target` holds a change id only; propose the smallest way to the commit before building: a commit id on `Bookmark` through schema, FFI and bridge, or the commit from the lookup the list model already runs. Story 10.14 (f) gets a dated note.
11. Decision 14.o: a verb that changes nothing shows the CLI's wording for that verb; today every such toast reads "Nothing changed." (`graph_toasts_test.dart:591-598`). The story lists the wordings from the CLI at the pinned tag, one per verb the app runs, and the pin-bump steps in `project-context.md` name the list. The comment at `graph_toasts.dart:214` is corrected with it.

**Non-goals.** Splitting `graph_card_menu.dart` (14.13). Ref-name rules per path component (report §9.4): first check whether the Refs Study chose the whole-name rule.

**Witnesses.**
- N1: an oracle scenario for `bookmark move --to <revset>`, and a test from the sheet to the handle that types `@-` and confirms with ↩. Today's test types and never confirms (`graph_card_menu_test.dart:1445-1462`).
- N2: a divergent `@` with a changed tracked file; the verb's operation names the commit that holds the change.
- N4: a view that hides the parent; toast, flash and selection.
- N5: a bookmark and a tag `v1` on different commits; the row shows the hint, and the new change's parent is the tag's commit, as with `jj new v1`.
- P11: a divergent change with a bookmark on its second commit; the pick selects that card.
- Marionette: Move to… with `@-`.

**Related:** 14.4, 14.5, 14.13.


## Requirements

Each finding is reproduced first (C1); its witness is a test seen failing before the change, at the level
of the defect (C2): a widget test that taps or types into the control and reads it, and a real worker or the
parity oracle for what jj reads, writes or refuses. A finding that does not reproduce gets no fix: the plan's
`## Auto Run Result` names it with the reason. Fixtures come from the fixture repository of 14.24
(`real-shapes`), where key, change id and commit id differ, unless a criterion names another repository.

1. **Move to… takes a revset** (R17, N1)
   **Given** the bookmark `b-mark` on change B, and `@` on a parent P
   **When** the user opens Move to… on `b-mark`, types `@-` and confirms with ↩
   **Then** `b-mark` points at P
   **And** the sheet and the toast show `jj bookmark move b-mark --to @-`
   **And** `main` and `trunk()` typed into the sheet move the bookmark to the commit jj resolves them to
   **And** the test runs from the sheet to a real worker, not to the action stand-in
   **And** a Marionette run of Move to… with `@-` in the app moves the bookmark

2. **The backend reads `--to` as `jj bookmark move` does** (R17, N1)
   **Given** the parity oracle
   **When** its scenarios move a bookmark with `--to @-`, with `--to` a bookmark name, and with `--to` a revset of two commits
   **Then** Zanshin and the CLI at the pinned tag end in the same repository state for each
   **And** the two-commit revset is refused in both, as `resolve_single_rev` refuses it
   **And** each scenario names its expected outcome

3. *(Dropped 2026-12-05, Ralph: jj 0.48.0 moves a bookmark backwards with a warning and `--allow-backwards` is a no-op; Story 14.46 moves Zanshin to 0.48.0 first.)*

4. **A drag still sends the card's key** (R17, N1)
   **Given** a divergent card D, whose key is its commit id
   **When** the user drags `b-mark` onto D and drops it with the move row
   **Then** `b-mark` points at D's commit, not at the other commit of D's change

5. **A verb on a divergent `@` acts on `@` after the pre-verb snapshot** (R17, N2; reproduce first)
   **Given** a divergent `@` (its change has a second visible commit), the graph loaded, and then a tracked file changed on disk with no reload
   **When** the user runs New change on top from `@`'s card
   **Then** the new change's parent is the commit that holds the file change
   **And** the commit `@` was before the snapshot stays hidden and gets no child

6. **Squash into parent names the parent only over a direct edge** (R17, N4)
   **Given** a change X with one parent P that the view's revset hides, and A, X's first shown ancestor, joined to X by an edge that is not direct
   **When** the user runs Squash into parent on X
   **Then** jj squashes X into P
   **And** no card flashes and the selection does not move to A
   **And** the toast reads "Squashed ‹X› into its parent"

7. **Squash into a shown parent stays as it is** (R17, N4)
   **Given** a change X whose one parent P is shown over a direct edge
   **When** the user runs Squash into parent on X
   **Then** P flashes, P is selected, and the toast reads "Squashed ‹X› into ‹P›"

8. **A bookmark row shows a hint when a tag has its name** (R17, N5, decision 14.j)
   **Given** the bookmark `v1` on c3 "Fix parser" and the tag `v1` on c1 "Initial commit"
   **When** the Bookmarks panel shows the row `v1`
   **Then** the row shows the `tag` glyph in `--warn` at its end, and the row is as high as a row without it
   **And** the glyph's tooltip reads "A tag is named v1 too. jj reads the name as the tag, so New change here starts on the tag's commit, ‹change id›.", where ‹change id› is c1's id as the graph shows it
   **And** VoiceOver reads that sentence with the row
   **And** the row `main`, which no tag shares, shows no glyph

9. **A remote bookmark row shows the hint for a remote tag of its name** (R17, N5, decision 14.j)
   **Given** the remote bookmark `name@origin` and a remote tag `name@origin` on another commit
   **When** the Bookmarks panel shows the row `name@origin`
   **Then** it shows the glyph and the tooltip of criterion 8, with `name@origin` as the name and the remote tag's commit
   **And** a remote bookmark row without such a remote tag shows no glyph

10. **New change here on that row starts where `jj new v1` starts** (R17, N5, decision 14.j)
    **Given** the bookmark `v1` and the tag `v1` of criterion 8
    **When** the user runs New change here on the row `v1`
    **Then** the command shows `jj new v1`
    **And** the new change's parent is c1, as with `jj new v1`
    **And** while the change is pending, its pending card hangs on c1's card, and the anchor and the selection go there, not to c3

11. **The design system's ref tree shows the hint** (R17, N5, decision 14.j)
    **Given** the ref-tree kit of the design system (`ZKRefTree`)
    **When** Ralph opens it
    **Then** it shows a bookmark row with the glyph and the tooltip of criterion 8

12. **The inspector's meta line finds a parent shown under its commit id** (R17, report §9.4)
    **Given** a change C whose parent is a divergent commit D, shown in the graph
    **When** the inspector shows C
    **Then** the meta line shows D as a link to D's card, with D's id as D's card shows it
    **And** not as "Parent ‹id› is not in the shown graph"

13. **The gap callout does not list a shown parent as hidden** (R17, report §9.4)
    **Given** a gap of a change C, one of whose parents is a divergent commit D shown in the graph
    **When** the gap callout lists C's hidden parents
    **Then** D is not among them

14. **The move picker's row finds its bookmark's card** (R17, report §9.4, P11)
    **Given** the bookmark `refactor` on one commit of a divergent change, both commits shown
    **When** the move picker lists `refactor`
    **Then** its row shows the id and the subject of the card of the commit `refactor` points at

15. **A toast shortens a commit-id key as a command does** (R17, report §9.4, P3; P3 reproduce first)
    **Given** a hidden or a divergent card, whose key is a 40-digit commit id
    **When** a verb on it shows its toast, and when Undo and then Redo show theirs
    **Then** each toast shows the first 12 hex digits of that commit id, as the verb's command does
    **And** a change id still shows max(jj's prefix, 8) characters
    **And** the Undo and Redo toast tests use 32-letter change ids and expect the shortened ids (T35)

16. **Revert and New change without a target send `@`** (R17, P4; reproduce first)
    **Given** a divergent `@`
    **When** the user reverts a change X from its card, and runs New change with no target
    **Then** the revert lands before `@`, as `jj revert -r X -B @` does, and the new change is a child of `@`, as `jj new` does
    **And** neither is refused

17. **The inspector reads its previews for the commit it acts on** (R17, P9; reproduce first)
    **Given** a divergent card whose parent is immutable
    **When** the inspector shows it
    **Then** Squash is off with the reason jj's preview gives for that commit, as for a card that is not divergent

18. **A bookmark row on a divergent change picks the bookmark's commit** (R17, P11, decision 14.l)
    **Given** a divergent change with both commits shown, and the bookmark `refactor` on the commit the layout draws second
    **When** the user picks the row `refactor`
    **Then** the card of the commit `refactor` points at is selected and revealed
    **And** New change here on that row shows its pending card on that card, and the new change's parent is that commit

19. **An immutable card's menu names the reason** (R17, T2, decision 14.h)
    **Given** the immutable card c2 "Add parser"
    **When** the user opens its menu
    **Then** the note reads "Immutable · ‹reason›", with the reason the inspector's Immutable flag shows for c2
    **And** before the reason has loaded, and when none is known, the note reads "Immutable"
    **And** the tests that expect the bare word (`graph_card_menu_test.dart:155`, `:174`) expect the reason

20. **A verb that changes nothing shows the CLI's words for it** (R17, decision 14.o)
    **Given** each verb of the table in Notes, run so that it writes no operation
    **When** its toast shows
    **Then** the toast reads the CLI's words for that verb from the table, not "Nothing changed." for every verb
    **And** for `rebase` and `op restore` it shows both lines of the CLI, with `rebase`'s {n} from a new field of the verb's result that `zanshin-jj` fills as the CLI counts it
    **And** its warnings stay in the toast, as today
    **And** the toast test at `graph_toasts_test.dart:591-598` expects "No bookmarks to update." for `bookmark move`

21. **The pin-bump steps name the list of wordings** (R17, decision 14.o)
    **Given** `project-context.md` § Framework-Specific Rules, Pin bump
    **When** a maintainer reads the steps
    **Then** one step says to check the no-op wordings against the CLI at the new tag, and names where the list lives
    **And** the comment beside the no-op toast cites the v0.47.1 source of "Nothing changed." (`cli/src/cli_util.rs:2965`)

## Boundaries

- Must not change: jj's rule that a name a tag and a bookmark share means the tag (decision 14.j).
- Must not change: what a drag sends as its target (the card's key), and what a drop does.
- Must not change: Squash into parent over a direct edge (criterion 7), and the anchor that abandon and absorb take from the first shown parent.
- Must not change: the toast of a verb that wrote an operation; Undo and Redo toasts except for the shortened ids.
- Not in this story: splitting `graph_card_menu.dart` (14.13).
- Not in this story: ref-name rules per path component (report §9.4); first check whether the Refs Study chose the whole-name rule.
- Not in this story: the no-op wording of verbs outside the graph's actions (push, fetch, Settings writes).
- Design-system changes go to the repo files under `_bmad-output/implementation-artifacts/design_system/` only (`design-artifacts`); publishing to claude.ai is Ralph's.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md
- research — _bmad-output/initiative-zanshin/research/technical-code-review-2026-11-30.md, §9.2 (N1, N2, N4, N5), §9.4, §11.2 (T2), §11.6 (N1), §12.2 (T35 and the no-op wording), §12.6 (P3, P4, P9, P11), §13
- decisions — the epic's Notes, 14.h, 14.j, 14.l, 14.o and the design round of 2026-12-01 (14.j)
- design system — `components/menus/card-menu.card.html:51`; `ui_kits/desktop/chrome.jsx` (`ZKRefTree`); `readme.md` (the 14.j entry of 2026-12-02 for the Settings chip)
- fixture — `test-fixtures/repos/README.md` (`real-shapes`), `test-fixtures/layouts/real-shapes.json`
- jj at v0.47.1 — `cli/src/commands/bookmark/move.rs:65-67` (`--to` is a revset), `:81` (`resolve_single_rev`), `:120`, `:135-138`; `lib/src/revset.rs:2569-2577` (a remote symbol: remote tag first), `:2667` (`DEFAULT_RESOLVERS`: tag before bookmark); `cli/src/cli_util.rs:2965`
- Story 10.14 (f) — tag `v6-final`, `_bmad-output/planning-artifacts/epics.md` ("the pick selects the first of its commits in the layout")

## Notes

- Decision: 2026-12-05 — Story 10.14 (f) exists only in tag `v6-final`; criterion 18 is its dated correction (decision 14.l), and no archived file is edited (Claude, refine of 14.17).
- Wordings for criterion 20 (decision 14.o), read from `../jj` at v0.47.1. "Nothing changed." comes from `cli/src/cli_util.rs:2965`, where `tx.finish` writes no operation. A warning line stays a warning; the toast's text is the status line.

  | Verb (the app's action) | CLI's words when nothing changes | Source at v0.47.1 | When the app gets there |
  |---|---|---|---|
  | `jj abandon` (`GraphAbandon`) | "No revisions to abandon." | `cli/src/commands/abandon.rs:108` (after "Skipping {n} revisions that are already hidden.", `:101`) | only for a key of a hidden commit |
  | `jj revert` (`GraphRevert`) | "No revisions to revert." | `revert.rs:111` | never: the app names one commit |
  | `jj rebase` (`GraphRebase`) | "Skipped rebase of {n} commits that were already in place.", then "Nothing changed." | `rebase.rs:632`; `cli_util.rs:2965` | a rebase onto where it already is |
  | `jj duplicate` (`GraphDuplicate`) | "No revisions to duplicate." | `duplicate.rs:120` | never: the app names one commit |
  | `jj absorb` (`GraphAbsorb`) | "Nothing changed." (warnings "Skipping {path}: {reason}" before it) | `cli_util.rs:2965`; `absorb.rs:159` | nothing to absorb |
  | `jj commit` (`GraphCommit`) | none: it always writes | `commit.rs:193` | never |
  | `jj restore` (`GraphRestore`) | "Nothing changed." | `restore.rs:185` | the paths have no change |
  | `jj diffedit` (`GraphRestore` with `keep`) | "Nothing changed." | `diffedit.rs:147` | the kept tree is the commit's |
  | `jj squash` (`GraphSquash`) | "Nothing changed." | `cli_util.rs:2965` (via `squash.rs:456`) | nothing moves |
  | `jj split` (`GraphSplit`) | none: it always writes | `split.rs:419` | never |
  | `jj new` with two parents (`GraphNew`) | none: it always writes | `new.rs:284` | never |
  | `jj bookmark create` | none: it writes or refuses | `bookmark/create.rs:67` | never |
  | `jj bookmark delete` | "No bookmarks to delete." | `bookmark/delete.rs:65` | the name is gone |
  | `jj bookmark move` | "No bookmarks to update." | `bookmark/move.rs:120` | the bookmark is already there |
  | `jj bookmark rename` to the same name | nothing at all | `bookmark/rename.rs:74-75` | never: the sheet refuses an unchanged name |
  | `jj bookmark track` | "Nothing changed." (warning "Remote bookmark already tracked: {symbol}") | `cli_util.rs:2965`; `bookmark/track.rs:121` | already tracked |
  | `jj bookmark untrack` | "Nothing changed." (warning "Remote bookmark not tracked yet: {symbol}") | `cli_util.rs:2965`; `bookmark/untrack.rs:125` | not tracked |
  | `jj bookmark forget` | "No bookmarks to forget." | `bookmark/forget.rs:71` | the name is gone |
  | `jj tag set` | "Nothing changed." | `cli_util.rs:2965` (via `tag/set.rs:107`) | the tag is already there |
  | `jj tag delete` | "No tags to delete." | `tag/delete.rs:55` | the name is gone |
  | `jj tag track` | "Nothing changed." (warning "Remote tag already tracked: {symbol}") | `cli_util.rs:2965`; `tag/track.rs:113` | already tracked |
  | `jj tag untrack` | "Nothing changed." (warning "Remote tag not tracked yet: {symbol}") | `cli_util.rs:2965`; `tag/untrack.rs:120` | not tracked |
  | `jj op restore` (`GraphOpRestore`) | "Restored to operation: {operation}", then "Nothing changed." | `operation/restore.rs:62`; `cli_util.rs:2965` | the view is already that operation's |

  `jj new` with one parent, `jj edit` and `jj describe` show no success toast in the app, only their warnings (`graph_toasts.dart:207-212`); Undo and Redo always say what they undid or redid.
- Decision: 2026-12-05 (Ralph) — N2: the UI sends `@` for the working-copy card; `zanshin-jj` stays as the CLI is (`resolve_commit` resolves a hidden commit id on purpose, `crates/zanshin-jj/src/op_support.rs:651-653`). Each verb the card runs takes `@` as an absent id or a revset, as P4 (criterion 16) needs for revert and new anyway.
- Decision: 2026-12-05 (Ralph) — P11: a commit id on `Bookmark` through schema, FFI and bridge, filled from jj's `RefTarget` at each read, as `target`'s change id is today (`schemas/envelope.fbs:1973-1983`). Nothing is kept up to date by hand: jj moves a bookmark when it rewrites its commit, and the list is read again after each operation. The list model's `change_id(<target>)` lookup was rejected: it returns every commit of a divergent change (`app/lib/src/features/bookmarks/list_model.dart:265-273`). The same field serves criteria 8 and 14.
- Decision: 2026-12-05 (Ralph) — N5: when a tag has the bookmark's name, New change here's pending card, anchor and selection hang on the tag's commit, where the change lands (criterion 10). Today they hang on the bookmark's card (`list_model.dart:56-69`).
- Decision: 2026-12-05 (Ralph) — 14.o for `rebase`: both lines of the CLI; {n} comes from a new field of the verb's result that `zanshin-jj` fills as the CLI counts it (`MutationResult` has none today, `schemas/envelope.fbs:2281-2302`). `op restore` shows both lines too (criterion 20).
- Decision: 2026-12-05 (Ralph) — Story 14.46 moves Zanshin to jj 0.48.0 before this story; criterion 3 (`--allow-backwards` in Move to…) is dropped. The CLI references here were read at v0.47.1: the run checks the wording table and the cited lines at v0.48.0 and uses those.
- Decision: 2026-12-05 (Ralph) — items 6 and 8 (the small items of report §9.4, and the stand-ins and fixtures of the card-menu tests, T10–T12, T46) moved to Story 14.45, which runs after this story.
- Source conflict: item 5 says the move picker's row finds a *parent*; the row looks up a bookmark's target change id (`app/lib/src/features/graph/graph_move_sheet.dart:720-724`), not a parent. For a divergent target it needs the bookmark's commit, so criterion 14 depends on the answer to the P11 question.
- Source conflict: item 11 places the comment at `graph_toasts.dart:214`; it is at `:269` now and cites `cli_util.rs:2852 @ v0.46.0`. At v0.47.1 the line is `cli/src/cli_util.rs:2965` (criterion 21).
- Source conflict: item 7 says the note follows the DS card (`card-menu.card.html:51`), which shows "Immutable · trunk() · main", two parts. `ImmutableReasonBuilder` gives one term, the first of `immutable_heads()` that holds the commit (`app/lib/src/features/graph/immutable_reasons.dart:64-70`). Criterion 19 follows decision 14.h and the ticket: one reason, the builder's.
- Fixture fact for criterion 18: in `real-shapes` the bookmark `refactor` sits on the divergent commit the layout draws first (node 3 of `test-fixtures/layouts/real-shapes.json`, before node 4), which is the commit today's code picks. A witness on that fixture as it is passes without the fix; it must put the bookmark on the other commit.
- Fixture fact for criteria 8 and 10: in `real-shapes` the bookmark `v1` is on c3 "Fix parser" and the tag `v1` on c1 "Initial commit" (`test-fixtures/repos/README.md`).
- Code fact for criterion 6: with no destination the toast falls back to `@` today, so it reads "Squashed ‹X› into @" (`app/lib/src/features/graph/graph_toasts.dart:470-479`); "into its parent" needs an ARB entry.
- Code fact for criteria 12 and 13: `Change.parents` holds change ids only (`packages/zanshin_core/lib/src/ffi/change.dart:68-69`), and a divergent change id names several cards. The meta line and the gap callout need the parent's commit id from somewhere, for example the layout's direct edges.
- Code fact for criterion 2: `BookmarkMoveRequest.to` is a change id from the schema down (`schemas/envelope.fbs:1214-1215`; `crates/zanshin-jj/src/bookmark_ops.rs:628-631` resolves it with `resolve_or_wc`), while `ChangeIdList.revsets` of `new` already takes revset text (`schemas/envelope.fbs:255-264`).
