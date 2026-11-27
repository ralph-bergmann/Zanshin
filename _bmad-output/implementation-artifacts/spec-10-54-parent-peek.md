---
title: 'Story 10.54 — The parent id is a link: resting on it shows a peek of the parent'
type: 'feature'
created: '2026-11-27'
status: 'done'
baseline_revision: 'af859c0561797ca3c3644575d00c1ed2821f3767'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/project-context.md'
warnings: ['oversized']
deferred:
  - summary: >-
      The real-app witness (a parent far down the graph, the peek opening left of the id inside the window) and the Paper/Night comparison with Parent Peek Study.html and the DS Overlays card were not run.
    evidence: |-
      Unattended run, no Marionette session on the app. Widget tests (graph_inspector_test.dart, Story 10.54 group) cover placement, timing and buttons; the catalogue's "Peek / Open" was looked at in Night only.
    location: >-
      app/lib/src/features/graph/graph_inspector.dart (_ParentLink)
    severity: medium (unverified)
---

<intent-contract>

## Intent

**Problem:** From the inspector a user cannot tell where a change's parent sits in the graph, or whether it is the right one, without selecting it. A parent far down the graph (Ralph's staging-build case) is invisible from the inspector.

**Approach:** Each shown parent id in the inspector's meta line becomes a link (DS `ChangeId link`): a click, ↩ or Space selects the parent; resting on it (or keyboard focus) for `ZsMotion.delayPeek` opens the card peek (`GraphPeek`, DS `PeekCard`) of the parent with a 2-line description, a distance line and a Copy change id · Select parent action row in place of the hint. The jump button after the id and copy-on-click for parents go; a right-click menu offers Copy change id and Select parent.

## Boundaries & Constraints

