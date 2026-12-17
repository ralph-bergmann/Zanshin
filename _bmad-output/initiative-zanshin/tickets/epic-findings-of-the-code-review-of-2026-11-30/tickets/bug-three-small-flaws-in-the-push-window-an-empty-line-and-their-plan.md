---
title: 'Three small flaws in the Push window: an empty line and "their refs" in the note after a push, an indented line under a blocked bookmark [fix] [UI]'
type: bugfix
ticket: '128'
created: '2026-12-17'
status: built
baseline_revision: '9b28e5a0ddd1616ef26867d4ab5a1ac46750d1c9'
route: full
route_source: auto
risk: low
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - _bmad-output/project-context.md
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/bug-three-small-flaws-in-the-push-window-an-empty-line-and-their.md
  - .claude/skills/design-artifacts/SKILL.md
warnings: [oversized]
deferred:
  - summary: >-
      A failed fetch keeps the line break at the end of git's text: the leave sheet shows an empty line before
      "jj recorded nothing.", and the toast's tooltip ends with one.
    evidence: |-
      `_fetchFailedEntry` and `_failureOf(ZanshinFfiException)` join `error.context` without a trim.
      `app/test/conformance/remote_sync_conformance_test.dart` shows that jj keeps git's last line break in such a text.
      A text of one line also gets a tooltip that only repeats it, as the line break makes it look like several lines.
      Found by reading; the push has the trim since this story (`pushFailureText`).
    location: >-
      app/lib/src/features/sync/sync_model.dart:1203-1218, 1516-1518
    severity: low
    resolved: >-
      2026-12-17 — fixed (plan-14-128-closing-run, commit 300e7757): the fetch's toast, its tooltip and the leave
      sheet's reason end with git's last line, and so does the toast of a push that throws.
  - summary: >-
      In the design system's `PushDialog`, a tick by hand in any row takes a ref out of the push that the default
      selection creates on one remote while another remote blocks it by name; the app keeps it.
    evidence: |-
      By hand `zsRefusal` looks at every chosen remote, so the row counts as blocked and leaves `pushSet`. The app's
      `_toCustom` keeps what the mode sends (test "tracked on origin already, jj git push sends it there: …"). It goes
      against the component's own rule that a tick changes only its own row. `PushDialog.prompt.md` names the difference.
      Found by reading, older than this story, and only in the component of the design system.
    location: >-
      _bmad-output/implementation-artifacts/design_system/components/push/PushDialog.jsx:158 (`pushSet`)
    severity: low
    resolved: >-
      2026-12-17 — fixed (plan-14-128-closing-run, commit 300e7757): the ref stays ticked and goes to every chosen
      remote except the one that blocks it, as in the app. Repo files only.
---

<intent-contract>

## Intent

**Traces:** R18, BUG-01, BUG-02, BUG-03, BUG-04, BUG-05, BUG-06, BUG-07, BUG-08, BUG-09, BUG-10, BUG-11

**Problem:** Three places in the Push window look unfinished. The note after a failed push has an empty line after git's text, it says "their refs" for a single remote, and under a bookmark that cannot be ticked the line of a remote where it is new is indented by an empty place.

**Approach:** Trim the white space at the end of git's text in one shared helper that the note, the toast and the leave sheet use. Give the "already got" text a singular and join several remotes with "and". Draw the small checkbox, off and disabled, in the place that a blocked row already keeps. The design system in the repo follows.

## Boundaries & Constraints

