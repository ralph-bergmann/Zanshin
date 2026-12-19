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
followup_review_recommended: false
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
    resolved: >-
      2026-12-19 — handed on: ticket 14.147 (Ralph, 2026-12-19).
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
    resolved: >-
      2026-12-19 — handed on: note on ticket 14.139.
  - summary: >-
      The warnings about a bookmark's move in an open ref popover, and the picker's checks of its rows, ignore a change
      of jj's config.
    evidence: |-
      Rule: architecture, AD-2, as in the item about unsigned commits. Both have one cause: the answers are dropped only at another operation, and a config change writes none. Fix them together.
      Move to…: jj reads the typed text with the user's revset aliases. Example: type trunk() and get no warning. Point that alias at an older commit with `jj config set` in a terminal and come back. ↩ moves the bookmark backwards without the sentence.
      Picker: jj refuses a row because immutable_heads() names a revision that does not exist. After the user has repaired the config, Move stays off with the old reason until the popover is opened again.
      Older than this run: before it, the answers lived as long as the popover. Found by the blind-hunter and by project-rules.
    location: >-
      app/lib/src/features/graph/graph_popover_warning.dart (answerFor), graph_move_sheet.dart (_checks)
    severity: low
    resolved: >-
      2026-12-19 — handed on: note on ticket 14.139.
  - summary: >-
      For Ralph: four texts say that a busy button keeps its width, but a button without an icon grows by the spinner
      and its gap.
    evidence: |-
      Move and Create in the ref popovers are such buttons. The app (ZsButton) and the design system's Button.jsx both behave so.
      Rule: project-context.md, "Standing documents": such a correction needs Ralph's yes and a commit of its own. The closing run had changed the first three texts, and its follow-up review took that back.
      Question: may the button grow, so that the texts change, or must it hold its width, so that the code changes? Recommended: the texts.
      Button.prompt.md, the point "Busy": "- Busy keeps the label. The spinner takes the icon's place, so the width holds; a button without an icon grows by the spinner and its gap."
      state-model.card.html, the row "Busy": "spinner in the icon slot, label stays, width holds (a button without an icon grows by the spinner), <code>aria-busy</code>, clicks ignored"
      actions.css, the comment above .zs-btn[aria-busy="true"]: "/* busy — the spinner takes the icon slot, the label stays, clicks are ignored; the width holds only with an icon */"
      zs_button.dart, the comment of ZsButton: "[busy] puts a spinner in the icon slot and keeps the label; the width holds with an [icon], and without one the button grows by the spinner and its gap. It ignores presses and shows the `progress` cursor."
    location: >-
      _bmad-output/implementation-artifacts/design_system/components/actions/Button.prompt.md,
      _bmad-output/implementation-artifacts/design_system/components/controls/state-model.card.html,
      _bmad-output/implementation-artifacts/design_system/components/actions/actions.css,
      packages/zanshin_ui/lib/src/controls/zs_button.dart
    severity: low
    resolved: >-
      2026-12-19 — fixed: the button may grow, and the four texts say so (Ralph, 2026-12-19).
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
- **A held confirm runs on the card as it is when the wait ends.** A divergent `@` runs as `@`, because its key is a commit id that a snapshot can replace. Two things can happen to it while the confirm waits:
  - The snapshot of jj's own question gives `@` a new commit. The card has left the layout, and only `@` still names the change. So the id of the press stands.
  - `jj edit` in a terminal makes another change `@`. The card is still in the layout and runs on its commit. The id of the press would put the ref on the other change.

  The first version always read the id at the end, which broke the first case. The first review's fix always took the id of the press, which broke the second case.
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

