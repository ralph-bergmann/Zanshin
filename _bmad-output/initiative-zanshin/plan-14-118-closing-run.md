---
title: 'Story 14.118 closing run: the text of a refused push goes with the user''s next choice'
type: bugfix
ticket: ''
created: '2026-12-16'
status: built
baseline_revision: '5b1fdf75843d224afa886e8e2afd4b1c8bfd19b6'
route: oneshot
route_source: auto
risk: low
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context: []
warnings: [oversized]
deferred:
  - summary: >-
      After a Retry in the leave sheet that could not push, every later Retry of the Push window's push does nothing.
    evidence: |-
      replanFailed() sets _result and _pushError to null before it knows whether Push can run. When the dry runs then
      fail, it answers false, SyncModel._pushAgain pushes nothing and the sheet shows the old failure again. The next
      Retry finds neither field set and returns at the first check, also once the window could push again. Reproduced
      with a throwaway test at model level: refused push, Retry while the dry runs fail, dry runs work again
      (canPush is true), Retry: expected one push, got none. The user can still push in the Push window itself. Older
      than this run, which does not change replanFailed(). The fix must cover the partial push (_result) too, which
      reports through onPushed before it is cleared. Needs no product decision.
    location: >-
      app/lib/src/features/sync/push_sheet_model.dart, replanFailed
    severity: low
    resolved: >-
      2026-12-16 — handed on (Ralph): Bug 14.121, item 1.
---

<intent-contract>

## Intent

**Problem:** One item Story 14.118 deferred. After jj refused a push, its text stays at the top of the Push window until the next push, also when the user has changed the command since and the new command's dry run has passed. The window then shows a refusal that is no longer about the command it would run.

**Approach:** jj's text goes as soon as the user changes what the window would push: a remote, a row, a bulk mode, the change, its name or an Allow. A fix-it that landed takes it away too, as it changes the same command. The text stays when the command changes by itself: the plans after an early push, a reload of the remotes, a new operation in the graph. The leave sheet's Retry works as before: it pushes what the window shows, also after the user made another choice there.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

