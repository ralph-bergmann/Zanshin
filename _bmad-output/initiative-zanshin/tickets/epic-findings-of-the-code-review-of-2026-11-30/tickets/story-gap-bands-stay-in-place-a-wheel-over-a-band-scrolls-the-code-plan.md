---
title: 'Gap bands stay in place; a wheel over a band scrolls the code under it'
type: bugfix
ticket: '44'
created: '2026-12-05'
status: built
baseline_revision: 'cdffdb87f9dcf94e3c510aade942b74320a70259'
route: full
route_source: auto
risk: low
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
      Check for Ralph after the loop: in the running app, Undo Timeline panel at its narrowest, side by side, sides
      apart: hover the code, "Show all" is visible without scrolling and its label ends in an ellipsis; a wheel over
      the band scrolls the code, not the band.
    evidence: |-
      The ticket's running-app witness. This unattended run starts no app. The widget tests run at 300 px in the test
      font (square glyphs overflow at 216 px), in the bounded inspector host; the unbounded Undo Timeline host shares
      the band widgets. Nothing measured the app font at 216 px.
    severity: low
    resolved: >-
      2026-12-05 — record: checked by the story loop in the running debug app (TWMS, Undo Timeline, first entry,
      pipeline-vars.yaml, panel at its narrowest, band 216 px, sides apart): "46 unch…" ends in an ellipsis and
      "Show all" lies inside the band without scrolling, a hit test reaches it; a wheel over "Show all" scrolled the
      right side 0→60, over the left half the left side 0→40, the band stayed at x 260 both times.
---

<intent-contract>

## Intent

**Traces:** R5

**Problem:** Since Story 14.43 every gap row (unchanged lines, whitespace-only lines with Show, a folded part) puts its text and buttons in a text slot (`_TextSlot`), so they scroll sideways with the code. Side by side with the sides apart a band spans both halves but follows only the left half: a wheel over its right half scrolls the right side and the band stays, and in a narrow body (Undo Timeline at its narrowest) "Show all" or Show sits past the edge until the user scrolls. A band is a control, not code.

**Approach:** Gap rows leave the text slot in both layouts and stay in place; the band's own Row lays out its text so the label (`Text`) is `Flexible` with an ellipsis and the arrows and Show / Hide / Show all keep their full size. A wheel over a band already reaches the scroll view under the pointer (`DiffSideScrolls` hit-tests every child), so once the band stops following the left side, scope 3 holds; witnesses pin it. `_SlotReveal` (focus reveal inside a slot) served only band controls and goes, with the `shortcut:` comment.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

Also always: code lines, the conflict header, numbers, selection, copy and the pointer scroll and behave as Stories 14.40–14.43 left them. A band looks as before when it fits (same paddings, spacing, pill, arrow column). VoiceOver reads a cut band text in full. Existing tests stay green; an assertion changes only where this story reverses what it pins — list each in Implementation Notes.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Also never: how code lines scroll (14.40–14.43); what a drag selects or a copy holds; new scroll or pointer-signal routing code (the existing hit test already routes a wheel by position); publishing to claude.ai.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R5-a | Narrow band, Show all | `gapView` 216 px wide, a 96-line unchanged gap with ↓ / ↑ and Show all; unified, side by side together and apart | arrows and Show all lie fully inside the body with no scroll; "96 unchanged lines" is cut (paragraph narrower than its intrinsic width, `TextOverflow.ellipsis`); its semantics label is the full text; a tap on Show all opens the gap | No `RenderFlex overflowed` |
| R5-b | Narrow band, whitespace Show | `_ZoomedDiff` 300 px, `_textFieldFile` / `_textFieldIgnoring`; unified, side by side together and apart | Show lies inside the body with no scroll; a tap opens the gap | No error expected |
| R5-c | Band after a sideways scroll | the "scrolled sideways by 100" fixture, unified and side by side | gap rows' text and Show all keep their place; the header's text still moves by 100 | No error expected |
| R5-d | Wheel over a band, sides apart | same long-context fixture, sides apart; wheel at 75 % then 25 % of the body's width, on a band's row | right half: right offset > 0, left offset 0; left half: left offset > 0, right unchanged; the band's text and Show all stay put both times | No error expected |

</intent-contract>

## Code Map