### 2026-12-19 — Follow-up review pass
- verdicts: 49 findings — high 0, medium 6, low 36, false 7, maybe-false 0
- findings:
  - `[medium]` `[defer]` (blind-hunter) After a warning, the next ↩ on a divergent `@` that a snapshot has rewritten runs on the old commit — carried: the first pass deferred that ↩ runs on a commit the graph no longer shows. Older than this run.
  - `[low]` `[reject]` (blind-hunter) After such a snapshot jj is asked about the old commit, not about `@` — a snapshot changes only the files: the parents stay, so the answer is the same, and jj still finds the old commit by its id.
  - `[low]` `[reject]` (blind-hunter) The popover's own question can take a snapshot, whose landing drops the answer — true after an edit that no read has seen yet. It costs one more question and never lets a move through. The fix needs the operation inside every answer of `GraphDrops`. Named under "Residual risks".
  - `[low]` `[reject]` (blind-hunter) After a landing the question waits the 250 ms for typing again — row 1a of the contract asks for the delay, and ↩ asks at once.
  - `[false]` `[reject]` (blind-hunter) Between jj's event and the landing of the graph the old answers still count — carried: the item says "when the graph lands at another operation". Now named under "Residual risks".
  - `[low]` `[defer]` (blind-hunter) The picker keeps a refusal that depends on jj's config — a new deferred item beside the one about unsigned commits. Older than this run.
  - `[low]` `[reject]` (blind-hunter) After a failed read, or when no row matched, the keyboard starts on the first row — carried for the failed read. The same holds when no row matched: the list was empty, so no ref was picked any more.
  - `[low]` `[reject]` (blind-hunter) A held confirm asks jj again about a text the user has left — the contract keeps a held confirm held. It costs one question per landing. Ending it needs a second signal, because the picker also asks about no row while its refs are read.
  - `[low]` `[reject]` (blind-hunter) VoiceOver hears nothing when a confirm starts to wait — the contract asks for the value "busy" at the button. The warning that follows is announced.
  - `[low]` `[patch]` (blind-hunter) The held confirm on a bookmark in the picker has untested ways to end — patched: a test each for "still moves backwards" and "jj refuses now". The other ways run through the same code as the tests for tags.
  - `[low]` `[patch]` (blind-hunter) 'an old answer that warns lands after it: it never shows' ends before jj is asked again — patched: it goes on past the delay and counts the questions.
  - `[low]` `[defer]` (blind-hunter) The comment of `ZsButton` still says that the width holds — the contract leaves `packages/zanshin_ui` alone; deferred for Ralph with the exact texts.
  - `[low]` `[reject]` (blind-hunter) The catalogue shows the busy button only after a click, and the card has no cell for *Create tag here…* — the use case says so in its comment, and "Hints" names the popovers for tags. A use case for each state in between would show no other widget.
  - `[low]` `[patch]` (blind-hunter) "The sentence goes until jj has answered again" can be read the wrong way — patched in the entry of the design system's `readme.md`.
  - `[false]` `[reject]` (blind-hunter) `_backwardsOf` and the inlined `title` are refactoring nobody needs — `build` may have 50 lines (`avoid_long_functions`). The analyzer refused one line more in this pass.
  - `[medium]` `[defer]` (edge-case-hunter) With a target that has left the layout, refs already on it come back into the list — carried: part of the first deferred item.
  - `[medium]` `[defer]` (edge-case-hunter) With a target that has left the layout, the next ↩ acts on the old commit — carried: the same item.
  - `[medium]` `[patch]` (edge-case-hunter) ↩ waits on a divergent `@`, and `jj edit` in a terminal makes another change `@`: the ref lands on that one — patched: a held confirm runs on the card as it is by then. The id of the press stands only when the card is gone. A test for each popover.
  - `[false]` `[reject]` (edge-case-hunter) The old answers count until the graph lands, or longer when its load fails — carried. A failed load closes the popover.
  - `[low]` `[reject]` (edge-case-hunter) An old answer that lands between the graph's landing and the next frame counts — the gap is one frame. A covered window draws none, but then the user has changed the window and run a command while one question was out. The fix needs a reader of the model inside the controller.
  - `[low]` `[reject]` (edge-case-hunter) The loop of `_hold` has no limit — carried.
  - `[low]` `[reject]` (edge-case-hunter) VoiceOver repeats the row after every landing — carried.
  - `[low]` `[reject]` (edge-case-hunter) VoiceOver hears nothing when the ref under the keyboard is gone — it needs a new text, which the contract rules out. The next ↑ or ↓ says the row.
  - `[low]` `[reject]` (edge-case-hunter) A landing scrolls the list back to the keyboard row — carried.
  - `[medium]` `[defer]` (edge-case-hunter) The kept row is read by its index after the filter changed, when the target has left the layout — carried: part of the first deferred item.
  - `[low]` `[patch]` (verification-gap) No test takes the picker away while its refs are read again, and the tag's question then still reaches jj — patched: `_unsignedRead` asks nothing after dispose, with a test.
  - `[low]` `[patch]` (verification-gap) No test moves the keyboard while the refs are read again — patched: 'the keyboard goes to another ref while the refs are read again'.
  - `[low]` `[patch]` (verification-gap) No test has a held confirm whose move jj refuses at the new operation — patched: see the blind-hunter's tenth.
  - `[low]` `[patch]` (verification-gap) No test notices when jj is asked twice at one operation — patched: both tests 'a waiting ↩, and the old answer…' count the questions.
  - `[low]` `[patch]` (verification-gap) `_unsignedRead` has no check for dispose — same patch as its first gap.
  - `[false]` `[reject]` (intent-alignment) The diff changes the plan of Story 14.137 — the loop did that in its own commit, 269259d9, which closes the two deferred items.
  - `[low]` `[patch]` (intent-alignment) jj can still be asked after the popover is gone — patched for the picker. In the name popover one question that is already out goes on to its second half; no new one starts.
  - `[low]` `[reject]` (intent-alignment) After a failed or empty list the keyboard starts on the first row — carried.
  - `[false]` `[reject]` (intent-alignment) Old answers count until the graph lands, and for one frame after it — carried, and the edge-case-hunter's fifth.
  - `[false]` `[reject]` (intent-alignment) The diff has behavior that the contract does not state — each is in the Implementation Notes with its reason. The general texts about the button are taken back.
  - `[low]` `[reject]` (intent-alignment) The tests use scripted landings, not a command in a terminal — carried.
  - `[low]` `[reject]` (intent-alignment) Only one test opens the picker in the whole graph view, with bookmarks — it proves that a landing reaches the picker. The way there is the same code for tags.
  - `[false]` `[reject]` (intent-alignment) The value "busy" is tested only at a popover without a held confirm — one test takes the held confirm to the button's `busy`, the other takes `busy` to VoiceOver.
  - `[low]` `[patch]` (intent-alignment) A held bookmark confirm in the picker whose new answer warns has no test — same patch as the blind-hunter's tenth.
  - `[low]` `[patch]` (intent-alignment) The test of row 1d never sees the line appear by itself — patched: it does now, and ↩ waits at a third operation.
  - `[low]` `[reject]` (intent-alignment) That a failed question ends busy is tested only for *Move to…* — `GraphPopoverWarning` does it for both popovers.
  - `[low]` `[patch]` (intent-alignment) No test takes the picker away before the answer — same patch as the verification-gap's first.
  - `[low]` `[reject]` (intent-alignment) `GraphPopoverWarning` has no test of its own — the tests run where the user meets it, as "What a test must prove" asks.
  - `[low]` `[patch]` (project-rules) The run changed the general rule for a busy button in three files without Ralph's yes — patched: the three files are as before, and the change is deferred for him with its exact texts.
  - `[low]` `[defer]` (project-rules) The answers about a bookmark's move also depend on jj's config — same new deferred item as the blind-hunter's sixth.
  - `[medium]` `[patch]` (project-rules) A ↩ that waits over a landing can run on another change than the popover shows — same patch as the edge-case-hunter's third.
  - `[low]` `[patch]` (project-rules) No test fails without the condition that Move is still on — same patch as the blind-hunter's tenth.
  - `[low]` `[defer]` (design-and-wording) The comment of `ZsButton` has the old rule for the width — same deferral as the blind-hunter's twelfth.
  - `[low]` `[defer]` (design-and-wording) The popover's head keeps the old subject and the old unique prefix of the change ID — carried: the first deferred item reads the head from the graph while the popover is open.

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

