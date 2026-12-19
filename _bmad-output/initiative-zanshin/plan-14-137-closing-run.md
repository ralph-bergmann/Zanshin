---
title: "Story 14.137 closing run: a ref popover asks jj again when the repository moves on, and a confirm that waits for jj shows it"
type: bugfix
ticket: ''
created: '2026-12-19'
status: built
baseline_revision: '3cbc0333edaa65515294055c0cb7508cb6219642'
route: full
route_source: auto
risk: medium
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment, project-rules, design-and-wording]
review_loop_iteration: 0
followup_review_recommended: true
context:
  - .claude/skills/story-loop/run-rules.md
  - _bmad-output/project-context.md
  - _bmad-output/initiative-zanshin/architecture-zanshin/architecture-zanshin.md
  - _bmad-output/initiative-zanshin/glossary.md
  - _bmad-output/implementation-artifacts/design_system/components/actions/Button.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/menus/ref-sheets.card.html
warnings: [multiple-goals, oversized] # two items of one story in the same class; their cases need to be spelled out
deferred:
  - summary: >-
      A ref popover stays open when its change has left the graph, and its confirm then acts on an id that names nothing
      or an old commit.
    evidence: |-
      The menus close when the layout has no card for their key (_OpenMenu in graph_card_menu.dart); the ref popovers do not. Only a pan, a pinch or a failed load closes them.
      Example: open Create tag here… on a change and run `jj abandon` on it in a terminal. ↩ runs `jj tag set` on an id that jj does not find. For a divergent change the key is a commit id, so the tag lands on a commit the graph no longer shows.
      In the picker, _ownChangeId falls back to the key then, so a ref that is already on this change can come back into the list, and the keyboard can end on another ref. The popover's head also keeps the subject from its opening (ask.subject), so after `jj describe` in a terminal it shows the old one beside the id.
      All of this is older than this run. The fix must close a ref popover when layout.indexOfKey(ask.key) is null, as the menus do, and read the subject from the graph's content while it is open. A divergent @ that a snapshot rewrites must not lose a confirm that waits: it runs as `@`.
      Found by the blind-hunter and the edge-case-hunter.
    location: >-
      app/lib/src/features/graph/graph_card_menu.dart (_NameSheetHost, _PopoverController), graph_move_sheet.dart (_ownChangeId)
    severity: medium
  - summary: >-
      The warning about unsigned commits in an open tag popover ignores a change of jj's config.
    evidence: |-
      Rule: architecture, AD-2: what Dart read from jj's config must be read again when configWrites reports a write and when its window becomes active.
      The count depends on revsets.git-sign-on-push (tag_unsigned in crates/zanshin-jj/src/repo.rs), and a config change writes no operation. Example: type a name in Create tag here… and get no warning. Run `jj config set --user revsets.git-sign-on-push 'mine()'` in a terminal and come back. ↩ sets the tag without the line.
      Older than this run: before it, the answers lived as long as the popover. This run drops them at another operation only.
      ImmutableReasons.invalidate (project_scope.dart, on configWrites) is the pattern for the half about configWrites; nothing calls it when the window becomes active.
    location: >-
      app/lib/src/features/graph/graph_popover_warning.dart (answerFor), graph_card_menu.dart (_unsignedOn)
    severity: low
---

<intent-contract>

## Intent

**Problem:** Two items that Story 14.137 deferred.

1. A ref popover keeps jj's answers while it is open, also when the repository moves on. Type `@` in *Move to…*, which is ahead, so there is no warning. Run `jj edit` on an older change in a terminal. ↩ now moves the bookmark backwards, and only the toast says so. The picker keeps its refs and its checks in the same way. AD-2 allows a kept answer only "under the id of that operation".
2. A confirm that waits for jj's answer shows nothing: the button looks ready, and another ↩ does nothing. "CONTROL STATES" asks for the busy state there.

**Approach:**

1. The kept answers belong to the operation of the graph's layout. When the graph lands at another operation, the popover drops them, with the ones that are still out, and asks again about the text or row it shows. The picker also reads its refs again.
2. The warning tells its popover that a confirm is held, and the popover shows its confirm button busy until the answer is there. This holds for tags and bookmarks, in the name popover and in the picker.

