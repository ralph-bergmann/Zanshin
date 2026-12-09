---
title: "A tooltip with jj's diagram is wide enough that the marker stays under the faulty part"
type: bugfix
ticket: '69'
created: '2026-12-09'
status: built
baseline_revision: '02ac52672f01bd737ba2aa1c5879b816ee529331'
route: full
route_source: auto
risk: medium
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_pass: true
followup_review_recommended: false
context:
  - _bmad-output/project-context.md
  - _bmad-output/implementation-artifacts/design_system/components/controls/Tooltip.prompt.md
  - .claude/skills/design-artifacts/SKILL.md
warnings: [oversized]
deferred:
  - summary: >-
      The design system's Tooltip with jj's diagram (Tooltip.jsx, its hand-edited _ds_bundle.js block, the new
      controls.css rules) was never rendered in a browser; the controls card has no mono specimen with a diagram.
    evidence: |-
      Checked only by `node --check _ds_bundle.js` and a node run of zsTipParts against JjMessage's parts.
      A rendered check needs an open mono specimen with a long diagram line on components/controls/controls.card.html,
      best done when Ralph publishes the DS (design-artifacts A and B).
    location: >-
      _bmad-output/implementation-artifacts/design_system/components/controls/Tooltip.jsx
    severity: low
  - summary: >-
      Doc comments in seven zanshin_ui controls cite line numbers in the DS controls.css that no longer match it.
    evidence: |-
      They already pointed 1 to 3 lines off before this story; the six lines the story added after
      controls.css:47 move every rule below them by 6 more. The tooltip files were corrected in the
      follow-up review pass; the others are untouched code.
    location: >-
      packages/zanshin_ui/lib/src/controls/{zs_progress_bar,zs_skeleton,zs_chip,zs_link,zs_disclosure,zs_scroll_area,zs_confirm_dialog}.dart
    severity: low
    resolved: >-
      2026-12-09 — fixed (plan-14-69-closing-run, commit 6496eef9): all 25 controls.css citations in the seven controls point at their rule again.
---

<intent-contract>

## Intent

**Traces:** R6

