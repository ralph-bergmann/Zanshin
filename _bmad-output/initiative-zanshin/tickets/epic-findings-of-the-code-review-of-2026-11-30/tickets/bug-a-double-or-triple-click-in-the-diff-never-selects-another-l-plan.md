---
title: "A double or triple click in the diff never selects another line's text"
type: bugfix
ticket: '131'
created: '2026-12-19'
status: built
baseline_revision: 'c700026a4f21b23a2d237ec6bd484a3be7a0dc67'
route: full
route_source: auto
risk: low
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
warnings: [oversized]
deferred:
  - summary: >-
      In the diff, a triple click on a line's number, or on the blank left of a text that is scrolled sideways, loses
      part of the line or the whole line when the pointer moves more than 2 px during the third press.
    evidence: |-
      Measured with a temporary widget test on 2026-12-19. The line `0123456789 word`, scrolled right by 40: three still
      clicks on its number copy the whole line; with 4 px of movement in the third press, Copy gives "456789". The code
      before this ticket does the same. On the number of a line out of view the moved click selects nothing (before: text
      of the neighbour line). Without a sideways scroll the line stays selected.
      Cause: the movement is a drag that goes on by paragraph. `_dispatchShown` moves its edge to the shown span and
      sends it without its granularity, so it goes by character.
      Left open because the ticket says that drags must not change. A fix must keep the granularity of an edge that goes
      by paragraph, and say what a drag over the numbers then selects.
    location: >-
      app/lib/src/features/graph/diff_selection_scope.dart, `_dispatchShown`
    severity: medium
  - summary: >-
      In the diff, the selection of a double or triple click gets shorter, changes sides or disappears when lines are
      added to the diff or its number column gets wider, as after a reload or an opened gap.
    evidence: |-
      Measured with a temporary widget test on 2026-12-19: triple-click a line, then show the same diff with a tenth
      line, so that the numbers get a second digit. `short` becomes "sho" unified and "shor" side by side. Side by side,
      a long right line scrolled so that its start lies left of the middle loses its first word. The code before this
      ticket does the same in these cases. A short right line scrolled out of view, which a triple click can select
      since this ticket, loses its selection, and Copy gives nothing.
      Cause: the delegate stores a click's edges as points and sends them again in `didChangeSelectables`, where the
      point decides the text and the side. A left line longer than its cell should lose its hidden end for the same
      reason (read in the code, not measured).
      A fix must tie the stored edges to the text and the character, not to the point.
    location: >-
      app/lib/src/features/graph/diff_selection_scope.dart, `_selected`, `updateLastSelectionEdgeLocation`,
      `didChangeSelectables`
    severity: medium
    resolved: >-
      2026-12-19 — fixed (plan-14-131-closing-run, commit 84a5bcf0): the delegate keeps each end of the selection by the
      text of its line and its characters, and finds that line again after the change.
  - summary: >-
      In the diff, a press on the horizontal scroll bar clears the selection, so a line selected by a triple click is no
      longer selected after one drags the bar to see it.
    evidence: |-
      Found in the visual check of the follow-up review and measured with a temporary widget test on 2026-12-19: a
      triple click selects the line `short`, then the bar is dragged by 30 px, with a mouse and with a touch. The diff
      scrolls, and the selection is gone. The code before this ticket does the same; there ⌘C even emptied the
      clipboard. Moving the diff itself keeps the selection (seen in the catalogue, with a touch). On the Mac a scroll
      bar never changes the selection.
      Likely cause, read in the code and not measured: the scroll bar lies inside the `SelectionArea`, so the press on
      it is also a click on the diff.
    location: >-
      app/lib/src/features/graph/inspector_diff_view.dart, `_DiffSelection`, around the diff's `ZsScrollArea`
    severity: medium
    resolved: >-
      2026-12-19 — fixed (plan-14-131-closing-run, commit 84a5bcf0): each bar of `ZsScrollArea` takes its press for
      itself, so the press no longer reaches the selection.
---

<intent-contract>

## Intent

**Traces:** R5 (BUG-01 to BUG-08 of the ticket)

**Problem:** In the diff, a double click selects the word under the pointer and a triple click the line. Beside a short line, and on a line whose text is scrolled out of view, the click selects nothing or text of another line, because Flutter gives it to the first text whose rect holds the point, else to the nearest text.

**Approach:** The diff's selection finds the line by the row or cell under the pointer and gives the click to that line's text alone. Where there is no line, or no word of it shows, nothing is selected.

## Boundaries & Constraints

**Always:**
- The fix is in the diff's selection delegate (AD-10: no state moves into widgets) and works at every window zoom.
- Drags stay as they are, also a drag that goes on from a double or triple click, and so do clicks on a text that shows.
- What Copy gives for a selection stays. An empty line still copies as an empty line.
- A click on a conflict header stays as it is.
- A right-click sends the same event as a double click on the Mac: it must not fail where nothing is selected.
- Each regression test is seen failing first, at the level of the defect: real mouse clicks on `InspectorDiffView`, then ⌘C.

**Never:**
- Scroll to the selected text.
- Change the rows' widgets, look, pointers or keyboard behavior.
- Run the full gate (`cargo make test`, `test-full`, `coverage`).
- Edit the ticket or the epic file, or publish the design system.

