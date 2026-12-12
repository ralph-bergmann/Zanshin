---
title: 'A failure note in the Projects window looks like an error [fix] [UI]'
type: bugfix
ticket: '82'
created: '2026-12-12'
status: built
baseline_revision: 'eafa9e872c7dd4b8a5ba965002637a27d1554681'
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
      The note "Clone failed" stays while the next clone runs, after that clone is cancelled, and after it succeeded
      but was only listed.
    evidence: |-
      `_startClone` never clears `_notice`, `_handle` returns at once for `ProjectSwitchCancelled`, and its
      `ProjectAdded` case only selects the project. Only an open (`_opened`), another failure, the ✕ or a removed
      project replaces the note. After a refused clone the form keeps its input, so correcting the destination and
      pressing Clone again shows the old failure above the running clone. When that clone ends while an added folder
      is being checked or its offer shows, it is only listed and the red note stays although the clone worked. The
      note behaved this way before it got the error look; now it is easier to mistake for a current failure. Read in
      the code, not reproduced in a test.
    location: >-
      app/lib/src/features/projects/projects_window.dart (`_startClone`, `_handle`)
    severity: medium
    resolved: >-
      2026-12-12 — fixed (plan-14-82-closing-run, commit ad28387b): starting a clone, also by Retry, takes the note of an earlier failed clone away.
---

<intent-contract>

## Intent

**Traces:** R3

**Problem:** The Projects window reports a failed clone, open, init or convert, and a missing folder, in a note that looks like any other line of the window, so the failure is easy to miss.

**Approach:** The note knows whether it reports a failure. A failure shows the alert icon before its title, the icon and the title in `--rem`, on `--rem-bg`. A success with warnings keeps today's neutral look. The note's place, text, ✕, "Open config file" and what VoiceOver reads stay as they are, and so does the clone form's input after a refused clone. The repo-kept design system describes the look. Not in this story: an error at the destination field, and cloning into a folder that is not empty.

## Boundaries & Constraints

**Always:** Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour
gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then
make the change. Where a test comes after its change, take the change back for one run of that test and put
it back. The test runs at the level of the defect: a widget test taps or types into the control and reads
the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with
arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in
for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests
under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no
behaviour (a refactoring, comments, documents) says so there in one line.

**Never:** Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`,
`cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This
overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this
run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or
`--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run
`--test it <module>::` to select one former test file) for every touched crate and its dependents'
affected tests, `cargo clippy -p <crate>
--all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema
changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a
jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each
touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for
`packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test
that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for
`app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on
every finding.
Coverage is not measured here: still add the tests a new or changed line needs. Record every
check you ran and its outcome under the plan's verification notes.

</intent-contract>

## Implementation Notes

- Oneshot: one flag on the note, its look in two private widgets, and documents; well under 100 lines of product code in one file.
- `app/lib/src/features/projects/projects_window.dart`: `_Notice` got `failed`. `_note`, which only failures use, sets it; `_opened`, the only source of a success with warnings, does not. `_NoticeBlock` draws the fill and the icon, `_NoticeText` the title's colour.
- The icon stands left of the whole text, so jj's lines start under the title and not under the icon. jj's lines keep `--text-muted`.
- VoiceOver: `ZanshinIcon` adds no semantics. The existing test "a conversion that fails with a diagram of jj's" compares the note's whole label and stays green.
- `app/widgetbook/`: new use case "Failed clone". The demo's clone now refuses a folder that is not empty, as jj does.
- Design system: `components/window/Window.prompt.md` (the look) and `readme.md` (Sync entry). Not published; publishing is Ralph's.

## Plan Change Log

## Review Triage Log