**Problem:** A mono tooltip (jj's own text) is at most 300 px wide, about 40 JetBrains Mono characters at `--fs-sm`. A diagram line of jj's that is longer wraps, and jj's marker (`^-----^`) then no longer stands under the faulty part. This hits the toasts of a failed Fetch or Push, their rows in Notifications and the notes of the Bookmarks and Tags panels.

**Approach:** The bubble (`packages/zanshin_ui`) cuts a mono message into words and diagrams with `JjMessage`, which moves from `app` into `zanshin_ui` because the bubble cannot import `app`. A mono bubble with a diagram may be as wide as its widest diagram line (300 to 640 px, never wider than the window minus 8 px on each side); diagram lines never wrap, words wrap at the bubble's width, and a diagram line wider than the bubble is cut, opened with the marker in view exactly as `JjDiagram` opens. Every other bubble keeps 300 px. The design system gets the same rule.

## Boundaries & Constraints

**Always:**
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.
- A mono bubble with a diagram opens each cut diagram where `JjDiagram` opens (same offset function, shared — not a copy).
- Placement, timing, fade, semantics and the 300 px of every non-diagram bubble stay as they are.
- Design-system changes go to the repo files under `_bmad-output/implementation-artifacts/design_system/` only; publishing to claude.ai (design-artifacts A and B) is Ralph's, after the loop.
- Code comments name no story or epic (project-context.md, Documentation).

**Never:**
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>`, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed, the parity oracle when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core`, and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.
- No scrolling inside a tooltip; the bubble takes no pointer.
- No change to the words of the messages (Story 14.64), the error card in the graph (Story 14.57), where a tooltip stands or when it shows.
- No change to `JjMessage`'s parsing or `JjDiagram`'s behaviour beyond using the shared offset function.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R6 | Reproduce first | mono tooltip, diagram source line > 40 chars, code at baseline | a widget test shows the marker off the faulty part | the red run is recorded under Witnesses |
| R6 | Medium diagram | mono, source line ~60 chars (≈ 420 px with the app fonts), wide window | bubble wider than 300, at most 640; no diagram line wraps; marker under `nope(x)`; words wrap at the bubble's width | none |
| R6 | Narrow window | same tooltip, window 300 px wide | bubble ≤ window − 16 and fully inside the window; marker still under the faulty part and in view | none |
| R6 | Very wide line | `wideJjError` (source line ~235 chars) | bubble at most 640; diagram cut at the bubble's edges, opened with marker and faulty part in view; marker under the faulty part | none |
| R6 | Other tooltips | non-mono long sentence; mono text without a diagram with long lines | at most 300 px wide, wraps as before | none |

</intent-contract>

## Code Map

- `packages/zanshin_ui/lib/src/controls/zs_tooltip_bubble.dart` -- the bubble: `_maxWidth = 300`, `ConstrainedBox` around `ZsSurface` (padding `fromLTRB(8, 5, 8, 6)`, `ZsSurface.borderWidth` 1), `_BubbleLines` inside `IntrinsicWidth` (Row of message + shortcut, then cmd). The diagram path goes here.
- `packages/zanshin_ui/lib/src/controls/zs_tooltip.dart` -- `ZsTooltip` builds the bubble in `RawTooltip.tooltipBuilder`; `RawTooltip` lays the bubble out with the overlay's size loosened (`raw_tooltip.dart` `_TooltipPositionDelegate.getConstraintsForChild`), so a `LayoutBuilder` in the bubble sees the window width. `_position` already clamps 8 px inside the window. Doc comment "at most 300 wide" needs the new rule. No logic change.
- `app/lib/src/jj_message.dart` -- `JjMessage` / `JjMessagePart` (pure Dart, `dart:ui` only): move with `git mv` to `packages/zanshin_ui/lib/src/jj_message.dart`, unchanged, and export `JjMessage, JjMessagePart` (plus the new offset function) from `packages/zanshin_ui/lib/zanshin_ui.dart`.
- Importers of `jj_message.dart` to repoint (drop the relative import; each file then reaches it through `package:zanshin_ui/zanshin_ui.dart`, add that import where missing): `app/lib/src/features/{bookmarks/list_rail_item,graph/graph_actions,graph/graph_error_card,graph/revset_configs/revset_configs_window,home/open_report_toast,notifications/notifications_rail_item,settings/settings_text_field,shell/shell_toasts,sync/push_sheet}.dart`, `app/lib/src/jj_message_text.dart`, `app/test/features/graph/graph_error_real_worker_test.dart`, `app/test/features/settings/settings_real_worker_test.dart`.
- `app/test/jj_message_test.dart` -- move with `git mv` to `packages/zanshin_ui/test/jj_message_test.dart`, import `package:zanshin_ui/src/jj_message.dart`.
- `app/lib/src/jj_diagram.dart` -- `JjDiagram.build` computes `room` / `offset` (lines 49-52, `_room = 16`); replace those lines with the shared function, keep `hidden` for its semantics and scroll gutter.
- `app/test/helpers/jj_marker.dart` -- `wideJjError`, `expectMarkerUnder(tester, box:, marker:, faulty:)`; `app/test/helpers/app_fonts.dart` `loadAppFonts`; `app/test/helpers/shell_host.dart` `shellHost`, `useShellWindow(tester, size)`.
- `packages/zanshin_ui/test/controls/zs_tooltip_test.dart:56-69` -- "mono shows jj's text in mono --fs-sm…" uses a message with a diagram and `find.text(text)`; it breaks once the message is cut into parts: check the font of each part instead.
- `packages/zanshin_ui/lib/src/controls/zs_toast.dart:235`, `app/lib/src/features/notifications/notifications_rail_item.dart:343`, `app/lib/src/features/bookmarks/list_rail_item.dart:392` -- the mono tooltips of the ticket; they need no change.
- `app/widgetbook/folders/controls.dart:44,1536-1636` -- Tooltip family (`_family(..., more:)`), `_OpenTooltip` opens a bubble without a pointer.
- DS: `_bmad-output/implementation-artifacts/design_system/components/controls/{Tooltip.prompt.md (line 16 "still max 300px, longer lines wrap"), Tooltip.jsx, Tooltip.d.ts, controls.css (lines 38, 47 `.zs-tip`, `.zs-tip.is-mono`)}`, `_ds_bundle.js` (block `// components/controls/Tooltip.jsx`, line ~3426; edit by hand, design-artifacts § E), `readme.md` (dated change lines near line 111).

## Tasks & Acceptance

**Execution:**
- [x] `app/test/jj_message_tooltip_test.dart` -- NEW, written first and run red at the baseline: `loadAppFonts`, `shellHost` + `useShellWindow`, a failed-fetch `ZsToast` (`tooltip:` = `'Fetch failed: <diagram>'`, `tooltipMono: true`) whose text is hovered with a mouse `TestGesture` until the bubble shows (delay + `durHover`); read the bubble (`find.byType(ZsTooltipBubble)`). Tests: (a) source line of ~60 chars: `expectMarkerUnder` + bubble width in (300, 640]; (b) the same in a 300 px wide window: bubble rect inside the window with 8 px margins + `expectMarkerUnder`; (c) `wideJjError`: `expectMarkerUnder` (marker and faulty part in view) + bubble width ≤ 640; (d) non-mono long sentence and (e) mono long text without a diagram: bubble width ≤ 300 -- the witnesses of R6 at the level of the control.
- [x] `packages/zanshin_ui/lib/src/jj_message.dart` (moved) -- add the top-level `jjMarkerOffset` (Design Notes) -- one offset rule for `JjDiagram` and the bubble.
- [x] `packages/zanshin_ui/lib/zanshin_ui.dart` -- export `JjMessage, JjMessagePart, jjMarkerOffset`.
- [x] the importers listed in the Code Map, `app/test/jj_message_test.dart` (moved) -- repoint imports.
- [x] `app/lib/src/jj_diagram.dart` -- use `jjMarkerOffset`; drop `_room`.
- [x] `packages/zanshin_ui/lib/src/controls/zs_tooltip_bubble.dart` -- the diagram path (Design Notes); update the class doc and `ZsTooltip`'s **Bubble** doc paragraph.
- [x] `packages/zanshin_ui/test/controls/zs_tooltip_test.dart` -- adapt the mono style test to the parts; add a bubble-level test that a mono diagram's lines are drawn with `softWrap: false`.
- [x] `app/widgetbook/folders/controls.dart` -- a `more:` use case on the Tooltip family that opens a mono tooltip with `wideJjError`'s text (copy the string, the catalogue cannot import test helpers) through `_OpenTooltip`, for the visual check; update any catalogue test that lists use cases.
- [x] DS: `Tooltip.prompt.md` (the `mono` bullet: the rules of criteria 2–5), `controls.css` (diagram block and line classes, max width through a custom property), `Tooltip.jsx` + its `_ds_bundle.js` block (cut the label into words and diagrams with the same two regular expressions, measure the widest diagram line, set the max width, scroll each cut diagram to the marker with the same offset rule; `pointer-events:none` stays), `Tooltip.d.ts` doc of `mono`, a dated line in `readme.md`.

**Acceptance Criteria:**
- R6: WHEN a mono tooltip whose text holds jj's diagram shows, the bubble shall be as wide as its widest diagram line, at least 300 px and at most 640 px.
- R6: WHEN that tooltip shows, its diagram lines shall not wrap and jj's marker shall stand under the faulty part; its other lines shall wrap at the bubble's width.
- R6: WHEN the window is narrower than the bubble would be, the bubble shall be at most the window's width minus 8 px on each side and stay inside the window.
- R6: WHEN a diagram line is wider than the bubble, the bubble shall show the part holding jj's marker and the faulty part, as `JjDiagram` opens, with the lines cut at the bubble's edges and the marker under the faulty part.
- R6: WHEN a tooltip without `mono`, or a mono tooltip without a diagram, shows, it shall be at most 300 px wide and wrap as before.
- R6: WHEN the story lands, `Tooltip.prompt.md`, `controls.css`, `Tooltip.jsx` and its `_ds_bundle.js` block shall give the rules above.

## Implementation Notes

- The bubble's diagram path is a private `_DiagramBubble` (the `LayoutBuilder` that measures the diagram lines and sets the max width), `_BubbleParts` (the Column of words and diagrams) and `_BubbleDiagram` (one diagram: `Text(softWrap: false)` when it fits, else `SizedBox` → `ClipRect` → `OverflowBox` → `Transform.translate(-jjMarkerOffset)`); split so no `build` passes the 50-line lint. The surface moved into `_BubbleBox`, shared by both paths.
- The `Tooltip.jsx` source hash in `_ds_bundle.js`'s header was already stale before this change (`fc1e596f3e3b` ≠ the file's sha256); it now holds the new file's hash `28338be00097`.

