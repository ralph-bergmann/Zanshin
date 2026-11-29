---
title: 'Story 11.36 — Toasts you notice: warn and error in their colour, warnings and errors stay and stack, Undo only for the current operation'
type: 'feature'
created: '2026-11-29'
status: 'done'
baseline_revision: '67fff15ec7278791222cc300fec944137f4c735d'
review_loop_iteration: 1
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/project-context.md'
  - '{project-root}/_bmad-output/implementation-artifacts/design_system/components/overlays/Toast.prompt.md'
  - '{project-root}/_bmad-output/implementation-artifacts/design_system/components/overlays/overlays.css'
warnings: ['oversized']
deferred: []
---

<intent-contract>

## Intent

**Problem:** Ralph misses toasts. Every toast is the same neutral glass (only the glyph is amber or red), and only one shows at a time: a newer toast replaces the shown one, so a toast that stays because it carries jj warnings (Story 11.30, `ShellToastEntry.stays`) or an error is pushed away by the next success toast. The push toast also keeps its Undo after a newer operation exists.

**Approach:** Build the DS toast (sync #35, `Toast.prompt.md:18-23`, `overlays.css:13-19`): warn and error toasts take `--warn-bg` / `--rem-bg` as a tint over their glass and their tone at 62 % as the edge; toasts that stay (error, or `stays`) stack bottom centre, newest lowest, 8 apart, at most three shown with an "N more" pill and, from two on, a "Dismiss all" pill above them; a repeat of the same kind replaces its earlier toast in place; success and refusals keep one slot below the stack. The push toast's Undo shows only while its operation is still the current one, as the graph toasts' already does.

## Boundaries & Constraints

**Always:** Tokens only from `ZsColors` (`warnBg`, `remBg`, `warn`, `rem`) — no new tokens, so the DS parity test is untouched. The stack header pills are 24 high glass (`ZsGlass` strong fill, regular blur, pill radius), `--fs-sm` 500 in `--text-dim`, hover `--text`, gap 6, padding 0 10 (`overlays.css:17-19`). Motion stays per toast as today: in = 10 px rise × `--motion` + fade on `--dur-slide`/glide, out = 8 px drop × `--motion` + fade on `--dur-exit-lg`/`--ease-exit`, a replaced toast fades in place on `--dur-exit`; glass fades only through `ZsFade`. The slot's hold stays `--dur-toast-hold`, paused while the pointer is over that toast or focus is inside the toast region. New strings go to `packages/zanshin_ui/lib/l10n/zs_en.arb` with `@` descriptions, then `flutter gen-l10n` there. Toast buttons stay out of Tab until focus is inside the region (F6), then Tab reaches every button in the stack, the header pills included.

**Never:** No notification history, no macOS notifications, no new toast texts (only the two pill labels). No change to which toasts carry `stays` (11.30 set them). No new Undo logic in `GraphViewModel` — the graph toasts already hide Undo through `identical(model.undoable, outcome)`. No change to the bottom slot's placement in `FloatingShell`.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Tone colour | warn / error / success toast | warn: fill = `warnBg` blended over `flBgStrong`, edge `warn` at α .62; error: same with `remBg`/`rem`; success: plain glass, `flBorder` | — |
| Stays past hold | a toast with `stays`, then a success | both show: the stayer in the stack, the success in the slot below; the success hides after the hold, the stayer stays until × | — |
| Four stayers | four staying toasts | the newest three show; above them "1 more" and "Dismiss all"; "1 more" shows all four | — |
| Dismiss all | ≥2 stayers | every stack toast plays its exit; the slot toast is left | — |
| Same kind | a second failed fetch (same `kind`) | replaces the first in place (old fades in place, new rises); stack count unchanged | — |
| Slot replace | success, then another success or refusal | the new one replaces the slot toast and restarts the hold (as today) | — |
| Push Undo | push toast with Undo, then the graph lands at a newer operation | the push toast keeps its text and loses Undo | the Undo handler still checks the op-log head (`undoOperation`) |
| Graph Undo | graph toast with warnings in the stack, then another own operation | the older toast loses Undo; the new one has it | — |
| Empty | last toast dismissed | its exit plays, then `occupied` is false and the @ pill returns | — |

</intent-contract>

## Code Map

- `app/lib/src/features/shell/shell_toasts.dart` -- `ShellToasts` (one `_current` today; `show` replaces, `dismiss([entry])`, `exited`, `occupied`); `ShellToastEntry` (`tone`, `stays`, `build`, `listenable`); `ShellToastView` + `_ToastMotion` (in/out, replace, hold for ONE toast; `_runHold` skips error/stays) + `_ToastStack`/`_Toast`/`_ToastContent`. The core rewrite.
- `packages/zanshin_ui/lib/src/controls/zs_toast.dart` -- `ZsToast` builds `ZsGlass(fill: strong, radius: pill)`; add the tone tint/edge; add the header pill look.
- `packages/zanshin_ui/lib/src/materials/zs_glass.dart` -- add optional `tint` (alpha-blended over the fill) and `border` override; doc lists the toast.
- `packages/zanshin_ui/lib/src/design/zs_colors.dart:119,127` -- `remBg`, `warnBg` already exist (night `:419,:427`, paper `:605,:613`).
- `packages/zanshin_ui/lib/l10n/zs_en.arb:39` -- `toastDismiss` lives here; add the pill strings next to it. `zanshin_ui.dart` exports — check the header widget is exported.
- `app/lib/src/features/home/home_page.dart:121` -- mounts `ShellToastView` while `occupied`; unchanged.
- `app/lib/src/features/shell/floating_shell.dart:521-533` -- bottom slot: `Positioned(bottom: 20)` + `Focus(bottomFocus)` + `Center(heightFactor: 1)`; height unconstrained, so a column grows upward. F6 (`_focusToast`, `:321`) focuses the first focusable descendant.
- `app/lib/src/features/sync/sync_model.dart:530-579` -- `_pushedEntry`: Undo while `result.recorded`, no listenable; make Undo follow the current operation via `_graph` (`_layoutOp`, `:199`). Kinds at `_fetchedEntry` (`:319`), `_fetchFailedEntry` (`:345`), `_pushFailedEntry` (`:494`), `_pushedEntry`, `_reloadReadFailedEntry` (`:254`).
- `app/lib/src/features/graph/graph_toasts.dart:64,98` -- stale result / stale failure entries get kinds; `graphOutcomeEntry` Undo already follows `model.undoable` (`:193`).
- `app/lib/src/features/home/home_page_view_model.dart:79,104` and `app/lib/src/features/graph/project_files.dart:275` -- open report, track failure, start failure: kinds.
- `app/lib/src/features/graph/graph_view_model.dart:860-903` -- `_undoable` is the latest own outcome, dropped by `_checkHead` when the op-log head moves: read-only evidence that graph toasts already lose Undo.
- `app/test/features/shell/shell_toasts_test.dart` -- harness `pumpShell`; the 11.30 test "a newer toast still replaces it" (`:141`) must flip.
- `app/widgetbook/folders/graph.dart:1980-2110` -- "Toast / Tones": the Replay host (80 high) shows one toast; give it room and samples that stay.

## Tasks & Acceptance

**Execution:**
- `packages/zanshin_ui/lib/src/materials/zs_glass.dart` -- optional `tint` (`Color?`, `Color.alphaBlend(tint, fill)`) and `border` (`Color?`, default `flBorder`) -- the toast's tone layer without a second paint path.
- `packages/zanshin_ui/lib/src/controls/zs_toast.dart` -- warn/error pass `tint: warnBg/remBg`, `border: warn/rem.withValues(alpha: .62)`; add `ZsToastStackHeader` (look only: `more` count with `onMore`, `onDismissAll`, `actionFocusSkip`) rendering the two 24 px pills, built on `ZsControlCore` like the × -- DS tones and `.zs-toasts-hd`.
- `packages/zanshin_ui/lib/l10n/zs_en.arb` (+ generated) -- `toastMore` (`{count} more`, plural-safe int) and `toastDismissAll` ("Dismiss all").
- `app/lib/src/features/shell/shell_toasts.dart` -- `ShellToastEntry.kind` (`Object?`; equal non-null kinds replace in place) and a `staysOpen` getter (`stays || tone == error`); `ShellToasts` keeps the staying entries in show order (`stack`), one `slot`, `expanded`, `current` (the newest toast still showing), `show`/`dismiss([entry])`/`dismissAll()`/`expand()`/`exited()`/`occupied`; `ShellToastView` owns the focus region and a list of cells (stack cells keyed by `kind ?? entry`, leaving ones kept at their index until their exit ends, plus the slot cell), each cell a stateful toast with today's in/out/replace/hold logic; the column is header, stack (newest lowest), slot, gap 8; `exited()` once nothing is shown or leaving.
- `app/lib/src/features/sync/sync_model.dart` -- kinds only on the failure entries (`_reloadReadFailedEntry`, `_fetchFailedEntry`, `_pushFailedEntry`); the fetched and pushed results carry none, so a second warned push never removes the first push's warnings; `_pushedEntry` gets `listenable: _graph` and shows Undo only while `result.recorded` and the graph's layout operation is the push's (`newOpId`) or the one it saw when the result came in -- Undo for the current operation only.
- `app/lib/src/features/graph/graph_toasts.dart`, `home/home_page_view_model.dart`, `graph/project_files.dart` -- kinds only on the failures: stale failure, track failure, start failure. The stale result and the open report (results that stay for their jj warnings) carry none. `GraphToasts` and `SyncModel` remember every toast of theirs that may still show and dismiss them all on dispose (their Undo/Retry would run on a disposed model).
- `app/lib/src/features/shell/shell_toasts.dart` (robustness, in addition to the item above) -- a same-kind repeat whose earlier toast sits hidden behind "N more" (not expanded) moves to the newest end of the stack, so it shows; a toast cell reused for a new entry after its exit ended must still report its next exit (reset the "gone" flag when an entry arrives); a cell with no shown toast never runs the hold.
- `packages/zanshin_ui/lib/src/controls/zs_toast_stack_header.dart` -- the "N more" pill shows only with `more > 0` and an `onMore`, as "Dismiss all" shows only with `onDismissAll`.
- `app/widgetbook/folders/graph.dart` -- "Toast / Tones": Replay host tall enough for a stack, samples 1 (warning clause) and 3 (error) stay.
- Tests: `packages/zanshin_ui/test/controls/zs_toast_test.dart` (tint/edge per tone; header pills, labels, callbacks, 24 high); `packages/zanshin_ui/test/materials/` glass test if one exists for `tint`/`border`; `app/test/features/shell/shell_toasts_test.dart` (stack order newest lowest; stayer + success both show, success leaves; four stayers → three + "1 more", tap shows four; Dismiss all; same kind replaces in place; F6 then Tab reaches all buttons; model unit tests for kind/slot/current/dismissAll/exited; flip the 11.30 test); `app/test/features/sync/sync_model_test.dart` (push toast loses Undo when the layout lands at a newer op; kinds); `app/test/features/graph/graph_toasts_test.dart` (an older warned toast in the stack loses Undo after a newer own op); fix any test that relied on a stayer being replaced. Also: dismissing a toast that is not the newest (model: `dismiss(older)` keeps the rest; widget: × on a stacked toast under a newer slot toast closes it, and dismissing a middle stacked toast keeps its neighbours' places); a same-kind repeat whose earlier toast is hidden shows; a disposed `GraphToasts` and a disposed `SyncModel` with two toasts showing leave none; the push-failed and stale-failure kinds replace their earlier toast, and two warned pushes both stay; a live `ShellToastView` showing a warned push toast and then a graph toast drops the push toast's Undo once the graph lands at the newer operation.

**Acceptance Criteria:**
- Given a push toast with a jj warning showing, when a commit's success toast follows, then both show, the push toast above in the stack, and after the graph lands at the commit's operation the push toast has no Undo while the commit toast has.
- Given a staying toast with focus elsewhere, when the user presses F6, then focus lands in the toast region and Tab moves through every toast's buttons and the header pills; when the last toast goes, focus returns to where F6 took it from.
- Given VoiceOver, when toasts are added to the stack, then each toast is announced once (existing ones keep their element and label), errors as alerts; × and Dismiss all are buttons.

## Spec Change Log

### 2026-11-29 — Review pass 1 (bad_spec loopback 1)
- **Trigger:** the intent audit and the blind review found that the spec's "kinds on the five entries" put a kind on the warned fetched and pushed results, so a second warned push replaced the first push's toast and its "Skipped signing" warnings were gone before being read — the loss Story 11.30 / item I2 is about. The DS names only "a second failed fetch" as a repeat of the same kind.
- **Amended:** Tasks — kinds only on failure toasts (reload read failed, fetch failed, push failed, stale failure, track failure, start failure); results that stay for their jj warnings (fetched, pushed, stale result, open report) carry none. Folded in the same pass's patch findings: hidden same-kind repeat moves to the newest end; `_gone` reset on a new entry; no hold without a shown toast; "N more" gated on `onMore`; dispose dismisses every toast of a source; the missing tests (dismiss non-newest, middle dismiss, dispose with two toasts, more kinds, live push-then-graph Undo).
- **Known-bad state avoided:** a later warned push or fetch silently removing an earlier one's jj warnings from the stack.
- **KEEP:** the pass-1 implementation is saved at `/private/tmp/claude-502/-Users-ralph-bergmann-development-projects-privat-Zanshin/5a7140e3-bdf8-45be-9222-cffc7a94f15a/scratchpad/story-11-36-pass1.patch` (applies cleanly to the baseline with `git apply`). Start from it: it passed every verification command (zanshin_ui 524 tests, app 2926, analyze 0 findings, format clean). Keep its structure — `ShellToasts` with `stack`/`shownStack`/`slot`/`expanded`/`current`/`shows`/`dismissAll`/`expand`, `_ToastCells` + `_placed` + per-cell `_ToastCell`/`_ToastMotion`, `ZsGlass.tint`/`border` with its `shortcut:` comment, `ZsToastStackHeader`, the ARB strings, the push Undo rule (`recorded && (op == newOpId || op == seen)` with `listenable: _graph`), the widgetbook change and all its tests. Then apply only the amendments above.

## Review Triage Log

### 2026-11-29 — Review pass 1
- verdicts: 33 findings — high 0, medium 6, low 18, false 9, maybe-false 0 (blind 15, edge 8, verification-gap 3, intent 7)
- findings:
  - `[medium]` `[bad_spec]` (blind) A same-kind repeat replaces a toast hidden behind "N more", so it stays invisible — amended: the repeat moves to the newest end when its earlier toast is hidden.
  - `[low]` `[reject]` (blind) Overflow 3 → 4 plays the oldest shown toast's drop-out though it waits behind "1 more" — the motion reads as moving behind the pill; a separate motion needs new state; cosmetic.
  - `[false]` `[reject]` (blind) Old failures outlive a later success of the same operation — DS Toast.prompt.md:19: errors stay until × or their action; Retry dismisses its toast.
  - `[false]` `[reject]` (blind) Focus is lost when a focused stacked × or Dismiss all unmounts — the focused node's removal takes focus out of `bottomFocus`, and `bottomFocusChanged(false)` (floating_shell.dart:281) returns it to where F6 took it from.
  - `[low]` `[reject]` (blind) The expanded stack has no height bound — needs five or more errors kept open and "N more" pressed; a scroll or cap adds new layout; unlikely in use.
  - `[low]` `[reject]` (blind) `graph_toasts_test` `shown()` builds the entry instead of reading the rendered toast — the toast tests still assert mounting through `toasts.current` and the view; with stacked and slot toasts side by side the last rendered widget is no longer the newest; test-only.
  - `[medium]` `[bad_spec]` (blind) The push-Undo acceptance criterion is not tested through a live view with a later graph toast — amended: a live `ShellToastView` test with a warned push toast then a graph toast.
  - `[low]` `[reject]` (blind) VoiceOver is only partly covered; "N more" has no hint — alert/live-region semantics are pre-existing and tested in zs_toast_test; the pill's label says what it does.
  - `[low]` `[bad_spec]` (blind) "N more" shows with a null `onMore` — amended: gate it on `onMore`.
  - `[low]` `[bad_spec]` (blind) `_placed` has no test for dismissing a middle stacked toast — amended: middle-dismiss widget test.
  - `[low]` `[reject]` (blind) The tint is asserted in Night only — Paper uses the same code path with `ZsColors.paper` values; no branch differs.
  - `[low]` `[reject]` (blind) Push Undo shows forever when the layout is null or reloads keep failing — a push needs a loaded project; the Undo handler refuses via the op-log head check (`undoOperation`); rare.
  - `[false]` `[reject]` (blind) The review diff lacks the generated l10n files — excluded on purpose; `flutter gen-l10n` re-run left them unchanged.
  - `[low]` `[reject]` (blind) The five kind constants in sync_model.dart are an extra layer — harmless naming; three of them go away with the amendment.
  - `[low]` `[reject]` (blind) `stack`/`shownStack` copy their lists on each call — at most a few entries, per notify; negligible.
  - `[medium]` `[bad_spec]` (edge) Same as the hidden same-kind repeat — grouped with the first row; amended.
  - `[medium]` `[bad_spec]` (edge) A cell gone and its key shown again before the column rebuilds keeps `_gone = true`, so its next exit never reports and `occupied` sticks — verified: `gone()` drops the cell, `_sync` builds a new `_Cell` with the same `ValueKey`, the old State is reused; amended: reset `_gone` when an entry arrives.
  - `[low]` `[bad_spec]` (edge) `_holdStatus` with `shown == null` dismisses the newest toast — `_runHold` forwards when `shown` is null; grouped with the next row; amended: no hold without a shown toast.
  - `[low]` `[bad_spec]` (edge) A focus change after the exit ended runs the hold on an empty cell — same root cause as the row above; amended.
  - `[low]` `[reject]` (edge) Undo offered when the layout is already at a newer foreign op as the push returns — narrow race; the Undo press is refused by the op-log check.
  - `[false]` `[reject]` (edge) A stale "Fetch failed" stays beside a later success — DS: errors stay until × or their action.
  - `[false]` `[reject]` (edge) An unwarned fetched (slot) does not remove a warned fetched in the stack — warnings stay until × (DS Toast.prompt.md:19).
  - `[false]` `[reject]` (edge) Warned graph toasts grow the stack without bound — at most three show; the rest wait behind "N more" by design.
  - `[low]` `[bad_spec]` (verification-gap) Dismissing a toast that is not the newest has no test — amended: model and widget tests.
  - `[low]` `[bad_spec]` (verification-gap) Disposing a source with several toasts is not tested; `SyncModel.dispose` not at all — amended: dispose tests for `GraphToasts` and `SyncModel`.
  - `[low]` `[bad_spec]` (verification-gap) Only the fetch-failed kind is tested — amended: push-failed and stale-failure kind tests, two warned pushes both stay.
  - `[medium]` `[bad_spec]` (intent) The push-then-commit witness is not exercised integrated — grouped with the live push-Undo row; amended.
  - `[false]` `[reject]` (intent) The tint follows `--warn-bg`/`--rem-bg` (.16/.13), not the study's .2/.3, with no contrast deltas — the DS (overlays.css:13-14) uses the tokens, and neither contrast.css nor transparency.css overrides them; the DS's tokens win over the study numbers.
  - `[false]` `[reject]` (intent) Same-kind replacement in place is tested only with synthetic kinds — the shell test covers the in-place motion; the source tests cover that real entries carry kinds (amended to more kinds).
  - `[false]` `[reject]` (intent) Scope 4 already held for graph toasts — descriptive; the push toast was the only source needing code.
  - `[low]` `[reject]` (intent) "Announced once" is tested by a proxy (element kept) — grouped with the VoiceOver row above.
  - `[low]` `[reject]` (intent) The graph toast test helper checks the built entry — grouped with the `shown()` row above.
  - `[medium]` `[bad_spec]` (intent) Kinds on the warned pushed result let a second warned push remove the first's warnings (I2-shaped loss) — amended: kinds only on failures.

### 2026-11-29 — Review pass 2
- verdicts: 31 findings — high 0, medium 2, low 22, false 7, maybe-false 0 (blind 14, edge 7, verification-gap 1, intent 9)
- findings:
  - `[low]` `[reject]` (blind) F6 lands on the header's first pill, so F6 then Enter can run "Dismiss all" — F6 reaches the region's first stop, which the DS places on top (`.zs-toasts-hd`); Enter on a pill labelled "Dismiss all" does what it says; moving F6's target needs new focus logic in `FloatingShell`.
  - `[low]` `[reject]` (blind) Closing one stacked toast from the keyboard sends focus back to where F6 took it from, not to a neighbour — carried in spirit from pass 1 (focus is not lost: `bottomFocusChanged` restores it); keeping focus inside the stack needs new focus management.
  - `[false]` `[reject]` (blind) Open-report toasts outlive their model and Track runs on an old repo — Track targeting the report's own repository after a switch is deliberate (home_page_view_model.dart, Story 11.22 comment); the toasts and `HomePageViewModel` both live with the window.
  - `[low]` `[patch]` (blind) `#filesStartFailed` and `#projectTrackFailed` have no repeat test — grouped with the verification-gap row; tests added.
  - `[low]` `[reject]` (blind) The expanded stack has no limit — carried: needs five or more open errors and "N more"; a scroll or cap adds new layout.
  - `[low]` `[patch]` (blind) No widget test covers a hidden toast moving into view when a shown one is dismissed — widget test added.
  - `[low]` `[reject]` (blind) The stack header appears and disappears without motion — the DS names no header motion; cosmetic.
  - `[low]` `[reject]` (blind) The pushed toast rebuilds on every graph notification — one small widget per notify, the same as the graph toasts' `listenable: model`; negligible.
  - `[low]` `[reject]` (blind) The graph toast test helper checks the built entry — carried.
  - `[low]` `[patch]` (blind) A source picking `#slot` as kind would collide with the slot cell's key — `_slotKey` is now a private `Object()` sentinel.
  - `[low]` `[reject]` (blind) `ZsToastStackHeader` sets `skipTraversal` during build — the same pattern `ZsToast` uses for its buttons (`_ToastNodes.node`), with its reason documented there.
  - `[false]` `[reject]` (blind) `dismiss()` without an entry is ambiguous — documented: it hides `current`, the newest toast still showing.
  - `[low]` `[reject]` (blind) The `_shown` bookkeeping is copied in `GraphToasts` and `SyncModel` — two short copies; a shared helper adds public surface.
  - `[low]` `[reject]` (blind) Widgetbook has no static header or "N more" state — Replay reaches both (checked in pass 1 in Night and Paper); low.
  - `[medium]` `[patch]` (edge) `_ToastCells.gone` removes a cell whose entry `_sync` refilled in the frame its exit ended, so that toast never shows and `occupied` sticks — verified: `_finish` checks the widget-fed `_next`, `gone` removes unconditionally and nulls `slot`; fixed: `gone` keeps a cell that has an entry again.
  - `[medium]` `[patch]` (edge) `_finish` reports gone for a cell the model already refilled — same root cause as the row above; fixed with it.
  - `[low]` `[reject]` (edge) After `expand()` further stayers keep the column growing — carried with the expanded-stack row.
  - `[low]` `[reject]` (edge) A keyboard press on "N more" or "Dismiss all" unmounts the focused pill and focus leaves the region — grouped with the keyboard-focus row above.
  - `[low]` `[patch]` (edge) A staying entry with kind `#slot` duplicates the slot's key — grouped with the `#slot` row; fixed.
  - `[false]` `[reject]` (edge) Dismissing a hidden stacked entry sets `_leaving` without an exit — a hidden entry implies more than three stacked toasts, so `_order` is not empty and `occupied` does not depend on `_leaving`; the next empty state comes from a real exit that calls `exited()`.
  - `[low]` `[reject]` (edge) The push Undo trusts `seen` when the layout is already past `newOpId` — carried: narrow race, the press is refused by the op-log head check.
  - `[low]` `[patch]` (verification-gap) Reload-read-failed, track-failed and start-failed kinds have no repeat test — tests added.
  - `[false]` `[reject]` (intent) Tint follows the DS tokens, not the study's .2/.3, without contrast deltas — carried from pass 1.
  - `[low]` `[reject]` (intent) The push toast gates Undo on the graph layout's operation, not the op-log head — the layout lands at every new operation (op-heads watcher); the Undo press itself checks the head (`undoOperation`); a head read per rebuild would add I/O for the same answer.
  - `[false]` `[reject]` (intent) Stack tests mostly use synthetic entries — the sources now have their own stack tests (warned abandon then abandon, push then abandon, kinds, dispose); the shell tests own the motion.
  - `[low]` `[reject]` (intent) The graph test helper builds the entry — carried.
  - `[low]` `[reject]` (intent) The slot's hold pauses while focus is anywhere in the column — the spec's choice (one focus region); the user is reading the toasts either way.
  - `[false]` `[reject]` (intent) A hidden same-kind repeat moves to the newest end instead of replacing in place — deliberate amendment from pass 1: in place it would stay hidden behind "N more", against the story's aim.
  - `[low]` `[reject]` (intent) VoiceOver is tested by a proxy — carried.
  - `[low]` `[reject]` (intent) No real-app run evidence — the Marionette check was not run in this loop; recorded under the verification notes.
  - `[false]` `[reject]` (intent) I1/I2 are not settled in deferred-work.md — the dispatch prompt says not to edit those bullets; the loop strikes them from the Auto Run Result.

## Design Notes

- The tint is alpha-blended into the fill, so it paints under `--fl-sheen` rather than over it as in CSS (`linear-gradient(tint), sheen, fill`). The sheen is a faint top band; the difference is below what the DS cards show. Mark it `shortcut:` in the code.
- "Dismiss all" clears the stack only (the pills belong to `.zs-toasts-hd`, which heads the toasts that stay); the slot hides on its own hold.
- "N more" expands to the whole stack; the expansion resets once the stack is back to three or fewer.
- Push Undo rule: `undo = result.recorded && (op == result.newOpId || op == seen)`, `op = _graph.layout?.operationId` at build, `seen` = the layout op when the result arrived. Before the graph reloads the layout still shows the pre-push op, which is fine; any other op means a newer operation exists.

## Verification

**Commands:**
- `cd packages/zanshin_ui && flutter gen-l10n && flutter test` -- green.
- `cd app && flutter test` -- green.
- `cargo make --allow-private test-ui-analyze` and `cargo make --allow-private test-dart-analyze` -- 0 findings in changed code.
- `dart format --set-exit-if-changed lib test` in `packages/zanshin_ui`, and `lib test widgetbook` in `app` -- no changes.

**Manual checks (if no CLI):**
- Real app (Marionette): a push with a jj warning, then a commit — both toasts show, the push's without Undo; tones against the DS in Paper and Night (record if not run).

## Auto Run Result

Status: done

**Summary.** Warn and error toasts now take `--warn-bg` / `--rem-bg` as a tint over their glass and their tone at 62 % as the edge; success stays neutral. Toasts that stay (errors, and toasts with jj warnings) stack bottom centre, newest lowest, 8 apart: three show, older ones wait behind an "N more" pill, and from two on a "Dismiss all" pill clears the stack. A repeated failure (same `kind`) replaces its earlier toast in place, or moves to the newest end when the earlier one is hidden; results that stay for their jj warnings carry no kind, so a later warned push never removes an earlier one's warnings. Success and refusals keep one slot below the stack and replace each other there. The push toast's Undo shows only while the push is still the current operation (the graph toasts already followed that rule). F6 then Tab reaches every toast button and the header pills. `GraphToasts` and `SyncModel` dismiss every toast of theirs on dispose.

**Deferred items.**
- **I1** (a toast that stays is replaced by the next toast) — fixed (599fece479bae0394840e88bf26702f74bf52315): a toast that stays joins the stack; a newer toast never replaces it, only a repeated failure of the same kind does.
- **I2** (Story 11.36's part: a newer toast must no longer replace a toast that stays) — fixed (599fece479bae0394840e88bf26702f74bf52315): the push toast with "Skipped signing" warnings stays in the stack until ×, also after a commit's toast or a second warned push (tests in `shell_toasts_test`, `sync_model_test`, `graph_toasts_test`).

**Files changed.**
- `app/lib/src/features/shell/shell_toasts.dart` -- the stack/slot model (`stack`, `shownStack`, `slot`, `expanded`, `current`, `shows`, `dismissAll`, `expand`), `ShellToastEntry.kind`/`staysOpen`, the column view with per-toast cells.
- `packages/zanshin_ui/lib/src/materials/zs_glass.dart` -- optional `tint` (blended into the fill, `shortcut:` noted) and `border`.
- `packages/zanshin_ui/lib/src/controls/zs_toast.dart` -- tone tint and edge.
- `packages/zanshin_ui/lib/src/controls/zs_toast_stack_header.dart` (new, exported) -- the "N more" and "Dismiss all" pills.
- `packages/zanshin_ui/lib/l10n/zs_en.arb` (+ generated) -- `toastMore`, `toastDismissAll`.
- `app/lib/src/features/sync/sync_model.dart` -- kinds on the failure toasts; push Undo only while current; dismiss all own toasts on dispose.
- `app/lib/src/features/graph/graph_toasts.dart`, `home/home_page_view_model.dart`, `graph/project_files.dart` -- kinds on the stale, track and start failures; `GraphToasts` dismisses all its toasts on dispose.
- `app/widgetbook/folders/graph.dart` -- "Toast / Tones" Replay host shows the stack.
- `_bmad-output/implementation-artifacts/sprint-status.yaml` -- 11-36 done.
- Tests: `shell_toasts_test`, `sync_model_test`, `graph_toasts_test`, `project_files_test`, `home_page_test`, `zs_toast_test`, `zs_glass_test`.

**Review findings.** Pass 1: 33 findings (medium 6, low 18, false 9) → one bad_spec loopback (kinds only on failures, plus that pass's fixes folded into the spec). Pass 2: 31 findings (medium 2, low 22, false 7). Patched in pass 2: `gone` keeps a refilled cell (medium); private slot key; kind tests for reload read failed, start failed, track failed; a widget test for a hidden toast coming into view. Deferred: none. Rejected, with reasons in the triage log: overflow motion at four, expanded stack without a height bound, header without motion, F6 landing on the header, focus returning to its F6 origin after a keyboard close, the graph test helper building the entry, VoiceOver proxy test, Night-only tint test, push Undo races (the press is guarded by the op-log head check), layout-op vs op-log head, kind constants, list copies, widgetbook statics, skipTraversal in build, the `_shown` copies, the open report's Track on its own repo (deliberate), failures that stay past a later success (DS: errors stay until × or their action), DS token tints vs the study's .2/.3 (the DS wins), the hidden repeat moving to the newest end (deliberate), I1/I2 ledger (the loop settles it).

**Follow-up review recommendation:** false. Patched entries in the last pass: high 0, medium 1, low 3.

**Verification performed (gate rule: targeted checks only, no `cargo make test` / `test-full` / `coverage`).**
- `cd packages/zanshin_ui && flutter gen-l10n && flutter test` -- 525 passed; gen-l10n left the generated files unchanged.
- `cd app && flutter test` -- 2942 passed, 7 skipped (the existing skips).
- `cargo make --allow-private test-ui-analyze` and `test-dart-analyze` -- 0 findings in changed code each.
- `dart format --set-exit-if-changed --output=none` on `packages/zanshin_ui` (`lib`, `test`) and `app` (`lib`, `test`, `widgetbook`) -- no changes.
- No Rust, FFI or schema change: no cargo test, clippy, fmt, codegen or parity run needed.
- The pass-1 implementation was checked in the catalogue ("Toast / Tones") through Marionette in Night and Paper (tints, "Dismiss all" at two, "1 more" at four, newest lowest). Not run: the real-app check (a warned push, then a commit).

**Residual risks.**
- The expanded stack has no height bound; many open errors after "N more" can run past the window top.
- When a fourth toast that stays arrives, the oldest shown one plays its drop-out as it moves behind "N more".
- The tint paints under `--fl-sheen` (alpha-blended into the fill), where the DS paints it over.
- Not seen in the running app.
