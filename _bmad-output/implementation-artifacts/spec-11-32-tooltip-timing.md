---
title: 'Story 11.32 — Tooltips: when they show and when they go is set in Settings; a file row''s tooltip only when its name is cut'
type: 'feature'
created: '2026-11-28'
status: 'done'
baseline_revision: '6d8b615f25c41910251a16ec0bfc9aed113de7b7'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/project-context.md'
  - '{project-root}/_bmad-output/implementation-artifacts/epic-11-context.md'
warnings: ['multiple-goals', 'oversized']
deferred:
  - summary: >-
      A pickable file row's checkbox keeps the file path as its own tooltip, so moving down the check column still shows a path tooltip on every row.
    evidence: |-
      InspectorCheckGutter passes `label: file.path` to ZsCheckbox, and ZsCheckbox wraps itself in `ZsTooltip(message: label)`; the box shows on hover, so the warm window chains these tooltips the way Story 11.32 removed for the row itself. Pre-existing, outside the row tooltip the story changed.
    location: >-
      app/lib/src/features/graph/inspector_check_gutter.dart:41-47; packages/zanshin_ui/lib/src/controls/zs_checkbox.dart:214
    severity: low
  - summary: >-
      The real-app witness (moving down the inspector file list shows no tooltip on every row) and a look at the two Settings rows in Paper and Night were not run.
    evidence: |-
      Unattended run without a Marionette session; widget tests cover the timing (zs_tooltip_test.dart, graph_view_test.dart), the cut rule (graph_inspector_test.dart, inspector_cut_tooltip_test.dart) and the Settings rows (settings_window_test.dart).
    location: >-
      epics.md Story 11.32 Witnesses
    severity: medium (unverified)
---

<intent-contract>

## Intent

**Problem:** A Zs tooltip shows after a fixed 700 ms and never hides by itself, and every inspector file row has a tooltip even when its whole name is visible, so moving down the file list shows a tooltip on every row (warm window). Ralph wants IntelliJ's behaviour: a user-set delay before a tooltip shows and a user-set time after which it hides by itself.