**Always:**
- What the push sends and the exact command in the footer stay as they are.
- In every other row the small checkbox, its place and its texts stay as they are.
- While the dry runs are out, the place of the small checkbox is empty for 300 ms and then shows its skeleton, as now.
- The reason and the buttons of a blocked row stay as they are.
- "Such a row" in BUG-07 is a row that cannot be ticked (the ticket: "under a bookmark that cannot be ticked"). Where a mode really sends the blocked bookmark to the new remote (*All*), the small checkbox says so by its present rule: on, *will create a new bookmark*, and a click turns it off. A text that says "will not be pushed" there would be false, and what is pushed must not change.
- The new and changed texts go through `app/lib/l10n/app_en.arb`; run `flutter gen-l10n` in `app/` and keep what it generates.
- Design-system changes go to the repo files under `_bmad-output/implementation-artifacts/design_system/` only.
- Edit files with Edit and Write only (no sed, perl, python, heredocs or inline scripts through Bash). Run every command in the foreground. Leave all changes uncommitted. Do not start the app bundle; use widget tests for pictures.
- Comments say why, in plain language, without story, ticket or epic references.

Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**
- The texts of a push that the user stopped.
- The failure texts of a fetch or a clone, and those of a dry run (`_check` in `push_sheet_model.dart`): git's text does not reach a dry run, and the others are not the push.
- Publishing the design system to claude.ai. Writing to the ticket file.

Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| BUG-01, BUG-03 | Note after a failed push | git's text `External git program failed:\nssh: …\nfatal: …` ends with one and with two line breaks | The next line of the note follows git's last line; the breaks inside the text stay | No error expected |
| BUG-02 | Toast of the same failure | As above, through `pushNow` | Message and tooltip end with git's last line; a text of one line plus a break has no tooltip | No error expected |
| BUG-02 | Leave sheet of the same failure | As above, "Wait and Close" | The reason ends with git's last line, then "jj recorded nothing." | No error expected |
| BUG-04 | One earlier remote | Two remotes, git fails at the second | "The push stopped at upstream. origin already got its refs." | No error expected |
| BUG-05 | Several earlier remotes | origin, github and mirror, git fails at mirror | "The push stopped at mirror. origin and github already got their refs." | No error expected |
| BUG-06, BUG-07, BUG-08 | Blocked row | New on origin; on upstream *diverged*, then *behind* | Origin's line starts with a small checkbox, off and disabled, "will not be pushed" at the right; tooltip and VoiceOver give the row's reason | A click and Space change neither the row nor the footer |
| BUG-07 | Blocked row that the mode sends | The same row with *All* | Small checkbox on, "will create a new bookmark"; a click unticks it, and it is then off and disabled; the command follows | No error expected |
| BUG-09 | The dry runs answer | Rows new on origin with every `OnRemote` state on upstream, 560 and 760 wide | Every remote name and id has the same x before and after | No error expected |

</intent-contract>

## Code Map

- `app/lib/src/features/sync/sync_model.dart` -- `_pushFailureText` (line 1521: message, then hint) and its three uses (949, 1008, 1290). `_gitReason` (44) trims such a text already, for the checks of the remotes.
- `app/lib/src/features/sync/push_outcome.dart` -- both `sync_model.dart` and `push_sheet.dart` import it: the home of the shared helper.
- `app/lib/src/features/sync/push_sheet.dart` -- `_DoneNote` (1525) joins message, hint, `_stoppedAtText` (1560) and `_recordedText`. `_remoteLines` (947) draws `_SecondLine` for `model.isSecond`, else `_RemoteLine` with an empty `_OpenCheck` for `model.hasCreatePlace`. `_SecondLine` (1009) already draws an off and disabled box with the row's `reason` as tooltip and VoiceOver text when `model.creatable` says no. `_OpenCheck` stays in use in `_EarlyRow`. `toastListText` (imported) joins "a, b and c".
- `app/lib/src/features/sync/push_sheet_model.dart` -- `hasCreatePlace` (579) covers the second remote and the blocked row, in the preview and after the answer. `creatable`, `toggleCreate` and `goesTo` need no change.
- `app/lib/l10n/app_en.arb` -- `pushSheetStoppedAt` (3252); `pushStopped` shows the plural pattern.
- `app/test/features/sync/push_two_remotes_test.dart` -- helpers `_open`, `_tap`, `_box`, `_checkbox`, `_tip`, `_pill`, `_note`, `_command`, `_ids`; "no id moves with the answer" (429) must pass unchanged. `PushRepo` (`app/test/helpers/push_repo.dart`) has `OnRemote.untrackedDiverged` and `untrackedNewer`; `pushResult(… stoppedAt:, finished:, failure:)` gives a failure at a remote.
- `app/test/features/sync/push_sheet_test.dart` (736), `push_sheet_real_worker_test.dart` (371), `push_two_remotes_test.dart` (587) -- contain "already got their refs.".
- `app/test/features/sync/sync_model_test.dart` -- group around 1470 (`_rigTest`, `_toastText`, `ZsToast.tooltip`). `app/test/features/sync/leave_sheet_host_test.dart` -- 408 (a failed push in the leave sheet).
- `_bmad-output/implementation-artifacts/design_system/components/push/PushDialog.jsx` -- `lines` (258): `s` only for a second remote, `place` (early) also for a blocked row, which stays empty. `second(b, r)` already gives off, disabled, no tooltip and "will not be pushed" for a blocked row. Comments at 76 and 127.

