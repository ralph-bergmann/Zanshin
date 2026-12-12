---
title: 'Story 14.92 closing run: name the real cause of flutter/flutter#198395'
type: chore
ticket: ''
created: '2026-12-12'
status: built
baseline_revision: 'bf797f16e9c01be1302e0926f6070951db421d13'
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
deferred: []
---

<intent-contract>

## Intent

**Problem:** One item Story 14.92 deferred. `stuff/close-focus-repro/README.md`, section "Why", and the text of flutter/flutter#198395 as Ralph filed it say that `FocusAttachment.detach` picks the hidden window from the focus history. That is not the cause: Flutter's `WindowManager` builds its `Window` widgets without keys, so the next window in the list takes over the closed window's state and its `autofocus` runs again.

**Approach:** Correct the README. Leave the filed text in `stuff/close-focus-repro/flutter-issue-draft.md` as it is, and add below it a short draft of a follow-up comment in English (the real cause, the evidence, the one-line fix) that Ralph can post.

## Boundaries & Constraints

**Always:**
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.
- Nothing is posted to GitHub: posting is Ralph's.
- No change to Flutter, to the reproduction app's code, to the filed text of the issue draft, or to Story 14.92's plan and ticket.

</intent-contract>

## Implementation Notes

Oneshot: two Markdown files, no code.

**The item is real.** Checked in the Flutter checkout (framework 5a1b24f9ad, the pin) and, for the `Window(...)` line, on Flutter's master (9c854ec4f0, 2026-12-12): `_WindowManagerState.build` returns `Window(controller: entry.controller, child: entry.builder(context))`, without a key. A scripted copy of the reproduction app (outside the repo) ran on the real engine:

| Run | `Window` widgets | `autofocus` | Key window after B closes | Focus request from Flutter |
|-----|------------------|-------------|---------------------------|----------------------------|
| The app's own content, the README's order of windows, B closed with `performClose:` (what the red button does) | Flutter's `WindowManager` | on | C, hidden | yes, for C |
| The same | keyed by controller | on | A | none |
| The same | Flutter's `WindowManager` | off | A | none |

`debugFocusChanges` shows the steps. Closing B first moves the primary focus from B's node to A's node, which is correct. Then C's node schedules its `autofocus` on the view scope whose focused child was B's node, so C's content sits in B's `View` state. The autofocus applies, and the request for C's view follows. `FocusAttachment.detach` moves nothing, because B's node no longer holds the primary focus.

**Not confirmed:** README and issue say that C's text reads "Dart focus: elsewhere". In the scripted runs it read "here" while C was key. In one run another app took the focus before B closed (that run does not count), and the windows then read "elsewhere". This may explain the reported text; nobody has shown it.

**Flutter's AI policy** (`CONTRIBUTING.ai.md` in the Flutter repo) asks people to verify AI output before they post it and to edit the text. The draft therefore stays short, offers no pull request, and stands below a note that tells Ralph how to check the claim himself.

## Plan Change Log

## Review Triage Log

