---
title: 'Story 14.50 closing run: the abandon and rebase toasts name what the CLI names, and no-op and refusal toasts show all their lines'
type: bugfix
ticket: ''
created: '2026-12-06'
status: built
baseline_revision: '8b6f4f33c3621c6900c949dd61e1ef5f2d8b3393'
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
deferred:
  - summary: >-
      The toast of jj's refusal of an immutable commit starts with the bare, full commit id instead of the CLI's
      "Commit {12 digits} is immutable" (or "The root commit {12 digits} is immutable").
    evidence: |-
      Seen on the real worker in this run: the first line was 128 hex digits (native backend), with nothing said about it.
      `crates/zanshin-ffi/src/repo.rs:179` sends only the commit id as `context`, and `_refusal` shows `context` as it is.
      The CLI's words: cli_util.rs:2739-2741 @ v0.48.0. The app's test stand-ins and the catalogue sample say
      "Commit 1234 is immutable", which the worker never sends. This run had to leave the text of these toasts as it is.
      CLI parity, so no decision is needed from Ralph.
    location: >-
      app/lib/src/features/graph/graph_toasts.dart (_refusal)
    severity: medium
    resolved: >-
      2026-12-06 — handed on (Ralph): Story 14.51.
  - summary: >-
      A warning of several lines in a graph toast whose own text has one line shows only its first line.
    evidence: |-
      `_successEntry` counts the lines of the text without its warnings, and `_warningsEntry` keeps `ZsToast`'s one line.
      Older than this change. jj's revset diagnostics have several lines, and these toasts stay open so that the warning is read.
    location: >-
      app/lib/src/features/graph/graph_toasts.dart (_successEntry, _warningsEntry)
    severity: low
    resolved: >-
      2026-12-06 — handed on (Ralph): Story 14.51.
  - summary: >-
      A refusal without a line break that is wider than the toast is ellipsized, and nothing shows the rest.
    evidence: |-
      `_maxLines` gives a text without a line break one line, as before this change, and the refusal toast has no tooltip.
      Item 2 named refusals with several lines only.
    location: >-
      app/lib/src/features/graph/graph_toasts.dart (_maxLines, _refusalEntry)
    severity: low
    resolved: >-
      2026-12-06 — handed on (Ralph): Story 14.51.
  - summary: >-
      A refusal of several lines hides after 6.5 s like every refusal; Ralph must decide whether it stays until ×.
    evidence: |-
      The design system's timing rule (Toast.prompt.md, Timing) hides refusals after `--dur-toast-hold`, paused while
      the pointer is over them. It was written when a refusal showed one line; the refusal of an immutable commit now
      shows seven, with a link.
    location: >-
      app/lib/src/features/graph/graph_toasts.dart (_refusalEntry)
    severity: low
    resolved: >-
      2026-12-07 — decided and built (Story 14.54): a toast stays 1.5 s longer for each further line, at most 15 s,
      and the bell keeps it.
---

<intent-contract>

## Intent

**Problem:** Story 14.50 deferred three items in `app/lib/src/features/graph/graph_toasts.dart`. (1) The toast of an abandon that skipped hidden revisions names the skipped ones as abandoned; the CLI names only the visible commits it abandoned (`abandon.rs:147-159` @ v0.48.0). (2) The no-op toasts of abandon, rebase and op restore, and refusals with several lines, show only their first line, because `ZsToast` draws one line unless `maxLines` is set. (3) A rebase that moved some commits and skipped others does not say "Skipped rebase of {n} commits that were already in place.", which the CLI prints whenever the count is above 0 (`rebase.rs:630-635` @ v0.48.0).

**Approach:**
1. An abandon with `skippedHidden > 0` names `MutationResult.abandonedChangeIds`. Without skipped revisions it names the action's ids, as today (they name a divergent card by its commit id).
2. The toasts of abandon, rebase and op restore, written or not, and every refusal show all lines of their text, at most 12; their text stays as it is. Four lines, Story 14.50's limit, are not enough: jj's refusal of an immutable commit has seven, and a no-op op restore adds a line to the user's summary. Lines that wrap count too, so a toast of several lines gets the whole limit, not its number of line breaks. A toast that high cannot keep half-circle ends (its first and last line would stick out), so a toast of several lines keeps the corners of the one-line pill. Design system: the repo files follow.
3. A rebase with `skippedRebases > 0` starts with the CLI's line, written or not.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and `flutter test` / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Change Story 14.50's code only as far as an item needs. Other verbs' toasts (an Undo that names a command with a message of several lines among them) keep one line. No Rust, FFI or schema change. Design-system changes go to the repo files only; nothing is published (Ralph, 2026-12-02).

