---
title: 'Gap bands and short texts scroll the same way in both diff layouts'
type: bugfix
ticket: '43'
created: '2026-12-05'
status: done
baseline_revision: '9adaf70dd3df8904184dd82ffc118349565693dc'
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
warnings: [oversized]
deferred:
  - summary: >-
      Check for Ralph after the loop: in the running app, the Undo Timeline's 400 px panel (an unbounded body), side by
      side with the sides together and apart, scroll to a gap row's Show and tap it.
    evidence: |-
      The ticket's running-app witness. This unattended run starts no app. W1 covers the same path in a bounded 300 px
      test host; the unbounded host shares `_DiffScrollContent` and `DiffSideScrolls`, but no side-by-side test there
      has a gap row.
    severity: low
    resolved: >-
      2026-12-07 — checked in the running app (Claude, Marionette): the gap rows stay in view with the sides together
      and apart, Show was clicked with the sides apart. Seen with it: the bottom scroll bar covers a diff's last row;
      reported to Ralph.
  - summary: >-
      Turning "Scroll sides together" off while scrolled past the left side's own overflow starts the new left scroll
      view beyond its maximum extent, until the scroll physics bring it back.
    evidence: |-
      Reported by the edge-case review, inferred from `ScrollPosition` and not observed. `restartHorizontal` starts both
      new controllers at the left offset when the right one has no clients; that rule and the together to apart switch
      predate this story (the old together branch restarted the same way). Settle it with a widget test: together,
      scroll to the end of a diff whose widest text is on the right, turn together off, read the left offset after a
      pump.
    location: >-
      app/lib/src/features/graph/inspector_diff_view.dart, `_DiffBodyController.restartHorizontal`
    severity: low (unverified)
    resolved: >-
      2026-12-05 — rejected (plan-14-43-closing-run): the scroll viewport clamps the offset into its extent in its
      first layout, so the narrower side starts idle at its own end; a widget test now pins it (commit f289ce49).
---

<intent-contract>

## Intent

**Traces:** R5

**Problem:** Three left-overs of the second way to scroll sideways. Side by side, a gap or unchanged band stays in view (`_SideGapBand` puts its text in a `Flexible`), so in a narrow body its Show pill or "Show all" is cut off, where unified scrolls to it. With the sides together the content still sits in an outer horizontal `SingleChildScrollView > _DiffWidthBox > DiffPinned`, while unified and the sides apart scroll under `DiffSideScrolls`. And there `ensureVisible` / `showOnScreen` on a short text scrolled past leave its start left of its slot by the slot's inset (236 px in the guard test), because the outer scroll view reveals the text's place in the row.