## I/O & Edge-Case Matrix

"Layouts": unified, and side by side with the sides together and apart.

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| BUG-01, 05 | Long left, short right line | Side by side, together and apart; triple click right of the right text | Copy gives the right line | None |
| BUG-01, 02, 05 | Short line between two long ones | All layouts, each cell; triple and double click far right of its text | Copy gives the short line; its last word | None |
| BUG-01, 03, 05 | `ab` between two long lines, scrolled until nothing of `ab` shows | All layouts, each cell; triple and double click on its number and its blank | Copy gives `ab`; nothing | None |
| BUG-04, 05 | Empty cell, fold row | Side by side, an empty cell on either side, also beside a long line; a fold row in all layouts; double and triple click | Copy gives nothing | The clipboard keeps its text |
| BUG-01 | Empty line between two lines with text | All layouts; triple click | Copy gives no text of a neighbour | None |
| BUG-01 | Line without its newline | Triple click on the marker row under it, all layouts | Copy gives that line | None |
| Invariant | Double click on nothing, then a drag | Press held on an empty cell, dragged over text of its side | The drag selects from the press | None |

</intent-contract>

## Code Map

- `app/lib/src/features/graph/diff_selection_scope.dart` -- `_DiffSelectionDelegate`, the place of the fix:
  - `dispatchSelectionEvent`: after a word or line click it sets `startsLeft` by the selected text's side.
  - `dispatchSelectionEventToChild`: its branch for clicks (`SelectionResult.next`) passes a click on past a long left text. It is dead once the line's own text gets the click. Its branch for edges stays.
  - `_dispatchShown`, `_shownAt`, `_spanAt`: an edge, a word click or a line click outside the shown span moves to the span's edge; after a moved word click, an edge cuts the hidden part of the word. Only the line click's part becomes needless.
  - `_leadAt`, `_onLeftSide`: the row or cell under a point, and its side. `_rights`: the right side's texts. `_pastEnd` computes a text's global rect.
- `app/lib/src/features/graph/diff_text_lead.dart` -- marks a unified row and a side-by-side cell. An empty cell, a gap or fold row, the part gutter side by side (`_Lead`), the mode note and the blank below the last line have none. A unified marker row ("No newline at end of file") has one, but no selectable text.
- `app/lib/src/features/graph/inspector_diff_hunk.dart` -- read only. An empty line shows `emptyLineStandIn` (width 0). Unified change rows register through `DiffChangeRowSelection`, whose box is the text's size.
- Flutter, read only: `packages/flutter/lib/src/widgets/selectable_region.dart` -- `_handleSelectBoundary` (2988), `StaticSelectionContainerDelegate.handleSelectWord` / `handleSelectParagraph` (2264), `didReceiveSelectionBoundaryEvents`, `_handleRightClickDown` (1054), `_copy` (1588, writes an empty string for a collapsed selection).
- `app/test/features/graph/inspector_diff_view_test.dart` -- group "Story 10.52: …" (3503) with `drag`, `copy`, `click`, `_ZoomedDiff`. Neighbouring tests, which must stay as they are: 3838, 4244, 4257, 4274, 4342, 5048, 5867, 6187, 6242.
- `_bmad-output/implementation-artifacts/design_system/components/content/DiffView.prompt.md` -- the card; it has no rule about selecting yet.

## Tasks & Acceptance

**Execution:**
- [x] `app/test/features/graph/inspector_diff_view_test.dart` -- add widget tests for every row of the matrix, in the macOS variant, and run them on today's code first. Name every failing case in the failure, as the tests at 6187 and 6242 do. Note a case that passes on today's code as a proof of no change (BUG-08).
- [x] `app/lib/src/features/graph/diff_selection_scope.dart` -- let the delegate give a word or line click to the text of the line under the pointer, as in the Design Notes, and remove what that makes needless -- one rule replaces the special cases.
- [x] `app/lib/src/features/graph/diff_text_lead.dart` -- correct the doc comment where it describes line clicks.
- [x] `_bmad-output/implementation-artifacts/design_system/components/content/DiffView.prompt.md` -- add one point "**Selecting**" with the rules BUG-01 to BUG-04 for both layouts, in the card's style (run the `humanizer` skill only if it grows past one paragraph).

**Acceptance Criteria:**
- BUG-01: WHEN the user triple-clicks a line's row or cell, the diff shall select that line.
- BUG-02: WHEN the user double-clicks right of a line's text, the diff shall select that line's last word.
- BUG-03: WHEN the user double-clicks the number or the blank of a line whose text is scrolled out of view, the diff shall select nothing.
- BUG-04: WHEN the user double- or triple-clicks an empty cell or a fold row, the diff shall select nothing.
- BUG-05: BUG-01 to BUG-04 shall hold unified and side by side, with the sides scrolled together and apart.
- BUG-06: The card `DiffView` shall state these rules in a point "Selecting".
- BUG-07: New tests shall fail without the fix and pass with it, for each case of the matrix.
- BUG-08: IF a reproduction passes on today's code, THEN the implementer shall record the proof in the Implementation Notes.

## Implementation Notes

The fix follows the Design Notes. It differs from them, or adds to them, in these points:

- **The mode note right of the middle, side by side:** the Design Notes give a click there to no text, because the note is a left text. Today a double click on the note's last word "changed" selects nothing for the same reason. The note is one text over both sides, so every click at its height now goes to it.
- **A right-click where no word shows** (no line, an empty line, or a number beside a text out of view) keeps the selection. Only a collapsed selection collapses again at the click. A double click's first click has collapsed it already, so a double click there still selects nothing.
- **A click that does not change the text under it** leaves the edges and the start side alone, so a right-click in a selection keeps its side.
- **⌘C without selected text** leaves the clipboard alone, also after a drag that selects no character. The copy checks the texts that are left on the start side, not the delegate's status: side by side the hidden side can make that uncollapsed.
- **A line click goes to the line's text as it is.** Flutter clamps the point to the text by itself, so only a word click is moved into the text's shown part.
- **The card says "gap row"** for the fold row too, as `DiffHunk.prompt.md` does.
- **The test helper `click`** moved up to the group "Story 10.52: …", so the new tests can use it. The neighbouring tests are unchanged.

Cases that pass on today's code (BUG-08), seen in the run without the fix:

- A held right-click: 54 of 88 cases pass. On a text inside a selection, on a word or the number of another line, and side by side on an empty cell, all pass. On a number in the selection all fail. (A quick right-click on a line never reaches the delegate: the line menu takes it.)
- A right-click without a line menu and with nothing selected: 12 of 22 cases pass, all on a word and on the number of a line that shows. On the number of a line out of view the menu opens without Copy, and ⌘C then gives "". On an empty cell no menu opens.
- A drag that goes on from a double click beside a line just scrolled out of view copies no hidden character: all 10 cases.
- The mode note: 18 of 30 cases pass. The 12 on "changed" and right of it, side by side, fail (see above).
- The part gutter beside a left line selects in that line: all 4 cases. Beside an empty left cell the 4 cases fail.
- A triple click on an empty line's blank, or at the left end of its slot, gives no text of a neighbour. At the right end of the slot it gives the long line above (unified, and the left cell). The double click at each of these places emptied the clipboard, so every case fails for that.
- A triple click on the marker row side by side gives the line for the two long lines, and unified for the first one at 125 %. In each of these cases another click fails.

## Plan Change Log

## Review Triage Log

### 2026-12-19 — Review pass

"Probe" is a temporary widget test that ran on the new and on the old delegate. It is not in the commit.