**Results (2026-12-19, after the follow-up review):**
- `cargo make test-app test/features/graph test/features/bookmarks test/features/sync test/l10n test/architecture test/widgetbook`: 3731 passed (3725 before this pass).
- `cargo make --allow-private test-dart-analyze`: first 1 finding, `build` of `_NameSheetHost` with 51 lines of code. After the fix, which makes `pressed` of `_runKeyIn` positional: 0 findings, and `cargo make test-app test/features/graph` again: 2151 passed.
- `dart format --line-length 120 --set-exit-if-changed` on `lib/src/features/graph`, `test/features/graph` and `widgetbook/folders/graph.dart`: no change.
- Catalogue: passed again, see "Auto Run Result".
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
| 1c | card menu, '↩ waits on a divergent @ that the snapshot rewrites…' | the id read only when the confirm runs (seen again in the follow-up review, for both popovers) | `Expected: @`, `Actual: wwwwwwwwww ...` |
| 1e | move sheet, 'a push takes the commits off the remote now…' | the answer kept over the landing | `Found 0 widgets with text "The bookmark leaves commits behind. A push…"` |
| 1f | move sheet, 'the same ref moves backwards now…' | the spoken row kept while its check is out | `Expected: ['one, backwards']`, `Actual: []` |
| 1f | move sheet, 'the ref under the keyboard is far down now…', End, Home and ↑ | the scroll share taken of `rows.length` | `Expected: a value less than or equal to <374.0>`, `Actual: <405.5…>` |
| 1h | move sheet, 'Esc before the refs are read…' | the list attached after every read | `Expected: ' '`, `Actual: 'jj bookmark move one --to yyyyyyyy'` |