### 2026-12-12 — Review pass
- verdicts: 31 findings — high 0, medium 2, low 25, false 4, maybe-false 0
- findings:
  - Blind Hunter
    - `[low]` `[patch]` The text says that B's scope has no focused child when C's autofocus runs, but the quoted trace still lists node B -- real: the autofocus is scheduled while B is listed and applied after B is gone. Both texts now say so.
    - `[low]` `[reject]` The texts leave out that `FocusAttachment.detach` removes B's node from the scope -- true, but the README now says that B's content is gone when the autofocus is applied; the method's name adds nothing a reader needs.
    - `[low]` `[patch]` The comment does not correct the filed symptom "Dart focus: elsewhere" -- one line added.
    - `[low]` `[patch]` The README's "Actual" gives "elsewhere" and "here" without an explanation -- the likely one added, marked as such.
    - `[low]` `[patch]` The texts do not say that a script ran the steps -- the README now names the script and `performClose:`, the comment the scripted copy.
    - `[low]` `[patch]` The evidence cannot be reproduced from the repo -- the note above the comment now lists three runs that recreate it with one-line changes.
    - `[medium]` `[patch]` The note above the comment checks only one of its claims -- the three runs now cover the log, `autofocus: false` and the key.
    - `[false]` `[reject]` The `Navigator` claim is only read from the code -- Story 14.92's host tests show it: windows whose only repeating `autofocus` is their navigator's fail without the key.
    - `[low]` `[patch]` The comment names no Flutter version -- the framework of the runs and the checked master commit added.
    - `[low]` `[reject]` The texts describe only C in B's place, not longer lists or the last window -- true, but the README explains this app's three windows, and the comment must stay short.
    - `[low]` `[patch]` The diff's new line is longer than Flutter's 100 columns -- wrapped.
    - `[low]` `[patch]` The README does not name Zanshin's workaround -- one sentence added.
    - `[low]` `[reject]` Story 14.92's ticket still names the wrong cause -- the intent limits the run to this item; Story 14.92's plan already records that the ticket's reading does not hold.
    - `[low]` `[reject]` The plan has no Witnesses line -- about the plan only; written at Finalize.
    - `[low]` `[reject]` The plan's checks have no outcome -- about the plan only; written at Finalize.
  - Edge Case Hunter
    - `[low]` `[patch]` The comment leaves the filed symptom uncorrected -- as above.
    - `[low]` `[patch]` The quoted log seems to refute the explanation -- as above.
    - `[medium]` `[patch]` The note covers only the key -- as above.
    - `[low]` `[patch]` The README gives two contradicting outputs -- as above.
  - Verification Gap: no gaps found.
  - Intent Alignment
    - `[low]` `[patch]` No test exercises the cause, and the script is not in the repo -- as "cannot be reproduced" above; a document change needs no test.
    - `[low]` `[patch]` The texts do not name `performClose:` -- as above.
    - `[low]` `[reject]` The README's "Actual" changed too, outside "Why" -- on purpose: its sentence "Dart focuses C's view scope, not C's focus node" contradicts the corrected cause.
    - `[low]` `[patch]` The comment does not mention the "elsewhere" difference -- as above.
    - `[false]` `[reject]` The README's "Why" also has the fix and the evidence -- they are what makes the corrected cause checkable; the intent does not exclude them.
    - `[false]` `[reject]` The draft has a preamble -- it stands above "The comment:" and is not part of the text to post.
    - `[low]` `[patch]` "No focused child any more" against the log -- as above.
    - `[false]` `[reject]` "The focus history is not involved" is broader than the evidence -- the log shows the focus going from B to A to C by the autofocus alone, and with `autofocus: false` A keeps it.
    - `[low]` `[reject]` Story 14.92's ticket keeps the old reading -- as above.
    - `[low]` `[reject]` `## Auto Run Result` is missing -- written at Finalize.
    - `[low]` `[reject]` The Witnesses line is missing -- written at Finalize.
    - `[low]` `[reject]` The checks have no outcome -- written at Finalize.

## Verification

**Manual checks (no CLI applies; no package is touched):**
- `git diff` of `flutter-issue-draft.md` shows added lines only, all below the filed text.
- Every statement in the README's "Why" and in the draft comment matches the Flutter code at the pin or a line of the scripted runs' logs.
- `rg "focus history|FocusAttachment.detach" stuff/close-focus-repro` finds the wrong cause only in the filed text, and where the new text says that it is wrong.

### Verification notes (2026-12-12)

**Witnesses:** none; this run changes documents only, no behaviour.

**Checks:**
- Scripted copy of the reproduction app on the real engine, Flutter 5a1b24f9ad: the three runs in the table above, with the outcomes given there. The unkeyed run's key-window lines are those of the README's log. One more keyed run does not count, because another app took the focus before B closed.
- `git diff -- stuff/close-focus-repro/flutter-issue-draft.md`: no removed line; all added lines stand below the filed text.
- `rg "focus history|FocusAttachment.detach" stuff/close-focus-repro`: three hits, the filed text (line 34) and the two places that call it wrong.
- `git diff --check`: no finding.
- Flutter code read at the pin: `_window.dart` (`Window.build`, `_WindowManagerState.build`), `view.dart` (`_ViewState`, `_DeprecatedRawViewKey`), `focus_scope.dart` (`_FocusState`), `focus_manager.dart` (`_Autofocus.applyIfValid`, `_removeChild`), `navigator.dart`, `FlutterEngine.mm`.
- No crate and no Dart package is touched, so no test, lint or format check applies. The full gate did not run, by this run's gate rule.

## Auto Run Result

Status: built

**Items:**
1. Fixed (`eb2ddf7c22bced5758acd0207d7f562c18f2e67a`): the wrong cause was real. The README's "Why" names the missing keys, the steps that follow from them, the fix and the evidence. The filed text of the issue draft is unchanged; below it stands the draft of a follow-up comment, with a note on how to check it before posting.

**Files changed:**
- `stuff/close-focus-repro/README.md` -- "Why" rewritten; one sentence of "Actual" corrected, because it contradicted the real cause.
- `stuff/close-focus-repro/flutter-issue-draft.md` -- draft of the follow-up comment added.

**Review:** four lenses, 31 findings. Patched: 17 findings in 8 entries (1 medium, 7 low). Deferred: none. Rejected: 14, each with its reason in the Review Triage Log.

**Follow-up review:** not recommended. Patched entries: high 0, medium 1, low 7.

**Verification:** see "Verification notes".

**For Ralph:**
- Nothing was posted. Flutter's AI policy asks people to verify AI output themselves and to edit its text; the three runs to do so stand above the comment.
- A Flutter contributor reproduced the bug in the issue on 2026-12-11 but could not reproduce that ⌘W closes the hidden window. The draft does not answer this, because it is outside this item.

**Residual risks:**
- Why C's text read "Dart focus: elsewhere" in the reported run is not shown, only a likely reason.
