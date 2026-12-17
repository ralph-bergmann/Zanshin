---
title: "In a low window the Config file page's editor springs back smoothly from the end of its text"
type: bugfix # feature | bugfix | refactor | chore
ticket: '127' # the entry id from the ticket tree, or the story file's stem when the entry has no id; empty outside it
created: '2026-12-17'
status: done
baseline_revision: '5514a3262d8876d6229e3a27b6b532260273ff13' # the commit the work starts from, set before any code change
route: oneshot # oneshot | full — set by step-02
route_source: auto # pinned | auto — set with route by step-02
risk: low # low | medium | high — set by step-02; a CI process can read it to decide how much review the change gets
review: thorough # none | quick | thorough — set by step-04
review_source: pinned # pinned | auto — set with review by step-04
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment] # ids of the lenses launched, set by step-04
review_loop_iteration: 0 # incremented by step-04 before each review loopback
followup_review_recommended: false # set by step-04 at Finalize — true if the LLM decided another review pass is worthwhile
context:
  - _bmad-output/project-context.md
warnings: [oversized]
deferred: # append-only machine-readable deferred review findings; each item carries summary/evidence and optional location/severity
  - summary: >-
      Flutter asks for a layout of every text field at every rebuild on macOS, and no Flutter issue says so; the
      workaround's comment has no link.
    evidence: |-
      `RenderEditable` stores `TextScaler.linear(1)` for the system's scaler of factor 1. Its setter compares
      `linear == system`, which is false, while `TextPainter`'s setter compares the other way round, finds them equal and
      keeps the old one. So each rebuild calls `markNeedsLayout`. A search of Flutter's tracker on 2026-12-17 found no
      report. project-context.md asks for the issue link in a comment on such a workaround. Opening an issue is public
      and therefore Ralph's decision; the comment gets the link then, and the workaround can go once Flutter has a fix.
    location: >-
      app/lib/src/features/settings/settings_config_file_page.dart, _EditorField
    severity: low
    resolved: >-
      2026-12-17 — fixed: Ralph reported it as flutter/flutter#198906, and the workaround's comment has the link. The
      reproduction is in `stuff/text-scaler-layout-repro/`.
---

<intent-contract>

## Intent

**Traces:** R20

**Problem:** On the Mac a list scrolled past its end springs back smoothly. In a low Settings window the editor of the Config file page jumps most of the way back within one frame (89 px, then 23), at the end of the text and at its start. Nothing is lost, but the window looks unsteady.

**Approach:** A rebuild of the editor's text field no longer asks for a layout, because a layout is what puts the text back to its end. The editor then springs back at every window height as it does in a high window.

**Acceptance:**

- BUG-01: WHEN a trackpad gesture leaves the text past its end, the overscroll shall rise to at most one peak and then fall to 0.
- BUG-02: While the overscroll falls, it shall lose at most a quarter of its peak from one frame to the next at 60 Hz.
- BUG-03: BUG-01 and BUG-02 shall hold at the start of the text too.
- BUG-04: BUG-01 to BUG-03 shall hold at every window height, with and without jj's refusal below the editor.
- BUG-05: WHEN the test suite runs, new regression tests shall fail without the fix and pass across affected cases.
- BUG-06: IF the reproduction passes on current code, THEN the implementer shall record proof in the run's result.

## Boundaries & Constraints

**Always:**

- Must not change: at the end of the text the page scrolls on, and a flick rolls on into the page (Story 14.125).
- Must not change: while the page can scroll on, the editor does not bounce.
- Must not change: the editor's text, caret, selection and undo history during a scroll.
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**

- Out of scope: the bounce of the page itself and of other lists; a change to Flutter. If only Flutter can fix the cause, the app avoids the case, and the result says so.
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

</intent-contract>

## Implementation Notes

Oneshot: about eight lines in `app/lib/src/features/settings/settings_config_file_page.dart`; the rest is tests in `app/test/features/settings/settings_config_file_page_test.dart`, about 110 lines.

**What starts the rebuild** (found with a temporary widget test before this plan, removed again): the mouse pointer. It rests over the editor while two fingers scroll. Once the bounce has moved the text out from under it, `TextField`'s `MouseRegion` reports the exit, and the field rebuilds; when the text is back under the pointer, it rebuilds again. Two rebuilds, two jumps, and then a small second bounce, as in the ticket's numbers. Without a mouse pointer the bounce is smooth in the same test, which is why the tests of Story 14.125 did not see it: their trackpad gestures came without one. In a low window the editor is 124 px high and the text moves by about 90, so the pointer is nearly always in reach. In a high window it happens too, with the pointer near the end of the text.