**Approach:** Side-by-side bands put their text in the same `_TextSlot` as unified gap rows (the left side's scroll). The sides together scroll under `DiffSideScrolls` with one scroll view over the full width, whose extent is the widest overflow of either side; `_DiffWidthBox`, the outer `SingleChildScrollView` and `DiffPinned` go. Every text slot then has `widths`, so its own reveal (`_RenderDiffSideTextViewport._reveal`) works in every layout.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

Also always: unified stays exactly as Story 14.41 and its closing run left it. Side by side, lines, numbers, the selection, the copy rule (decision 14.a) and the pointer behave as before. Each change of the sides-together scroll extent against today is recorded in Design Notes. Existing tests stay green; an assertion changes only where this story changes what it pins (the side-by-side band in the "scrolled sideways by 100" test, the 236 in the reveal guard) — list each in Implementation Notes.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Also never: VoiceOver for nodes scrolled out of view (Story 14.42, done); what a drag selects or a copy holds; the mode row moving with the scroll (it stays in view as in unified); publish to claude.ai.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R5-a | Narrow body, side by side | 300 px, a whitespace gap row whose text and Show run past the body; sides together, then apart | scrolling the left (or only) horizontal scroll brings Show inside its slot; a tap on it opens the gap ("1 line with only whitespace changes" … the lines show) | No error expected (no `RenderFlex overflowed`) |
| R5-b | Side-by-side bands, scrolled 100 | the "scrolled sideways by 100" fixture, sides together | the unchanged rows' text and Show all move left by 100, as unified | No error expected |
| R5-c | Sides together, structure and extent | a conflict header wider than every cell | no horizontal `SingleChildScrollView` above a line's text; at `maxScrollExtent` the header's end meets its slot's right edge (today it reaches only half its overflow) | No error expected |
| R5-d | Sides together, reveal | the guard test's diff scrolled to the end, `ensureVisible` / `showOnScreen` on the right 'short' | the horizontal offset is 0 and the text lies inside its slot | No error expected |
| R5-e | Sides apart, a band | a band on the left side's scroll | the right side's offset does not move when the band's slot reveals or scrolls | No error expected |

</intent-contract>

## Code Map

- `app/lib/src/features/graph/inspector_diff_hunk.dart` -- `_SideGapBand` (about line 1507: `Container(padding left 8) > Row[SizedBox(arrow width, arrows), Flexible(child: text)]`) -- the band to change; `_TextSlot` (1423: `ClipRect > Focus(reveal) > DiffSideTextViewport(controller: left ? pin.horizontal : (pin.rightHorizontal ?? pin.horizontal), widths: pin.widths, left: left)`) -- reuse as is; `_UnifiedGapRow` (1075) -- unified band already does `_TextSlot(pin: pin, left: true, child: text)`; `_SideBySideHunk` doc (1148) and `_SideBySideRowList.addGap` / `addUnchanged` (1261, 1287) call `_SideGapBand`. `_GapText` / `_UnchangedText` are `Row(mainAxisSize.min)` of unflexible children, so at a narrow bounded width they overflow; in a slot they lay out at their own width.
- `app/lib/src/features/graph/inspector_diff_view.dart` -- `_DiffBody._overlay` (1694) and its use in `pin(overlay:)` (2044–2049); `_DiffBodyController.widths` doc (1742), `pin` (1777: `widths: overlay ? widths : null`), `restartHorizontal` (1788) and the `didUpdateWidget` call (1706, keep as is); `_DiffScrollContent` (2214–2271: `body._overlay ? DiffSideScrolls(...) : SingleChildScrollView > _DiffWidthBox > DiffPinned(content)`); `_DiffWidthBox` / `_RenderDiffWidthBox` (2286–2355, go); `import 'diff_pinned.dart'` (16); `DiffPin.widths` doc (1290s) and class doc's **Scrolling** paragraph (52–58).
- `app/lib/src/features/graph/diff_side_scrolls.dart` -- `DiffSideScrolls`: with `right == null` one scroll view over `viewport` whose `_SideExtent(left: true)` counts only left reports; `_SideExtent` / `_RenderSideExtent.computeDryLayout` (`_width + _widths.overflow(left: _left)`); docs (lines 8–18, 70–71).
- `app/lib/src/features/graph/diff_side_text_viewport.dart` -- class doc (11–18: "With [widths] (unified, or the sides scroll apart)"); `_reveal` doc (207–209: "with the sides together the scroll view around the lines reveals it"); the `_widths == null` early return stays (the unit tests build it without widths).
- `app/lib/src/features/graph/diff_pinned.dart` -- only user is the sides-together pin; delete with it.
- `app/lib/src/features/graph/diff_selection_scope.dart` -- no change expected: `textScroll: horizontal`, `rightTextScroll: right` (null together), `sides: true` already treat together like the overlay layouts.
- `app/test/features/graph/inspector_diff_view_test.dart` -- `scrolled sideways by 100, a gap row's text and Show all move with the lines unified and keep their place side by side…` (1027: `moved = unified ? 100 : 0`); `unified and with the sides apart, ensureVisible and showOnScreen scroll a text into its slot` (4441; the together guard at 4495–4505 expects 236); the side-by-side extent test (≈4270–4315) stays green; `unified, focus on a gap row's Show past the body's edge…` (4410) shows the narrow-body pattern (`_ZoomedDiff(diff: _textFieldFile(), ignoring: _textFieldIgnoring(), width: 300)`, `inside()` via the `ClipRect` ancestor); `_ZoomedDiff` (5943; `scrollTogether` default true, `width` default 420); `text_field side by side after Show…` (2789) shows the after-Show expectations.

## Tasks & Acceptance

**Execution:**
- [x] `app/test/features/graph/inspector_diff_view_test.dart` -- witnesses first, each run red against the baseline: (W1) new: side by side in a 300 px body, together and apart, the whitespace gap row's Show starts past its clip; jumping the left (only) horizontal scroll to its end puts it inside its slot, the right side's offset unchanged when apart; a tap on it opens the gap (R5-a, R5-e); (W2) the "scrolled sideways by 100" test: side by side bands move by 100 too (`moved = 100` for both layouts; rename it "…move with the lines in both layouts…") (R5-b); (W3) new: sides together, a conflict header wider than any cell: no horizontal `SingleChildScrollView` is an ancestor of a line's text, and at `maxScrollExtent` the header's end meets its `ClipRect`'s right edge (R5-c); (W4) the reveal guard: drop "unified and with the sides apart" from its name, the together case expects offset 0 and the text inside its slot (R5-d).
- [x] `app/lib/src/features/graph/inspector_diff_hunk.dart` -- `_SideGapBand`: its text in `_TextSlot(pin: view.pin, left: true, child: text)` in place of the bare `Flexible` child (keep the `Flexible` around the slot, or `Expanded`, whichever keeps the band's look); reword `_SideGapBand`'s and `_SideBySideHunk`'s docs where they say what stays.
- [x] `app/lib/src/features/graph/diff_side_scrolls.dart` -- with `right == null` the one scroll view's extent counts the widest overflow of both sides (`_SideExtent.left` nullable, null = both); docs say the three uses: unified, the sides together (one view), the sides apart (one per half).
- [x] `app/lib/src/features/graph/inspector_diff_view.dart` -- drop `_overlay`, `pin`'s `overlay` parameter (widths always handed), the `SingleChildScrollView > _DiffWidthBox > DiffPinned` branch, `_DiffWidthBox` / `_RenderDiffWidthBox` and the `diff_pinned.dart` import; `_DiffScrollContent` always builds `DiffSideScrolls(right: right)`; `DiffPin.widths` non-nullable if no other caller needs null; docs (**Scrolling**, `_DiffScrollContent`, `widths`, `DiffPin.widths`) say what the code does; remove any import the change leaves unused.
- [x] `app/lib/src/features/graph/diff_pinned.dart` -- delete (no user left).
- [x] `app/lib/src/features/graph/diff_side_text_viewport.dart` -- docs only: the slot reports and reveals in every layout.

**Acceptance Criteria:**
- R5: WHILE the diff is side by side, a gap, fold or unchanged band's text and controls shall move with the left side's sideways scroll, as unified gap rows do, with the sides together and apart.
- R5: WHILE the sides scroll together, the content shall lie under one scroll view over the full width (`DiffSideScrolls`), and no `DiffPinned` or horizontal `SingleChildScrollView` shall wrap it.
- R5: WHEN `Scrollable.ensureVisible` or `showOnScreen` targets a text scrolled past in any layout, the system shall scroll just far enough that the text's start lies at or inside its slot's left edge.
- R5: every existing diff test passes, with only the assertions listed in Implementation Notes changed.

## Implementation Notes

- `_SideGapBand` keeps its `Flexible` and puts `_TextSlot(pin: view.pin, left: true, child: text)` inside it, so a short band text keeps its own width and the band looks as before.
- `DiffSideScrolls`: `_SideExtent.left` is nullable; with `right == null` it is null and the extent is `max(overflow(left: true), overflow(left: false))`.
- `DiffSideScrolls` also keys the left scroll view by its controller (`ObjectKey(left)`). Without it, switching the sides from apart to together kept the left `Scrollable`, and its new position absorbed the old one's pixels (Flutter's `ScrollPosition.absorb`), not `restartHorizontal`'s start offset. The existing test `together on moves the old side to the new side's offset, then both move; together off keeps both where they were` failed without the key (`Expected: <120> Actual: <0.0>`, line `expect(horizontalOf(tester).offset, 120)`) and passes with it. Before this story the together branch was a different widget, so the scroll view was new anyway.
- `DiffPin.widths` stays nullable: the catalogue (`app/widgetbook/folders/graph.dart`, `DiffPin(horizontal: null, …)`) builds a pin without scroll views or widths. Its doc now says null means nothing scrolls the lines.
- `_DiffBody._overlay`, `pin`'s `overlay` parameter, the `SingleChildScrollView > _DiffWidthBox > DiffPinned` branch, `_DiffWidthBox` / `_RenderDiffWidthBox`, the `diff_pinned.dart` import and `RenderProxyBox` in the `rendering.dart` import are gone. `diff_pinned.dart` is deleted (`git rm`).
- Assertions changed in existing tests, only where this story changes what they pin:
  - `scrolled sideways by 100, …` (renamed to `… move with the lines in both layouts, …`): the gap rows' places shift by 100 in both layouts (was `moved = unified ? 100 : 0`).
  - `ensureVisible and showOnScreen scroll a text into its slot` (renamed: "unified and with the sides apart" dropped): the together case expects offset 0 and the text inside its slot (was 236).
  - `a text or control scrolled out of view sideways stays in the semantics tree, hidden, in every layout; its showOnScreen scrolls it into view` (renamed: "unified and with the sides apart" dropped): the together case now also runs `reach()`. Both cells' 'short' nodes carry the same label, so it takes the last hidden one by its id; the one scroll moves both texts, and `together.offset` must be 0 afterwards.
- After review:
  - W1 now, with the sides apart, jumps the right scroll to its end first and checks that Show does not move (R5-e). Then it checks that the left jump leaves the right offset alone.
  - New test `side by side with the sides together, a mode note wider than the body adds nothing to the sideways extent` pins the mode row's extent change from Design Notes.
  - `ObjectKey(right)` removed: the right scroll view only exists with the sides apart, and every `restartHorizontal` adds or removes it.
  - `_SideGapBand`'s comment names the apart limit in the `shortcut:` form. The `DiffSideWidths` and `_SideBySideHunk` docs name the conflict header next to the bands. The `_DiffScrollContent` doc no longer says the vertical scroll sits inside the horizontal one, and the **Scrolling** paragraph is rewrapped.

## Plan Change Log

## Review Triage Log

### 2026-12-05 — Review pass
- verdicts: 21 findings — high 0, medium 0, low 18, false 2, maybe-false 1
- findings:
  - `low` `defer` (intent) Scope 1's motivating surface, the unbounded Undo Timeline panel, has no side-by-side band test; only the deferred running-app check reaches it — the code path is shared with W1's bounded host; deferred to Ralph with the running-app check.
  - `low` `patch` (intent) Of the recorded sides-together extent changes only the header is pinned (W3); the mode row's change (half its overflow → none) has no test — a test now pins extent 0 for a mode note wider than the body with short lines, seen red against the baseline lib code. The band's change is reached by W1.
  - `low` `patch` (intent) With the sides apart a band follows only the left half's scroll; a wheel over its right half does not move it, and nothing says so — the limit is the recorded design choice (Design Notes); `_SideGapBand`'s comment now names it in the project's shortcut form.
  - `low` `reject` (intent) A side-by-side band's Show reveal (focus, `ensureVisible`) is not tested — it is the same `_TextSlot` reveal that the unified focus test and the reveal guard pin in every layout; another test guards nothing seen to break.
  - `low` `reject` (intent) The header slot's reveal with the sides together is untested — same slot code as the cells', pinned by the reveal guard with the sides together.
  - `false` `reject` (intent) Selection or copy over side-by-side bands may change — a band is `_NoSelect` and its text `SelectionContainer.disabled`, before and after.
  - `false` `reject` (intent) `ObjectKey` on the scroll views is beyond scope — without the left key the existing test `together on moves the old side…` fails (recorded); it keeps today's behaviour under the new structure.
  - `low` `patch` (verification-gap) W1's `expect(right?.offset, rightBefore)` cannot fail — W1 now jumps the right controller with the sides apart and asserts Show does not move (R5-e).
  - `low` `patch` (verification-gap) The semantics test's name says showOnScreen reveals only unified and apart, now true with the sides together too — renamed ("…in every layout; its showOnScreen scrolls it into view"); the together case now runs through `reach()`, seen red against the baseline lib code.
  - `low` `defer` (verification-gap) The running-app check is not done — grouped with the first row.
  - `low` `patch` (blind) Same as the W1 row above: grouped, same patch.
  - `low` `reject` (blind) The side-by-side band has no right inset, so Show ends flush with the body's edge — `_GapText` and `_UnchangedText` carry 12 px of right padding inside the slot, so Show stops 12 px short of the edge; the band's look is unchanged.
  - `low` `patch` (blind) The `_DiffScrollContent` doc says the vertical scroll sits inside the horizontal one — reworded. Removing `verticalKey` is rejected: the key is harmless, and taking it out risks the vertical offset across a switch with no defect seen.
  - `low` `patch` (blind) `ObjectKey(right)` guards no case: the right scroll view exists only apart, and every restart adds or removes it — removed.
  - `low` `patch` (blind) The `DiffSideWidths` and `_SideBySideHunk` docs name only bands, not the conflict header, which also reports on and follows the left side — both docs name it.
  - `low` `patch` (blind) Same as the second intent row (apart band limit): grouped, comment added.
  - `low` `patch` (blind) The **Scrolling** paragraph leaves a short line — rewrapped.
  - `low` `patch` (blind) Band and mode row extent changes have no test — grouped with the mode-row test above.
  - `low` `defer` (blind) The manual check in the Undo Timeline panel is still open — grouped with the first row.
  - `low` `patch` (edge) Same as the apart band limit: a wheel over a band's right half moves the right side, not the band — the plan's recorded choice; grouped with the comment patch, no code change.
  - `maybe-false` `defer` (edge) Turning together off past the left side's overflow starts the left scroll beyond its extent — pre-existing start rule in `restartHorizontal`, unchanged; deferred with what would settle it.

## Design Notes

- **Which scroll a band follows.** A band spans both sides; it follows the left (or only) horizontal scroll, as unified's gap row does (`_TextSlot(left: true)`), and reports its overflow on the left side. With the sides apart a wheel over the right half does not move it; the left half's scroll and the bottom bar's left part do.
- **One extent with the sides together.** Both sides share one controller, so the single scroll view reaches as far as the widest overflow of either side: `max(overflow(left: true), overflow(left: false))`. Unified reports only on the left, so its extent is unchanged.
- **Changes of the sides-together extent** (to record against today, from `_DiffWidthBox`'s "half the row's overflow"): a cell's text — unchanged (its full overflow of its slot, as the side-by-side extent test pins); a conflict header — its full overflow of its slot (was half); a gap, fold or unchanged band — its full overflow of its slot (was half the band's overflow of the row); the mode row — not counted (was half), as in unified.
- **Deleting `DiffPinned`.** Its one user goes, so the file goes (an orphan of this change). `_DiffWidthBox` likewise.
- **A scroll view per controller.** `restartHorizontal` gives each mode switch new controllers with a start offset. Now that the sides together and apart share `DiffSideScrolls`, its left scroll view would survive a switch between them and carry its old pixels into the new controller. Keying the left scroll view by its controller makes a new one start at the controller's initial offset, as the separate together branch did before.

## Verification

**Commands:**
- `flutter test test/features/graph/inspector_diff_view_test.dart` (in `app/`) -- expected: each witness red before its change, all green after.
- `flutter test test/features/graph test/features/undo_timeline` (in `app/`) -- expected: all pass.
- `flutter test` (in `app/`) -- expected: all pass.
- `cargo make --allow-private test-dart-analyze` -- expected: 0 findings.
- `dart format --set-exit-if-changed lib test` (in `app/`) -- expected: no change.

**Manual checks (if no CLI):**
- In the running app (deferred to Ralph if no app can be started): the Undo Timeline's 400 px panel, side by side, scroll to a gap row's Show and tap it.

**Witnesses** (each run red against the baseline `9adaf70d`, green after the change):
- W1 `side by side in a narrow body, a gap row's Show scrolls with the left side into its slot and opens the gap, the sides together and apart` (new): `A RenderFlex overflowed by 309 pixels on the right.`, then `Bad state: No element` in `clip()` (no `ClipRect` around Show).
- W2 `scrolled sideways by 100, a gap row's text and Show all move with the lines in both layouts, …` (changed): side by side `Which: at location [0] is Rect:<Rect.fromLTRB(79.0, 206.0, 274.5, 228.0)> instead of` the place shifted by 100.
- W3 `side by side with the sides together, the lines lie under no horizontal scroll view, and at the end a conflict header wider than every cell meets its slot's right edge` (new): `Expected: a numeric value within <1> of <411.0> Actual: <963.5>` (the extent check); with the structure check first, `Expected: no matching candidates … Found 1 widget` (a horizontal `SingleChildScrollView` above the header).
- W4 `ensureVisible and showOnScreen scroll a text into its slot` (changed): `Expected: <0> Actual: <236.0>`.
- Regression guard: `together on moves the old side to the new side's offset, …` (existing, unchanged) failed after the structural change without the `ObjectKey` on the scroll views (`Expected: <120> Actual: <0.0>`), green with it.
- After review, run against the baseline lib files (the four changed lib files checked out at `HEAD` and `diff_pinned.dart` restored, then put back):
  - `side by side with the sides together, a mode note wider than the body adds nothing to the sideways extent` (new): `Expected: <0> Actual: <32.0>`.
  - The semantics test's together `reach()`: `Expected: Rect:<Rect.fromLTRB(177.0, 60.0, 291.0, 78.0)> Actual: Rect:<Rect.fromLTRB(1.0, 60.0, 291.0, 78.0)>` (the text not inside its slot).
  - W1's right-side check cannot be reached against the baseline, which fails earlier with the overflow. I checked it against a temporary mutation instead: the band on the right side's scroll (`_TextSlot(left: false)`) gave `Expected: Rect:<Rect.fromLTRB(542.0, 227.0, 596.0, 243.0)> Actual: Rect:<Rect.fromLTRB(194.0, 227.0, 248.0, 243.0)>`. The mutation was then reverted.

**Checks run:**
- `flutter test test/features/graph/inspector_diff_view_test.dart` (in `app/`): 168 passed.
- `flutter test test/features/graph test/features/undo_timeline`: 1594 passed, 3 skipped.
- `flutter test` (in `app/`): 3261 passed, 32 skipped.
- `flutter test test/features/graph/diff_side_text_viewport_test.dart`: 9 passed.
- `cargo make --allow-private test-dart-analyze`: 0 findings (one finding, `omit_obvious_local_variable_types` in W3, fixed first).
- `dart format --set-exit-if-changed lib test` (in `app/`): 0 changed.
- Manual check in the running app: not done (no app started in this run), deferred to Ralph.
- After review: `flutter test test/features/graph/inspector_diff_view_test.dart test/features/graph/diff_side_text_viewport_test.dart`: 178 passed. `cargo make --allow-private test-dart-analyze`: 0 findings. `dart format --set-exit-if-changed lib/src/features/graph test/features/graph/inspector_diff_view_test.dart`: 0 changed.
- Coordinator, final tree after the review patches: `flutter test` (in `app/`) -- 3262 passed, 32 skipped (as before), 0 failed; `dart format --set-exit-if-changed lib test` -- 0 changed; `cargo make --allow-private test-dart-analyze` -- 0 findings. No Rust, FFI, schema or other package changed: no cargo checks, codegen or parity oracle. Full gate not run (gate rule).

## Auto Run Result

Status: built

**Summary:**
- Side by side, a gap, fold or unchanged band puts its text (with Show, Hide or Show all) in the same text slot as unified gap rows, on the left side's scroll. In a narrow body its controls are reached by scrolling sideways, with the sides together and apart; before, the band overflowed (`RenderFlex overflowed by 309 pixels`) and Show was cut off.
- With the sides together, the content lies under `DiffSideScrolls` with one scroll view over the full width, like unified; `DiffPinned` (file deleted), `_DiffWidthBox` and the outer horizontal `SingleChildScrollView` are gone. The one view's extent is the widest overflow of either side.
- Changes of the sides-together extent against before: cells unchanged; a conflict header and a band count their full overflow of their slot (was half); the mode row adds nothing (was half).
- Every text slot now has `widths`, so `ensureVisible` and `showOnScreen` bring a text's start to its slot's left edge in every layout (together: offset 0, was 236).
- The left scroll view is keyed by its controller, so a switch between the sides apart and together starts it at `restartHorizontal`'s offset, as the separate together branch did.
- With the sides apart a band follows only the left half's scroll (recorded design choice, `shortcut:` comment in `_SideGapBand`).

**Files changed:**
- `app/lib/src/features/graph/inspector_diff_hunk.dart`: `_SideGapBand` text in `_TextSlot(left: true)`; docs.
- `app/lib/src/features/graph/diff_side_scrolls.dart`: one view's extent from both sides; left scroll view keyed by its controller; docs.
- `app/lib/src/features/graph/inspector_diff_view.dart`: always `DiffSideScrolls`; `_overlay`, `pin(overlay:)`, `_DiffWidthBox` and the outer pin removed; docs.
- `app/lib/src/features/graph/diff_pinned.dart`: deleted (no user left).
- `app/lib/src/features/graph/diff_side_text_viewport.dart`: docs.
- `app/test/features/graph/inspector_diff_view_test.dart`: witnesses W1, W3, the mode-row extent test (new); W2, W4 and the semantics test changed as listed in Implementation Notes.

**Review:** 21 findings: 18 low, 2 false, 1 maybe-false.
- Patched (all low): W1's right-side check made able to fail; the semantics test's together case through `reach()` and renamed; a mode-row extent test; the apart band limit named in a `shortcut:` comment; the conflict header named in two docs; the `_DiffScrollContent` doc and the **Scrolling** paragraph; `ObjectKey(right)` removed.
- Deferred: the running-app check in the Undo Timeline panel (low); turning together off past the left side's own overflow may start the left scroll beyond its extent (pre-existing start rule, low, unverified).
- Rejected: band Show reveal and the header reveal with the sides together not tested (same slot code, pinned by the reveal guard and the unified focus test); selection over bands (false: bands are `_NoSelect`); `ObjectKey` as out of scope (false: an existing test needs it); no right inset on the band (`_GapText` / `_UnchangedText` keep 12 px of right padding inside the slot); removing `verticalKey` (harmless key, removal risks the vertical offset with no defect seen).

**Follow-up review recommended:** false. Patched: high 0, medium 0, low 8 entries.

**Verification:** see Witnesses and Checks run. The final tree passes `flutter test` in `app/` (3262 passed, 32 skipped), the analyze step (0 findings) and the format check. Full gate not run (gate rule).

**Residual risks:**
- Not checked in the running app (deferred to Ralph): the unbounded Undo Timeline body side by side with a gap row has no widget test.
- With the sides apart a wheel over a band's right half does not move the band (recorded choice).
- The together-to-apart start offset question (deferred, unverified).
