---
title: 'Story 14.69 closing run: controls.css line citations in seven zanshin_ui controls'
type: chore
ticket: ''
created: '2026-12-09'
status: built
baseline_revision: '8fa289a3c65640b495dde10ea77970969b3b09dd'
route: oneshot
route_source: auto
risk: low
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context: []
warnings: []
deferred: []
---

<intent-contract>

## Intent

**Problem:** Doc comments in seven `zanshin_ui` controls cite line numbers in the DS `controls.css` (`_bmad-output/implementation-artifacts/design_system/components/controls/controls.css`) that no longer match it: they were 1 to 3 lines off before Story 14.69, and Story 14.69's six tooltip lines after `controls.css:47` moved every rule below them by 6 more. Verified against the current file: every citation in the seven files points at the wrong rule (for example `zs_disclosure.dart` cites `:101` for `min-height:30px`, which now sits on line 110).

**Approach:** Point every `controls.css` citation in the seven files at the line that holds the cited rule today. Comments only; no code, no DS file changes.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD). The test runs at the level of the defect. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw. A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. Verify with targeted checks instead: for touched Dart packages, `flutter test` (packages other than app/core), the analyze step `cargo make --allow-private test-ui-analyze` for zanshin_ui, and `dart format --set-exit-if-changed`. Record every check you ran and its outcome under the plan's verification notes.

Also never: touch the tooltip, badge, radio or spinner citations (they cite lines at or above `controls.css:47`, which did not move, and match today), or edit `controls.css`.

</intent-contract>

## Tasks & Acceptance

Citation map (old → new), each checked against the rule's text in today's `controls.css`:

- `zs_progress_bar.dart`: header `52-59` → `59-66`; groove `:56` → `:63`; sweep `:58-59` → `:65-66` (both at lines 31 and 178); pulse `:59` → `:66`.
- `zs_skeleton.dart`: header `61-67` → `68-75`; reduce motion `:66-67` → `:74-75`; card `:63` → `:70`; pulse `:67` → `:75` (lines 35 and 243); sweep `:63, :69` → `:69, :75`.
- `zs_chip.dart`: header `69-89` → `77-98`; max width `:85` → `:93`; ✕ `:86-88` → `:95-97`; side `:86` → `:95`.
- `zs_link.dart`: header `91-97` → `100-106`.
- `zs_disclosure.dart`: header `99-109` → `108-118`; `min-height` `:101` → `:110`.
- `zs_scroll_area.dart`: header `111-124` → `120-133`; gutter inset `:115` → `:124`; thumb edge `:118-120` → `:127-129`.
- `zs_confirm_dialog.dart`: header `126-136` → `135-145`; padding `:127` → `:136`; well padding `:134` → `:143`.

**Acceptance Criteria:**
- WHEN a reader opens a `controls.css` line cited in any of the seven files, the line shall hold the rule the comment names.

## Implementation Notes

Oneshot: about 25 comment lines across seven files, a mechanical citation fix with no behaviour change.

- Item 1 verified real: every `controls.css` citation in the seven files pointed at the wrong line. Fixed all 24 citations per the map above; each new line number checked against the rule text in today's `controls.css` (for example `:110` holds `min-height:30px`, `:143` holds `.zs-alert-cmd{…padding:8px 10px…}`).
- The progress bar's pulse comment (`zs_progress_bar.dart:18`, "opacity 1 → .45 → 1") and the skeleton's (".55") were left as they are: not part of this item.
- Outside the seven files, `packages/zanshin_ui/test/controls/zs_tooltip_test.dart:54` cites `controls.css:44` (`.zs-tip-l`), which still matches.

### Verification notes

- Witnesses: none. This run changes no behaviour (doc comments only).
- `dart format --set-exit-if-changed packages/zanshin_ui` -- exit 0, no changes.
- `cargo make --allow-private test-ui-analyze` -- `dart analyze: 0 findings.`
- `flutter test` in `packages/zanshin_ui` -- `+622: All tests passed!`
- Manual: `rg -n "controls\.css" packages/zanshin_ui/lib/src/controls/` compared line by line with `controls.css`; all citations in the seven files match.

