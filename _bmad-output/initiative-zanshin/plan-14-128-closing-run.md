---
title: "Story 14.128 closing run: a failed fetch without an empty line, and a tick that keeps the blocked ref's push in the design system"
type: bugfix
ticket: ''
created: '2026-12-17'
status: built
baseline_revision: 'b0a6c9e2cd9f963f92aca1fb5aa9d2dbffccbd6f'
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
  - .claude/skills/design-artifacts/SKILL.md
warnings: [multiple-goals, oversized]
deferred:
  - summary: >-
      When git fails a fetch or a push, the toast shows only jj's wrapper line, not git's reason: "Git process failed:
      External git program failed:", for a push after "The push failed:".
    evidence: |-
      `ZsToast` draws one line here (`maxLines` 1), and jj puts git's own lines below the wrapper line, so the reason
      shows only in the toast's tooltip. Found by reading, with the text a real worker gives
      (`remote_sync_conformance_test.dart`, "a fetch that fails refuses with jj.network_error"). Older than this run.
      A failed check of the remotes does it better: `_gitReason` leaves the wrapper line out, but it knows only the
      check's wording, without "Git process failed: ".
    location: >-
      app/lib/src/features/sync/sync_model.dart: `_fetchFailedEntry`, `_pushFailedEntry`
    severity: medium
    resolved: >-
      2026-12-18 — handed on (Ralph): Bug 14.130, item 1.
  - summary: >-
      The Push window's notes and the toast of a refused Undo join jj's text and its hints without cutting the line
      break at the end of the text, so an empty line can stand before the hint.
    evidence: |-
      jj's text for a config file that is no TOML ends with a line break and has the hint "Check the config file: …"
      (`packages/zanshin_core/test/worker/error_reports_test.dart`, against a real worker). `_errorText` in
      `push_sheet.dart`, three joins in `push_sheet_model.dart` (`changeRefusal`, the fix-it's error, `_check`) and
      `_newestOperations` in `sync_model.dart` join such a text as it is. Found by reading, older than this run. One
      shared helper would do; `_errorText` in `sync_model.dart` has the cut.
    location: >-
      app/lib/src/features/sync/push_sheet.dart:460, app/lib/src/features/sync/push_sheet_model.dart:276, 1457, 1511,
      app/lib/src/features/sync/sync_model.dart:1408
    severity: low
    resolved: >-
      2026-12-18 — handed on (Ralph): Bug 14.130, item 2.
---

<intent-contract>

## Intent

**Problem:** Two items Story 14.128 deferred.

1. A failed fetch keeps the line break at the end of git's text. The leave sheet shows an empty line before "jj recorded nothing.", the toast's tooltip ends with one, and a text of one line gets a tooltip that only repeats it.
2. In the design system's `PushDialog`, a tick by hand in any row takes a ref out of the push that the default selection sends to one remote while another remote blocks it by name. The app keeps it, and the component's own rule is that a tick changes only its own row.

**Approach:**

1. The fetch's toast and the reason in the leave sheet cut the end of git's text, as the push does since Story 14.128. The line breaks inside the text stay.
2. By hand, a ticked ref goes to every chosen remote that does not block it by name, and its row counts as blocked only if none is left. The component's text no longer names the difference.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Also never: publishing to claude.ai (Ralph's, after the loop); a change of what the bridge answers; a change of what *Tracked* and *All* do in the component; any other change of Story 14.128's code.

</intent-contract>

## Implementation Notes

Oneshot: a few lines in `app/lib/src/features/sync/sync_model.dart` and in `PushDialog.jsx`; the rest is tests, the bundle and the component's text.

**Item 1**
- Real. jj-lib keeps git's last line break in `Git process failed: External git program failed:\n<stderr>`, and `_fetchFailedEntry` and `_failureOf` joined it as it was.
- `_errorText` in `sync_model.dart` cuts the end of jj's text and adds the hints. The fetch's toast, its tooltip and `_failureOf` use it. `_failureOf` also serves a push that throws, so the toast of such a push uses it too (from the review): otherwise the toast and the leave sheet would differ for one error.
- Such a push never carries git's text, but jj's text for a config file that is no TOML ends with a line break as well and comes with a hint. The other places that join jj's text without the cut are older and not part of the item; they are deferred.
- Surprise: a failed fetch words its first line differently from a failed check. The check has the bridge's own `External git program failed:`, the fetch jj-lib's `Git process failed: ` before it. The conformance test's new fetch case showed it. The stand-in got `gitFetchRefusal` for the fetch, and `gitRefusal` stays the check's.
- `breakOrigin` in the conformance test deleted origin's folder. A fetch and a push then answer with jj's own text, which has no line break at its end, so the real side now gets a repository that git itself refuses.