## Boundaries & Constraints

**Always:**

- The key is `GraphLayout.operationId` of the layout the graph shows (AD-5), not the key of the drag's cache.
- An answer that was asked for at an older operation is neither shown nor lets a confirm through.
- A confirm that is held when the graph lands stays held, and jj is asked again at the new operation.
- While a confirm is held, no other confirm is taken, also not for another text (as today).
- What changes reaches a controller as an argument (AD-10).

**Never:**

- No change to Story 14.137's plan, to a ticket or to an epic file.
- No new text in the app, no new component, no change to `packages/zanshin_ui`.
- No change to the drag, to the two menus' own rows (`_PopoverController.rows`) or to what closes a popover.
- No re-reading for the Rename popovers outside the graph (`list_rail_item.dart`, `push_sheet.dart`): they ask jj nothing.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| 1a | Typed revision, then the graph lands | *Move to…* with `@`, answer "nothing" kept; the new operation makes `@` older | The warning shows by itself after the delay. ↩ before that waits and shows it, and the bookmark does not move | The new read fails: logged, no warning, ↩ moves (as today) |
| 1b | The answer is still out when the graph lands | The old answer lands after the new operation | It is not kept and not shown; the text is asked again | The old read fails: the same |
| 1c | A held confirm, the graph lands | The old answer says "nothing", the new one warns | The warning shows, nothing moves. If the new answer says "nothing" too, the confirm goes through once | The old read fails: jj is asked again |
| 1d | Tag popover, the graph lands | The unsigned count was 0 and is now 2 | The line shows, as in 1a | as 1a |
| 1e | Picker, the graph lands | A ref moved, came or went | The refs are read again and each row is checked again. The old rows stay until then, with Move and ↩ off | The read fails: the line for a failed read shows, as at the first read; the next landing reads again |
| 1f | Picker, the keyboard row | The same ref is still listed | The keyboard stays on that ref, at its new place | — |
| 1g | Picker, the keyboard row is gone | The ref was deleted or is on this change now | The keyboard is on no row, Move is off. It never jumps to another ref | — |
| 1h | Picker, Esc closed the list before | The graph lands | The list stays detached | — |
| 1i | Layout rebuilt at the same operation | Another layout with the same `operationId` | Nothing is dropped or asked again | — |
| 2a | A held confirm | jj's answer is out | The confirm button is busy; label and hint stay; the field keeps the focus | — |
| 2b | The answer lands | "nothing", a warning, or a failure | The button is not busy any more | as today |
| 2c | The popover is gone before the answer | Esc, or the graph view goes | Nothing notifies after dispose, and jj is not asked again | — |

</intent-contract>

## Code Map

- `app/lib/src/features/graph/graph_popover_warning.dart` -- `GraphPopoverWarning<T>`: `answerFor` (called in build), `confirm`, `_hold`, `_read`, `_readOnce`. Both items start here.
- `app/lib/src/features/graph/graph_ref_popover.dart` -- `GraphRefPopover` and its `_Footer`, which builds the confirm's `ZsButton`.
- `app/lib/src/features/graph/graph_name_sheet.dart` -- `GraphNameSheet`; `_NameSheetBody.build` calls `answerFor` twice. Both warnings are already in the merged `_changes`.
- `app/lib/src/features/graph/graph_move_sheet.dart` -- `GraphMoveSheet` (`didUpdateWidget`, `follow`, `start`), `_MoveSheetController` (`_checks`, `rows`, `failed`, `checkOf`, `checking`, `blocked`, `confirm`, `attach`, `_load`).
- `app/lib/src/features/graph/graph_card_menu.dart` -- `_NameSheetHost` (about line 1165) builds both; it has `model.layout`. `_unsignedOn` and `_backwardsOf` give closures that do not hold a layout, so a held read may use its first closure again.
- `app/lib/src/features/graph/graph_drag.dart` -- the pattern to follow: `_cacheOperation`, `_cached`, `_fetch`. Read only.
- `packages/zanshin_ui/lib/src/controls/zs_button.dart` -- `busy` exists: spinner in the icon slot, presses ignored, `progress` cursor, semantics value "busy". Read only.
- `packages/zanshin_ui/lib/src/controls/zs_field_list_row.dart` -- `ZsFieldListController.attach(active: -1)` is "no row"; `attached` is false after Esc. Read only.
- Tests: `app/test/features/graph/graph_card_menu_test.dart` (group 'in the graph' and the group 'Move to… says before the move…' near line 1748, with `_layout(operationId:)`, `_drops()`, `source.respond`, `source.emit(OpHeadsChangedEvent…)`), `graph_move_sheet_test.dart` (its pump uses a `UniqueKey`, so a landing needs a pump that keeps the key), `graph_name_sheet_test.dart`, `graph_ref_popover_test.dart`, `app/test/helpers/fake_graph_drops.dart` (`gates`, `asked`, `failing`), `app/test/helpers/scripted_graph_source.dart`.
- `app/widgetbook/folders/graph.dart` -- 'Ref sheets' at line 336, `_MoveToPopover` at line 2542.