**Approach:** Two settings at the end of Settings › General › Appearance ("Show tooltips after", "Hide tooltips after"), stored in `AppearanceSettings`; the app carries them to `zanshin_ui` through the `ZsAppearance` it builds, and every Zs tooltip (and the graph card's affordance tips, which draw a `ZsTooltipBubble`) takes its delay and hide time from there. File and folder rows get a tooltip only while their label is cut (ellipsized) or they carry a note (masked, conflict).

## Boundaries & Constraints

**Always:**
- Show choices 0.3 · 0.5 · 0.7 · 1 · 1.5 · 2 s, default 0.7 s (= `ZsMotion.delayTooltip`, which stays the DS token); hide choices 3 · 5 · 10 · 30 s · Never, default 5 s. Labels as the DS Settings card (`design_system/components/settings/settings.card.html:42-43`): "0.7 s · default", "5 s · default", "Never", hints verbatim from the card.
- A shown tooltip hides after the hide time even while the pointer stays; it shows again only after the pointer left the control and came back. The same for a tooltip keyboard focus showed (again only after focus leaves and returns). "Never" keeps it open. The warm window (`--dur-tooltip-warm`) is unchanged, including after a hide by itself.
- `zanshin_ui` reads the timing only from `ZsAppearance` (no settings import for it); outside any window root the defaults apply.
- New strings go through `app/lib/l10n/app_en.arb` (`flutter gen-l10n` after edits).
- A file/folder row keeps one widget tree whether or not it has a tooltip (no remount of the row: drag source, checkbox focus).

**Never:** Timings per control; the graph's peek (10.51); new DS tokens; rewriting tooltip texts (11.35); a tooltip on a file row that shows its whole name and has no note.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Delay | show = 1.5 s, pointer rests | tooltip shows at 1.5 s, not before | — |
| Hide | hide = 3 s, pointer stays | hides at 3 s; stays hidden while pointer stays; leave + return shows again | — |
| Never | hide = Never | stays until leave/press/Esc | — |
| Settings JSON without the keys | old settings file | defaults 700 / 5000 | — |
| Hand-edited off-list value | e.g. `tooltipShowMs: 800` | used as is; the select shows "—" | hide ≤ 0 reads as Never |
| File row, whole name visible, no note | wide list | no tooltip | — |
| File row, name or folder ellipsized | narrow list | tooltip = full path (`old → new` for a rename) | — |
| Masked or conflicted file, conflicted folder | any width | tooltip with its note, as today | — |
| Folder row, name ellipsized | narrow tree | tooltip = folder path | — |

</intent-contract>

## Code Map

- `packages/zanshin_settings/lib/src/model/appearance_settings.dart` (+ `.freezed.dart`, `.g.dart` via build_runner) -- add `@Default(700) int tooltipShowMs`, `@Default(5000) int tooltipHideMs` (0 = Never: a nullable `@Default` field reads an explicit `null` back as the default, so Never could not persist).
- `packages/zanshin_settings/test/model/app_settings_test.dart:52,99-110`, `test/settings_store_test.dart:17` -- full-JSON expectations gain the two keys; add a defaults/round-trip test.
- `packages/zanshin_ui/lib/src/design/zs_appearance.dart` -- `ZsAppearance` (fields, `copyWith`, `==`, `hashCode`, `toString`); `withOverride` keeps the timing. Add `ZsTooltipTiming {Duration delay = ZsMotion.full.delayTooltip; Duration? hide = 5 s}` here (design layer) and a `tooltips` field. Export it from `lib/zanshin_ui.dart:57`.
- `packages/zanshin_ui/lib/src/controls/zs_tooltip.dart:132-249` -- `hoverDelay` and the focus delay from `ZsAppearance.of(context).tooltips.delay`; hide timer in `_TooltipFocus`: started when the bubble's animation goes forward (status listener) or is already forward/completed when `watch` first sees it (the overlay builds after the first `forward`), cancelled on reverse/dismissed/dispose; on fire `_shownByFocus = false` and `RawTooltip.dismissAllToolTips()` (no per-tooltip dismiss API; one hovered tooltip shows at a time). RawTooltip re-shows only on a new mouse enter, so "again after leave" needs no extra state. Update the class doc's Timing paragraph.
- `packages/zanshin_ui/test/controls/zs_tooltip_test.dart` -- witnesses (helper `zsHost` in `test/helpers/zs_host.dart`; wrap in `ZsAppearanceScope` or `ZsRoot` to set the timing).
- `app/lib/src/features/window/zanshin_app_view_model.dart:88-92` -- `appearance` adds `tooltips:` from the settings (hide ≤ 0 → null); test in `app/test/features/window/zanshin_app_view_model_test.dart`.
- `app/lib/src/features/settings/settings_general_tab.dart:120-135` -- two `ZsSelect<int>` rows after Accent colour, identifiers `settings-tooltip-show` / `settings-tooltip-hide`, write via `vm.updatePreferences((s) => s.copyWith.appearance(...))`; update the class doc. Test in `app/test/features/settings/settings_window_test.dart` (pattern: `rig.tap('settings-zoom')` at :109).
- `app/lib/l10n/app_en.arb:2141` (near `settingsAccent`) -- `settingsTooltipShow`, `settingsTooltipShowHint`, `settingsTooltipHide`, `settingsTooltipHideHint`, `settingsSeconds` / `settingsSecondsDefault` (`{seconds}` double, `decimalPattern`), `settingsTooltipHideNever`; regenerate `app/lib/l10n/app_localizations*.dart`.
- `app/lib/src/features/graph/graph_canvas.dart:224-232,465-476,878-924` -- the card affordance tip: `dependenciesChanged` takes the timing; `_tipTimer` uses its delay; `_openTip` starts a hide timer (cancel it in `_openTip`, `dispose`); a hidden tip is remembered as spent and not re-scheduled until the hovered area changes. Test next to `graph_view_test.dart:1257` ("over the add circle…").
- `app/lib/src/features/graph/inspector_file_row.dart:212-237`, `inspector_folder_row.dart:110-119` -- replace the unconditional `ZsTooltip` with a new `InspectorCutTooltip` (new file `app/lib/src/features/graph/inspector_cut_tooltip.dart`): a StatefulWidget holding `cut` and a `GlobalKey` on the row subtree (so adding/removing the `ZsTooltip` around it reparents, not remounts); its builder hands the row a probe to wrap the label (`label` at file row :150-165, folder name `Text` at :86-92); the probe is a `RenderProxyBox` that after layout checks descendant `RenderParagraph.didExceedMaxLines` and reports a change in a post-frame callback. `always:` = masked or conflict (file), conflict (folder).
- `app/lib/src/features/graph/inspector_path_label.dart` -- read-only: the three parts are one-line ellipsis texts laid out tight, so a cut part reports `didExceedMaxLines`.
- `app/test/features/graph/graph_inspector_test.dart:1802-1805` -- the rename row (short path) now has no tooltip; add a cut-row case; conflict (:5010) and masked (:6786) expectations stay.

## Tasks & Acceptance

**Execution:**
- `packages/zanshin_settings/lib/src/model/appearance_settings.dart` -- add the two fields, regenerate with `dart run build_runner build -d`; update settings tests.
- `packages/zanshin_ui/lib/src/design/zs_appearance.dart`, `lib/zanshin_ui.dart` -- `ZsTooltipTiming` + `ZsAppearance.tooltips`.
- `packages/zanshin_ui/lib/src/controls/zs_tooltip.dart` -- delay and hide from the appearance; tests for delay, hide while staying, Never, show again after leave, focus hide.
- `app/lib/l10n/app_en.arb` -- strings; `flutter gen-l10n`.
- `app/lib/src/features/window/zanshin_app_view_model.dart` -- pass the timing; test.
- `app/lib/src/features/settings/settings_general_tab.dart` -- the two rows; test choosing a value persists it.
- `app/lib/src/features/graph/graph_canvas.dart` -- delay + hide for card tips; test.
- `app/lib/src/features/graph/inspector_cut_tooltip.dart` (new), `inspector_file_row.dart`, `inspector_folder_row.dart` -- tooltip only when cut or noted; tests: whole name → no tooltip, cut → tooltip, masked → tooltip, folder cut → tooltip.

**Acceptance Criteria:**
- Given Settings › General, when the Appearance group shows, then its last two rows are "Show tooltips after" (0.7 s · default chosen) and "Hide tooltips after" (5 s · default chosen), and choosing a value writes it to the settings file.
- Given a show delay of 1.5 s and hide of 3 s, when the pointer rests on a Zs control, then its tooltip shows at 1.5 s, hides at 4.5 s while the pointer stays, and shows again only after the pointer leaves and returns.
- Given hide = Never, when the pointer stays 60 s, then the tooltip still shows.
- Given an inspector file list wide enough for every name, when the pointer moves down the rows, then no row shows a tooltip; given a row whose name or folder is ellipsized, then it shows the full path.

## Spec Change Log

## Review Triage Log

### 2026-11-28 — Review pass
- verdicts: 26 findings — high 0, medium 4, low 14, false 7, maybe-false 1
- findings:
  - `[medium]` `[patch]` (blind) No test for a flat row whose name fits and only the folder is cut — grouped with the verification-gap row below; patched: a flat `<long folder>/c2.txt` case asserts the full-path tooltip.
  - `[low]` `[reject]` (blind) One tooltip's hide timer closes every open `RawTooltip` via `dismissAllToolTips` — real only when keyboard focus shows one tooltip while the pointer rests on another; RawTooltip has no per-tooltip dismiss, so the fix needs new state; rare in everyday use.
  - `[low]` `[reject]` (blind) An automatic hide opens the warm window although the pointer never left — the spec's boundary keeps the warm window unchanged "including after a hide by itself"; at most a neighbour's tooltip shows without delay within 600 ms.
  - `[low]` `[reject]` (blind) Hand-edited timing values reach `Duration`/`Timer` unchecked — a negative delay shows at once and a tiny hide hides early; no crash, hand-edited files only, and a clamp adds code.
  - `[low]` `[patch]` (blind) The "· default" markers restate the model defaults in `settings_general_tab.dart` — patched: taken from `const AppearanceSettings()`.
  - `[low]` `[reject]` (blind) "0 or less is Never" is decoded in the view model and the tab — two one-line decoders with tests on both sides; a shared getter adds surface for little gain.
  - `[low]` `[patch]` (blind) The settings test misses the hide row's off-list and negative values — grouped with the verification-gap row below; patched: -1 shows Never, 4000 shows "—".
  - `[low]` `[reject]` (blind) The graph-canvas test misses hide Never and a direct switch between affordance areas — the Never branch is one null check covered by the `ZsTooltip` Never test's shared timing; rare branch.
  - `[false]` `[reject]` (blind) VoiceOver's description now depends on the width — the row's own `Semantics` label is `spoken` (unchanged); the only Zs control inside, the checkbox, reads its own nearer `ZsTooltip`, so the row tooltip never reached VoiceOver.
  - `[false]` `[reject]` (blind) The Settings hints read as fragments / omit keyboard focus — both hints are the DS Settings card's text verbatim (`settings.card.html:42-43`), which the spec requires.
  - `[maybe-false]` `[reject]` (blind) Rows near the cut threshold may churn during a resize — only built (visible) rows probe; a flip reparents one subtree; if true it is low, so rejected; settle by profiling a large list during a resize drag.
  - `[low]` `[reject]` (edge) Focus-shown and hover-shown tooltips dismiss each other — same root cause as the blind `dismissAllToolTips` row.
  - `[low]` `[reject]` (edge) `_tipSpent` compares the whole hover record including `rect`, so a relayout under a resting pointer re-shows the tip — the open tip already closes on the same record comparison (pre-existing `_tip != wanted`); a card relayout under a resting pointer is rare.
  - `[low]` `[reject]` (edge) Changing the hide time while a bubble shows keeps the old timer — the setting changes in the Settings window, so a bubble showing at that moment is rare; the next showing uses the new time.
  - `[false]` `[reject]` (edge) No test covers masked/conflict rows keeping the tooltip at full width — `graph_inspector_test.dart` asserts `a/b.txt · conflict`, `a · holds a conflict` and `b.g.dart · hidden by a file mask` on short paths that fit.
  - `[medium]` `[patch]` (verification-gap) The Settings timing is never shown to reach a window through `ZanshinWindowRoot`/`copyWith` — patched: `zanshin_window_root_test.dart` asserts `ZsAppearance.of(content).tooltips` from a settings file.
  - `[medium]` `[patch]` (verification-gap) No test that a row keeps its subtree when its tooltip comes or goes — patched: a widget test changes the width until the label cuts and asserts the same State and no tooltip while it fits.
  - `[medium]` `[patch]` (verification-gap) No flat row with only its folder cut — same entry as the blind row; patched there.
  - `[low]` `[patch]` (verification-gap) The hide select's negative value showing Never is untested — same entry as the blind settings-test row; patched there.
  - `[low]` `[reject]` (verification-gap, other) `dismissAllToolTips` is global — same root cause as the blind row.
  - `[false]` `[reject]` (intent) The timing lives in `ZsAppearance`, not `ZsMotion` — `ZsMotion` is a const enum of DS tokens and cannot carry a user value; the story's purpose ("the theme it builds") is met; recorded in Design Notes.
  - `[low]` `[patch]` (intent) No end-to-end chain from Settings to a tooltip — same entry as the window-root row; patched there.
  - `[false]` `[reject]` (intent) The hide counts from the fade-in's start — the AC states "hides at 4.5 s" for 1.5 s + 3 s, which is what the code and test do.
  - `[low]` `[reject]` (intent) The row tests check the widget tree, not a hover — the `ZsTooltip` widget's hover behaviour is tested in `zs_tooltip_test.dart`; its presence decides the hover.
  - `[false]` `[reject]` (intent) The operation view's rows become cut-only too — it reuses `InspectorFileRow`, a file row, which is the story's subject.
  - `[false]` `[reject]` (intent) The real-app witness is not evidenced — not a code defect; recorded as not run under Verification and in the residual risks.

### 2026-11-28 — Review pass (follow-up)
- verdicts: 27 findings — high 0, medium 1, low 20, false 6, maybe-false 0
- findings:
  - `[false]` `[reject]` (intent) No test asserts a masked row's tooltip after the change — carried: `graph_inspector_test.dart` asserts `b.g.dart · hidden by a file mask` and the conflict notes on short paths that fit.
  - `[low]` `[reject]` (intent) No test pins whether a hide by itself starts the warm window — the spec boundary keeps the warm window unchanged; the self-hide goes through the existing reverse → `markClosed` path; a test adds nothing a user meets.
  - `[low]` `[defer]` (intent) The check gutter's `ZsCheckbox` still shows the path tooltip on a row whose name fits — carried: already in `deferred:` (the checkbox's own path tooltip); not deferred again.
  - `[false]` `[reject]` (intent) `ZsTooltip` counts the hide from the fade-in, the canvas from open — carried: both satisfy "hides at 3 s" from when the tip starts to show.
  - `[low]` `[reject]` (intent) The global `dismissAllToolTips` would close another open tooltip — carried: rare, RawTooltip has no per-tooltip dismiss.
  - `[medium]` `[patch]` (verification-gap) No test that a `ZsTooltip` shown a second time hides again — RawTooltip reuses one animation, so the second hide relies on the `forward` status case alone; patched: `zs_tooltip_test.dart` asserts the leave-and-return showing hides after the hide time.
  - `[low]` `[reject]` (verification-gap) The graph canvas's Never branch has no test — carried: one null check next to the tested sibling path.
  - `[low]` `[reject]` (edge) A hide timer closes an unrelated open tooltip — carried: same root cause as the global `dismissAllToolTips` row.
  - `[low]` `[reject]` (edge) Changing the hide time while a `ZsTooltip` shows keeps the old timer — carried: the setting changes in the Settings window; the next showing uses the new time.
  - `[low]` `[reject]` (edge) The same for the graph card tip in `dependenciesChanged` — carried: same claim as the row above.
  - `[low]` `[reject]` (edge) `_tipSpent` compares the whole record including `rect` — carried: a card relayout under a resting pointer is rare.
  - `[low]` `[reject]` (edge) Opening the card menu over a spent tip clears `_tipSpent`, so the tip shows again after the menu closes — real (`graph_canvas.dart:897-899`), but it needs a menu opened and closed while the pointer rests on an affordance, and the user did interact meanwhile; a fix adds a branch.
  - `[low]` `[reject]` (blind) `dismissAllToolTips` reaches past its own tooltip — carried.
  - `[low]` `[reject]` (blind) A self-hide starts the warm window — carried: spec boundary.
  - `[low]` `[reject]` (blind) Hand-edited timing values reach `Duration`/`Timer` unchecked — carried: hand-edited files only, no crash.
  - `[low]` `[reject]` (blind) The Never rule and the 700/5000 defaults live in several places, with no test tying `AppearanceSettings()` to `const ZsTooltipTiming()` — the Never decoders are carried; a drift would only change the default outside a window root, which the app never shows; a shared mapping adds surface.
  - `[low]` `[patch]` (blind) The "Hide tooltips after" doc comment sits on `_tooltipHideNever` — patched: `settings_general_tab.dart` gives the sentinel its own doc and moves the choices doc onto `_tooltipHideChoices`.
  - `[false]` `[reject]` (blind) The canvas hide timer keeps running after the tip closes another way — `_hideTip` returns when `_tip` is null and `_openTip` cancels the old timer before starting one, so a stale timer never hides or spends a tip.
  - `[low]` `[reject]` (blind) A timing change does not reach a pending or open tip — carried: same as the edge rows.
  - `[low]` `[reject]` (blind) A row becoming cut under a resting pointer shows no tooltip until leave/return, and one losing its cut mid-show skips `markClosed` — needs a resize while hovering a row; a fix adds state.
  - `[false]` `[reject]` (blind) `always: true` rows have no test — carried: the masked and conflict tooltips are asserted in `graph_inspector_test.dart`.
  - `[low]` `[reject]` (blind) The graph canvas has no Never test — carried.
  - `[low]` `[patch]` (blind) The graph test never asserts the tip still shows just before the hide time — patched: `graph_view_test.dart` asserts the tip at 3 s − 10 ms.
  - `[low]` `[reject]` (blind) No test of what follows a self-hide (neighbour control, warm window) — same as the intent row on the warm window.
  - `[false]` `[reject]` (blind) A paragraph laid out at its own max intrinsic width may report `didExceedMaxLines` and show a tooltip on a fitting name — the ellipsis is drawn from the same paragraph layout, so whenever the probe reports a cut the name visibly ends in "…"; the tooltip then follows the story's rule.
  - `[false]` `[reject]` (blind) The hint copy reads as fragments and omits keyboard focus — carried: the DS Settings card's text verbatim.
  - `[low]` `[reject]` (blind) The new Settings test repeats the `pick`/`top` helpers of another group — those helpers are local to the Story 5.12 group; hoisting them refactors existing tests for no user-facing gain.