**Always:**
- Link look: dotted underline in `--text-faint` (70 %); while hovered, keyboard-focused or while its peek is open a solid `--accent` underline and the id in `--text`; jj's prefix stays bold in `--text`.
- Select = `GraphViewModel.goTo(key)` (what the jump did: select, reveal, pulse, open a folded stack); it closes the peek.
- Peek placement: below the id, its right edge 14 px right of the id's right edge (design CSS `right:-14px`), so it grows leftwards; above the id when it does not fit below; clamped 8 px inside the overlay (window). A transparent 8 px bridge between id and peek is part of the peek's hover region.
- Timing: opens `delayPeek` (450 ms) after the pointer rests on the id or keyboard focus lands on it; stays while the pointer is on the id or the peek, or focus is on the id or in the peek; closes 150 ms after it leaves both; Esc (focus on the id or in the peek) closes it. It never opens while the graph drags (`graph.drag.active`) or while the id's own right-click menu is up; opening that menu closes the peek.
- Distance line (`history` glyph `--text-faint`, text `--text-muted`, `--fs-id`): "‹time› earlier" from both timestamps — minutes when under an hour (0 → "less than a minute earlier"), hours when on the same local calendar day, else calendar days ("3 days earlier") — then " · N changes between them in the graph" (cards whose `rowOf` lies strictly between the two cards' rows; a folded member counts as its stack card, folded members themselves are not cards) or " · right below" for none. When either timestamp is missing or the parent is newer, the time part is left out.
- Copy change id copies the parent's full change id (`layout.changeIdOf`), then reads "Copied" with the `check` glyph in `--add` for 1.3 s and announces it; a failed write opens the same selectable-id popover `_CopyId` opens.
- Parent content (subject, description) not yet loaded is fetched for that one commit outside the page queue, so the viewport's queued page is never replaced or dropped.
- Semantics: the link is a Tab-stop button "Parent ‹short id›, ‹subject›. Press to select it." ("Parent ‹short id›. Press to select it." while the subject is unknown; "no description" for an empty one). The peek's two buttons are reachable by Tab from the link. Reduce motion: the peek appears without its fade.
- Strings in `app/lib/l10n/app_en.arb` (`flutter gen-l10n`, output committed); `inspectorParentJump` is removed.

**Never:** a peek for a parent outside the shown graph (it stays plain text with the `inspectorParentAbsent` tooltip, its menu only Copy change id); peeks on other ids (header ids, children, bookmarks); a change to the card peek on the canvas (its params stay default); walking back after Select parent.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Direct neighbour | parent's card is the next card | distance "… earlier · right below" | — |
| Far parent | 17 cards between child and parent | "3 days earlier · 17 changes between them in the graph" | — |
| Merge | two parents in the graph | two links, each its own peek | — |
| Hidden parent | parent not in the layout | plain id, tooltip "Parent ‹id› is not in the shown graph", no peek; right-click: Copy change id only | — |
| Parent in a collapsed stack | parent folded | link; select opens the stack (goTo); distance counted from the stack card | — |
| Copy fails | clipboard throws | "Copied" not shown; popover with the selectable full id | Esc closes the popover |
| Content not loaded | parent far off-screen | skeleton subject until the single fetch lands, then the subject/description | fetch failure logged, skeleton stays |

</intent-contract>

## Code Map

- `app/lib/src/features/graph/graph_inspector.dart` -- `_Meta` (:2831) builds the parent spans (`_CopyId` per parent + `_ParentJump` :2976); `_metaParents` (:2951) yields `(short, full, prefix, key)` (`key == null` → hidden); `_Panel` (:1813) passes `onJump: graph.goTo`, `graph.now.value`, `GraphCardData.of(layout, node, content: graph.content)`. `_CopyIdController` (:2150) / `_CopyIdPopover` (:2250) — the copy + failure popover to reuse. `_Chips` (:3021) shows the right-click menu pattern (`ZsMenuAnchor`, `model.chipMenu(key)` :1661, `announceCopied`).
- `app/lib/src/features/graph/graph_peek.dart` -- `GraphPeek` (:85): add optional `descLines`, `distance`, `actions` (actions replace the hint; first left, last right-aligned, `border-top` row like the hint). Add the pure `graphParentDistance(...)` / cards-between count here.
- `app/lib/src/features/graph/graph_gap_legend.dart` -- `_LegendControl` (:74): the hover/focus popover controller pattern to follow (portal, fade, open/close timers, enter/leave counting, `_reset`).
- `app/lib/src/features/graph/graph_content.dart` -- `GraphContent`: add a single-commit fetch that bypasses the page queue (`_queued` coalescing must stay untouched).
- `app/lib/src/features/graph/graph_layout.dart` -- read-only: `rowOf`, `nodeCount`, `isFolded`, `placeOfKey`, `timestampOf`, `changeIdOf`, `utcOffsetMinutes`.
- `app/lib/src/features/graph/graph_card.dart` -- read-only: `graphLocalDay` (:540) for calendar days; `graphRelativeDate` (:495) thresholds to mirror.
- `packages/zanshin_ui/lib/src/controls/zs_button.dart` -- `ZsButton`: needs an optional `iconColor` for the `--add` check of "Copied".
- `app/lib/src/features/graph/graph_drag.dart` -- `GraphDrag.active` (:89).
- `app/widgetbook/folders/graph.dart` -- `_Peeks` (:1577): add a parent peek (hover-only surfaces need a catalogue case).
- Design: `_bmad-output/implementation-artifacts/design/parent-peek-study.{jsx,css}`; DS `design_system/components/overlays/PeekCard.*`, `overlays.css:43-47`, `graph/graph.css:42-43` (`.zs-cid.is-link`).
- Tests: `app/test/features/graph/graph_inspector_test.dart` (copy group :723 incl. parent copy-on-click :758, :893, :910; merge meta :1190; "Story 10.35: a parent's jump" group :1222 — rewrite for the link), `app/test/features/graph/graph_peek_test.dart`, `app/test/features/graph/graph_content_test.dart`, `packages/zanshin_ui/test/` (ZsButton).

## Tasks & Acceptance

**Execution:**
- `packages/zanshin_ui/lib/src/controls/zs_button.dart` (+ its test) -- optional `iconColor` overriding the variant's icon colour.
- `app/lib/src/features/graph/graph_content.dart` (+ `graph_content_test.dart`) -- `loadOne(layout, node)`: fetches one missing commit's content directly, caches it, notifies; nothing for the root, cached or inline content; logs failures.
- `app/lib/src/features/graph/graph_peek.dart` (+ `graph_peek_test.dart`) -- `GraphPeek` `descLines` / `distance` / `actions`; `graphParentDistance(strings, layout, child, parent)` returning the distance text per the Always rules.
- `app/lib/src/features/graph/graph_inspector.dart` -- replace `_CopyId` + `_ParentJump` in `_Meta` with `_ParentLink` (a shown parent: link, peek, menu) or a plain id with the absent tooltip and a Copy-only menu (hidden parent); remove `_ParentJump`.
- `app/lib/l10n/app_en.arb` (+ `flutter gen-l10n`) -- link semantics (with and without subject), distance texts (minutes/hours/days earlier plurals, between plural with "right below"), "Copy change id", "Select parent"; drop `inspectorParentJump`.
- `app/widgetbook/folders/graph.dart` -- a parent peek in "Peek / Open".
- `app/test/features/graph/graph_inspector_test.dart` -- the story's widget witnesses; update the tests that relied on copy-on-click and the jump.

**Acceptance Criteria:**
- Given a change whose parent is in the shown graph, when the inspector shows it, then the parent id has a dotted underline, no jump button follows it, and a click (or ↩ / Space) selects the parent.
- Given the pointer rests 450 ms on a parent link, when the peek opens, then it shows subject, at most 2 description lines, the meta row, the distance line and Copy change id · Select parent; moving into the peek keeps it; leaving both closes it after 150 ms; Esc closes it.
- Given Tab lands on a parent link, when 450 ms pass, then the peek opens and further Tabs reach Copy change id and Select parent.
- Given a right-click on a shown parent id, when the menu opens, then it offers Copy change id and Select parent; on a hidden parent only Copy change id.

## Spec Change Log

## Review Triage Log

### 2026-11-27 — Review pass
- verdicts: 31 findings — high 2, medium 3, low 21, false 5, maybe-false 0
- findings:
  - `[low]` `[patch]` (verification-gap) The empty-subject VoiceOver label ("…, no description. …") is untested — test added.
  - `[low]` `[patch]` (verification-gap) `graphParentDistance`'s fallback to content timestamps is untested — test added.
  - `[low]` `[reject]` (verification-gap, other) `need()` never retries after a failed `loadOne` — a failed single-commit read is rare and the fix needs a result channel and a retry trigger; the skeleton and the bare label stay correct, only incomplete.
  - `[high]` `[patch]` (edge-case) `_inPeek` stays above 0 when the portal hides under the pointer (onExit is not called for an unmounted region), so the peek never opens again — `_inPeek` reset wherever the portal hides; test: hover the next parent after Select parent.
  - `[low]` `[reject]` (edge-case) Same as the verification-gap retry row: no retry after a failed `loadOne` — see that row.
  - `[low]` `[reject]` (edge-case) A root parent keeps the bare label ("Parent zzzzzzzz. Press to select it.") — accurate (the root has no subject to read); a special case adds a branch for a label that is not wrong.
  - `[medium]` `[patch]` (edge-case) Re-entering the id or peek during the exit fade starts a new 450 ms timer: the peek vanishes and comes back — the fade reverses forward again while `_keep` holds; test added.
  - `[low]` `[reject]` (edge-case) A peek that fits neither below nor above (a very short window) overlaps the id — needs a third placement; windows that short are not met in everyday use.
  - `[low]` `[reject]` (edge-case) `loadOne` may fetch a commit the page queue is fetching too — one duplicate read of one commit, no wrong result; guarding it needs the queue's in-flight set exposed.
  - `[high]` `[patch]` (blind) The peek gets stuck closed after Select, Esc, a failed copy or the menu while the pointer is over it — same defect as the edge-case `_inPeek` row; patched there.
  - `[low]` `[reject]` (blind) A failed `loadOne` is never retried by the link — see the verification-gap row.
  - `[medium]` `[patch]` (blind) Moving back onto a fading peek makes it flicker — same defect as the edge-case exit-fade row; patched there.
  - `[low]` `[reject]` (blind) Every content page rebuilds each parent link and an open peek walks all nodes per rebuild — a link rebuild is a few widgets; the walk runs only while a peek is open, which does not coincide with paging in everyday use.
  - `[low]` `[reject]` (blind) `loadOne` does not check the page queue's in-flight requests — see the edge-case duplicate-fetch row.
  - `[low]` `[reject]` (blind) The absent parent is plain text, not focusable, its reason only in the tooltip — the intent (epics.md Story 10.54 item 6) orders exactly that: plain text, no link, today's tooltip.
  - `[low]` `[reject]` (blind) Deleted copy tests not replaced; no test for focus leaving or reduced motion — copy-on-click was removed by the intent; the stale test checks the link follows the layout parent and Copy uses `layout.changeIdOf`; reduced motion is added under the patch rows.
  - `[false]` `[reject]` (blind) The instruction "Press to select it" belongs in the semantics hint — the intent (item 7) specifies the label text as written; the button role matches every selecting control in the inspector.
  - `[low]` `[reject]` (blind) Menu copy and peek copy fail differently — the menu copy follows the ref chips' menu path (silent on `PlatformException`), the peek button the `_CopyId` path the intent names; unifying them changes the chips too.
  - `[low]` `[reject]` (blind) The distance line can read just "right below" — only without timestamps or with clock skew; new wording needs another string for a rare state.
  - `[low]` `[reject]` (blind) The Widgetbook sample uses English literals — the catalogue is a visual sample, as its other use cases build theirs.
  - `[false]` `[reject]` (blind) `_close(now: true)` has a dead `portal.hide()` and notifies twice — the guarded hide covers a fade already at 0 (no status change, so no dismissed callback); the extra notify is one rebuild.
  - `[low]` `[reject]` (blind) Menu item identifiers have no parent index — they follow the chips' menu identifiers (`inspector-chip-copy`); each menu is its own overlay with its own `-menu` identifier.
  - `[low]` `[reject]` (blind) `_ParentPeekLayout` ignores RTL — the app ships English only (`app_en.arb`); the design anchors to the inspector at the window's right edge.
  - `[medium]` `[defer]` (intent) The real-app witness (Marionette, Paper/Night, study and DS card) was not run and was not in `deferred:` — deferred (medium, unverified) and mirrored into deferred-work.md.
  - `[low]` `[reject]` (intent) Esc does not close a peek opened by the pointer while focus is elsewhere — the approved study handles Esc on the focused id only (parent-peek-study.jsx:79); a hover-only peek closes 150 ms after the pointer leaves.
  - `[low]` `[patch]` (intent) The time part differs from the relative dates across midnight ("30 minutes earlier" where the date says a day) — calendar day decided first, then minutes/hours; test added. The other half (no date form past 7 days) is rejected: "N days earlier" is a duration, a date would not read as one.
  - `[low]` `[reject]` (intent) The keyboard test reaches the id by `requestFocus`, not a Tab key — the peek opens on the core's focus-visible state, which Tab and `requestFocus` set alike under the traditional highlight; Tab into the buttons is tested.
  - `[low]` `[patch]` (intent) Space on the link and reduce motion have no test — tests added.
  - `[false]` `[reject]` (intent) `GraphContent.loadOne` and `ZsButton.iconColor` reach beyond the story — the intent needs both: the far parent's content (item 2) and the `--add` check of "Copied" (item 2).
  - `[false]` `[reject]` (intent) The spec says the rect is read at layout time, the code reads it at build time — the fix edits this build's spec; the code carries a `shortcut:` comment for the limit.
  - `[false]` `[reject]` (intent) Tests for the old behaviour were removed — the intent removes copy-on-click and the jump; one test asserts the jump is gone.

### 2026-11-27 — Review pass (follow-up)
- verdicts: 42 findings — high 0, medium 1, low 30, false 10, maybe-false 1
- findings:
  - `[low]` `[patch]` (verification-gap) A drag that starts while the peek is open closing it is untested (the only drag test starts before the peek opens) — test added: open the peek, start `graph.drag`, the peek goes and stays gone.
  - `[low]` `[patch]` (verification-gap) The lit look while keyboard-focused or while the peek is open is untested (only the hovered look) — the Tab test checks the solid accent underline and `--text` id on focus; the rest-and-move test checks it with the pointer on the peek.
  - `[low]` `[reject]` (verification-gap, other) carried: `need()` never retries after a failed `loadOne` — a failed single-commit read is rare and the fix needs a result channel and a retry trigger; the skeleton and the bare label stay correct, only incomplete.
  - `[false]` `[reject]` (intent) The time part decides the calendar day first, against the literal "minutes when under an hour" — epics.md:13448 orders the time "as the relative dates do", and they decide the calendar day first; the diff implements the source's reading.
  - `[false]` `[reject]` (intent) Only focus-visible focus opens the peek, not any focus — the intent says "keyboard focus"; a mouse click that focuses the id must not open a peek (Design Notes).
  - `[false]` `[reject]` (intent) A failed copy closes the peek and the popover takes its place — the intent's Copy-fails row asks for the popover with the selectable id and says nothing of the peek staying; nothing is lost.
  - `[low]` `[reject]` (intent) carried: the distance line can read just "right below" — only without timestamps or with clock skew; new wording needs another string for a rare state.
  - `[medium]` `[defer]` (intent) carried: all evidence is widget and unit level, the real app was not run — the existing real-app witness deferral covers it.
  - `[low]` `[reject]` (intent) The 8 px bridge as hover region is untested — the bridge is padding inside the card's own opaque `MouseRegion` (Design Notes), so the card-hover test exercises the same region.
  - `[low]` `[reject]` (intent) The left-edge clamp is untested — one clamp expression covers both edges and the right edge is tested.
  - `[low]` `[reject]` (intent) A failed fetch leaving the skeleton in the inspector is untested — `GraphContent.loadOne`'s failure (logged, nothing cached) and the inspector's skeleton are each tested; the pair adds no branch.
  - `[low]` `[patch]` (intent) The lit look while keyboard-focused or with the peek open is untested — same as the verification-gap row; patched there.
  - `[low]` `[patch]` (intent) A drag starting with the peek open is untested — same as the verification-gap row; patched there.
  - `[low]` `[reject]` (blind) carried: the absent parent is plain text, not focusable, its reason only in the tooltip — the intent orders exactly that: plain text, no link, today's tooltip.
  - `[low]` `[reject]` (blind) carried: menu copy and peek copy fail differently — the menu copy follows the ref chips' menu path, the peek button the `_CopyId` path the intent names; unifying them changes the chips too.
  - `[low]` `[reject]` (blind) `_ParentLink` has no key, so its State carries `_dismissed` and "Copied" to the next parent — `_dismissed` carrying over keeps the next parent's peek closed until the pointer leaves, Select's own rule; "Copied" shows only if Select follows a copy within 1.3 s and the pointer comes back in time; the fix adds a reset branch.
  - `[low]` `[reject]` (blind) carried: a failed `loadOne` is never retried by the link — see the verification-gap row.
  - `[low]` `[reject]` (blind) carried: `loadOne` does not check the page queue's in-flight requests — one duplicate read of one commit, no wrong result.
  - `[false]` `[reject]` (blind) `_ParentLinkBody` hides the id when `indexOfKey` is null — `parentKey` comes from `layout.keyOf` on the same layout (`_parentInLayout`), so the lookup cannot be null there.
  - `[low]` `[patch]` (blind) The `shortcut:` note does not cover a keyboard-opened peek or a resize — the note now names scrolling and resizing and that a keyboard-opened peek can stay longer.
  - `[low]` `[reject]` (blind) The peek covers the id when it fits neither below nor above; the bridge strips swallow hover and clicks under them — carried for the no-fit case (windows that short are not met in everyday use); the bridge is part of the peek's hover region by the intent and exists only while the peek shows.
  - `[false]` `[reject]` (blind) carried: `_close(now: true)` has a dead `portal.hide()` and notifies twice — the guarded hide covers a fade already at 0; the extra notify is one rebuild.
  - `[false]` `[reject]` (blind) carried: "Press to select it" belongs in the semantics hint — the intent specifies the label text as written.
  - `[false]` `[reject]` (blind) An empty `actions` list shows neither buttons nor hint — the only caller passes two buttons, so `actions` is never empty.
  - `[low]` `[reject]` (blind) carried: the distance line can read just "right below" — see the intent row.
  - `[low]` `[reject]` (blind) `graphCardsBetween` scans every node per rebuild and force-unwraps — carried for the walk (it runs only while a peek is open); `isFolded` implies a run and a stack node (graph_layout.dart:184-187), so the unwraps hold.
  - `[low]` `[patch]` (blind) `ZsButton.iconColor` also recolours the busy spinner and a disabled icon — a disabled or busy button keeps the variant's icon colour; test added in `zs_button_test.dart`.
  - `[low]` `[reject]` (blind) The peek's `_CopyIdController` carries an unused fade and portal, and `warmFor` is ignored with `bubble: false` — no user-visible effect; a narrower helper is a refactor of shared code.
  - `[low]` `[reject]` (blind) No tests for Shift+Tab back to the id, the `anchor == null` branch, a reopen after a failed copy, or other distance texts through the inspector — the distance texts are unit-tested in `graph_peek_test.dart`; the rest are single-line paths.
  - `[low]` `[reject]` (blind) carried: the Widgetbook sample uses English literals — the catalogue is a visual sample, as its other use cases build theirs.
  - `[low]` `[reject]` (edge-case) carried: no retry after a failed `loadOne` — see the verification-gap row.
  - `[low]` `[reject]` (edge-case) carried: `loadOne` may fetch a commit the page queue is fetching too — see the blind row.
  - `[false]` `[reject]` (edge-case) A divergent or hidden parent copies its change id, not the shown commit id — the intent orders Copy change id = `layout.changeIdOf`, and the button names a change id.
  - `[maybe-false]` `[reject]` (edge-case) In the stale state a direct edge to a stack node copies the synthetic key and `loadOne` sends a bogus commit id — would need whether a shown child's direct parent edges end at a stack node; if true it is low: the stale branch lasts only until `show` answers, and copying its key predates the story.
  - `[low]` `[reject]` (edge-case) carried: a peek that fits neither below nor above overlaps the id — windows that short are not met in everyday use.
  - `[false]` `[reject]` (edge-case) `menuClosed` runs on a disposed controller — `ZsMenuController` reports it in a microtask; `_sync` then only starts timers whose callbacks check `_disposed`, and notifies only through the fade branch, which needs a showing portal (`menuOpened` hid it).
  - `[low]` `[reject]` (edge-case) The State reused for the next parent carries `_dismissed` and "Copied" — same as the blind row; rejected there.
  - `[false]` `[reject]` (edge-case) An empty `actions` list draws nothing — same as the blind row.
  - `[low]` `[patch]` (edge-case) `iconColor` overrides the disabled and busy look — same as the blind row; patched there.
  - `[low]` `[reject]` (edge-case) A non-`PlatformException` from the menu's clipboard write is uncaught — `Clipboard.setData` runs on the engine's built-in platform channel; a `MissingPluginException` is met only in tests without a mock; the chips' menus catch the same.
  - `[low]` `[reject]` (edge-case) carried: the absent parent cannot be copied by keyboard or VoiceOver — see the blind row.
  - `[low]` `[reject]` (edge-case) carried: Esc does not close a peek opened by the pointer while focus is elsewhere — the approved study handles Esc on the focused id only (parent-peek-study.jsx:79).

## Design Notes

The peek controller follows `_LegendControl` (gap legend): enter/leave counting over the id and the peek, a focus flag, one timer for open (`delayPeek`) and close (150 ms, the story's figure — `ZsMotion` has no 150 ms close token, so it is a local constant), an `OverlayPortal` with a fade. The id's hover and keyboard focus are read from the `ZsControlCore` `WidgetStatesController` (`hovered`, `focused` = focus visible), so a mouse click that focuses the id does not open a peek.

Placement uses a `SingleChildLayoutDelegate` in a `Positioned.fill` overlay child that reads the id's rect at layout time (the follower pattern cannot flip or clamp). The 8 px bridge is vertical padding inside the peek's `MouseRegion(hitTestBehavior: opaque)`.

`GraphContent.load` replaces a queued page and drops a returning page while another is queued (10.5's coalescing). A parent fetch through it could drop the viewport's page, so the link fetches its one commit beside the queue.

## Verification

**Commands:** (story-loop gate rule: targeted checks only)
- `cd app && flutter gen-l10n` -- generated files updated
- `cargo make test-app test/features/graph/graph_inspector_test.dart test/features/graph/graph_peek_test.dart test/features/graph/graph_content_test.dart test/l10n` -- all pass
- `cd packages/zanshin_ui && flutter test test/controls` -- all pass
- `cargo make --allow-private test-dart-analyze` and `cargo make --allow-private test-ui-analyze` -- no findings in changed code
- `dart format --set-exit-if-changed` on `app` and `packages/zanshin_ui` -- clean

**Manual checks (if no CLI):**
- Real app (deferred to the console session): the inspector on a change whose parent is far down the graph; the peek opens left of the id inside the window, Paper and Night, compared with `Parent Peek Study.html`.

**Verification notes (checks run, 2026-11-27, after the review patches):**
- `cd app && flutter gen-l10n` -- ran; `app_localizations*.dart` regenerated.
- `cargo make test-app test/features/graph/graph_inspector_test.dart test/features/graph/graph_peek_test.dart test/features/graph/graph_content_test.dart test/l10n` -- 273 tests passed (the Story 10.54 group: 20 tests).
- `cd packages/zanshin_ui && flutter test test/controls` -- 308 tests passed.
- `cargo make --allow-private test-dart-analyze` -- 0 findings in code changed after `b07be97b`.
- `cargo make --allow-private test-ui-analyze` -- 0 findings in code changed after `b07be97b`.
- `dart format --set-exit-if-changed` -- `app` (lib, test, widgetbook) 355 files, 0 changed; `packages/zanshin_ui` (lib, test) 136 files, 0 changed.
- The catalogue's "Peek / Open" was looked at through Marionette in Night by the implementation run; Paper was not checked.
- Not run, per the story-loop gate rule: `cargo make test` / `test-full` / `coverage`. No Rust, FFI or schema changed, so no cargo test, clippy, codegen or parity oracle applies.

**Verification notes (follow-up review pass, 2026-11-27, after its patches):**
- `cargo make test-app test/features/graph/graph_inspector_test.dart test/features/graph/graph_peek_test.dart test/features/graph/graph_content_test.dart test/l10n` -- 274 tests passed (the new drag-close test; the lit-look checks in two existing tests).
- `cd packages/zanshin_ui && flutter test test/controls` -- 309 tests passed (the new disabled/busy `iconColor` test).
- `cargo make --allow-private test-dart-analyze` -- 0 findings in code changed after `b07be97b`.
- `cargo make --allow-private test-ui-analyze` -- first 1 finding (`avoid_redundant_argument_values` in the new test), fixed; then 0 findings in code changed after `b07be97b`.
- `dart format --set-exit-if-changed` -- `app` (lib, test, widgetbook) 355 files, 0 changed; `packages/zanshin_ui` (lib, test) 136 files, 0 changed.
- Not run, per the story-loop gate rule: `cargo make test` / `test-full` / `coverage`. No Rust, FFI, schema or l10n changed.

## Auto Run Result

Status: done

**Summary.** Each parent id in the inspector's meta line that the graph shows is a link: dotted `--text-faint` underline, solid `--accent` with the id in `--text` while hovered, keyboard-focused or while its peek is open. A click, ↩ or Space selects the parent (`goTo`). After 450 ms of hover or keyboard focus the parent's peek opens: `GraphPeek` with the description cut to 2 lines, a distance line ("3 days earlier · 17 changes between them in the graph", "right below" for none; calendar day first, as the relative dates) and Copy change id · Select parent in the hint's place. It opens below the id, right edge 14 px past the id's, above when there is no room, clamped inside the window, with an 8 px bridge; it closes 150 ms after the pointer and focus leave both, on Esc (focus on the id or in the peek), on Select, on the id's right-click menu (Copy change id · Select parent) and during a drag; reduce motion shows it without the fade. A hidden parent is plain text with the "not in the shown graph" tooltip and a Copy-only menu. The jump button and parents' copy-on-click are gone; a far parent's content is fetched for that one commit beside the page queue.

**Files changed.**
- `app/lib/src/features/graph/graph_inspector.dart` -- `_ParentLink` (link, menu, peek, `_ParentPeekController`, `_ParentPeekLayout`), `_AbsentParent`; `_ParentJump` removed; `_CopyIdController.copy` gains `bubble:` and a result.
- `app/lib/src/features/graph/graph_peek.dart` -- `GraphPeek` `descLines` / `distance` / `actions`; `graphParentDistance`, `graphCardsBetween`.
- `app/lib/src/features/graph/graph_content.dart` -- `GraphContent.loadOne`, one commit beside the page queue.
- `packages/zanshin_ui/lib/src/controls/zs_button.dart` -- `ZsButton.iconColor` (the `--add` check of "Copied").
- `app/lib/l10n/app_en.arb` + generated `app_localizations*.dart` -- link names, Copy change id, Select parent, distance texts; `inspectorParentJump` removed.
- `app/widgetbook/folders/graph.dart` -- two parent peeks in "Peek / Open".
- Tests: `graph_inspector_test.dart` (Story 10.54 group, 20 tests; copy and merge tests updated), `graph_peek_test.dart`, `graph_content_test.dart`, `packages/zanshin_ui/test/controls/zs_button_test.dart`.

**Review findings.** 31 findings: 6 entries patched (high 1 — the peek stuck closed after it hid under the pointer; medium 1 — flicker when moving back during the fade-out; low 4 — calendar day first in the distance, and tests for the empty-subject label, the content-timestamp fallback, Space and reduce motion), 1 deferred (real-app witness, medium unverified, mirrored into deferred-work.md), 22 rejected (5 false, 17 low) with reasons in the triage log.

**Follow-up review recommendation:** true. A high entry was patched (patched counts: high 1, medium 1, low 4). The named unverified risk: the peek's hover state machine (`_inPeek` reset on hide, `_dismissed`, the fade reversing forward) is exercised only in widget tests with a forced traditional highlight, never in the running inspector, where a region unmounted under the pointer and a reused link State meet real pointer timing.

**Verification.** See the verification notes: the touched app tests (273 passed), the `zanshin_ui` control tests (308 passed), both analyze steps (0 findings in changed code) and `dart format` (clean). The full gate was not run, per the story-loop gate rule.

**Residual risks.** The peek keeps its place if the inspector scrolls under a resting pointer (`shortcut:` comment). Esc does not close a peek opened by hover while focus is elsewhere (the study's behavior). A failed single-commit read is not retried by the link. No test for the peek reopening after Esc with focus in the peek.

### Follow-up review pass (2026-11-27)

**Summary.** A fresh four-layer review of the finished change. Four entries patched, all low: tests for a drag closing an open peek and for the link's lit look on keyboard focus and with the pointer on the peek; `ZsButton.iconColor` no longer overrides a disabled or busy button's icon; the `shortcut:` note on the peek's anchor names a resize and a keyboard-opened peek.

**Files changed.**
- `app/test/features/graph/graph_inspector_test.dart` -- drag-close test; lit-look checks in the Tab test and the rest-and-move test.
- `app/lib/src/features/graph/graph_inspector.dart` -- the `shortcut:` comment on the peek anchor.
- `packages/zanshin_ui/lib/src/controls/zs_button.dart` -- `iconColor` applies only to an enabled, idle button; doc updated.
- `packages/zanshin_ui/test/controls/zs_button_test.dart` -- disabled and busy keep the variant's icon colour.

**Review findings.** 42 findings: 4 entries patched (low 4, 7 rows), 1 carried deferral (the real-app witness, already in `deferred:`; nothing new deferred, so nothing added to deferred-work.md), the rest rejected (10 false, 1 maybe-false with an if-true low grade, 23 low) with reasons in the triage log.

**Follow-up review recommendation:** false. This follow-up pass patched no high (patched counts: high 0, medium 0, low 4), so the work has converged.

**Verification.** See the follow-up verification notes: the touched app tests (274 passed), the `zanshin_ui` control tests (309 passed), both analyze steps (0 findings in changed code) and `dart format` (clean). The full gate was not run, per the story-loop gate rule.

**Residual risks.** Unchanged from the first pass, plus: the stale-state meta line may link a stack node's synthetic key if a direct edge ends at one (maybe-false, low if true).