## Tasks & Acceptance

**Execution:**
- [x] `app/lib/src/features/graph/graph_popover_warning.dart` -- keep the answers under an operation id, re-ask a held confirm, add a public `confirming` that notifies -- items 1 and 2 (Design Notes)
- [x] `app/lib/src/features/graph/graph_ref_popover.dart` -- `busy` (default false), handed to the confirm's `ZsButton` -- item 2
- [x] `app/lib/src/features/graph/graph_name_sheet.dart` -- optional `operationId`; hand it to both `answerFor`; `busy` while one of the two warnings holds a confirm -- items 1 and 2
- [x] `app/lib/src/features/graph/graph_move_sheet.dart` -- read the refs and check the rows again at a new operation, Move off until then, the keyboard row by name; `busy` as above; update the class comments that say "once per name for the sheet's life" -- items 1 and 2
- [x] `app/lib/src/features/graph/graph_card_menu.dart` -- hand `model.layout?.operationId` to `GraphNameSheet` -- item 1
- [x] `app/test/features/graph/graph_card_menu_test.dart` -- rows 1a to 1e, 1i and 2a to 2c through the whole graph view (group 'in the graph'), so they prove that a landing reaches an open popover
- [x] `app/test/features/graph/graph_move_sheet_test.dart` -- rows 1e to 1i, 2a and 2b for the picker, with a pump that keeps the sheet's key
- [x] `app/test/features/graph/graph_name_sheet_test.dart`, `graph_ref_popover_test.dart` -- rows the two above do not cover, and `busy` at the button. Every test of a new behaviour is seen failing first; note its failure line for "Witnesses"
- [x] `app/widgetbook/folders/graph.dart` -- use case 'Move to…, waiting for jj': `_MoveToPopover` with a read that never answers, so a click on Move shows the busy button -- for the visual check
- [x] `_bmad-output/implementation-artifacts/design_system/readme.md` -- "Hints" under CONTENT FUNDAMENTALS: the button is busy while a confirm waits, and the popovers ask again when the repository moves on; one dated entry after the last one of 2026-12-19 -- the rule and the app say the same
- [x] `_bmad-output/implementation-artifacts/design_system/components/menus/ref-sheets.card.html` -- caption of *Move to…*: Move is busy while it waits

**Acceptance Criteria:**
- WHEN a terminal command lands the graph at another operation while *Move to…* is open and that operation turns the typed move backwards, the system shall not move the bookmark on the next ↩ before it has shown the warning.
- WHEN the graph lands at another operation while the picker is open, the system shall show the refs and pills of that operation.
- WHILE a confirm waits for jj, the system shall show the confirm button of the popover busy, for VoiceOver too (value "busy").
- The existing tests of the popovers shall pass without a change to what they expect.

## Implementation Notes

Decisions the plan leaves open:

- **A popover that leaves stays as it is.** After a confirm, its own action lands while it fades out. Without this the warning line would go and the popover would shrink during the exit. `GraphNameSheet` keeps the operation it last asked at, and the picker does not follow the layout while `closing`.
- **The id a held confirm runs with is the one of the press, as before this change.** A divergent `@` runs as `@`. jj's question takes a snapshot, which can give `@` a new commit while the confirm waits. The card's key is then the old commit, and only `@` still names the change. The first version read the id when the confirm ran; the review found that it then moved the ref to the old commit.
- **In the picker a held confirm waits for the refs and the row's check too,** because Move is off until both are there. The reads that `GraphPopoverWarning` holds wait for `_loading`, the newest read of the refs, and for `_checkReads[name]`. So the new answer can be "nothing" for a bookmark that moves forward now, and the confirm goes through.
- **The picker's jump to a row that is not built** went to the end of the list for every row but the first. After a landing the kept row can be in the middle, so it now jumps to the row's share of the way down.
- **Esc before the first read lands** keeps the list detached too, as in 1h. Before, the first read attached it again.
- **After a failed read** the picker shows "Reading bookmarks…" while the next landing reads again.
- **↩ in the picker without a keyboard row keeps the focus in the field.** The field submits then, which unfocuses it, and ↓ would not reach the list any more. A ref that is gone after a landing makes this state common.

## Plan Change Log

## Review Triage Log

