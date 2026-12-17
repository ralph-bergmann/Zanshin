---
title: "Story 14.126 closing run: the Push window's note says git's error text once"
type: bugfix
ticket: ''
created: '2026-12-17'
status: built
baseline_revision: 'e0c9e437d61745b6239fd611bfb1ec8a020d8c3b'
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
warnings: []
deferred:
  - summary: >-
      When git fails at a remote, the Push window's note has an empty line between git's text and "The push stopped at …".
    evidence: |-
      jj keeps the last line break of git's text ("External git program failed:\n" and what git wrote), and `_DoneNote`
      joins its lines with another one. Seen in a picture of the note with such a text, from a widget test. Older than
      Story 14.126. The message without its last line break would do; `_gitReason` in
      `app/lib/src/features/sync/sync_model.dart` does that for a check.
    location: >-
      app/lib/src/features/sync/push_sheet.dart, _DoneNote
    severity: low
    resolved: >-
      2026-12-17 — handed on (Ralph): Bug 14.128, item 1.
  - summary: >-
      When a push stops at the second of two remotes, the note says "origin already got their refs." of one remote.
    evidence: |-
      The string `pushSheetStoppedAt` in `app/lib/l10n/app_en.arb` has no singular, and the note fills in one name or
      several. With two remotes, the usual case, it is always one. Older than Story 14.126. A plural on the number of
      remotes, as `pushStopped` has it, would do.
    location: >-
      app/lib/l10n/app_en.arb, pushSheetStoppedAt
    severity: low
    resolved: >-
      2026-12-17 — handed on (Ralph): Bug 14.128, item 2.
---

<intent-contract>

## Intent

**Problem:** One item Story 14.126 deferred. When git fails at a remote, the note above the results of a push in the Push window shows git's error text twice: as the push's failure and again as the remote's error.

**Approach:** The note shows jj's failure text with its hint, where the push stopped, and what jj recorded. It no longer adds the remote's error, because that is the same text. The tests' push answers follow the same rule, so that they can show the defect.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Also never: publishing to claude.ai (Ralph's, after the loop); a change of what the bridge answers; any other change of Story 14.126's code.

</intent-contract>

## Implementation Notes

Oneshot: one line goes from `_DoneNote` in `app/lib/src/features/sync/push_sheet.dart`; the rest is tests and their stand-in.

- The item is real, read in the code. `push_remotes` (`crates/zanshin-jj/src/push.rs`) stores `failure.message` as the remote's error and returns the same `failure`.
- The two texts differ in one case only: a cancel that killed git, where the failure says "Cancelled" and the remote keeps git's text. The note never shows that case. After the user's Stop it has its own words, and any other cancel comes from the closing project, whose window is gone. So the line can go without a condition.
- `PushRemote.error` stays on the wire: the note and `reachedRemotes` read from it at which remote the push stopped.
- The design system says the same already (`PushDialog.prompt.md`: "In the app jj's own words, and where the push stopped, stand in place of the first sentence"). It needs no change.
- `pushResult` in `app/test/helpers/fake_remote_sync.dart` lets a test give the remote another text than the failure, and every caller does. That hid the defect. It takes `stoppedAt`, the remote's name, in place of `errors`, and gives that remote the failure's text.
- With the corrected stand-in, two older tests of `push_two_remotes_test.dart` show the defect too. Their expected texts had the failure and the remote's error as two lines.
- Added after the review: the real-worker test runs for both places where the push can stop, the first remote and the second. Two answers in `push_sheet_model_test.dart` no longer say that jj recorded a push that git stopped, because jj never does.

Files: `app/lib/src/features/sync/push_sheet.dart`, `app/test/helpers/fake_remote_sync.dart`, `app/test/conformance/remote_sync_conformance_test.dart`, and in `app/test/features/sync/` `push_sheet_real_worker_test.dart`, `push_two_remotes_test.dart`, `push_sheet_test.dart` and `push_sheet_model_test.dart`.

