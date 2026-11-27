---
title: 'Story-loop 10.51..10.54 fix-up: catalogue smoke tests end with the parent link fetch pending'
type: 'chore'
created: '2026-11-27'
status: 'done'
baseline_revision: 'e3424cde0285689b047c265aeef713bc3460d2ed'
review_loop_iteration: 0
followup_review_recommended: false
context: []
warnings: []
deferred: []
---

<intent-contract>

## Intent

**Problem:** The loop's final `cargo make test` failed in `test-app`: two tests in `app/test/widgetbook/catalogue_smoke_test.dart` ("graph/floating-shell/controls at 1440: …" and "graph/inspector/narrow leaves its placeholder once its model has loaded") end with "A Timer is still pending even after the widget tree was disposed." Story 10.54's `_ParentLinkState.didChangeDependencies` calls `_ParentPeekController.need` -> `GraphContent.loadOne` as soon as the inspector shows a parent link; the catalogue's `FakeGraphSource.content` waits `contentLatency` (400 ms) on a fake-async timer, and these two tests end before fake time reaches it. The viewport's own page loads do not hit this: they start from a cancellable settle timer the canvas cancels on dispose; the parent fetch is already in flight and cannot be cancelled.

**Approach:** The fetch is correct production behavior; the tests stop too early. In both tests, after the assertions, take the catalogue down (`pumpWidget(SizedBox.shrink())`, as the placeholder loop already does) and then elapse fake time past the fake's content latency, so the in-flight fetch completes before the invariant check. Taking the tree down first keeps the elapse from starting new page fetches (the canvas's settle timers die with it); `GraphContent.loadOne` already ignores a result that lands after dispose.

## Boundaries & Constraints

**Always:** Every other test in the file keeps passing; the placeholder loop's change applies to all three of its paths and must keep the undo-timeline and projects-window cases green.

**Never:** Change production code (`graph_inspector.dart`, `graph_content.dart`), the fake's latency, or `coverage-baseline.txt` (other than an automatic raise the gate writes); skip or weaken an assertion.

</intent-contract>

## Code Map

- `app/test/widgetbook/catalogue_smoke_test.dart:257-273` -- the "controls at 1440" test: two `pump()`s, assertions, `takeException`; ends with the parent fetch's 400 ms timer pending.
- `app/test/widgetbook/catalogue_smoke_test.dart:343-362` -- the placeholder loop (`graph/inspector/narrow`, undo-timeline panel, projects tree): runAsync loop (real time; fake timers do not advance), then `pumpWidget(SizedBox.shrink())` + `pumpAndSettle()`; with no frames scheduled, `pumpAndSettle` does not elapse to 400 ms.
- `app/widgetbook/graph/fake_graph_source.dart:17,73-77` -- `contentLatency` default 400 ms; `content` awaits `Future.delayed(contentLatency)` (read-only).
- `app/lib/src/features/graph/graph_inspector.dart:3088-3094,3508-3518` -- `_ParentLinkState.didChangeDependencies` -> `_ParentPeekController.need` -> `unawaited(content.loadOne(...))` (read-only).
- `app/lib/src/features/graph/graph_content.dart:59-81` -- `loadOne`: drops the result when disposed (read-only).
- `app/lib/src/features/graph/graph_canvas.dart:607-628` -- page loads start from the `_settle` timer (100 ms), cancelled on dispose (why other tests do not fail; read-only).

## Tasks & Acceptance

**Execution:**
- `app/test/widgetbook/catalogue_smoke_test.dart` -- in the "controls at 1440" test, after `takeException`, add `pumpWidget(const SizedBox.shrink())` then `pump(const Duration(seconds: 1))`; in the placeholder loop, after the existing `pumpAndSettle()`, add `pump(const Duration(seconds: 1))`; one-line comment on why (the parent link's content fetch is in flight on the fake's latency) -- lets the in-flight fetch complete on fake time.

**Acceptance Criteria:**
- Given the edit, when `flutter test test/widgetbook/catalogue_smoke_test.dart` runs in `app/`, then every test passes.
- Given the fix, when `cargo make test` runs, then it exits 0.

## Spec Change Log

## Review Triage Log

