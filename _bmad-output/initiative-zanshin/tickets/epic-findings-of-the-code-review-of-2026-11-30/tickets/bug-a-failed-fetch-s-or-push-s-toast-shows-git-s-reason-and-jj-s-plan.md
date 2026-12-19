---
title: "A failed fetch's or push's toast shows git's reason, and jj's texts have no empty line before a hint [fix] [UI]"
type: bugfix
ticket: 130
created: '2026-12-19'
status: built
baseline_revision: '7e1314476d48518b61be5bbf6679820e6cca3db2'
route: full
route_source: auto
risk: low
review: thorough
review_source: pinned
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment, project-rules, design-and-wording]
review_loop_iteration: 0
followup_review_recommended: false
context:
  - .claude/skills/story-loop/run-rules.md
  - _bmad-output/project-context.md
  - _bmad-output/initiative-zanshin/architecture-zanshin/architecture-zanshin.md
  - _bmad-output/initiative-zanshin/glossary.md
  - _bmad-output/implementation-artifacts/design_system/components/overlays/Toast.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/overlays/Notifications.prompt.md
warnings: [oversized]
deferred:
  - summary: >-
      For Ralph: the toast of a failed fetch and its row do not say that a fetch failed, while the card says "failures
      say what failed".
    evidence: |-
      Rule: Toast.prompt.md, first bullet: "failures say what failed". BUG-01 of 14.130 gives the text: git's first line
      and nothing before it. A push has the lead "The push failed: ". A fetch's row can read "fatal: Could not read from
      remote repository."; only Retry points at the fetch, and it goes when the project was closed.
      Either the fetch gets the lead "The fetch failed: " (`_fetchFailedEntry`, like `toastPushFailed`), or the card's
      bullet says: "failures say what failed; a failed fetch's toast shows only the reason (below)".
      Proposal: the lead, because a message in the list must make sense without the click that caused it.
    location: >-
      app/lib/src/features/sync/sync_model.dart, _fetchFailedEntry
    severity: low
  - summary: >-
      For Ralph: AD-12 says that jj's words are shown as they are; the toast of a failed fetch or push leaves out a line
      of jj's, as 14.130 asks.
    evidence: |-
      architecture-zanshin.md, AD-12, second point ("Texts from elsewhere are shown as they are: the words of jj and
      Git, …") against Toast.prompt.md, "A failed fetch or push". A reader of AD-12 would put jj's line back.
      New text for that point: "Texts from elsewhere are shown as they are: the words of jj and Git, the errors of our
      crates, of Dart and of macOS, and the menu entries that macOS provides (`MainMenu.xib`). A toast and its row in
      Notifications may leave out or sum up lines of jj's only where the card `Toast.prompt.md` says so. Dates get their
      form from `intl`."
    location: >-
      _bmad-output/initiative-zanshin/architecture-zanshin/architecture-zanshin.md, AD-12
    severity: low
  - summary: >-
      The UI kit and the Notifications card still show "Fetch failed — …", a text that the app never says.
    evidence: |-
      design_system/ui_kits/desktop/app.jsx:122 and its compiled copy _ds_bundle.js:8491 say "Fetch failed — origin is
      unreachable"; components/overlays/notifications.card.html:32 says "Fetch failed — Invalid
      `remotes.origin.fetch-bookmarks`…". Rule: Notifications.prompt.md, "A row". The fix: the kit shows git's line
      "fatal: unable to access 'https://example.com/a/b.git/': Could not resolve host: example.com" in mono, the card
      starts with "Invalid", and the bundle is built again.
    severity: low
    resolved: >-
      2026-12-19 — fixed (plan-14-130-closing-run, commit 905f939c): the kit shows git's line and the card starts with
      "Invalid", both in mono; the bundle is built again.
  - summary: >-
      Two sentences of the design system say that the dialog on leaving shows "git's reason"; it shows jj's whole text.
    evidence: |-
      `leave_sheet.dart` shows `failure.reason`: jj's line, then git's lines, as 14.130 keeps it.
      ConfirmDialog.prompt.md, "Failed": "The body has git's reason in mono, then …" becomes "The body has jj's whole
      text in mono (when git failed: jj's line "Git process failed: External git program failed:", then git's lines),
      then …". readme.md, PUSH, "Leaving asks about a running push or fetch": "after a failure, git's reason with Keep
      Open" becomes "after a failure, jj's whole text with Keep Open".
    severity: low
    resolved: >-
      2026-12-19 — fixed (plan-14-130-closing-run, commit 905f939c): both sentences say that the dialog shows jj's whole
      text.
  - summary: >-
      A long failure of one line that is not git's is cut in the toast of a failed fetch or push, and has no tooltip.
    evidence: |-
      Example: "Git process failed: Could not execute the git process, found in the OS path '…'". The condition
      `git != null || text.contains('\n')` gives a tooltip only to git's lines and to several lines; BUG-06 of 14.130
      asked to leave that as it was. The row in Notifications has the whole text. The fix: always set the tooltip. The
      toast of a refused Track has the same condition (home_page_view_model.dart:131).
    location: >-
      app/lib/src/features/sync/sync_model.dart:1217, :1285
    severity: low
---

<intent-contract>

## Intent

**Traces:** R18

**Problem:** When git fails a fetch or a push, the toast shows only jj's line "Git process failed: External git program
failed:"; git's reason is in the tooltip alone. And where jj's text ends with a line break, an empty line stands between
it and jj's hints.

**Approach:** The toasts of a failed fetch and a failed push leave jj's line out of their message and their tooltip, so
the toast draws git's first line and the row in Notifications shows all of git's lines. One shared helper joins jj's
text and its hints without the line break at the text's end, wherever jj's text can end with one.

## Boundaries & Constraints

**Always:**
- "jj's line" is `Git process failed: External git program failed:` (fetch, push). A check of the remotes has another
  wording, `External git program failed:`.
- Only jj's line goes, and only in the toast of a failed fetch or push, its tooltip and its row in Notifications. jj's
  and git's words stay otherwise as they are, also the line breaks inside a text.
- The reason in `SyncFailure` stays whole: the dialog on leaving shows it.

**Never:**
- Change what these show: the dialog on leaving, the Push window's notes (beyond the empty line before a hint), the
  dialog after a failed clone, the message of a failed check of the remotes.
- Touch Rust, the FFI or jj's behaviour. git's lines before its first `fatal:` or `error:` are ticket 14.143.
- Change the desktop kit (`ui_kits/`, `_ds_bundle.js`) or any card but the ones named below.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| BUG-01, 03, 04 | Fetch, two lines of git | jj's line, `fatal: …`, a second line, a line break at the end | The toast draws git's first line; tooltip and row show both lines, without jj's | Retry stays |
| BUG-03 | Fetch, one line of git | jj's line, `fatal: …`, a line break | The line in the toast and in the tooltip | Retry stays |
| BUG-02, 03, 04 | Push after a delete (`pushNow`), the same two | as above, in `PushFailure.message` | "The push failed: " and the same; tooltip and row begin with "The push failed: " too | Error toast |
| BUG-05 | git wrote nothing | jj's line alone, with or without a line break | jj's line, no tooltip (push: after "The push failed: ") | Error toast |
| BUG-06 | Another failure | A fetch refused because of the config, with hints; a push refused with a hint because the remote has another object format | Text and tooltip as today | Error toast |
| BUG-07, 08 | jj's text with a hint | Two lines, a line break at the end, one hint | Three lines, none empty | — |
| R18 | The dialog on leaving waited for the Push window's push, which fails | jj's line and git's lines | The dialog shows all of them, the toast and its row only git's | — |

</intent-contract>

## Code Map

All in `app/`, unless the path says otherwise.

- `lib/src/features/sync/sync_model.dart`
  - `:43` `_gitReason` -- cuts the check's line already. Keep its result for every input, also its `.trim()` at the start.
  - `:1203` `_fetchFailedEntry`, `:1272` `_pushFailedEntry` -- the only places where jj's line goes. Both set `tooltip`
    only for a text with a line break and draw one line (`ZsToast.maxLines` is 1).
  - `:992` hands `failed.reason` to `_pushFailedEntry`: the push that the dialog on leaving waited for.
  - `:1408` joins without the cut (the op log that an Undo of two pushes reads). `:1520` `_errorText` joins with it.
- `lib/src/features/sync/push_outcome.dart:54` `pushFailureText` -- with the cut; the Push window's note uses it too.
- Joins without the cut: `lib/src/features/sync/push_sheet.dart:460`; `lib/src/features/sync/push_sheet_model.dart:276`,
  `:1457`, `:1509` (a `PushFailure`: use `pushFailureText`), `:1511`; `lib/src/features/home/home_page_view_model.dart:122`;
  `lib/src/features/graph/ignore_dialog.dart:145`.
- `lib/src/features/graph/graph_toasts.dart:377` `_refusal` -- builds spans, because the hints have another style than a
  text of several lines. Cut the text there with `trimRight()`, before the check for a line break.
- `lib/src/features/projects/projects_window.dart:1723` `_leaveFailure` -- use the helper. `:1245` `_noteFailed` keeps a
  list, one widget per line, and cuts already: leave it.
- `lib/src/features/notifications/notifications_rail_item.dart:587` -- read-only. The row shows the toast's `message`, in
  mono when the tooltip equals it and `tooltipMono` is set.
- Read-only, no change: `push_sheet.dart:1298`, `:2408` (jj's own sentences, never with a line break at the end),
  `graph_error_card.dart` (cuts already).
- Tests to change: `test/features/sync/sync_model_test.dart:381` (fetch) and `:1506` (push).
- Tests to extend, one per joining place: `test/features/sync/push_sheet_test.dart:803` (both notes),
  `test/features/sync/push_sheet_model_test.dart:1627` (change refusal, fix-it, check; add a check that answers a
  `PushFailure`), `sync_model_test.dart:1752` (op log), `test/features/home/home_page_test.dart:975`,
  `test/features/graph/graph_toasts_test.dart:915`, `test/features/graph/ignore_dialog_test.dart:1065`.
- `test/features/sync/leave_sheet_host_test.dart:458` -- the push of the Push window that the dialog waited for.
- `test/features/sync/sync_island_test.dart` -- a rig with the toasts and the Notifications list side by side (`said`,
  `rows`, `push`): the surface for BUG-01 to BUG-06.
- Helpers: `test/helpers/fake_remote_sync.dart:471` `gitRefusal`, `gitFetchRefusal`; `test/helpers/toast_lines.dart`.
- `test/conformance/remote_sync_conformance_test.dart:225`, `:287` -- the push and the fetch at a remote git cannot reach,
  for the fake and for a real worker; the wrapper lines are literals there.
- `widgetbook/folders/sync.dart` -- `_PushWarning` is the pattern for a toast's use case; `_unreachable` (`:938`) has the
  check's wording, though a push's text begins with jj's line.
- `widgetbook/folders/notifications.dart:213` -- `fetchFailed` shows a text that the app never shows.

## Tasks & Acceptance

**Execution:**
- [x] `test/…` (the tests above) -- write or change them first and see each behaviour test fail on today's code --
  witnesses.
- [x] `lib/src/jj_error_text.dart` (new) -- the helper that joins jj's text and its hints, the same for a
  `ZanshinFfiException`, the two wrapper lines as constants, and the function that gives git's lines below one of them --
  one place for all.
- [x] the joining places of the Code Map -- use the helper, and remove the private copies -- BUG-07, BUG-08.
- [x] `lib/src/features/sync/sync_model.dart` -- cut jj's line in the two entry builders only, and set the tooltip
  whenever git wrote something -- BUG-01 to BUG-06.
- [x] `test/conformance/remote_sync_conformance_test.dart` -- compare with the app's constants, and add the push: its
  failure's text begins with jj's line, then git's `fatal: `.
- [x] `widgetbook/folders/sync.dart` -- a use case "Failed fetch and push" under "Sync island" that shows both toasts of
  the app's own `SyncModel`, with jj's real wording; correct `_unreachable`. `widgetbook/folders/notifications.dart` --
  `fetchFailed` shows git's line.
- [x] `_bmad-output/implementation-artifacts/design_system/components/overlays/Toast.prompt.md`, `Notifications.prompt.md`
  -- state BUG-01 to BUG-05 and BUG-07; their examples of a failed fetch, and the two in
  `components/controls/feedback.card.html`, show git's line. `readme.md` there -- a dated entry in its list of changes.

**Acceptance Criteria:**
- BUG-01: WHEN git fails a fetch, the toast shall draw git's first line, without jj's line.
- BUG-02: WHEN git fails a push, the toast shall draw "The push failed: " and git's first line.
- BUG-03: The tooltip of this toast shall show all of git's lines, also when git wrote only one.
- BUG-04: The message's row in Notifications shall show all of git's lines, without jj's line.
- BUG-07, BUG-08: WHERE the app shows jj's text with hints, no empty line shall stand before the first hint, and the line
  breaks inside the text shall stay.
- BUG-09: The cards for the toast and for Notifications shall state BUG-01 to BUG-04 and BUG-07.
- BUG-10: New tests shall fail without the fix and pass with it, for each row of the matrix that changes a text.
- BUG-11: IF a reproduction passes on today's code, THEN the plan shall record the proof under `## Auto Run Result`.

## Implementation Notes

## Plan Change Log

## Review Triage Log

### 2026-12-19 — Review pass
- verdicts: 34 findings — high 0, medium 0, low 20, false 14, maybe-false 0
- findings:
  - `[low]` `[defer]` (blind-hunter) The toast of a failed fetch does not say that a fetch failed — true, and true before: jj's text had no lead either. BUG-01 gives the exact text, and `Toast.prompt.md` says "failures say what failed". In `deferred`, for Ralph.
  - `[false]` `[reject]` (blind-hunter) `gitLinesBelow` cuts the joined text, so a hint can pass as git's — no failure has jj's line and a hint: `NetworkError` has none (`mutate.rs:609`), and the only git failure with one is the object-format mismatch, whose text is "The remote repository uses a different object format" (`git_subprocess.rs:76` at v0.48.0).
  - `[low]` `[defer]` (blind-hunter) A long one-line failure that is not git's is cut without a tooltip — true and old; BUG-06 asks for today's text. The row in Notifications has it whole. In `deferred`.
  - `[low]` `[reject]` (blind-hunter) The two entry builders repeat the cut and the tooltip condition — four lines, side by side in one file, each with its own test. A shared function would have to return a pair; nobody meets a difference in use.
  - `[low]` `[patch]` (blind-hunter) The description of `toastPushFailed` says "jj's text, verbatim" — corrected in `app_en.arb`, the generated doc comment follows.
  - `[low]` `[patch]` (blind-hunter) The readme's new entry claims that all examples show git's line — it names the three files now.
  - `[low]` `[patch]` (blind-hunter) The Notifications card promises mono, its example is in the UI font — the example is mono now. The tooltip of a toast is described in the card's older bullets too, though `Toast.jsx` has none.
  - `[low]` `[patch]` (blind-hunter) The catalogue's sample `patternBroken` shows "Fetch failed — ", which the app never says — the lead is gone, and the sample has the app's tooltip.
  - `[low]` `[patch]` (blind-hunter) The test of "git's text of one line" expects no tooltip — its input lacked jj's line; both cases have it now and expect the tooltip.
  - `[low]` `[patch]` (blind-hunter) No unit test for `jj_error_text.dart`, and mono is asserted for the fetch's row only — the push's row has the assertion now. The functions need no test of their own: the widget and model tests fail without each of them.
  - `[low]` `[patch]` (blind-hunter) The comment on `syncFolder` is badly wrapped — rewrapped.
  - `[false]` `[reject]` (edge-case-hunter) Fetch: jj's line alone with a hint loses jj's line — cannot happen, as in the second row.
  - `[false]` `[reject]` (edge-case-hunter) Push: the same with `PushFailure.hint` — `push_error` (`push.rs:2125`) sets a hint only for a bad remote name and for the object format; neither text begins with jj's line.
  - `[false]` `[reject]` (edge-case-hunter) An empty context with hints starts with an empty line — no error of our crates has an empty text, and a missing one falls back to the code.
  - `[false]` `[reject]` (edge-case-hunter) `toastDrawnLines` leaves out a drawn empty line — its one caller (`sync_island_test.dart`) reads toasts that draw one line. The tests for the empty line compare the whole message.
  - `[low]` `[defer]` (edge-case-hunter) The UI kit still shows "Fetch failed — origin is unreachable" — true and old; the bundle must be rebuilt for it. In `deferred`.
  - `[low]` `[patch]` (verification-gap) A test says that git's text of one line gets no tooltip — same entry as the test row above.
  - `[false]` `[reject]` (intent-alignment) The tests do not show that the cause is in the visible part — the ticket says "cut where the toast ends". The picture of `sync/sync-island/failed-fetch-and-push` shows "Could not resolve host" in full.
  - `[false]` `[reject]` (intent-alignment) No real worker fails over https — the ticket asks for "a remote that git cannot reach". jj-lib words the line the same for every failure (`external_git_error`).
  - `[false]` `[reject]` (intent-alignment) The tests call `pushNow`, not the dialog for deleting — `project_scope.dart:401` hands exactly `sync.pushNow` to that dialog's flow.
  - `[false]` `[reject]` (intent-alignment) Tooltip and row are checked by content, and the fold is not — the fold is unchanged behaviour with its own tests; "Show more" is in the picture.
  - `[false]` `[reject]` (intent-alignment) Four texts are checked as model getters, the ignore dialog as a function — the widgets draw exactly these values (`ignore_dialog.dart:101`), and each test failed before the fix.
  - `[false]` `[reject]` (intent-alignment) `push_sheet.dart:1296` still joins without the cut — `rejection.message` is a sentence that our crate builds ("Won't push …", `push.rs:654`, `:682`), never with a line break at the end.
  - `[low]` `[defer]` (intent-alignment) The kit and its bundle contradict the readme's entry — same entry as the UI kit row; the readme is corrected.
  - `[false]` `[reject]` (intent-alignment) "Seen failing first" is not visible in the diff — it is under Witnesses in this plan.
  - `[false]` `[reject]` (intent-alignment) Changes beyond the intent: the use case, its samples, the card's `maxWidth`, the cut also without a hint — the first three let the change be looked at, which the loop asks for. The cut without a hint only drops a needless last line, and with it the mono that a graph refusal of one line got by mistake.
  - `[false]` `[reject]` (intent-alignment) The hint in the place of jj's line — as in the second row; the auditor found no path either.
  - `[low]` `[defer]` (project-rules) AD-12 says jj's words are shown as they are, the ticket cuts a line of them — both are written rules. In `deferred` with the new text, for Ralph.
  - `[low]` `[patch]` (design-and-wording) The kit shows the old text, and the readme says otherwise — the readme is corrected; the kit has its own entry in `deferred`.
  - `[low]` `[patch]` (design-and-wording) `patternBroken` and `notifications.card.html` keep "Fetch failed — " — the catalogue is corrected; the card is in `deferred` with the kit.
  - `[low]` `[patch]` (design-and-wording) The new example in the Notifications card is not mono — it is now.
  - `[low]` `[defer]` (design-and-wording) The toast of a failed fetch breaks "failures say what failed" — same entry as the first row, for Ralph.
  - `[low]` `[patch]` (design-and-wording) "git's reason" means two things now — the new bullet is named "A failed fetch or push". The two older sentences are inexact themselves; their correction is in `deferred`.
  - `[low]` `[patch]` (design-and-wording) The description of `toastPushFailed` follows the old rule — same entry as the row of the blind hunter.

## Design Notes

- **One helper, not one per file.** Twelve places repeat the join, four of them with the cut. They become one function in
  `lib/src/`, beside the app's other shared files. `pushFailureText` stays as the form for a `PushFailure` and calls it.

  ```dart
  String jjErrorText(ZanshinFfiException error) => jjTextWithHints(error.context ?? error.code, error.hints);
  ```

- **The cut of jj's line stays out of the helper and out of `_errorText`'s result.** Only the two entry builders know
  that they build a toast; everything else must show jj's whole text.
- **The push's tooltip keeps "The push failed: "**, as today. It then equals the message, so the row shows the text once
  and in mono, like a fetch's.
- **jj's line counts only at the start of the text.** "Git process failed: Line 3: …" stays as it is.
- A text with a hint never begins with jj's line today. If one ever does, its hints stay: the function cuts the start of
  the joined text.
- **How the change is made.** Files change through the Edit and Write tools only, never through `sed`, inline scripts or
  heredocs. The implementing subagent commits nothing and leaves the visual check to the run. It writes the witnesses and
  the checks it ran below `## Verification`.

## Verification

**Commands:**
- `dart format --set-exit-if-changed <each touched Dart file>` in `app/` -- expected: no change
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `cargo make test-app <path>` for each touched test file, for `test/features/sync`, `test/features/notifications`,
  `test/conformance/remote_sync_conformance_test.dart`, `test/widgetbook`, `test/architecture` and `test/l10n` --
  expected: all pass
- `flutter test test/design` in `packages/zanshin_ui` -- expected: all pass (the design system's files)

**Manual checks (if no CLI):**
- Visual check (run-rules.md): `sync/sync-island/failed-fetch-and-push`, `notifications/list/filled` and
  `notifications/list/repeated`, light and dark. Each toast names git's reason on one line, as `Toast.prompt.md` says; the
  row shows git's lines in mono, folded after two lines.

**Witnesses** (each test run on the code before the fix, failure as seen; all pass with the fix):

- BUG-01, 03, 04 -- `sync_island_test.dart`, "git fails a fetch with one line / with two lines: the toast draws git's first
  line, its tooltip and its row have all of git's": the toast was `Git process failed: External git program failed:`.
- BUG-02, 03, 04 -- the same two for "git fails a push": the toast began `The push failed: Git process failed: …`.
- BUG-01 to BUG-03 -- `sync_model_test.dart`, "git fails a fetch and says two lines: …" and "pushNow git's text of several
  lines ends with line breaks: …": jj's line stood in the text and in the tooltip.
- R18 -- `leave_sheet_host_test.dart`, "git's text of a failed push of the Push window …" and "… without the Push window …":
  the toast had jj's line. The dialog's text was right before and did not change.
- BUG-07, 08 -- an empty line stood before the first hint in each of these:
  - `push_sheet_test.dart`, "a refused plan shows the context, then each hint on its own line" and "a refused push shows the
    context, then each hint"
  - `push_sheet_model_test.dart`, "a change refusal, a fix-it failure and a failed check, thrown or answered, show jj's
    hints" (all four texts)
  - `sync_model_test.dart`, "jj refuses the read of the op log: its reason shows, and nothing is undone"
  - `home_page_test.dart`, "Story 11.22: Track all tracks every symbol …" (six later tests of the file failed only because
    this one stopped halfway; they pass again)
  - `graph_toasts_test.dart`, "Story 10.44: a multi-line refusal …" and "a refusal of one line that ends with a line break is
    no multi-line one: …"
  - `ignore_dialog_test.dart`, "jj's refusal of several files reads as the CLI prints it; …"

Five new tests of `sync_island_test.dart` passed before the fix too. They guard BUG-05 (git wrote nothing) and BUG-06 (other
failures), where the text must not change. Every reproduction of the bug failed, so BUG-11 has nothing to record.

**Checks run** (2026-12-19, on the final state, after the review fixes):

- `dart format --set-exit-if-changed` on the 21 touched Dart files that nobody generates: 0 changed.
- `cargo make --allow-private test-dart-analyze`: 0 findings.
- `cargo make test-app` with `test/features/sync`, `test/features/notifications`, `test/features/projects` (because of
  `_leaveFailure`), `home_page_test.dart`, `graph_toasts_test.dart`, `ignore_dialog_test.dart`,
  `remote_sync_conformance_test.dart`, `test/widgetbook`, `test/architecture`, `test/l10n`: 2455 pass. The three changed
  conformance cases ran for the fake and for a real worker.
- `flutter test test/design` in `packages/zanshin_ui`: 83 pass.
- A temporary test, deleted again, printed the toasts of `sync/sync-island/failed-fetch-and-push`: both show, each with git's
  line in its message and in its tooltip.
- Visual check in the catalogue, light and dark: `sync/sync-island/failed-fetch-and-push`, `notifications/list/filled`,
  `notifications/list/repeated`, `sync/push-sheet/two-pushes,-the-second-failed` as their cards say;
  `notifications/bell/callout` in light only.
- `feedback.card.html`, drawn at its own size in a browser: the long toast of the stack ran under the next column, so the
  stack got `maxWidth: "100%"`. Right after that.
- Not run: the full gate, as run-rules.md says.

## Auto Run Result

Status: built

**Summary.** When git fails a fetch or a push, the toast shows git's first line instead of jj's "Git process failed:
External git program failed:"; a push's still begins with "The push failed: ". Its tooltip and its row in Notifications
have all of git's lines, also when git wrote only one. jj's hints follow jj's text without an empty line, everywhere the
app joins them. The dialog on leaving, the Push window's note, the dialog after a failed clone and the message of a failed
check keep jj's whole text.

**Files changed**

- `app/lib/src/jj_error_text.dart` (new): joins jj's text and its hints, names jj's two lines, and gives git's lines below
  one of them.
- `app/lib/src/features/sync/sync_model.dart`: cuts jj's line in the two toasts, and sets their tooltip whenever git wrote
  something.
- `push_outcome.dart`, `push_sheet.dart`, `push_sheet_model.dart` (sync), `home_page_view_model.dart`, `ignore_dialog.dart`,
  `projects_window.dart`: use the shared join. `graph_toasts.dart`: cuts the line break at the end of jj's text.
- `app/lib/l10n/app_en.arb` and the generated `app_localizations.dart`: the description of `toastPushFailed` only.
- `app/test/…`: ten files, among them nine new tests in `sync_island_test.dart` and the push at a remote that git cannot
  reach in `remote_sync_conformance_test.dart`.
- `app/widgetbook/folders/sync.dart`: the use case "Failed fetch and push". `notifications.dart`: the two failed fetches
  show what the app shows.
- `design_system/`: `Toast.prompt.md`, `Notifications.prompt.md`, `feedback.card.html`, and an entry in `readme.md`.

**Review.** Six reviewers, 34 findings: 20 low, 14 false.

- Patched: 13 findings in 8 fixes, all low. The description of `toastPushFailed`, a test with the opposite rule for git's
  one line, mono in the row of a failed push, the sample `patternBroken`, a comment's line breaks, the name of the new
  bullet in `Toast.prompt.md`, the example in `Notifications.prompt.md`, the claim in `readme.md`.
- Deferred: 6 findings. Five items are in `deferred`, two of them for Ralph: a failed fetch's toast does not say that a
  fetch failed, and AD-12 needs a sentence about the lines of jj's that a toast leaves out. One of the five corrects two
  older sentences about the dialog on leaving, which came up with a patched finding.
- Rejected, low: the two builders of the toasts repeat four lines. A shared function would return a pair, and nobody meets
  a difference in use.
- Rejected, false:
  - A hint could take the place of jj's line (four findings). No failure has both: only a bad remote name and another
    object format bring a hint, and their texts begin otherwise.
  - An empty text of jj's before a hint: no error of our crates has one.
  - `toastDrawnLines` leaves out an empty line: its one caller reads toasts that draw one line.
  - The visible part of the toast, the fold of the row, https in a test with a real worker, the dialog for deleting, getters
    and a function instead of widgets (five findings): the ticket asks for less, other tests cover it, or the pictures
    show it.
  - `push_sheet.dart:1296` joins without the cut: its sentence is our own and never ends with a line break.
  - Witnesses that the diff cannot show: they are above.
  - Changes beyond the intent: they let the change be looked at.

**Follow-up review:** not recommended. Patched were 0 high, 0 medium, 13 low.

**Verification.** See "Checks run": format and analyzer without a finding, 2455 tests of `app` and 83 of the design system
pass, pictures taken in light and dark.

**To look at in the catalogue**

- `sync/sync-island/failed-fetch-and-push`: rest the pointer on a toast for its tooltip.
- `notifications/list/filled`: "Show more" in the first row.
- `notifications/list/repeated`: "Show more" for jj's diagram.
- `sync/push-sheet/two-pushes,-the-second-failed`: the note keeps jj's line.

**Only in the whole app:** a fetch from `https://nowhere.invalid/a/b.git`; a push to it after deleting a bookmark; the dialog
on leaving beside the toast of the same push; the Push window's note after `[user` in the file of `jj config path --repo`.

**BUG-11:** every reproduction failed on the code before the fix, so there is no proof to record.

**Residual risks**

- The cut depends on jj's exact wording. If a new jj words its line differently, the toast shows it again; the conformance
  tests for fetch and push then fail.
- Over ssh the toast says "fatal: Could not read from remote repository." without the cause. That is 14.143.