## Plan Change Log

## Review Triage Log

### 2026-12-09 — Review pass
- verdicts: 28 findings — high 0, medium 5, low 16, false 7, maybe-false 0
- findings:
  - `[medium]` `[patch]` (verification-gap) A diagram that fits could be cut by ~18 px and no test notices -- test (a) now asserts bubble width = diagram paragraph width + 18 and no `ClipRect`; red with `+ _chrome` dropped (line 66), green after.
  - `[medium]` `[patch]` (verification-gap) Nothing checks that a too-wide line is clipped at the bubble's edges -- test (c) now asserts exactly one `ClipRect` inside the bubble and measures the marker against it; red with the `ClipRect` replaced (line 98), green after.
  - `[false]` `[reject]` (intent-alignment) Proof only on a toast, not the Notifications row or the Bookmarks/Tags note -- all three render through `ZsTooltip` → `ZsTooltipBubble` with `mono` (`zs_toast.dart:235`, `notifications_rail_item.dart:343`, `list_rail_item.dart` via `InspectorCutTooltip`); the fix lives in that one bubble and the witness drives the real `ZsToast` control.
  - `[medium]` `[patch]` (intent-alignment) Test (a) never compares the width to the widest diagram line -- same fix as the first row.
  - `[false]` `[reject]` (intent-alignment) A mono diagram bubble with all lines shorter than 300 px comes out narrower than 300 (reading A1 vs A2) -- every caller's text starts with a words line wider than 300 px (`Fetch failed: Failed to parse revset…`, `The bookmarks could not be read: …`), so the bubble reaches its limit; the story's "may be wider than 300" and criterion 5's max-content behaviour describe a limit, not a padded minimum.
  - `[medium]` `[patch]` (intent-alignment) "In view" measured against the bubble's outer rect, not the clip -- test (c) passes the `ClipRect` as `box` to `expectMarkerUnder`.
  - `[false]` `[reject]` (intent-alignment) Flutter limits by the overlay, the DS by the browser window -- `RawTooltip` shows the bubble in the window's overlay, whose loosened constraints are the window's size; both docs now say so.
  - `[low]` `[reject]` (intent-alignment) The DS JSX/CSS path was never rendered -- the DS is the reference demo that Ralph reviews and publishes after the loop; `node --check` and a node run of `zsTipParts` against `JjMessage` passed; rendering needs a new card specimen (recorded in `deferred`).
  - `[false]` `[reject]` (intent-alignment) A wider bubble lands elsewhere -- `_position` is unchanged; it applies the same flip-and-clamp rule to the wider size, which is what "where a tooltip stands" means.
  - `[low]` `[reject]` (blind) A diagram plus a shortcut breaks the marker -- no caller passes `mono` together with a shortcut (searched `app/lib`, `packages/zanshin_ui/lib`); the plan records it as an accepted limit, and a correct fix would measure the shortcut (new branches).
  - `[low]` `[patch]` (blind) `jjMarkerOffset` has no unit test -- table test added in `packages/zanshin_ui/test/jj_message_test.dart` (fits, far right, middle, marker wider than the view).
  - `[low]` `[reject]` (blind) The 8 px margin is defined twice -- the bubble's `_margin` doc names `ZsTooltip`'s placement; sharing it needs a non-private constant (new surface) for a value that has not changed since the DS was made.
  - `[low]` `[patch]` (blind) Test (c) does not check that the bubble grew -- now asserts `moreOrLessEquals(640)` in the 1440 px window.
  - `[medium]` `[patch]` (blind) "Marker in view" checked against the wrong box -- same fix as the `ClipRect` row.
  - `[low]` `[reject]` (blind) Each diagram line is laid out twice -- a tooltip holds one or two diagram parts and lays out once per showing; merging the measurements restructures the widgets for no visible gain.
  - `[low]` `[reject]` (blind) `_BubbleLines` gained coupled `diagram` / `view` parameters -- the only caller that sets `diagram` (`_DiagramBubble`) always sets `view`; no named harm, the change is style.
  - `[low]` `[patch]` (blind) The DS layout effect misses a `mono` change -- `mono` added to the dependencies in `Tooltip.jsx` and its bundle block.
  - `[false]` `[reject]` (blind) A trailing line break adds an empty line -- before the change a mono `Text(message)` with a trailing `\n` drew the same empty last line, as `JjMessageText` does; nothing changed.
  - `[low]` `[reject]` (blind) The DS rule has no specimen on the card -- same as the DS-render row (recorded in `deferred`).
  - `[low]` `[reject]` (blind) The plan's Design Notes misplace the 300 px CSS rule -- a plan-file finding that names no defect in the code (`controls.css` keeps `max-width:300px` on `.zs-tip`, which the code follows).
  - `[low]` `[patch]` (blind) Two doc comments disagree on the limit -- both now say "the window (the overlay the bubble is laid out in) less 8 px on each side".
  - `[low]` `[reject]` (edge) Right/left placement does not clamp X, so a wide bubble can leave the window -- no mono tooltip is placed left or right (searched); the side rule in `_position` predates this change and a fix adds clamping branches.
  - `[low]` `[reject]` (edge) A shortcut narrows the diagram's slot -- same as the blind shortcut row.
  - `[low]` `[patch]` (edge) DS effect dependencies miss `mono` -- same fix as the blind row.
  - `[low]` `[reject]` (edge) The DS does not recompute on window resize -- demo only, the tooltip hides after 5 s or on leave; a fix adds a resize listener.
  - `[false]` `[reject]` (edge) `scrollWidth` rounding clips the last glyph -- `scrollWidth` rounds to the nearest pixel, so the shortfall is at most 0.5 px, inside the last glyph's right side bearing; no ink is cut.
  - `[low]` `[reject]` (edge) Claim: a side-placed mono diagram tooltip leaves the window -- same as the right/left row.
  - `[false]` `[reject]` (edge) Claim: a short diagram gives a bubble narrower than 300 -- same refutation as the A1/A2 row.