### 2026-12-12 — Review pass
- verdicts: 20 findings — high 0, medium 4, low 9, false 7, maybe-false 0 (blind hunter 9, edge cases 4, verification gap 0, intent alignment 7 divergences)
- findings:
  - `[medium]` `[defer]` Blind: the red failure stays up while the retry runs — real: `_startClone` never clears `_notice`. It did the same before this change, and the story changes the look only.
  - `[medium]` `[defer]` Blind: the red failure stays after a clone that worked but was only listed — real: the `ProjectAdded` case does not touch `_notice`. Same root cause, also there before.
  - `[false]` `[reject]` Blind: the red title on the red fill is below 4.5:1 on paper — the finding took `canvasBase` as the ground. The window's ground is `flBgSolid` #FFFDFA (`zs_window_fill.dart`): 4.58:1 on paper, 4.9:1 at night (calculated).
  - `[low]` `[reject]` Blind: the icon's box repeats the title's line height — both read the same two constants, and the tightened test fails when they drift. A shared style would add structure for one use.
  - `[low]` `[patch]` Blind: the alignment test is too loose — the test now compares the icon's centre with the centre of the title's first line, within 0.5 px. The long path of the missing folder covers a title that wraps.
  - `[low]` `[patch]` Blind: parts of the look have no test — the colour of jj's text on a failure is now checked. The rest is rejected: failures from outside the window and those with "Open config file" go through the same `_note`, and neutral in paper and a change of notes read the same flag.
  - `[low]` `[reject]` Blind: the catalogue has no success with warnings and no test for "Failed clone" — the neutral look is unchanged and has widget tests; the use case was checked by eye in both themes. A demo warning would be more code for a state nobody asked to review.
  - `[low]` `[patch]` Blind: the demo clones into a file, which jj refuses — the demo now refuses a file too.
  - `[low]` `[patch]` Blind: the description of the look contradicts itself or is hard to read — the comment of `_NoticeBlock` now states the title's colour per case, and the sentence in `Window.prompt.md` is simpler. `_note` keeps its name; its comment says that it notes a failure.
  - `[medium]` `[defer]` Edge: the note stays after a retry that was only listed — same entry as the first two.
  - `[medium]` `[defer]` Edge: the note stays while the clone is sent again, and after its cancel — same entry.
  - `[low]` `[reject]` Edge: an unreadable folder as the demo's destination throws a `FileSystemException` — catalogue only, needs a hand-typed unreadable path, and the fix adds a catch for it.
  - `[low]` `[patch]` Edge: the demo clones into a file — same entry as the blind hunter's.
  - `[false]` `[reject]` Intent: no single test joins jj's refusal and the red note — both halves are covered: the real worker's refusal code in `worker_project_repos_test.dart`, and the same code through the real session and window here.
  - `[false]` `[reject]` Intent: readability is not shown in the diff — the plan records the screenshots in both themes; the contrast is above 4.5:1.
  - `[low]` `[reject]` Intent: the red look is not asserted for opens from outside the window and for notes with "Open config file" — both go through `_handle` and `_note`; the catalogue's "Broken config file" was checked by eye.
  - `[false]` `[reject]` Intent: the leave sheet's failure keeps its look — requirement 2 speaks of "a note".
  - `[false]` `[reject]` Intent: no test opens a project with warnings — a plain open has none (`ProjectOpened.warnings` is "empty for an open"), so the tests use the three successes that have them.
  - `[false]` `[reject]` Intent: the neutral note is mostly transient in the app — true before as well; requirement 3 asks that it stays as it is.
  - `[false]` `[reject]` Intent: "seen failing" is not visible in the diff — it is recorded under Witnesses.

## Verification

**Commands:**
- `cargo make test-app test/features/projects/projects_window_test.dart` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `dart format --set-exit-if-changed` on the touched Dart files of `app` -- expected: nothing changed

**Manual checks (if no CLI):**
- The catalogue's Projects window after a clone into a folder that holds a repository, in the light and the dark theme (Marionette screenshots): the note is red and its text stays readable.

**Witnesses** (`app/test/features/projects/projects_window_test.dart`, group "the note's look"):
- "‹case› shows as an error, night / paper", 12 tests: a clone into a folder that is not empty, a clone, an open, an init and a conversion that failed, a folder that does not exist. Seen failing before the change: `Expected: exactly one matching candidate`, `Actual: … Found 0 widgets` for the alert icon.
- "a refused clone keeps the URL and the destination as typed". Failed before the change on the alert icon. The kept input itself is today's behaviour.
- "a project cloned / created / converted with warnings shows no error" keeps today's look. Seen failing with the flag set for a success: `Expected: no matching candidates`, `Actual: … Found 1 widget` for the alert icon.
- The refusal itself against a real worker: the existing test "a clone into a non-empty target is refused with jj.destination_not_empty" (`worker_project_repos_test.dart`).

**Checks run:**
- `cargo make test-app test/features/projects test/widgetbook test/l10n test/architecture test/features/home`: 1124 passed, before and after the review's patches.
- `cargo make --allow-private test-dart-analyze`: 0 findings.
- `dart format --output=none --set-exit-if-changed lib test widgetbook` in `app`: 0 changed.
- Catalogue with Marionette: "Failed clone" in night and paper, "Broken config file" in paper. Icon and title are red on a faint red fill, jj's text is readable, the clone form keeps its input, and "Open config file" and the ✕ are in place. The app itself was not started, so that Ralph's own settings stay untouched.

## Auto Run Result

Status: built

**Summary:** A note about a failure in the Projects window now shows the alert icon before its title, icon and title in `--rem`, on `--rem-bg`. This holds for a failed clone, open, init or convert and for a folder that does not exist. A success with warnings looks as before. The note's place, text, ✕, "Open config file" and what VoiceOver reads did not change.

**Files changed:**
- `app/lib/src/features/projects/projects_window.dart`: the note knows whether it reports a failure, and draws the error look for one.
- `app/test/features/projects/projects_window_test.dart`: 16 tests in the group "the note's look".
- `app/widgetbook/demo_projects_window.dart`, `app/widgetbook/folders/projects.dart`: the use case "Failed clone"; the demo refuses the destinations jj refuses.
- `_bmad-output/implementation-artifacts/design_system/components/window/Window.prompt.md`, `_bmad-output/implementation-artifacts/design_system/readme.md`: the look and its Sync entry.

**Review:** 20 findings. Patched: 4 entries, all low (5 findings). Deferred: 1 entry, medium (4 findings): the note "Clone failed" stays while the next clone runs and after one that was only listed. Rejected: 11 findings, 7 false and 4 low; the reasons are in the Review Triage Log.

**Follow-up review:** not recommended. Patched by verdict: high 0, medium 0, low 4.

**Verification:** the targeted app tests (1124 passed), the analyze step (0 findings) and `dart format` (0 changed); catalogue screenshots in night and paper. No full gate, as the gate rule says.

**Residual risks:** the look was checked in the catalogue, not in the app itself. The design system's artifact on claude.ai is not published yet.
