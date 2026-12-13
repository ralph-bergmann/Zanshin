---
title: "A new message in the Projects window does not replace warnings the user has not read"
type: bugfix
ticket: '102'
created: '2026-12-13'
status: built
baseline_revision: 'e3bac57c3f99f98cbadfcd9cc6c3598bba983359'
route: full
route_source: auto
risk: low
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '_bmad-output/project-context.md'
  - '_bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-a-new-message-in-the-projects-window-does-not-replace-warnin.md'
  - '_bmad-output/implementation-artifacts/design_system/components/window/Window.prompt.md'
warnings: [oversized]
deferred:
  - summary: >-
      The message "‹folder› does not exist" in the Projects window stays after the user removed that project from the
      list.
    evidence: |-
      Opening a listed project whose folder is gone shows this message through `_note(_strings.projectsPathMissing(path))`,
      which passes no project. "Remove from list" takes only a message away whose project is the removed one, so this
      one stays until its ✕ or the next failure. A failed open of the same project goes on removal. The fix passes the
      path as the message's project; the code is older than this story.
    location: >-
      app/lib/src/features/projects/projects_window.dart:1010
    severity: low
    resolved: >-
      2026-12-13 — fixed (plan-14-102-closing-run, commit f7dc6df6): the message names its project, so "Remove from
      list" takes it away.
---

<intent-contract>

## Intent

**Traces:** R3

**Problem:** The Projects window shows one message at a time. The next message replaces jj's warnings about a project that only joined the list before the user could read them.

**Approach:** The window keeps a list of messages, newest at the top: every warnings message stays until its ✕ or the window's end, and at most one failure message shows beside them. Together they take at most half of the height under the header and scroll beyond that.

A **warnings message** is the message with jj's warnings about a project that only joined the list ("Cloned beta"). Every other message is a **failure message** ("Could not open alpha").

## Boundaries & Constraints

**Always:**

- Under "Reproduction" the plan records for A and B whether each reproduces, with the red test; one that does not gets its reason and no fix.
- Unchanged: how one message looks; the wording of jj's warnings; what else takes a failure message away today (a new clone, a creation's retry, the success of the creation it is about, a repaired config file, removing the project from the list, a project that opens); the toast of a listed project when the window closes over its message (`_listed`, `_reportListed`).
- A pending repair goes only with the failure message it belongs to, when that message is dismissed, taken away or replaced by one about another project. A warnings message that comes or is closed leaves the pending repair alone.
- Comments say why, in plain language, and carry no story or ticket ids. Strings go through `app/lib/l10n/app_en.arb`. Repo rules: `_bmad-output/project-context.md`.

Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.

**Never:**

- Keep messages after the Projects window closes. Change Rust code, the FFI, `ProjectSession`'s repair rules, toasts or the leave sheet.
- Add an animation, a "Close all" button, a count or any control the ticket does not name.
- Publish the design system; only its repo files change.
- Edit files through Bash (`sed`, `perl`, `python`, heredocs) or run inline scripts; use Edit and Write. Run commands in the foreground only. The implementer never commits; nobody edits git config.

Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| R3-1A, 2, 5 | Failed open after a listing | "Wait and Open"; the clone ends with a warning and is listed; the chosen open fails | Both messages show, the failure on top | The failure reads as today |
| R3-1B, 2, 5 | Two listings | Two creations end listed with warnings; the close sheet that waited for them is cancelled | Both messages show, the second on top | — |
| R3-3, 8 | Warnings beside a failure | A failure with a broken config file, its "Open config file" pressed; then a clone is listed with a warning; the file is repaired and saved | Both show, the warnings on top; the save opens the project; only the failure goes | A save that does not repair shows the new failure on top; the warnings stay |
| R3-2, 5 | Warnings about the project a failure names | A failed conversion or creation of a folder; the same one succeeds later, listed with warnings | The failure goes, the warnings message shows | — |
| R3-4 | Two failures after another | Also with a warnings message between them | Only the second failure shows, on top; the warnings message stays | — |
| R3-6 | ✕ of one of two | Either message | The other one stays; closing the warnings message leaves the failure's pending repair; closing the failure ends it | — |
| R3-7 | Messages higher than half | Long warnings, 900 × 640 and 680 × 440 | The messages take half of the height under the header, the list the other half (less the clone form while that is open); they scroll to the last line | No overflow |
| R3-7 | Messages that fit | One short message | It takes its own height, as today; nothing scrolls | — |
| R3-5, 7 | A message comes while the messages are scrolled down | — | The messages scroll back to the top, so the new one is in view | — |
| R3-9 | A second message comes | — | Only the new one is a new live region; the one already shown keeps its semantics node | — |

