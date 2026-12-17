---
title: "Story 14.122 closing run: the Push window's rows keep their height when the dry runs answer, the render checks run without the Browser pane"
type: bugfix
ticket: ''
created: '2026-12-17'
status: built
baseline_revision: '4c257f28b49e5717f1356660e02e73418338af92'
route: oneshot
route_source: auto
risk: low
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - _bmad-output/project-context.md
warnings: [multiple-goals]
deferred: []
---

<intent-contract>

## Intent

**Problem:** Two items Story 14.122 deferred. (1) When the dry runs' rows replace the early rows of the Push window, a line with a pill, such as "not sent", is about 2 px taller than its early line, so the rows below it move. (2) The design system's render checks fail at random while the Browser pane is hidden, and `.claude/skills/design-artifacts/SKILL.md`, section E, neither says so nor names another way to run them.

**Approach:** (1) The pill takes the line height of the ids beside it, so a line is as tall as its early line, with or without a pill. (2) Section E says that the pane must be in view, and names one command that runs the same checks in headless Chromium, for every run whose pane is hidden. The command must give the same result each time; the one the item proposes (with virtual time) does not.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Also never: publishing to claude.ai (Ralph's, after the loop); a change of what the render checks check; any other change of Story 14.122's code.

</intent-contract>

## Implementation Notes

Oneshot: one style in `app/lib/src/features/sync/push_sheet.dart`, one widget test, a small page and two passages in `.claude/skills/design-artifacts/`.

- Item 1 verified real by reading. `_RemoteLine` draws the pill in `ZsType.body` at 11 px, whose line height is 1.55 (17.05 px). The ids beside it and the whole `_EarlyLine` use `ZsType.id` at 11 px, line height 1.35 (14.85 px). The row is as tall as its tallest text, so each line with a pill is 2.2 px taller than its early line. `ZsType.meta` is the sans role with 11 px and 1.35.
- The design system has no such step: `.zs-push-dest` has a fixed least height of 22 px, above the pill's 20 px. The render check "Push: no row moves" compares the early states only, not the rows that replace them.
- Item 2 verified real on 2026-12-17. With the pane hidden, its page drew no frame in 109 of 139 seconds, while `document.visibilityState` still said `visible`.
- The way the item proposes fails at random too: `--virtual-time-budget=900000` gave 5 green runs of 19 on unchanged files (12 of them with `--run-all-compositor-stages-before-draw`), the others 1 to 3 failures, all in the checks of the drop menu. With virtual time the clock does not wait for the frames: `settled` races a frame against `wait(2000)`, and the wait wins at once. In real time the same browser gave `327 passed, 0 failed` in 237 s.

Decisions:

- Item 1: the pill uses `ZsType.meta`, so every pill ("not sent", "refused", "behind", "diverged", "skipped" and the ones after a push) has the line height of the ids. Nothing is added to `_EarlyLine`: giving every early line 2 px more would make every row without a pill shrink when the dry runs answer.
- Item 2: the headless way needs a page that runs the script and prints its report. It is a file of its own in the skill folder, `render_check.html`, so that the command in `SKILL.md` is complete. Two things in it are not obvious and have a comment: the `<base>` comes after the script, because the script lies beside the page and everything else comes from the preview server; and an iframe with an open document holds the page's load event, at which `--dump-dom` prints. `--timeout` ends a run that hangs.
- Added after the review: the pill's weight. Its style asked for weight 500 but kept the font axis at 400, so every pill was drawn regular. The design system wants 500 (`.zs-push-kind`), and the line is rewritten here anyway, so it sets both now, as the other styles do.
- `render_check.js` changes only in its comments. The race in `settled` stays: the pane needs it, and real time does not lose it.

Files: `app/lib/src/features/sync/push_sheet.dart`, `app/test/features/sync/push_sheet_test.dart`, `.claude/skills/design-artifacts/SKILL.md`, `render_check.js` (comments) and `render_check.html` (new) beside it.

## Plan Change Log

## Review Triage Log

### 2026-12-17 — Review pass

The lenses got the diff without this plan file, because only the edge-case lens may see it.

- verdicts: 22 findings — high 0, medium 0, low 18, false 4, maybe-false 0
- findings (blind-hunter):
  - `[low]` `[patch]` The pill's weight 500 is never drawn — real and older than this run: the style kept the font axis at 400. The line is rewritten here, so it sets both now, seen failing first.
  - `[low]` `[patch]` The new test does not check its "before" state — it expects the early rows by name now, before the dry runs answer.
  - `[low]` `[reject]` The test covers one pill in one layout — one style draws every pill, so a second case would show the same line again.
  - `[low]` `[reject]` The `chromium_headless_shell-*` glob is fragile — with two versions the browser refuses at once with "Multiple targets are not supported." (tried), with none the shell says "no matches found". Both are loud, and one version is cached.
  - `[low]` `[patch]` The condition comes after the instruction, and covers only the moment of pasting — the instruction names the pane itself now, and the pane must stay in view until the report is there.
  - `[low]` `[patch]` The comment on `settled` contradicts the new text — it says "one frame a second at best" now.
  - `[low]` `[patch]` How to read a headless run is not fully described — `SKILL.md` says that the exit code tells nothing about failed checks. That `<` comes out as `&lt;` stays unsaid: it is readable.
  - `[low]` `[reject]` The preconditions are incomplete (the preview server, unpkg) — `SKILL.md` says to start the server; without it the report says `FAIL Failed to fetch` at once (tried). The pane needs unpkg as well, and a script that does not load is a `FAIL cannot load …` line of its own.
- findings (edge-case-hunter):
  - `[low]` `[patch]` The pill keeps the font axis at 400 — the same defect as the first finding, the same fix.
  - `[low]` `[patch]` A `render_check.js` with a syntax error makes the run wait nine minutes — real for whoever edits the script. The page releases its load event in a `finally` now; a broken script ends the run in half a second, and the console line names the error (tried).
  - `[low]` `[reject]` Several cached versions — see the fourth finding.
  - `[low]` `[patch]` The pane gets hidden during the run — the same defect as the fifth finding, the same fix.
- findings (verification-gap, both under "Other findings"; it filed no gap):
  - `[low]` `[patch]` The pill may render at weight 400 — the same defect as the first finding, the same fix.
  - `[low]` `[reject]` The glob with two cached versions — see the fourth finding.
- findings (intent-alignment):
  - `[low]` `[patch]` The test opens the window with both remotes, while the item names a change of the remotes — the test taps the second remote now.
  - `[low]` `[reject]` The other pills and the rows after a push get the new height without a test — see the third finding.
  - `[false]` `[reject]` The item says virtual time gave 327 passed, the diff says it fails at random — both hold: the item rests on one run, this run made 19, and 5 of them were green too.
  - `[low]` `[reject]` Nothing in the repo exercises the new command — the render checks are outside the gate by design; a step of four minutes that needs a browser and the network does not belong there.
  - `[false]` `[reject]` The new page is more than the item's "or" asks for — the way that the item names is "a page that runs `render_check.js` and writes its report into the document"; this is that page.
  - `[low]` `[patch]` `render_check.js` holds two descriptions of a hidden pane — the same defect as the sixth finding, the same fix.
  - `[false]` `[reject]` The plan has no witnesses, outcomes or result yet — the plan was not finished when the lens read it; this names no defect in the code.
  - `[false]` `[reject]` The plan claims a render check covers the design system's side of item 1 — true of the plan only; the note is corrected. The 22 px in `push.css` hold.

## Verification

**Commands:**
- `cargo make test-app test/features/sync` -- expected: all pass, the new test among them
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `dart format --set-exit-if-changed` on the two touched Dart files -- expected: no change
- the headless command from `SKILL.md`, more than once -- expected: `render checks: 327 passed, 0 failed` each time

**Manual checks (if no CLI):**
- Pictures of the Push window with two remotes (Night and Paper) before and after the dry runs answer, from a temporary widget test: the pill stands on the line of the ids, and no row moves

**Verification notes** (2026-12-17, on the final code):

- `cargo make test-app test/features/sync` -- 626 passed
- `cargo make test-app test/widgetbook` -- 687 passed
- `cargo make --allow-private test-dart-analyze` -- 0 findings
- `dart format --set-exit-if-changed` on the two Dart files -- no change
- The headless command of `SKILL.md` in real time -- `327 passed, 0 failed` in four of four runs, about 237 s each; the first from a scratch page of the same kind, the last one with the final files. Without the preview server: `FAIL Failed to fetch`, `0 passed, 1 failed`. With a broken script: `did not end` after 0.5 s, the syntax error in the console lines. With `--timeout=20000`: `did not end` after 20 s
- The same checks with `--virtual-time-budget=900000` -- 14 of 19 runs failed, 1 to 3 checks each
- Pictures from a temporary widget test (taken out again), Night only, as no colour changes: the pill stands on the line of the ids in weight 500, and no row moves between the two states
- No Rust, FFI, schema or design system file changed. The full gate was not run (gate rule)

**Witnesses:** `app/test/features/sync/push_sheet_test.dart`, group "before the first dry runs answer"

- "the line of a remote that has the ref already gets "not sent" with the dry runs; no row moves", the rows: `expect(rects(), before)` failed with `Rect.fromLTRB(62.0, 159.0, 578.0, 229.0)` instead of `Rect.fromLTRB(62.0, 159.0, 578.0, 227.0)`, first without the change, then again with the test's final text and the old line height put back
- The same test, the weight: expected `FontVariation('wght', 500.0)`, got `FontVariation('wght', 400.0)`
- Item 2 changes documentation and a tool page, no behaviour of the app. Its runs above stand in for a test

## Auto Run Result

Status: built

**Summary:** Both items are fixed, none is rejected or deferred.

1. "Not sent" lines 2 px taller than their early lines: **fixed** (9f116322b56c4f7f189dfc08e9eb8e68e87c7a10). The pill of a remote's line has the line height of the ids, so no row moves when the dry runs' rows come. The pill also has the weight 500 that its style asked for and never got.
2. Render checks that fail at random in a hidden Browser pane: **fixed** (d6579aea5c8b965a75d42d3a40366253375bb896). Section E of `SKILL.md` says that the pane must be in view, and names a command that runs the checks in headless Chromium. It is not the command the item proposes: that one fails at random too, because virtual time does not wait for the frames. In real time it takes about four minutes and was green in four of four runs.

**Files changed:**

- `app/lib/src/features/sync/push_sheet.dart` -- the pill's style
- `app/test/features/sync/push_sheet_test.dart` -- the new test
- `.claude/skills/design-artifacts/SKILL.md` -- section E: where and how to run the render checks
- `.claude/skills/design-artifacts/render_check.html` -- new: runs `render_check.js` in headless Chromium and prints its report
- `.claude/skills/design-artifacts/render_check.js` -- two comments

**Review:** 22 findings. Patched: 11 findings in 7 entries, all low (the pill's weight, two gaps in the test, three passages of the documentation, the page's wait after a script error). Deferred: none. Rejected: 11, with their reasons in the triage log (one pill tested instead of all; the version glob, three times; server and network as preconditions; the other pills' height; no gate step for the command; three claims that do not hold; the unfinished plan).

**Follow-up review:** not recommended. No patched entry was above low.

**Verification:** see the verification notes above. Sync tests (626), catalogue (687), analyze and format are green. The full gate and the coverage were not run (gate rule of the loop); no Rust changed.

**Residual risks:**

- The headless command needs the headless shell in Playwright's cache and the network (React and Babel come from unpkg, as in the pane). Nothing in the gate notices when one of them is gone.
- Nobody has looked at the window in the real app; the rows' positions come from a widget test with the real fonts.