## Plan Change Log

## Review Triage Log

### 2026-12-17 — Review pass

The lenses got the diff without this plan file, because only the edge-case lens may see it.

- verdicts: 25 findings — high 0, medium 0, low 19, false 6, maybe-false 0
- findings (blind-hunter):
  - `[low]` `[patch]` The comment says that the remote's error is always the failure's message — after a cancel that killed git it is not. The comment names the cancel now, and that the note does not show it.
  - `[low]` `[reject]` No API doc states the rule the note relies on — the conformance case states it and fails if the bridge changes it.
  - `[low]` `[reject]` The Rust test only checks that the remote has an error — the conformance case compares the two texts of the real worker; a second place for the same check adds nothing.
  - `[low]` `[patch]` No test has the note for a push that stops at its first remote — the real-worker test runs for origin and for upstream now, both seen failing first.
  - `[low]` `[reject]` The test "a partial push with nothing exported…" uses `contains` and would pass with the text twice — it is about the Undo sentence and the remote's name; four other tests compare the whole note.
  - `[low]` `[patch]` Two answers in `push_sheet_model_test.dart` are recorded although git stopped the push — jj records nothing then. The flag is gone from both.
  - `[low]` `[reject]` `pushResult` takes a `stoppedAt` without a failure, or one that is no remote — the first crashes at once, and no caller does either; checks for it would be more code than they save.
  - `[low]` `[reject]` Four answers in `sync_model_test.dart` have a push error but no remote with an error — older than this run, and jj has such answers too, when recording the push fails. Those tests read the failure's text only.
  - `[false]` `[reject]` The stand-in's side of the conformance case cannot fail — it failed against the old stand-in, which is what the case is for. The real side checks the bridge.
  - `[low]` `[reject]` After `breakOrigin` the stand-in fails a dry run too — no case plans after it.
  - `[low]` `[defer]` git's text ends with a line break, so the note has an empty line before "The push stopped at …" — real and older than this run; the intent allows no other item.
  - `[low]` `[reject]` No test has a hint together with a stopped push — the hint's line and its place did not change.
  - `[low]` `[defer]` "origin already got their refs." is wrong for one remote — real and older than this run; the intent allows no other item.
  - `[low]` `[reject]` The new test builds the path of the remote's folder itself — one use, in the file that defines the folder.
  - `[low]` `[patch]` The name of the conformance case is hard to read — it is "git fails at a remote: that remote's error is the text of the push's failure" now.
- findings (edge-case-hunter):
  - `[false]` `[reject]` After a cancel without the user's Stop the note would lose git's text — no window shows that note: such a cancel comes from `dispose` only, and the window is gone then.
  - `[low]` `[reject]` `pushResult` takes a `stoppedAt` that does not fit — see the seventh finding.
  - `[low]` `[reject]` After `breakOrigin` the stand-in fails a dry run too — see the tenth finding.
  - `[low]` `[patch]` The comment's claim holds for push errors only — the same defect as the first finding, the same fix.
- findings (verification-gap): none
- findings (intent-alignment):
  - `[false]` `[reject]` The stand-in's side of the conformance case is true by construction — see the ninth finding.
  - `[false]` `[reject]` The real side of the conformance case pushes to origin only — the real-worker test covers two remotes.
  - `[low]` `[reject]` The `push_sheet_test.dart` case reads the note with `contains` — see the fifth finding.
  - `[false]` `[reject]` The intent does not say which of the two texts stays — the design system does: jj's own words come first.
  - `[low]` `[reject]` No Rust test pins that the texts are equal — see the third finding.
  - `[false]` `[reject]` The plan has no witnesses, outcomes or result yet — the plan was not finished when the lens read it; this names no defect in the code.

## Verification

**Commands:**
- `cargo make test-app test/features/sync` -- expected: all pass, the new test among them
- `cargo make test-app test/conformance/remote_sync_conformance_test.dart` -- expected: all pass, the new case on both sides
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `dart format --set-exit-if-changed` on the touched Dart files -- expected: no change