## Design Notes

- **Timing in `ZsAppearance`, not `ZsMotion`.** `ZsMotion` is a const enum of DS tokens checked by the parity test; it cannot carry a user value. `ZsAppearance` is what the app builds and `ZsRoot` installs per window, so it is "the theme the app builds" for this purpose; `--delay-tooltip` stays the default.
- **Conflict rows keep their tooltip.** The story names the masked note; the conflict note ("· conflict", "· holds a conflict", Story 10.51) is the same kind of note explaining a glyph, so it follows the story's principle "only when it adds something". Claude's proposal.
- **A tree file row** counts as cut only when its name is cut: the tree shows the folders, so the full path adds nothing there.

## Verification

**Commands:**
- `cd packages/zanshin_settings && flutter test` -- green.
- `cd packages/zanshin_ui && flutter test` -- green.
- `cd app && flutter test` -- green.
- `cargo make --allow-private test-settings-analyze`, `test-ui-analyze`, `test-dart-analyze` -- 0 findings in changed code.
- `dart format --set-exit-if-changed` on the three packages -- no changes.

**Manual checks (if no CLI):**
- Real app through Marionette: moving the pointer down the inspector file list no longer shows a tooltip on every row; Settings shows the two rows.

## Auto Run Result

Status: done

**Summary.** Settings › General › Appearance ends with "Show tooltips after" (0.3–2 s, default 0.7 s) and "Hide tooltips after" (3, 5, 10, 30 s, Never; default 5 s), stored in `AppearanceSettings.tooltipShowMs` / `tooltipHideMs` (Never = 0; 0 or less reads as Never). The app carries them into `ZsAppearance.tooltips` (`ZsTooltipTiming`); every `ZsTooltip` and the graph card's affordance tips take their delay from there and hide by themselves after the hide time, showing again only after the pointer (or keyboard focus) left and came back; the warm window is unchanged. Inspector file and folder rows have their tooltip only while their label is cut (an ellipsis shows), or when they are masked or conflicted; the row keeps one element subtree as the tooltip comes and goes.