From the follow-up review. The first three were seen failing on the code before the fix, the others with the named line broken. The four checks that the first pass had never seen failing are among them:

| Rows | Test | Broken on purpose | Failure |
|---|---|---|---|
| 1c | card menu, '↩ waits on a divergent @ that is @ no longer: the tag runs on its commit' | — | `Expected: wwwwwwwwww ...`, `Actual: @` |
| 1c | move sheet, 'a waiting ↩ on a divergent @ that is @ no longer: Move runs on its commit' | — | `Expected: aaaaaaaaaa ...`, `Actual: @` |
| 2c | move sheet, 'the picker goes while the refs are read again: jj is not asked again' | — | `Expected: an object with length of <1>`, has length of `<2>` |
| 1c | move sheet, 'a waiting ↩ on a bookmark that still moves backwards…' | `_hold` asks only once | `Found 0 widgets with text "The bookmark leaves commits behind."` |
| 1c | move sheet, 'a waiting ↩ on a bookmark that jj refuses to move now…' | the confirm does not look whether Move is on | `Expected: empty`, `Actual: [Instance of 'GraphBookmarkMove']` |
| 1f | move sheet, 'the keyboard goes to another ref while the refs are read again…' | the kept ref noted before the read, not after it | `Expected: 'jj bookmark move two --to yyyyyyyy'`, `Actual: 'jj bookmark move one --to yyyyyyyy'` |
| 1b | card menu, 'an old answer lands while the new one is out…' | an old read removes the entry of the newer one | `Expected: an object with length of <2>`, has length of `<3>` |
| 1c | card menu, 'a waiting ↩, and the old answer …' (2 tests): asked once at each operation | `_read` does not look into the kept answers | `Expected: an object with length of <2>`, has length of `<3>` |
| 2c | card menu, '… the graph view goes…': nothing is logged | no check for dispose in `_readOnce` | `Expected: empty`, `Actual: [WARNING] … FlutterError` |
| 1e | move sheet, 'each row is checked again…': no pill from the old check | `_check` keeps an old operation's answer | `Expected: no matching candidates`, found the pill |
| 1e | move sheet, 'an old read that lands late does not count' | `_load` takes an old read | `Bad state: No element`: the old rows stand where 'Reading bookmarks…' must |

Two tests now prove more than before: 'a tag left nothing unsigned and now does…' sees the line of 1d by itself before a confirm waits, and 'an old answer that warns lands after it: it never shows' goes on past the delay until jj was asked again.

## Auto Run Result

Status: built

An open ref popover now asks jj again when the repository changes, and its confirm button is busy while a confirm waits for jj. The follow-up review found one more fault in the app, now fixed: a ↩ that waited on a divergent `@` could put the ref on another change.