- verdicts: 46 findings — high 0, medium 14, low 26, false 6, maybe-false 0
- findings:
  - `[medium]` `[patch]` (blind-hunter) A right-click on an empty cell inside a selection loses the selection — probe: kept before, gone after the change. Where no word shows, an uncollapsed selection now stays.
  - `[medium]` `[patch]` (blind-hunter) A right-click in a selection pressed beside a text flips it to the other side — probe: "gone, thir" became "first one", also on the old code. `_selected` now leaves the edges and the side alone when the click changes nothing.
  - `[medium]` `[patch]` (blind-hunter) Copy can still empty the clipboard side by side — probe: a drag from a left line's end to the next line's start gave "". The check now looks at the texts left after the side filter.
  - `[medium]` `[defer]` (blind-hunter) After a triple click on a hidden right line the stored edges carry the wrong side — probe: one more line drops the selection. The old code loses long right lines the same way; the fix is a new way to store edges.
  - `[low]` `[reject]` (blind-hunter) A double click beside a text can select nothing when the slot's edge cuts a word's first or last character — real by reading, the same in the old code; it needs that one character at the edge, and the fix adds a search for the next word.
  - `[low]` `[patch]` (blind-hunter) The doc comment of `_UnifiedRow` still gives the old rule — corrected.
  - `[low]` `[patch]` (blind-hunter) The card leaves out the common cases — the point "Selecting" now has them.
  - `[low]` `[patch]` (blind-hunter) "Last word" is not true for code that ends in punctuation — the card names `foo();` and `;`, and a test line ends in `();`.
  - `[low]` `[patch]` (blind-hunter) No test for the conflict header on the new path — added; the behaviour was right in the probe.
  - `[low]` `[patch]` (blind-hunter) Drags that go on from the new clicks are hardly tested — two tests added. A drag from the number selects nothing by design.
  - `[false]` `[reject]` (blind-hunter) The "selects nothing" tests would also pass if ⌘C never reached the diff — without the fix the same ⌘C copied text in these tests (48 of 48 and 100 of 104 cases), so it does reach the diff.
  - `[medium]` `[patch]` (edge-case-hunter) A right-click in a selection pressed right of a left line's text switches the side — same defect and fix as above.
  - `[low]` `[reject]` (edge-case-hunter) A right-click on the other side's word, level with the selection, does not select that word — true in the probe, on the old code too. Copy still gives what is highlighted, and the line menu has no entry that uses the selection. Not worth another branch.
  - `[medium]` `[patch]` (edge-case-hunter) A drag from a left line's blank into the right cell empties the clipboard — probe: "" when the pointer moves in one step. Same fix as above.
  - `[low]` `[reject]` (edge-case-hunter) The slot's edge cuts a word's last letter past its middle — the same as the blind hunter's finding.
  - `[low]` `[reject]` (edge-case-hunter) A word that is cut at both edges keeps its hidden end — real by reading, the same in the old code; it needs a word wider than the slot.
  - `[medium]` `[defer]` (edge-case-hunter) A triple click left of the text loses the line when the pointer moves over 2 px — probe: "456789" is left of the line, on the old code too. It is a drag, and the ticket says that drags must not change.
  - `[medium]` `[defer]` (edge-case-hunter) Lines added after a triple click cut the selection or flip its side — probe: "short" becomes "sho", on the old code too.
  - `[medium]` `[patch]` (edge-case-hunter) A right-click on a gap row or an empty cell loses the selection — same defect and fix as above.
  - `[low]` `[reject]` (edge-case-hunter) A line with a carriage return or a form feed inside is selected only in part — true in Flutter's source (`isLineTerminator`), the same in the old code. A line's own `\r\n` is stripped, so only rare files have such a line.
  - `[medium]` `[patch]` (verification-gap) No test right-clicks outside an existing selection — added: on a word of another line, on either side, and on no line.
  - `[medium]` `[patch]` (verification-gap) No test changes the lines between a click and its copy — added for lines in full view; it fails when `didReceiveSelectionBoundaryEvents()` is dropped. The cases that were wrong before are deferred.
  - `[medium]` `[patch]` (verification-gap) The right-click test's number is the empty line's — cases on the number of a line with text added, also scrolled. The triage found more: the quick click never reached the delegate, because the line menu wins it. The test now holds the press for 150 ms.
  - `[medium]` `[defer]` (verification-gap) A right line whose start is left of the middle loses its selection when a line is added — probe: confirmed. Same entry as above.
  - `[medium]` `[defer]` (verification-gap) A left line longer than its cell is cut to its shown part when a line is added — read in the code, not measured. Same cause and entry.
  - `[low]` `[reject]` (intent-alignment) No new test looks at the highlight — the visual check shows the highlight in both themes, and Copy gives what the highlight shows.
  - `[low]` `[patch]` (intent-alignment) "Apart" is tested only at equal offsets — the helper now scrolls the other side 9 px more.
  - `[low]` `[patch]` (intent-alignment) A click beside a conflict header follows the new rules, without a test — before, it selected the neighbour line, which the ticket forbids. Test added.
  - `[false]` `[reject]` (intent-alignment) Copy after a single click no longer writes an empty text — a click selects nothing, so no selection's copy changes. Tested now.
  - `[false]` `[reject]` (intent-alignment) A drag over a line break alone no longer copies the line break — the old code copied "" there, not a line break (probe).
  - `[low]` `[patch]` (intent-alignment) The card does not mention the right-click — added.
  - `[low]` `[patch]` (intent-alignment) The card does not mention the part gutter, the marker row and the mode note — the gutter is added. The marker row belongs to its line's row or cell, and the note is plain text.
  - `[low]` `[patch]` (intent-alignment) No "last word" case ends in punctuation — added.
  - `[low]` `[reject]` (intent-alignment) The fold row is clicked only at its centre — `_lineAt` looks only at the height there, as on a gap row, which is clicked at two places.
  - `[false]` `[reject]` (intent-alignment) Some new tests are guards, not reproductions — all but one fail on the old code, and that one fails when its line is changed (Witnesses).
  - `[false]` `[reject]` (intent-alignment) The ticket's Notes hold no proof for BUG-08 — a run must not edit the ticket; the proof is in the Implementation Notes.
  - `[false]` `[reject]` (intent-alignment) The patch does not show the check in the app — it is under Verification. The run may start only the catalogue.
  - `[low]` `[patch]` (project-rules) The card leaves out the part gutter — added.
  - `[low]` `[patch]` (project-rules) The design system's readme has no Sync line — added.
  - `[low]` `[patch]` (project-rules) No test drags on from a double click on a line out of view — added; it fails in all 10 cases with `at = click`.
  - `[low]` `[patch]` (project-rules) No test clicks beside a short conflict header — added.
  - `[low]` `[patch]` (project-rules) The comment in `_spanAt` gives a reason that is no longer true — corrected.
  - `[low]` `[patch]` (design-and-wording) The card leaves out the first word and the cut word, and "last word" is not always true — corrected.
  - `[low]` `[patch]` (design-and-wording) The card leaves out the part gutter — added.
  - `[low]` `[patch]` (design-and-wording) The doc comment of `_UnifiedRow` still gives the old rule — corrected.
  - `[low]` `[patch]` (design-and-wording) The design system's readme has no Sync line — added.

### 2026-12-19 — Review pass (follow-up)

"Probe" is again a temporary widget test that ran on the new and on the old delegate. It is not in the commit.