**Manual checks (if no CLI):**
- A picture of the Push window after git failed at a remote, from a temporary widget test: the note has git's text once

**Verification notes** (2026-12-17, on the final code):

- `cargo make test-app test/features/sync` -- 724 passed
- `cargo make test-app test/conformance/remote_sync_conformance_test.dart` -- 99 passed
- `cargo make test-app test/widgetbook` -- 693 passed
- `cargo make --allow-private test-dart-analyze` -- 0 findings
- `dart format --set-exit-if-changed` on the seven Dart files -- no change
- Pictures before and after the change, from a temporary widget test (taken out again), Night only, as no colour changes: before, git's three lines stand twice and the results start below the visible part of a window 420 high; after, they stand once and the first result is in view
- No Rust, FFI, schema, string or design system file changed. The full gate was not run (gate rule)

**Witnesses:**

- `push_sheet_real_worker_test.dart`, "git fails at origin: the note has the error text once, then where the push stopped", and the same for upstream (real worker, two remotes, one of them deleted): expected `… No remote got its refs.\nNothing was recorded.`, the note had `Could not find repository at '…/origin.git'` again before "Nothing was recorded.". For upstream the same after `… origin already got their refs.`. Upstream ran red before the change; after the review both ran red with the old line put back
- `push_two_remotes_test.dart`, "one of two pushes does not succeed", "the first: the second does not run, …" and "the second: what the first one sent is recorded, …", with the corrected stand-in: expected `Could not resolve host\nThe push stopped at upstream. origin already got their refs.\nNothing was recorded.`, the note had `Could not resolve host` again before the last line; the second test the same with `The push stopped at origin.`
- `remote_sync_conformance_test.dart`, "git fails at a remote: that remote's error is the text of the push's failure", against the old stand-in: expected `(false, Could not find repository at '/srv/origin.git')`, got `(false, Could not resolve host)`. The real worker passed from the start

## Auto Run Result

Status: built

**Summary:** The one item is fixed. The review found two older flaws of the same note, which are deferred.

1. git's error text twice in the Push window's note: **fixed** (e10f4071124523b5eab081acce3a762c9efa9d77). The note shows jj's failure text with its hint, where the push stopped, and what jj recorded. It no longer adds the remote's error, which is the same text.

**Files changed:**

- `app/lib/src/features/sync/push_sheet.dart` -- the note without the remote's error
- `app/test/helpers/fake_remote_sync.dart` -- `pushResult` takes the remote where git failed and gives it the failure's text
- `app/test/conformance/remote_sync_conformance_test.dart` -- the new case, for the stand-in and the real worker
- `app/test/features/sync/push_sheet_real_worker_test.dart` -- the new test, for both remotes
- `app/test/features/sync/push_two_remotes_test.dart`, `push_sheet_test.dart`, `push_sheet_model_test.dart` -- push answers as the bridge gives them, and the note's text

**Review:** 25 findings. Patched: 5 findings in 4 entries, all low (the comment, a test for the first remote, two impossible answers, the name of a test). Deferred: 2, both low and older than this run (the empty line after git's text; "their refs" for one remote). Rejected: 18, with their reasons in the triage log (the rule in the API docs; a second check in Rust, twice; `contains` in an older test, twice; checks in `pushResult`, twice; four answers in `sync_model_test.dart`; the stand-in's side of the conformance case, twice; dry runs after `breakOrigin`, twice; a hint with a stopped push; the folder path in a test; a cancel that no window shows; the one remote in the conformance case; which text stays; the unfinished plan).

**Follow-up review:** not recommended. No patched entry was above low.

**Verification:** see the verification notes above. Sync tests (724), conformance (99), catalogue (693), analyze and format are green. The full gate and the coverage were not run (gate rule of the loop); no Rust changed.

**Residual risks:**

- Nobody has looked at the window in the real app; the pictures come from a widget test with the real fonts.