### 2026-11-27 — Review pass
- verdicts: 13 findings — high 0, medium 0, low 5, false 8, maybe-false 0
- findings:
  - `[false]` `[reject]` (blind) The `restore_tree.rs` baseline line is unrelated to the fix — it is the gate's automatic first entry for a file Story 10.53 added; the intent asks to commit the baseline the gate writes, nothing is lowered or excluded; recorded under Auto Run Result.
  - `[false]` `[reject]` (blind) The 1440 test checks `takeException` before the teardown — an exception thrown during teardown or when the fetch lands is still reported: the flutter_test binding fails the test on any uncaught exception after the body.
  - `[low]` `[reject]` (blind) The 1 s elapse silently depends on the fake's 400 ms latency — a longer latency fails loudly with the same pending-timer stack naming `FakeGraphSource.content`; a shared constant adds plumbing nobody meets day to day.
  - `[false]` `[reject]` (blind) Other inspector tests have the same exposure — they pass in the green gate because their `pumpAndSettle` elapses past the latency; no failure occurs.
  - `[low]` `[patch]` (blind) The placeholder-loop comment is wrong for the undo-timeline and projects paths — reworded to "graph/inspector/narrow's parent link fetch may still be in flight on the fake's latency: let it finish."
  - `[false]` `[reject]` (blind) The eager parent fetch per inspector show is undocumented production cost — Story 10.54's link shows the parent's subject, so it needs the content on mount; a result after dispose is dropped by `loadOne`.
  - `[false]` `[reject]` (blind) The spec records no verification outcome — finalize writes it under Auto Run Result; the fix would be a spec edit.
  - `[low]` `[reject]` (blind) Code Map line ranges go stale — the fix is a spec edit.
  - `[low]` `[reject]` (edge) A `contentLatency` of 1 s or more brings the failure back — same as the latency finding above.
  - `[false]` `[reject]` (intent) Reading A (test-side) vs B (production-side) — the fetch on mount is what Story 10.54's link needs and `loadOne` guards dispose; the only defect was the tests ending before fake time reached the fetch.
  - `[false]` `[reject]` (intent) No assertion after the 1440 teardown — same as the `takeException` finding: the binding reports uncaught exceptions.
  - `[low]` `[reject]` (intent) The extra 1 s runs on two loop paths that do not need it — harmless (no timers left after their teardown); limiting it adds a branch.
  - `[false]` `[reject]` (intent) Commit hash, Auto Run Result and green gate missing — the review runs before finalize; all three exist now.
  - verification-gap layer: no findings.

## Auto Run Result

Status: done

- **Failure 1 (test-app: `catalogue_smoke_test.dart`, "graph/floating-shell/controls at 1440: …" and "graph/inspector/narrow leaves its placeholder once its model has loaded", pending timer)** — fixed at its cause: Story 10.54's parent link starts `GraphContent.loadOne` on mount, the fetch cannot be cancelled, and the catalogue fake answers after 400 ms of fake time, so the two tests ended before the timer fired (page loads start from the canvas's cancellable settle timer, which is why no other test failed). Both tests now take the tree down and `pump(const Duration(seconds: 1))`, so the fetch lands (and is dropped by `loadOne`) before the invariant check. Commit: 2d63d405bb35f1de7892862efc1763b08e77e3f2.
- **Baseline:** the gate added `crates/zanshin-jj/src/restore_tree.rs = 99.06` (a Story 10.53 file with no entry yet), committed with the fix in 2d63d405bb35f1de7892862efc1763b08e77e3f2. Nothing lowered or excluded.
- Files: `app/test/widgetbook/catalogue_smoke_test.dart` (teardown elapse in two tests), `coverage-baseline.txt` (one automatic entry), this spec.
- Review: 1 patch (low, comment wording), 0 deferred, 12 rejected with reasons in the triage log. Follow-up review recommended: false (patched: high 0, medium 0, low 1).
- Verification: `flutter test test/widgetbook/catalogue_smoke_test.dart` 478 passed (after the patch too). Full `cargo make test` exit 0 before the review patch (every step, app suite +2837, coverage raised by one new entry); after the comment-only patch `cargo make test` exit 0 again (gate plan ran test-flutter, +2837).
- Residual risk: if the fake's `contentLatency` grows past 1 s, these two tests fail again with the same pending-timer message.

## Verification

**Commands:**
- `cd app && flutter test test/widgetbook/catalogue_smoke_test.dart` -- expected: all pass
- `cargo make test` -- expected: exit 0