### 2026-12-19 — Review pass
- verdicts: 40 findings — high 0, medium 10, low 25, false 5, maybe-false 0
- findings:
  - `[low]` `[reject]` (blind-hunter) A held confirm waits for the old read even when the new answer already shows — the old read starts first and has the same steps, so it normally ends first; ending the wait at a landing needs a second signal. What to expect when the order turns: Move stays busy a little longer.
  - `[low]` `[reject]` (blind-hunter) jj's question takes a snapshot, which can itself make a new operation, and the loop of `_hold` has no limit — it ends after the first round in which no file changed, and Esc ends it at any time; a limit would have to let a confirm through without an answer. Named under "Residual risks".
  - `[medium]` `[patch]` (blind-hunter) The picker drops a held bookmark confirm without a word when the move is a fast-forward now — patched: the held read waits for the new refs and the row's check and answers "nothing" for a forward move, so the confirm goes through.
  - `[low]` `[reject]` (blind-hunter) After a failed read the keyboard starts on the first row — as at the first read (row 1e); the list was empty with the failure in its place, so no ref was picked any more.
  - `[medium]` `[defer]` (blind-hunter) Nothing handles a target change that is gone at the new operation: ↩ runs on a dead id or a hidden commit — older than this run; it needs the rule of the menus, which close.
  - `[low]` `[defer]` (blind-hunter) The popover's head keeps the old subject — same cause and same deferral: the popover does not follow its own change.
  - `[low]` `[reject]` (blind-hunter) A landing scrolls the picker's list back to the keyboard row — only when the user has scrolled away from it with the trackpad and a landing comes in those seconds; telling a moved row from the same one needs more state.
  - `[low]` `[reject]` (blind-hunter) ↩ does nothing while the refs are read again, and a held confirm shows Move off and busy at once — the design rule says Move and ↩ are off until then, and Move shows both; the state lasts one read.
  - `[low]` `[patch]` (blind-hunter) The button stays busy for a text or row the user has left — the behavior stays (Boundaries: no other confirm, also not for another text); patched: "Hints" in the design system now says so.
  - `[low]` `[reject]` (blind-hunter) A closing popover is only partly frozen: its id still follows the layout — only for a divergent `@` whose commit the own action replaced, for the 120 ms of the fade, and as before this run.
  - `[low]` `[reject]` (blind-hunter) VoiceOver repeats the row after every landing — accepted in the Design Notes: the direction may be another one, and the repeat tells it.
  - `[low]` `[patch]` (blind-hunter) The card tells the busy rule for one of the three popovers — patched: the captions of both pickers have it, with the rule when Move is off.
  - `[low]` `[patch]` (blind-hunter) Esc before the first read lands has no test — patched: 'Esc before the refs are read: the list stays closed, and the next Esc cancels'.
  - `[medium]` `[patch]` (edge-case-hunter) A confirm that waits on a divergent `@` runs on the old commit once a snapshot has rewritten it — patched: the id of the press is used again, in both popovers, with a test each.
  - `[medium]` `[patch]` (edge-case-hunter) The held bookmark confirm ends without a move and without a warning when the move is forward now — same patch as the blind-hunter's third.
  - `[medium]` `[patch]` (edge-case-hunter) The held tag confirm is dropped when its answer lands before the refs — same patch: the tag's read waits for the refs.
  - `[medium]` `[defer]` (edge-case-hunter) The picker's rows shift under the keyboard when the target card has left the layout — same deferral as the blind-hunter's fifth; the popover should not be open then.
  - `[low]` `[patch]` (edge-case-hunter) ↩ with no keyboard row unfocuses the field, so ↑ ↓ and typing stop — patched: the field keeps the focus.
  - `[low]` `[patch]` (edge-case-hunter) Busy and the ignored ↩ stay for an abandoned text — same entry as the blind-hunter's ninth: said in the design system.
  - `[low]` `[patch]` (verification-gap) No test notices when the picker's push sentence stays stale over a landing — patched: 'a push takes the commits off the remote now: the warning says so'.
  - `[low]` `[patch]` (verification-gap) No test says that VoiceOver hears the kept row's new direction — patched: 'the same ref moves backwards now: VoiceOver hears it with its direction'.
  - `[low]` `[patch]` (verification-gap) End and the ↑ wrap use the new scroll formula without a test — patched: the long-list test goes on with End, Home and ↑.
  - `[low]` `[patch]` (verification-gap) ↩ without a keyboard row takes the focus out of the field — same patch as the edge-case-hunter's fifth.
  - `[false]` `[reject]` (intent-alignment) D1: answers are dropped at the landing, not at the watcher's event as in the drag — the item asks for it in these words: "when the graph lands at another operation".
  - `[medium]` `[patch]` (intent-alignment) D2: a held bookmark confirm in the picker can end silently — same patch as the blind-hunter's third.
  - `[low]` `[reject]` (intent-alignment) D3: the tests use scripted landings and fakes, not a command in a terminal — the app must not be started in this run; the case is on the list for Ralph below.
  - `[low]` `[reject]` (intent-alignment) D4: the popover's own snapshot can cause a landing — same as the blind-hunter's second.
  - `[false]` `[reject]` (intent-alignment) D5: the two menus still show rows read once — outside both items: a menu has no confirm that waits, and the plan leaves it out.
  - `[false]` `[reject]` (intent-alignment) D6: Move is off without a spinner while the picker reads — the item is about a confirm that waits; here Move shows that it is off.
  - `[false]` `[reject]` (intent-alignment) D7: spinner and cursor are not asserted here — `ZsButton`'s own tests do that.
  - `[medium]` `[patch]` (intent-alignment) D8: changes beyond the items' words — one of them, the late id, was wrong and is gone (the edge-case-hunter's first); the others follow from the second read of the refs.
  - `[false]` `[reject]` (intent-alignment) D9: no result per item yet — the plan was still in review; the list is below.
  - `[medium]` `[patch]` (project-rules) A held confirm in the bookmark picker ends with neither a move nor a warning — same patch as the blind-hunter's third.
  - `[low]` `[defer]` (project-rules) The kept tag warning ignores a change of jj's config — AD-2's second half; older than this run and a fix of its own.
  - `[low]` `[reject]` (project-rules) Five checks were never seen failing — true. Auto mode refused the run that would have shown it, and that run was not repeated another way. The test for one of them was replaced and seen failing; the other four are named under "Not seen failing".
  - `[low]` `[patch]` (project-rules) Test helpers stand two and three times in the same files — patched: `press` and `confirm` stand once, in the enclosing group.
  - `[medium]` `[patch]` (design-and-wording) In the picker a held confirm can end with no move and no sentence, for a bookmark and for a tag — same patch; the design system's sentence is true now.
  - `[low]` `[patch]` (design-and-wording) The button stays busy for a confirm that can no longer run — same entry as the blind-hunter's ninth: said in the design system.
  - `[low]` `[patch]` (design-and-wording) "Busy keeps the width" is not true for a button without an icon — patched in `Button.prompt.md`, `state-model.card.html` and the comment in `actions.css`. The same words in the comment of `zs_button.dart` stay: the plan leaves `packages/zanshin_ui` alone.
  - `[low]` `[patch]` (design-and-wording) The card tells the busy rule for one popover only — same patch as the blind-hunter's twelfth.

