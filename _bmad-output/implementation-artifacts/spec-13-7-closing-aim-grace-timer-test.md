---
title: 'Story 13.7 closing run — a test that lets the menu aim-grace timer fire'
type: 'chore'
created: '2026-11-30'
status: 'done'
baseline_revision: 'b04592e3c7ebbd7b746b094afb5eb39d6dc486b8'
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-13-context.md'
  - '{project-root}/_bmad-output/project-context.md'
warnings: []
deferred: []
---

<intent-contract>

## Intent

**Problem:** Item 1 of Story 13.7's deferred list: `ZsMenuPanelController._enterAfterAim` (`zs_menu_panel.dart:458`) runs only when the pointer rests on a row crossed inside the safe triangle for `--delay-submenu-out`, and no test waits that long there. The triangle tests in `zs_menu_anchor_test.dart` (:416-473) pump 200 ms in total, move into the submenu first, or leave the triangle. Verified against the current code: the item is real.

**Approach:** Add two widget tests to `zs_menu_anchor_test.dart`, one per branch of `_enterAfterAim`: rest on a plain row (Commit) inside the triangle for `delaySubmenuOut`, then Commit is highlighted, More is not and the More submenu closes; rest on a row that has its own submenu inside the triangle, then that row is highlighted and its submenu opens in place of More's.

## Boundaries & Constraints

**Always:**
- Reuse the file's helpers: `_host` (its `entries:` parameter), `_entries`, `_openSubmenuByPointer`, `_inTriangle`, `_highlighted`, `_m`, and the triangle weights `(.3, .1, .6)` the neighbouring tests use, so the point lies on Commit's row.
- For the submenu branch, pass a custom entries list with the same rows as `_entries()`, where Commit carries a submenu (for example one item `Amend`) — same row geometry, so the same triangle point lands on it.
- Assert that one millisecond before `delaySubmenuOut` nothing has changed yet (More highlighted, Change id shown), then that the switch happened after it.
- Every touched file lists no analyzer finding; `dart format` the touched file.

**Never:** Change `lib/` (no product change is needed — the item is a test gap). Change an existing test. Add an `// ignore`, `ignore_for_file` or `exclude`.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Rest on a plain row in the triangle | More's submenu open; pointer moves to a triangle point on Commit and stays `delaySubmenuOut` | Commit highlighted, More not; More's submenu (Change id) gone after `durExit` | — |
| Rest on a submenu row in the triangle | same, Commit has submenu `[Amend]` | Commit highlighted; Change id gone, Amend shown | — |
| Before the grace ends | same, 1 ms before `delaySubmenuOut` | More still highlighted, Commit not, Change id shown | — |

</intent-contract>

## Code Map

- `packages/zanshin_ui/lib/src/controls/zs_menu_panel.dart:438-469` -- `_enter` starts `Timer(motion.delaySubmenuOut, () => _enterAfterAim(...))` when `_aiming`; `_enterAfterAim` sets `_hi` and opens the row's submenu (`_openSub`) or closes the open one (`_closeSub`). Read-only.
- `packages/zanshin_ui/test/controls/zs_menu_anchor_test.dart:416-473` -- the existing triangle tests; insert the new tests after :455 (the "reaching the submenu cancels" test).
- `packages/zanshin_ui/test/controls/zs_menu_anchor_test.dart:852-869` -- `_entries()`: More (submenu Change id, Description) then Commit, the last row.
- `packages/zanshin_ui/test/controls/zs_menu_anchor_test.dart:914-952` -- `_highlighted`, `_openSubmenuByPointer`, `_inTriangle`.

## Tasks & Acceptance

**Execution:**
- `packages/zanshin_ui/test/controls/zs_menu_anchor_test.dart` -- add the two tests from the I/O matrix (each with the 1 ms-before check) -- covers both branches of `_enterAfterAim`.

**Acceptance Criteria:**
- Given the current tree, when `flutter test` runs in `packages/zanshin_ui`, then every test passes and the count is the baseline plus 2.
- Given `cargo make --allow-private test-ui-analyze` and `dart format --set-exit-if-changed packages/zanshin_ui`, then both report nothing.

## Spec Change Log

## Review Triage Log