**Item 2**
- Real, and wider than a tick: every push by name lost the ref. A tick in another row did it, so did `@`, and so did a refused row, which keeps the mode from running. It also hit a ref that moves on origin, not only one that is new there.
- What the app does in each of these cases was read with a temporary probe in `push_two_remotes_test.dart` (removed): the ref stays ticked and goes to origin alone, also after upstream is chosen off and on again. Once unticked, it is off and disabled.
- `zsPicked` in `PushDialog.jsx` now answers `refusal` beside `goes`: a ref that the mode or `created` sends somewhere, while another chosen remote blocks it by name, counts only the remotes that do not block it. `PushDialog` and `PushDialog.command` both ask it, so the row and the command can't differ. By name it goes to every other chosen remote that has it, as any row does and as the app's `_toCustom` says (from the review: the first version left a third remote out).
- `zsSecond` lost its `early` switch: every caller now means the same rule, and who must leave a blocked row out says so with `zsBars`.
- `created` now also carries where such a ref goes (`fix@origin`), also while the blocking remote is not chosen. A new prop was not needed: it already held the new ones.
- *Tracked* and *All* still leave such a row out, and a tick after them does too. `PushDialog.prompt.md` still says so.
- Nothing was published to claude.ai.

## Plan Change Log

## Review Triage Log

### 2026-12-17 — Review pass
- verdicts: 31 findings — high 0, medium 1, low 24, false 6, maybe-false 0
- findings (blind-hunter):
  - `[low]` `[patch]` With three chosen remotes a kept ref skips a remote that would take it — true, and against the app's `_toCustom` ("where the mode only leaves it out, it goes there too"). `goes` now leaves out only the remote that blocks the ref; new render check with three remotes.
  - `[low]` `[patch]` *All* and *Tracked* send a blocked ref where the owner has no `onBulk` — true for a ref that is new on origin and conflicted on upstream: `pickBulk` handed out `fix@origin`. It now leaves out a ref that a remote blocks; new render check.
  - `[low]` `[reject]` In the preview the footer can name a push to the remote that blocks the ref — true while the early rows do not know *behind* or *diverged*, until the dry run answers. It was so before for any ref ticked by hand when such a remote is chosen. No owner in the repo passes such rows; the fix needs a third state, "unknown".
  - `[low]` `[reject]` The blocking remote off and on again loses the tick while its relation is unknown — true only if it is switched back before the dry run answers, or if the owner drops what it knew of an unchosen remote. Same third state; keeping every entry instead could create a ref on a remote unasked after a fetch.
  - `[low]` `[patch]` After a tick by hand nothing says why the blocked remote gets nothing — true, but the preselection shows the same line, and a note that came with the tick would move rows. The app's line keeps *diverged*; `PushDialog.prompt.md` now names this difference.
  - `[low]` `[reject]` Unticking the kept row moves the rows below it — true and as before this run: the note of a blocked row comes with the block. The rule on moving rows is about a tick in another row.
  - `[low]` `[patch]` Texts contradict the new behaviour — true in three places: "can't be ticked again" (only while the blocking remote is chosen), "also goes to a remote that the mode left out", and the readme's push section. All three corrected. Renaming `created` is not worth a new prop.
  - `[low]` `[patch]` The render checks leave out *behind*, a tag, the value of `onCreated`, and no card shows the state — *behind* now stands in one of the three cases. A tag shares its key with the checks of `v2`, `onCreated` shows in what the next tick does, and a card per state is more than the item needs.
  - `[medium]` `[defer]` The failed fetch's toast shows only the wrapper line — true and older than this run: the toast draws one line, and git's reason is on the next ones. The push's toast has the same flaw.
  - `[low]` `[patch]` The trim holds at only some of the same joins — true. jj's text for a config file that is no TOML ends with a line break too, and a push can throw it: its toast now uses `_errorText` like its reason in the leave sheet, with a test. The other joins are older and go to the deferred entry.
  - `[low]` `[patch]` No test has a line break at the end and a hint — true: cutting the joined text instead would pass. "a failure with hints …" now has both.
  - `[low]` `[reject]` The conformance test no longer covers a remote whose folder is gone — true for the check; for a fetch it never did. The case is about the shape of git's text, and the push case keeps its meaning. A third kind of broken remote would need a switch on both sides.