**Files changed.**
- `packages/zanshin_settings/lib/src/model/appearance_settings.dart` (+ `.freezed.dart`, `.g.dart`) -- the two fields.
- `packages/zanshin_settings/test/model/app_settings_test.dart`, `test/settings_store_test.dart` -- JSON expectations, defaults/round-trip/Never/off-list test.
- `packages/zanshin_ui/lib/src/design/zs_appearance.dart`, `lib/zanshin_ui.dart` -- `ZsTooltipTiming`, `ZsAppearance.tooltips`, export.
- `packages/zanshin_ui/lib/src/controls/zs_tooltip.dart` -- delay from the appearance; hide timer; doc.
- `packages/zanshin_ui/test/controls/zs_tooltip_test.dart` -- delay, hide while staying, Never, show again after leave, focus hide, default = `--delay-tooltip`.
- `app/lib/l10n/app_en.arb` (+ generated `app_localizations*.dart`) -- the rows' labels, hints and choice labels.
- `app/lib/src/features/window/zanshin_app_view_model.dart` -- timing into the appearance.
- `app/lib/src/features/settings/settings_general_tab.dart` -- the two rows.
- `app/lib/src/features/graph/graph_canvas.dart` -- the card tips' delay and hide.
- `app/lib/src/features/graph/inspector_cut_tooltip.dart` (new), `inspector_file_row.dart`, `inspector_folder_row.dart` -- the tooltip only when cut or noted.
- Tests: `graph_inspector_test.dart`, `inspector_cut_tooltip_test.dart` (new), `graph_view_test.dart`, `settings_window_test.dart`, `zanshin_window_root_test.dart`, `zanshin_app_view_model_test.dart`; `app/test/helpers/settings_rig.dart` (window 1800 high for the two new rows).