- `app/lib/src/features/graph/inspector_diff_hunk.dart`:
  - `_GapText` (544) and `_UnchangedText` (738): `Padding(left 18, right 12) > Row(mainAxisSize.min, spacing 10)[Text(softWrap false), _OnDemand(button)]`. Wrap the label `Text` in `Flexible` and give it `overflow: TextOverflow.ellipsis` (keep `softWrap: false`, key, style). The button keeps its own width.
  - `_UnifiedGapRow` (1071–1146): the band `Container(padding left gapNumbersWidth, right 10, alignment centerLeft)` has `child: _TextSlot(pin: pin, left: true, child: text)` and a comment on scrolling; make it `child: text`, drop the comment, fix the class doc ("the [text] scrolls sideways in its slot").
  - `_SideBySideHunk` doc (1148–1151): says a band's text moves with the left side; keep only the conflict header there.
  - `_SideGapBand` (1506–1537): `Flexible(child: _TextSlot(...))` with the "scroll still reaches their end" comment and the `shortcut:` comment; make it `Flexible(child: text)`, drop both comments, fix the doc ("which scrolls in its slot with the left side").
  - `_TextSlot` (1422–1445) wraps the viewport in `Focus(canRequestFocus: false, skipTraversal, includeSemantics: false, onFocusChange: _SlotReveal(...).focusChanged)`; `_SlotReveal` (1447–1473). Line texts hold no focusable control, so both serve only band buttons: remove the `Focus` wrapper and `_SlotReveal`; `_TextSlot` becomes `ClipRect > DiffSideTextViewport`. Then drop `clampDouble` from the `foundation.dart` show list if unused (`math` stays: lines 99, 429).