- findings (edge-case-hunter):
  - `[low]` `[reject]` Preview: the early row of upstream has no `untracked` yet — same as the blind hunter's third finding.
  - `[low]` `[reject]` Upstream added while its relation is unknown — same as the blind hunter's fourth finding.
  - `[low]` `[patch]` Three chosen remotes: the third has the ref, outside the default — same as the first finding, fixed there.
  - `[low]` `[reject]` The kept ref itself waits for Allow when another row is ticked; Allow then leaves it blocked — true, and as before this run. It needs a refused commit, a blocking remote and this order of clicks at once, and the fix a second kind of entry.
  - `[low]` `[patch]` The blocking remote's note, actions and pill are missing on a kept row — same as the blind hunter's fifth finding.
  - `[low]` `[patch]` Claim "goes to every chosen remote that does not block it by name" — the code did not do it; same as the first finding, fixed there.
  - `[false]` `[reject]` Claim "its row counts as blocked only if none is left" — the sentence is about a ticked ref, and holds. An unticked one is blocked as in the app, which the probe showed (off and disabled).
- findings (verification-gap):
  - `[low]` `[patch]` No fetch test combines a text that ends with a line break and a hint — same as the blind hunter's eleventh finding, fixed there.
  - `[low]` `[patch]` The plan's reason for leaving the toast of a push that throws is incomplete — true; fixed with the blind hunter's tenth finding. The joins outside the item are deferred.
  - `[low]` `[reject]` A blocked ref loses its tick if a remote is chosen off and on again during the preview — same as the blind hunter's fourth finding.
- findings (intent-alignment):
  - `[false]` `[reject]` The toast test calls `fetch()` and reads the tooltip's text, not a click and a bubble — the defect is in the text that the model gives the toast, and the test reads it from the widget, as its neighbours do.
  - `[low]` `[patch]` A push that throws has two texts for one error, and the changed way has no test — same as the blind hunter's tenth finding.
  - `[low]` `[reject]` `breakOrigin` changed for both sides, so the push case runs against another failure — same as the blind hunter's twelfth finding.
  - `[false]` `[reject]` The evidence of item 2 lies outside the gate — the design system has no other checks of behaviour, and its skill asks for these after each change of a component.
  - `[low]` `[reject]` No test of the app holds the parity for `@`, a refused row and the remote off and on — true, but the app did not change here, and its tests cover a tick in another row for a new, a moved and a conflicted ref.
  - `[low]` `[patch]` The checks leave out *behind* and a tag — same as the blind hunter's eighth finding.
  - `[false]` `[reject]` The fix depends on an owner that keeps `created` — `PushDialog.d.ts` asks for that. The UI kit has no refs per remote, so nothing can be blocked there.
  - `[false]` `[reject]` The plan's approach describes a looser rule than the code — same as the edge-case hunter's last finding.
  - `[false]` `[reject]` The plan has no witnesses, outcomes and result yet — it was read during the review; they follow below.

## Verification

**Commands:**
- `cargo make test-app test/features/sync` -- expected: all pass, the new tests among them
- `cargo make test-app test/conformance/remote_sync_conformance_test.dart` -- expected: all pass, the new case on both sides
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `dart format --set-exit-if-changed` on the touched Dart files -- expected: no change
- `flutter test test/design/ds_bundle_test.dart` in `packages/zanshin_ui` -- expected: all pass, no stale hash
- `bundle_check.js` and the render checks in headless Chromium (`.claude/skills/design-artifacts/SKILL.md`, section E) -- expected: `differing 0, stale hashes 0`; `0 failed`, the new checks among them

**Verification notes** (2026-12-17, on the final code):
- `cargo make test-app test/features/sync test/conformance/remote_sync_conformance_test.dart`: 849 passed, the conformance cases on the stand-in and on the real worker.
- `cargo make --allow-private test-dart-analyze`: 0 findings.
- `dart format --set-exit-if-changed` on the five Dart files: no change.
- `flutter test test/design/ds_bundle_test.dart` in `packages/zanshin_ui`: 2 passed.
- `bundle_check.js` on `design-system-preview`: `PushDialog.jsx` identical, `blocks 78, differing 0, stale hashes 0`.
- Render checks in headless Chromium: `render checks: 448 passed, 0 failed` (418 before). Afterwards one missing space in `render_check.js` was added.
- No Rust changed, so there were no cargo checks, no codegen and no oracle. The full gate and the coverage were not run (gate rule of the loop).