**Review findings.** 26 findings (high 0, medium 4, low 14, false 7, maybe-false 1). Patched: 3 medium entries (a flat row with only its folder cut; the timing reaching a window through `ZanshinWindowRoot`; the row keeping its State when the tooltip comes or goes) and 2 low (the "· default" markers from `const AppearanceSettings()`; the hide select's -1 → Never and 4000 → "—"). Deferred: none from the review; two items surfaced by the run (the checkbox's own path tooltip, the real-app witness). Rejected, with reasons in the triage log: global `dismissAllToolTips` (rare, needs new state), warm window after an automatic hide (spec boundary), unchecked hand-edited values, two Never decoders, the graph test's Never/area-switch branches, `_tipSpent` comparing the rect, a hide-time change while shown, resize churn (maybe-false, low if true), tree-level row tests; false: VoiceOver width dependence, the DS hint copy, masked/conflict coverage, `ZsMotion` vs `ZsAppearance`, hide measured from the fade-in, the operation view's rows, the real-app witness as a code defect.

**Follow-up review recommendation:** true. Three medium entries were patched (high 0, medium 3, low 2). The named unverified risk: the automatic hide and the cut rule were never seen in the running app — in particular the global `RawTooltip.dismissAllToolTips()` on hide and the post-frame cut probe while the inspector is resized.