</intent-contract>

## Implementation Notes

Oneshot: three small items, about 40 lines of production code in `graph_toasts.dart` and `zs_toast.dart`, the rest tests and design-system text.

Witnesses to write first (red before the change), on the real worker in `app/test/features/graph/graph_real_repo_test.dart`:
- the mixed abandon names only the visible change (item 1);
- an abandon of a hidden commit only, a rebase already in place, an op restore to the current operation and a refused abandon of an immutable change paint every line (item 2);
- a rebase `-r s --insert-after t` with `s` already a child of `t` and another child beside it says the Skipped line, then what it did (item 3).

In `packages/zanshin_ui/test/controls/zs_toast_test.dart`: every line of a high toast lies inside its rounded corners.

Implementation:
- All three items are real in the current code (red tests below).
- `_skipped` gives the CLI's line of a rebase or an abandon; `_text` (written) and `_noOpText` (nothing written) both use it.
- `_maxLines(text)` is 12 for a text with a line break, else 1. Only abandon, rebase, op restore and refusals use it: an Undo or Redo names a command whose message may have several lines, and keeps one.
- With two lines the pill's corners go from 26 to 18 px, because the corner is now the one-line pill's for every toast of several lines.
- The rendered shapes (one, two, seven and twelve lines) were looked at as an image of a temporary widget test, with the test font.

## Plan Change Log

## Review Triage Log