### 2026-12-09 — Review pass (follow-up: Witnesses against their tests)
- verdicts: 28 findings — high 0, medium 4, low 19, false 5, maybe-false 0
- findings:
  - `[false]` `[reject]` (blind) `view` = (widest + 18) − 18 may be one ulp below the measured width, so a fitting diagram takes the cut path -- the widths come from the engine as 32-bit floats; adding and taking 18 from such a value is exact in a double, and both painters measure the same text with the same style.
  - `[low]` `[reject]` (blind) A shortcut or `cmd` beside a diagram narrows its slot -- carried: same as the logged shortcut row.
  - `[low]` `[patch]` (blind) Line references into `controls.css` and `Tooltip.jsx` are stale -- fixed in the files this story touched: `_drift` now cites `controls.css:54-57`, `ZsTooltip` `controls.css:36-57` and `Tooltip.jsx:79` (the `m = 8` line). The other seven files already pointed 1-3 lines off before this story; recorded in `deferred`.
  - `[low]` `[patch]` (blind) `_diagramMaxWidth` cites `.zs-tip.has-diagram`, which only reads `--tip-max` -- the doc now names `Tooltip.jsx`'s layout effect that sets `--tip-max`.
  - `[low]` `[reject]` (blind) `_margin = 8` copies `ZsTooltip._gap` -- carried: same as the logged 8 px margin row.
  - `[low]` `[reject]` (blind) Each diagram line is measured three times and the message parsed per build -- carried: same as the logged "laid out twice" row; the parse runs once per bubble build, not per frame (the `AnimatedBuilder` child is built once).
  - `[low]` `[reject]` (blind) `zanshin_ui` has few tests of its own width logic -- the gate maps a `zanshin_ui` change to the `app` suite too (`gate-plan`), and the width witnesses need the app's fonts; no change escapes them.
  - `[medium]` `[patch]` (blind) No test with two diagrams of different widths -- see the verification-gap row of the same claim.
  - `[low]` `[patch]` (blind) `jjMarkerOffset` has no case with the marker at the far left -- row added to the table test (`left - room < 0` clamps to 0).
  - `[low]` `[reject]` (blind) No case with a window narrower than 316 px and a short diagram -- the same `min` that test (b) witnesses sets the limit; a window that narrow is not a real Zanshin window.
  - `[low]` `[reject]` (blind) The DS copies `JjMessage`'s two regular expressions with no parity check -- the DS is a demo; a parity test is new infrastructure for it.
  - `[low]` `[reject]` (blind) An empty word part draws a blank line in Flutter but none in the DS -- jj's diagrams end with a `  = …` line, so neither a blank line between two diagrams nor a trailing one arises in jj's text; DS demo only.
  - `[low]` `[reject]` (blind) The catalogue shows only the cut case -- test (a) covers the whole-diagram case at the control; a second use case adds nothing a test misses.
  - `[low]` `[reject]` (edge) A shortcut narrows the diagram's slot -- carried: same as the logged shortcut row.
  - `[low]` `[reject]` (edge) A right/left placed wide bubble can leave the window -- carried: same as the logged right/left row.
  - `[false]` `[reject]` (edge) Claim: "at least 300" is only the floor of the max width -- carried: same refutation as the A1/A2 row.
  - `[medium]` `[patch]` (verification-gap) The 300 px floor of a mono bubble with a short diagram is pinned by no test -- new test "a mono tooltip with a short diagram and long words is 300 wide"; red with the floor dropped (`math.max(_maxWidth, …)` → `widest + _chrome`): line 117 `Expected: 300.0 (±1.0) Actual: <143.39>`; put back, green.
  - `[medium]` `[patch]` (verification-gap) "As wide as its widest diagram line" is tested with one diagram only -- new test "a mono tooltip with two diagrams is as wide as the wider one"; red with only the first diagram measured (`break` in the loop): line 133 `Expected: 433.79 (±1.0) Actual: <300.0>`; put back, green.
  - `[low]` `[reject]` (verification-gap) The bubble-level witness checks `softWrap` only -- its recorded red (line 80) fails on the change it is listed for, and the words' assertion fails if they get `softWrap: false`; the geometric wrap is test (a)'s.
  - `[low]` `[patch]` (intent) "Opens as `JjDiagram` opens" is not pinned at the bubble: test (c) passes with scroll-to-end or without the 16 px -- test (c) now asserts 16 px between the marker's right edge and the clip's; red with the bubble's offset set to `width - view`: line 112 `Expected: 16.0 (±0.01) Actual: <52.81>`; put back, green.
  - `[medium]` `[patch]` (intent) Criterion 1's "at least 300" is never tested below 300 px of diagram -- same fix as the 300 px floor row.
  - `[low]` `[reject]` (intent) The `softWrap` witness is structural -- same as the verification-gap `softWrap` row.
  - `[false]` `[reject]` (intent) Test (b) checks only the horizontal window limit -- the vertical placement is `_position`'s, unchanged by this story; only the width changed.
  - `[false]` `[reject]` (intent) Witnesses drive only the toast -- carried: same refutation as the logged toast-only row.
  - `[low]` `[patch]` (intent) The DS's new runtime logic has no Witnesses entry -- a line added under Witnesses: no test harness for the DS, checked by `node --check` and a node run of `zsTipParts`; its render is in `deferred`.
  - `[low]` `[reject]` (intent) The 300 px guards assert width only, not "wrap as before" -- their code path (`_BubbleBox(maxWidth: _maxWidth, …)` with `_BubbleLines`) is the baseline's, unchanged.
  - `[false]` `[reject]` (intent) The `JjDiagram` tests do not pin its offset -- the move and the shared function are arithmetic-identical to the old lines, and the table test of `jjMarkerOffset` pins the function both callers use.
  - `[low]` `[patch]` (intent) The (b) witness cites line 81; the assertion is at line 88 now -- the entry now says line 88 (81 at the time of the red run).