**Verification performed (gate rule: targeted checks only, no `cargo make test` / `test-full` / `coverage`).**
- `cd packages/zanshin_settings && flutter test` -- 66 passed.
- `cd packages/zanshin_ui && flutter test` -- 517 passed.
- `cd app && flutter test` -- 2876 passed, 7 skipped (the existing skips; 11.31 recorded the same 7), after the review patches.
- `cargo make --allow-private test-settings-analyze`, `test-ui-analyze`, `test-dart-analyze` -- 0 findings in changed code each.
- `dart format --set-exit-if-changed lib test` in `app`, `packages/zanshin_ui`, `packages/zanshin_settings` -- no changes.
- No Rust, FFI or schema change: no cargo test, clippy, fmt, codegen or parity run needed.
- Not run: the Marionette real-app check and the Paper/Night look at the Settings rows.

**Residual risks.**
- A hide by itself closes every open Flutter tooltip, not only its own (focus-shown plus hover-shown at once).
- An automatic hide starts the warm window, so a neighbour's tooltip may show without delay within 600 ms.
- The inspector checkbox keeps the file path as its own tooltip (deferred).
- Hand-edited timing values are used as they are (a negative delay shows at once).

### Follow-up review pass (2026-11-28)

Status: done

**Summary.** A fresh review of the finished change (diff since `6d8b615f`, generated files left out) by four layers. Two test gaps and a misplaced doc comment were patched; no code behaviour changed.