## Tasks & Acceptance

**Execution:**
- [x] `app/test/features/sync/push_two_remotes_test.dart`, `sync_model_test.dart`, `leave_sheet_host_test.dart` -- write the matrix rows as widget tests and run them red (BUG-09 is expected to pass at once: record that) -- witnesses
- [x] `app/lib/src/features/sync/push_outcome.dart`, `sync_model.dart`, `push_sheet.dart` -- move `_pushFailureText` to `push_outcome.dart` as `pushFailureText`, trim the end of the message there, use it in the three places and in `_DoneNote` -- one rule for note, toast and leave sheet
- [x] `app/lib/l10n/app_en.arb`, generated `app_localizations*.dart`, `push_sheet.dart` -- `pushSheetStoppedAt` gets a `count` ("its" for one, "their" for more); `_stoppedAtText` passes `toastListText` and the count -- singular and list
- [x] `app/lib/src/features/sync/push_sheet.dart`, `push_sheet_model.dart` -- `_remoteLines` draws `_SecondLine` for `hasCreatePlace`, the empty `_OpenCheck` there goes; bring the doc comments in line (`hasCreatePlace`, `_remoteLines`, `_SecondLine`, `_RemoteLine.check`, the class docs of `PushSheet` and `PushSheetModel`) -- no empty indent
- [x] `push_sheet_test.dart`, `push_sheet_real_worker_test.dart`, `push_two_remotes_test.dart` -- the present text "origin already got their refs." becomes "its" -- changed text
- [x] `_bmad-output/implementation-artifacts/design_system/components/push/PushDialog.jsx`, `PushDialog.prompt.md`, `_ds_bundle.js` (block and `sourceHashes`), `readme.md` (a dated Sync line, and the "PUSH" line on the small checkbox) -- a blocked row's new remote gets the disabled small checkbox -- the system shows what the app shows
- [x] `.claude/skills/design-artifacts/render_check.js`, `SKILL.md` -- a check for the blocked row (off, disabled, "will not be pushed", nothing moves with the answer), and the new number of checks -- the design checks cover it

**Acceptance Criteria:**
- BUG-10: WHEN the test suite runs, the new regression tests shall fail without the change and pass with it.
- BUG-11: IF a reproduction passes on the present code, THEN the run's result shall name it with its proof.
- BUG-09: WHEN the present test "no id moves with the answer" runs, it shall pass unchanged.

## Implementation Notes

- **One change beyond the Code Map, in `_SecondLine`:** the tooltip now always stands around the small checkbox. Before, it went when the box got disabled. Flutter then built the box anew, the box lost the focus, and the next Space went to another control (`push-mode-deleted` in the test), which changed the footer. This became reachable with this change: *All*, then Space on the small checkbox of a blocked row. Hovering or focusing the disabled box still shows one bubble.
- **Where the app and the design system differ:** in the app every mode can send a blocked bookmark to the new remote: *All*, and the default selection and *Tracked* where it is tracked there already. `PushDialog.jsx` sends it only in the default selection; *Tracked*, *All* and the first tick by hand, in any row, leave it out. `PushDialog.prompt.md` says so.
- **`zsPicked` in `PushDialog.jsx` takes the blocked row's new remote for a second one too.** Without that the small checkbox of the default selection could not be unticked: the selection still counted as the plain `jj git push`.
- **jj's text:** a real failure of git starts with `Git process failed: External git program failed:` and ends with a line break (seen against a real worker). The stand-in texts in the new tests follow that text. A remote whose folder is gone gives another text, without a line break at its end.