### 2026-12-06 — Review pass
- verdicts: 29 findings — high 0, medium 0, low 24, false 5, maybe-false 0 (the intent-alignment lens's divergences a–j are counted as findings)
- findings:
  - `[low]` `[reject]` (blind-hunter) a partly skipped rebase still names the commits it skipped. — `MutationResult` has only the count, so naming the moved ones needs a new FFI field. Every drop has one source, and what the toast says of it holds after the rebase ("Inserted s after t": s is between t and its other children). The item asks for the Skipped line.
  - `[low]` `[reject]` (blind-hunter) hidden plus divergent targets read as a change id, two twins as the same id twice. — Real, but no gesture abandons more than one id, and the fix needs the abandoned commit ids in the FFI result. Named under residual risks.
  - `[low]` `[reject]` (blind-hunter) the order of the ids differs once a hidden one was skipped. — It is then the CLI's own order; no gesture reaches it.
  - `[low]` `[defer]` (blind-hunter) a long refusal still hides after 6.5 s. — The design system's timing rule; in `deferred:` for Ralph.
  - `[low]` `[reject]` (blind-hunter) the toast host is not adapted to toasts this tall. — Only toasts with warnings stay in the stack; filling half the window takes several staying toasts of many lines each. A refusal is in the slot, one at a time, at most about 230 px. Clipping by content height would add logic to the host.
  - `[low]` `[defer]` (blind-hunter) a long refusal without a line break is cut. — Older than this change; in `deferred:`.
  - `[low]` `[defer]` (blind-hunter) warnings are left out of the line count. — Older than this change; in `deferred:`.
  - `[low]` `[reject]` (blind-hunter) fetch failures show one line and a tooltip, graph refusals all lines. — The tooltip shows the whole fetch report, so nothing is lost; the items name `graph_toasts.dart` only.
  - `[low]` `[patch]` (blind-hunter) the caret-diagram refusal and the one-line refusal have no line-limit check. — Patched: `maxLines` 12 and 1 in their tests in `graph_toasts_test.dart`.
  - `[low]` `[patch]` (blind-hunter) the corner test checks the left corners only. — Patched: all four. The one-line pill needs no check: 36 px high, both radii draw the same shape.
  - `[low]` `[reject]` (blind-hunter) no design-system card shows a toast of several lines. — The rule is in `Toast.prompt.md` and the app's catalogue shows two and seven lines; a card is more than the items need.
  - `[low]` `[reject]` (edge-case-hunter) a refusal of more than 12 lines is cut. — Takes nested alias errors; the limit keeps the toast from filling the window.
  - `[low]` `[defer]` (edge-case-hunter) a warning of several lines on a one-line text shows its first line. — Same as the warnings row above.
  - `[low]` `[reject]` (edge-case-hunter) two or three staying 12-line toasts exceed half the window. — Same as the host row above.
  - `[low]` `[reject]` (edge-case-hunter) a diagram line wider than the toast wraps and its caret is off. — Takes a typed revset wider than the graph area; before, no line of the diagram showed. A layout per line would be a new widget.
  - `[low]` `[reject]` (edge-case-hunter) hidden plus divergent targets. — Same as the second blind-hunter row.
  - `[low]` `[patch]` (edge-case-hunter) the immutable-refusal test relies on jj's defaults without the config guard. — Patched: `skip: unpinnedJjConfigSkip != null`. It runs under `cargo make test-app`.
  - `[low]` `[patch]` (verification-gap, other) the same missing config guard. — Same patch.
  - `[low]` `[patch]` (verification-gap, other) `ZsGlass`'s docs name `radiusPill` as the toast's only radius. — Patched, both comments.
  - `[low]` `[reject]` (intent-alignment a) a divergent target is named by its change id in a mixed abandon. — Same as the second blind-hunter row.
  - `[low]` `[reject]` (intent-alignment b) the order switches to jj's. — Same as the third blind-hunter row.
  - `[low]` `[reject]` (intent-alignment c) more than 12 lines are cut. — Same as the first edge-case row.
  - `[false]` `[reject]` (intent-alignment d) the change reaches Story 14.50's own toasts (12 lines, corners, design system). — Needed by item 2: the immutable refusal has seven lines and a no-op op restore one more than its summary; a second limit for the written toasts would only add a rule.
  - `[false]` `[reject]` (intent-alignment e) push, fetch and home refusals are unchanged. — The items name `graph_toasts.dart`; those toasts show the rest in a tooltip.
  - `[low]` `[reject]` (intent-alignment f) the rebase's second line names the skipped change. — Same as the first blind-hunter row.
  - `[low]` `[patch]` (intent-alignment g) nothing checks the lines of a caret-diagram refusal. — Patched with the line-limit check above; painting is shown by the immutable refusal.
  - `[false]` `[reject]` (intent-alignment h) the tests start at `model.run`, not at a gesture. — The defect is in what the toast says and paints, which the tests read from the painted control; the gesture only builds the action.
  - `[false]` `[reject]` (intent-alignment i) the CLI's sentences are literals in the tests. — They match abandon.rs:99-109 and rebase.rs:630-635 @ v0.48.0, read in this run.
  - `[false]` `[reject]` (intent-alignment j) a no-op op restore under jj's default summary has only a text test. — The same code paints it; the four-line summary is the harder case.

## Verification

**Commands:**
- `cargo make test-app "test/features/graph/graph_toasts_test.dart;test/features/graph/graph_real_repo_test.dart;test/features/graph/graph_card_menu_test.dart;test/features/shell"` -- expected: all pass
- `cd packages/zanshin_ui && flutter test` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` and `cargo make --allow-private test-ui-analyze` -- expected: no findings
- `dart format --set-exit-if-changed` in `app` and `packages/zanshin_ui` -- expected: exit 0

**Checks run (final tree):**
- `cargo make test-app "test/features/graph/graph_toasts_test.dart;test/features/graph/graph_real_repo_test.dart;test/features/graph/graph_card_menu_test.dart;test/features/shell;test/widgetbook"` -- 815 passed.
- `flutter test` in `packages/zanshin_ui` -- 578 passed.
- `cargo make --allow-private test-dart-analyze` and `test-ui-analyze` -- 0 findings each (three findings in the app along the way, fixed).
- `dart format` over `lib test widgetbook` in `app` and `lib test` in `packages/zanshin_ui` -- 0 changed.
- No Rust, FFI or schema change: no cargo checks, codegen or parity oracle needed. The full gate and the rest of the app's suite were not run (gate rule).
- The design system's CSS was not rendered in a browser.

**Witnesses** (each seen failing without the change):
- `graph_real_repo_test` "an abandon of a hidden commit and a visible change says the CLI's Skipping line, then names only the visible one" -- `Expected: ... Abandoned qptmuonp  Actual: ... Abandoned b5189dacb2 ...` (item 1).
- `graph_real_repo_test` "an abandon of a hidden commit only paints both of the CLI's lines" -- `didExceedMaxLines`: `Expected: false  Actual: <true>` (item 2).
- `graph_real_repo_test` "a rebase of changes already in place paints both of the CLI's lines" -- the same assertion, `Actual: <true>` (item 2).
- `graph_real_repo_test` "an op restore to the current operation paints every line of a four-line op_summary, then "Nothing changed."" -- the same assertion, `Actual: <true>` (item 2).
- `graph_real_repo_test` "jj's refusal to abandon an immutable change paints its text and every line of its hints" -- the same assertion, `Actual: <true>` (item 2).
- `graph_real_repo_test` "a rebase that moves a sibling and leaves its own change in place says the CLI's Skipped line, then what it did" -- `Expected: 'Skipped rebase of 1 commits that were already in place.\n'…  Actual: 'Inserted knqtzzlk after nouxmruy'` (item 3).
- `graph_toasts_test` "Story 10.44: a multi-line refusal shows in mono, its hints one per line after it" -- `Expected: <12>  Actual: <1>`, with `graph_toasts.dart` taken back for the run.
- `graph_toasts_test` "an op restore with a custom op_summary of several lines shows up to twelve, written or not; …" -- `Expected: <12>  Actual: <2>`, in the same run. Its last part (an Undo keeps one line) pins unchanged behaviour.
- `zs_toast_test` "every line of a toast of twelve lines lies inside its rounded corners" -- `Expected: true  Actual: <false>`, "the first line", with `radiusPill`.

## Auto Run Result

Status: built

**Items:**
1. Fixed (4fb6e303fe103d97de1726f7c1764ef12f4b572e). An abandon that skipped hidden revisions names only the changes jj abandoned.
2. Fixed (4fb6e303fe103d97de1726f7c1764ef12f4b572e). The no-op toasts of abandon, rebase and op restore, and refusals of several lines, show all their lines, up to 12. Their text is unchanged. Story 14.50's limit of four lines went up for its own toasts too, because the refusal of an immutable commit has seven; toasts of several lines now have the corners of the one-line pill.
3. Fixed (4fb6e303fe103d97de1726f7c1764ef12f4b572e). A rebase that skipped commits starts with the CLI's "Skipped rebase of {n} commits that were already in place.", also when it moved others.

**Files changed:**
- `app/lib/src/features/graph/graph_toasts.dart` -- `_skipped` for both CLI lines, `_maxLines`, the abandoned ids from jj's result.
- `packages/zanshin_ui/lib/src/controls/zs_toast.dart` -- the corners of a toast of several lines; `packages/zanshin_ui/lib/src/materials/zs_glass.dart` -- its docs.
- `app/test/features/graph/graph_real_repo_test.dart`, `app/test/features/graph/graph_toasts_test.dart`, `packages/zanshin_ui/test/controls/zs_toast_test.dart` -- the witnesses above.
- `app/widgetbook/folders/graph.dart` -- the sample refusal has jj's hints.
- Design system, repo files only: `overlays.css`, `Toast.d.ts`, `Toast.prompt.md`, `readme.md`. Not published.

**Review:** 29 findings. Patched: 4 entries, all low (line-limit checks, the corner test, the config guard, `ZsGlass`'s docs). Deferred: 3 entries from the review and 1 found while testing (the immutable refusal's first line), all in `deferred:`. Rejected: the rest, 5 of them false, each with its reason in the Review Triage Log. Follow-up review recommended: false (high 0, medium 0, low 4 patched).

**Residual risks:**
- A mixed abandon names a divergent target by its change id, and two twins as the same id twice. No gesture in the app abandons more than one id.
- A partly skipped rebase names the dropped change, also when that change is the one left in place.
- The new corners and the seven-line refusal were not looked at in the running app.
