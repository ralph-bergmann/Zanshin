---
title: 'Story 13.7 — Smaller functions in `zanshin_ui` [UI]'
type: 'refactor'
created: '2026-11-30'
status: 'done'
baseline_revision: 'fc428bc9d5c23c473b7f9b485c5d7f4d6f0c65d3'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-13-context.md'
  - '{project-root}/_bmad-output/project-context.md'
warnings: ['oversized']
deferred:
  - summary: >-
      Question for Ralph: the 13 token-table functions keep their 18 size-rule findings, because the only shrink that
      keeps the ThemeExtension API (tokens split into sub-objects) changes every call site.
    evidence: |-
      One line per token: ZsColors constructor, hashCode, copyWith, lerp, toCss, == (158 colours); ZsMetrics
      constructor, hashCode, copyWith, toCss, == (80 metrics); GraphTheme copyWith, == (34 values). The epic routes a
      token table that cannot shrink without losing its overview to Ralph with a proposal. Proposal: a function-level
      `// ignore: extra_lints/avoid_long_functions, extra_lints/avoid_high_cyclomatic_complexity` with the reason
      "token table: one line per token" on each of the 13. Alternative: ==, hashCode and toCss share one private
      (name, value) entry list, which still leaves the list, the constructor, copyWith and lerp over 50 lines.
    location: >-
      packages/zanshin_ui/lib/src/design/{zs_colors,zs_metrics,graph_theme}.dart
    severity: medium
    resolved: >-
      2026-11-30 — fixed (Ralph decided the proposal, commit 62b4f2b3): each of the 13 functions has a
      function-level ignore of its size rules with the reason "token table: one line per token".
  - summary: >-
      No test lets the menu panel's aim-grace timer fire, so a regression in the hover handoff after
      `--delay-submenu-out` would ship.
    evidence: |-
      `_enterAfterAim` (an inline closure before this story, extracted verbatim) runs after 300 ms while the pointer
      rests on a row it crossed in the safe triangle; the triangle tests in `zs_menu_anchor_test.dart` (:416-473) wait
      200 ms, leave the triangle or enter the submenu first. Pre-existing gap.
    location: >-
      packages/zanshin_ui/lib/src/controls/zs_menu_panel.dart (_enterAfterAim)
    severity: low
    resolved: >-
      2026-11-30 — fixed (spec-13-7-closing-aim-grace-timer-test, commit cf2aa214): two tests in
      zs_menu_anchor_test.dart rest on Commit inside the safe triangle for delaySubmenuOut and let the timer fire.
---

<intent-contract>

## Intent

**Problem:** `cargo make --allow-private test-ui-analyze` (2026-11-30, at `fc428bc9`) reports 105 findings in `packages/zanshin_ui`, all of the three size rules (`avoid_long_functions` max 50 lines, `avoid_high_cognitive_complexity` max 15, `avoid_high_cyclomatic_complexity` max 20). 18 of them sit on 13 token-table functions of the three `ThemeExtension` classes (one line per token); the other 87 sit on widget `build`s, look functions, key handlers, painters, `ZsColors.resolve`, `ZsAppTheme.build` and 8 test helpers.

**Approach:** Shrink every reported function except the 13 token-table functions, as the epic's house rule says: in a widget extract private widgets, not methods; elsewhere extract private functions or methods named for what they do. The token tables stay as they are and go to Ralph as a question with a proposal (the epic: "A token table that cannot shrink without losing its overview is a question for Ralph, with a proposal").

## Boundaries & Constraints

