---
title: "Story 14.131 closing run: a diff's selection keeps its text when the diff's lines change, and when a scroll bar is pressed"
type: bugfix
ticket: ''
created: '2026-12-19'
status: built
baseline_revision: 'baf1fb11364e8e3b775fcccf35d3d7a70118608f'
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
  - _bmad-output/implementation-artifacts/design_system/components/content/DiffView.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/controls/ScrollArea.prompt.md
warnings: [multiple-goals, oversized] # two items of one story; the selection's rules need their cases spelled out
deferred:
  - summary: >-
      A press on a scroll bar takes the focus away from a text field, and with it the marks of its selection, as in the editor of the Config file page.
    evidence: |-
      Measured with a temporary widget test on 2026-12-19: a focused `EditableText` in a `ZsScrollArea` under a `TapRegionSurface`, which the app's `WidgetsApp` provides. A click on the bar scrolls, and the field has lost its focus. Read in the code and not measured: in the editor of the Config file page the caret, the marks and ⌘C go with the focus, and ↩ then saves the file, because `ConfigFilePage.prompt.md` gives ↩ to Save while the focus is outside the editor. On the Mac a scroll bar leaves the focus and the selection of a text alone.
      Cause: a text field loses its focus through Flutter's `TapRegion`, which goes by the hit-test path. On a bar the field is not in that path, so the press counts as a press outside it. The code before this run does the same: it is no part of the two items.
      Likely fix, not tried: an `onTapOutside` of the field that keeps the focus for a press inside its scroll area, or a tap region that the bars share with the field.
    location: >-
      packages/zanshin_ui/lib/src/controls/zs_scroll_area.dart, `_Bar`; app/lib/src/features/settings/settings_config_file_page.dart, `_EditorField`
    severity: medium
  - summary: >-
      A note in the ticket tree names `_ChangeRowDelegate` as open work against AD-10, but the class and its file are gone.
    evidence: |-
      `tickets.toml` of the epic "findings of the code review of 2026-11-30", entry 14 (`v6_key = "14-13-the-apps-largest-files-split"`), first note. This run replaced the class by `DiffLineSelection`, and the new delegate holds neither a widget nor a `BuildContext`. A run does not edit ticket files.
      New text for the start of the note's list: "against AD-10 of the architecture document: `_CanvasController` holds five callbacks (`graph_canvas.dart:260-281`), `_ToastMotion` one (`shell_toasts.dart:571`), and …". The part "`_ChangeRowDelegate` holds its widget (`diff_change_row_selection.dart:107`)," goes.
    location: >-
      _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/tickets.toml:846
    severity: low
  - summary: >-
      When the code font or its size changes while text is selected in a diff, the selection jumps to other characters or goes away, and Copy gives the wrong text or none.
    evidence: |-
      Measured with a temporary widget test on 2026-12-19, in every layout: `CodeStyleScope` goes from 11 to 14 points and the lines stay the same. A line selected by a triple click is no longer selected. A drag from `first words` to `last words` copied `rst words/middle/last` before and `i/mi/` or `i/mid/` after, where `/` is a line break. The code before this run does the same: no line changes, so it is no part of the two items.
      Cause: Flutter gives every text a selection container of its own, which sends its old points to the text again when the style changes. The delegate of the diff hears nothing of it, because `_LineRegistrar` compares only the text and the side.
      Fix, tried and taken back: a `style` in `_Line`, set to `CodeStyleScope.of(context)` in `diffLineRegistrarOf`. The texts then register anew, and the delegate puts the ends back at their characters. The temporary test passed with it in every layout, and so did all tests of the group "a double or triple click selects only in the line under it".
    location: >-
      app/lib/src/features/graph/diff_selection_scope.dart, `_Line`, `diffLineRegistrarOf`
    severity: medium
---

<intent-contract>

## Intent

**Problem:**
1. When a diff's lines change after a click or a drag selected text, as after a reload or an opened gap, the selection gets shorter, changes sides or disappears. Copy then gives the wrong text or none.
2. A press on a scroll bar of the diff clears the selection, so a line selected by a triple click is lost when one drags the bar to see it.

**Approach:**
1. Keep the two edges of the selection by line and character, and select the same characters again after the lines changed. Where a selected edge's line is gone, nothing is selected.
2. A press on a scroll bar belongs to the bar alone: no gesture around the scroll area gets it.

## Boundaries & Constraints

**Always:**
- The text decides the line, the side and the character of a kept edge, never a point on the screen.
- A wrong selection is worse than none: an edge whose line cannot be found again clears the selection, and Copy leaves the clipboard alone.
- Clicks, drags, right-clicks, the copy of change rows and the keys of the diff work as before. All tests of the diff and of `ZsScrollArea` pass unchanged, except the file renamed below.