- verdicts: 41 findings — high 0, medium 6, low 26, false 9, maybe-false 0
- findings:
  - `[low]` `[patch]` (blind-hunter) "The first word shown" is wrong for an indented line — probe: a double click on the number of `    foo(bar);` selects the four blanks, on the old code too. The card now says so.
  - `[low]` `[patch]` (blind-hunter) A right-click on the number or beside the text of another line replaces a selection, and the card says it stays — true, and the same on the old code. The card now has the rule, and the right-click test the case.
  - `[false]` `[reject]` (blind-hunter) ⌘C after a triple click on an empty line puts "" on the clipboard — the intent asks for it: "An empty line still copies as an empty line".
  - `[low]` `[patch]` (blind-hunter) A word wider than its slot keeps hidden characters, and two texts deny it — the behaviour is as before (carried: rejected in the first pass). The card and the doc comment of `DiffTextLead` now speak of the edge beside the pointer only.
  - `[low]` `[reject]` (blind-hunter) A double click beside a text selects nothing when the slot's edge cuts a word's first or last character — carried: it needs that one character at the edge, and the fix adds a search for the next word.
  - `[false]` `[reject]` (blind-hunter) `_lineAt` can fall back to the text of another line — every row with a lead registers a text of its own, an empty line its stand-in. Only the unified marker row has none, and there the line above is wanted.
  - `[low]` `[patch]` (blind-hunter) `_noteAt` has no test for a click beside the note, and returns any text at that height — the mode-note test now clicks right of the note, in its box and in the padding. No other text stands without a lead.
  - `[low]` `[reject]` (blind-hunter) `_lineAt` runs the hit test twice — once per click, so nobody notices. Merging the two needs another return value.
  - `[medium]` `[patch]` (blind-hunter) No test right-clicks in a diff without a line menu or in an unbounded one, and Copy in Flutter's menu may do nothing — test added. It finds Copy only where a word gets selected. After a drag side by side that selects no character, the menu can still offer a Copy that does nothing (read in the code). That is rare and not worth a branch.
  - `[low]` `[patch]` (blind-hunter) The design documents do not say what ⌘C does without a selection — added to the card.
  - `[low]` `[patch]` (blind-hunter) The known limits do not show in the code, and one test's title claims more than it tests — the title now says "a line in full view". The limits are in `deferred`.
  - `[low]` `[patch]` (blind-hunter) The conflict-header test does not look at the word of a click left of the text — it now expects `<`.
  - `[medium]` `[defer]` (edge-case-hunter) A long left line selected by a triple click is cut when lines are added — carried: second deferred entry.
  - `[medium]` `[defer]` (edge-case-hunter) The stored edges of a right line can name the left side — carried: second deferred entry.
  - `[low]` `[reject]` (edge-case-hunter) A right-click on the other side's word, level with the selection, does not select that word — carried: the same on the old code, and Copy gives what is highlighted.
  - `[low]` `[reject]` (edge-case-hunter) When the pointer moves from a word to an empty cell between the presses of one series of clicks, the word stays selected — probe: "first" stays; the old code gave "first words". It needs a quick move to another cell within the double-click time, and the fix adds a parameter.
  - `[low]` `[reject]` (edge-case-hunter) A word that is cut at both edges keeps its hidden end — carried: it needs a word wider than the slot.
  - `[low]` `[reject]` (edge-case-hunter) Beside a fully shown Hebrew or Arabic text a double click selects nothing — probe: nothing on both sides; the old code gave a word of the neighbour line or "". Rare in code, and the fix adds a guard for the writing direction.
  - `[low]` `[reject]` (edge-case-hunter) A line with a form feed or a carriage return inside is selected only in part — carried: rare files, the same before.
  - `[low]` `[patch]` (edge-case-hunter) On an indented line the card's "first word" is the indentation — the same as the blind hunter's finding.
  - `[false]` `[reject]` (edge-case-hunter) After `foo();` the last word is `;`, not a word — the Design Notes define "last word" as Flutter's word at the line's end, and the card gives this example.
  - `[medium]` `[patch]` (verification-gap) No test right-clicks with nothing selected, or without a line menu — the new menu test does both. With `_selectNothing` reduced to its `return`, it fails in 10 of 22 cases: no menu opens.
  - `[false]` `[reject]` (verification-gap) No test pins a line break at the start or the end of a copy — probe, in all six views on both codes: a drag from right of a line, or to the start of the next line, copies no line break. Flutter drops a text without a selected character at both ends.
  - `[low]` `[patch]` (verification-gap) No test clicks beside the mode note — added, as above. Its first form could not fail when `_noteAt` takes only clicks on the note's box; a click in the padding now does.
  - `[low]` `[patch]` (verification-gap) The comment of `_selectNothing` is wrong for a double click with ⇧ — probe: the first click extends the selection, and it stays, on the old code too. The comment now says so.
  - `[false]` `[reject]` (intent-alignment) What some drags copy has changed — carried: the old code copied "" there, measured again.
  - `[low]` `[patch]` (intent-alignment) Clicks beside a conflict header changed — carried: they selected the neighbour line, which the ticket forbids. The test now also checks the word left of the text.
  - `[false]` `[reject]` (intent-alignment) A right-click where no word shows keeps the selection, which the intent does not ask for — nor does it forbid it, and without this a right-click would lose a selection that stayed before. The card states the rule.
  - `[false]` `[reject]` (intent-alignment) "Last word" is read as the last segment, and trailing blanks have no test — probe: after `foo  ` the two blanks. The Design Notes say the same: what a double click on the last character selects.
  - `[false]` `[reject]` (intent-alignment) Right of a text that is out of view, a double click selects nothing instead of the last word — the Approach says so: "no word of it shows, nothing is selected".
  - `[medium]` `[patch]` (intent-alignment) A right-click with nothing selected is not tested — the new menu test.
  - `[medium]` `[patch]` (intent-alignment) The right-click is tested only with a line menu — the new menu test.
  - `[low]` `[patch]` (intent-alignment) The unbounded diff of the Undo Timeline is not tested — the new menu test shows the diff that way.
  - `[low]` `[reject]` (intent-alignment) The window zoom is tested only at 100 % and 125 % — the delegate computes in global coordinates, and the older tests of this group run at more zooms.
  - `[low]` `[reject]` (intent-alignment) The fold row is clicked only at its centre — carried: the same branch as the gap row, which is clicked at two places.
  - `[low]` `[reject]` (intent-alignment) The card does not mention the marker row, the conflict header and the mode note — carried: the first belongs to its line's row or cell, a header is a line, and the note is plain text.
  - `[false]` `[reject]` (intent-alignment) The diff does not show whether BUG-07 and BUG-08 hold — carried: the proof is under Witnesses and in the Implementation Notes.
  - `[low]` `[patch]` (project-rules) The card and the comment of `DiffTextLead` promise that no hidden character is selected, which is not true for a word wider than its cell — both corrected.
  - `[low]` `[patch]` (design-and-wording) On an indented line the number selects the indentation, not the first word — card corrected.
  - `[low]` `[patch]` (design-and-wording) Right of a text that runs on out of view, a double click goes by the last character shown, not by the line's last one — card corrected.
  - `[low]` `[patch]` (design-and-wording) "A right-click where no word shows keeps the selection" is wrong on a number beside a text that shows — card corrected.