## Plan Change Log

## Review Triage Log

### 2026-12-17 — Review pass
- verdicts: 25 findings — high 0, medium 1, low 18, false 6, maybe-false 0
- findings:
  - `[low]` `[patch]` (blind) the design system still has the empty indent for a ref that is new on origin and in the default selection, with an untracked diverged ref on upstream — real: `zsRefusal` looks only at origin there, so neither condition of the line held. Fixed: the small checkbox stands wherever the place is kept, and `zsPicked` counts that remote as a second one, so the box can be unticked; a render check, seen failing at both steps.
  - `[low]` `[patch]` (blind) a comment in `PushDialog.jsx` says the other remote "is behind", but `behind` there means that the remote is ahead — fixed in the source and the bundle. The readme's "the ref is behind" is right: it is the ref here that is behind.
  - `[low]` `[patch]` (blind) the class docs say that only a mode creates the ref in a blocked row, which is wrong with three remotes — real: while the row still goes to another remote, `creatable` says yes and the box can be ticked again. The behaviour follows the plan's reading of BUG-07, so the docs are corrected and a test with three remotes covers the state.
  - `[low]` `[patch]` (blind) the tests cover only a bookmark unknown on origin, and only *All* — fixed: a bookmark tracked on origin before it exists there (the plain push creates it, and it stays after a tick in another row), for *diverged* and *ahead*. No extra test for a tag: its words and its track command have one, and no line of this change looks at the kind.
  - `[low]` `[patch]` (blind) `PushDialog.prompt.md` names only *All* as the mode that creates such a ref — fixed: it names the modes, and what the app and the component do.
  - `[low]` `[patch]` (blind) after *All*, unticking the small checkbox cannot be undone in place, and a test title says "for good" — the title is corrected. The behaviour stays: BUG-07 wants the box disabled in a row that cannot be ticked, the row's own checkbox already works so, and *All* brings it back.
  - `[low]` `[patch]` (blind) no test that stays checks that one tooltip bubble shows — fixed: exactly one on hover, at most one after each Space.
  - `[low]` `[defer]` (blind) a failed fetch has the same line break at the end of git's text, in its toast and in the leave sheet — real, older than this change, and the ticket is about the push.
  - `[false]` `[reject]` (blind) the rule for a push failure's text exists twice, as `_check` joins message and hint itself — `_check` gets only dry runs, and a dry run ends before git runs (`push.rs`, `if args.dry_run`), so no text with a line break at its end reaches it. `pushFailureText` is covered through the note, the toast and the leave sheet.
  - `[false]` `[reject]` (blind) `hasCreatePlace` and `_SecondLine` no longer say what they do — no caller is misled: `hasCreatePlace` still decides over the place in the preview as well, and both docs name the blocked row. The finding names no harm.
  - `[low]` `[reject]` (blind) no catalogue case and no card shows the new state — true, but nobody asked for one, it needs new demo data in two places, and widget tests and render checks cover the state.
  - `[low]` `[patch]` (blind) `early[at]!` fails without a name, and `repositoryformatversion = 99` has no reason — fixed: the test names what is missing, and one comment line gives the reason.
  - `[low]` `[patch]` (edge case) the design system's empty indent in the default selection — the same defect as the first row, same fix.
  - `[low]` `[defer]` (edge case) a failed fetch ends with a line break in the leave sheet and in the toast's tooltip — the same as the deferred row above.
  - `[low]` `[reject]` (edge case) two bubbles can stand on each other when a box that was disabled while it had the focus gets the focus back with the app — real by reading: both tooltips then start their timer. It needs *All*, an untick, and leaving the app and coming back; both bubbles have the same text and the same target, so one covers the other. The fix would be a new guard in the shared `ZsTooltip`.
  - `[low]` `[patch]` (edge case) "only by a mode" in the docs is wrong with three remotes — the same as the third row, same fix.
  - `[medium]` `[patch]` (verification gap) no test reads the tooltip around the disabled small checkbox, so the sentence "Tick the box to create it." could come back for VoiceOver unseen — fixed: `offAndDisabled` reads it in every test that uses it; seen failing with the old message.
  - `[low]` `[patch]` (verification gap, other) off but enabled with three remotes, against the texts, and untested — the same as the third row, same fix.
  - `[low]` `[defer]` (verification gap, other) the leave sheet's empty line after a failed fetch — the same as the deferred row above.
  - `[false]` `[reject]` (intent) D1: with *All* the box of a blocked row is on, while BUG-07 read literally wants it off — "will not be pushed" would be false there, as the push creates the ref, and the ticket forbids to change what the push sends. The ticket speaks of "a bookmark that cannot be ticked"; the contract records this reading.
  - `[low]` `[patch]` (intent) D2: off but enabled with three remotes — the same as the third row, same fix.
  - `[false]` `[reject]` (intent) D3: the tooltip that now always stands reaches every small checkbox — the place and the texts in the other rows are the same, and their tests pass unchanged. What differs is that a box that gets disabled keeps its focus.
  - `[false]` `[reject]` (intent) D4: the line is now dimmed, which no criterion names — every line with a small checkbox that is off is dimmed, and the ticket names that line as the model.
  - `[false]` `[reject]` (intent) D5: the tests read the semantics node and not VoiceOver, and the blocked row has no real-worker test — a description of the test levels, with no wrong outcome: the bridge's answer did not change, and the stand-in's states for it were there before.
  - `[low]` `[patch]` (intent) D6: the readme's "PUSH" line does not say that a mode can still send such a row — fixed there and in the dated line.