**Files changed.**
- `packages/zanshin_ui/test/controls/zs_tooltip_test.dart` -- the leave-and-return showing also hides after the hide time.
- `app/test/features/graph/graph_view_test.dart` -- the card tip still shows just before the hide time.
- `app/lib/src/features/settings/settings_general_tab.dart` -- doc comments on `_tooltipHideNever` and `_tooltipHideChoices`.

**Review findings.** 27 findings (high 0, medium 1, low 20, false 6). Patched: 1 medium (second showing of a `ZsTooltip` hides again) and 2 low (canvas tip shown just before the hide time; the doc comment). Deferred: none new (the checkbox's own path tooltip is carried, already deferred). Rejected, with reasons in the triage log: the carried rows of the first pass (global `dismissAllToolTips`, warm window after a self-hide, unchecked hand-edited values, the Never decoders, a timing change while shown, `_tipSpent` comparing the rect, the canvas Never test, the DS hint copy, masked/conflict coverage, hide measured from the fade-in); new low rejects (the card menu clearing `_tipSpent`, the defaults in several places, the cut changing under a resting pointer, no test after a self-hide, repeated Settings test helpers); new false (a stale canvas hide timer, a false cut from intrinsic-width rounding).

**Follow-up review recommendation:** false. A follow-up pass recommends another only when it patched a high; this pass patched medium 1, low 2.

**Verification performed (gate rule: targeted checks only, no `cargo make test` / `test-full` / `coverage`).**
- `cd packages/zanshin_ui && flutter test` -- 517 passed.
- `cd app && flutter test` -- 2876 passed, 7 skipped (the existing skips).
- `cargo make --allow-private test-ui-analyze`, `test-dart-analyze` -- 0 findings in changed code each.
- `dart format --set-exit-if-changed lib test` in `app` and `packages/zanshin_ui` -- no changes.
- `packages/zanshin_settings` untouched in this pass: not re-run. No Rust, FFI or schema change: no cargo, codegen or parity run.
- Not run: the Marionette real-app check (still deferred).

**Residual risks.** Unchanged from the first pass.