</intent-contract>

## Code Map

Paths are under `app/`.

- `lib/src/features/projects/projects_window.dart` -- the only production file.
  - `_Notice` (:206-209) is a record: equal messages would be equal keys, so it has to become a small class with identity. `failed` already tells a failure message from a warnings message.
  - `ProjectsWindowController._notice` (:324) is the one slot. Writers and readers: `removeProject` (:561), `_repairChanged` (:682), `_note` (:738), `_setNotice` (:748, drops a pending repair about another project), `_dismissNotice` (:808), `_handle` (`ProjectAdded`, :949-960; without warnings it takes the failure about the same project away), `_opened` (:1037, replaces or clears), `_madeNotice` (:1049), `_createAgain` (:1140) and `_startClone` (:1335) — these two take the failure away and keep the pending repair, because the retry can fail on the same file.
  - View: `_Main` (:1537), `_NoticeBlock` (:2115), `_NoticeText`.
  - Docs to follow: the class doc **Adding**, **A broken config file** and **Closing** (:56-101), `_repairChanged`, `_handle`.
- `lib/src/features/projects/project_session.dart` -- `configFileSaved`, `startRepair`, `dropRepair` (:188-223); an open drops the repair (:596). Read only.
- `packages/zanshin_ui/lib/src/controls/zs_scroll_area.dart` -- `ZsScrollArea` over a `SingleChildScrollView` hugs short content under loose constraints; `lib/src/features/graph/graph_error_card.dart` (:108-118) is the pattern. The scroll area must also stand around a single message, or the second message would rebuild the first one's semantics node.
- `test/features/projects/projects_window_test.dart` -- `_Rig` (:4796): `startClone`, `startCreationWithoutOffer` (a creation that runs beside a clone), `through`, `choose`, `redButton`, `doubleClick`, `mayLeave` (answering false lists a creation instead of opening it), `repos.creationWarnings`, `repos.openFailures`; group "a broken config file" (:999) with `failed`, `save`, `_brokenFile`; "the note's look" (:842). `test/features/home/listed_project_toast_test.dart` holds the toasts that must not change.
- `widgetbook/folders/projects.dart` (`_failOpen`, `_failClone`), `widgetbook/demo_projects_window.dart` (`DemoProjectRepos`: creations have no warnings yet), `test/widgetbook/catalogue_smoke_test.dart` -- the catalogue has no use case with two messages.

## Tasks & Acceptance

**Execution:**

- [x] `app/test/features/projects/projects_window_test.dart` -- red tests for every matrix row, before the change -- reproduces A and B; record both under "Reproduction". Rows that pass today (two failures after another) are guards; say so.
- [x] `app/lib/src/features/projects/projects_window.dart` -- keep the messages in a list, newest first, by the rules above; show them in a scroll area of at most half of the height under the header, each keyed by its own identity; scroll to the top when one comes; update the docs.
- [x] `app/widgetbook/folders/projects.dart`, `demo_projects_window.dart`, `app/test/widgetbook/catalogue_smoke_test.dart` -- one use case "Several messages": a warnings message and a failure with "Open config file", together higher than half -- the visual check needs it.
- [x] `_bmad-output/implementation-artifacts/design_system/components/window/Window.prompt.md` -- "The message in the Projects window" says how several messages show and when each goes; `readme.md` -- one dated changelog line in its neighbours' form, after the last 2026-12-13 one -- the contract follows the app.

**Acceptance Criteria:**

- R3-1: The plan shall name under "Reproduction" the red test of each of A and B, or the reason a case does not reproduce.
- R3-8: WHILE a warnings message shows too, the failure message's "Open config file" shall open the same Settings page as without it.
- R3-10: `Window.prompt.md` shall say that the newest message is at the top, that a warnings message stays until its ✕ or the window closes, that a failure replaces an earlier failure, and that the messages together take at most half of the height and then scroll.
- R3-invariant: The tests of `listed_project_toast_test.dart` shall pass unchanged.

### Reproduction

Both tests are in `app/test/features/projects/projects_window_test.dart`, group "several messages", run before the change.

- **A reproduces.** "Wait and Open: the failed open of the chosen project shows above the listed clone's warnings": expected `['Could not open top', 'Cloned repo']`, actual `['Could not open top']`.
- **B reproduces.** "two creations listed around a cancelled close sheet that waited for them: both show their warnings": expected `['Cloned repo', 'Created a repository in plain']`, actual `['Cloned repo']`. Order used: the creation is listed under the waiting sheet, Cancel, then the clone is listed. Both cannot end under the sheet, as the Design Notes say. The clone takes its turn after the creation.