## Design Notes

- The helper trims only the end of the message: `failure.message.trimRight()`, then the hint. A trim of the joined text would leave the empty line before a hint.
- With three remotes a mode can send a blocked row to a third one too, which has an older state of it or where it is new as well. While the row is sent, the small checkbox keeps its present rule: it can be unticked and ticked again by hand. Only while the row is not sent is it off and disabled, and only a mode starts to send the row.

## Verification

**Commands:**
- `cargo make test-app test/features/sync` -- expected: all pass
- `cargo make test-app test/conformance/remote_sync_conformance_test.dart` -- expected: all pass
- `cargo make test-app test/widgetbook test/l10n test/app test/architecture` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `dart format --output=none --set-exit-if-changed app` -- expected: no change
- `flutter test` in `packages/zanshin_ui` -- expected: all pass (`ds_bundle_test.dart` reads the bundle's hashes)
- `bundle_check.js` as in `.claude/skills/design-artifacts/SKILL.md` E -- expected: `differing 0, stale hashes 0`
- `render_check.js` in headless Chromium as in the same section -- expected: `N passed, 0 failed`

**Manual checks (if no CLI):**
- A picture from a temporary widget test of the blocked row and of the note after a failed push to two remotes: the small checkbox fills the indent, no empty line. Delete the test afterwards.

**Results (2026-12-17):**

| Check | Outcome |
|---|---|
| `cargo make test-app test/features/sync` | 741 passed |
| `cargo make test-app test/conformance/remote_sync_conformance_test.dart` | 99 passed |
| `cargo make test-app test/widgetbook test/l10n test/app test/architecture` | 915 passed |
| `cargo make --allow-private test-dart-analyze` | 0 findings |
| `dart format --output=none --set-exit-if-changed app` | 456 files, 0 changed |
| `flutter test` in `packages/zanshin_ui` | 685 passed |
| `bundle_check.js` | blocks 78, differing 0, stale hashes 0 |
| `render_check.js`, headless Chromium | 416 passed, 0 failed |
| Pictures from a temporary widget test (deleted) | the small checkbox fills the indent, off and dimmed; no empty line before "The push stopped at"; one tooltip bubble on hover and one on focus |

The full quality gate did not run, as the gate rule asks.

**After the review's corrections** every command ran again:

| Check | Outcome |
|---|---|
| `cargo make test-app test/features/sync` | 745 passed |
| `cargo make test-app test/conformance/remote_sync_conformance_test.dart` | 99 passed |
| `cargo make test-app test/widgetbook test/l10n test/app test/architecture` | 915 passed |
| `cargo make --allow-private test-dart-analyze` | 0 findings |
| `dart format --output=none --set-exit-if-changed app` | 456 files, 0 changed |
| `flutter test` in `packages/zanshin_ui` | 685 passed |
| `bundle_check.js` | blocks 78, differing 0, stale hashes 0 |
| `render_check.js`, headless Chromium | 418 passed, 0 failed |

After these runs only two sentences in the design system's `readme.md` changed.

**Witnesses** (each seen failing without the change, and passing with it):

- `push_two_remotes_test.dart`, "git fails at a remote":
  - "git's text ends with a line break: …" -- expected `exists.\nThe push s…`, actual `exists.\n\nThe push…`
  - "git's text ends with two line breaks: …" -- actual `exists.\n\n\nThe pu…`
  - "git's text ends with a line break, and jj has a hint: …" -- expected ``exists.\nRun `jj gi…``, actual ``exists.\n\nRun `jj…``
  - "the last one of 2: …" -- expected `…already got its refs.`, actual `…already got their refs.`
  - "the last one of 3: …" -- expected `mirror. origin and github…`, actual `mirror. origin, github…`
- `push_two_remotes_test.dart`, "a bookmark that is new on origin and diverged | remoteAhead on upstream" (each test runs for both):
  - "origin's line starts with a small checkbox, off and disabled, with the row's reason" -- `Bad state: No element` (no small checkbox)
  - "All sends it to origin: …" -- `Bad state: No element`
  - "a click and Space on the small checkbox change neither the row nor the footer" -- at first `Found 0 widgets with a semantics identifier named "push-row-bookmark-fix-origin-check"`; with the box but without the change of its tooltip: expected focus `push-row-bookmark-fix-origin-check`, actual `push-mode-deleted`, after Space 1
  - "while All sends it to a third remote too, the small checkbox can be unticked and ticked again" and "tracked on origin already, jj git push sends it there: …" -- both came after the change; with the old condition in `_remoteLines` (one run, put back): `Bad state: No element`
  - the tooltip around the disabled small checkbox, read in `offAndDisabled` -- with the old message there (one run, put back) every test that calls it fails: expected `(upstream already has a different fix., null)`, actual `(fix isn't on origin yet, and jj doesn't create it there by itself. Tick…`
  - the number of tooltip bubbles, on hover and after each Space -- passes; not seen failing, as no state of the code showed two bubbles
- `push_two_remotes_test.dart`, "the first: the second does not run, …", and `push_sheet_test.dart`, "a partial push with nothing exported …" (changed text) -- expected `its refs`, actual `their refs`
- `push_sheet_real_worker_test.dart` (real worker):
  - "jj hands on git's own text with its last line break: …" -- expected `exists.\nThe push s…`, actual `exists.\n\nThe push…`
  - "git fails at upstream: …" (changed text) -- expected `its refs`, actual `their refs`
- `sync_model_test.dart`, "git's text of one line | several lines ends with line breaks: …" -- one line: expected `The push failed: Could not resolve host`, actual the same with `\n` at its end; several lines: the actual text also goes on after the expected one
- `leave_sheet_host_test.dart`, "git's text of a failed push without | of the Push window ends with line breaks: …" -- `at location [0]` the reason goes on after git's last line
- `render_check.js`, "Push, a new ref whose other remote is diverged | behind" -- `Cannot read properties of null (reading 'disabled')` (no small checkbox); 412 passed, 2 failed
- `render_check.js`, "Push, a new ref of the preselection whose other remote is diverged" -- at first `Cannot read properties of null (reading 'disabled')`; with the box but without the change in `zsPicked`, after the click: got `[true,false,"will create a new bookmark",true,["jj git push"]]`, want `[false,true,"will not be pushed",false,["jj git push --bookmark main"]]`

**Passes on the present code (BUG-11):** BUG-09, "the answer moves no remote name and no id sideways, …" in `push_two_remotes_test.dart`. It passed before any source change, at 560 and 760 wide, for every `OnRemote` state: the empty place already kept the line still. Proof that the test can fail: without the blocked row in `hasCreatePlace` (one run, put back) it fails with `at location ['untrackedNewer origin'] is <499.0> which 499.0 is not in the range of 518.0`. The two render checks "nothing moves sideways with the answer" passed before the change too. The present test "no id moves with the answer" passes unchanged.

## Auto Run Result

Status: built

**Summary.** The three flaws are gone.

- The note after a failed push, its toast and the leave sheet show no empty line after git's text. The line breaks inside it stay.
- The note says "origin already got its refs." for one remote and "origin and github already got their refs." for several.
- In a row that another remote blocks, the line of a remote where the bookmark is new starts with the small checkbox. It is off and disabled while the row is not sent, and gives the row's reason. Nothing moves sideways when the dry runs answer.
- What the push sends by itself and the command in the footer are as before.

**Files changed:**

- `app/lib/src/features/sync/push_outcome.dart` -- the new `pushFailureText`: git's text without the white space at its end, then the hint
- `app/lib/src/features/sync/sync_model.dart` -- the toast and the leave sheet use it
- `app/lib/src/features/sync/push_sheet.dart` -- the note uses it, the list of remotes and its number, the small checkbox in the blocked row, the tooltip that stays around it
- `app/lib/src/features/sync/push_sheet_model.dart` -- documentation only
- `app/lib/l10n/app_en.arb` and the two generated files -- "its" and "their"
- `app/test/features/sync/` -- `push_two_remotes_test.dart`, `push_sheet_test.dart`, `push_sheet_real_worker_test.dart`, `sync_model_test.dart`, `leave_sheet_host_test.dart`
- `_bmad-output/implementation-artifacts/design_system/` -- `PushDialog.jsx`, `PushDialog.prompt.md`, `_ds_bundle.js`, `readme.md`; not published
- `.claude/skills/design-artifacts/` -- `render_check.js` with 8 new checks, and their number in `SKILL.md`

**Review.** Four reviewers, 25 findings: high 0, medium 1, low 18, false 6.

- **Patched:** 14 findings in 10 entries, 1 medium and 9 low. The medium one was a missing check of the tooltip around the disabled small checkbox. The only wrong behaviour was in the design system, where one kind of row still had the empty indent.
- **Deferred:** 3 findings, all the same one: a failed fetch has the empty line too. A second item in `deferred:` comes from the patches: a tick by hand in the design system's component takes such a blocked ref out of the push.
- **Rejected:** 8 findings:
  - `_check` joins a failure's text itself -- a dry run ends before git runs, so no such line break reaches it
  - names that no longer fit (`hasCreatePlace`, `_SecondLine`) -- no caller is misled, and both docs name the blocked row
  - no catalogue case and no card for the new state -- nobody asked for one, and tests and render checks cover it
  - two bubbles on each other after leaving the app and coming back -- rare, one covers the other, and the fix would be a new guard in a shared control
  - D1, the box is on with *All* -- the push does create the ref there, so "will not be pushed" would be false
  - D3, the tooltip reaches every small checkbox -- their places and texts are the same
  - D4, the line is dimmed -- as every line whose small checkbox is off
  - D5, the level of the tests -- a description, with no wrong outcome

**Follow-up review:** not recommended. No patched entry was high, and only one was medium.

**Verification.** All commands of the section above ran again after the patches and pass: 745 sync tests, 99 conformance tests, 915 tests of the catalogue, the strings, the app and the architecture, 685 tests of `zanshin_ui`, no analyzer finding, no format change, the bundle in step, 418 render checks. Every change of behaviour has a test that was seen failing without it; "Witnesses" lists them. The full gate did not run, as the gate rule asks.

**Passes on the code before this change (BUG-11):** BUG-09. No remote name and no id moved sideways there either, because the empty place already kept the line still. The proof is under "Verification".

**Residual risks:**

- Nobody has looked at the change in the running app. The implementing agent looked at pictures from a widget test, which do not replace that check (project-context.md).
- With *All*, the small checkbox of a blocked row is on, says *will create a new bookmark* and can be unticked. Before, nothing in the line told that *All* creates the bookmark there. The ticket does not mention this case.
- The check that only one tooltip bubble shows was never seen failing.