Also never: any other item than this one; clearing the text whenever the command changes; publishing to claude.ai (Ralph's, after the loop).

</intent-contract>

## Implementation Notes

Oneshot: one flag and one small method in `PushSheetModel`, a few lines in the design system's text, and the tests.

- Item 1 verified by reading: in `push_sheet_model.dart` only `push()` and `replanFailed()` set `_pushError` to null, and the window shows `pushError` whenever it is set.
- `replanFailed()` reads the same field to see whether there is a push to run again. Clearing it on a choice alone would leave the leave sheet's Retry without effect once the user changed something in the window, so the model must keep that fact apart from the text.
- `SyncModel._followSheetPush` reads `pushError` only as the push ends, before any choice, so it needs no change.
- `_pushErrorOutdated` hides the text (`pushError` is then null) and `_pushError` stays for `replanFailed()`. Each choice sets it through `_chose()`; `toggleRemote` and `_fix` set it themselves, as they plan again instead of checking the command. A first version set `_pushError` to null and kept a second flag for Retry; it put `push()` one line over the analyzer's limit and needed more lines.
- A fix-it that fails leaves the text, because it changed nothing. The Fetch fix-it counts as landed even when the fetch failed: the project's toast reports that failure, and the sheet does not hear of it.
- Why a fix-it takes the text away: it changes the repository, not the command, so the reason the Approach gives is wrong. An early push can be refused for the very row the fix-it repairs, and jj's text would then stay although its cause is gone.
- A tap on the bulk chip that is already on is a choice too and takes the text away, although the command stays the same.
- The review found that the new rule could lose the focus. The note goes from the top in the same frame in which a choice can remove a note at the bottom. Flutter then built the rows and the change row anew, and a checkbox or the name field lost the focus. Both now have a key.
- Files: `push_sheet_model.dart`, `push_sheet.dart` (the two keys); tests in `push_sheet_test.dart`, `push_sheet_model_test.dart`, `push_sheet_real_worker_test.dart` and `leave_sheet_model_test.dart`; design system text in `PushDialog.prompt.md` and a dated line in `readme.md` (nothing to bundle).

## Plan Change Log

## Review Triage Log

### 2026-12-16 — Review pass
- verdicts: 37 findings — high 0, medium 2, low 31, false 4, maybe-false 0
- findings:
  - Blind hunter:
    - `[low]` `[reject]` The text also goes when the choice leaves the command as it is (the bulk chip that is already on, an Allow no sent row needs) — true. The rule "any choice" is the item's own wording, the next push shows the text again, and a compare of commands adds state for a rare tap.
    - `[low]` `[patch]` A Fetch fix-it takes the text away although the fetch failed, while the texts say "worked" and "landed" — true: `SyncModel.fetch` catches its failures. The getter's comment and the design system now say what happens. A change in the code would need `ProjectFetch` to report success.
    - `[low]` `[reject]` A choice also hides a network, a Track or an unknown error — true. The text is about the last push, whatever its kind; telling the kinds apart adds a rule the user cannot see, and the next push says it again.
    - `[low]` `[reject]` The rows move up under the pointer when the note goes — true. The item asks for the note to go; keeping its place would add state. Named under residual risk.
    - `[low]` `[patch]` The plan's reason for the fix-it is wrong, and the fix-it test asserts no command — the test now asserts the command and "Checked with --dry-run". The right reason is in the Implementation Notes, as the intent contract is read-only.
    - `[low]` `[reject]` A fetch in the project window leaves the text, the Fetch fix-it takes it away — true. The first is no choice in the Push window, the second is. The design system names both cases.
    - `[low]` `[patch]` No test shows that the text stays when only the window plans again — test added (a fetch in the project window).
    - `[low]` `[patch]` The Retry test does not show that the window's text is gone before Retry — assertion added.
    - `[low]` `[reject]` Allow off, Rename mine and Fetch have no test with a refused push — true. Allow off ends in the same line as Allow on, and the fix-its all run through `_fix`, which two tests cover.
    - `[low]` `[patch]` The comment on `_pushErrorOutdated` does not match how it is set — rewritten: a choice or a fix-it came after the refusal.
    - `[false]` `[reject]` The plan's checks have no results — about the plan file; they are written at Finalize.
    - `[false]` `[reject]` The plan is not linked to the story and its deferred item has no `resolved:` — about the plan files; the intent forbids resuming the story's plan, and the loop closes its items.
    - `[low]` `[patch]` "Goes with the next choice" can be read in two ways — now "disappears at the user's next choice", with the list of choices.
  - Edge case hunter:
    - `[medium]` `[patch]` One choice can take the refusal above and a note below the rows away in one frame; the rows are then built anew and the checkbox the user is on loses the focus — real, seen in a test. `_Rows` has a key now.
    - `[medium]` `[patch]` The same with the change's name: the letters after the first one are lost — real, seen in a test. `_ChangeRow` has a key now.
    - `[low]` `[reject]` The rows move under the pointer — the blind hunter's fourth finding.
    - `[low]` `[patch]` A Fetch fix-it whose fetch failed or never started — the blind hunter's second finding.
    - `[low]` `[patch]` A fix-it that lands while the remotes are read again leaves the text until the read ends — real, seen in a test. The flag is now set before the sheet notifies.
    - `[low]` `[reject]` A choice that changes nothing — the blind hunter's first finding.
    - `[low]` `[reject]` The plan's claim that a fix-it changes the same command is wrong — true, and about the plan file only; the Implementation Notes give the right reason.
    - `[low]` `[defer]` After a Retry that could not push, every later Retry does nothing — real, reproduced with a throwaway test. Older than this run, and the intent limits the run to its item.
  - Verification gaps:
    - `[low]` `[patch]` No test holds the text when `replan()` runs after a refused push — the blind hunter's seventh finding.
    - `[low]` `[patch]` Other finding: a failed Fetch fix-it takes the text away — the blind hunter's second finding.
  - Intent alignment:
    - `[low]` `[reject]` The text goes at the choice, not once the new dry run has passed — true, and the reading chosen: the text is about the push before the choice, and the new dry run shows its own error.
    - `[low]` `[reject]` A choice that changes nothing, or a tick taken back, hides the text too — the blind hunter's first finding.
    - `[low]` `[patch]` The fix-its go beyond the item, and the class comment names only the choice — the comment names both now.
    - `[low]` `[patch]` The design system says "worked" where a failed fetch counts too — the blind hunter's second finding.
    - `[low]` `[reject]` The same fetch has two results — the blind hunter's sixth finding.
    - `[low]` `[reject]` After a choice the leave sheet still shows the old refusal — true. The item is the text at the top of the Push window; the leave sheet says why the push it lists failed.
    - `[low]` `[patch]` The moment between the choice and the dry run's answer is not asserted — the six choice tests hold the dry run and look for the note then.
    - `[low]` `[patch]` A refused early push and then a choice is not asserted — assertion added to the existing early-push test.
    - `[low]` `[patch]` The real-worker test runs the scenario but does not look for the note — assertion added.
    - `[low]` `[patch]` No new test shows that the text stays by itself — the blind hunter's seventh finding.
    - `[low]` `[reject]` Of the fix-its only "Bring it in" is tested — the blind hunter's ninth finding.
    - `[low]` `[reject]` Retry after a choice is tested at model level, with one kind of choice — true. Retry reads `_pushError`, which no choice touches, and the leave sheet's button calls the same `retry()`.
    - `[false]` `[reject]` No `## Auto Run Result` yet — about the plan file; written at Finalize.
    - `[false]` `[reject]` No outcomes of the checks yet — about the plan file; written at Finalize.

## Verification

**Commands:**
- `cargo make test-app test/features/sync` -- expected: pass
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `dart format --set-exit-if-changed --line-length 120` on the changed Dart files -- expected: nothing changed
- `flutter test test/design/ds_bundle_test.dart` in `packages/zanshin_ui` -- expected: pass (the design system's text changed)

**Witnesses:**

Seen failing before the change, in `app/test/features/sync/push_sheet_test.dart`, group "jj's text of a refused push". In each one the new command and "Checked with --dry-run" were already right, and the assertion on the note failed: `Expected: no matching candidates`, `Actual: … <Found 1 widget with a semantics identifier named "push-error"`.

- `another remote chosen takes it away, and the new command is checked`
- `a row chosen takes it away, and the new command is checked`
- `a bulk mode chosen takes it away, and the new command is checked`
- `Allow chosen takes it away, and the new command is checked`
- `the change chosen takes it away, and the new command is checked`
- `the change's name chosen takes it away, and the new command is checked`
- `a fix-it that lands takes it away`

Added in the review and seen failing before their fix:

- `a row ticked with Space takes it away and keeps the focus: Space again unticks it` (same group), without the key: `Expected: 'jj git push --bookmark main'`, `Actual: 'jj git push --remote origin --bookmark main --bookmark fresh'`. The focus had jumped to a remote chip.
- `the first letter of a name takes it away, and the field takes the next one` (same group), without the key: `Expected: 'jj git push --bookmark main --named po=@'`, `Actual: 'jj git push --bookmark main --named p=@'`.
- `a fix-it that lands while the remotes are read again takes a refused push's text away at once` (`app/test/features/sync/push_sheet_model_test.dart`), with the flag set after the sheet notified: `Expected: null`, `Actual: ZanshinFfiException(jj.git_push_failed: hung up)`.

Assertions added to tests that were there before, each seen failing with the change taken back for one run (`pushError` returned `_pushError` again):

- `Push before the check answers, to a bookmark name that exists: jj's refusal stands over the dry run's rows, and another name makes the window usable again` (`app/test/features/sync/push_sheet_real_worker_test.dart`, real worker): `Expected: no matching candidates`, `Actual: … <Found 1 widget with a semantics identifier named "push-error"`.
- `jj refuses an early push: its text stands over the dry runs' rows, and the window is usable` (`push_sheet_test.dart`): the same failure.

In that run the six choice tests failed on the same line while the new dry run was still out.

Guards against a wrong fix, each seen failing with that wrong fix in place:

- `a fetch in the project window, after which the window plans again, leaves it` (`push_sheet_test.dart`), with the flag set in `replan()`: `Expected: exactly one matching candidate`, `Actual: … <Found 0 widgets with text containing No luck`.
- `Retry after jj refused the push and the user made another choice in the Push window pushes that choice` (`app/test/features/sync/leave_sheet_model_test.dart`), with `_pushError` itself set to null on a choice: `Expected: ['jj git push --tracked']`, `Actual: []`.
- The text stays when the command changes by itself, with the text cleared in `_changed()`: five existing tests failed, among them `during a push that jj refuses: the push goes where it showed, then the window shows upstream` and `jj refuses an early push: its text stands over the dry runs' rows, and the window is usable`.

`a fix-it that fails leaves it` passed before the change too; it fixes the limit of the new rule. The stand-ins needed no correction: the dry runs of the fix-it test drop `docs` once it is tracked, as jj does when both sides are then equal.

**Results** (with the final code):

- `cargo make test-app test/features/sync`: 575 passed
- `cargo make test-app test/l10n test/architecture`: 11 passed
- `cargo make --allow-private test-dart-analyze`: 0 findings
- `dart format --set-exit-if-changed --line-length 120` on `lib/src/features/sync` and `test/features/sync`: 0 changed
- `flutter test test/design/ds_bundle_test.dart` in `packages/zanshin_ui`: 2 passed
- Not run: the full gate, by the gate rule; Rust checks and the parity oracle, because no Rust file and no jj verb changed; the app itself, so the window was checked by widget tests only.

## Auto Run Result

Status: built

**Items:**
1. Fixed (`1aa2fe9d0f4c888b7445ca77e492427525897c3f`): jj's text of a refused push disappears at the user's next choice in the Push window.

**Summary:** The fault was there as described. Each choice in the window (a remote, a row, a bulk chip, the change, its name, Allow) now hides the text at once, and so does a fix-it that ended without an error on its row. The text stays when only the preview reads again: after the refusal, a fetch in the project window or a new operation. The model keeps the refusal itself, so the leave sheet's Retry still works after a choice and pushes what the window shows then. The review found one fault the new rule exposed: a checkbox or the name field could lose the focus when the notes above and below the rows went in one frame. That is fixed in the same commit.

**Files changed:**
- `app/lib/src/features/sync/push_sheet_model.dart` -- the flag that hides the text, set by each choice and by a fix-it.
- `app/lib/src/features/sync/push_sheet.dart` -- keys on the rows and the change row, so they keep the focus.
- `app/test/features/sync/push_sheet_test.dart` -- the choices, the fix-it, the focus, the typing and the fetch, in the window.
- `app/test/features/sync/push_sheet_model_test.dart` -- a fix-it while the remotes are read again.
- `app/test/features/sync/push_sheet_real_worker_test.dart` -- the note is gone after another name, against a real worker.
- `app/test/features/sync/leave_sheet_model_test.dart` -- Retry after another choice.
- `_bmad-output/implementation-artifacts/design_system/components/push/PushDialog.prompt.md` and `readme.md` -- the rule and its dated line.

**Review:** four lenses, 37 findings. Patched: 18 findings in twelve entries. The medium one is the lost focus. The low ones are the flag set too late during a reload, four comments or texts (the Fetch fix-it, "goes with", the flag's comment, the class comment) and six gaps in the tests (the fix-it's command, the fetch in the project window, the window before Retry, the moment before the dry run answers, the early push, the real worker). Deferred: one finding, low. Rejected: 18, each with its reason in the Review Triage Log: choices that change nothing (3), the rows that move up (2), the plan file's state (5), the two results of a fetch (2), fix-its and Allow off without their own test (2), other kinds of errors, the moment at which the text goes, the leave sheet's own text, and Retry tested at model level. Follow-up review recommended: false (patched entries: high 0, medium 1, low 11).

**Deferred findings:** one, and it needs no decision from Ralph. After a Retry in the leave sheet that could not push, every later Retry does nothing (low, older than this run).

**Residual risk:** when the note goes, the rows below it move up, so a quick second click can hit another row; the footer shows the command at once. The Fetch fix-it hides the text also when the fetch failed; the project's toast reports that failure. The design system's change is in the repo only; publishing it is Ralph's.