## Design Notes

**Why move `JjMessage`.** The bubble must know which lines are a diagram and where the marker is; `zanshin_ui` cannot import `app`. Moving the pure parser keeps one parser; a parameter on `ZsTooltip`/`ZsToast` would make every caller parse. `JjDiagram`/`JjMessageText` stay in `app` (they scroll, have a scroll bar and use app l10n).

**Shared offset** (consolidate, do not copy: "as `JjDiagram` opens" then holds by construction):
```dart
/// How far a diagram [width] wide moves left in a view [view] wide so that jj's marker, from [left] to [right],
/// shows with up to 16 px free beside it; a marker wider than the view shows its start.
double jjMarkerOffset({required double left, required double right, required double width, required double view}) {
  final double room = math.min(16, math.max(0, (view - (right - left)) / 2));
  return math.min(right + room - view, left - room).clamp(0, math.max(0, width - view));
}
```

**Bubble.** Only when `mono && changeId == null` and `JjMessage(message).hasDiagram`; otherwise the build is today's, unchanged. In that case a `LayoutBuilder` around the bubble's box (outside `IntrinsicWidth`, which cannot run a `LayoutBuilder`) measures each diagram part with a `TextPainter` (the label style merged over `DefaultTextStyle`, `MediaQuery.textScalerOf`), and sets the max width:
```dart
final double chrome = 16 + 2 * ZsSurface.borderWidth; // padding 8 + 8, the border
final double limit = math.min(math.min(640, box.maxWidth - 16), math.max(300, widest + chrome));
```
Inside, the message is a `Column(crossAxisAlignment: start)` of the parts as `JjMessageText` lays them out: words `Text(part, style: label)` (they wrap), diagrams a private widget given the content width `limit - chrome`. A diagram that fits is `Text(part, style: label, softWrap: false)`; one wider is `SizedBox(width: contentWidth)` → `ClipRect` → an overflow box aligned top-left (e.g. `OverflowBox(fit: OverflowBoxFit.deferToChild, alignment: Alignment.topLeft, maxWidth: double.infinity)`) → `Transform.translate(Offset(-jjMarkerOffset(...), 0))` → `Text(part, softWrap: false)`. Every widget in that path must answer intrinsic width queries (no `LayoutBuilder` under `IntrinsicWidth`). A mono diagram bubble has no shortcut in practice; with one, the diagram still gets the full content width (accepted limit).