## Design Notes

**The warning.** `answerFor(text, read, {operationId})`. Another id than the kept one clears `_answers` and `_reads` and sets `_asked` to null, before the return for `read == null`. The text then counts as new and is read after the delay. `_readOnce` remembers the id at its start: a late answer is not kept and does not notify, and it removes only an entry of its own operation from `_reads`. `_read` answers from `_answers` when it can, so neither the timer nor a held confirm asks twice.

```dart
Future<void> _hold(String text, GraphPopoverRead<T> read, VoidCallback proceed) async {
  T? answer;
  String? operationId;
  do {
    operationId = _operationId;
    answer = await _read(text, read);
  } while (!_disposed && operationId != _operationId); // the graph moved on meanwhile: ask again
  ...
}
```

`_confirming` is set with a notify at the start, and cleared with a notify at the end, before `proceed`; after dispose neither happens.

**The picker.** Keep the operation the rows were read at (`_rowsAt`). The rows are out of date while it differs from `_layout?.operationId`; no flag and no counter are needed, because an operation id never comes back. While out of date, `checkOf` answers pending for every row, also for a tag, and asks nothing, so `blocked` is empty (Move off) and needs no own branch for tags. `didUpdateWidget` starts a new read when `follow` saw another id. A read or a check that lands for an older id is dropped. Set the rows, then attach the list, then notify, so no listener sees the new rows with the old keyboard row.

The first row becomes the keyboard row only when the list had no rows before (first read, after a failed read, or no match). The held confirm of a picked row proceeds only when the row is still picked and Move is on.

**Accepted:** after a landing the warning line goes and comes back, and VoiceOver hears the row and the line again, as with the drag. An old warning must not stay while jj has not confirmed it.

## Verification

**Commands:**
- `cargo make test-app test/features/graph` -- expected: all pass
- `cargo make test-app test/features/bookmarks test/features/sync test/l10n test/architecture test/widgetbook` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `dart format --set-exit-if-changed` on the touched Dart files -- expected: no change

**Manual checks (if no CLI):**
- Catalogue, 'Move to…, waiting for jj', in light and dark: click Move. The button shows the spinner before the label, the hint still fits beside it, and the field keeps the focus. Compare with the Busy row of "CONTROL STATES" and with `ref-sheets.card.html`. Also look at 'Move to…, backwards' and 'Move picker, bookmark': unchanged.

**Results (2026-12-19):**
- After the review fixes, `cargo make test-app test/features/graph test/features/bookmarks test/features/sync test/l10n test/architecture test/widgetbook`: 3725 passed (3721 before the review).
- `cargo make --allow-private test-dart-analyze`: 0 findings.
- `dart format --line-length 120 --set-exit-if-changed` on `lib/src/features/graph`, `test/features/graph` and `widgetbook/folders/graph.dart`: no change.
- Catalogue: passed, see "Auto Run Result".
- The full gate did not run: the loop runs it once at its end.

**Witnesses.** Seen failing before the change:

| Rows | Test file | Failure |
|---|---|---|
| 1a | card menu, '@ is behind now: the warning shows by itself…' | `Expected: exactly one matching candidate`, `Found 0 widgets with text "The bookmark leaves commits behind."` |
| 1a | card menu, '@ is behind now: ↩ at once waits…' | `Expected: empty`, `Actual: [Instance of 'GraphBookmarkMove']` |
| 1a | card menu, 'the warning goes until jj has confirmed it…' and 'the new question fails…' | `Expected: no matching candidates`, found the old warning |
| 1b | card menu, 'an old answer that … lands after it' (3 tests) | the new warning is missing, or the old one shows |
| 1c | card menu, 'a waiting ↩, …' (3 tests) | `Expected: empty`, `Actual: [Instance of 'GraphBookmarkMove']` |
| 1d, 2a | card menu, 'a tag left nothing unsigned and now does…' | `Expected: an object with length of <2>`, has length of `<1>` |
| 1e | card menu, 'the picker when the graph lands at another operation…' | `Expected: no matching candidates`, found `move-sheet-row-old` |
| 2a, 2b | card menu, 'Move is busy…' (2 tests) | `Expected: true`, `Actual: <false>` |
| 1e to 1h | move sheet, group 'the graph lands at another operation' (11 tests) | the refs were read once: `has length of <1>`, or `the refs are read once per operation` |
| 1c, 2a, 2b | move sheet, 'Move is busy while ↩ on a bookmark waits…' and group 'while ↩ on a tag waits for the answer' | `Expected: true`, `Actual: <false>` |

These tests passed before the change, were written after it, or failed before it for another reason. Each was seen failing with the named line of the new code broken:

| Rows | Test | Broken on purpose | Failure |
|---|---|---|---|
| 1i | card menu, 'the graph loads again at the same operation…' | answers dropped at every build | the warning is missing |
| 2c | card menu, '… the popover is gone…' and '… the graph view goes…' | no check for dispose in `_hold` | `A GraphPopoverWarning<bool> was used after being disposed.` |
| 2c | card menu, '… the popover is gone…' | the loop of `_hold` goes on after dispose | jj was asked a second time |
| 2a | ref popover, 'busy: VoiceOver hears it at the button…' | `busy` not handed on | `Expected: has semantics with label: Rename with value: busy` |
| — | name sheet, 'its own action lands while it closes…' | follows the operation while closing | `Expected: exactly one matching candidate` |
| — | move sheet, 'while it closes…' | follows the layout while closing | `Expected: an object with length of <1>` |
| 1f | move sheet, 'the ref under the keyboard is far down now…' | jump to the end of the list | `Expected: exactly one matching candidate` |

From the review. The first four were seen failing on the code before the fix, the other five with the named line broken:

| Rows | Test | Broken on purpose | Failure |
|---|---|---|---|
| 1c | move sheet, 'a waiting ↩ on a bookmark that moves forward now…' | — | `Expected: true`, `Actual: <false>`: Move was not busy any more, and nothing had moved |
| 1c | move sheet, 'the refs are read last: Move is busy until then, and one move' | — | the same |
| 1c | move sheet, 'a waiting ↩ on a divergent @ that the snapshot rewrites…' | — | `Expected: @`, `Actual: aaaaaaaaaa ...` |
| 1g | move sheet, 'the ref under the keyboard … no row, and Move is off' (2 tests) | — | `Expected: true`, `Actual: <false>`: the field had lost the focus |
| 1c | card menu, '↩ waits on a divergent @ that the snapshot rewrites…' | the id read when the confirm runs, as before the review | `Expected: @`, `Actual: wwwwwwwwww ...` |
| 1e | move sheet, 'a push takes the commits off the remote now…' | the answer kept over the landing | `Found 0 widgets with text "The bookmark leaves commits behind. A push…"` |
| 1f | move sheet, 'the same ref moves backwards now…' | the spoken row kept while its check is out | `Expected: ['one, backwards']`, `Actual: []` |
| 1f | move sheet, 'the ref under the keyboard is far down now…', End, Home and ↑ | the scroll share taken of `rows.length` | `Expected: a value less than or equal to <374.0>`, `Actual: <405.5…>` |
| 1h | move sheet, 'Esc before the refs are read…' | the list attached after every read | `Expected: ' '`, `Actual: 'jj bookmark move one --to yyyyyyyy'` |

**Not seen failing.** Breaking the code also showed four checks that were too weak and one that was missing. All five were written and pass, but auto mode blocked the run that would have shown them failing. The review replaced one of them ('the refs are not read yet: no move'). These four are left:
- card menu, 'an old answer lands while the new one is out…' (the whole test)
- card menu, '… the graph view goes…': nothing is logged
- move sheet, 'each row is checked again…': no pill from the old check
- move sheet, 'an old read that lands late does not count': the old rows do not show