## Implementation Notes

- **One more defect, fixed with the rewrite:** project A fails on a config file, the user presses "Open config file", then project B fails on the same file. B's message vanished at once: dropping A's repair took the message about that file away, and B's was already in the slot. `_showNotice` now drops the repair before it adds the new failure.
- **An existing test changed its expectation:** "a … that is only listed shows jj's warnings about it" expected the warnings message to replace a failure about another project. Requirement 3 says the opposite, so it now expects both.
- **Catalogue:** the clone in "Several messages" opens its project (the demo's session asks nobody), and no window closes there, so its warnings message stays.
- **Keyboard:** `ZsScrollArea` is no Tab stop while it holds something focusable, and every message has its ✕. So the middle of a message that is higher than half scrolls by wheel, trackpad and bar, and with the focus on its ✕ by Page Up and Page Down (Flutter's default shortcuts), not by plain arrow keys. Not changed here: it is the control's rule.

## Plan Change Log

## Review Triage Log

### 2026-12-13 — Review pass
- verdicts: 27 findings — high 0, medium 4, low 13, false 10, maybe-false 0
- findings:
  - Blind Hunter
    - `[low]` `[patch]` Long messages cannot be scrolled with the keyboard — partly refuted: the arrow keys do nothing, but Page Up / Page Down and ⌘↑ / ⌘↓ are Flutter's default `ScrollIntent` shortcuts on macOS and act on the scrollable around the focused ✕; the app overrides none of them. A guard test now presses Page Down with the focus on the ✕.
    - `[low]` `[reject]` The scroll bar's gutter covers the right 6 px of the ✕ once the messages scroll — true, but only the button's empty edge: the glyph ends before the gutter (seen in the catalogue). The same overlay rule holds over every `ZsScrollArea`; moving the ✕ only while the messages scroll needs a branch on the scroll metrics.
    - `[low]` `[defer]` "‹folder› does not exist" stays after its project was removed from the list — `_note(projectsPathMissing)` passes no project (`projects_window.dart:1010`). Older than this change; the contract keeps what else takes a failure away.
    - `[low]` `[patch]` "Listed after all" is wrong for a plain add of several folders — the `made != open` rule is older, the sentence in `Window.prompt.md` is new; the sentence was narrowed.
    - `[medium]` `[reject]` An older warnings message goes unread when the window closes with an open — the ticket excludes it: no message is kept after the Projects window closes, and the toast rules stay as they are.
    - `[low]` `[reject]` Closing one of several messages with the keyboard has no defined focus target — Flutter hands the focus of a removed button to the control that had it before in the same scope, as with one message before this change. A target of its own needs new focus code for a rare case.
    - `[low]` `[reject]` Several identical "Dismiss" buttons — each stands in its own message container, after that message's text. A name per button needs a new string with a slot; two messages at once are rare.
    - `[low]` `[reject]` The scroll area has no name — the label is optional and half of the app's areas have none; the messages inside name themselves. An extra region name would be spoken around every single message, which the contract keeps as it is.
    - `[false]` `[reject]` A message scrolled out of view could be announced again — `RenderSingleChildViewport.describeSemanticsClip` covers the whole content, so a message below the fold keeps its semantics node (marked hidden) and does not enter the tree anew.
    - `[medium]` `[patch]` No combined test for a creation's Retry and for "Remove from list" beside a warnings message — both tests added. The clone's half exists already.
    - `[false]` `[reject]` A failed clone is recognised by its displayed title, so a language switch breaks it — the app has one language (`app/lib/l10n` holds only `app_en.arb`), so the title cannot change.
    - `[low]` `[reject]` The paragraph in `Window.prompt.md` is long — true, and the form of every paragraph in that file; splitting it is a rewrite, not a correction.
  - Edge Case Hunter
    - `[low]` `[reject]` A focused "Open config file" or ✕ loses the focus when a new failure replaces the old one — the new message is a new element (the key VoiceOver needs), so the focus goes back to the control that had it before. Carrying it over needs focus code of its own for a rare case.
    - `[low]` `[patch]` "When a project opens" is wrong for a project opened through Open Recent — same sentence, narrowed to opens of this window. The behaviour is older, and the message about the other project is still true.
    - `[low]` `[defer]` A missing folder's message stays after the removal — same entry as the Blind Hunter's.
    - `[low]` `[patch]` "Listed after all" is wrong for a plain add of several folders — same entry as the Blind Hunter's.
  - Verification Gap
    - `[medium]` `[patch]` "Remove from list" is never tested beside a warnings message — test added: only the failure and its repair go.
    - `[medium]` `[patch]` The Retry of a failed creation is never tested beside a warnings message — test added: the warnings message stays while the retried creation runs.
    - `[low]` `[patch]` Other finding: the new sentence in `Window.prompt.md` claims more than the code does — same entry as the Blind Hunter's, narrowed.
  - Intent Alignment (descriptive; each divergence checked for a defect)
    - `[false]` `[reject]` 3.1 Case B is tested with the second listing after Cancel — the sheet closes the window once the last operation it waits for ended, so this is the reachable order; `_showNotice` does not depend on the sheet.
    - `[false]` `[reject]` 3.2 "Half" is measured under the header — the ticket's own check says the list keeps half of the height, which only this reading gives.
    - `[false]` `[reject]` 3.3 A failure about the same project goes when that project is listed with warnings — the contract's matrix has this row; "Conversion failed" beside "Converted plain" would be untrue.
    - `[false]` `[reject]` 3.4 After a repair with no project open, the app closes the window, so the test's state shows only for a moment — true of the test, no defect: the ticket keeps no message past the window.
    - `[false]` `[reject]` 3.5 VoiceOver's speech is not exercised — the ticket's check names the live region, which the test reads.
    - `[false]` `[reject]` 3.6 Two tests report the failed open through the session — that is the app's own path for Open Recent and reopen-last.
    - `[false]` `[reject]` 3.7 The reproduction record is not in the diff — it is in this plan, under "Reproduction".
    - `[false]` `[reject]` 3.8 The catalogue state, the changelog line, the scroll to the top and one changed expectation are not named by the ticket — all four are in the plan and follow from its requirements.

## Design Notes

- **Half of what:** the height under the header. The ticket says "half of the window's content" and, in its check, "the list keeps half of the height"; only this reading gives the list its half.
- **Case B's order:** the close sheet leaves and closes the window as soon as the last creation it waits for ended. So the reachable order is: the first creation is listed under the waiting sheet, the user cancels, the second is listed. If the code allows both under the sheet, use that order.
- **A failure about the project that now exists:** today every success of the same creation ends it, with warnings because the slot was replaced, without them by the rule in `_handle`. Requirement 3 keeps a failure beside the warnings of *another* project; "Conversion failed" beside "Converted plain" would be untrue. So the rule in `_handle` applies with and without warnings.
- **An opened project's warnings:** the window closes with that open, so this message is seen only in the catalogue. It goes into the list like a warnings message, and the failure goes, as today.
- **Keys:** Flutter keeps a message's element and semantics node only when each message has its own key. Without one, inserting at the top rewrites the first node's text, and VoiceOver announces both.

## Verification

**Commands** (repo root; paths relative to `app/`):

- `cargo make test-app test/features/projects` · `test/features/home` · `test/widgetbook` · `test/app` · `test/architecture` · `test/l10n` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` -- expected: no findings
- `dart format --set-exit-if-changed` on the touched files in `app/` -- expected: nothing changed

**Manual checks (if no CLI):**

- By the orchestrator, not the implementer: the catalogue (`flutter run -d macos -t widgetbook/main.dart` from `app/`, Marionette `zanshinCatalogue.open`), `projects/projects-window/several-messages` and `…/broken-config-file`, night and paper: the failure on top, each message as it looks alone, the list keeps half.

### Verification notes

**Checks** (after the last code change)

- `cargo make test-app`: `test/features/projects` 492 passed · `test/features/home` 174 passed (`listed_project_toast_test.dart` unchanged) · `test/widgetbook` 663 passed · `test/app` 204 passed · `test/architecture` 4 passed · `test/l10n` 7 passed
- `cargo make --allow-private test-dart-analyze`: 0 findings
- `dart format --set-exit-if-changed` on the five touched Dart files: nothing changed
- After the review's patches (tests and `Window.prompt.md` only, no production code): `test/features/projects` 495 passed, analyze 0 findings, format nothing changed. The other folders were not run again; their inputs did not change.
- Visual check in the catalogue (macOS, Marionette), `several-messages` and `broken-config-file`, night and paper: the failure stands on top, each message looks as it does alone, the messages end at half of the height under the header and the list keeps the rest. The cut has no edge of its own: the list follows directly below the last visible line.
- Not run: the full gate (gate rule); VoiceOver's speech; the case in the real app with two windows.

**Witnesses** (`projects_window_test.dart`, group "several messages"; seen failing before the change)

- Wait and Open: … (case A) and two creations … (case B): see "Reproduction".
- a listed clone's warnings show above a failure, whose file still opens …: expected `['Cloned repo', 'Could not open top']`, actual `['Cloned repo']`
- a save that does not repair the project …: the new failure never showed, because the warnings message had dropped the repair (timeout waiting for 'the store is broken')
- a failure takes the place of an earlier one …: expected `['Could not open api-server', 'Cloned repo']`, actual `['Could not open api-server']`
- a second project that fails on the file the user is repairing …: expected `['Could not open api-server']`, actual `[]`
- ✕ of the warnings message leaves the failure …: expected `['Could not open top']`, actual `[]`
- ✕ of the failure leaves the warnings message …: expected `['Cloned repo']`, actual `[]`
- ✕ of one of two warnings messages that say the same …: expected two titles, actual one
- at 900 × 640 / 680 × 440 long warnings take half …: "A RenderFlex overflowed by 287 / 487 pixels on the bottom"
- a message that comes while the messages are scrolled down …: top of the message expected below 52, actual 52.0 (nothing scrolled)
- for VoiceOver a second message is a new live region …: expected 2 messages, found 1

**Witnesses by taking one detail back** (these tests failed earlier in the red run, or passed as guards)

- without the jump to the top, "a message that comes while …": expected 52, actual -529.0
- without the key, "for VoiceOver …": the shown message's semantics node id expected 62, actual 64; "✕ of one of two …": another element
- without the "same project" rule for a listing with warnings, "a failed creation / conversion goes when the same one is listed …": expected `['Converted plain']`, actual `['Converted plain', 'Conversion failed']`
- with `removeProject` looking only at the newest message, "Remove from list takes the failure about that project away below a warnings message, which stays; saving the failure's file opens nothing": expected `['Cloned repo']`, actual `['Cloned repo', 'Could not open top']`
- with `_createAgain` clearing every message, "the Retry of a failed creation takes that failure away and leaves another project's warnings": expected `['Cloned repo']`, actual `[]`

**Guards** (pass before and after): a failed creation / conversion goes when the same one is listed with warnings later · a short message takes its own height and does not scroll. With the messages in their scroll area: with the focus on the ✕ of a long message, Page Down scrolls the messages. Two failures after another alone pass today too; the test has a warnings message between them, which made it red.

The catalogue test "projects/projects-window/several-messages …" covers the new use case; it came with the use case and changes no app behaviour.

## Auto Run Result

Status: built

**Summary:** The Projects window keeps several messages, the newest at the top. A message with jj's warnings stays until its ✕ or until the window closes; at most one failure shows beside them, and the next failure replaces it. Together they take at most half of the height under the header and scroll beyond that. Cases A and B both reproduced and are fixed. A second project that fails on the config file being repaired for the first one now keeps its message too.

**Files changed**

- `app/lib/src/features/projects/projects_window.dart` -- the list of messages, its rules and its scroll area
- `app/test/features/projects/projects_window_test.dart` -- group "several messages"; one older expectation follows requirement 3
- `app/widgetbook/folders/projects.dart`, `app/widgetbook/demo_projects_window.dart`, `app/test/widgetbook/catalogue_smoke_test.dart` -- the use case "Several messages"
- `_bmad-output/implementation-artifacts/design_system/components/window/Window.prompt.md`, `readme.md` -- the contract and its changelog line

**Review:** four lenses, 27 findings.

- Patched: 2 medium entries (the missing tests for "Remove from list" and for a creation's Retry beside a warnings message), 2 low ones (the sentence in `Window.prompt.md` that claimed too much; a guard for Page Down).
- Deferred: 1 low entry (the message about a missing folder stays after its project was removed from the list).
- Rejected: the other findings, each with its reason in the Review Triage Log. The ones that are true but not worth a change: the scroll bar covers the empty right edge of the ✕ while messages scroll; no focus target of its own after a ✕ or a replaced failure; the same "Dismiss" label on every ✕; no name for the scroll area; the long paragraph in `Window.prompt.md`; warnings that go with the window, which the ticket excludes.

**Follow-up review recommended:** no. Two medium entries were patched, both by adding tests for code that was already right; no unverified risk is left that a second review could name.

**Verification:** see "Verification notes". Targeted tests, analyze, format and the visual check passed. The full gate runs at the end of the story loop.

**Residual risks**

- What VoiceOver speaks was not heard; the test reads the semantics tree.
- While messages are cut at half of the height, nothing marks the cut but the cut-off text and the scroll bar, which shows only while scrolling.
- The design system was changed in the repo only; publishing it is Ralph's.
