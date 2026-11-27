---
title: 'Story 10.51 — Small fixes from feedback: Rename on the old name, tag circle, peek beside its card, conflicts in the file list, Reload as an icon, @ starts with nothing picked'
type: 'feature'
created: '2026-11-27'
status: 'done'
baseline_revision: '5d81e9d9fdb5a041ed189eeef4684b3384a6218e'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/project-context.md'
warnings: ['multiple-goals', 'oversized']
deferred:
  - summary: >-
      Reload uses the `revert` glyph mirrored because the design system has no `reload` glyph.
    evidence: |-
      sync_island.dart `_ReloadButton` carries a `shortcut:` comment; the Feedback Study draws its own local `reload` path, and ds_parity_test.dart pins the app's icon set to the DS glyphs.json (65 names, no reload). A DS glyph goes through the design-artifacts skill in a console session.
    location: >-
      app/lib/src/features/sync/sync_island.dart
    severity: low
  - summary: >-
      Reload's busy state is the DS IconButton spinner, not the turning glyph (dimmed under reduce motion) the story names.
    evidence: |-
      epics.md Story 10.51 item 5 asks that the glyph turn while the reads run and dim under reduce motion; ZsIconButton has only `busy` (a ZsSpinner in the glyph's place, as Fetch shows it). A turning-glyph state needs a DS IconButton variant.
    location: >-
      app/lib/src/features/sync/sync_island.dart
    severity: low
  - summary: >-
      The real-app witness (inspector open, narrow graph, the @ card stays clickable) and the Paper/Night check of the new DS states were not run.
    evidence: |-
      Unattended run, no Marionette session. Unit tests cover graphPeekPosition / graphTooltipPosition with synthetic rects and the card and file rows in widget tests; whether the canvas's unobscured area with the inspector open gives the expected placement is only settled in the running app.
    location: >-
      app/lib/src/features/graph/graph_canvas.dart
    severity: medium (unverified)
---

<intent-contract>

## Intent

**Problem:** Six small gaps Ralph found in the running app (epics.md Story 10.51): Rename… opens empty; a card without tags has no way to add one on hover; the peek can cover its own card (with the inspector open the clamp lands it on the card and blocks clicks); conflicted files look clean in the inspector's file list; Reload is a text button that shows neither progress nor result; @ opens with every file picked, so files that arrive later silently fall out of "everything".

**Approach:** Six local fixes in the app (no bridge change): an initial text on `GraphNameRequest`; a tag add circle in `RenderGraphCard`; a never-overlap placement rule for `graphPeekPosition` / `graphTooltipPosition`; a conflict glyph on file and folder rows; Reload as an icon button driven by a new `SyncModel.reload()` that awaits the three reads and toasts the outcome; @ starting with no pick and a "Commit all" composer that runs bare `jj commit`.

## Boundaries & Constraints

**Always:**
- Strings go through `app/lib/l10n/app_en.arb` (ICU where a count shows) and `flutter gen-l10n` output is committed.
- Colours and sizes from the DS token layer (`ZsColors`, `ZsMetrics`, `ZsType`); the conflict glyph is `ZI.conflict` at `ZsIconSize.sm` in `colors.warn` (the header's Conflict flag).
- The tag circle copies the bookmark circle (20 px, card fill, ring, glyph 12, reveal fade, disabled opacity while actions are off), on the card's bottom edge at the right where the tag pill sits; never on root, never on a card with tags.
- Placement: a peek goes right of its card (8 px gap), else left, else above, else below; if none fits inside the unobscured area, no peek shows. It never overlaps the card.
- Reload: one run at a time (button and ⌘R do nothing while it runs); "Up to date" only when the graph's operation id and the remotes (`fetchRemotes`, `pushRemotes`, remote names) are unchanged; no toast when the graph ends in an error (that error shows as today).
- @ with no pick runs bare `jj commit` (`GraphCommit` with no paths), so a file that arrived after the inspector opened is committed too.

**Never:** tag rename; a Reload that fetches; resolving conflicts from the list; a new FFI read; editing anything under `design/` or `design_system/` by hand; a confirm dialog; changing the peek's look or timing.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Peek, room right | card with space to its right | peek at `card.right + 8`, top at card top clamped into area | — |
| Peek, inspector open | no room right or left, room above | peek above the card, its bottom 8 px over the card top | — |
| Peek, only below | no room right/left/above | peek 8 px below the card | — |
| Peek, no room | no side fits | no peek painted, nothing hit-testable over the card | — |
| Tooltip, tag circle | target on the bottom edge | above the card when it fits, else below; never on the card | none fits: no tooltip |
| Reload unchanged | same op id and remotes | toast "Up to date" | graph error after reload → no toast |
| Reload new op | layout op id differs | toast "The graph is at a new operation" (both changed → combined text) | — |
| @ nothing picked | @ selected, no pick | button "Commit all", preview shows every file in the selected part, command `jj commit` | — |

</intent-contract>

## Code Map

- `app/lib/src/features/graph/graph_card_menu.dart:108` -- `GraphNameRequest`: add `initialText` (default ''). Rename… rows at `:527` (card bookmark popover) pass `initialText: name`.
- `app/lib/src/features/bookmarks/list_rail_item.dart:171` -- Bookmarks list Rename… request: pass `initialText: name`.
- `app/lib/src/features/graph/graph_name_sheet.dart:63,190` -- `_NameSheetController`: when the sheet's own `initialText` is empty, start on `request.initialText` with the whole text selected (`TextSelection(baseOffset: 0, extentOffset: len)`); the sheet's `initialText` (catalogue "as if typed") keeps its behaviour.
- `app/lib/src/features/graph/render_graph_card.dart` -- `_layoutTagLegend` (`:748`) lays out a `_tagAdd` rect (bottom edge mirror of `_add`, `:734`) when not root and no tags; paint beside `_add` (`:951-960`, glyph `_icons.tag`, its own `_pointerOnTagAdd`); `_areaAt` (`:1058`) → `_Area.tags`; hover (`:1090`) and `_hoverAreaAt` (`:1102`) → `GraphCardHoverPart.tags` with tooltip `cardAddTag`; `_onTapUp`/`_semanticTags` anchor `_tagLegend ?? _tagAdd ?? _card`; semantics action "Add a tag" when tags are empty; `debugSlots` adds `GraphCardSlot.addTag`.
- `app/lib/src/features/graph/graph_card.dart:53` -- `GraphCardHoverPart.tags` doc now covers the circle.
- `app/lib/src/features/graph/graph_peek.dart:25,40` -- `graphPeekPosition` → `Offset?` (right, left, above, below, null); `graphTooltipPosition` → `Offset?` (above the card ∪ target, else below, else null; centred on the target, clamped horizontally).
- `app/lib/src/features/graph/graph_canvas.dart:1990-2020` -- `_PeekLayout` / `_TipLayout`: on null, place the child past the layer's bottom-right corner (the layer `Stack` clips and `RenderBox.hitTest` rejects points outside its size).
- `app/lib/src/features/graph/graph_stack_popover.dart:317` -- member peek: same null handling.
- `app/lib/src/features/graph/inspector_file_row.dart` -- new `conflict` flag: glyph after the name and quiet word, outside the Viewed dimming (Viewed now fades the text colours instead of wrapping the label in `Opacity`); tooltip `inspectorFileConflictTooltip`, semantics adds `inspectorConflict`.
- `app/lib/src/features/graph/inspector_folder_row.dart` -- new `conflict` flag: glyph after the name; tooltip `inspectorFolderConflictTooltip`; semantics adds it.
- `app/lib/src/features/graph/graph_inspector.dart` -- `InspectorViewModel.isConflicted(path)` from `_entry?.change.conflictedPaths`; `_ChangesRow` (`:3921`, `:3939`) passes `conflict`; `_fetch` (`:1497-1503`) no longer pre-picks @; new `commitsAll` getter; `_composer` (`:1136`) allows no pick when `commitsAll` (bare `GraphCommit`); composer view (`:4384`) shows all files as selected and the label `inspectorCommitAll` while `commitsAll`.
- `app/lib/src/features/sync/sync_model.dart` -- `refresh` constructor callback (the session's awaited refresh), `reloading`, `remoteNames` getter, `Future<void> reload()` (guarded, awaits session refresh + `GraphViewModel.reloaded()` + `reloadRemotes()`, compares, toasts).
- `app/lib/src/features/graph/active_graph.dart:22` -- `GraphMenuSync.reload()`.
- `app/lib/src/features/graph/graph_view_model.dart:567,947` -- `Future<void> reloaded()`: requests a layout and completes when the request (and any queued after it) settles; completed on dispose.
- `app/lib/src/features/projects/project_session.dart:464` -- `Future<void> refreshed()`: `refresh()` then the read queue's tail.
- `app/lib/src/features/home/project_scope.dart:317` -- `syncModel` provider passes `refresh: session.refreshed` (provider body only; no generated-code change).
- `app/lib/src/features/home/project_graph_host_view_model.dart:44` -- `reload()` delegates to `_scope?.sync.reload()` (falls back to `_session.refresh()` without a scope).
- `app/lib/src/app/menu/app_menu_model.dart:518` -- ⌘R runs `graph.value?.sync?.reload()` when a graph with sync is mounted, else today's refresh path.
- `app/lib/src/features/sync/sync_island.dart:37` -- Reload as `ZsIconButton` (glyph: `ZI.revert` mirrored, see Design Notes), tooltip "Reload (⌘R)", `busy: sync.reloading`.
- Tests: `app/test/features/graph/graph_peek_test.dart`, `graph_card_test.dart`, `graph_name_sheet_test.dart` (or the card-menu / list tests that open Rename…), `inspector_*` / `graph_inspector_test.dart`, `app/test/features/sync/sync_model_test.dart`, `sync_island` usage in `push_sheet_test.dart`, `app/test/app/menu/app_menu_model_test.dart`.

## Tasks & Acceptance

**Execution:**
- `app/lib/l10n/app_en.arb` -- add `cardAddTag` ("Add a tag"), `inspectorCommitAll` ("Commit all"), `inspectorConflict` ("Conflict"), `inspectorFileConflictTooltip` ("{path} · conflict"), `inspectorFolderConflictTooltip` ("{path} · holds a conflict"), `syncReloadUpToDate` ("Up to date"), `syncReloadNewOperation` ("The graph is at a new operation"), `syncReloadRemotesChanged` ("The remotes changed"), `syncReloadBoth` ("The graph is at a new operation and the remotes changed"); `graphReloadTooltip` becomes "Reload (⌘R)" if not already; run `flutter gen-l10n`.
- Item 1 files (`graph_card_menu.dart`, `list_rail_item.dart`, `graph_name_sheet.dart`) -- initial text, selected -- Rename starts on the old name.
- Item 2 (`render_graph_card.dart`, `graph_card.dart`) -- tag add circle -- matches DS `ChangeCard` `onTag`.
- Item 3 (`graph_peek.dart`, `graph_canvas.dart`, `graph_stack_popover.dart`) -- never-overlap placement.
- Item 4 (`inspector_file_row.dart`, `inspector_folder_row.dart`, `graph_inspector.dart`) -- conflict glyph -- matches DS `FileRow` `conflict`.
- Item 5 (`sync_model.dart`, `active_graph.dart`, `graph_view_model.dart`, `project_session.dart`, `project_scope.dart`, `project_graph_host_view_model.dart`, `app_menu_model.dart`, `sync_island.dart`) -- Reload icon, busy, toast.
- Item 6 (`graph_inspector.dart`) -- no pre-pick on @, "Commit all".
- Tests -- one widget/unit test per witness below; update tests that assumed @ starts all picked or the old position records.

**Acceptance Criteria:**
- Given a local bookmark `feat`, when Rename… opens from the card popover or the Bookmarks list, then the field holds `feat` fully selected and typing `x` leaves `x`.
- Given a non-root card with no tags, when hovered, then a tag circle shows on its bottom-right edge with tooltip "Add a tag", and a click opens the tag popover; a card with tags shows its pill and no circle.
- Given any card rect, peek size and area, when `graphPeekPosition` returns an offset, then the peek rect does not overlap the card, and it returns null when no side fits.
- Given a change whose `conflictedPaths` holds `a/b.txt`, when the inspector lists it (flat and tree), then `b.txt`'s row and folder `a` show the conflict glyph, a clean row does not, and a Viewed conflicted row keeps the glyph at full opacity.
- Given Reload is pressed, while the reads run the button is busy and a second press or ⌘R starts nothing; when they end with the same op and remotes, the toast reads "Up to date"; with a new op it reads "The graph is at a new operation".
- Given @ is selected, when the inspector opens, then nothing is picked, the run button reads "Commit all", and running it sends `GraphCommit` with no paths (bare `jj commit`), which also covers a file listed after opening.

## Spec Change Log

## Review Triage Log

### 2026-11-27 — Review pass
- verdicts: 44 findings — high 0, medium 2, low 38, false 3, maybe-false 1
- findings:
  - `[low]` `[patch]` (blind) Rename… opens on the old name, so ↩ at once runs `jj bookmark rename main main`, which jj refuses — confirm and ↩ now do nothing while the text equals `request.initialText`; card-menu test checks it.
  - `[low]` `[reject]` (blind) `GraphNameRequest.initialText` and `GraphNameSheet.initialText` share a name — developer-only naming; both are documented and the controller names the request's `selectedText`.
  - `[low]` `[reject]` (blind) a failed remote read (empty list) makes Reload say "The remotes changed" — needs a transient read failure during Reload; fix needs failure tracking.
  - `[low]` `[reject]` (blind) a failed project read still ends in "Up to date" — the project read logs and is retried on every operation; the graph read failing alongside suppresses the toast; fix needs new error plumbing.
  - `[low]` `[reject]` (blind) `_loadRemotes` can run twice at once (graph op change + reload) — both read the same remotes; differing fields need a remote change mid-read; pre-existing pattern.
  - `[low]` `[patch]` (blind) `SyncModel.remoteNames` getter unused — removed.
  - `[false]` `[reject]` (blind) View › Reload stays enabled while a reload runs — the story asks that ⌘R "do nothing" while it runs, which the guard does.
  - `[false]` `[reject]` (blind) presses during a run are dropped, not queued — the story says the button and ⌘R do nothing while it runs.
  - `[low]` `[reject]` (blind) a tooltip with no room above or below the card is hidden — the spec's tooltip rule (Design Notes), only at the very top and bottom of a short canvas.
  - `[low]` `[patch]` (blind) a parked peek or tooltip is only moved off, not removed — the layouts are now inside `ClipRect` (same fix as the edge-case clipping row); peeks are `ExcludeSemantics`.
  - `[low]` `[reject]` (blind) conflicts in unlisted or masked files show no glyph — the story scopes rows; the header's Conflict flag still shows; a hint is new UI.
  - `[low]` `[reject]` (blind) the mask hint reads "none picked" while Commit all commits hidden files — consistent with the story: nothing is picked and the button names "Commit all"; masks hide rows only (epic rule).
  - `[low]` `[reject]` (blind) `isConflicted` uses `List.contains` per row — conflicted path lists are short; no measured cost.
  - `[low]` `[reject]` (blind) Reload stays busy while a drag holds the layout — a drag blocks clicks on Reload; the held reload runs and settles when the drag ends.
  - `[medium]` `[patch]` (blind) tests missing for `refreshed()`, the conflict labels and the folder tooltip — added a project-session test that holds the read, and the label/tooltip checks (grouped with the verification-gap rows). Dispose-settle and the no-sync fallbacks stay untested (trivial paths).
  - `[low]` `[reject]` (edge) Reload never finishes while a drag holds — same as the blind drag row.
  - `[low]` `[reject]` (edge) Reload right after open, while the first `_loadRemotes` runs, can say "remotes changed" — needs a press within the first read's few milliseconds.
  - `[low]` `[patch]` (edge) Reload before the first layout says "new operation" — `newOp` now needs a non-null starting op.
  - `[low]` `[patch]` (edge) `_pointerOnTagAdd` not reset on hover change and detach — reset beside `_pointerOnAdd`.
  - `[low]` `[reject]` (edge) a drag from inside the tag circle drags nothing — the bookmark circle behaves the same; the circle is an affordance.
  - `[low]` `[patch]` (edge) Rename to the same name — same fix as the blind rename row.
  - `[low]` `[reject]` (edge) the peek's exit drift is horizontal when it sits above or below — cosmetic 4 px drift; fix needs the placed side passed out of the layout.
  - `[low]` `[reject]` (edge) the stack popover's member peek can fall back above or below its row — the old clamp could also cover the list; the popover is not this story's surface.
  - `[low]` `[patch]` (edge) the parked child is not clipped by any ancestor (`Stack` only clips overflowing direct children) — each layout wrapped in `ClipRect`; comments corrected.
  - `[low]` `[patch]` (edge) the tooltip can land in the obscured band — above/below now require the whole tooltip inside the area; test added.
  - `[low]` `[reject]` (edge) a very long conflicted name can ellipsize the glyph — the folder head gives way first; the tooltip and VoiceOver still name the conflict.
  - `[low]` `[reject]` (edge) masked or unlisted conflicted paths — same as the blind row.
  - `[low]` `[patch]` (edge) the mirrored button makes the busy spinner turn backwards — mirrored only while not busy.
  - `[low]` `[patch]` (edge, claim) "Up to date" claim can fail before the first layout — covered by the `newOp` fix; the in-flight first read part is the rejected row above.
  - `[low]` `[reject]` (edge, claim) busy until the drag ends — same as the drag row.
  - `[medium]` `[patch]` (gap) `refreshed()` untested; Reload could end before the project read — new `project_session_test.dart` case with a held read (`FakeProjectRepos.readGate`).
  - `[low]` `[patch]` (gap) Viewed now fades colours, untested — the conflict test asserts the viewed name alpha is .55 × the unviewed one.
  - `[low]` `[patch]` (gap) conflict semantics labels and folder tooltip untested — assertions added.
  - `[low]` `[reject]` (gap, other) exit drift — same as the edge drift row.
  - `[maybe-false]` `[defer]` (intent) the real-app placement with the inspector open is not exercised — settle with Marionette in the running app; deferred (medium, unverified).
  - `[low]` `[reject]` (intent) the tooltip rule takes the "never overlap" reading, not the side order — recorded in Design Notes.
  - `[low]` `[reject]` (intent) the tag-circle test records `openTags`, not the built popover — the popover from `openTags` is covered by the tag pill's existing tests.
  - `[low]` `[defer]` (intent) the DS `ChangeCard onTag` / `FileRow conflict` Paper/Night check was not run — part of the deferred real-app check.
  - `[low]` `[defer]` (intent) busy shows a spinner, not a disabled button or a turning glyph — deferred (DS IconButton variant).
  - `[low]` `[reject]` (intent) a failed remote/project read is not shown as an error — same as the blind read rows.
  - `[false]` `[reject]` (intent) dropped presses change 10.12's coalescing — the story asks for "do nothing while it runs".
  - `[low]` `[reject]` (intent) the stack popover inherits the new rule — same as the edge popover row.
  - `[low]` `[defer]` (intent) the `deferred:` list was empty although Design Notes defer the glyph — the three deferred items are now listed and mirrored in deferred-work.md.
  - `[low]` `[reject]` (intent) the Verification section lacked outcomes — a spec edit; outcomes recorded under Verification and Auto Run Result.

## Design Notes

- **Reload glyph (Claude proposal).** The DS has no reload glyph (only the Feedback Study's local `reload` path), and the app's icon set must equal the DS set (`ds_parity_test.dart`). `ZI.revert` mirrored horizontally is exactly the study's clockwise arrow (arrowhead top right). The island wraps the whole square `ZsIconButton` (symmetric fill, ring, spinner) in `Transform.flip(flipX: true)` with the tooltip outside it, marked `shortcut:` until the DS gets a `reload` glyph (deferred, design-artifacts in a console session).
- **Busy state.** "The glyph turns, dims under reduce motion" is realised with the DS IconButton's own `busy` state (the turning `ZsSpinner` in the glyph's place, as Fetch shows it). Recorded deviation; a turning reload glyph would need a DS IconButton variant.
- **Tooltip rule.** "The same rule" for affordance tooltips is read as: the tooltip never overlaps its card; it keeps today's vertical habit — above the card (and target), else below, else none — centred on the affordance.
- **No-fit placement.** A `SingleChildLayoutDelegate` must place its child, so null places it at `Offset(size.width, size.height)`: outside the layout, which does not hit-test outside its size; a `ClipRect` around each layout hides it (review pass: a `Stack` clips only overflowing direct children, so it did not). Peeks are `ExcludeSemantics`, so nothing reaches VoiceOver.

## Verification

**Commands (gate rule for this run: targeted checks only):**
- `cd app && flutter test test/features/graph test/features/sync test/features/bookmarks test/app/menu test/features/home` -- expected: all pass.
- `cargo make --allow-private test-dart-analyze` -- expected: no findings in changed code.
- `cd app && dart format --set-exit-if-changed lib test` -- expected: no changes.

**Manual checks (if no CLI):**
- Marionette on the real app (Ralph's screenshot case) is left to the console session.

**Checks run (2026-11-27) and outcomes:**
- `cargo make --allow-private test-app` (the app's `flutter test` with the pinned environment; covers every folder above) -- 2783 tests passed after implementation; 2785 passed after the review patches. A plain `flutter test` fails two unrelated environment-dependent tests (`remote_sync_test` git.sign-on-push, one real-repo test in `graph_actions_test.dart`) because XDG is not pinned; both pass under the cargo-make task.
- `cargo make --allow-private test-dart-analyze` -- "0 findings in code changed after b07be97b", both times.
- `cd app && dart format --set-exit-if-changed lib test` -- "328 files (0 changed)", both times.
- Not run, per the run's gate rule: `cargo make test` / `test-full` / `coverage`. No Rust, FFI, schema or jj verb changed, so no cargo test, clippy, codegen or parity oracle applies.

## Auto Run Result

Status: done

**Summary.** All six items of epics.md Story 10.51 are in the app (no bridge change):
1. Rename… starts on the bookmark's name, fully selected, in the card popover and the Bookmarks list. Confirm is off while the name is unchanged.
2. A non-root card without tags shows a tag add circle on its bottom-right edge on hover or focus ("Add a tag"); a click or the VoiceOver action opens the tag popover.
3. `graphPeekPosition` places right, else left, else above, else below, else nowhere; `graphTooltipPosition` above, else below the card, else nowhere. Neither covers its card. With no room the child is parked past a `ClipRect`ed layout.
4. Conflicted files (`Change.conflictedPaths`) and their folders show `ZI.conflict` in `--warn`, with tooltip and VoiceOver text. Viewed now fades colours, so the glyph stays whole.
5. Reload is an icon button (mirrored `revert` until the DS has a reload glyph) with the IconButton busy spinner. `SyncModel.reload` runs once at a time, awaits the project read, the graph and the remotes, then toasts "Up to date", "The graph is at a new operation", "The remotes changed" or both; none after a graph error. The top-bar button and ⌘R both use it.
6. @ starts with nothing picked; the composer reads "Commit all" and runs bare `jj commit`, so a file listed later is committed too.

**Files changed.**
- `app/lib/l10n/app_en.arb`, `app_localizations*.dart` -- nine new strings, regenerated.
- `app/lib/src/features/graph/graph_card_menu.dart`, `graph_name_sheet.dart`, `bookmarks/list_rail_item.dart` -- Rename's initial text, selection, unchanged guard.
- `app/lib/src/features/graph/render_graph_card.dart`, `graph_card.dart` -- tag add circle.
- `app/lib/src/features/graph/graph_peek.dart`, `graph_canvas.dart`, `graph_stack_popover.dart` -- placement rule, no-fit parking, `ClipRect`.
- `app/lib/src/features/graph/inspector_file_row.dart`, `inspector_folder_row.dart`, `graph_inspector.dart` -- conflict glyph, `isConflicted`, no @ pre-pick, `commitsAll`, "Commit all".
- `app/lib/src/features/sync/sync_model.dart`, `sync_island.dart`, `graph/active_graph.dart`, `graph/graph_view_model.dart`, `projects/project_session.dart`, `home/project_scope.dart`, `home/project_graph_host_view_model.dart`, `app/menu/app_menu_model.dart` -- Reload flow (`reload`, `reloaded`, `refreshed`), icon button, ⌘R routing.
- Tests: `graph_peek_test`, `graph_card_test`, `graph_card_menu_test`, `list_rail_item_test`, `graph_inspector_test` (about 20 tests now pick all first), `sync_model_test`, `project_session_test`, `project_graph_host_test`, `app_menu_model_test`, `helpers/fake_projects.dart` (`readGate`).
- `_bmad-output/implementation-artifacts/epic-10-context.md` -- recompiled (epics.md was newer).

**Review.** 44 findings: 13 patch rows (10 distinct fixes: unchanged-rename guard, dead getter, `newOp` before the first layout, tag-circle hover reset, `ClipRect` for parked children, tooltip inside the area, spinner direction, `refreshed()` test, Viewed alpha test, conflict label/tooltip tests); 5 deferred rows (3 deferred items: DS reload glyph, turning-glyph busy state, real-app Marionette and Paper/Night check); 26 rejected rows, each with its reason in the triage log (3 false: menu greying, dropped presses and coalescing are what the story asks; the rest low and either rare with a non-trivial fix, consistent with existing behaviour, or outside the story's surface).

**Follow-up review recommendation:** false. Patched entries by verdict: high 0, medium 1 (the missing-tests group: blind + verification-gap rows), low 9.

**Verification.** See Verification › Checks run: the app suite under `cargo make --allow-private test-app` (2785 passed), `test-dart-analyze` (0 findings in changed code), `dart format --set-exit-if-changed` (0 changed). Full gate not run per the run's gate rule.

**Residual risks.**
- The peek and tooltip placement was not checked in the running app with the inspector open (deferred, medium unverified).
- A failed remote read during Reload can read as "The remotes changed"; a failed project read can still end in "Up to date" (rejected as rare).
- Conflicts in files the change did not touch, or hidden by masks, show no row glyph; the header's Conflict flag still shows.
- Reload presses during a run are ignored (as the story asks), so an operation landing after the reads started shows only on the next reload or operation event.
