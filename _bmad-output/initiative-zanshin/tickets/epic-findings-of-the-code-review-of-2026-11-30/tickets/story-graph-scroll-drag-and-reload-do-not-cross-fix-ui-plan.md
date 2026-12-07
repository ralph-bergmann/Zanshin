---
title: 'Graph — scroll, drag and reload do not cross'
type: bugfix
ticket: '4'
created: '2026-12-04'
status: done
baseline_revision: 'c9fc94e0cde78c3d8baa9091db27ebb1e6ac6232'
route: full
route_source: auto
risk: medium
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - _bmad-output/project-context.md
  - _bmad-output/implementation-artifacts/design_system/components/overlays/StaleNotice.jsx
  - _bmad-output/implementation-artifacts/design_system/components/overlays/stale.card.html
warnings: [oversized]
deferred:
  - summary: 'Visual check for Ralph: the out-of-date pill in the running catalogue (graph › Stale notice › Variants) against the third cell of the DS card *Working copy is stale*. This run may start no backgrounded process, so it could not run the catalogue.'
    evidence: '`app/widgetbook/folders/graph.dart` `_StaleNotices`; `_bmad-output/implementation-artifacts/design_system/components/overlays/stale.card.html` (cell "The watcher failed"). Widget tests cover the structure: 44 px pill, quiet md Reload with ⌘R, the message as the tooltip.'
    resolved: >-
      2026-12-07 — checked in the running catalogue (Claude): it matches the third cell of the DS card, resting and
      busy.
  - summary: 'Marionette run for Ralph: a far "Go to" in the running app — the minimap band and raster, the stack brackets and the peek must sit at the new offset with no further scroll. This run may start no backgrounded process (no `flutter run`).'
    evidence: 'Witnesses in widget tests: `graph_minimap_test` "a far go-to moves the raster window with the offset, with no further scroll", `graph_stacks_test` "after a far go-to the bracket strip sits by its run: …".'
    resolved: >-
      2026-12-07 — checked in the running app (Claude, Marionette): the brackets, day lines and minimap band sit right
      with no further scroll. The peek after the jump was not looked at on its own.
  - summary: >-
      The Rust watcher hands each pending batch to Dart in a fixed order (op-heads, heartbeat, error), so an error that
      came before a successful event in the same batch reaches Dart last and keeps the out-of-date pill until the next
      event or a Reload.
    evidence: |-
      crates/zanshin-ffi/src/watcher.rs `Slots::take` builds the batch in kind order, not arrival order; the Dart side
      clears `degraded` on the next op-heads or heartbeat event (graph_view_model.dart `_onEvent`). Pre-existing order;
      14.7 reworks the watcher's queue and is the natural place to keep the error's position.
    location: >-
      crates/zanshin-ffi/src/watcher.rs
    severity: low
    resolved: >-
      2026-12-04 — fixed (plan-14-4-closing-run, commit f30b02c0): `Slots::take` hands out a pending error before deliveries that arrived after it.
---

<intent-contract>

## Intent

**Traces:** R4 (findings G1, G2, G3, G4, G5, G6, P7; decision 14.c)

**Problem:** Where scroll, drag and reload meet in `_CanvasController` and `GraphViewModel`, the graph shows or does the wrong thing: a scroll under a resting drag pointer keeps the old drop target (the verb can run on the wrong change), a layout in flight lands mid-drag, a far "Go to" leaves the minimap and overlay layers at the old offset, a watcher error is never shown, abandon clears an untouched selection, the ghost's `OverlayEntry` is never disposed, and an operation event leaves the current target's drop preview stale.

**Approach:** Reproduce each finding with a witness test first (seen red), then fix it at its root in the shared code: re-resolve the drop target on any canvas scroll, hold a landing load while `drag.holding`, notify the canvas scroll controllers after a layout-time offset correction, show a failed watcher as its own pill in the stale notice's slot, clear the selection only for an abandoned selected key, dispose the ghost entry, and re-read the current target's preview on an op-heads event.

## Boundaries & Constraints