**Witnesses:**
- `sync_model_test.dart`, "git fails a fetch and says nothing: the toast and its tooltip end with the text's last line": expected `(Git process failed: External git program failed:, null)`, got the text with a line break twice, so the tooltip repeated it.
- `sync_model_test.dart`, "git fails a fetch and says two lines: …": expected the text and the tooltip to end with `fatal: Could not read`, both ended with a line break.
- `sync_model_test.dart`, "a failure with hints shows jj's text, then each hint, and keeps Retry" (its text now ends with a line break): expected `Config error\nCheck the config file: …`, got `Config error\n\nCheck the config file: …`.
- `sync_model_test.dart`, "a thrown refusal: false and jj's text; a stale refusal shows no toast" (same): expected `The push failed: x\nh1\nh2`, got `The push failed: x\n\nh1\nh2`.
- `leave_sheet_host_test.dart`, "git's text of a failed fetch ends with a line break: the reason ends with its last line": expected `…fatal: Could not read` before `jj recorded nothing.`, got `…fatal: Could not read\n`.
- `remote_sync_conformance_test.dart`, "a fetch that fails refuses with jj.network_error: a wrapper line, then git's own lines": shows what the code relies on, no change of behaviour. Red on the stand-in first (`Actual: <null>`, its fetch did not fail), then on the real worker with the stand-in's wording (`Expected: 'External git program failed:'`, `Actual: 'Git process failed: External git program failed:'`).
- `render_check.js`, step "Push, a ref of the preselection that another remote blocks by name", without the change: 18 failures, six for each of the three kinds of ref (the second one was *diverged* then; it is *behind* since the review). For example "new, diverged, a tick in another row leaves it there: got [false,true,["will not be pushed","diverged"],["jj git push --bookmark main"]], want [true,false,["will create a new bookmark","not sent"],["jj git push --bookmark main","jj git push --remote origin --bookmark fix"]]". The same for the remote off and on, `@`, a refused row, the moved rows and the way back to `jj git push`.
- Same step, on the first version of the fix: "All leaves it out too where the owner keeps no mode: got [true,…], want [false,…]" and "by hand it goes to every other remote that has it, as any row does: got … `--remote origin --bookmark fix`, want … `--remote origin --remote backup --bookmark fix`".

## Auto Run Result

Status: built

**Summary:** Both items were real and are fixed. The review found two flaws in the first version of item 2, which are fixed too, and two older flaws of the app, which are deferred.

**Items:**
1. A failed fetch keeps the line break at the end of git's text — **fixed** (300e7757). The toast, its tooltip and the reason in the leave sheet end with git's last line, and a text of one line gets no tooltip. The toast of a push that throws has the same rule.
2. A tick by hand takes a ref out of the design system's push that another remote blocks by name — **fixed** (300e7757). The ref stays ticked and goes to every chosen remote but the one that blocks it: after a tick in another row, beside `@`, beside a refused row, and after the other remote was off and on again. Repo files only; publishing to claude.ai is Ralph's.

**Files changed:**
- `app/lib/src/features/sync/sync_model.dart`: `_errorText`, used by the fetch's toast, the push's toast for a thrown error and the leave sheet's reason
- `app/test/features/sync/sync_model_test.dart`, `app/test/features/sync/leave_sheet_host_test.dart`: the tests of item 1
- `app/test/conformance/remote_sync_conformance_test.dart`, `app/test/helpers/fake_remote_sync.dart`: what a failed fetch says, on both sides; `gitFetchRefusal`
- `components/push/PushDialog.jsx`, `.d.ts`, `.prompt.md`, `_ds_bundle.js`, `readme.md` in `_bmad-output/implementation-artifacts/design_system/`: the rule of item 2 and its texts
- `.claude/skills/design-artifacts/render_check.js`, `SKILL.md`: 30 new render checks and their number

**Review:** 31 findings. Patched: 14 findings in 6 entries, all low (a third remote; *All* without `onBulk`; the texts, with the app's other pill; *behind* in the checks; the toast of a push that throws; a test with a line break and a hint). Deferred: 1 finding and what is left of a patched one, both older than this run (the fetch's and the push's toast show only jj's wrapper line; the other joins without the cut). Rejected: 16, with their reasons in the triage log (the relation still unknown in the preview, five times; the note that moves rows on unticking; a missing folder in the conformance test, twice; Allow after a tick; what a ticked ref means, twice; the toast test's level; checks outside the gate; no app test for the parity; an owner without `created`; the unfinished plan).

**Follow-up review:** not recommended. No patched entry was above low.

**Verification:** see the verification notes above. Sync and conformance tests (849), analyze, format, the bundle test, the bundle check and the render checks (448) are green.

**Residual risks:**
- In the component, before the dry runs have answered, the footer can name a push of a moving ref to a remote that will turn out to block it. It was so before for a ref ticked by hand; no page in the repo shows such rows.
- The gate does not run the render checks, so a later change of `PushDialog` must run them by hand.
