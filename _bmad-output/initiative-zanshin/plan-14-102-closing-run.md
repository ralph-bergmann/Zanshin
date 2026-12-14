---
title: 'Story 14.102 closing run: "does not exist" goes with its project'
type: bugfix
ticket: ''
created: '2026-12-13'
status: built
baseline_revision: '1533c5bfaf76fc07567944ab944db379c5fcc50d'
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
      The message "Clone failed" of a refused clone (the destination is not empty) stays after the user removed the project in that folder from the list.
    evidence: |-
      The `ProjectRefused` branch of `_handle` calls `_note` without a project. `removeProject` and the `ProjectAdded` branch take a failure away only when it names the project, and `_showNotice` drops a pending repair of that same project. A clone that fails any other way names it through `_noteFailed`. `Window.prompt.md` ("Several messages") states the rule for every failure. The fix passes `_session.projectKey(path)` there too, with a widget test: clone into the folder of a listed project, then remove that project. Older than this run.
    location: >-
      app/lib/src/features/projects/projects_window.dart:1026
    severity: low
    resolved: >-
      2026-12-14 — fixed at Ralph's request after the loop: the message names its project. Test: "removing a project
      takes the message of a clone refused for its folder away", seen failing without the change.
---

<intent-contract>

## Intent

**Problem:** One item Story 14.102 deferred. Opening a listed project whose folder is gone shows "‹folder› does not exist." in the Projects window. "Remove from list" takes a failure away only when the failure names the removed project. This message names none, so it stays.

**Approach:** Give the message the project it is about, as a failed open does. It then follows the rules the design system already has for a failure (`Window.prompt.md`, "Several messages"): it goes when its project is removed from the list or when a clone, new repository or conversion of its folder succeeds, and a pending config file repair of the same project stays.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

</intent-contract>

## Implementation Notes

Oneshot: one argument at one call in `app/lib/src/features/projects/projects_window.dart`, plus tests.

- Item 1 verified real. `_handle` notes `ProjectNotARepo(kind: pathNotFound)` without a project; `removeProject` drops the failure only when `_failure?.project == entry.path`.
- The project is `_session.projectKey(path)`, as in `_noteFailed`: "Add directory" can name a listed project by another spelling, and the raw path would not match the entry.
- Naming the project also reaches the other places that read it. Each then does what the design system and `ProjectSession.configFileSaved` already say: a listed clone or creation of that folder takes the message away (`_handle`, `ProjectAdded`), and the pending repair of the same project stays when its folder is gone at the save (`_showNotice`).

## Plan Change Log

## Review Triage Log