**Always:**
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.
- Reproduce first (C1): a finding whose witness cannot be made red against the unchanged code gets no fix; name it under `## Auto Run Result` with the reason. A defect or result for later goes to frontmatter `deferred:` as a map with `summary` (and `evidence`).
- G2 and G5 witnesses use `recordedFixtureLayout('real-shapes')` (app/test/helpers/recorded_fixture_layout.dart), where key, change id and commit id differ; G5 selects a key that is a commit id (hidden or divergent node).
- User-facing strings go through `app/lib/l10n/app_en.arb` (run `flutter gen-l10n` in `app/`, commit the generated files); new widgets carry Semantics identifiers; one public widget per file.
- Design-system changes go to the repo files under `_bmad-output/implementation-artifacts/design_system/` only (keep `_ds_bundle.js`'s matching block in step by hand, as `.claude/skills/design-artifacts/SKILL.md` says).

**Never:**
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.
- Splitting `_CanvasController` and `GraphViewModel` (14.13). Rewriting tests a later story owns (14.22) beyond the ones this fix changes (T38, the abandon test).
- Changing what a drop does when nothing scrolls or reloads during the drag; changing the stale notice's look or rules when the watcher works; touching the project capsule's status dot.
- Publishing to claude.ai (design-artifacts A and B are Ralph's, after the loop). Editing archived planning files (`archive-v6/`, tag `v6-final`).
- `run_in_background` or any backgrounded process (no `flutter run` for the catalogue in this run).

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R4-G2 | Scroll under a resting drag pointer | change dragged, resting over A; wheel/trackpad scroll brings B under the pointer; menu opens; release | target is B, B's menu shows, the verb runs on B's key | the auto-scroll keeps resolving as today |
| R4-G3 | Load lands during a drag | layout request in flight at `drag.start`, completes while `drag.holding` | `model.layout` unchanged until drop/cancel; then exactly one new layout lands | a failure completing while holding is held the same way; `reloaded()` waiters settle after the held reload |
| R4-G1 | Far "Go to" | `goTo(key)` > 3 viewports away, same layout | minimap band/raster and overlay layers (brackets, peek, gap, drop menu) follow the new offset with no further scroll | also covers `_applyAnchor`'s layout-time correction |
| R4-G4a | Watcher failed, not stale | `WatchErrorEvent(msg)` | slot shows the pill: warn mark, "The graph may be out of date · live updates missed a change", tooltip `msg`, quiet "Reload" running the existing Reload (⌘R) | capsule dot unchanged |
| R4-G4b | Pill clears | next `OpHeadsChangedEvent` or `WorkingCopyHeartbeatEvent`, or a Reload that lands | pill gone | a failed Reload (error/stale/revset error) keeps it; `ProgressEvent` does not clear it |
| R4-G4c | Stale wins | watcher failed and working copy stale | slot shows `StaleNotice` | — |
| R4-G5 | Abandon another change | A selected; abandon B | A stays selected; abandoning the selected key clears it | — |
| R4-G6 | Ghost disposed | drag ends by drop or cancel | the ghost's `OverlayEntry` is removed and disposed (also on detach) | — |
| R4-P7 | Op event on current target | preview shown for target T, pointer stays on T, op-heads event | T's preview is cleared and queried again for the new operation | an in-flight query for the old operation is re-asked as today |

</intent-contract>

## Code Map

- `app/lib/src/features/graph/graph_canvas.dart` -- `_CanvasController`: `_vertical`/`_horizontal` (~346), listeners added ~483-487, `_scheduleAfterLayout` (~662, post-frame after every canvas build), `_dragChanged` (~765), `_resolveDropTarget` (~819), `_autoScrollTick` (~851, resolves after its own `jumpTo`). Overlay layers ~1604-1623 are `ListenableBuilder`s on the two controllers reading `_planeShift` (~469) at build. `_DropMenuLayer` (~2124) sets `_menuRect` in viewport-local coords at build (stale right after a scroll until it rebuilds).
- `app/lib/src/features/graph/render_graph_viewport.dart` -- `_consumeReveal` (~508-528) and `_applyAnchor` (~765-780) move the offset with `_correctTo` → `correctBy` during layout: no listener notification. `_revealNow` (~843) uses `jumpTo`/`animateTo` (notifies).
- `app/lib/src/features/graph/graph_minimap.dart` -- band/raster/overlay painters repaint on `frame.vertical`; `_scrolled` listener (~760-925) moves the raster window; `GraphMinimapSource.publish` (~186) skips an equal frame.
- `app/lib/src/features/graph/graph_view_model.dart` -- `init` wires `drag` (~368-375); `_onEvent` (~1007); `_requestLayout` holds while `drag.holding` (~1051); `_run` lands/fails without that check (~1067-1111); `reloaded()` (~541); `_followRemoved` `case GraphAbandon(): _selected = null;` (~931); `degraded` getter (~276).
- `app/lib/src/features/graph/graph_drag.dart` -- `_setTarget` (~261), `_cached` (~290), `_fetch` (~313); no hook re-reads the preview when the operation changes while the pointer rests.
- `app/lib/src/features/graph/graph_view.dart` -- ghost `OverlayEntry` created/removed ~264-270, removed in detach ~456; never disposed.
- `app/lib/src/features/graph/stale_notice.dart` -- the pill to mirror: `ZsGlass` pill 44 px, `_StaleSentence` (warn `ZI.conflict` mark, title · detail), `_UpdateButton` (quiet `ZsButton` size md with `ZsTooltip`).
- `app/lib/src/features/home/project_graph_host.dart` -- `staleNotice:` slot switch (~121-129); `onReload` (~186) = `ProjectGraphHostViewModel.reload` → `SyncModel.reload()` → `GraphViewModel.reloaded()`; rebuilds on `model`.
- `app/lib/l10n/app_en.arb` -- `staleTitle` (~292), `menuReload` (~1402), `graphReloadTooltip` (~284).
- `app/widgetbook/folders/graph.dart` -- 'Stale notice' component, use case 'Variants' → `_StaleNotices` (~3398).
- DS: `components/overlays/StaleNotice.jsx`, `.d.ts`, `.prompt.md`, `overlays.css` (~75-81), `stale.card.html` (`Stage`, two-cell `Demo`), `_ds_bundle.js`, `readme.md` (~293, ~356).
- Tests: `app/test/features/graph/graph_drag_test.dart` (T38 at ~1210-1260 'a pointer resting on the open menu inside the auto-scroll zone does not scroll' — scrolls with `render.verticalOffset.jumpTo`; reload-hold tests ~708-771 use `source.requests`; `_Actions.ran`, `_Drops`; `GraphDrag` unit group ~334-706); `graph_view_model_test.dart` (abandon ~771, `_Actions.abandoned`, `'a WatchErrorEvent sets degraded'` ~518); `app/test/helpers/scripted_graph_source.dart` (`hold`/`held`, `emit`, `requests`, `staleError`); `graph_minimap_test.dart` (harness ~181-235, raster `runs`/`lastInput.windowTop`, `_daily(400)`); `stale_notice_test.dart`; `app/test/features/home/project_graph_host_test.dart` (~135-172 slot + Reload template); `app/test/widgetbook/catalogue_smoke_test.dart`.

## Tasks & Acceptance

**Execution:**
- [x] `app/test/features/graph/graph_view_model_test.dart` + `graph_view_model.dart` -- G3: witness (hold the layout across `drag.start`, complete it, layout unchanged; after cancel/drop one landing); fix `_run` so a load or failure completing while `drag.holding` is not applied, sets `_heldReload`, and leaves `reloaded()` waiters pending. G5: witness on real-shapes (select a commit-id key, abandon another → stays; abandon it → clears); fix `_followRemoved` to clear only when `GraphAbandon.ids` contains the selection. P7 wiring: call the new `drag` hook in `_onEvent`'s op-heads case. G4 model: `_degraded` cleared on op-heads/heartbeat events and when `reloaded()` settles with a landed layout (no `error`, `revsetError`, `stale`); add witnesses.
- [x] `app/lib/src/features/graph/graph_drag.dart` + `graph_drag_test.dart` -- P7: a method (e.g. `operationChanged()`) that, while `active` with a target, drops the target's preview (as `_setTarget(_target)` does) and notifies, so it is queried again for the new operation; witness at model level (hover, debounce, preview shown, op-heads event, then `drops.calls` grows / `rows` re-read without re-hovering).
- [x] `app/lib/src/features/graph/graph_canvas.dart` + `graph_drag_test.dart` -- G2: witness first with a real user scroll during a held mouse drag (wheel `PointerScrollEvent`, else trackpad pan-zoom) on real-shapes; fix by re-resolving the drop target whenever a canvas controller scrolls while a drag is active (after the frame, so `_menuRect` and card rects are current); the auto-scroll's own explicit resolve becomes redundant — remove it if so. Update T38 to expect B's menu after its scroll (story Witnesses).
- [x] `app/lib/src/features/graph/graph_canvas.dart` (+ `render_graph_viewport.dart` only if needed) + tests -- G1: notify both canvas controllers after a layout whose correction moved their pixels without a notification (Design Notes); witnesses: minimap raster window follows a far `goTo` on `_daily(400)` in `graph_minimap_test.dart`, and one overlay layer (e.g. stack bracket strips or the peek) sits on its card after a far `goTo`.
- [x] `app/lib/src/features/graph/graph_view.dart` + a graph view/drag widget test -- G6: `dispose()` after each `remove()` of the ghost entry (both sites); witness via `FlutterMemoryAllocations.instance` listener (`ObjectCreated`/`ObjectDisposed` of `OverlayEntry`) over a drag that drops and one that cancels.
- [x] new `app/lib/src/features/graph/graph_out_of_date_notice.dart` (name free) + `app_en.arb` (+ generated l10n) + `project_graph_host.dart` + tests -- G4: the pill widget; slot switch: stale → `StaleNotice`, else degraded → pill (`busy` from `scope.sync.reloading`, `onReload` = the host's `onReload`), else null. Widget tests (copy `stale_notice_test.dart`) and slot tests in `project_graph_host_test.dart`: pill appears, tooltip is the message, its Reload runs the Reload, a landed Reload clears it, a failed one keeps it, stale wins.
- [x] `app/widgetbook/folders/graph.dart` (+ smoke test if the pattern needs it) -- the pill with a simulated watcher message in the 'Stale notice' Variants use case.
- [x] DS repo files -- add the watcher-failed variant to `StaleNotice.jsx`/`.d.ts`/`.prompt.md` (dot unchanged), CSS if needed, a third cell in `stale.card.html` with a simulated failure and the capsule dot unchanged, the `_ds_bundle.js` block, and the readme lines.

**Acceptance Criteria:**
- R4-G2: WHEN the canvas scrolls under a resting drag pointer and the pointer is released, the system shall run the verb on the card under the pointer (B), not the old target (A).
- R4-G3: WHILE a drag or its verb holds, the system shall keep the layout it had at drag start and show the next layout once after the drop or cancel.
- R4-G1: WHEN a far "Go to" jumps, the system shall show the minimap band and every overlay layer at the new offset without a further scroll.
- R4-G4: WHEN the watcher reported an error and the working copy is not stale, the system shall show the out-of-date pill in the stale notice's slot; WHEN a watcher event arrives or a Reload lands, the system shall remove it; WHEN a Reload fails, the system shall keep it; WHEN the working copy is stale, the system shall show the stale notice instead.
- R4-G4: WHEN Ralph opens the stale notice's DS card or the catalogue's Variants use case, the system shall show the pill with a simulated watcher failure.
- R4-G5: WHEN a change other than the selected one is abandoned, the system shall keep the selection.
- R4-G6: WHEN a drag ends, the system shall dispose the ghost's `OverlayEntry`.
- R4-P7: WHEN an operation event arrives while the pointer stays on a previewed target, the system shall query that target's preview again.

## Implementation Notes

- **G1:** `_vertical`/`_horizontal` are a private `_CanvasScrollController` (`graph_canvas.dart`). One listener records the pixels the listeners last heard; `announce()` notifies when `position.pixels` differs. `_scheduleAfterLayout`'s post-frame callback calls `announce()` on both before `_measureDirection()`. `render_graph_viewport.dart` and `graph_minimap.dart` are unchanged.
- **G2:** `_scrolledUnderDrag` listens on both controllers. While `_dragActive`, it schedules one post-frame `_resolveDropTarget()` per frame (`_resolvePending`). The explicit resolve at the end of `_autoScrollTick` is removed: its `jumpTo` notifies, so the listener resolves.
- **G3:** `_run` applies a load or a failure only through `_mayShow()`: not after dispose, not with a queued request, and not while `drag.holding` (then it sets `_heldReload`). The `reloaded()` waiters settle with the held reload. The end of `_run` moved into `_settle(landed:)` (cognitive-complexity lint).
- **G4:** `GraphViewModel._watcherDelivered()` clears `_degraded` on `OpHeadsChangedEvent` and `WorkingCopyHeartbeatEvent`. `_settle` clears it when a layout landed while `reloaded()` callers wait. A failed Reload (error, revset error, stale) lands no layout and keeps it. New `GraphOutOfDateNotice` (`graph_out_of_date_notice.dart`): identifiers `graph-out-of-date` (live region) and `graph-out-of-date.reload`. New ARB keys `outOfDateTitle`, `outOfDateDetail`, `outOfDateReload`; the button tooltip reuses `graphReloadTooltip` with ⌘R. `ProjectGraphSlots._of` switches on `(model.stale, model.degraded)`; the pill sits in a `ListenableBuilder` on `scope.sync` for `busy`.
- **G5:** `_followRemoved` clears the selection only when `GraphAbandon.ids` contains it.
- **G6:** both ghost removal sites in `graph_view.dart` (drag end and `_detach`) call `dispose()` after `remove()`.
- **P7:** `GraphDrag.operationChanged()` re-sets the current target (dropping its preview) and notifies. `_onEvent`'s op-heads case calls it before `_requestLayout()`.
- **Review fixes (2026-12-04):**
  - A heartbeat while degraded now also requests a layout, so the pill does not go while the missed change is still unshown. Outside the stale state, a heartbeat without a watcher error still requests nothing.
  - `_mayShow()` is renamed `_showOrHold()`; its doc says it sets the held reload.
  - New horizontal G2 witness in `graph_drag_test.dart`.
  - The host slot test asserts the pill's busy Reload while a held Reload runs.
  - DS `StaleNotice` renders the watcher variant only without `command`; with `command` the stale notice wins. Updated in `.jsx`, `_ds_bundle.js` and `.d.ts`. The `_adherence.oxlintrc.json` StaleNotice rule now lists `watcher` and `onReload`.
  - The widgetbook library doc paragraph is reflowed to 120 columns.
- **Follow-up review fixes (2026-12-04):** `GraphDrag._fetch` cancels the pending debounce before it re-arms one for an answer from an older operation. Before, an op-heads event during a query left two timers, and the stray one ran the next target's query before its debounce. New witnesses: auto-scroll re-targeting, horizontal G1, P7 menu close, the debounce; the out-of-date notice test checks the warn mark and the quiet variant.
- **Widgetbook:** `_StaleNotices` shows two out-of-date pills (idle, busy) with a simulated watcher message.
- **DS:** `StaleNotice` takes `watcher` (the message) and `onReload`. It then renders the out-of-date sentence (`.zs-stale-s` carries the tooltip, `.zs-stale-d` the muted detail) and a quiet md Button "Reload" (glyph `reload`). `.d.ts`, `.prompt.md`, `overlays.css`, and the `_ds_bundle.js` block were updated by hand (`node --check` passes; no `</script` or `<!--`). `stale.card.html` has a third cell with a simulated message, the capsule dot `--proj-clean`, and the viewport 980x720. `readme.md` has a new WORKSPACES entry. Line ~356 is a log of the 2026-10-17 round and is left as it was.

## Plan Change Log

- **G1 minimap witness on `_chain(2000)`, not `_daily(400)`.** With `_daily(400)` the raster window covered the whole content, so it never moved. With the harness's default 200 rows, `over` was 0. The witness pumps `rows: 2000` and jumps to the far end (`r1999` or `r0`, whichever is far).
- **G1 overlay witness:** stack bracket strips in `graph_stacks_test.dart`. After `goTo` it pumps twice instead of `pumpAndSettle`, because later rebuilds hide the defect.
- **G2/T38:** the G2 witness is in `graph_drag_test.dart` (wheel `PointerScrollEvent`, real-shapes). T38 keeps its name. Its scroll now brings a different card under the pointer, which becomes the target with its menu. The menu-touches-top check then runs on that card.
- **G3 drop witness** sits in `graph_drag_test.dart` ("a layout in flight at the drag start lands only after the drop and its verb"), because it needs `_Drops`. The cancel and failure cases are in `graph_view_model_test.dart`.
- **`graph_view_test` anchor test** encoded the old G5 behaviour (abandoning another change cleared the selection). It now expects `selected == 'r150'` and `anchorKey == 'r150'`.
- **Lint refactors** for the analyzer plugins: `_heldByDrag()` became `_mayShow()`, `_run`'s tail became `_settle(landed:)`, and the `ListenableBuilder` builder in `project_graph_host.dart` uses `(_, _)`. The last keeps `_of` at 50 lines.

## Review Triage Log

### 2026-12-04 — Review pass
- verdicts: 30 findings — high 0, medium 3, low 23, false 3, maybe-false 1
- findings:
  - `[medium]` `[patch]` (verification-gap) No test scrolls the horizontal axis under a resting drag pointer; dropping the `_horizontal` listener would pass every test — added "a sideways wheel scroll under a resting drag pointer targets the card of the other column now under it" (real-shapes), seen red with the listener removed.
  - `[low]` `[reject]` (verification-gap, other) A Reload whose read started before the `WatchErrorEvent` clears the pill when it lands — real but needs a watcher error to arrive during a Reload's read (the error itself "will probably never occur"); the fix adds a generation counter. Same root as the blind and edge rows below.
  - `[low]` `[reject]` (intent) G1 updates the minimap and overlays one frame after the cards, not "in the same frame" — notifying controller listeners inside layout throws "Build scheduled during frame" and the overlay layers are built before layout; all of them now move together one frame (~8 ms) later, which no user sees; a same-frame fix would rework how reveals are applied.
  - `[low]` `[reject]` (intent) G1 witnesses read the raster window and the bracket strips, not the band; Marionette run not done — the `paints` matcher repaints fresh and cannot show a stale band; one mechanism (the controller notification) feeds all of them; the Marionette run is in `deferred:`.
  - `[low]` `[reject]` (intent) G3 witnessed on the view model, not the canvas; a held result is fetched again, not applied — the canvas shows `model.layout`; the drag test witness runs through the widget; a fresh fetch after the drag is what scope item 2 says ("the reload runs after it").
  - `[low]` `[reject]` (intent) G4: the DS models the pill as a `StaleNotice` variant, Flutter as its own widget; the label includes the message — deliberate (Design Notes: two small pills); the stale notice's label includes jj's message the same way.
  - `[low]` `[reject]` (intent) "A Reload succeeds" taken as the graph layout landing, ignoring project/remote reads — the pill is about the graph being out of date; a landed layout is what makes it current.
  - `[low]` `[reject]` (intent) No Flutter test asserts the capsule dot — nothing outside the slot reads `degraded` (checked by inspection; also stated by the verification-gap lens).
  - `[low]` `[reject]` (intent) The catalogue pill sits in the Stale notice "Variants" use case, not a use case of its own — that use case shows the pill with a simulated failure, which is what criterion 7 asks.
  - `[low]` `[reject]` (intent) P7 closes an open menu until the new rows arrive; a release then cancels — same root as the blind/edge rows; rare (a foreign operation while the menu is open), safe (nothing runs instead of a stale row), and Story 10.10 asks to invalidate on every op-heads event.
  - `[low]` `[reject]` (intent) G2 resolves one frame after the scroll — needed so the menu rect and card rects follow the new offset; not perceivable.
  - `[low]` `[reject]` (intent) Only the G2 and G5 witnesses use the real-shapes fixture — the other witnesses do not depend on key vs change id vs commit id.
  - `[medium]` `[patch]` (blind) A heartbeat clears the pill without reloading, so the missed change stays unshown — a heartbeat while degraded now also requests a layout; witness "a heartbeat while degraded requests a layout; a heartbeat after it requests none", seen red.
  - `[false]` `[reject]` (blind) "A failed Reload keeps it" breaks in the real app because the Reload's own read fires a heartbeat — requirement 5 makes the next watcher event clear the pill; a heartbeat is such an event, and with the patch it also reloads the graph.
  - `[low]` `[reject]` (blind) A Reload started before the watcher error clears it — same as the verification-gap "other" row.
  - `[low]` `[reject]` (blind) An op-heads event can silently cancel a drop with the menu open — same as the intent P7 row.
  - `[low]` `[reject]` (blind) `GraphOutOfDateNotice` copies `StaleNotice`'s structure — deliberate (Design Notes); a shared shell would add an abstraction for two small widgets.
  - `[low]` `[patch]` (blind) DS `StaleNotice` shows the watcher variant even with `command`, against "stale wins" — the watcher variant now renders only without `command` (JSX, `_ds_bundle.js`, `.d.ts`); `_adherence.oxlintrc.json` allows the two new props.
  - `[false]` `[reject]` (blind) "live updates missed a change" claims a fact the app does not know — the wording is Ralph's decision 14.c, verbatim.
  - `[low]` `[defer]` (blind) The Rust watcher hands a batch to Dart as op-heads, heartbeat, error whatever the real order, so an error last in a batch keeps the pill until the next event — pre-existing order in `crates/zanshin-ffi/src/watcher.rs`; the sub-claim "Reload does not re-arm a lost watch" is false per decision 14.c ("the watcher keeps running after the error").
  - `[maybe-false]` `[reject]` (blind) `announce()` runs only after a canvas build, so a layout-only correction (a resize) is never announced; `_measureDirection` runs twice — would need a check that a resize corrects the offset without rebuilding the canvas; if true it is low (the minimap frame republishes on a size change); measuring twice is idempotent.
  - `[low]` `[patch]` (blind) The host test never asserts the pill's `busy` wiring — the slot test now holds a Reload and asserts the pill's `ZsButton` is busy; seen red with `busy: false`.
  - `[low]` `[patch]` (blind) `_mayShow()` hides a side effect — renamed `_showOrHold()`, doc says it sets the held reload.
  - `[low]` `[patch]` (blind) The widgetbook doc comment line was ~190 characters — reflowed to 120 columns.
  - `[medium]` `[patch]` (edge) A heartbeat clears the notice while op_heads may still be broken — grouped with the blind heartbeat row: the heartbeat now reloads while degraded.
  - `[low]` `[reject]` (edge) A `WatchErrorEvent` during a Reload's read: that layout clears the pill — same as the verification-gap "other" row.
  - `[low]` `[reject]` (edge) An op-heads event with the menu open, then a release, cancels the drop and loses the arrowed row — same as the intent P7 row.
  - `[low]` `[reject]` (edge) `_inputs.drag!` could throw in the post-frame resolve if the drag input is swapped to null mid-drag — the drag is the view model's final field; a swap to no drag during a drag is not reachable from the app, and the guard would cover state not shown.
  - `[low]` `[reject]` (edge) Only the detail text is `Flexible`, so the title could overflow a narrow slot — the same structure as `StaleNotice` (title fixed, second part ellipsized), which the boundary keeps; the window's minimum width holds the pill.
  - `[false]` `[reject]` (edge, claim) A failed Reload can clear the pill through a heartbeat — as the blind row: a heartbeat is a watcher event, which requirement 5 lets clear the pill.

### 2026-12-04 — Review pass (follow-up)
- verdicts: 29 findings — high 0, medium 2, low 22, false 4, maybe-false 1
- findings:
  - `[medium]` `[patch]` (verification-gap) The auto-scroll's explicit re-resolve was removed and no test reads `drag.target` after an auto-scroll; narrowing `_scrolledUnderDrag` to user scrolls would pass every test — added "the auto-scroll moves the target to the card it brings under the resting pointer", red with the vertical listener removed (`Expected: 'k8' Actual: <null>`).
  - `[low]` `[patch]` (verification-gap, other) No Witnesses entry for the anchor half of G1 — the anchor path adds no code (same `announce()` calls); the Witnesses section now says so in one line. Grouped with the intent G1 row below.
  - `[low]` `[patch]` (verification-gap, other) The catalogue line overstates the smoke test, which only builds the use case — the Witnesses line now says it is build-only and the pills rest on the deferred visual check.
  - `[low]` `[reject]` (blind) A Reload whose read started before a `WatchErrorEvent` clears the pill — carried: same location and claim as the logged verification-gap "other" row; rare, the fix adds a generation counter.
  - `[false]` `[reject]` (blind) A heartbeat clears `degraded` though only the checkout path proved it delivers — the intent's R4-G4b row names `WorkingCopyHeartbeatEvent` as an event that clears the pill (decision 14.c); and a heartbeat while degraded now reloads the graph.
  - `[low]` `[patch]` (blind) `operationChanged()` during an in-flight query left two debounce timers: `_fetch`'s "answered for an older operation" branch re-armed `_debounce` without cancelling the one `_setTarget` armed; the stray timer ran the next target's query before its debounce — `_debounce?.cancel()` before the re-arm in `graph_drag.dart`; witness "a query answered for an old operation leaves no second timer …", red before (`has length of <2>`).
  - `[false]` `[reject]` (blind) `_scrolledUnderDrag`'s post-frame callback may wait for a frame no one schedules — the overlay `ListenableBuilder`s (`graph_canvas.dart` ~1654-1670) listen on both controllers, so the same notification marks them dirty and schedules the frame the callback runs in.
  - `[false]` `[reject]` (blind) Abandon now keeps a selection whose commit-id key a rebase replaced — `_land` (`graph_view_model.dart` ~1180-1183) clears a selection whose key is missing from the new layout.
  - `[low]` `[reject]` (blind) A layout landing during a drag is fetched again after it, not applied — carried: same claim as the logged intent G3 row.
  - `[low]` `[patch]` (blind) No test opens the drop menu before the op-heads event; the menu close is untested — grouped with the intent P7 row: new test "an op-heads event closes the menu open on the target; it opens again with the rows of the new operation", red with `drag.operationChanged()` taken out (`Expected: false Actual: <true>`). The `!active` guard while the verb runs stays untested: removing it would re-query a target while nothing can drop on it.
  - `[low]` `[reject]` (blind) No test lifts the stale state to see the pill come back — the slot is a pure switch on `(model.stale, model.degraded)`; both of its branches are witnessed (pill, stale wins).
  - `[low]` `[reject]` (blind) No unit test pins `announce()`'s no-op or `_resolvePending`'s coalescing — neither is observable behaviour; a regression costs extra rebuilds, and the fix is new tests of private machinery.
  - `[low]` `[reject]` (blind) DS `StaleNotice` decides stale-wins from `command`, so the default-command stale form cannot win against `watcher` — no DS caller passes `watcher` together with the default stale form; an explicit `stale` prop adds API to a design document.
  - `[low]` `[reject]` (blind) A sighted keyboard user cannot read the watcher's message (hover tooltip only) — the pill mirrors `StaleNotice`, whose message works the same way and which the boundary keeps unchanged; the message reaches VoiceOver through the label.
  - `[low]` `[defer]` (blind) The Rust watcher hands a batch to Dart in kind order, so an error before a delivery keeps the pill — carried: already in `deferred:`.
  - `[low]` `[reject]` (edge) A `WatchErrorEvent` during a Reload's read is hidden by that Reload — carried: as the first blind row.
  - `[low]` `[defer]` (edge) One watcher batch with an error then a delivery leaves the pill on — carried: already in `deferred:`.
  - `[low]` `[reject]` (edge) After `operationChanged` the menu reopens with the default row highlighted under a resting pointer, so a release runs the default row, not the one under the pointer — real, but needs an operation to land while the pointer rests on a non-default row; the highlighted row (the one that runs) is shown; the fix adds a re-resolve when the menu opens.
  - `[low]` `[reject]` (edge) A release in the gap between the menu closing and its new rows cancels the drop — carried: same as the logged intent P7 row.
  - `[maybe-false]` `[reject]` (edge) A relayout that corrects the offset without a canvas build is never announced — carried: same as the logged blind `announce()` row.
  - `[low]` `[reject]` (edge) `_inputs.drag!` in the post-frame resolve if the drag is swapped to null mid-drag — carried: same as the logged edge row.
  - `[low]` `[reject]` (intent) G3 has no widget-surface witness, and the earlier triage reason "the drag test witness runs through the widget" is wrong: that test is a plain `test` in `fakeAsync` — correct, the reason was wrong; the defect lives in `GraphViewModel._run` (it applied the load) and the canvas only renders `model.layout`, so the model test runs at the level of the defect.
  - `[medium]` `[patch]` (intent) The auto-scroll's re-resolve moved to the listener with no witness — grouped with the first verification-gap row (same test).
  - `[low]` `[patch]` (intent) G1: no witness for `_horizontal.announce()`, the `_applyAnchor` path, the band and the peek/gap/menu layers — added "after a far sideways go-to the bracket strip sits by its run", red with `_horizontal.announce()` removed; the anchor path is noted under Witnesses (no code of its own); band and other layers carried from the logged G1 row (one mechanism).
  - `[low]` `[patch]` (intent) The notice tests' red was a load failure and nothing checks the warn mark or the quiet variant — the first notice test now checks the mark's `warn` colour and `ZsButtonVariant.quiet`; each check seen red with its value changed.
  - `[low]` `[patch]` (intent) P7 closes an open menu with no Witnesses entry — grouped with the blind menu row (same new test).
  - `[low]` `[reject]` (intent) DS stale-wins depends on the caller — grouped with the blind DS row.
  - `[low]` `[patch]` (intent) The catalogue criterion rests on a smoke build only — grouped with the verification-gap catalogue row (Witnesses wording).
  - `[false]` `[reject]` (intent) "The abandon test" boundary is ambiguous — the boundary allows the tests "this fix changes"; `graph_view_test`'s anchor test encoded the old G5 behaviour, so the fix had to change it (Plan Change Log).

## Design Notes

- **G1 mechanism.** Notifying `ScrollController` listeners inside `performLayout` throws "Build scheduled during frame", and `correctBy` never notifies. So: make `_vertical`/`_horizontal` a private `ScrollController` subclass exposing `announce()` (calls the protected `notifyListeners`), track the pixels the listeners last heard with one listener, and in `_scheduleAfterLayout`'s post-frame callback call `announce()` when `position.pixels` differs. Every layout-time correction follows a canvas build, so this covers `_consumeReveal` and `_applyAnchor`. All controller consumers (minimap, overlays, `_measureDirection`, content) then update together in the next frame. Do not switch `_consumeReveal` to a post-frame `jumpTo`: it delays every first-load and reload landing by a frame.
- **G3.** Treat `drag.holding` at landing time like a superseding request: set `_heldReload = true`, apply neither `_land` nor `_fail`, notify, and do not settle `_reloads` (they settle with the held reload). `_dragChanged` already re-requests once.
- **G4 clearing.** Clear `_degraded` in `_onEvent` for `OpHeadsChangedEvent` and `WorkingCopyHeartbeatEvent` (watcher events; a heartbeat proves the watcher delivers), not for `ProgressEvent`, and in `reloaded()` once it settles with no `error`/`revsetError`/`stale` — not in `_land`, which runs for every layout. The pill repeats the stale notice's pill structure in its own file instead of a shared abstraction: two small pills, different content and button.
- **G4 strings.** New ARB keys for the title ("The graph may be out of date"), the detail ("live updates missed a change") and the button ("Reload"); the button tooltip reuses `graphReloadTooltip` with ⌘R. Identifiers e.g. `graph-out-of-date` and `graph-out-of-date.reload`.
- **P7.** Clearing re-queries once; a menu open on that target closes and reopens after debounce + menu delay. That is Story 10.10's "invalidated on every OpHeadsChangedEvent" applied to the shown target.
- **G2 resolve timing.** `_menuRect` and `cardRectOf` are rebuilt from the new offset only in the next build; resolve from a post-frame callback (once per frame) scheduled by the controller listener while `_dragActive`, or otherwise make sure the menu hit test uses the current offset.

## Verification

**Commands:**
- `cd app && flutter test test/features/graph/graph_view_model_test.dart test/features/graph/graph_drag_test.dart test/features/graph/graph_minimap_test.dart test/features/graph/graph_view_test.dart test/features/graph/stale_notice_test.dart test/features/home/project_graph_host_test.dart test/widgetbook/catalogue_smoke_test.dart` -- expected: all pass, witnesses seen red first
- `cd app && flutter test` -- expected: whole app suite green (touched code is shared by many graph tests)
- `cargo make --allow-private test-dart-analyze` -- expected: no findings
- `cd app && dart format --set-exit-if-changed lib test widgetbook` -- expected: exit 0

**Manual checks (if no CLI):**
- The visual check in the running catalogue (pill vs DS card) and the Marionette far-jump run cannot be done in this unattended run (no backgrounded process allowed); record them in `deferred:` for Ralph.

**Checks run (2026-12-04):**
- `flutter test` on the listed files plus `graph_out_of_date_notice_test.dart` and `graph_stacks_test.dart`: 772 passed. Run once before the lint refactors and once after them.
- `cd app && flutter test` (the whole app suite): 3134 passed, 32 skipped. Run before the lint refactors, which change no behaviour.
- `cargo make --allow-private test-dart-analyze`: the first run had 7 findings (member order, `_run` complexity, `_of` length, and 4 test/widgetbook infos). After the fixes: 0 findings.
- `cd app && dart format --set-exit-if-changed lib test widgetbook`: one test file was reformatted on the first run; a re-run exits 0.
- `flutter gen-l10n` in `app/`: the generated files carry the three new strings.
- `node --check _ds_bundle.js`: passes. The bundle has no `</script` or `<!--`.
- Not run, by the gate rule: `cargo make test`, `test-full`, `coverage`. No Rust changed.

**Witnesses:** (test name: the failure seen before the change; tests written after their change were run once with the change taken back)
- `graph_drag_test` "a wheel scroll under a resting drag pointer targets the card now under it; the verb runs on that card" (G2): `Expected: 'xtozqkmprk…' Actual: 'mtvmklpovl…'`. The target stayed on the old card.
- `graph_drag_test` "a pointer resting on the open menu inside the auto-scroll zone does not scroll" (T38, rewritten): `Expected: 'vwqqlvkwyx…' Actual: 'xtozqkmprk…'` before the G2 fix.
- `graph_view_model_test` "a layout landing during a drag waits for its end › a load completing while the drag holds is not applied; after the cancel one lands" (G3): `Expected: same instance as <RecordedGraphLayout>`. A new layout landed mid-drag.
- `graph_view_model_test` "… › a failure completing while the drag holds is held too; reloaded() settles after the held reload" (G3): `Expected: null Actual: ZanshinFfiException(jj.io_error)`.
- `graph_drag_test` "a layout in flight at the drag start lands only after the drop and its verb" (G3): `Expected: same instance as <RecordedGraphLayout>`.
- `graph_minimap_test` "a far go-to moves the raster window with the offset, with no further scroll" (G1): `Expected: <2> Actual: <1>`. No raster ran for the new window.
- `graph_stacks_test` "after a far go-to the bracket strip sits by its run: a pointer there lights the collapse button" (G1): `Found 0 widgets with key [<'graph-stack-collapse-tqwmlnxz'>]`.
- `graph_view_model_test` "a failed watcher clears once it delivers again or a Reload lands › an op-heads event / a heartbeat clears degraded", "› a Reload that lands clears degraded; a plain layout landing does not" (G4): `Expected: null Actual: 'x'`. The keep cases (progress event, failed Reload ×3) were green before and after, as expected.
- `project_graph_host_test` "a failed watcher shows the out-of-date pill in the stale slot: …" (G4): red. The slot showed no pill.
- `graph_out_of_date_notice_test` (3 tests, G4): red as a load failure (the widget did not exist), then written green with it.
- `graph_view_model_test` "abandon of another change keeps the selection; abandon of the selected key clears it" (G5, real-shapes, commit-id key): `Expected: '5dfa08998d6f…' Actual: <null>`.
- `graph_drag_test` "the ghost's overlay entry is disposed when the drag ends by a drop / cancel / detach" (G6): `Expected: empty Actual: Set:[OverlayEntry#…]` in each case.
- `graph_drag_test` "an op-heads event while the pointer rests on a previewed target queries that target's preview again" (P7): `Expected: null Actual: [`. The old preview was kept.
- `graph_view_test` anchor test: changed expectation (G5), red against the fix with the old `isNull`, green with `'r150'`.
- The DS and widgetbook changes are documents and catalogue entries. The catalogue smoke test only builds the new use case: it would still pass without the two pills in it, so the pills in the catalogue rest on the deferred visual check.
- Review fixes, each run once with its change taken back:
  - `graph_view_model_test` "a heartbeat while degraded requests a layout; a heartbeat after it requests none" (G4): `Expected: an object with length of <2> Actual: [GraphRequest(L, free, keepOpen: {})]`.
  - `graph_drag_test` "a sideways wheel scroll under a resting drag pointer targets the card of the other column now under it" (G2, horizontal; real-shapes, node 7 in column 1 to node 6 in column 3), with the `_horizontal` `_scrolledUnderDrag` listener removed: `Expected: 'xtnwlkpsqr…' Actual: 'rsyrpvvnyu…'`.
  - `project_graph_host_test` "a failed watcher shows the out-of-date pill …", the busy step, with `busy: false` in the slot: `Expected: true Actual: <false>`.
- Follow-up review fixes (2026-12-04), each run once with its change taken back:
  - `graph_drag_test` "the auto-scroll moves the target to the card it brings under the resting pointer" (G2 edge "the auto-scroll keeps resolving"), with the `_vertical` `_scrolledUnderDrag` listener removed: `Expected: 'k8' Actual: <null>`. The target stayed where the pointer came to rest.
  - `graph_stacks_test` "after a far sideways go-to the bracket strip sits by its run" (G1, horizontal axis), with `_horizontal.announce()` removed: `Found 0 widgets with key [<'graph-stack-collapse-tqwmlnxz'>]`. A far jump that also moves vertically cannot show this axis: the vertical notification rebuilds the layers, which read both offsets.
  - `graph_drag_test` "an op-heads event closes the menu open on the target; it opens again with the rows of the new operation" (P7, the menu side effect), with `drag.operationChanged()` taken out of `_onEvent`: `Expected: false Actual: <true>`.
  - `graph_drag_test` "a query answered for an old operation leaves no second timer: the next target waits out its debounce" (new fix in `GraphDrag._fetch`), before the fix: `Expected: an object with length of <1> Actual: [ … ] Which: has length of <2>`.
  - `graph_out_of_date_notice_test` first test, new checks for the warn mark and the quiet variant: with the mark in `textMuted`, `Expected: Color:<… red: 0.9686 …> Actual: Color:<… red: 0.7020 …>`; with `variant: ZsButtonVariant.primary`, the record check failed.
- The anchor half of G1 (`_applyAnchor`'s correction) has no witness of its own: it runs through the same `_vertical.announce()` / `_horizontal.announce()` calls that the reveal witnesses pin, and adds no code.

**Checks run after the review fixes (2026-12-04):**
- `flutter test test/features/graph/graph_view_model_test.dart test/features/graph/graph_drag_test.dart test/features/home/project_graph_host_test.dart test/widgetbook/catalogue_smoke_test.dart`: 654 passed (two clean runs). An earlier run's tail was cut off, so I could not tell its outcome. After the last lint fix, `project_graph_host_test` and `graph_view_model_test` passed again: 111 passed.
- `cargo make --allow-private test-dart-analyze`: 0 findings (after fixing 2 infos). `dart format --set-exit-if-changed lib test widgetbook`: exit 0. `node --check _ds_bundle.js`: passes.

**Checks run after the follow-up review fixes (2026-12-04):**
- Each new or changed test alone with `flutter test … --plain-name`: green with the change, red with it taken back (Witnesses).
- `cd app && dart format --set-exit-if-changed lib test widgetbook`: the first run reformatted `graph_drag_test.dart`; a re-run changed 0 files.
- `cd app && flutter test` (the whole app suite): 3140 passed, 32 skipped.
- `cargo make --allow-private test-dart-analyze`: 0 findings.
- Not run, by the gate rule: `cargo make test`, `test-full`, `coverage`. No Rust and no DS file changed.

## Auto Run Result

Status: built

- **Summary:** all seven findings (G1–G6, P7) were reproduced with a witness seen red and then fixed at the root (list under Verification → Witnesses). No finding failed to reproduce.
- **Review (thorough, 4 lenses, 30 findings):** patched 6 entries — 2 medium (a heartbeat while degraded now reloads the graph; a horizontal-scroll G2 witness), 4 low (DS `StaleNotice` lets the stale variant win, the host test asserts the pill's busy Reload, `_mayShow` renamed `_showOrHold`, a widgetbook comment reflowed). Deferred 1 low (the Rust watcher's fixed batch order). Rejected 23: 3 false, 1 maybe-false, 19 low; each with its reason in the Review Triage Log. Notable rejects: G1 updates the minimap and overlays one frame after the cards (a same-frame update is impossible from layout); P7 closes an open drop menu until the new rows arrive, so a release in that window cancels.
- **Follow-up review recommended (first pass):** true — two medium entries were patched. Unverified risk: the heartbeat-while-degraded reload runs against the real worker's heartbeat stream (own reads fire heartbeats), which only the scripted source has exercised.
- **Verification after the review fixes (orchestrator):** `cd app && flutter test` — 3136 passed, 32 skipped; `cargo make --allow-private test-dart-analyze` — 0 findings; `dart format --set-exit-if-changed lib test widgetbook` — 0 changed; `node --check _ds_bundle.js` — passes. The full gate was not run (gate rule).
- **Files changed:** `app/lib/src/features/graph/{graph_canvas,graph_drag,graph_view,graph_view_model}.dart`, new `graph_out_of_date_notice.dart`, `app/lib/src/features/home/project_graph_host.dart`, `app/lib/l10n/` (ARB and generated files), `app/widgetbook/folders/graph.dart`; tests in `app/test/features/graph/` (view model, drag, minimap, stacks, view, new out-of-date notice) and `app/test/features/home/project_graph_host_test.dart`; DS `components/overlays/StaleNotice.{jsx,d.ts,prompt.md}`, `overlays.css`, `stale.card.html`, `_ds_bundle.js`, `readme.md`.
- **Deferred:** the catalogue visual check and the Marionette far-jump run, for Ralph (frontmatter).
- **Follow-up review (2026-12-04, thorough, 4 lenses, 29 findings):** focus on the Witnesses list against its tests. Patched 2 medium entries (one shared root: the auto-scroll re-targeting had no witness) and 6 low entries: a new fix in `GraphDrag._fetch` (a stray second debounce timer after an op-heads event during a query), new witnesses for horizontal G1, the P7 menu close and the debounce, warn-mark and quiet-variant checks in the notice test, and two Witnesses wording fixes (anchor path, catalogue build-only). Deferred nothing new (the batch-order row is carried). Rejected 4 false, 1 maybe-false (carried) and 12 low, each with its reason in the Review Triage Log; notable: a menu that reopens after an op-heads event highlights the default row under a resting pointer, so a release runs that visible row, not the one under the pointer.
- **Follow-up review recommended:** false — a follow-up pass recommends another only for a patched high; this one patched 2 medium (one entry) and 6 low.
- **Files changed by the follow-up:** `app/lib/src/features/graph/graph_drag.dart` (cancel the pending debounce before re-arming); tests in `graph_drag_test.dart` (3 new), `graph_stacks_test.dart` (1 new), `graph_out_of_date_notice_test.dart` (2 checks); this plan.
- **Verification after the follow-up:** `cd app && flutter test` — 3140 passed, 32 skipped; `cargo make --allow-private test-dart-analyze` — 0 findings; `dart format --set-exit-if-changed lib test widgetbook` — 0 changed after one reformat. The full gate was not run (gate rule).
- **Residual risks:** `announce()` adds one listener notification after a build whenever a layout-time correction moved the offset. Each controller consumer then rebuilds or repaints once more (minimap, overlay layers, `_measureDirection`). With `_resolvePending`, a drag scroll resolves the target at most once per frame, one frame after the scroll.