**Always:**
- No change of behaviour: same pixels, keys, semantics identifiers and labels, cursors, focus order, keyboard handling, animation durations and curves, and the same public API (every public class, constructor, field, typedef, function and the barrel `lib/zanshin_ui.dart` unchanged). Existing tests change only where a test-helper function itself is split; test counts stay at the baseline (`zanshin_ui` 525, `app` 2960, both run at `fc428bc9`).
- A closure or local function counts toward the function around it (lints README), so an extracted piece is a private widget class, a private top-level function or a private (static) method — never a nested closure. A `builder:` closure body that is too long becomes a private widget the closure returns.
- Extracted widgets are private (`prefer_single_widget_per_file`: at most one public widget per file) and are `StatelessWidget`s unless they need state the parent already keeps; never move a `State`'s controllers, focus nodes or listeners into a new `State`. A helper that returns a widget is a widget (`avoid_returning_widgets`).
- Place new members where `member_ordering` wants them; give a function type used as a parameter the typedef convention of project-context.md (a one-site callback keeps Flutter's generic typedef).
- `dart format` the touched files.
- The 13 token-table functions stay byte-identical: `zs_colors.dart` — the `ZsColors` constructor, `hashCode`, `copyWith`, `lerp`, `toCss`, `==`; `zs_metrics.dart` — the `ZsMetrics` constructor, `hashCode`, `copyWith`, `toCss`, `==`; `graph_theme.dart` — `copyWith`, `==`. Their 18 findings remain and are recorded as the question for Ralph.

**Never:** Add an `// ignore:`, `ignore_for_file`, `exclude` or `ignored-names` entry. Change a token value, the token-table functions, a control's look, a test expectation, or files outside `packages/zanshin_ui` (the app, the catalogue and the lints included). Touch a function that has no finding, beyond what an extraction from a reported function needs. Lower a finding by deleting a test, an assert or a check.

</intent-contract>

## Code Map

Findings list: `cargo make --allow-private test-ui-analyze` (prints `file:line:col - '<name>' has … - <rule>`, then `dart analyze: N findings.`). Rule definitions: `../lints/README.md` (a `switch` adds 1 per `case`; `&&`, `||`, `??`, `?.`, `?:` add 1 each; nesting raises cognitive complexity). All paths below are under `packages/zanshin_ui/`.

**`lib/src/controls/` (40 functions)** — `zs_badge.dart:214` build; `zs_button.dart:230` `_buttonLook` (a `switch` over `ZsButtonVariant`; split per variant), `:284` `_ButtonFace.build` (the `ZsLerpBuilder` builder: extract the content row/square/menu-icon variants and the large-primary glass as private widgets); `zs_chip.dart:93` build, `:217` `_chipLook`; `zs_confirm_dialog.dart:114`; `zs_control_core.dart:430`; `zs_disclosure.dart:69`; `zs_drag_ghost.dart:133`; `zs_field_list_row.dart:204`; `zs_hover_press_builder.dart:47`; `zs_icon_button.dart:88`; `zs_link.dart:56`; `zs_menu_panel.dart:438` `_enter`, `:514` `_handleKey` (split per key group into private methods; keep the order of checks and the returned `KeyEventResult`), `:594` build, `:849` build (156 lines, cyclomatic 49); `zs_option_link.dart:55`; `zs_radio_group.dart:112`; `zs_resize_edge.dart:423`; `zs_scroll_area.dart:352`; `zs_search_field.dart:132`; `zs_segmented.dart:162` build, `:251` `handleKey`, `:322` build; `zs_select.dart:418`, `:485`, `:565`; `zs_skeleton.dart:97`; `zs_slider.dart:140` build, `:368` `paint`; `zs_split_button.dart:109`, `:209` (a `part` of `zs_button.dart`: private names are shared with the library); `zs_split_divider.dart:270`; `zs_text_field.dart:151` `buildTextSpan`, `:202` `zsFieldKeys`, `:295` `zsTextContextMenu`, `:590` build; `zs_toast.dart:142`; `zs_tooltip_bubble.dart:59`. Unnamed line numbers are `build`.

**`lib/src/design/` (2 functions to shrink)** — `zs_colors.dart:180` `ZsColors.resolve` (108 lines: split the cascade steps — family, reduce transparency, increased contrast, inactive, inactive × contrast — into private static functions applied in the same order); `zs_app_theme.dart:28` `build`. Token tables (do not touch): see Always.

**`lib/src/materials/` (4)** — `zs_sheet.dart:151` build; `zs_surface.dart:116` build, `:489` `paint`; `zs_window_scaffold.dart:141` build. **`lib/src/icons/` (1)** — `zs_nami_mark.dart:184` `paint`.

Painters (`paint` methods): extract private methods taking `Canvas`/`Size`/what they need; keep the order of every draw call and every `Paint` setting.

**`test/` (8)** — `assets/shippori_subset_test.dart:19` `_mappedCodePoints`; `design/css_token_reader.dart` `:171` `resolveRaw`, `:231` `mediaDrift`, `:274` `parseCssValue`, `:387` `_parseFile`, `:451` `_parseCompound`, `:507` `_evaluateCalc`; `design/ds_parity_test.dart:321` `_lintSvg`. A test's top-level `main` is exempt.

**Pixel oracle (scratchpad, not committed).** `/private/tmp/claude-502/-Users-ralph-bergmann-development-projects-privat-Zanshin/067e42ba-d84c-401d-8ad6-4644336869bc/scratchpad/s137/zz_identity_oracle_test.dart` renders every catalogue use case (157 paths) in paper, night and all-flags (green accent, contrast, reduce motion, reduce transparency, inactive) at 1440×900 and compares with `goldens/` beside it, rendered at `fc428bc9` (471 images, deterministic over two runs). To run: copy it to `app/test/widgetbook/`, run `cargo make --allow-private test-flutter test/widgetbook/zz_identity_oracle_test.dart` from the repo root, then delete the copy (never commit it; never pass `--update-goldens`). A failing case writes its diff images under `goldens/failures/`.

## Tasks & Acceptance

**Execution:**
- `packages/zanshin_ui/lib/src/controls/*.dart` (the files above) -- extract private widgets / methods until each reported function is under all three limits -- 67 of the findings.
- `packages/zanshin_ui/lib/src/design/zs_colors.dart` -- split `resolve` into ordered private static steps; leave the token tables -- 1 finding.
- `packages/zanshin_ui/lib/src/design/zs_app_theme.dart`, `lib/src/materials/{zs_sheet,zs_surface,zs_window_scaffold}.dart`, `lib/src/icons/zs_nami_mark.dart` -- shrink the reported functions -- 6 findings.
- `packages/zanshin_ui/test/{assets/shippori_subset_test,design/css_token_reader,design/ds_parity_test}.dart` -- split the 8 helpers into private functions -- 13 findings.
- `dart format packages/zanshin_ui`.

**Acceptance Criteria:**
- Given `packages/zanshin_ui` after the change, when `cargo make --allow-private test-ui-analyze` runs, then it lists exactly the 18 token-table findings named in Always (same functions, same rules) and no other finding.
- Given the package, when `flutter test` runs in `packages/zanshin_ui`, then all tests pass and the count is 525.
- Given the app, when `cargo make --allow-private test-flutter` runs, then all tests pass and the count is 2960.
- Given the pixel oracle, when it runs against the changed tree, then all 471 cases match the baseline images.
- Given the running catalogue, when Marionette opens the controls and materials pages in Paper and Night, then they look and behave as before.
- Given the diff, when read, then it adds no `// ignore`, `ignore_for_file`, `exclude` or `ignored-names`, the barrel `lib/zanshin_ui.dart` and every public signature are unchanged, and the 13 token-table functions are byte-identical.
- Given `dart format --set-exit-if-changed packages/zanshin_ui`, then nothing changes.

## Spec Change Log

## Review Triage Log

### 2026-11-30 — Review pass
- verdicts: 25 findings — high 0, medium 1, low 16, false 8, maybe-false 0
- findings:
  - `[low]` `[patch]` (blind) `zs_app_theme.dart` `_colorScheme`'s moved comment dropped "Claude's proposal", so an unconfirmed choice reads as settled while `_textTheme` still says "Claude's proposal" — restored "Claude's proposal:" without the story id.
  - `[false]` `[reject]` (blind) `zs_hover_press_builder.dart` `static _release(state)` called as `_release(this)` could be a plain instance method — tried in the patch round: `extra_lints/avoid_widget_methods` reports a non-lifecycle instance method on a `State`, so the static form is the lint-clean one; its comment now says so.
  - `[low]` `[patch]` (blind) `zs_split_divider.dart` builds reset twice (keys in `_BandControl`, double click in `_BandGrip`), so the two can drift — built once and passed down as `onReset`; the slider semantics moved to `_bandSemantics` to keep `build` under 50 lines.
  - `[false]` `[reject]` (blind) no convention for passing theme data as a field versus reading `.of(context)` — both forms return the same values here (no override between the read sites; oracle identical); no named harm.
  - `[low]` `[reject]` (blind) every per-variant look helper repeats `hover`/`press` locals — cosmetic; removing them re-plumbs nine signatures, more than a direct correction.
  - `[low]` `[patch]` (blind) `css_token_reader.dart` `_CssFileParser` searches the closing brace twice and exposes a public mutable `rules` a second `parse()` would double — `_declarationsIn(open, close)`, the field made private (`_rules`).
  - `[low]` `[patch]` (blind) `shippori_subset_test.dart` `_cmapOffset` takes two views of one buffer, its doc naming one — takes what it needs.
  - `[low]` `[patch]` (blind) `zs_menu_panel.dart` `_handleKey`'s `??` chain does not say its order is load-bearing — one-line comment added.
  - `[low]` `[patch]` (blind) Color fields named like other-typed source fields (`_DisclosureRow.meta`, `chevron` in `_DisclosureRow` / `_TriggerContent`) — renamed `metaColor` / `chevronColor`.
  - `[low]` `[reject]` (blind) extracted pure functions (`_overTop`, `_belowTop`, `_arrowStep`, `_headerMidY`, `_segmentStyle`) have no direct unit tests — moved verbatim (edge layer compared each with `fc428bc9`); new tests would change the pinned test counts for code that did not change.
  - `[false]` `[reject]` (blind) evidence not durable and results not recorded — the oracle is scratch by design (13.6's byte-compare likewise) and the results go into Auto Run Result at Finalize; the fix is a spec edit.
  - `[false]` `[reject]` (blind) the token-table question is not yet in `deferred:` — the review's defer route writes it (this pass); the fix is a spec edit.
  - `[false]` `[reject]` (blind) the Design Notes example does not match `_ButtonFace`'s final shape — the example is marked illustrative; the fix is a spec edit.
  - `[false]` `[reject]` (blind) long functions became wide constructors — no named harm; private widgets with explicit fields are the house rule's shape.
  - `[low]` `[patch]` (blind) `zs_resize_edge.dart` `_edgeSemantics` takes the callback pair positionally while `_edgeShortcuts` takes it named — named parameters.
  - `[low]` `[patch]` (blind) `zs_search_field.dart` `_SearchInput` learns "query non-empty" from `placeholder: null` — non-null placeholder plus a `query` bool.
  - `[low]` `[patch]` (blind) `zs_segmented.dart` `_segmentHeight`'s record formats across three lines — the record goes into a local first (a block body with one `return` trips `prefer_expression_function_bodies`).
  - `[low]` `[patch]` (blind) `zs_confirm_dialog.dart` `_ConfirmFooter` recomputes `destructive` — passed in from the parent; the footer now reads `zsStrings(context)` itself to keep the parent's `build` under 50 lines (no `Localizations` between the two).
  - `[low]` `[defer]` (verification-gap) no test lets the menu panel's aim-grace timer (`_enterAfterAim`) fire — pre-verified; pre-existing gap (the closure was untested before the extraction), filed disposition defer; frontmatter `deferred`.
  - `[medium]` `[defer]` (intent) 18 token-table findings remain, so the epic's witness "no size rule" stays unmet until Ralph answers — the epic routes such a table to Ralph with a proposal; recorded as the question with its proposal (frontmatter `deferred`, mirrored in `deferred-work.md`).
  - `[low]` `[reject]` (intent) the question lived only in Design Notes — same root as the row above; resolved by that defer.
  - `[false]` `[reject]` (intent) interaction states rest on planned checks only — the 525 `zanshin_ui` and 2960 `app` tests (hover, press, key and drag tests included) and the 471-case oracle ran on the final tree before review; Marionette cannot hover (tool limit, recorded).
  - `[false]` `[reject]` (intent) no observed outcomes recorded — written at Finalize; spec edit.
  - `[low]` `[reject]` (intent) two private parser classes in `css_token_reader.dart` go beyond "private functions or methods" — their members are private methods replacing mutually recursive closures that share state; no named harm.
  - `[low]` `[reject]` (intent) the spec's task line says "private functions" for the test helpers while the diff adds classes — same root as the row above.

## Design Notes

**Widget extraction shape** (illustrative):

```dart
// before: a 90-line builder closure in _ButtonFace.build
builder: (context, look, _) => _ButtonContent(button: button, look: look, metrics: metrics, radius: radius),
```

Pass the values the old closure read as constructor fields; read inherited data (`ZsColors.of`, `ZsMotion.of`) in the new widget's `build` only where the old code read it from the same `context` level — an `InheritedWidget` read moved below a `Builder`/`ZsLerpBuilder` returns the same value here, but keep reads above an override (e.g. a `ZsColors` theme override inside the tree) where they were.

**Token-table question for Ralph** (record it in `deferred:` at review, mirrored in `deferred-work.md`): the 13 functions hold one line per token (158 colours, 80 metrics, 34 graph-theme values); the only shrink that keeps the `ThemeExtension` API — splitting the tokens into sub-objects — changes every call site, a non-goal. Proposal: a function-level `// ignore: extra_lints/avoid_long_functions, extra_lints/avoid_high_cyclomatic_complexity` with the reason "token table: one line per token" on each of the 13 (a new accepted ignore reason). Alternative: `==`, `hashCode` and `toCss` share one private `(name, value)` entry list, which still leaves the list, the constructor, `copyWith` and `lerp` over 50 lines.

## Verification

**Commands** (from the repo root; the story loop's gate rule: no `cargo make test` / `test-full` / `coverage`):
- `cargo make --allow-private test-ui-analyze` -- expected: `dart analyze: 18 findings.`, all on the 13 token-table functions.
- `flutter test` in `packages/zanshin_ui` -- expected: 525 passed.
- `cargo make --allow-private test-flutter` -- expected: 2960 passed.
- Pixel oracle (Code Map) -- expected: 471 passed.
- `dart format --set-exit-if-changed packages/zanshin_ui` -- expected: 0 changed.
- `cargo make --allow-private test-dart-analyze` (the app) -- expected: 374 findings, the count at `fc428bc9` (the app still carries other stories' findings).

**Manual checks:**
- Marionette in the running catalogue (`flutter run -d macos -t widgetbook/main.dart` from `app/`, then `zanshinCatalogue.open` with `path=controls/...` and `materials/...` and `theme` paper / night): the control and material pages render and react to taps, typing and keys as before. Marionette cannot hover; record what was checked.

## Auto Run Result

Status: done (2026-11-30, one review pass, one patch round).

**Summary.** `packages/zanshin_ui` went from 105 size-rule findings to 18. The 87 cleared findings sat on 55 functions in `lib` and 8 test helpers. The 18 left sit on the 13 token-table functions of `ZsColors`, `ZsMetrics` and `GraphTheme`, which stay byte-identical and go to Ralph as a question with a proposal (frontmatter `deferred`, mirrored in `deferred-work.md`). In widgets, long builders and subtrees became about 60 private `StatelessWidget`s. Elsewhere the code moved into private functions and methods: per-variant look functions, `ZsColors.resolve`'s five ordered cascade steps, painter `_paint*` methods, key-group methods in the menu panel's `_handleKey`, and split test parsers. No `// ignore`, `ignore_for_file`, `exclude` or `ignored-names` was added. The barrel and every public signature are unchanged, and no file outside `packages/zanshin_ui` changed.

**Files changed** (under `packages/zanshin_ui/`).
- `lib/src/controls/` (26 files): `zs_badge`, `zs_button`, `zs_chip`, `zs_confirm_dialog`, `zs_control_core`, `zs_disclosure`, `zs_drag_ghost`, `zs_field_list_row`, `zs_hover_press_builder`, `zs_icon_button`, `zs_link`, `zs_menu_panel`, `zs_option_link`, `zs_radio_group`, `zs_resize_edge`, `zs_scroll_area`, `zs_search_field`, `zs_segmented`, `zs_select`, `zs_skeleton`, `zs_slider`, `zs_split_button`, `zs_split_divider`, `zs_text_field`, `zs_toast`, `zs_tooltip_bubble`. Builders became private widgets, look and key functions were split, and painters were split.
- `lib/src/design/zs_colors.dart`: `resolve` now runs `_withFamily`, `_withReducedTransparency`, `_withIncreasedContrast`, `_withInactive` and `_withInactiveContrast` in the old order. `zs_app_theme.dart` gained `_colorScheme`.
- `lib/src/materials/{zs_sheet,zs_surface,zs_window_scaffold}.dart`, `lib/src/icons/zs_nami_mark.dart`: the reported `build`s and `paint`s were split.
- `test/assets/shippori_subset_test.dart`, `test/design/{css_token_reader,ds_parity_test}.dart`: the 8 helpers were split. `css_token_reader` gained the private `_CssFileParser` and `_CalcParser`.
- `_bmad-output/implementation-artifacts/{deferred-work.md,sprint-status.yaml}`: the two deferred items, and 13.7 set to done.

**Review breakdown.** 25 findings: 1 medium, 16 low, 8 false.
- Patched: 10 low rows. They covered the restored "Claude's proposal" comment, reset built once in the split divider, `_CssFileParser`'s duplicate brace search and its public list, `_cmapOffset`'s two views, the `_handleKey` order comment, the renamed `metaColor` / `chevronColor` fields, named callbacks in `_edgeSemantics`, `_SearchInput`'s `query` flag, `_segmentHeight`'s formatting and `destructive` passed to `_ConfirmFooter`.
- Deferred: 1 medium (the token-table question for Ralph) and 1 low (no test fires the menu panel's aim-grace timer; a pre-existing gap).
- Rejected with reasons in the triage log: 5 low (repeated hover/press locals, no direct tests for verbatim-moved functions, the question living only in Design Notes, and two rows about the private parser classes) and 8 false (the static `_release`, which `avoid_widget_methods` requires; the theme-read convention; four spec-edit rows; wide constructors; interaction states).
- Patched counts by verdict: high 0, medium 0, low 10 rows.
- Follow-up review recommendation: false. No high and no medium entry was patched.

**Verification** (targeted, per the loop's gate rule; no full gate):
- `cargo make --allow-private test-ui-analyze`: `dart analyze: 18 findings.` (105 at baseline). All 18 are on the 13 token-table functions, after the patch round.
- `flutter test` in `packages/zanshin_ui`: 525 passed (baseline 525), before and after the patch round.
- `cargo make --allow-private test-flutter`: 2960 passed (baseline 2960), before and after the patch round.
- Pixel oracle: 471 of 471 catalogue renders match the `fc428bc9` images, before and after the patch round. Each render covers every use case in paper, night and all-flags. The images were rendered at `fc428bc9` and were deterministic across two runs. To rebuild them, run the scratch test from the Code Map with `--update-goldens` in a `git worktree` of `fc428bc9`.
- `dart format --set-exit-if-changed packages/zanshin_ui`: 0 changed.
- `cargo make --allow-private test-dart-analyze` (the app): 374 findings, the same as at `fc428bc9`.
- Marionette in the running catalogue, Paper and Night (by the implementer, before the patch round):
  - TextField: typing works and the error row shows.
  - Menu: it opens, ↓ moves the highlight, the Copy submenu opens and Esc closes it.
  - Segmented: a tap selects, and → after Tab moves the selection. → after a plain tap does nothing; that path is unchanged and its widget test passes.
  - ConfirmDialog opens with focus on Cancel.
  - Select: the "over" list opens and a pick is applied.
  - Sheet "Over islands" renders.
  - Hover was not checked, because Marionette cannot hover.

**Residual risks.**
- The epic's witness "no size rule in `zanshin_ui`" stays unmet until Ralph answers the token-table question. Story 13.11 owns any finding left over.
- Hover-only paths rest on widget tests: the oracle renders still frames, and Marionette cannot hover. That includes the menu panel's aim-grace timer, which no test fires (deferred).
- The Marionette pass ran before the patch round. The patch round's changes are covered by the oracle and both test suites.