### 2026-11-30 — Review pass
- verdicts: 12 findings — high 0, medium 0, low 9, false 3, maybe-false 0
- findings:
  - `[low]` `[patch]` (blind) the submenu-row test checks only Commit after the grace; More keeping its highlight, or Amend opened as if by key, would pass — added `More` not highlighted right after the timer and `Amend` not highlighted after `durExit` (its semantics node does not exist earlier).
  - `[low]` `[reject]` (blind) `_entries().take(7)` couples the test to a row count — the test asserts the triangle point lies on Commit's row, so a shifted fixture fails loudly; the fix adds a parameter to the shared helper.
  - `[low]` `[reject]` (blind) the two tests repeat about 15 lines — no lint fires on the file (`test-ui-analyze` lists nothing in `test/`); a helper would hide the steps each test reads top to bottom.
  - `[low]` `[patch]` (blind) Amend was asserted only after `durExit`, so "opens as the grace ends" held only because `delaySubmenu` > `durExit` — `amend, findsOneWidget` now runs right after the pump that follows the timer.
  - `[low]` `[reject]` (blind) the pointer leaving the panel during the grace still highlights Commit 300 ms later — pre-existing behaviour, not caused here; seldom met (diagonal move, then out within 300 ms) and harmless; a fix adds a cancel path in `lib/`.
  - `[low]` `[reject]` (blind) crossing a second row inside the triangle (timer re-arm) is untested — every row entry runs the same `_subTimer?.cancel()` at `zs_menu_panel.dart:446`; covering it needs a new fixture row and test for no named defect.
  - `[low]` `[reject]` (blind) `_enterAfterAim`'s `_disposed` guard is unreachable (`dispose` cancels `_subTimer` at :308) — a harmless defensive check; removing it is a `lib/` change the item does not need.
  - `[low]` `[patch]` (blind) the after-timer assertions had no `reason:` — added 'after --delay-submenu-out the crossed row takes the highlight' to both tests.
  - `[low]` `[patch]` (edge) More's highlight after the switch is unchecked in the submenu branch — same root cause and fix as the first blind row.
  - `[low]` `[patch]` (intent) test 2 lacks the More check that test 1 has — same root cause and fix as the first blind row.
  - `[false]` `[reject]` (intent) test 2's Commit drops `onSelected` — the default fixture's Commit has `onSelected: null` (`_entries()` without `onCommit`), so nothing is dropped.
  - `[false]` `[reject]` (intent) the spec's `## Auto Run Result`, commit hash and check evidence are missing — written at Finalize, below.

## Verification

**Commands** (story-loop gate rule: no `cargo make test` / `test-full` / `coverage`):
- `flutter test` in `packages/zanshin_ui` -- expected: all pass, baseline + 2.
- `cargo make --allow-private test-ui-analyze` -- expected: 0 findings.
- `dart format --set-exit-if-changed packages/zanshin_ui` -- expected: no change.

## Auto Run Result

Status: done (2026-11-30, one review pass, three patches).

**Items.**
1. Fixed (cf2aa2144b451d44ae4ed941e1722c981a4e2cf6). Verified real: the triangle tests pumped at most 200 ms inside the triangle, entered the submenu or left the triangle, so `_enterAfterAim` never ran. Two widget tests now let the aim-grace timer fire, one per branch.

**Summary.** `zs_menu_anchor_test.dart` gains two tests. Each opens More's submenu by pointer, moves to a point of the safe triangle that lies on Commit's row and rests there. One millisecond before `delaySubmenuOut` nothing has changed (More highlighted, Commit not, Change id shown). After it: on a plain Commit, Commit takes the highlight, More loses it and More's submenu closes; on a Commit with its own submenu (`[Amend]`), Commit takes the highlight, Amend opens at once (not highlighted, so opened by pointer) and Change id goes. No product code changed.

**Files changed.**
- `packages/zanshin_ui/test/controls/zs_menu_anchor_test.dart` — the two tests above.

**Review breakdown.** 12 findings: 9 low, 3 false. Patched: 3 entries, all low (More and Amend highlight checks in the submenu test, grouping three rows; Amend asserted right after the timer; `reason:` on the after-timer assertions). One patch deviates from the requested placement: the Amend-not-highlighted check runs after `durExit`, because Amend has no semantics node right after the timer. Deferred: none, so `deferred-work.md` gets no new entry. Rejected with reasons in the triage log: 5 low (`take(7)` row count, repeated lines, pointer leaving during the grace, timer re-arm on a second row, the unreachable `_disposed` guard) and 3 false. Patched counts by verdict: high 0, medium 0, low 3. Follow-up review recommendation: false.

**Verification** (targeted, per the loop's gate rule; no full gate):
- `flutter test` in `packages/zanshin_ui`: 527 passed (baseline 525 + 2), after the patches.
- `dart format --set-exit-if-changed packages/zanshin_ui`: 0 changed, after the patches.
- `cargo make --allow-private test-ui-analyze`: red with 18 findings, none in `test/` and none in the touched file. All 18 are the token-table size findings in `lib/src/design/zs_colors.dart`, `zs_metrics.dart` and `graph_theme.dart` that Story 13.7 left for Ralph (already in `deferred-work.md`, Story 13.7 section); this run does not touch them.

**Residual risks.** None beyond the existing token-table question; the tests use the `ZsMotion.full` delays through `_m`, so changed motion tokens move with them.