- `app/lib/src/features/graph/inspector_diff_view.dart` -- class doc **Scrolling** (51–58): "side by side a gap or unchanged band's text follows the left side" -> gap rows stay in place in every layout; a conflict header's text follows the left side.
- `app/lib/src/features/graph/diff_side_scrolls.dart` -- `DiffSideWidths` doc (77–79): "side by side a band or conflict header spanning both sides is too" -> conflict header only. No code change.
- `app/lib/src/features/graph/diff_side_text_viewport.dart` -- class doc (11–16): "a text or control wholly out of view is hidden" -> a text. No code change.
- `app/test/features/graph/inspector_diff_view_test.dart`:
  - group `Story 10.43: unchanged gap rows` (905): `gapView` (907; fixed `SizedBox(width: 520)`, no `scrollTogether`) and `lines()` (929). Add `double width = 520` and `bool scrollTogether = true` parameters to `gapView`, passed to the `SizedBox` and `InspectorDiffView.scrollTogether`.
  - test at 1027 `scrolled sideways by 100, a gap row's text and Show all move with the lines in both layouts, …`: its `gaps` `FileDiff` (1030–1057; 7 context lines of 200 x's, a conflict header, a second hunk, `leftLineCount: 120`) -- hoist it into a group-level helper (like `twoEnds()`), reuse in the wheel witness.
  - test at 4462 `unified, focus on a gap row's Show past the body's edge scrolls it into its slot` -- its premise is gone (Show no longer past the edge); delete it, R5-b replaces it.
  - test at 4493 `side by side in a narrow body, a gap row's Show scrolls with the left side into its slot…` -- rewrite as R5-b.
  - test at 4610 `a text or control scrolled out of view sideways stays in the semantics tree…`: its first part (4629–4642) reaches the unified gap row's Show out of view; drop that part and "or control" from the name.
  - `_ZoomedDiff` (6099; `width` default 420, `scrollTogether` default true, no `readLines`). Wheel helper pattern: `scrollAt` (5236) in group `Scroll sides together off` — `TestPointer(n, PointerDeviceKind.mouse)`, `hover(over)`, `scroll(Offset(30, 0))`. Show all tap pattern: test at 1141 (`tester.tap(...).first; pumpAndSettle; find.text('u1')`).

## Tasks & Acceptance

**Execution:**
- [x] `app/test/features/graph/inspector_diff_view_test.dart` -- witnesses first, each run red against the baseline lib code: (W1) new, R5-a, in group 10.43 with `gapView(width: 216, …)`; (W2) the 4493 test rewritten as R5-b in unified and side by side, together and apart (replaces 4462, deleted); (W3) the 1027 test: places unchanged after the 100 scroll in both layouts (`places()` equals `before`), renamed "…keep their place in both layouts…" (R5-c); (W4) new, R5-d, in group 10.43 with `gapView(scrollTogether: false)` and a mouse wheel on the 96-line band's row. Also drop the semantics test's gap-row part (4629–4642) and "or control" from its name.
- [x] `app/lib/src/features/graph/inspector_diff_hunk.dart` -- `_GapText` / `_UnchangedText` label `Flexible` + ellipsis; `_UnifiedGapRow` and `_SideGapBand` hold `text` directly, no `_TextSlot`; remove `_SlotReveal` and the `Focus` in `_TextSlot`; remove the `shortcut:` and scroll comments; update the four docs named in the Code Map; drop imports left unused.
- [x] `app/lib/src/features/graph/inspector_diff_view.dart`, `diff_side_scrolls.dart`, `diff_side_text_viewport.dart` -- docs only, as in the Code Map.

**Acceptance Criteria:**
- R5: WHILE the diff scrolls sideways in any layout, with the sides together or apart, every gap row's text and controls shall keep their place.
- R5: WHILE a band is narrower than its content, its arrows and its Show, Hide or Show all button shall lie fully inside the band and answer a tap, and its text shall end in an ellipsis, with its full text in the semantics tree.
- R5: WHEN a wheel or trackpad scrolls sideways over a band with the sides apart, the system shall scroll only the half under the pointer; otherwise the one horizontal scroll.
- R5: every existing diff and Undo Timeline test passes, with only the assertions listed in Implementation Notes changed.

## Implementation Notes

- Gap rows hold their text directly: `_UnifiedGapRow` puts `text` in the band's `Container`, `_SideGapBand` in `Flexible(child: text)`. `_GapText` and `_UnchangedText` wrap their label in `Flexible` with `overflow: TextOverflow.ellipsis` (key, `softWrap: false` and style kept). `_TextSlot` is `ClipRect > DiffSideTextViewport`; `_SlotReveal`, its `Focus` hook, the `shortcut:` and scroll comments and `clampDouble` are gone. Docs updated in `inspector_diff_hunk.dart` (`_UnifiedGapRow`, `_SideBySideHunk`, `_SideGapBand`), `inspector_diff_view.dart` (**Scrolling**), `diff_side_scrolls.dart` (`DiffSideWidths`) and `diff_side_text_viewport.dart` (class doc; also the `describeSemanticsClip` comment's "or control" and the `_reveal` doc's pointer to `_SlotReveal`, which this change left dangling).
- Assertions this story reverses: the 1027 test (now "…keep their place in both layouts…") expects `places()` equal to `before` instead of shifted by −100; the unified focus test (`unified, focus on a gap row's Show past the body's edge scrolls it into its slot`) is deleted; the side-by-side narrow-body test is rewritten as R5-b (Show inside the body without a scroll, the right side's scroll no longer checked against Show); the semantics test lost its unified gap-row Show part and "or control" from its name. Its unused `InspectorFlatButton` import went with the deleted test.
- `gapView` gained `width` and `scrollTogether`, and now wraps its `SizedBox` in `Align(topLeft)`: `shellHost`'s `Overlay` sizes its child tightly to the 800 px window, so the old `SizedBox(width: 520)` never took effect. Every existing test in the group stays green at the real 520 px.
- The 1027 fixture is hoisted into the group helper `longGaps()` with the `conflictHeader` constant; the R5-d witness reuses it.
- After review: the R5-b test also pins `_GapText`'s cut text (`inspector-gap-text` paragraph narrower than its intrinsic width, `overflow == TextOverflow.ellipsis`); a sibling of the R5-d witness covers the "otherwise the one scroll" half of scope 3 (unified and side by side together); a new test pins the Design Notes' extent: at 300 px with every code line fitting and the 96-line band's text cut, `maxScrollExtent` is 0 in unified, side by side together and apart (both sides). The band adding to the extent before was 14.43's behaviour, which this story reverses.

## Plan Change Log

- R5-a runs at 300 px, not 216 px: the test font draws every glyph as an 11.5 px square, so "Show all" alone is 106 px and at 216 px the unified band leaves 90 px for the label, its paddings and the button (a `RenderFlex overflowed by 26 pixels`). 300 px in the test font is about the Undo Timeline's 216 px in the app's font; the label is still cut (paragraph narrower than its 207 px intrinsic width) and the witness is still red against the baseline.
- R5-b reads the opened gap by the new side's line `'        focusNode: focusNode,'` (unified's only line, side by side the right cell); the old test's left-cell text does not exist in unified.

## Review Triage Log

### 2026-12-05 — Review pass
- verdicts: 27 findings — high 0, medium 0, low 23, false 4, maybe-false 0
- findings:
  - `low` `reject` (intent) The narrow tests check controls against the body, not the band — in `gapView` (no picks, no gutter) a band spans the body's full width in both layouts, so the body's horizontal bounds are the band's; the band's own rect adds no check.
  - `low` `defer` (intent) The narrow witness runs at 300 px, not the Undo Timeline's 216 px — the test font's square glyphs overflow 216 (Plan Change Log); the real width is the running-app check, deferred to Ralph.
  - `low` `defer` (intent) The tests use the bounded inspector host, not the Undo Timeline's unbounded one — same band widgets in both hosts; grouped with the running-app check.
  - `false` `reject` (intent) Only ↓ is checked, "the arrows" is plural — the 96-line band is the bottom gap, which has ↓ and Show all only (no ↑ on the bottom gap, `_GapArrows`).
  - `low` `reject` (intent) Fold and whitespace rows are not asserted to stay after a sideways scroll — they render through the same `_UnifiedGapRow` / `_SideGapBand`, which hold no text slot at all now; nothing in them can follow a scroll.
  - `false` `reject` (intent) The sides apart are not covered after a scroll — W4 scrolls each half with the sides apart and asserts the band stays.
  - `low` `patch` (intent) The "otherwise the one scroll" half of scope 3 has no pointer test — W5 added: a wheel over the band in unified and side by side together moves the one scroll, the band stays (red on the baseline: "unified: the band stays").
  - `false` `reject` (intent) The semantics label check is not a VoiceOver check — VoiceOver reads Flutter's semantics tree; `find.bySemanticsLabel` reads that tree.
  - `low` `defer` (intent) The running-app witness is not done — this unattended run starts no app; deferred to Ralph.
  - `false` `reject` (intent) Removing `_SlotReveal` reaches beyond bands — no other slot content holds a focusable control (conflict header and line texts are text only), so it served only band buttons; scope 4 asks to remove that code.
  - `low` `patch` (verification-gap) `_GapText`'s ellipsis is not pinned by any test — the whitespace narrow test (W2) now checks the gap text is cut and its overflow is `TextOverflow.ellipsis`; red with the ellipsis removed.
  - `low` `reject` (edge) Unified band narrower than its fixed controls overflows — the narrowest host (Undo Timeline, band about 216 px) leaves room for the arrow column, paddings and Show all with a cut label (the ticket saw Show all at x 206 in it); a fallback would add a branch for widths no host has. Grouped with the next four.
  - `low` `reject` (edge) Side-by-side band narrower than its controls overflows — same group and reason.
  - `low` `reject` (edge) Many-digit numbers or gutters shrink the room below the buttons — the Undo Timeline shows no picks (no gutter); same group and reason.
  - `low` `reject` (edge) The scrolling fallback for unreachable controls is gone — removing it is the intent (scope 1); same group.
  - `low` `reject` (edge) The AC holds only down to the controls' fixed width — same group and reason.
  - `low` `defer` (edge) The real 216 px width is never run — grouped with the running-app check.
  - `low` `reject` (edge) Controls checked against the body, not the band — same as the first intent row.
  - `low` `reject` (blind) The trackpad case has no witness over a band — the band adds no pointer handling; per-half trackpad routing is pinned by the existing `a wheel, Shift + wheel or trackpad pan over one half…` test, through the same scroll views.
  - `low` `patch` (blind) The sides-together wheel has no witness — grouped with W5 above.
  - `low` `patch` (blind) The rewritten whitespace test no longer proves its band is narrow — grouped with the verification-gap patch (the cut-text check).
  - `low` `patch` (blind) The extent change in Design Notes has no test — W6 added: at 300 px with every code line fitting, `maxScrollExtent` is 0 in every layout (baseline: 149).
  - `low` `defer` (blind) The 300 ≈ 216 claim is not backed up — grouped with the running-app check.
  - `low` `reject` (blind) A hidden button still takes its width, so the label is cut for an invisible control — `_OnDemand` keeps the row's layout fixed by design so nothing shifts when the pointer enters the code pane, where the button shows.
  - `low` `reject` (blind) Mouse users cannot read a cut label — not asked for; a tooltip adds surface, and the count leads the label so it stays visible.
  - `low` `reject` (blind) Hide and the fold's Show are not tested narrow — same `_GapText` `Flexible` label and button code as the whitespace Show W2 covers.
  - `low` `reject` (blind) `longGaps()` nearly copies `gapped()` — the fixture existed inline in the 1027 test before this change; it was hoisted, not added.

## Design Notes

- **Extent.** A band no longer reports to `DiffSideWidths`, so it adds nothing to the sideways extent in any layout (14.43 counted its full overflow of its slot). Only code lines and the conflict header count.
- **No pointer routing code.** `_RenderDiffSideScrolls.hitTestChildren` already puts every scroll view under a point in the hit test, and with the sides apart each half's scroll view covers its half; a band stopped from following a scroll is all scope 3 needs.
- **`_SlotReveal` goes.** It scrolled a slot so a focused control inside it shows; after this change no slot holds a focusable control. The viewport's own reveal (`ensureVisible`, `showOnScreen`, VoiceOver) stays for line texts.

## Verification

**Commands:**
- `flutter test test/features/graph/inspector_diff_view_test.dart` (in `app/`) -- expected: each witness red against the baseline lib code, all green after.
- `flutter test test/features/graph test/features/undo_timeline` (in `app/`) -- expected: all pass.
- `flutter test` (in `app/`) -- expected: all pass.
- `cargo make --allow-private test-dart-analyze` -- expected: 0 findings.
- `dart format --set-exit-if-changed lib test` (in `app/`) -- expected: no change.

**Manual checks (if no CLI):**
- In the running app (deferred to Ralph if no app can be started): Undo Timeline panel at its narrowest, side by side, sides apart: hover the code, "Show all" is visible without scrolling; a wheel over the band scrolls the code, not the band.

**Witnesses** (each run red against the baseline lib code with the final test file, `git stash push -- app/lib`, then green with the change):
- W1 `Story 10.43: unchanged gap rows in a band narrower than its content, ↓ and Show all lie inside the body and Show all opens the gap; the text ends in an ellipsis and keeps its full text for VoiceOver (every layout, the sides together and apart)` -- red: `Expected: Rect:<Rect.fromLTRB(1.0, 38.0, 299.0, 599.0)>`, "DiffLayoutSetting.unified, together: true: Show all lies inside the body".
- W2 `in a narrow body, a whitespace gap row's Show lies inside the body and opens the gap, in every layout, the sides together and apart` -- red: `Expected: Rect:<Rect.fromLTRB(1.0, 38.0, 299.0, 299.0)>`, "DiffLayoutSetting.unified, together: true: Show lies inside the body".
- W3 `scrolled sideways by 100, a gap row's text and Show all keep their place in both layouts, and a conflict header's text moves inside its padding (both layouts)` -- red: "DiffLayoutSetting.unified: gap rows stay", the text's rect at location [0] moved by −100.
- W4 `sides apart, a wheel over a band's right half scrolls only the right side, over its left half only the left side; the band's text and Show all stay` -- red: "left half: the band stays" (text from `LTRB(79, 394, 286, 416)` to `LTRB(49, 394, 256, 416)`).
- W2 again, with `overflow: TextOverflow.ellipsis` taken out of `_GapText` for one run (then put back) -- red: `Expected: TextOverflow:<TextOverflow.ellipsis>  Actual: <null>`, "DiffLayoutSetting.unified, together: true: with an ellipsis".
- W5 `unified and side by side with the sides together, a wheel over a band scrolls the one horizontal scroll; the band's text and Show all stay` -- red on the baseline lib: "DiffLayoutSetting.unified: the band stays" (text from `LTRB(103, 394, 310, 416)` to `LTRB(73, 394, 280, 416)`); the scroll-moves assertion passed.
- W6 `a band wider than a narrow body adds nothing to the sideways extent (every layout, the sides together and apart)` -- red on the baseline lib: `Expected: <0>  Actual: <149.0>`, "DiffLayoutSetting.unified, together: true: nothing to scroll".

**Checks run:**
- `flutter test test/features/graph/inspector_diff_view_test.dart` (in `app/`) -- 4 witnesses red on the baseline lib, 171 passed after.
- `flutter test test/features/graph test/features/undo_timeline` (in `app/`) -- 1597 passed, 3 skipped (pre-existing skips).
- `flutter test` (in `app/`) -- 3264 passed, 32 skipped (pre-existing skips).
- `cargo make --allow-private test-dart-analyze` -- 0 findings.
- `dart format --set-exit-if-changed lib test` (in `app/`) -- 0 changed.
- After review: `flutter test test/features/graph/inspector_diff_view_test.dart` -- W5 and W6 red on the baseline lib (`git stash push -- app/lib`), W2 red without `_GapText`'s ellipsis, 173 passed with the change; `dart format --set-exit-if-changed` on the touched files -- 0 changed; `dart analyze` on the test file -- no issues.
- A `tap()` "missed" warning in `a re-read in flight after a new lines revision: inert controls` is printed at the baseline too (checked with `git stash push -- app`); not from this change.
- Manual check in the running app: not done (runs here must be synchronous, so no app could be started); deferred to Ralph.
- Coordinator, final tree after the review patches: `flutter test` (in `app/`) -- 3266 passed, 32 skipped, 0 failed; `flutter test test/features/graph/inspector_diff_view_test.dart` -- 173 passed; `dart format --set-exit-if-changed lib test` -- 0 changed; `cargo make --allow-private test-dart-analyze` -- 0 findings. No Rust, FFI, schema or other package changed: no cargo checks, codegen or parity oracle. Full gate not run (gate rule).

## Auto Run Result

Status: built

**Summary:**
- Gap rows (unchanged lines, whitespace-only lines with Show or Hide, a folded part) no longer sit in a text slot. They stay in place when the code scrolls sideways, in unified and side by side, with the sides together and apart. This reverses scope 1 of 14.43.
- In a band narrower than its content, the label ("96 unchanged lines" and the like) is `Flexible` and ends in an ellipsis; the arrows and Show / Hide / Show all keep their full width and answer a tap. The semantics label keeps the full text.
- A wheel over a band scrolls the code under the pointer: with the sides apart the half under it, otherwise the one scroll. No routing code was needed; the existing scroll views over the rows already take it.
- A band adds nothing to the sideways extent any more (14.43 counted its overflow).
- `_SlotReveal`, the `Focus` hook in `_TextSlot` and the `shortcut:` comment are removed: no slot holds a focusable control now.

**Files changed:**
- `app/lib/src/features/graph/inspector_diff_hunk.dart`: bands hold their text directly; gap labels `Flexible` with an ellipsis; `_SlotReveal` and the slot's `Focus` hook removed; docs.
- `app/lib/src/features/graph/inspector_diff_view.dart`, `diff_side_scrolls.dart`, `diff_side_text_viewport.dart`: docs only.
- `app/test/features/graph/inspector_diff_view_test.dart`: witnesses W1–W6; `gapView` takes `width` and `scrollTogether` and now really is as wide as asked; `longGaps()` hoisted; the unified focus-reveal test and the semantics test's gap-row part removed (reversed behaviour).

**Review:** 27 findings: 23 low, 4 false.
- Patched (low): the whitespace narrow test pins the gap text's ellipsis and that it is cut; W5, a wheel over a band with the sides together or unified; W6, a band adds nothing to the extent.
- Deferred (low): the running-app check in the Undo Timeline at its narrowest (real 216 px width in the app font, unbounded host).
- Rejected: overflow below the controls' fixed width (no host is that narrow; a fallback adds a branch, and the old scroll fallback is what the intent removes); body vs band bounds (the band spans the body in the test host); fold and whitespace rows after a scroll, Hide and fold Show narrow (same widgets); trackpad over a band (no band pointer handling, per-half trackpad routing already pinned); hidden button keeps its width (`_OnDemand` keeps the row fixed by design); no tooltip for a cut label (not asked); `longGaps()` (an existing fixture, hoisted). False: only ↓ checked (the bottom gap has no ↑), apart after scroll (W4), VoiceOver reads the semantics tree, `_SlotReveal` served only band buttons.

**Follow-up review recommended:** false. Patched: high 0, medium 0, low 3 entries.

**Verification:** see Witnesses and Checks run. Every witness was seen red against the baseline lib code (W2's ellipsis check with the ellipsis removed) and green after. Final tree: `flutter test` in `app/` 3266 passed, 32 skipped; analyze 0 findings; format clean. Full gate not run (gate rule).

**Residual risks:**
- Not checked in the running app (deferred to Ralph): the Undo Timeline at its narrowest in the app font.
- A band narrower than its arrows plus button overflows; no current host is that narrow.