**Why a rebuild jumps:**

1. `RenderEditable` keeps its text scaler as `TextScaler.linear(1)` when it gets one that equals no scaling. Its setter then compares `linear == system`, which is false in that direction, so every rebuild asks for a layout (`rendering/editable.dart`, `painting/text_scaler.dart`).
2. `SingleChildScrollView`'s render object puts a position past the end back to the end whenever it is laid out.

Both are Flutter's. The app avoids the first: above the text field stands a `MediaQuery` with the same scale as a linear scaler, which equals itself in both directions.

**Tried and not taken:** a `CustomScrollView` in place of the editor's vertical `SingleChildScrollView`. It keeps its position in a layout, so the vertical bounce was smooth. The sideways scroll has the same jump from the same cause, at every window height, and cannot be a sliver scroll view, because it stands in unbounded height. The text scaler cures both.

**As built:**

- `_EditorField` puts the `MediaQuery` directly above its `TextField`. The gutter, the measuring of the text and everything else on the page keep the system's scaler.
- The helpers `trackpad` and `flick` of the page's tests now rest the mouse pointer where the fingers scroll, as on a Mac. So the tests of Story 14.125 that use them run with a pointer too, with unchanged expectations. "a flick at the end of the text rolls the page as far as a flick beside the well" makes its own gesture and has none. The test file of the baseline, with its old helpers, passes with the fix as well.
- `expectSmoothBounce` reads where the first character of the text is painted, in every frame after the lift, and checks BUG-01 and BUG-02 on that.
- Added after the review: each test removes its mouse pointers at its end, and `expectSmoothBounce` stops after 300 frames (5 seconds).
- The fix takes away the needless layout only. When something really changes the editor's layout during the bounce, which takes about half a second, `SingleChildScrollView` still goes back to the end. See the residual risks.
- The sideways scroll is not in the ticket by name. It is the same editor, the same cause and the same line of code, so it has its tests here.

## Plan Change Log

## Review Triage Log

### 2026-12-17 — Review pass