**Items**
1. Fixed. The kept answers belong to the operation the graph shows. When the graph lands at another one, *Move to…*, *Create tag here…* and the picker of *Move existing here…* drop them, also those still out, and ask again. The picker reads its list and checks its rows again too, with Move and ↩ off until then. A confirm that waits meanwhile waits for the new answer.
2. Fixed. `GraphPopoverWarning` tells when it holds a confirm, and `GraphRefPopover` hands `busy` to its button, for bookmarks and for tags. Label and hint stay, the field keeps the focus, and VoiceOver hears "busy".

**Files changed**
- `graph_popover_warning.dart`: answers per operation, a held confirm asks again, `confirming`.
- `graph_move_sheet.dart`: the picker's second read of refs and checks, the keyboard row by name, busy, the held reads that wait for both.
- `graph_name_sheet.dart`, `graph_ref_popover.dart`, `graph_card_menu.dart`: the operation id and `busy` on their way to the popover.
- `graph_card.dart`: `graphRunKey` can take the id of the press, for a confirm that waited.
- `app/widgetbook/folders/graph.dart`: the use case 'Move to…, waiting for jj'.
- Tests: `graph_card_menu_test.dart`, `graph_move_sheet_test.dart`, `graph_name_sheet_test.dart`, `graph_ref_popover_test.dart`.
- Design system: `readme.md` ("Hints" and the entry of 2026-12-19), `ref-sheets.card.html`. The first pass also changed `Button.prompt.md`, `state-model.card.html` and `actions.css`; they are as before this run again.

**First review:** 40 findings from six lenses; no `high`, 10 `medium`, 25 `low`, 5 `false`. Two `medium` entries and four `low` ones were patched, two entries deferred, 15 findings rejected.

**Follow-up review:** 49 findings from the same six lenses; no `high`, 6 `medium`, 36 `low`, 7 `false`. Each rejected finding has its reason in the Review Triage Log.
- Patched, one `medium` entry: ↩ waits on a divergent `@`, `jj edit` in a terminal makes another change `@`, and the ref landed on that one.
- Patched, eight `low` entries: the picker asked jj once more after it was gone; four missing tests (the keyboard moves while the refs are read again, a held bookmark confirm that still warns or that jj refuses, jj asked once at each operation, the line of 1d by itself); a test that ended too early; the general texts about a busy button, taken back; one wording in the design system's entry.
- Deferred, two new entries, both `low`: the warnings about a bookmark's move and the picker's checks ignore a change of jj's config; **a question for Ralph:** may a busy button without an icon grow, as it does today, although four texts say that its width holds? The exact new texts are in `deferred`. The two entries of the first pass stay.
- Rejected: 24 findings, 7 of them `false`.

**Another follow-up review:** not recommended. This pass patched nothing `high`.

**Verification:** see "Results" and "Witnesses" above. Every listed test was seen failing. The full gate has not run; the loop runs it.

**Visual check:** passed, in light and in dark, against `Button.prompt.md` and the text of `ref-sheets.card.html`. It was repeated after the follow-up review, the busy button in light only.
- `graph/ref-sheets/move-to…,-waiting-for-jj` (new): click *Move*, or press ↩. The button shows the spinner before the label, the hint still fits beside it, and the field keeps the focus. Without an icon the button grows to the left by the width of the spinner.
- `graph/ref-sheets/move-to…,-backwards`, `graph/ref-sheets/move-picker,-bookmark` and `graph/ref-sheets/move-picker,-tag`: nothing to click, nothing unusual to see.

**Only in the whole app:** that an open popover asks again when a command in a terminal changes the repository.
- Open *Move to…* on a bookmark, type `@`, and run `jj edit` on an older change in a terminal. The warning must appear by itself.
- Open *Move existing here…* and create a bookmark in a terminal. It must appear in the list, and the keyboard must stay on its row.

**Residual risks**
- jj's question takes a snapshot first. With files that change without a pause, such as a build in the repository, each answer can come at a new operation. Then Move stays busy and the warning goes and comes back until the files rest. Esc still cancels. One ordinary edit that no read has seen yet costs one more question.
- The old answers count until the graph lands, as the item asks. Between the command in the terminal and the landing, which is the time the graph takes to load, ↩ still goes by the old answer.
- The tests drive the landing with a scripted graph. No test runs a command in a terminal against the open popover.