**DS.** The DS demo mirrors the Flutter rule; it needs no exact parity of measuring code. CSS stays declarative where it can: `.zs-tip.is-mono` keeps `max-width:300px`; a bubble with a diagram takes `max-width:var(--tip-max)` set by the layout effect, the diagram lines are `display:block;white-space:pre;overflow:hidden`, the marker sits in its own span so the effect can measure it.

## Verification

**Commands:**
- `cargo make test-app jj_message_tooltip_test.dart` -- expected: red at the baseline for (a), (b), (c) (record the failing assertion lines); green after.
- `cd packages/zanshin_ui && flutter test` -- expected: all pass (moved `jj_message_test.dart`, tooltip, toast tests).
- `cargo make test-app` -- expected: the whole app suite passes (13 importers moved; every `JjDiagram` / `expectMarkerUnder` test).
- `cargo make --allow-private test-ui-analyze` and `cargo make --allow-private test-dart-analyze` -- expected: no findings.
- `dart format --set-exit-if-changed app packages/zanshin_ui` -- expected: exit 0.
- `node --check _bmad-output/implementation-artifacts/design_system/_ds_bundle.js` -- expected: no output.

### Verification notes

**Witnesses** (each seen red at baseline `02ac5267`, green after):
- `app/test/jj_message_tooltip_test.dart` "a mono tooltip with jj's diagram is as wide as the diagram, the marker under the faulty part, the words wrapped" -- red: `jj_marker.dart:54` `Expected: 705.69 (±0.01) Actual: 593.5` (^-----^ under nope(x)).
- same file, "in a narrow window the bubble keeps 8 px inside it and the marker under the faulty part" -- red: line 81 at the time (line 88 now) `Expected: a value less than or equal to <292> Actual: <308.0>`.
- same file, "a diagram wider than any bubble is cut and opens with the marker and the faulty part in view" -- red: `jj_marker.dart:54` `Expected: 771.69 (±0.01) Actual: 593.5`.
- `packages/zanshin_ui/test/controls/zs_tooltip_test.dart` "a mono bubble draws jj's diagram lines without wrapping and lets its words wrap" -- red with the baseline bubble put back for one run: line 80, `find.text(_diagramLines)` finds no widget (the message was one Text).
- Review follow-up, test (a) strengthened (bubble width = the diagram paragraph's width + 18, no `ClipRect` in the bubble) -- red with `+ _chrome` dropped from the limit: line 66 `Expected: 433.79 (±1.0) Actual: 415.79`; put back, green.
- Review follow-up, test (c) strengthened (bubble width ≈ 640, exactly one `ClipRect` inside the bubble's rect, `expectMarkerUnder` measured against that `ClipRect`) -- red with the `ClipRect` replaced by a `KeyedSubtree`: line 98 `Expected: exactly one matching candidate Actual: Found 0 widgets with type "ClipRect"`; put back, green.
- `packages/zanshin_ui/test/jj_message_test.dart` "jjMarkerOffset moves a wide diagram so the marker shows with 16 px free beside it" -- a table test of the new public function (fits → 0; far right → `width - view`; middle → 16 px free on the right; marker wider than the view → `left`); no behaviour change, so no red run.
- "a tooltip without mono stays at most 300 wide" and "a mono tooltip without a diagram stays at most 300 wide" guard the unchanged paths; they pass at baseline as intended (criterion: no change).
- The move of `JjMessage` and the shared `jjMarkerOffset` in `JjDiagram` change no behaviour; the existing `JjDiagram` / `expectMarkerUnder` tests in the app suite cover them.
- Follow-up review, `app/test/jj_message_tooltip_test.dart` test (c) "opens as JjDiagram" (16 px between the marker's right edge and the clip's) -- red with the bubble's offset set to `width - view`: line 112 `Expected: 16.0 (±0.01) Actual: <52.81>`; put back, green.
- Follow-up review, same file, "a mono tooltip with a short diagram and long words is 300 wide" (the 300 px floor) -- red with the floor dropped: line 117 `Expected: 300.0 (±1.0) Actual: <143.39>`; put back, green.
- Follow-up review, same file, "a mono tooltip with two diagrams is as wide as the wider one" -- red with only the first diagram measured: line 133 `Expected: 433.79 (±1.0) Actual: <300.0>`; put back, green.
- The DS (`Tooltip.jsx`, its `_ds_bundle.js` block, `controls.css`) gains runtime logic but has no test harness in the repo: checked by `node --check` and a node run of `zsTipParts` against `JjMessage` (Checks run); its render is in `deferred`.

**Checks run:**
- `cargo make test-app test/jj_message_tooltip_test.dart` -- red 3/5 at baseline, 5/5 green after.
- `cd packages/zanshin_ui && flutter test` -- 621 passed.
- `cargo make test-app` (whole suite) -- 4053 passed.
- `cargo make --allow-private test-ui-analyze` / `test-dart-analyze` -- 0 findings each (after splitting two over-long `build`s and moving a test helper below `main`).
- `dart format --set-exit-if-changed app packages/zanshin_ui` -- 0 changed.
- `node --check _bmad-output/implementation-artifacts/design_system/_ds_bundle.js` -- no output; no `</script` / `<!--` in it. `zsTipParts` run with node on the medium diagram, a text without a diagram and the tooltip test's text gives the same parts as `JjMessage`.
- Review follow-up: `cargo make test-app test/jj_message_tooltip_test.dart` 5/5; `flutter test test/jj_message_test.dart test/controls/zs_tooltip_test.dart` in `packages/zanshin_ui` 24/24; `test-ui-analyze` and `test-dart-analyze` 0 findings; `dart format --set-exit-if-changed` 0 changed; `node --check _ds_bundle.js` clean after adding `mono` to the layout effect's dependencies in `Tooltip.jsx` and its bundle block (source hash now `7e374ff877f6`). The two docs (`ZsTooltip`, `ZsTooltipBubble`) now both say "the window (the overlay the bubble is laid out in) less 8 px on each side".
- Follow-up review pass: `cargo make test-app test/jj_message_tooltip_test.dart` 7/7 (and red as listed under Witnesses with each change taken back); `cd packages/zanshin_ui && flutter test` 622 passed; `cargo make test-app` (whole suite) 4055 passed; `cargo make --allow-private test-ui-analyze` and `test-dart-analyze` 0 findings each; `dart format --set-exit-if-changed app/test/jj_message_tooltip_test.dart packages/zanshin_ui` 0 changed; `node --check _ds_bundle.js` clean.
- Visual: catalogue on macOS, Marionette, `zanshinCatalogue.open path=controls/tooltip/jj-diagram`, screenshot: the bubble is wider than the 300 px ones, cut at its edges, `^-----^` under `nope(x)` near the right edge, the words below on their own lines. The DS card was not rendered (no headless-Chrome comparison run).

**Manual checks (if no CLI):**
- Visual check (project-context.md, UI tooling): run the catalogue (`flutter run -d macos -t widgetbook/main.dart` from `app/`, in the background), connect Marionette, open the new Tooltip use case with `zanshinCatalogue.open`, take a screenshot: the bubble is wider than 300 px, at most 640, the diagram cut with `^-----^` under `nope(x)`, the words wrapped. If the catalogue or Marionette is not available in the run, record that under the verification notes with the reason.

## Auto Run Result

Status: built

**Summary.** A mono tooltip whose text holds one of jj's diagrams is now as wide as its widest diagram line (300 to 640 px, never wider than the window less 8 px on each side). Diagram lines never wrap, so jj's marker stays under the faulty part, and the words wrap at the bubble's width. A diagram line wider than the bubble is cut at its edges and opens with the marker in view, through the same `jjMarkerOffset` that `JjDiagram` now uses. Every other tooltip keeps 300 px. `JjMessage` moved from `app` into `zanshin_ui` so the bubble can parse jj's text. The design system says the same.

**Files changed.**
- `packages/zanshin_ui/lib/src/controls/zs_tooltip_bubble.dart` -- the diagram path (`_DiagramBubble`, `_BubbleParts`, `_BubbleDiagram`, shared `_BubbleBox`).
- `packages/zanshin_ui/lib/src/controls/zs_tooltip.dart` -- the Bubble doc paragraph.
- `packages/zanshin_ui/lib/src/jj_message.dart` (moved from `app/lib/src/`) -- plus `jjMarkerOffset`; exported from `packages/zanshin_ui/lib/zanshin_ui.dart`.
- `app/lib/src/jj_diagram.dart` -- uses `jjMarkerOffset`.
- 10 app `lib` files and 2 app tests -- imports repointed to `package:zanshin_ui`.
- `app/test/jj_message_tooltip_test.dart` -- new witnesses (a)-(e); `packages/zanshin_ui/test/jj_message_test.dart` (moved) -- plus the `jjMarkerOffset` table test; `packages/zanshin_ui/test/controls/zs_tooltip_test.dart` -- mono style per part, `softWrap` witness.
- `app/widgetbook/folders/controls.dart` -- the Tooltip use case "jj diagram".
- DS: `Tooltip.prompt.md`, `Tooltip.d.ts`, `Tooltip.jsx`, `controls.css`, the Tooltip block of `_ds_bundle.js`, a dated line in `readme.md`.

**Review.** 28 findings: 5 medium and 5 low patched (test (a) checks the whole diagram fits, test (c) checks the clip, the growth and the marker against the clip; `jjMarkerOffset` table test; `mono` in the DS effect's dependencies; one doc wording), 0 deferred findings, every other finding rejected with its reason in the Review Triage Log. One result for later is in `deferred:` (the DS Tooltip with a diagram was never rendered). Patched counts by verdict: high 0, medium 2 entries (5 rows), low 3 entries.

**Follow-up review recommended (first pass):** true -- two medium entries were patched; the unverified risk is the hand-edited `_ds_bundle.js` Tooltip block and its CSS, which were never rendered in a browser.

**Verification.** See Verification notes: witnesses red at baseline and green after; `cargo make test-app test/jj_message_tooltip_test.dart` 5/5; `flutter test` in `packages/zanshin_ui` 622 passed (after the review patches); whole `cargo make test-app` 4053 passed (before the test-only review patches); `test-ui-analyze` / `test-dart-analyze` 0 findings; `dart format --set-exit-if-changed` 0 changed; `node --check _ds_bundle.js` clean; catalogue screenshot of the new use case via Marionette. No full gate (gate rule of the run).

**Follow-up review pass (2026-12-09, Witnesses against their tests).** 28 findings: high 0, medium 4, low 19, false 5. Patched: 2 medium entries (no test pinned the 300 px floor of a short diagram; no test had two diagrams) with two new witnesses, and 6 low entries (test (c) now pins the 16 px opening of `jjMarkerOffset` at the bubble; a far-left row in the `jjMarkerOffset` table; three stale doc references in the tooltip files; the `_diagramMaxWidth` doc; a DS line and a corrected line number under Witnesses). Each new or strengthened witness was seen red with its change taken back. Deferred: stale `controls.css` line references in seven untouched controls. Every rejected finding has its reason in the Review Triage Log. Files changed in this pass: `app/test/jj_message_tooltip_test.dart`, `packages/zanshin_ui/test/jj_message_test.dart`, doc comments in `packages/zanshin_ui/lib/src/controls/zs_tooltip.dart` and `zs_tooltip_bubble.dart`. Checks: see the follow-up line under Checks run.

**Follow-up review recommended:** false -- this follow-up pass patched no high finding; patched by verdict: high 0, medium 2 entries, low 6 entries.

**Residual risks.** A mono diagram tooltip with a shortcut, or placed left or right, is not handled (no caller does either). The DS was not rendered. A cut line hides its gutter (`1 |`) as `JjDiagram` does.