## Plan Change Log

## Review Triage Log

### 2026-12-09 — Review pass
- verdicts: 8 findings — high 0, medium 0, low 4, false 4, maybe-false 0
- findings:
  - `low` `reject` (blind-hunter) The plan's **Never** says the tooltip citations sit at or above `controls.css:47` and did not move, but `zs_tooltip.dart:15` cites `:36-57` and its keyframes moved — plan text only, names no code defect; the tooltip citations match today (corrected in Story 14.69's follow-up pass) and the sentence sits in the read-only intent contract.
  - `false` `reject` (blind-hunter) The run does not close Story 14.69's `deferred` entry — the intent says Story 14.69's plan is not to be resumed; this run reports the item's outcome under `## Auto Run Result`, which the story loop reads.
  - `low` `reject` (blind-hunter) Cite selectors next to line numbers to stop future drift — a new convention across all controls goes beyond "work off exactly these items, nothing else"; the fix the item asks for is the line numbers.
  - `low` `reject` (blind-hunter) The Implementation Notes suggest the pulse comments are wrong although they match — plan wording only, no code defect.
  - `false` `reject` (blind-hunter) The manual `rg` covers only `lib/src/controls/`, so a stale citation elsewhere could remain — a search over `packages`, `app` and `crates` for `controls.css:` found one other citation, `zs_tooltip_test.dart:54` (`:44`, `.zs-tip-l`), which matches.
  - `low` `reject` (blind-hunter) The plan says 24 and "about 25" for 25 citations on 24 lines — plan wording only, no code defect.
  - `false` `reject` (blind-hunter) The ConfirmDialog range `135-145` stops before the `.zs-alert-choices` rules without saying why — the code is right: `ZsConfirmDialog` builds no choice list, and the old range `126-136` also ended at `.zs-alert-key`.
  - `false` `reject` (intent-alignment) The plan has no `## Auto Run Result` and no commit hash — finalize writes both after review; the reviewed diff predates it.

## Verification

**Commands:**
- `cargo make --allow-private test-ui-analyze` -- expected: no findings
- `dart format --set-exit-if-changed packages/zanshin_ui` -- expected: no changes
- `flutter test` in `packages/zanshin_ui` -- expected: all pass

**Manual checks (if no CLI):**
- `rg -n "controls\.css" packages/zanshin_ui/lib/src/controls/` and compare each cited line with `controls.css`.

## Auto Run Result

Status: built

- Item 1: fixed (`6496eef90ef8697189c0e29fd435ae6f9dd29442`). Verified real: every `controls.css` citation in the seven files pointed at the wrong line. All of them now point at the line that holds the cited rule.
- Summary: doc comments only; no behaviour change, so no witnesses.
- Files changed (all under `packages/zanshin_ui/lib/src/controls/`, comments only):
  - `zs_progress_bar.dart` -- header range and groove, sweep and pulse citations.
  - `zs_skeleton.dart` -- header range and reduce-motion, card, sweep and pulse citations.
  - `zs_chip.dart` -- header range and max-width and ✕ citations.
  - `zs_link.dart` -- header range.
  - `zs_disclosure.dart` -- header range and `min-height` citation.
  - `zs_scroll_area.dart` -- header range and gutter-inset and thumb-edge citations.
  - `zs_confirm_dialog.dart` -- header range and both padding citations.
- Review: 8 findings; 0 patched, 0 deferred, 8 rejected (reasons in the Review Triage Log: 4 false, 4 low that name only plan wording or go beyond the item).
- Follow-up review recommendation: false (no patches: 0 high, 0 medium, 0 low patched).
- Verification: `dart format --set-exit-if-changed packages/zanshin_ui` exit 0; `cargo make --allow-private test-ui-analyze` 0 findings; `flutter test` in `packages/zanshin_ui` 622 passed; manual comparison of every citation against `controls.css`.
- Residual risks: other DS files cited by these controls (`Tooltip.jsx`, `Skeleton.jsx`, `ScrollArea.jsx`, `base.css`) were not re-checked beyond `base.css:14-17`, which matches; they were not part of the item.