## Auto Run Result

Status: built

An open ref popover now asks jj again when the repository changes, and its confirm button is busy while a confirm waits for jj.

**Items**
1. Fixed. The kept answers belong to the operation the graph shows. When the graph lands at another one, *Move to…*, *Create tag here…* and the picker of *Move existing here…* drop them, also those still out, and ask again. The picker reads its list and checks its rows again too, with Move and ↩ off until then. A confirm that waits meanwhile waits for the new answer.
2. Fixed. `GraphPopoverWarning` tells when it holds a confirm, and `GraphRefPopover` hands `busy` to its button, for bookmarks and for tags. Label and hint stay, the field keeps the focus, and VoiceOver hears "busy".

**Files changed**
- `graph_popover_warning.dart`: answers per operation, a held confirm asks again, `confirming`.
- `graph_move_sheet.dart`: the picker's second read of refs and checks, the keyboard row by name, busy, the held reads that wait for both.
- `graph_name_sheet.dart`, `graph_ref_popover.dart`, `graph_card_menu.dart`: the operation id and `busy` on their way to the popover.
- `app/widgetbook/folders/graph.dart`: the use case 'Move to…, waiting for jj'.
- Tests: `graph_card_menu_test.dart`, `graph_move_sheet_test.dart`, `graph_name_sheet_test.dart`, `graph_ref_popover_test.dart`.
- Design system: `readme.md` ("Hints" and the entry of 2026-12-19), `ref-sheets.card.html`, `Button.prompt.md`, `state-model.card.html`, a comment in `actions.css`.

**Review:** 40 findings from six lenses; no `high`, 10 `medium`, 25 `low`, 5 `false`. Each rejected finding has its reason in the Review Triage Log.
- Patched, two `medium` entries: a held confirm in the picker could end with no move and no sentence (reported six times); a held confirm on a divergent `@` ran on the old commit. Four `low` entries: the focus after ↩ without a row, four missing tests, the design system's texts, repeated test helpers.
- Deferred, two entries, both older than this run and without a decision for Ralph: a ref popover stays open when its change has left the graph (`medium`); the warning about unsigned commits ignores a change of jj's config (`low`). See `deferred` above.
- Rejected: 15 findings, 5 of them `false`. The other ten are true but rare or accepted, for example that a landing scrolls the list back to the keyboard row.

**Follow-up review:** recommended. The way a held confirm in the picker waits for the refs and the row's check was written after the review, and no reviewer has seen it. The risk: an order of answers that the new tests do not cover leaves Move busy, or lets the confirm end without a move.

**Verification:** see "Results" and "Witnesses" above. Four checks were never seen failing, see "Not seen failing". The full gate has not run; the loop runs it.

**Visual check:** passed, in light and in dark, against `Button.prompt.md` and the text of `ref-sheets.card.html`, and repeated after the review fixes.
- `graph/ref-sheets/move-to…,-waiting-for-jj` (new): click *Move*, or press ↩. The button shows the spinner before the label, the hint still fits beside it, and the field keeps the focus. Without an icon the button grows to the left by the width of the spinner.
- `graph/ref-sheets/move-to…,-backwards`, `graph/ref-sheets/move-picker,-bookmark` and `graph/ref-sheets/move-picker,-tag`: nothing to click, nothing unusual to see.

**Only in the whole app:** that an open popover asks again when a command in a terminal changes the repository.
- Open *Move to…* on a bookmark, type `@`, and run `jj edit` on an older change in a terminal. The warning must appear by itself.
- Open *Move existing here…* and create a bookmark in a terminal. It must appear in the list, and the keyboard must stay on its row.

**Residual risks**
- jj's question takes a snapshot first. With files that change without a pause, such as a build in the repository, each answer can come at a new operation. Then Move stays busy and the warning goes and comes back until the files rest. Esc still cancels.
- The tests drive the landing with a scripted graph. No test runs a command in a terminal against the open popover.