Found in this pass without a reviewer:
- The check of the witnesses changed the delegate in 16 ways, one at a time. Two changes failed no test. One was the click beside the mode note, see above. The other was the point of a line click: the code moved it into the line's text, which Flutter does by itself. That code is removed.
- The visual check showed that a press on the diff's scroll bar clears the selection, as before this ticket: third deferred entry.

## Design Notes

- **Where to hook in:** override `handleSelectWord` and `handleSelectParagraph` in the delegate. There the texts are sorted and the geometry is updated afterwards. Both find the line's text, dispatch the event to it, and then do what Flutter's `_handleSelectBoundary` does: only if the text's geometry changed, clear every other text and set both selection indices. Then call `didReceiveSelectionBoundaryEvents()` and set `startsLeft` by `_rights`. If the geometry did not change, do none of this: a selection over several lines stays as it is when the user right-clicks in it.
- **The line of a click:** on a lead, the last text of the lead's side whose middle lies above the lead's bottom edge. That is its own text, and for a unified marker row the line above. On no lead, the text of that side whose rect holds the point's height (the mode note), else none. Unified there is one side only.
- **Part gutter, side by side:** it has no lead, but unified it belongs to the line's row. A click there goes to the left cell beside it, so both layouts act alike. An empty left cell gives nothing.
- **Nothing to select:** no line, or a word click on a line none of whose text lies in the shown span (an empty line included). The selection then collapses at the click, as a single click does. So a drag that goes on from it still selects. An uncollapsed selection stays, for a right-click: a double click's first click has collapsed it, unless ⇧ extended it.
- **Copy of a collapsed selection:** Flutter would write an empty string over the clipboard. "Nothing is selected" must leave the clipboard alone, so `getSelectedContent` returns null when every text left on the start side is empty. The delegate's status does not tell: side by side the hidden side can make it uncollapsed. A selected empty line holds its stand-in.
- **Cutting the hidden part of a word:** the cutting edge must lie at the height of the line's text, not of the click. A cell is taller than its text when a marker row stands in it or beside it.
- **"Last word"** is Flutter's word at the line's end: what a double click on the last character selects. After `foo();` that can be a punctuation mark.

## Verification

**Commands:**
- `cargo make test-app test/features/graph/inspector_diff_view_test.dart` -- expected: all pass, the new tests among them
- `cargo make test-app test/features/graph` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `dart format --set-exit-if-changed lib/src/features/graph test/features/graph` in `app/` -- expected: no change
- `cargo make test-app test/widgetbook/ds_manifest_parity_test.dart` (reads the design system) -- expected: all pass

**Manual checks:**
- In the catalogue, `graph/inspector-diff/pinned-numbers-scrolled-right` and `graph/inspector-diff/word-marks`, light and dark: three clicks on the number of a line scrolled out of view, and three clicks right of a short line, mark only that line.

**Outcomes (2026-12-19, implementation):**
- `cargo make test-app test/features/graph/inspector_diff_view_test.dart`: 203 pass (192 before, 11 new).
- `cargo make test-app test/features/graph`: 2028 pass.
- `cargo make --allow-private test-dart-analyze`: no finding. A first run had 17 findings, all in the new code; they are fixed.
- `dart format --set-exit-if-changed lib/src/features/graph test/features/graph`: no change.
- `cargo make test-app test/widgetbook/ds_manifest_parity_test.dart`: pass.
- The run repeated all five commands after the implementation: same results.
- Manual check in the catalogue, with Marionette (its clicks are touch, the tests use a mouse): pass.
  - `graph/inspector-diff/pinned-numbers-scrolled-right`, dark: a double click on the number of line 2, whose text is out of view, marks nothing. After a triple click there, scrolling back shows line 2 marked and no other line.
  - `graph/inspector-diff/word-marks`, light: right of line 11 of the second file, three clicks mark that line and two its last word, `;`.
  - The unselected pictures of both use cases look as before, light and dark.