- verdicts: 29 findings — high 0, medium 0, low 23, false 6, maybe-false 0
- findings (intent-alignment, verification-gap, blind-hunter, edge-case-hunter):
  - `[low]` `[reject]` The fixed app was not measured while running — true. The ticket's table names widget tests as the check, and the cause is proven there. Named under the residual risks.
  - `[low]` `[reject]` No test compares a low window with a high one — true. All three sizes meet the same two limits, which is how the ticket says "the same".
  - `[low]` `[reject]` Heights between 420 and 740 are not tested — true. The cause does not depend on the height, and the three sizes cover a page that scrolls, one that fits and the ticket's high window.
  - `[low]` `[reject]` A real layout during the bounce still makes the text jump — true, read in `RenderEditable` and `SingleChildScrollView`. It takes a refusal, a notice, new text or a resize within half a second after the lift. The cure is another kind of scroll view. Named under the residual risks.
  - `[low]` `[reject]` The plan contradicts two statements of the ticket without saying so — no defect in the code. The result names both now.
  - `[low]` `[reject]` No record that the tests fail without the fix — no defect in the code. The witnesses stand under Verification now.
  - `[low]` `[reject]` The helpers of the 14.125 tests now place a mouse pointer, so their input changed — true and wanted. The baseline's test file passes with the fix, unchanged (74 tests).
  - `[false]` `[reject]` No new test reads text, caret, selection and undo history during a scroll — the change sets the text scaler of the field and nothing that these depend on. The page's tests for them pass.
  - `[false]` `[reject]` No test at another text size, where gutter and editor could differ — the app cannot get there: Flutter's macOS engine always reports the text scale 1.0 (`FlutterEngine.mm`).
  - `[low]` `[reject]` The plan has no list of witnesses and no outcomes of the checks — no defect in the code. Both are there now.
  - `[low]` `[reject]` The plan has no list of witnesses (second report) — as above.
  - `[low]` `[defer]` The comment at the workaround has no link to a Flutter issue, as project-context.md asks for — true. A search of Flutter's tracker found none. Opening one is public, so it is Ralph's decision.
  - `[false]` `[reject]` No test at a text scale other than 1 — as above, the app cannot get there.
  - `[false]` `[reject]` `scale(1)` is wrong for a scaler that is not linear — such a scaler exists on Android only; on macOS the engine reports 1.0.
  - `[low]` `[reject]` "The tests of Story 14.125 run with a pointer too" is not true for all — a sentence of the plan, corrected.
  - `[low]` `[reject]` The hand-over tests lost their case without a pointer — true. That case runs through the same code and passed with the old helpers; on a Mac there is always a pointer.
  - `[low]` `[patch]` `_pointAt` never removes its mouse pointer — `addTearDown(mouse.removePointer)`, as in the other tests.
  - `[low]` `[patch]` `expectSmoothBounce` can loop without end — it stops after 300 frames and then fails with the list of frames.
  - `[low]` `[patch]` The phase with the fingers down is not read, and the helper's comment is not exact — the ticket asks for the frames after the lift. The comment now says "from the end of [gesture]".
  - `[low]` `[reject]` "Every window height" has gaps (620 × 500, 821 × 841 with a refusal, the notice, sideways at other heights) — as above, the cause does not depend on the height.
  - `[low]` `[reject]` The remaining limit is not written down — it is now, in the notes and under the residual risks.
  - `[false]` `[reject]` The text fields of the other Settings pages jump too — measured with a temporary test: General at 620 × 420, the pointer on a text field, a strong flick at the end of the page. Overscroll 24, 71, 91, 97, 95, 89, 82 … without a jump. Those fields have a fixed size, so their layout does not reach the scroll view.
  - `[low]` `[reject]` The plan contradicts the ticket without saying so (second report) — as above.
  - `[false]` `[reject]` No test for the third "must not change" rule — as above.
  - `[low]` `[reject]` The size of the tests in the plan is wrong — corrected.
  - `[low]` `[reject]` With selected text, the loss of focus during the bounce still makes the text jump — true, read in `ZsTextEditingController.buildTextSpan`: the spans differ with and without focus, which is a real layout. It takes selected text, a flick past the end and ⌘Tab within half a second. Named under the residual risks.
  - `[low]` `[reject]` A refusal, the notice or a resize during the bounce makes the text jump — as above.
  - `[low]` `[patch]` `expectSmoothBounce` can loop without end (second report) — as above.
  - `[low]` `[reject]` The Approach claims more than the fix does: a rebuild can still ask for a layout — true for the two cases above. The intent is read-only; the notes state the limit.

## Verification

**Commands:**
- `cargo make test-app test/features/settings` -- expected: all pass, the hand-over tests of Story 14.125 with unchanged expectations
- `cargo make test-app test/architecture` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `dart format --output=none --set-exit-if-changed app` -- expected: 0 changed

**Verification notes** (2026-12-17, on the final code):

| Check | Outcome |
| --- | --- |
| `cargo make test-app test/features/settings` | 254 passed |
| `cargo make test-app test/features/settings/settings_config_file_page_test.dart`, with the test file of the baseline | 74 passed: the hand-over tests of Story 14.125 pass unchanged |
| `cargo make test-app test/architecture` | 4 passed |
| `cargo make test-app test/app` | 211 passed |
| `cargo make test-app test/l10n` | 7 passed |
| `cargo make test-app test/features/graph/graph_error_real_worker_test.dart` | 18 passed |
| `cargo make --allow-private test-dart-analyze` | 0 findings |
| `dart format --output=none --set-exit-if-changed app` | 0 changed |

Not run: the full gate and the coverage (gate rule), Rust checks (no Rust changed), the app itself.

**Witnesses:** 14 tests in `settings_config_file_page_test.dart`, group "the Config file page and the height of its window". They ran red with the fix taken back and green with it. The numbers are the overscroll per frame in px.