**Never:**
- Row keys or `GlobalKey`s per line, a move of the `SelectionArea` into the scroll area (it would take the viewport's Tab stop, and ⌘A and ⌘C from a focused viewport), a diff algorithm in Dart.
- The first entry that Story 14.131 deferred (a triple click that moves more than 2 px during the third press).
- Edits in epic or ticket files.

## I/O & Edge-Case Matrix

Each row holds in every view of the test group (unified; side by side, together and apart; with and without the part gutter; zoom 1 and 1.25) where it makes sense.

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| I1-a | Wider numbers | Triple click on `short`, then the same diff with a line numbered 10 below it | Copy gives `short` | No error expected |
| I1-b | Long right line, scrolled | Its start lies left of the middle; then a line is added | Copy gives the whole line; only the right side shows the selection | No error expected |
| I1-c | Line scrolled out of view | Triple click on its number, then a line is added | Copy gives the line | No error expected |
| I1-d | Long left line | It runs on under the right cell; then a line is added | Copy gives the whole line | No error expected |
| I1-e | Word | Double click on a word inside a line, then a line is added above it | Copy gives the word | No error expected |
| I1-f | Lines above | A line is inserted above the selected one, or a gap above it opens | The same line stays selected, also between lines with the same text, an empty line, and unified a removed, an added and a changed row | No error expected |
| I1-g | Drag over several lines, up or down | A line is inserted above, inside or below them | Both edges stay at their characters; a line inserted between them is selected too | No error expected |
| I1-h | Line gone | The new diff has no line with the selected text | Nothing is selected; Copy leaves the clipboard alone | No error expected |
| I2-a | Drag on a bar | Triple click, then a drag of a horizontal bar (either half with the sides apart) or the vertical bar, with mouse and touch | The diff scrolls; Copy gives the line | No error expected |
| I2-b | Click on the track, right-click on a bar | Text is selected | The selection stays | No error expected |
| I2-c | Inactive bar | The content fits | Its gutter's presses reach the content, as today | No error expected |

</intent-contract>

## Code Map

- `app/lib/src/features/graph/diff_selection_scope.dart` -- `_DiffSelectionDelegate`. `didChangeSelectables` lets Flutter send the stored points again: the cause of item 1. `_RightRegistrar` / `_rights` mark the right texts; `_textStart`, `_selected`, `_lineAt`, `_noteAt` read them. `getSelectedContent` and `_copied` build the copy. `diffSelectionOf` hands out the registrars.
- `app/lib/src/features/graph/diff_change_row_selection.dart` -- `DiffChangeRowSelection` puts a unified change row into a selection container of its own, which keeps points of its own and registers its text one pass later. `DiffRowBlock`, `DiffRowContent` and `diffRowsText` stay as they are.
- `app/lib/src/features/graph/diff_selection_content.dart` -- sets the delegate as registrar for every text below it.
- `app/lib/src/features/graph/inspector_diff_hunk.dart` -- the line texts: `_UnifiedRowList.addLine` (903, with `_copiedAs`, whose record is the change row's data), `_UnifiedHeaderRow` (969), `_SideCellLine` (1417, `leftText`), `_CellSelectionStyle` (1448, sets `scope.right`). `diffLineText(line)` is the shown text.
- `app/lib/src/features/graph/inspector_diff_view.dart` -- `_DiffNote` (237), the one selectable text that is no line (the mode note); `_DiffSelection` (2055), read only.
- `packages/zanshin_ui/lib/src/controls/zs_scroll_area.dart` -- `_Bar.build` (699): the opaque `Listener` of every bar. `_HitWhen` already lets an inactive bar's presses through.
- Flutter, read only: `widgets/selectable_region.dart` (`StaticSelectionContainerDelegate`, `MultiSelectableSelectionContainerDelegate`), `rendering/paragraph.dart` (`registrar=` and `text=` drop and add the selectable text).
- `app/test/features/graph/inspector_diff_view_test.dart` -- group "a double or triple click selects only in the line under it" (6480) with `views`, `show(…, anew: false)`, `scroll`, `click`, `drag`, `copy`. Gap tests: group "Story 10.43" (about 940, `readLines`).
- `packages/zanshin_ui/test/…/zs_scroll_area_test.dart` -- group "a track press".

## Tasks & Acceptance

**Execution:**
- [x] `app/test/features/graph/inspector_diff_view_test.dart` -- add widget tests for every matrix row first and run them on today's code; note which fail, with the assertion line -- witnesses.
- [x] `packages/zanshin_ui/lib/src/controls/zs_scroll_area.dart`, its test -- give each bar an `EagerGestureRecognizer` inside its `Listener`; test that a gesture around the area gets no press on a bar, one on the content, and one on the gutter of an inactive bar -- item 2 at its root, for every scroll area.
- [x] `app/lib/src/features/graph/diff_line_selection.dart` (renamed from `diff_change_row_selection.dart` with `git mv`, its test too) -- replace `DiffChangeRowSelection` by `DiffLineSelection`; add the pure function that finds a line again, with unit tests -- see Design Notes.
- [x] `app/lib/src/features/graph/diff_selection_scope.dart`, `diff_selection_content.dart`, `inspector_diff_hunk.dart`, `inspector_diff_view.dart` -- register every selectable text through `DiffLineSelection`; keep and restore the edges -- item 1.
- [x] `_bmad-output/implementation-artifacts/design_system/components/content/DiffView.prompt.md`, `components/controls/ScrollArea.prompt.md`, `readme.md` (log entry after the last one, 2026-12-19) -- state both rules -- the cards are the design's source.

**Acceptance Criteria:**
- I1: WHEN the lines of a shown diff change while text is selected, the system shall copy the same characters as before the change, plus lines that came between the two edges.
- I1: IF the line of a selection edge is no longer in the diff, THEN the system shall select nothing and leave the clipboard alone on ⌘C.
- I2: WHEN a scroll bar of the diff is pressed or dragged, the system shall keep the selection and scroll.
- I2: WHILE a scroll bar is not active, the system shall pass presses on its gutter to the content.

## Implementation Notes

The code differs from the Design Notes in these points:

- **`_LineRegistrar` is also compared by text and side.** Flutter gives every `Text` a container of its own (`_SelectableTextContainer` in `widgets/text.dart`). That container stays registered when its text changes, so the delegate's `remove` never ran and its record stayed old. Now a line with another text registers anew, and one with the same text does not.
- **The edges go back in a microtask, not in `didChangeSelectables`.** The texts' own containers take their new characters in the same frame, some of them after the delegate. The microtask runs after all of them, and waits for another update while a text still comes or goes (`_changing`).
- **A line's record holds the `RenderMetaData` around its text, not a `BuildContext`.** AD-10 rules the context out for a controller. `DiffLineSelection` puts `change` into a `MetaData`, as `DiffTextLead` does. The copy reads it there, and the paragraph is looked up below it.
- **The delegate keeps the edges' texts with every event (`_held`), each with its whole selected range.** When only the marks of a line change, its text loses its own edges before the delegate hears of the change. Read at that time, they were gone, and the selection disappeared. The range is needed because a drag from above selects a text written from right to left from its end.
- **An edge that comes while the edges are out waits.** A drag held past an edge of the diff sends its edge again in the frame of the change. `dispatchSelectionEvent` answers `SelectionResult.pending`, and the `SelectableRegion` sends it again in the next frame.
- **Side by side, an edge may lie on the other side than the copy.** The sides pair anew when lines change, so such an edge is kept in the next text of the copy's side.
- **Nothing is selected, too, when the two edges' lines changed places, or when one of the texts did not take exactly its range.** The second happens for a word inside a line that mixes left-to-right and right-to-left text, and beside a zero-width space. A `shortcut:` comment at `_pointAt` names this limit.
- **The point of a character is always its caret.** For the first one it lies 1 px to the left, for the end it is the caret beside the last character, and for the end of an empty line it lies 1 px to the right. With the corners of the text, a line written from right to left lost its selection.
- **The `SelectionContainer.disabled` around the numbers, the gap rows and the marker of a missing newline are gone.** Below `DiffSelectionScope` only a `DiffLineSelection` is selectable, and the one use of `InspectorDiffHunk` without that scope, in the catalogue, has no `SelectionArea`.
- **A press on a bar closes an open right-click menu** (`ContextMenuController.removeAny()`). The `SelectableRegion` closes it in its own tap down, which no longer comes.
- **The selection's geometry stays as it was while the edges are out.** An open right-click menu would close otherwise. Before this change it did close when a line came above the selection; now it stays, and its Copy copies the same line.

## Plan Change Log

## Review Triage Log

### 2026-12-19 — Review pass
- verdicts: 40 findings — high 0, medium 10, low 19, false 11, maybe-false 0
- findings:
  - `[low]` `[patch]` (blind-hunter) A line between the two edges that changes or goes changes the copy — real, and what follows from edges at their characters, which the dispatch asks for: the marks and the copy show what lies between them now. Only the card promised more. Card corrected, test added.
  - `[false]` `[reject]` (blind-hunter) A selection that ends inside an opened gap is lost on most reloads — a reload closes the gap, as it did before, so the line is no longer shown: I1-h says nothing is selected then.
  - `[false]` `[reject]` (blind-hunter) A fully selected block copies in another order when it gets one more row — the rule of `DiffChangeRow`: the selection then holds only a part of the block, and a part copies row by row. Tests come with the verification-gap finding about blocks.
  - `[low]` `[patch]` (blind-hunter) The app's reload, in which the part gutter goes and comes back, is not tested — measured: the selection stays in all six views. Test added.
  - `[medium]` `[patch]` (blind-hunter) No test for a text that takes no edge at its character, and no `shortcut:` comment — real; see "found while verifying" below. Check fixed, tests and comment added.
  - `[low]` `[patch]` (blind-hunter) The test with a right-to-left text, tab and emoji passes when both copies are empty — real. Guard added.
  - `[low]` `[patch]` (blind-hunter) The card does not match the rule in the code (equal lines, inserted lines, swapped ends) — real. Card and log entry corrected.
  - `[false]` `[reject]` (blind-hunter) A reload of a large diff costs more, since every later line registers again — measured with 3000 lines, one line added above: about 770 ms with it and about 720 ms without, within the spread of the runs; opening the diff takes about 1450 ms (test build).
  - `[low]` `[patch]` (blind-hunter) Five `SelectionContainer.disabled` do nothing anymore — real, left over by this change. Removed.
  - `[false]` `[reject]` (blind-hunter) `diff_line_selection.dart` and `diff_selection_scope.dart` import each other — true, but no rule forbids it and no harm is named; both belong to one mechanism.
  - `[low]` `[patch]` (blind-hunter) Stale comments (`_DiffSelectionHost`, the story id, `_Edge`) — real. Corrected.
  - `[low]` `[reject]` (blind-hunter) The tests of the bars leave out an inactive horizontal bar and some presses — one widget (`_Bar`, in `_HitWhen`) serves every bar without a case per axis, and the diff's tests press the bottom, the bottom right and the vertical one. More tests would repeat the same path.
  - `[low]` `[reject]` (blind-hunter) A held drag whose start line goes selects nothing more, and a drag by word forgets its first word — the first is the rule for a line that is gone. The second needs a reload during a held word drag, and a fix would have to replay Flutter's private state of the word.
  - `[medium]` `[patch]` (edge-case-hunter) The edge that an auto-scroll drag sends again arrives between lifting and putting back — measured: Flutter's assertion in `_adjustSelection` fails in five of six views. Such an event now waits for the next frame; test added.
  - `[medium]` `[patch]` (edge-case-hunter) At 110 % zoom a selection that ends on an empty line is lost — measured: no copy after a line came above. The point now lies beside the empty line; test added.
  - `[low]` `[patch]` (edge-case-hunter) A line between the edges that changes or goes — as the first finding.
  - `[low]` `[reject]` (edge-case-hunter) A drag by word that is held while the lines change forgets its first word — as the blind hunter's last finding.
  - `[medium]` `[patch]` (edge-case-hunter) A press on a bar leaves the selection's own right-click menu open — measured, and new with this change. The bar closes it; test added.
  - `[low]` `[defer]` (edge-case-hunter) A note in the ticket tree names the removed `_ChangeRowDelegate` as open work — real; a run does not edit ticket files.
  - `[low]` `[reject]` (edge-case-hunter) A text that occurs several times between two changes loses its selection — the contract says so: an edge whose line cannot be found again clears the selection, and no diff algorithm in Dart. It needs changes above and below the line in one reload. The card and a `shortcut:` comment name the limit.
  - `[medium]` `[patch]` (verification-gap) No test covers the branch that clears the selection when a text does not take an edge — tests added.
  - `[low]` `[patch]` (verification-gap) No test that the open right-click menu goes when the selected line is gone — test added.
  - `[medium]` `[patch]` (verification-gap) No test that a plain click stays at its character when the lines change — test with ⇧-click added.
  - `[medium]` `[patch]` (verification-gap) No test that whole change rows copy by their current block — two tests added.
  - `[low]` `[patch]` (intent-alignment) The reload is simulated in one step — as the blind hunter's finding about the part gutter.
  - `[false]` `[reject]` (intent-alignment) Numbers that widen without another text are not tested, and the stored points are stale then — measured in all six views for a double and a triple click: the copy stays, and a ⇧-click after it extends from the same character.
  - `[low]` `[reject]` (intent-alignment) A double click together with wider numbers is not tested — the edges go back on the same path as for a triple click, which is tested, and the case above was measured.
  - `[low]` `[patch]` (intent-alignment) ⌘A followed by a change of the lines is not tested — test added.
  - `[false]` `[reject]` (intent-alignment) The selection still disappears in four cases — the contract asks for it: a wrong selection is worse than none.
  - `[false]` `[reject]` (intent-alignment) Drags and the open menu go beyond the item's wording — they have the same cause and run through the same code.
  - `[false]` `[reject]` (intent-alignment) The change replaces `DiffChangeRowSelection` from an earlier story — needed: its own container kept points of its own, which is the cause of item 1 for change rows.
  - `[false]` `[reject]` (intent-alignment) Item 2 is fixed in the control that the whole app shares — the cause lies there, and on the Mac no scroll bar changes a selection.
  - `[low]` `[reject]` (intent-alignment) "An inactive bar passes presses on" is tested for the vertical bar only — as the blind hunter's finding about the bars.
  - `[low]` `[reject]` (intent-alignment) The evidence's order, a click on the number and then a drag of the bar, is a manual check only — done in the catalogue; the tests drag every bar both ways of the same path.
  - `[false]` `[reject]` (intent-alignment) The recorded results leave out the other features with a scroll area — run since: settings 257, projects 599, sync 757, shell 195, home 184, notifications 78, bookmarks 92, catalogue 696, all passed.
  - `[false]` `[reject]` (intent-alignment) `## Auto Run Result` does not list the items by number — about this plan, not the code; written at the end of the run.
  - `[medium]` `[patch]` (project-rules) The selection delegate stores a `BuildContext` for every line, against AD-10 — real. It now holds the line's `RenderMetaData`, as for `DiffTextLead`.
  - `[medium]` `[patch]` (project-rules) No test for a text that takes no edge at its character — as the verification-gap finding.
  - `[medium]` `[defer]` (design-and-wording) A press on a scroll bar takes the focus and the marks of a text field away, as in the editor of the Config file page — measured: the field loses its focus. Older than this change and not one of the two items. The card's new sentence, which promised more, is corrected here.
  - `[low]` `[patch]` (design-and-wording) The card says the same characters stay selected, but only the two ends are kept — card and log entry corrected.
- found while verifying, reported by no lens: `[medium]` `[patch]` after a drag from a line above into the middle of a right-to-left text, the copy holds other characters once a line came above (`st words\n דהו` becomes `st words\nאבג`, all six views). Each edge's text now gets back its whole range, and the check compares it.

### 2026-12-19 — Review pass (follow-up)
- verdicts: 40 findings — high 0, medium 6, low 22, false 12, maybe-false 0
- findings:
  - `[false]` `[reject]` (blind-hunter) One line of mixed writing directions between the ends drops the whole selection — measured in all six views with twelve such texts (right-to-left at the start, in the middle and at the end, zero-width characters, a byte order mark, a direction override) after ⌘A and after a drag down and up: the selection never went.
  - `[low]` `[patch]` (blind-hunter) `diffLineAfter` finds a line beside a change although an equal one stands there, against its comment and the card — real, and the code is right: both lines hold the same characters. Comment and card corrected.
  - `[low]` `[reject]` (blind-hunter) When the line goes in which a held drag started, the auto-scroll goes on — measured: it scrolls as long as the pointer is held past the edge and ends with the release. Nothing is selected, and the next triple click and the next drag select right. It needs a change of that one line during a held drag.
  - `[low]` `[reject]` (blind-hunter) The frame that shows the new lines is painted before the ends are back — true for one frame. Flutter updates a selection after the frame as well, so the code before did the same.
  - `[low]` `[reject]` (blind-hunter) A test requires that some selections in a mixed text go — on purpose: it proves that the cases reach the check. When Flutter takes a range without points, the `shortcut:` comment goes, and this line with it.
  - `[medium]` `[patch]` (blind-hunter) A drag that ends over the other cell is tested in one direction only — as the verification-gap finding about the start edge.
  - `[low]` `[reject]` (blind-hunter) The closed menu, the horizontal bar and touch are tested only through the app — the gate runs the app's tests after every change of `zanshin_ui`, so a break there does not pass.
  - `[medium]` `[defer]` (blind-hunter) "The bar's alone" does not name that a press on a bar takes the focus of a text field — carried: deferred in the first pass.
  - `[low]` `[patch]` (blind-hunter) The card leaves out cases in which the selection goes — true for a text of both writing directions; card corrected. A switch of the layout or of the whitespace mode shows another diff, for which the card promises nothing.
  - `[false]` `[reject]` (blind-hunter) The card's bullet "Selecting" is too long — names no harm.
  - `[false]` `[reject]` (blind-hunter) Without `SelectionContainer.disabled`, a hunk in a plain `SelectionArea` would let one select its numbers — no such place exists: the app shows every hunk below a `DiffSelectionScope`, and the catalogue's one hunk has no `SelectionArea` around it.
  - `[false]` `[reject]` (blind-hunter) `_paragraphIn` takes the first of several paragraphs — only the fixed mode note reaches the scope as a `JjMessageText`, and it is one paragraph. The finding says so itself.
  - `[false]` `[reject]` (blind-hunter) The side of a text has two sources, `_lines` and the place of its start — they cannot disagree: `_textStart` adds the scroll of the side that `_isRight` names, so a left text always starts before the middle and a right one after it.
  - `[false]` `[reject]` (blind-hunter) `diff_line_selection.dart` and `diff_selection_scope.dart` import each other — carried: no rule forbids it and no harm is named.
  - `[low]` `[reject]` (edge-case-hunter) The start line goes during a held drag: nothing is selected until the release, and the auto-scroll goes on — as the blind hunter's finding.
  - `[low]` `[reject]` (edge-case-hunter) A word or line drag that is held while the lines change forgets its first word — carried: a fix would have to replay Flutter's private state of the word.
  - `[medium]` `[defer]` (edge-case-hunter) A change of the code font or its size moves the selection to other characters — measured, and the same on the code before this run. No line changes then, so it is no part of the two items.
  - `[false]` `[reject]` (edge-case-hunter) A line between the ends that takes no exact range clears the selection — as the blind hunter's first finding, measured.
  - `[low]` `[reject]` (edge-case-hunter) A line break at the end of the copy goes when the lines change — measured: only when the last move of the drag is the one that takes the pointer to the start of the next line. One more move, and Flutter drops the line break itself, without any change of the lines.
  - `[false]` `[reject]` (edge-case-hunter) A selected removed line goes and an added line with the same text comes: the selection moves to it — the contract says that the text decides the line. With the kind as well, a context line that becomes a removed one would lose its selection.
  - `[low]` `[reject]` (edge-case-hunter) A press in the outer 2 px of a bar's ends reaches the content — real, and older than this change. The thumb starts behind these 2 px, so one hardly presses there.
  - `[low]` `[patch]` (edge-case-hunter) The card promises that nothing is selected when another line has the same text — as the blind hunter's second finding.
  - `[low]` `[patch]` (edge-case-hunter) A selection in a text of both writing directions can go although both lines are there — a limit that the code names and the card did not; card corrected.
  - `[medium]` `[patch]` (verification-gap) Side by side, no test has a start edge on the other side's cell — real: with the step left out for the start, all tests passed. Test extended to both ends, both sides, down and up.
  - `[medium]` `[patch]` (verification-gap) No test moves the pointer on after the line went in which a held drag started — real: with the stored points kept, all tests passed and another line was selected. Test added.
  - `[medium]` `[patch]` (verification-gap) Two older tests say that a reload sends the edges again, and one no longer checks a stored point after the right side scrolled — real. Comments corrected, and the test now also drags from a press held while the right side scrolls.
  - `[low]` `[reject]` (verification-gap) A line break at the end of the copy goes when the lines change — as the edge-case hunter's finding.
  - `[low]` `[reject]` (intent-alignment) A text that occurs several times between two changes loses its selection — carried: the contract says so, and no diff algorithm in Dart.
  - `[false]` `[reject]` (intent-alignment) A selected word goes when another part of its line changes — the contract keeps an edge by its line, and the line with that text is gone.
  - `[false]` `[reject]` (intent-alignment) A fully selected block copies in another order when it gets one more row — carried: the rule of `DiffChangeRow`.
  - `[low]` `[patch]` (intent-alignment) A selection in a text of both writing directions can go — as the edge-case hunter's finding; card corrected.
  - `[false]` `[reject]` (intent-alignment) Three rules do not stand in the intent (ends that changed places, lines between the ends, the closed menu) — each follows from it: a wrong selection is worse than none, the ends stay at their characters, and the menu closes as before. All three are in the cards and have tests.
  - `[low]` `[reject]` (intent-alignment) In the Undo Timeline a write of jj's config takes the diff off the screen while it is read again, and a switch of the whitespace mode builds it anew, so the selection is gone — real and as before: nothing is selected then, so nothing wrong is copied.
  - `[false]` `[reject]` (intent-alignment) No test of the two items has a line menu around the diff — measured: with one around every diff of the group, but for those of the Undo Timeline, which has none, all tests pass.
  - `[low]` `[reject]` (intent-alignment) A gap that opens in part or closes, and the folds at ignored whitespace, are not tested with a selection — for the selection they are lines that come or go above it, which the tests cover.
  - `[low]` `[reject]` (intent-alignment) The bars are tested on one axis here and on the other there — carried: one widget serves every bar without a case per axis.
  - `[low]` `[patch]` (project-rules) The card names three cases in which nothing is selected, and the code has a fourth: a text of both writing directions — card corrected.
  - `[low]` `[patch]` (design-and-wording) The card says "anywhere on its row", but the gutter of a scroll bar lies over the rows and takes the press — card corrected.
  - `[low]` `[patch]` (design-and-wording) The card says that nothing is selected when another line with the same text could be it, but a line beside a change stays — card corrected.
  - `[low]` `[patch]` (design-and-wording) The card leaves out that a selection in a text of both writing directions can go — card corrected.
- found while verifying, reported by no lens: `[medium]` `[patch]` after a drag up, the lines between the ends are put back from their end to their start, and no test needed that. With them put back the other way, all tests passed, and a ⇧-click on such a line kept the wrong part of it (`mid` instead of `dle`). Test added.

## Design Notes

**`DiffLineSelection`** wraps every selectable text of the diff: `text` (the shown text, the note's text for the mode note), `right`, `change` (the record of `_copiedAs`, else null), `child`. A `StatelessWidget` that puts a `SelectionRegistrarScope` with a `_LineRegistrar(delegate, context)` around `child`; without a scope it is `child`. Two `_LineRegistrar`s of one element and delegate are equal, so a rebuild does not register the text anew. `DiffSelectionContent` then needs no registrar. `_CellSelectionStyle` keeps only its style.

**The delegate** keeps, per registered text, `({String text, bool right, BuildContext line})`, recorded in `add`: a text that changes is removed and added again, so the record holds the old line until then. `_rights` and `_RightRegistrar` go. The copy takes a change row's data from the line's current widget, since a block is new in each build.

**Keeping the edges.** An edge is `({List<String> lines, int line, bool right, int offset})`: the texts of its side, its place among them, and its character from `Selectable.getSelection()`. Take both before the first text is removed (`remove`, before `super`), else at the start of `didChangeSelectables`.

**Finding the line again** (pure, in `diff_line_selection.dart`), `int? diffLineAfter(List<String> before, int line, List<String> now)`: in the common start of both lists the same place; in their common end the same distance from the end; between them the one line there with the same text, else null. Only one side's texts are compared, because the pairing of the sides shifts. `// shortcut:` a text that occurs several times between two changes loses its selection; compare the lines as a diff does if that matters.

**`didChangeSelectables`:**
1. Drop Flutter's stored points with `super.clearInternalSelectionState()`, so it sends none again.
2. Set both indices to -1 while the texts change: else each change computes the geometry of the whole selection again, which is quadratic after ⌘A.
3. An edge without a line: `handleClearSelection`. Else each text from edge to edge gets a start and an end event directly, and every other text that has a selection is cleared. Turned-round selections (start below end) keep their direction.
4. The point of a character: just above and left of the text for 0, just below and right of it for its length (an empty line's two ends lie at one place), else the caret of the text's `RenderParagraph` (found below the line's render object) at mid-height.
5. Set the indices, call `super.didChangeSelectables()`, then `didReceiveSelectionBoundaryEvents()`, then set `startsLeft` to its value from before.

`_edgesWhereShown` stays for `ensureChildUpdated`, so a running drag works as today.

**Bars.** The recognizer wins the press at once. The `SelectionArea`'s recognizers are then rejected before they report a tap down, so they neither move nor clear the selection, and the focus stays.

## Verification

**Commands:**
- `cargo make test-app test/features/graph/inspector_diff_view_test.dart` -- expected: all pass, the new tests among them
- `cargo make test-app test/features/graph` and `cargo make test-app test/features/undo_timeline` -- expected: all pass
- `flutter test` in `packages/zanshin_ui` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` and `cargo make --allow-private test-ui-analyze` -- expected: no finding
- `dart format --set-exit-if-changed` on the touched files -- expected: no change
- `cargo make test-app test/widgetbook/ds_manifest_parity_test.dart` -- expected: all pass

**Manual checks:**
- In the catalogue, light and dark, `graph/inspector-diff/pinned-numbers-scrolled-right`: three clicks on the number of line 2, then drag the scroll bar to the left: line 2 is marked and no other. The same in `graph/inspector-diff/word-marks` with a line that shows. The pictures look as before.

**Results of the follow-up review (2026-12-19), on the final code.** Of the code, it changed only tests and one doc comment:
- `cargo make test-app` for `test/features/graph`: 2067 passed, `inspector_diff_view_test.dart` with 237 among them. `test/features/undo_timeline`: 104 passed. `ds_manifest_parity_test.dart`: 1 passed.
- `flutter test` in `packages/zanshin_ui`: 686 passed.
- `test-dart-analyze` and `test-ui-analyze`: 0 findings. `dart format`: no change.
- The manual check was not repeated: nothing that the app draws or does has changed since the pictures below.

**Results after the first review's fixes (2026-12-19):**
- `cargo make test-app` for `test/features/graph`: 2065 passed, all rows of the matrix among them. `test/features/undo_timeline`: 104 passed.
- The other features with a scroll area: `settings` 257, `projects` 599, `shell` 195, `sync` 757, `home` 184, `notifications` 78 and `bookmarks` 92 passed. `test/widgetbook`, `ds_manifest_parity_test.dart` among it: 696 passed.
- `flutter test` in `packages/zanshin_ui`: 686 passed.
- `test-dart-analyze` and `test-ui-analyze`: 0 findings. `dart format`: no change.
- Manual check in the catalogue, light and dark: in `pinned-numbers-scrolled-right`, line 2 is marked after three clicks on its number and a drag of the bar to the left, and no other line. In `word-marks`, line 2456 is marked after three clicks on its number, and no other. The pictures of all four use cases look as before.

**Results before the review (2026-12-19):**
- `inspector_diff_view_test.dart`: 225 passed. `test/features/graph`: 2055 passed. `test/features/undo_timeline`: 104 passed.
- `packages/zanshin_ui`: 686 passed. `ds_manifest_parity_test.dart`: 1 passed.
- `test-dart-analyze` and `test-ui-analyze`: 0 findings. `dart format`: no change.
- Manual check, light and dark: in `pinned-numbers-scrolled-right`, line 2 is marked after the drag and no other. In `word-marks`, the line clicked three times is marked and no other. That use case has no scroll bar, since its lines fit. `controls/scrollarea/state-matrix` looks as before.

**Witnesses.** The new tests in `inspector_diff_view_test.dart`, run on the code before the change. Each one fails in `expectNone` (`Expected: empty`), with these entries:

| Test (group "a double or triple click selects only in the line under it") | Without the change |
|---|---|
| a line selected by a triple click stays selected while the number columns get wider | Copy gives `sho` instead of `short` |
| a long line … stays selected whole, scrolled sideways or not, and its side alone shows the selection | a cut text; for the right line only dots, and the left line is marked |
| a line selected by a triple click on its number stays selected while its text is scrolled out of view | nothing, or one letter |
| a word and a line stay selected when a line comes above them, also between lines with the same text, and an empty line | nothing |
| unified, a removed, an added and a changed row stay selected when a line comes above them, and copy as before | parts of other lines (`abov`, `betw`) |
| a line stays selected when a gap above it opens | `open` instead of `last` |
| a selection dragged over several lines, down or up, keeps both its edges at their characters … | other lines |
| side by side, a selection keeps its first and its last line when the sides pair anew, also where its drag started right of a short line or ended over the other cell … | `w`, `one` and `two` instead of `e`, `two` and `three`; from right of the first line `one` and `two` instead of `two` and `thr` |
| a drag held while the line it started in goes selects nothing as the pointer moves on … | `second words` and `thi`, and both lines are marked |
| once a line came above a selection dragged down or up, a ⇧-click on a line between its ends moves the end there and keeps the start … | down `w`, `first words` and `mid` instead of `rst words` and `mid`; up nothing instead of `dle` and `thi` |
| a drag held while a line comes above goes on from the character it started at | `ove…` or `first words…` instead of `rst words…` |
| the open right-click menu stays, and its Copy copies the same line | the menu is closed |
| the word or line selected by a click stays selected in a text written from right to left, with a tab, … | `abo` or `above`, the line above |
| nothing is selected once the line of a selected edge is gone or the two edges' lines changed places … | `othe`, and the new line is marked |
| a drag of a scroll bar scrolls and keeps the selection, with the mouse and by touch | dots, other lines or nothing |
| a click on a bar's track and a right-click on a bar keep the selection, and no menu opens | nothing, or `.`; in the Undo Timeline the right-click opens the menu |

The tests for the review's fixes, run on the code as it was at the review. They fail in `expectNone` too:

| Test (same group) | Without the fix |
|---|---|
| a drag from the line above or below into a text written from right to left keeps its characters … | from above, in every view: `st words` and `אבג ` instead of `דהו` |
| a selection that a drag down ended on an empty line, and one that a drag up took over it, stays … at every zoom | nothing after the drag down, unified without the part gutter at zoom 1.1 |
| a drag held past the bottom edge while a line comes above scrolls on from the character it started at | Flutter's assertion `currentSelectionStartIndex < selectables.length` (`selectable_region.dart:3352`) in every view, each side |
| a press on a bar, with either button, closes the open right-click menu | the menu is still open in every view |

The follow-up review ran the tests of this group again on the code from before this run: every test of the first table failed. It also took single steps out of the code, one at a time, and ran the group each time. Each step has a test that fails without it:

| Step taken out | Test that fails |
|---|---|
| the start edge moves on to the copy's side (`_holdEdges`) | "side by side, a selection keeps its first and its last line …": `one`, `two` and `thr` instead of `two` and `thr`. The test was extended for it |
| the end edge does so | the same test, from a drag up |
| the stored points go when an end's line is gone (`handleClearSelection` in `_putEdges`) | "a drag held while the line it started in goes …": `her`, `second words` and `thi`. New test |
| the lines between the ends go back in the drag's direction (`_select`) | "once a line came above a selection dragged down or up, a ⇧-click …": `mid` instead of `dle`. New test |
| a stored point moves with the scroll of its own side (`_shown`) | "side by side with the sides apart, a selection from left text right of the middle …" (another group): nothing instead of `klmn…`. It had lost this check, since a reload no longer sends the points again, and got a press held while the right side scrolls |
| the other steps: `_changing`, the microtask, `pending`, the geometry while the edges are out, `startsLeft`, `_holdEdges` and `didReceiveSelectionBoundaryEvents` after the edges are back, `_held` from the last event, the point of an empty line, the whole range of an edge, the check of the range, the check of the ends' order, `layoutDidChange` after a clear, the recognizer and `removeAny` of a bar | one to 22 tests of the group |

These tests passed on the code as it was at the first review and came with it as guards. The follow-up review saw each of them fail with the step in the last column taken out:

| Guard | On the code before this run | Fails without |
|---|---|---|
| in a text of both writing directions, or with a zero-width space inside, … | fails | the check of the range: `ab\u{200B}` instead of `ab` |
| the open right-click menu closes when the selected line is gone | passes | `layoutDidChange` after a clear |
| a word or line selected by a click stays selected while the part gutter goes and comes back with the new lines | fails | `_holdEdges` after the edges are back; also `_held` from the last event |
| a ⇧-click selects from the character clicked before a line came above, and ⌘A takes in a line that comes in the middle | fails | `didReceiveSelectionBoundaryEvents`; also `_changing` |
| unified, selected changed rows copy by the block they are in now, … | passes | the copy's read of the block from the line's current widget, with the block kept from the registration instead |
| a selection holds what lies between its ends now: … | fails | the microtask |
| the new `expect(before, isNotNull)` in "… stays selected in a text written from right to left, with a tab, …" | the test fails | it guards the test against two empty copies; the test itself fails without the microtask |

From the first pass:

- Two new tests pass on the old code as well and only guard it. "Where the content fits, a triple click on the gutter of the vertical bar selects the line there" fails when an inactive bar takes the press. "… stays selected while only the marks of its changed words change" fails without `_held` from the last event.
- `zs_scroll_area_test.dart`, "a click, a right-click and a drag stay the bar's: …": without the recognizer it fails at line 756, `Expected: empty`, `Actual: ['click', 'right-click', 'drag']`.
- The five tests of `diffLineAfter` are for a new function, so they have no run without it.

## Auto Run Result

Status: built

**Summary:** Both items are real and fixed. A selection in a diff keeps its two ends at their characters when the diff's lines change, and a press on a scroll bar no longer reaches the selection.

1. The selection of a double or triple click gets shorter, changes sides or disappears when lines are added or the number column gets wider: **fixed**. The cause was the one the item names. The delegate now keeps each end by the text of its line and the characters selected in it, finds the line again after the change, and selects the same characters. All measured cases of the item have a test that failed before, and so has the long left line, which the item had only read in the code. Nothing is selected, and ⌘C leaves the clipboard alone, where the line of an end is gone, where it lies between two changes and another line there has or had the same text, or where the lines of the two ends changed places.
2. A press on the scroll bar clears the selection: **fixed**, in `ZsScrollArea` and so for every scroll area of the app. The cause was the one the item names: the bar lies inside the `SelectionArea`. Each bar now takes its press for itself, with the mouse and by touch, and closes an open right-click menu as any press outside a menu does.

**Files changed:**

- `app/lib/src/features/graph/diff_selection_scope.dart` -- the delegate keeps, finds and puts back the ends of the selection
- `app/lib/src/features/graph/diff_line_selection.dart` (was `diff_change_row_selection.dart`) -- `DiffLineSelection` around every selectable text, and `diffLineAfter`, which finds a line again
- `app/lib/src/features/graph/diff_selection_content.dart`, `inspector_diff_hunk.dart`, `inspector_diff_view.dart` -- every selectable text of the diff registers through `DiffLineSelection`; five containers without a use are gone
- `packages/zanshin_ui/lib/src/controls/zs_scroll_area.dart` -- a press on a bar is the bar's alone and closes an open right-click menu
- `app/test/features/graph/inspector_diff_view_test.dart`, `diff_line_selection_test.dart` (was `diff_change_row_selection_test.dart`), `packages/zanshin_ui/test/controls/zs_scroll_area_test.dart` -- the tests
- `_bmad-output/implementation-artifacts/design_system/`: `components/content/DiffView.prompt.md`, `components/controls/ScrollArea.prompt.md`, `readme.md` -- both rules and the log entry

The follow-up review changed three of them: tests in `inspector_diff_view_test.dart`, the comment of `diffLineAfter` in `diff_line_selection.dart`, and the bullet "Selecting" in `DiffView.prompt.md`. The app behaves as it did before that review.

**Follow-up review, this pass:** 40 findings of six lenses, and one found while verifying them. None led to a change of the app's behaviour.

- Patched: 6 entries.
  - Medium, 4, all gaps in the tests: an end over the other side's cell, for both ends and directions; a held drag whose first line goes; a press held while the right side scrolls, with two stale comments; the direction of the lines between the ends after a drag up.
  - Low, 2, both in the card, one also in the comment of `diffLineAfter`: which selections go, and that a scroll bar lies over the rows.
- Deferred: 2 findings. One is new: when the code font or its size changes while text is selected in a diff, the selection moves to other characters or goes (medium, the same before this run; the entry names a small fix that worked when tried). The other was deferred in the first review: a press on a scroll bar takes the focus of a text field.
- Rejected: 25 findings, with their reasons in the triage log.
  - False, 12: lines of mixed writing directions between the ends, and a line menu around the diff, both measured; numbers that could be selected outside the scope; the mode note's paragraph; the two sources of a text's side; the import of two files in each other; an equal line of another kind; a word in an edited line; the copy of a block that grew; rules that the intent does not spell out; the length of the card's bullet.
  - Low and not worth the fix, 13: a held drag whose start line goes scrolls on until the release; one frame without marks; a word drag held during a reload; the line break at the end of a copy, measured and lost in plain Flutter too; the outer 2 px of a bar; a text that occurs several times between two changes; the diff that the Undo Timeline takes off the screen; and tests of cases that take a tested path or that the gate runs elsewhere.

**First review:** 40 findings of six lenses, and one found while verifying them.

- Patched: 14 entries.
  - Medium, 7: other characters in the copy after a drag into a right-to-left text, with the check and tests for it; an edge that a held auto-scroll drag sends during the change; an empty line at 110 % zoom; the right-click menu that stayed open at a press on a bar; the `BuildContext` in the delegate; two missing tests (a plain click, and whole change rows).
  - Low, 7: the card's wording about the ends; the containers without a use; comments; four additions to the tests.
- Deferred: 2 entries. A press on a scroll bar takes the focus of a text field away, as in the editor of the Config file page (medium, older than this run and not one of the two items). A ticket note names a class that is gone (low, the new text is in the entry). Neither needs a decision of Ralph's.
- Rejected: 18 findings, with their reasons in the triage log.
  - False, 11: the cost of a reload, measured; wider numbers without a new text, measured; the gap that a reload closes; the copy of a block that grew; the import of two files in each other; and six about the scope of the change or about this plan.
  - Low and not worth the fix, 7: tests of more bars and of cases that take a tested path; a drag by word that is held during a reload; a text that occurs several times between two changes in one reload.

**Another follow-up review:** not recommended. This pass patched 0 high, 4 medium and 2 low entries, and none of them changed how the app behaves. The risk that the first review named is checked: the code that puts the ends back was read again, every step of it that was taken out made a test fail, and the held drag has the test it lacked.

**Verification:** the checks and their outcomes are above. The full gate was not run (gate rule of the loop). The design system is not published; the loop does that after its gate.

**Residual risks:**

- The app's own reload was not run. The tests change the diff of the mounted view, with the part gutter going and coming back as in the app.
- A word in a line of mixed writing directions, or beside a zero-width space, may lose its selection when the lines change. It never becomes another one.
- Side by side, a drag on the right side into a right-to-left line selects nothing in it, also without a change of the lines. Plain Flutter selects wrongly in such drags too. It was not run on the code from before this run.
- After a drag up that ends exactly behind the last character of a line, the copy begins with an empty line. Once the lines change, that empty line is missing from the copy. The same holds for the line break at the end of a copy, when the drag's last move took the pointer to the start of a line.
- A change of the code font or its size while text is selected in a diff still moves the selection or clears it. It is deferred, see above.

**For the loop, in the catalogue, light and dark:**
- `graph/inspector-diff/pinned-numbers-scrolled-right`: click three times on the number of line 2, then drag the scroll bar to the left. Line 2 is marked and no other.
- `graph/inspector-diff/word-marks`: click three times on a line's number. That line is marked and no other.
- `controls/scrollarea/state-matrix` and `controls/scrollarea/interactive`: the bars look and scroll as before.

**For Ralph, only in the whole app:**
- Select a line of a diff of the working copy, add a line above it in an editor, and return to Zanshin. The same line is selected, and ⌘C copies it.
- Select a line below a gap row, then open the gap. The same line stays selected.
- Select a line, then change or remove that line in the editor. Nothing is selected, and ⌘C leaves the clipboard alone.
- In a diff of the Undo Timeline, right-click a selected word, then press the diff's scroll bar. The menu closes and the word stays selected.