**Outcomes (2026-12-19, after the review's fixes):**
- `cargo make test-app test/features/graph/inspector_diff_view_test.dart`: 208 pass (192 before, 16 new).
- `cargo make test-app test/features/graph`: 2033 pass.
- `cargo make --allow-private test-dart-analyze`: no finding.
- `dart format --set-exit-if-changed lib/src/features/graph test/features/graph`: no change.
- `cargo make test-app test/widgetbook/ds_manifest_parity_test.dart`: pass.
- Manual check in the catalogue again, with the themes swapped: pass. `word-marks`, dark: three clicks right of line 11 mark that line. `pinned-numbers-scrolled-right`, light: after three clicks on the number of line 2, scrolling back shows that line marked and no other.

**Outcomes (2026-12-19, follow-up review):**
- `cargo make test-app test/features/graph/inspector_diff_view_test.dart`: 209 pass (192 before, 17 new).
- `cargo make test-app test/features/graph`: 2034 pass.
- `cargo make --allow-private test-dart-analyze`: no finding. A first run had one, in the new test; it is fixed.
- `dart format --set-exit-if-changed lib/src/features/graph test/features/graph`: no change.
- `cargo make test-app test/widgetbook/ds_manifest_parity_test.dart`: pass.
- Manual check in the catalogue: pass.
  - `word-marks`, light: right of line 11 of the second file, three clicks mark the line and two its last word, `;`.
  - `pinned-numbers-scrolled-right`, dark: after three clicks on the number of line 2, moving the diff back shows that line marked and no other. After two clicks nothing is marked. Dragging the scroll bar instead clears the selection, as it does after a click on a text that shows: third deferred entry.

**Witnesses:** of the 17 new tests, run with `diff_selection_scope.dart` as at the baseline, 16 fail (193 pass). They stand in the group "a double or triple click selects only in the line under it". In brackets: failing cases of all cases. "Without …" names a change of the new code that makes the test fail.
- "side by side, a triple click right of a short right line beside a long left one selects the right line" (4 of 4): Copy gives null.
- "right of a short line between two long ones, a triple click selects the line, a double click its last word" (44 of 44): the triple click gives the long line above, in the right cell "".
- "right of a short changed line between two long ones, a triple click selects the line, unified its old and its new one, a double click its last word" (20 of 20): the same.
- "where a line's text is scrolled out of view, a triple click on its number or blank selects the line, a double click nothing" (88 of 88): the triple click gives the long line above, the double click text of both lines.
- "side by side, a double and a triple click on an empty cell select nothing, and the clipboard keeps its text; on the part gutter they select in the left cell beside it" (100 of 104): "between" of the line above, or "".
- "a double and a triple click on a fold row, a gap row or below the last line select nothing, and the clipboard keeps its text" (48 of 48): the long line above or below, or "".
- "a triple click on an empty line selects that line, a double click nothing" (66 of 66): at the right end the long line above; the double click gives "".
- "on the marker row under a line without its newline, a triple click selects the line, a double click its last word or, left of the text, the shown part of its first word" (16 of 16): the triple click gives "above …" or "between …", the double click text of two lines.
- "side by side, a drag that goes on from a double click on an empty cell selects text of its side from the press" (8 of 8): the selection starts at "words" of another line.
- "a held right-click in a selection or where no word shows keeps the selection, one on a word or the number of another line selects only the word" (34 of 88): on a number 10 and scrolled 10, on an empty line 4, unified on no line 2, side by side in a selection pressed right of the first line 8. With the delegate before the first review's fixes 18 fail: on no line 10, pressed right of the first line 8. It also fails without the early return of `_selectNothing` (20) and without the one of `_selected` (40).
- "without a line menu and with nothing selected, a right-click on a word or its line's number offers Copy for the word; where no word shows, the menu opens without Copy and nothing is selected" (10 of 22): on the number of a line out of view ⌘C gives "" (6), on an empty cell no menu opens (4). Without the collapse in `_selectNothing` the same 10 fail: no menu opens. Without the selection indices in `_selected` the 12 others fail: no menu opens on a word.
- "a selection without text puts nothing on the clipboard" (16 of 16): "". With the delegate before the first review's fixes 8 fail, the two drags side by side.
- "beside a short conflict header between two long lines, a triple click selects the header, a double click what one on its last or first character selects" (18 of 24): the long line above. Left of the text it passes.
- "a drag that goes on from a double click beside a line just scrolled out of view selects none of its hidden characters" (0 of 10). With `at = click` in `_selectNothing` all 10 fail: the copy starts with the hidden "b".
- "a drag to the next line that goes on from right of a short line starts in that line" (20 of 20): it starts in the long line above, in the right cell at "next".
- "a line in full view, selected by a triple click, stays selected when the diff gets one more line" (4 of 22): the removed line side by side gives "new two". Without `didReceiveSelectionBoundaryEvents()` in `_selected` all 22 fail: Copy gives null.
- "a double click on the mode note selects the word under it, right of the note its last word, a triple click the note" (12 of 30): "" on "changed" and at the two places right of it, side by side. When `_noteAt` takes only clicks on the note's own box, the 6 in the padding fail.

The other changed lines of the delegate have tests that fail without them, too, seen one by one: the side after a click (`startsLeft`), the click's height in `handleSelectWord`, the cut of a hidden word part and its way past the stored edges, the part gutter, the other texts that a click clears, the copy without text.

## Auto Run Result

Status: built

**Summary.** The diff's selection now finds the line of a double or triple click by the row or cell under the pointer and gives the click to that line's text alone. A triple click selects the line, also from its number or blank and while its text is out of view. A double click right of the text selects the last word. Where there is no line, or no word of it shows, nothing is selected. Two things changed with it:

- A right-click where no word shows keeps the selection. On the Mac it sends the same event as a double click.
- ⌘C leaves the clipboard alone when no text is selected. Before, a single click and ⌘C emptied it.

**Files changed:**
- `app/lib/src/features/graph/diff_selection_scope.dart`: the fix.
- `app/lib/src/features/graph/diff_text_lead.dart`, `app/lib/src/features/graph/inspector_diff_hunk.dart`: doc comments only.
- `app/test/features/graph/inspector_diff_view_test.dart`: 17 new tests.
- `_bmad-output/implementation-artifacts/design_system/components/content/DiffView.prompt.md`: the point "Selecting".
- `_bmad-output/implementation-artifacts/design_system/readme.md`: a line under "Sync".

**Follow-up review.** 41 findings from six reviewers. The behaviour did not change in this pass.
- Patched: 20 findings in 9 entries, one of them medium and eight low.
  - Medium: no test right-clicked with nothing selected or without a line menu, as in the Undo Timeline. The new test does, with the diff at its lines' height. The code was right.
  - Low: the card on indented lines, cut words, right-clicks and ⌘C; the comments of `DiffTextLead` and `_selectNothing`; clicks beside the mode note; the first word of a conflict header; a right-click on another line's number; one test title.
  - The check of the witnesses added one thing: needless code in the line click, removed.
- Deferred: 2 findings, both carried, in the entry about lines that are added after a click. One new entry comes from the visual check, not from a reviewer: a press on the diff's scroll bar clears the selection, as before this ticket.
- Rejected: 19 findings. Their reasons, one by one:
  - Rejected before and still the same, seven: a word cut at its first or last character; a word cut at both edges; a right-click on the other side's word; a form feed or carriage return inside a line; the fold row clicked only at its centre; the card without the marker row, the header and the note; what some drags copy.
  - The hit test runs twice per click: nobody notices.
  - A quick move from a word to an empty cell between two presses keeps the word: rare, and the fix adds a parameter.
  - A double click beside a Hebrew or Arabic text selects nothing: rare in code, and the fix adds a guard.
  - Only two zooms: the delegate computes in global coordinates.
  - False, eight: an empty line copies as an empty line because the ticket says so; every line has a text of its own, so a click cannot reach another line's; `;` is the last word by definition; trailing blanks are the last word in the same way; no copy starts or ends with a stray line break (measured); a right-click may keep the selection; right of a hidden text nothing is selected by the Approach; the proofs for BUG-07 and BUG-08 are in this plan.

**First review.** 46 findings from six reviewers.
- Patched: 28 findings in 12 entries, five of them medium and seven low. Medium: a right-click on an empty cell lost the selection; a right-click could flip the side; an empty copy side by side; the right-click test proved nothing on a line; no test added a line after a click. Low: the card, the Sync line, two comments, the tests for the conflict header, for drags that go on, and for the offsets and the last word.
- Deferred: 5 findings in 2 entries, both medium: a triple click whose third press moves, and a click's selection after lines are added.
- Rejected: 13 findings. Their reasons, one by one:
  - A word cut at its first or last character, reported twice: rare, the same before, and the fix adds a search.
  - A word wider than the slot keeps its hidden end: rare, the same before.
  - A right-click on the other side's word does not select it: the same before, and Copy still gives what is highlighted.
  - A line with a carriage return or a form feed inside: rare files, the same before.
  - No test looks at the highlight: the visual check does, and Copy gives what it shows.
  - The fold row is clicked only at its centre: the same branch as the gap row, which is clicked at two places.
  - False, six: ⌘C does reach the diff in the tests; a click is no selection; the old code did not copy a line break either; the tests are no mere guards; the ticket must not be edited; the check is in this plan.

**Follow-up review recommended:** false. The follow-up review patched no high entry, one medium and eight low ones.

**Verification.** All targeted checks pass after the fixes: 209 tests in the diff's file, 2034 in `test/features/graph`, the design system's parity test, no analyzer finding, formatting clean. The full gate was not run; the loop runs it at its end. Outcomes and witnesses are above.

**Visual check:** done in each pass, light and dark. Use cases to look at again:
- `graph/inspector-diff/word-marks`: click right of a short line, such as line 11 of the second file. Three clicks mark the line, two its last word.
- `graph/inspector-diff/pinned-numbers-scrolled-right`: three clicks on the number 2, then scroll to the left with the trackpad or ⇧ + wheel, not with the scroll bar: line 2 is marked. Two clicks there mark nothing.

**Only in the whole app:**
- Side by side with the sides scrolled apart, real mouse clicks, and the right-click with the line menu.
- The Undo Timeline's diff, whose right-click menu is Flutter's own.

**Residual risks.** The three deferred entries. The design system changed, so the loop must publish it.