### 2026-12-13 — Review pass
- verdicts: 22 findings — high 0, medium 0, low 17, false 5, maybe-false 0
- findings:
  - `[low]` `[reject]` (blind-hunter) An unlisted missing folder named through a symlinked parent keeps its spelled path as the project, so a clone there that is only listed does not match it — real (`canonicalPath` cannot resolve a folder that is gone), but a listed project opened from its row always matches. It needs a symlinked parent, a missing folder and a listing together; before this run the message stayed in every such case. `_noteFailed` has the same limit.
  - `[low]` `[reject]` (blind-hunter) A folder that came back and is listed by a drop of several folders keeps its message — real and older; the design system names only a clone, new repository or conversion, the case is rare, and the fix needs a second kind of failure.
  - `[low]` `[patch]` (blind-hunter) No test removes the project while the kept repair waits behind the "does not exist" message — added a row to 'after the message was … a save opens nothing'. It passes with and without the change and guards the removal.
  - `[false]` `[reject]` (blind-hunter) The kept repair is invisible after a second open by the user and should be dropped — every other failure of the same project without a button keeps it too (`_showNotice` drops only another project's), and the design system says a save of the repaired file opens the project.
  - `[low]` `[reject]` (blind-hunter) The repair test does not check the state between the two saves — the neighbouring tests check the replaced failure, the button and the single report; the last assertion fails if the repair is dropped.
  - `[low]` `[reject]` (blind-hunter) A new repository, a conversion and the Retry are not tested with this message — they read the same field in the same two places, which existing tests cover for a creation and a conversion.
  - `[low]` `[patch]` (blind-hunter) The clone test's name claims the opened case too — renamed to the listed case it runs.
  - `[low]` `[patch]` (blind-hunter) The new tests repeat the "Remove from list" steps — one helper, `remove`, for the new tests and the two older copies in the same group.
  - `[low]` `[reject]` (blind-hunter) `_note` passes an empty list to reach its third parameter — naming the parameters would change calls this item does not need.
  - `[low]` `[defer]` (blind-hunter) A refused clone's "Clone failed" names no project — real and older; the run's intent allows nothing beyond its one item.
  - `[low]` `[reject]` (edge-case-hunter) A symlinked parent, then a listed clone — same as the first finding.
  - `[low]` `[reject]` (edge-case-hunter) A folder that came back, listed by a drop of several — same as the second finding.
  - `[low]` `[reject]` (edge-case-hunter) A project removed while its open is still being checked gets its message afterwards — real and older, also for a failed open. The check takes milliseconds and the removal asks first; the fix adds a guard.
  - `[low]` `[reject]` (edge-case-hunter) The plan's claim about a clone, new repository or conversion fails for a symlinked spelling — same as the first finding.
  - `[low]` `[defer]` (verification-gap) No test removes or converts the folder a clone was refused for, and the message stays there — same entry as the blind hunter's refused clone.
  - `[low]` `[reject]` (verification-gap) `projectKey` cannot resolve symlinks of a folder that is gone — same as the first finding.
  - `[low]` `[reject]` (intent-alignment) The listed creation is tested for a clone only — same as the blind hunter's finding on untested creations.
  - `[false]` `[reject]` (intent-alignment) The repair test calls `configFileSaved` instead of saving in Settings — that call is what Settings makes, and the group's tests all enter there; the message is read from the window.
  - `[false]` `[reject]` (intent-alignment) 'removing another project leaves the message …' passes without the change — intended: it guards against removing too much and is not listed as a witness.
  - `[false]` `[reject]` (intent-alignment) A drop, Open Recent and a repair save are not combined with a removal — all end in the one changed line, and the new row covers the repair save.
  - `[low]` `[reject]` (intent-alignment) The leave sheet's Retry now takes the message about its folder too, untested and not in the plan — the design system says so; the sheet covers the window from the failure to the Retry, so this message can hardly come up there.
  - `[false]` `[reject]` (intent-alignment) No witnesses, check outcomes or result in the plan at review time — about the plan file, and written at Finalize as the workflow orders.

## Verification

**Commands:**
- `cargo make test-app test/features/projects/projects_window_test.dart` -- expected: passes, with the new tests seen failing before the change.
- `cargo make --allow-private test-dart-analyze` -- expected: no finding.
- `dart format --set-exit-if-changed app/lib/src/features/projects/projects_window.dart app/test/features/projects/projects_window_test.dart` -- expected: nothing changed.

**Verification notes:**
- `cargo make test-app test/features/projects/projects_window_test.dart` before the change: the four new cases below fail, everything else passes. The same four fail again with the final tests and the change taken back for one run. With the change: 272 tests passed.
- `cargo make test-app test/features/projects test/app/app_window_coordinator_test.dart`: 535 tests passed after the review patches.
- `cargo make --allow-private test-dart-analyze`: 0 findings.
- `dart format --set-exit-if-changed` on both files: 0 changed.
- Full gate not run, per the loop's gate rule. No Rust file changed.

**Witnesses** (all in `projects_window_test.dart`, group 'a broken config file'):
- 'removing a project whose folder is gone takes its message away, opened from the list': `expect(notice, findsNothing)` — "means one was found but none were expected".
- 'removing a project whose folder is gone takes its message away, added again with another spelling': the same assertion and failure.
- 'a clone that is only listed takes the message that its folder does not exist away': `expect(notice, findsNothing)` — "means one was found but none were expected".
- 'a project whose folder is gone at the save opens at a later save, once the folder is back': `expect(rig.session.current?.path, rig.top)` — expected '…/code/top', actual `<null>`.

Two more new cases pass either way and guard the limits: 'removing another project leaves the message about a folder that is gone', and the row 'replaced by one about its missing folder, which went with the project' of 'after the message was … a save opens nothing'.

## Auto Run Result

Status: built

**Items:**
1. Fixed (`f7dc6df693b610bfa31ff49108797d8a5fabfd1e`): "‹folder› does not exist." goes when its project is removed from the list.

**Summary:** the message names the project it is about, as a failed open does. Two more rules of the design system and `ProjectSession.configFileSaved` now hold for it: it goes when a clone, new repository or conversion of that folder is listed, and a pending config file repair of the same project stays, so a save after the folder is back opens the project.

**Files changed:**
- `app/lib/src/features/projects/projects_window.dart` -- the message about a missing folder passes its project.
- `app/test/features/projects/projects_window_test.dart` -- six new cases and a `remove` helper, which two older tests of the group use too.

**Review:** four lenses, 22 findings. Three were patched, all in the tests: the missing removal case, a test's name, the repeated steps. Two are one deferred entry. Seventeen were rejected, each with its reason in the Review Triage Log: a symlinked parent of a missing folder (four times), a returned folder listed by a drop of several (twice), a removal during a running check, the untested creations (twice) and Retry, the state between two saves, `_note`'s parameters, the kept repair after a second open, the save entry point, the guard test, the entry routes, and the plan's state at review time. Follow-up review recommended: false (patched: high 0, medium 0, low 3).

**Deferred (older than this run, no decision needed from Ralph):** a refused clone's "Clone failed" names no project, so it stays after the project in that folder is removed from the list.

**Residual risk:** for an unlisted missing folder named through a symlinked parent, the message can stay beside the project when a clone into it is only listed; its ✕ takes it away.
