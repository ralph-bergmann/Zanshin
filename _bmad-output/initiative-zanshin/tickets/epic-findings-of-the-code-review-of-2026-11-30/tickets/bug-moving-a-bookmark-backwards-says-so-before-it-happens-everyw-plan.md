---
title: 'Moving a bookmark backwards says so before it happens, everywhere and to VoiceOver'
type: bugfix
ticket: '137'
created: '2026-12-19'
status: done
baseline_revision: 'e150551c8d8174f5fffb6cd683e8c070be98608a'
route: full
route_source: auto
risk: medium
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment, project-rules, design-and-wording]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - .claude/skills/story-loop/run-rules.md
  - _bmad-output/project-context.md
  - _bmad-output/initiative-zanshin/architecture-zanshin/architecture-zanshin.md
  - _bmad-output/initiative-zanshin/glossary.md
  - _bmad-output/implementation-artifacts/design_system/readme.md
  - _bmad-output/implementation-artifacts/design_system/components/menus/ref-sheets.card.html
  - _bmad-output/implementation-artifacts/design_system/components/overlays/DragGhost.prompt.md
warnings: [oversized]
deferred:
  - summary: 'VoiceOver probably does not hear the notices that rely on a live region alone (Semantics liveRegion: true, 16 places in app/lib: graph error card, stale and out-of-date notices, Settings pages, Push window, Projects window, inspector and others). Two of them are the warnings about unsigned commits in the ref popovers for tags, which also hold the first confirm: an early ↩ then does nothing and says nothing.'
    evidence: 'Flutter 5a1b24f9ad9: engine/src/flutter/shell/platform/common/accessibility_bridge.cc, which builds the macOS accessibility tree, never reads the live-region flag. The other way is SemanticsService.sendAnnouncement, which app/lib uses in five places; the next item doubts that one too. Read in the source, not checked by ear.'
    resolved: >-
      2026-12-19 — handed on (14.149): item 7, such a notice is announced.
  - summary: >-
      VoiceOver may hear none of the app's announcements: the drag's warning, the copied ID, and now the warning and
      the picked row in the ref popovers.
    evidence: |-
      Flutter 5a1b24f9ad9, engine/src/flutter/shell/platform/darwin/macos/framework/Source/FlutterEngine.mm:1583-1588: the engine posts every announcement on the view with the implicit view ID and ignores the view that Dart names. Zanshin has no such view: app/macos/Runner/WindowingBootstrap.swift starts the engine without one, and the views of the windows get the IDs 1, 2, … So the notification is posted on nil. Read in the source only. The widget tests record the message that Dart sends, so they pass either way.
      To settle it: turn VoiceOver on, drag a bookmark backwards over a change, and listen; then open "Move existing here…" and press ↓. If it stays silent, one fix serves all five places: an announcement through a channel of zanshin_shell_macos that posts on the window in front, and a report to Flutter.
    location: >-
      app/lib: graph_canvas.dart:794, graph_backwards_line.dart, graph_move_sheet.dart, project_files.dart:45, copy_id.dart:259
    severity: high (unverified)
    resolved: >-
      2026-12-19 — handed on (14.148): item 2. A trial in a copy of the app showed that "Copied" reaches macOS once the
      announcement is posted on a real window.
  - summary: >-
      A ref popover keeps jj's answers while it is open, also when the repository moves on, so a warning can be missing
      or untrue at the confirm.
    evidence: |-
      Rule: architecture, AD-2: "Dart may keep what it read at an operation, under the id of that operation."
      Example: type `@` in Move to…, which is ahead, so there is no warning. Run `jj edit` on an older change in a terminal. ↩ now moves the bookmark backwards, and only the toast says so. The popover stays open through a new operation: only a pan, a pinch or a failed load closes it.
      The cache is older than this story (the tag warning per name, the picker's check per bookmark); the story uses it for two more questions.
      The fix must drop the kept answers, and the ones that are still out, when the graph lands at another operation, as GraphDrag does with its cache (`operationId` in graph_drag.dart), and ask again about the shown text or row. GraphNameSheet does not know the operation yet; GraphMoveSheet has it in its layout. The list of refs in the picker is read once too.
    location: >-
      app/lib/src/features/graph/graph_popover_warning.dart (_answers), graph_move_sheet.dart (_checks, rows)
    severity: medium
    resolved: >-
      2026-12-19 — fixed (plan-14-137-closing-run, commit 4323d6d1): the answers belong to the operation the graph shows;
      at another one the popovers drop them and ask jj again, and the picker reads its refs again.
  - summary: >-
      A confirm that waits for jj's answer shows nothing: Move looks ready, and another ↩ does nothing.
    evidence: |-
      Rule: design_system/readme.md, "CONTROL STATES", row Busy: "spinner in the icon slot, label stays, aria-busy, cursor: progress, clicks ignored".
      In Move to… the wait covers a snapshot, the search for the revision, the preview and the question about the push, which can take a second or more in a large working copy. The tag popovers have had this hold without a sign since it exists; the story extends it to bookmark moves.
      The fix must tell the popovers that a confirm is held (GraphPopoverWarning keeps `_confirming` to itself and does not notify), and GraphRefPopover must hand `busy` to its ZsButton. For tags and bookmarks alike.
    location: >-
      app/lib/src/features/graph/graph_popover_warning.dart, graph_ref_popover.dart (the confirm button)
    severity: medium
    resolved: >-
      2026-12-19 — fixed (plan-14-137-closing-run, commit 4323d6d1): the confirm button is busy while a confirm waits,
      for bookmarks and for tags.
  - summary: >-
      VoiceOver may cut off the picked row's name when the warning follows at once.
    evidence: |-
      The picker announces "‹name›, backwards" and the warning as two messages of the same priority. When both answers are known, for example on the way back to a row, they leave in the same frame. The tests prove the order of sending only.
      To settle it by ear, once announcements are known to arrive: in "Move existing here…" go ↓ over a row that moves backwards and back to it. If the name is cut off, send one message for both.
    location: >-
      app/lib/src/features/graph/graph_move_sheet.dart, graph_backwards_line.dart
    severity: medium (unverified)
    resolved: >-
      2026-12-19 — handed on (14.149): a note there, which Ralph settles by ear.
---

<intent-contract>

## Intent

**Traces:** R17, R19

**Problem:** jj moves a bookmark backwards or sideways without a flag, and the commits it leaves are no longer on it. Only the drag says so before. "Move to…" says it afterwards, in the toast. The move picker ("Move existing here…") says it with one word whose explanation is a tooltip that neither the keyboard nor VoiceOver reaches, and VoiceOver does not hear which row the keyboard is on.

**Approach:** Both ref popovers show the drag's sentence before the move and announce it. "Move to…" asks jj where the typed revision lies; a confirm before the answer waits for it, as the tag popover's does. The picker also announces the row that the keyboard moves to.

## Boundaries & Constraints

"The warning" is the drag's sentence, "The bookmark leaves commits behind." When a change left behind is also on a remote bookmark that this one tracks, "A push takes them off the remote’s bookmark too." follows. "The answer" is what jj says about where the typed revision lies.

**Always:**
- jj decides what a typed text means and whether the move runs. The app never refuses a move that jj accepts.
- The warning is in `--warn`, below the field in "Move to…", below the list in the picker (where the published-tag warning stands). It does not name the direction, and no dialog opens.
- The picker asks for the second sentence only for the row under the keyboard: each question costs a snapshot and two searches.

**Never:**
- No change in Rust, the schema or the FFI. No step of a verb in Dart.
- No change to the pill with *backwards* or *sideways* in the picker's rows, or to the popovers for creating and renaming (bookmark list and Push window included). The picker for tags changes only in that it announces its row.
- No hint and no live region as the proof for VoiceOver: Flutter's macOS bridge passes on neither.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| BUG-01, 02 | "Move to…", behind, then ahead | A revision behind the bookmark, then one ahead | The warning, then none, also while the second answer is out | — |
| BUG-01 | "Move to…", beside | A revision on another branch | The warning | — |
| BUG-01 | "Move to…", pushed | Behind, and a change left behind is on the tracked remote bookmark | Both sentences | When only the question about the push fails: the first sentence |
| BUG-03 | No warning | The bookmark's own change; a forward move; a text jj cannot read; the check fails | No warning | Nothing is shown; jj answers on Move |
| BUG-04, 13, 05 | Early confirm, backwards | ↩ before the answer, then ↩ again | No move and the warning; then the move | — |
| BUG-14 | Early confirm, nothing to say | ↩ before the answer: forward, or the check fails | One confirm, the move runs | A failed check never holds the move for good |
| BUG-01, 03 | Real worker | `@-`, another bookmark's name, a short change ID as the graph shows it | The warning exactly where jj's own move warns `jj.bookmark_moved_backwards` | — |
| BUG-07, 08 | Picker, ↓ | To a row that moves backwards, then to one that moves forward | The warning below the list and "‹name›, backwards" announced; then no warning and only the name announced | — |
| BUG-06, 09 | Either popover | The warning appears | Its text is announced | — |

</intent-contract>

## Code Map

All in `app/lib/src/features/graph/` unless a path says otherwise.

- `graph_unsigned_notice.dart` -- `GraphUnsignedNotice` already does what BUG-02, 04, 05, 13 and 14 ask: debounce of 250 ms, one answer per text, an early confirm read at once and held, a warning shown instead of proceeding. Only its answer type (a count of unsigned commits) is special.
- `graph_name_sheet.dart` -- `GraphNameSheet` (also used by `features/sync/push_sheet.dart` and `features/bookmarks/list_rail_item.dart`), `_NameSheetBody` (children: field, notes), `_NameSheetController.confirm`.
- `graph_move_sheet.dart` -- `_MoveSheetController` (`checkOf`, `blocked`, `picked`, `confirm`; `_drops`, `_targetKey`), `_MoveSheetBody`, `_MoveRow` (the pill: check there, no refusal, direction not forward). ↩ and Move stay off while a row's direction check is out; leave that.
- `graph_card_menu.dart` -- `GraphNameRequest`; `graphBookmarkMoveCheck` (direction through `dropActions`; its `from` is read only with a layout); `localRow` makes the "Move to…" request; `_unsignedOn` and `_NameSheetHost` build both popovers (`model.drag.drops`, may be null: then nothing is checked).
- `graph_actions.dart:1281` -- `GraphDrops`, `RepoGraphDrops.pushLeavesBehind` (takes a target key or a commit ID).
- `graph_drag.dart:846` -- `GraphDropRow.warning` holds the two sentences.
- `graph_canvas.dart:791` -- `_announceBackwards`: the way to announce (`SemanticsService.sendAnnouncement`).
- `app/lib/l10n/app_en.arb` -- `dragBackwardsWarning`, `dragBackwardsWarningRemote`, `moveSheetDirection`. Run `flutter gen-l10n` in `app/` and commit what it writes.
- Implementers of `GraphDrops`: `RepoGraphDrops`; `_MoveDrops` in `app/widgetbook/folders/graph.dart`; the stand-ins in `app/test/features/graph/graph_drag_test.dart` (scripted), `graph_move_sheet_test.dart` and `graph_card_menu_test.dart` (both `fail('only a drag asks')`).
- Tests to copy from: the early-confirm tests for tags in `graph_card_menu_test.dart:1303-1444`, `recordAnnouncements` in `app/test/helpers/peek_ids.dart`, the real-repo test of `pushLeavesBehind` in `graph_actions_test.dart:1693`, `app/test/conformance/immutable_refusal_conformance_test.dart`.

## Tasks & Acceptance

**Execution:**
- [x] `graph_unsigned_notice.dart` → `git mv` to `graph_sheet_notice.dart` -- make the class generic, `GraphSheetNotice<T extends Object>`: a read answers `Future<T?>`, null is "nothing to warn of". Same rules, same timing. `GraphUnsignedRead` becomes the read of a count (null for none); `_unsignedOn` turns jj's list into it -- one place for the hold, not two.
- [x] `graph_actions.dart` -- `GraphDrops.commitOf(String revision)`: the one commit that the typed text names, as a commit ID, null when it names none, more than one, or jj cannot read it (`ZanshinFfiException.revsetError`); other failures throw. `RepoGraphDrops`: `opLog(limit: 1)`, `logDefaults()`, `findChanges(operation, revision, limit: 2, shortPrefixes: defaults.shortPrefixes)` -- jj resolves the text.
- [x] `graph_card_menu.dart` -- beside `graphBookmarkMoveCheck`: the answer for a typed move (`commitOf`, `graphBookmarkMoveCheck`, and for a move that is not forward whether a push leaves commits behind; null for no warning) and the push question that logs its failure and answers false. `GraphNameRequest` gets the bookmark that the typed revision moves; `localRow` sets it; `_NameSheetHost` hands `GraphNameSheet` the read -- BUG-01, 03.
- [x] `graph_drag.dart` -- take the two sentences out of `GraphDropRow.warning` into one function that all three use.
- [x] New `graph_backwards_line.dart` -- the shared warn line: `ZsType.body` at `fsSm`, height 1.4, `colors.warn`; it announces its text when it appears. Each popover keys it with the text or the row it is about, so it speaks again for the next one -- BUG-06, 09.
- [x] `graph_name_sheet.dart` -- show the line below the field and send the confirm through the notice -- BUG-01 to 06, 13, 14.
- [x] `graph_move_sheet.dart` -- show the line below the list for the picked row, ask for its second sentence through a notice; one method says which direction a row shows, for the pill, the announcement and the line; announce the picked row whenever it becomes another one, also the first row once the list is read -- BUG-07 to 09.
- [x] `app_en.arb` -- the spoken row with its direction; the descriptions of the two warning texts name the popovers too.
- [x] `app/test/helpers/` + `app/test/conformance/` -- one stand-in for `GraphDrops` that computes its answers from a small history (parents, bookmarks, tracked remote bookmarks, what each typed text names), used by the card-menu and move-sheet tests, and one set of expectations run against it and the real worker. The real side also compares with the warnings of `bookmarkMove` on the same repository -- a stand-in must follow the real rule.
- [x] `graph_card_menu_test.dart`, `graph_move_sheet_test.dart`, `graph_actions_test.dart` -- a widget test per row of the matrix, through the control (type, ↩, ↓), seen failing first.
- [x] `app/widgetbook/folders/graph.dart` -- use case "Move to…, backwards" in "Ref sheets", beside the others; `_MoveDrops` answers the new method.
- [x] `ref-sheets.card.html` -- a cell "Move to…" with the warning below the field, and the warning below the picker's list (its active row moves backwards); captions; viewport height and subtitle, also in `_ds_manifest.json` if it repeats them -- BUG-10.
- [x] `design_system/readme.md` -- "Hints" under CONTENT FUNDAMENTALS: in the ref popovers the warning is a sentence too, and a confirm before the answer waits for it and shows the warning first; one dated line in the sync log -- BUG-15.

**Acceptance Criteria:**
- BUG-01: WHEN the typed revision lies behind or beside the bookmark, the "Move to…" popover shall show the warning below the field.
- BUG-02: WHEN the text changes, the popover shall remove the warning until the answer for the new text is there.
- BUG-03: IF the move is forward, changes nothing, or the check gives no answer, THEN the popover shall show no warning.
- BUG-04: IF the user confirms before the answer is there, THEN the popover shall hold the move until the answer.
- BUG-05: WHEN the user confirms while the warning shows, the bookmark shall move.
- BUG-06: WHEN the warning appears, the popover shall announce it to VoiceOver.
- BUG-07: WHILE the row under the keyboard moves backwards or sideways, the picker shall show the warning below the list.
- BUG-08: WHEN the keyboard moves to a row, the picker shall announce the bookmark's name, with *backwards* or *sideways* where the row shows it.
- BUG-09: WHEN the warning appears, the picker shall announce it to VoiceOver.
- BUG-10: The card `ref-sheets.card.html` shall show both warnings.
- BUG-11: The new tests for BUG-01, BUG-04 to BUG-09, BUG-13 and BUG-14 shall fail without the fix and pass with it.
- BUG-12: IF a reproduction passes on today's code, THEN the proof shall stand under `## Auto Run Result`.
- BUG-13: IF the answer to a held move is a warning, THEN the popover shall show it and not move.
- BUG-14: IF a held move gets no warning or no answer, THEN the popover shall run it.
- BUG-15: "Hints" in the design rules shall say that the ref popovers show the warning as a sentence, and that a confirm before the answer waits for it.

## Implementation Notes

- The picker announces a row once its direction check has answered, so that name and direction come in one announcement. Until then VoiceOver hears nothing.
- In the picker a confirm before the answer about the push waits too: it shows the line first, and the next confirm moves. The row's pill may already be there at that moment.
- A popover that asks for nothing any more (emptied field, a row that moves forward) also drops a read that still waits for its 250 ms. Without this the picker asked jj about a row the keyboard had left.
- `commitOf` reads the op log first, because that takes jj's snapshot. `@` is then the commit the move will find, also after an edit that no jj command has seen yet. A conformance test with such a file proves it.
- The review gave `GraphSheetNotice` and `GraphSheetRead` the glossary's words: they are `GraphPopoverWarning` and `GraphPopoverRead` now, in `graph_popover_warning.dart`. The tasks above and the first lines of the Code Map still use the names from before.
- A check that fails is no answer, so it is not kept: the next confirm asks jj again. In the picker it stays as it was: a row whose check failed shows no direction for as long as the popover is open.

## Plan Change Log

## Review Triage Log

### 2026-12-19 — Review pass
- verdicts: 49 findings — high 0, medium 13, low 33, false 0, maybe-false 3
- findings:
  - `[maybe-false]` `[defer]` (blind-hunter) The announcements probably never reach VoiceOver, because the engine posts them on the implicit view, which Zanshin does not have — the engine source and `WindowingBootstrap.swift` say so; what macOS does with a nil element only a check by ear can tell. It hits the drag's older announcement in the same way, and the ticket asks to announce as the drag does. High if true.
  - `[low]` `[reject]` (blind-hunter) A held confirm blocks ↩ for every other row or text — true, but it fails to the safe side: nothing moves, and the next ↩ works. It needs a corrected text and a second ↩ within one answer of jj. A test of the tag popover fixes this rule ("a held confirm takes no other confirm"), and the ticket rules out a change there.
  - `[low]` `[reject]` (blind-hunter) Holding ↩ down in the picker moves the bookmark as soon as the warning shows — needs a key held longer than the repeat delay of macOS. The fix is a new guard in the shared field keys. Undo takes the move back.
  - `[medium]` `[defer]` (blind-hunter) A held confirm gives no visible sign — confirmed: `_confirming` is private and notifies nobody. The hold for tags has had no sign since it exists.
  - `[low]` `[patch]` (blind-hunter) The picker announces a refused row by name only — the spoken row now ends with jj's reason. The other silent lines it names (no match, published tag) are older, and the ticket allows the tag picker no other change.
  - `[medium]` `[defer]` (blind-hunter) The tag warnings in both popovers still rely on a live region — older than this change, and the ticket leaves them alone. Named in the deferred item about live regions.
  - `[maybe-false]` `[defer]` (blind-hunter) The row's name and the warning may talk over each other — only a check by ear can tell. Medium if true.
  - `[medium]` `[defer]` (blind-hunter) An answer is never renewed, so a confirm can run on an outdated one — confirmed in `_answers`. The cache per text is older than this change.
  - `[low]` `[reject]` (blind-hunter) After Esc a read may still start, and its answer may still be announced — only within the 120 ms of the exit. One more snapshot or one more sentence harms nobody; the fix needs a guard in three places.
  - `[low]` `[patch]` (blind-hunter) Typing takes a snapshot, which the interface does not say and which might close the popover — the second half is untrue: only a pan, a pinch or a failed load closes it (`GraphCardController.viewMoved`). The doc of `commitOf` now names the snapshot.
  - `[low]` `[reject]` (blind-hunter) A broken `revsets.short-prefixes` counts as unreadable text and is not logged — true, but jj stops every command with "Invalid `revsets.short-prefixes`" until the config is corrected. Telling the two apart needs a new field in the FFI, which this ticket rules out.
  - `[low]` `[reject]` (blind-hunter) The popover changes its height when the warning comes and goes — the ticket puts the line there, and the published-tag warning comes and goes at the same place. Keeping room for a line that rarely shows would be a new design.
  - `[low]` `[reject]` (blind-hunter) No test for a held move that is dropped in the picker; the stand-in has limits — the dropped text has the tag's test of the same code. In the picker a held bookmark move never runs by itself, as its answer is always a warning. The stand-in states its limits, and no test needs more.
  - `[low]` `[patch]` (blind-hunter) Rewritten doc comments keep their story references — dropped in the comments that the change rewrote, with the stray line break.
  - `[medium]` `[patch]` (edge-case-hunter) ↩ held in Move to…, then Esc: the bookmark still moves when the answer lands during the exit — the confirm read `closing` from the widget of an old build. It now asks the state's widget, as the picker does.
  - `[low]` `[reject]` (edge-case-hunter) A repeated ↩ counts as the next confirm — as the same finding above.
  - `[low]` `[reject]` (edge-case-hunter) ↩ on a changed text is dropped while the first answer is out — as the same finding above.
  - `[medium]` `[defer]` (edge-case-hunter) A kept answer outlives a change of the repository — as the same finding above.
  - `[low]` `[reject]` (edge-case-hunter) A file that changes between `commitOf` and `dropActions` can cause an untrue warning for `@` — a window of milliseconds, and one needless ↩ is all it costs.
  - `[medium]` `[patch]` (edge-case-hunter) A preview that fails once is kept as "nothing to warn of" — `graphTypedMoveLeavesBehind` now lets the failure through, so it is no answer and the confirm asks again.
  - `[low]` `[reject]` (edge-case-hunter) The text is read with the config scope of `jj log`, not of `jj bookmark move` — the ticket names it as a known limit and allows no change in Rust.
  - `[low]` `[patch]` (edge-case-hunter) A refused row is announced without its reason — as the same finding above.
  - `[low]` `[reject]` (edge-case-hunter) An answer that lands during the exit is still announced — as the same finding above.
  - `[low]` `[patch]` (edge-case-hunter) A read that fails at once makes the listener look up the texts inside `initState` — the texts are now looked up only when a row is to be announced, which a failed read never brings.
  - `[low]` `[patch]` (edge-case-hunter) "A confirm before jj has answered waits for the answer" is not true for the picker — its Move and ↩ are off until the direction is known. "Hints" and the sync log now say so.
  - `[medium]` `[patch]` (verification-gap) No test says that a cancelled, held Move to… must not run — added; it failed before the fix of `closing`.
  - `[medium]` `[patch]` (verification-gap) No test notices a failed question that is kept as "nothing to warn of" — added for both questions. The `rethrow` in `commitOf` has a test now too: a config that is broken for `jj log` alone.
  - `[medium]` `[patch]` (verification-gap) `closing` is read from the widget of an old build — as the finding of the edge-case hunter.
  - `[medium]` `[patch]` (verification-gap) A failed `dropActions` is kept, a failed `commitOf` is not — as the finding of the edge-case hunter.
  - `[low]` `[patch]` (verification-gap) The `fail()` in the picker test's stand-in can never fail a test — it now answers false.
  - `[low]` `[patch]` (intent-alignment) The rule text about the early confirm is wider than the picker's behaviour — as above.
  - `[low]` `[reject]` (intent-alignment) For a moment the row shows "backwards" and no sentence — the question about the push decides which sentence it is, and a confirm in that moment shows it first. The line must appear once, whole.
  - `[medium]` `[defer]` (intent-alignment) Kept answers can be stale at the confirm — as above.
  - `[low]` `[reject]` (intent-alignment) A second early confirm in Move to… does nothing — as above.
  - `[maybe-false]` `[defer]` (intent-alignment) The tests prove that announcements are sent, not that VoiceOver speaks them — as the first finding.
  - `[low]` `[patch]` (intent-alignment) "Behind, and pushed" has a conformance test but no widget test, which the ticket's table asks for — the widget test now runs for a revision behind and for one beside.
  - `[low]` `[reject]` (intent-alignment) No test joins the popover and the real repository — the conformance test holds the stand-in against the real worker with the same questions, and the wiring is one older line.
  - `[low]` `[patch]` (intent-alignment) The `fail()` in the stand-in is only logged — as above.
  - `[medium]` `[defer]` (project-rules) Answers are kept without their operation, against AD-2 — as above.
  - `[low]` `[patch]` (project-rules) The rule in "Hints" is not true for the picker — as above.
  - `[low]` `[patch]` (project-rules) `GraphSheetNotice` and `GraphSheetRead` use two words that the glossary gives to other things — renamed to `GraphPopoverWarning` and `GraphPopoverRead`, the file and the logger with them; `_MoveToSheet` in the catalogue is `_MoveToPopover`.
  - `[low]` `[patch]` (project-rules) The card says "bookmark pill" where the glossary says chip — corrected, also in the caption of Rename, so that the card has one word for it.
  - `[low]` `[patch]` (project-rules) The picker's controller builds the text for VoiceOver, against AD-10 — the controller now only answers which row is new (`takeUnspoken`), and the top-level `_spokenRow` makes the words.
  - `[low]` `[patch]` (project-rules) No test fails without the `rethrow` in `commitOf` — as above.
  - `[low]` `[patch]` (design-and-wording) The rule about an early confirm is not true for the picker — as above.
  - `[medium]` `[defer]` (design-and-wording) A held confirm shows no busy state — as above.
  - `[low]` `[patch]` (design-and-wording) VoiceOver hears a refused row as if it could move — as above.
  - `[low]` `[patch]` (design-and-wording) The card's caption says "bookmark pill" — as above.
  - `[low]` `[patch]` (design-and-wording) The renamed class takes words of other things — as above.

## Design Notes

- **Consolidate, not repeat:** the hold for an early confirm exists once, for tags. A second copy for moves would have to keep the same five rules, so the class becomes generic instead.
- **Two questions, one warning:** the direction decides whether there is a warning, the push question only which of the two texts. So a failed push question shows the first sentence. In "Move to…" both run inside one read; in the picker the direction is known from the row's check and only the push question goes through the notice. The line appears once, whole.
- **No layout for "Move to…":** the warning does not name the direction, so `graphBookmarkMoveCheck` runs without one, and its `from` becomes nullable.
- **Known limits:** `findChanges` reads the config scope of `jj log`, not of `jj bookmark move`. An answer is kept per text while the popover is open, as the picker's checks are, so an operation from elsewhere in that time does not renew it.

## Verification

**Commands** (from the repository's root; no full gate in this run):
- `dart format --set-exit-if-changed app/lib app/test app/widgetbook` -- expected: nothing changed
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `cargo make test-app test/features/graph test/conformance test/features/bookmarks test/features/sync test/architecture test/l10n test/widgetbook` (one call per path when it takes only one) -- expected: all pass

**Manual checks:**
- Catalogue, light and dark: `Ref sheets` › "Move to…, backwards"; "Move picker, bookmark" after one ↓; "Move picker, tag" unchanged. Expected: as in `ref-sheets.card.html`.
- `ref-sheets.card.html` in the Browser pane, light and dark: both warnings, nothing cut off.

**Results** (2026-12-19, on the final code):
- `dart format --set-exit-if-changed app/lib app/test app/widgetbook`: 460 files, 0 changed.
- `cargo make --allow-private test-dart-analyze`: 0 findings. The first run had 7, all in the new code and fixed.
- `cargo make test-app <path>`, all passed: `test/features/graph` 2101, `test/conformance` 155, `test/features/bookmarks` 94, `test/features/sync` 757, `test/architecture` 4, `test/l10n` 23, `test/widgetbook` 699. Also `test/change_id_guard_test.dart` 7, `test/process_spawn_guard_test.dart` 5, `test/test_worker_guard_test.dart` 7.
- `ref-sheets.card.html` in the Browser pane at 1100 px, dark and light: both warnings show, nothing is cut off.
- The format check, the analyzer and all these tests ran before the review and again after its fixes.
- Catalogue, light and dark, also after the review's fixes: "Move to…, backwards" shows both sentences below the field, "Move picker, bookmark" after one ↓ shows the first sentence below the list, "Move picker, tag" looks as before. All as in `ref-sheets.card.html`. After the review only one word of the card changed ("pill" to "chip", in two captions), so its picture was not taken again.
- Not done: the check by ear with VoiceOver.

**Witnesses:** seen failing on the code before the change, unless a line says otherwise. "The warning" is the sentence the test looks for.

`graph_card_menu_test.dart`
- "the bookmark popover's Move existing here…": the warning, found 0 widgets
- "behind: the warning below the field…": the warning, found 0 widgets
- "beside and pushed: both sentences": the warning, found 0 widgets ("behind and pushed…" came with the review and has no run on the old code)
- "when only the question about the push fails: the first sentence": the warning, found 0 widgets
- "↩ before the question about the commit fails…", "↩ before the question about the direction fails…", "↩ before the answer of a backwards move…", "↩ before the answer of a forward move…": expected empty, actual `[GraphBookmarkMove]`
- "VoiceOver hears the warning each time it appears": expected the sentence, actual `[]`

`graph_move_sheet_test.dart`
- "↓ to a row that moves backwards…": the warning, found 0 widgets
- "when the question about the push fails: the first sentence": the warning, found 0 widgets
- "only the row under the keyboard is asked about a push…": expected `['feature/onboarding/pager']`, actual `[]`
- "↩ before the warning could show…": expected empty, actual `[GraphBookmarkMove]`
- "VoiceOver hears the row…": expected `['here']`, actual `[]`
- "VoiceOver hears a row once its check has answered…": expected `['feature/auth-flow, backwards']`, actual `[]`
- "a tag on origin warns…" (its new part, the announced rows): written after the change; with the announcement switched off for tags: expected `['v1.5.0-rc1', 'v1.4']`, actual `[]`

`graph_actions_test.dart`
- "a typed revision is the one commit that jj reads in it…" tests the new `commitOf`, which the old code does not have. With the log's short prefixes left out: expected the commit ID, actual `null` ("the short change ID, as the cards mark it")

For the review's fixes, seen failing before each fix:
- `graph_card_menu_test.dart`, "Esc while ↩ waits for the answer: the bookmark stays": expected empty, actual `[GraphBookmarkMove]`
- `graph_card_menu_test.dart`, "the question about the direction failed once: ↩ asks again…": expected empty, actual `[GraphBookmarkMove]`. Its twin about the commit passed before too and guards the rule.
- `graph_move_sheet_test.dart`, "a sideways row says so; … a refused row shows the reason" (its new line): expected `'main, Invalid …'`, actual `'main'`
- `graph_actions_test.dart`, "a typed revision is the one commit that jj reads in it; a failure is no "none"": with `return null` in place of the `rethrow`: expected a throw, "emitted <null>"

`graph_drops_conformance_test.dart` compares the stand-in and the real worker through the new `commitOf`, so it has no run on the old code.

These passed on the old code too and guard BUG-03 only: "its own change, a forward move and a text jj cannot read…", "the question about the commit fails…" and "the question about the direction fails…" (no warning, one ↩ moves), "without the previews ↩ moves at once". No reproduction of the defect passed on the old code.

## Auto Run Result

Status: built

**Summary:** "Move to…" and the move picker say before a move that the bookmark leaves commits behind, in the drag's words. "Move to…" asks jj where the typed revision lies, and holds an early ↩ until the answer is there. The picker shows the sentence below its list for the row under the keyboard. Both send the sentence to VoiceOver, and the picker also sends the row, with its direction or with jj's reason why Move is off. Whether VoiceOver speaks any of it is open: see the residual risks.

**Files:**
- `app/lib/src/features/graph/graph_popover_warning.dart` (was `graph_unsigned_notice.dart`): the hold for an early confirm, now for tags and for moves
- `graph_backwards_line.dart` (new): the warn line that announces itself
- `graph_name_sheet.dart`, `graph_move_sheet.dart`: the line, the confirm through the hold, the announced row
- `graph_card_menu.dart`: what a typed move leaves behind; `graph_drag.dart`: the two sentences in one function; `graph_actions.dart`: `GraphDrops.commitOf`
- `app/lib/l10n/`: the spoken row, and the descriptions of the warnings
- `app/widgetbook/folders/graph.dart`: use case "Move to…, backwards"
- `app/test/helpers/fake_graph_drops.dart`, `app/test/conformance/graph_drops_conformance_test.dart` (new), and the tests of the card menu, the picker, the actions and the drag
- `design_system/`: `readme.md` ("Hints", sync log), `ref-sheets.card.html`, `_ds_manifest.json`

**Review:** 49 findings of six reviewers. The log above has each one with its reason.
- Fixed, medium (2): after Esc a held move could still run during the popover's exit; a preview that failed once counted as "nothing to warn of".
- Fixed, low (11): the refused row says its reason to VoiceOver; the rule text about the early confirm in the picker; the names after the glossary; "chip" instead of "pill" in the card; the spoken words moved out of the controller; texts no longer looked up while the state starts; the doc of `commitOf`; story references in rewritten comments; a stand-in whose `fail()` could not fail; tests for "behind and pushed" and for the `rethrow` in `commitOf`.
- Deferred (5 items in the frontmatter, one of them from before the review): live regions, announcements without an implicit view, answers kept across operations (AD-2), no busy sign while a confirm is held, the row's name and the warning one right after the other.
- Rejected, all low:
  - Another ↩ for another text or row is ignored while one is held: fails to the safe side, and a test fixes the rule for tags.
  - ↩ held down moves after the warning: needs a key held longer than the repeat delay.
  - Reads and announcements during the 120 ms of the exit: harmless.
  - A broken `revsets.short-prefixes` is not logged: jj stops every command with it anyway.
  - The popover's height changes: the ticket puts the line there.
  - Cases that the stand-in leaves out, and the dropped held confirm in the picker: no bookmark move depends on them.
  - A file that changes between two questions: one needless ↩ at worst.
  - The config scope of `jj log`: a known limit that the ticket names.
  - The pill shows a moment before the sentence: a confirm in that moment shows the sentence first.
  - No test joins the popover and the real repository: the conformance test holds both sides.

**Follow-up review:** not recommended. Patched were 0 high, 2 medium and 11 low entries. Two medium ones would ask for it, but each has a test that failed before its fix, and no risk is left that another review of the code could settle.

**Verification:** format, analyzer and all tests named under "Verification" pass on the final code. The catalogue was looked at in light and dark, again after the review's fixes. The full gate did not run: the loop runs it.

**Use cases to look at** (catalogue, light and dark):
- `graph/ref-sheets/move-to…,-backwards`: nothing to press. Both sentences stand below the field, in the warn colour.
- `graph/ref-sheets/move-picker,-bookmark`: press ↓ once. After a moment "The bookmark leaves commits behind." stands below the list; ↓ again takes it away.
- `graph/ref-sheets/move-picker,-tag`: looks as before.

**Only in the whole app:**
- "Move to…" in the menu of a bookmark, with `@--` or another bookmark's name typed; then ↩ at once, before the line shows: the popover stays and shows the line, and the next ↩ moves.
- The second sentence, for a bookmark whose commits are on the remote.
- By ear, with VoiceOver on: "Move existing here…", then ↓. Expected: the row's name with "backwards", then the sentence. In "Move to…": the sentence.

**BUG-12:** no reproduction passed on the old code.

**Residual risks:**
- VoiceOver may stay silent. The engine posts announcements on a view that Zanshin does not have, so the drag's announcement would be silent too. The check by ear decides; the deferred item names the fix.
- While the popover is open, an operation from a terminal or an agent can make a kept answer wrong. The move then runs as before this change, and the toast says afterwards that it went backwards.