| Test | Failure without the fix |
| --- | --- |
| at 620 × 420 without a refusal the text springs back smoothly from its end | `rising, a strong flick near the end: 18, 0, 0, 23, 0, 0, 2, 3 …` |
| at 620 × 420 with a refusal … from its end | `rising, a strong flick near the end: 18, 0, 0, 23, 0, 0, 2, 3 …` |
| at 620 × 740 without a refusal … from its end | `falling, a strong flick near the end: 24, 0, 0, 23, 0, 0, 2, 3 …` |
| at 620 × 740 with a refusal … from its end | `falling, a strong flick near the end: 23, 0, 0, 23, 0, 0, 2, 3 …` |
| at 821 × 841 without a refusal … from its end | `falling, a strong flick near the end: 25, 0, 0, 23, 0, 0, 2, 3 …` |
| at 620 × 420 without a refusal … from its start | `rising, a strong flick near the start: 18, 0, 0, 23, 0, 0, 2, 3 …` |
| at 620 × 420 with a refusal … from its start | `rising, a strong flick near the start: 18, 0, 0, 23, 0, 0, 2, 3 …` |
| at 620 × 740 without a refusal … from its start | `falling, a strong flick near the start: 24, 0, 0, 23, 0, 0, 2, 3 …` |
| at 620 × 740 with a refusal … from its start | `falling, a strong flick near the start: 23, 0, 0, 23, 0, 0, 2, 3 …` |
| at 821 × 841 without a refusal … from its start | `falling, a strong flick near the start: 25, 0, 0, 23, 0, 0, 2, 3 …` |
| sideways the text springs back smoothly from the end of a long line | `rising, a flick: 39, 25, 25, 48, 25, 25, 27, 28 …` |
| sideways … from the start of a long line | `falling, a flick: 71, 71, 118, 67, 67, 71, 67, 67, 67` |
| the text springs back smoothly while the editor loses the focus | `rising, a flick: 24, 0, 22, 32, 36, 36, 34, 31 …` |
| where the page cannot move further, the trackpad past the end of the text bounces the editor (older, now with a mouse pointer) | `Expected: a value greater than <27.0>, Actual: <7.0>` |

Each of these tests stops at its first failing gesture. In one more run without the fix, the first ten went on after a failure:

- The strong flick, the weak flick and the pull near the end of the text failed in all ten.
- The strong flick with the pointer in the middle of the editor failed at 620 × 420 only. At 620 × 740 and 821 × 841 it was smooth. That is why the jump looked like a fault of low windows.

## Auto Run Result

Status: built

**Summary:** The editor of the Config file page springs back smoothly from both ends of its text, in low and high windows, with and without jj's refusal, and sideways too.

**Cause:** The mouse pointer, which rests over the editor while two fingers scroll. When the bounce moves the text out from under it or back, Flutter's text field rebuilds. Each rebuild asked for a layout, because Flutter takes the system's text scaler for a new one, and a layout puts a scroll view that is past its end back to the end. The editor now hands its text field a linear scaler of the same size, which Flutter recognizes. Only Flutter can fix the cause; the app avoids the case.

**What the ticket has differently:**

- "The pointer's place makes no difference" holds for the place of the fingers' gesture, not for the resting mouse pointer. Without a mouse pointer the same gesture is smooth on the old code.
- "In the higher window it does not happen": it does, when the pointer rests near the end of the text.
- BUG-06 does not apply. The reproduction fails on the old code.

**Files changed:**

- `app/lib/src/features/settings/settings_config_file_page.dart` — the text scaler above the editor's `TextField`, 7 lines besides the indentation.
- `app/test/features/settings/settings_config_file_page_test.dart` — 13 new tests; the trackpad helpers rest a mouse pointer over the editor.

**Review:** 29 findings. Patched: 4 findings in 3 entries, all low (the mouse pointer's removal, a limit for the frame loop, the helper's comment). Deferred: 1, low (Flutter's defect has no issue to link to; opening one is Ralph's decision). Rejected: 24, with their reasons in the triage log (running app not measured; low against high window; heights in between, twice; a real layout during the bounce, in four findings with the loss of focus; the ticket's two statements, twice; witnesses and outcomes, three times; the pointer in the older tests, three times; text, caret and undo, twice; other text sizes, three times; the limit not written down; the other Settings pages; the number of lines).

**Follow-up review:** not recommended. No patched entry was above low.

**Verification:** see the verification notes above. The full gate and the coverage were not run (gate rule of the loop); no Rust changed.

**Residual risks:**

- The text still jumps when something really changes the editor's layout during the half second of the bounce: jj's refusal or the notice about a changed file appears, the window gets another size, or the editor loses the focus while text is selected. Read in the code, not measured. A `CustomScrollView` in place of the editor's vertical scroll view would cure these.
- The fixed app was not run. How the bounce feels under the fingers is for Ralph's app check. The mouse pointer must rest over the text, near its end, else the old code looks smooth too.
