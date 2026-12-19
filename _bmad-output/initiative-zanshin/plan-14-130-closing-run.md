---
title: "Story 14.130 closing run: the design system shows a failed fetch as the app does, and says what the leave dialog shows"
type: bugfix
ticket: ''
created: '2026-12-19'
status: built
baseline_revision: 'e7192620b93d0f0832ac5d6eedf012cc3ae594cb'
route: oneshot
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
  - _bmad-output/implementation-artifacts/design_system/components/overlays/Notifications.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md
warnings: [multiple-goals] # two small items of one story, each too small for a run of its own
deferred:
  - summary: >-
      The catalogue's failed leave dialog shows a text that the app never says: "Failed to push some refs to 'origin'",
      then "Hint: Fetch first, then push again."
    evidence: |-
      Found by project-rules and design-and-wording, checked in the code. When git writes "error: failed to push some refs
      to …", jj-lib 0.48 reads the results of the single refs and does not pass the line on (`parse_git_push_output` in
      `lib/src/git_subprocess.rs`), so the app shows "Failed to push some bookmarks". The app writes jj's hints without
      "Hint:" before them (`jjTextWithHints`). Older than Story 14.130, and the items of this run do not name the
      catalogue. The fix: the reason is "Git process failed: External git program failed:" and, on the next line, the
      constant `_unreachable` of the same file; the mark above it says "jj's text, then git's". `ConfirmDialog.prompt.md`
      has this example now.
    location: >-
      app/widgetbook/folders/sync.dart:174, `_Leave.failed`
    severity: low
  - summary: >-
      The catalogue's tooltip of a failed fetch begins with "Fetch failed: ", which the app never says.
    evidence: |-
      Found by intent-alignment and design-and-wording, checked in the code. `_fetchFailedEntry` in `sync_model.dart`
      gives the tooltip jj's text alone. The sample says "Fetch failed: Failed to parse revset: Syntax error". Older than
      Story 14.130, and the items of this run name only the design system. The fix: the sample begins with "Failed to
      parse revset: Syntax error". The columns of its diagram do not depend on that line.
    location: >-
      app/widgetbook/folders/controls.dart:1585, `_tooltipDiagram`
    severity: low
---

<intent-contract>

## Intent

**Problem:** Two items that Story 14.130 deferred, both in the design system. (1) The UI kit and the Notifications card show a failed fetch as "Fetch failed — …", a text that the app never says. (2) Two sentences say that the dialog on leaving a project shows "git's reason"; it shows jj's whole text, with jj's line above git's.

**Approach:** (1) The kit's message is git's line "fatal: unable to access 'https://example.com/a/b.git/': Could not resolve host: example.com" in mono, the card's message starts with "Invalid", and `_ds_bundle.js` is compiled again. (2) The two sentences, in `ConfirmDialog.prompt.md` ("Failed") and in `readme.md` (PUSH, "Leaving asks about a running push or fetch"), say what the dialog shows. Nothing of the app changes.

</intent-contract>

## Implementation Notes

Oneshot: four lines of text, one new case in a helper of the kit, and the compiled bundle.

Both items are real, checked in the code:

- Item 1: `_fetchFailedEntry` in `sync_model.dart` shows git's lines, or jj's text when something else failed, and nothing before it. The row in Notifications draws that text in mono, semibold only while the message is new (`_rowStyle` in `notifications_rail_item.dart`).
- Item 2: `_Failures` in `leave_sheet.dart` shows `failure.reason`, which is `jjErrorText(error)` for a fetch and `pushFailureText(failure)` for a push. Neither leaves out jj's line. A test in `leave_sheet_host_test.dart` expects "Git process failed: External git program failed:" above git's lines.

How:

- The kit's `{ mono }` draws a `<code>`, which is always semibold: right for a bookmark name, wrong for a whole message that has been seen. So `ZKToastText` gets a case `{ git }` that sets only the font, as the example in `Notifications.prompt.md` does.
- The readme's entry of 2026-12-19 names the places that show git's line. The kit and the card join them there.
- The card's message is jj's text about a broken config, not git's, so it begins with "Invalid" and gets no mono around it: the diagram in it has its own.
- `bundle_check.js` with `DS_FIX` compiled the one block that differed, `ui_kits/desktop/app.jsx`, and its source hash.

Files, all below `_bmad-output/implementation-artifacts/design_system/`: `ui_kits/desktop/app.jsx`, `_ds_bundle.js`, `components/overlays/notifications.card.html`, `components/controls/ConfirmDialog.prompt.md`, `readme.md`.

After the review:

- The note above about the card's mono was wrong. The app draws the whole row in mono when its tooltip would only repeat the text (`_toastText` in `notifications_rail_item.dart`), so the words around the diagram too. The card does so now.
- The app's mono row is 11.5px (`ZsType.id`), not the 12.5px of the other rows. The kit, the card and the example in `Notifications.prompt.md` have `--fs-id` now.
- The example under "Failed" in `ConfirmDialog.prompt.md` showed a line of git's that jj never passes on. It shows jj's line and git's line now, as the sentence above it says. That sentence got a second one for a push whose refs the remote refused.

`components/overlays/Notifications.prompt.md` joined the files.

## Plan Change Log

## Review Triage Log

### 2026-12-19 — Review pass

The lenses got the diff without this plan file, because only the edge-case lens may see it. Three others found it on their own and quote it.

- verdicts: 23 findings — high 0, medium 0, low 21, false 2, maybe-false 0
- findings:
  - `[low]` `[patch]` (blind-hunter) The example under the corrected "Failed" sentence still shows "Failed to push some refs to 'origin'". — True. jj-lib 0.48 does not pass this line of git's on, so the dialog cannot show it. The example has jj's line, then git's line.
  - `[low]` `[patch]` (blind-hunter) The card's failed fetch is not in mono, but the app's is. — True: `_toastText` draws the row in mono when the tooltip only repeats it, and a test checks that. The whole message is in mono now.
  - `[low]` `[patch]` (blind-hunter) The kit's mono text has the wrong size. — True: 12.5px, the app has 11.5px. The kit, the card and the example in `Notifications.prompt.md` use `--fs-id`.
  - `[false]` `[reject]` (blind-hunter) The case `git` would be wrong in a toast, whose text is not in mono. — Nothing sends it through `showToast`; only the list's first message has it. The comment now says that it is for a row of the list.
  - `[low]` `[reject]` (blind-hunter) The kit's failed fetch has no Retry. — True and older. The kit has no fetch that could run again, so this needs a new action, not a correction.
  - `[low]` `[reject]` (blind-hunter) The message names an address that none of the kit's remotes has. — True, but the item gives this line word for word, and the other examples have it too.
  - `[low]` `[reject]` (blind-hunter) No example shows git writing several lines. — True. The rule says it in words, and the item gives one line.
  - `[low]` `[patch]` (blind-hunter) The log entry leaves out the dialog's text and the bundle. — Added, with the sentence that the dialog keeps jj's line.
  - `[low]` `[reject]` (blind-hunter) No rule says that a failed fetch has nothing before its text. — `Toast.prompt.md` and `Notifications.prompt.md` name "The push failed: " as a push's beginning and show a fetch without one. A further rule is not worth it.
  - `[low]` `[patch]` (blind-hunter) After the change "the reason is then …" refers to nothing. — It says "the text is then …". "jj's reason" for a failed clone is true and stays.
  - `[low]` `[patch]` (edge-case-hunter) The kit's mono row is 12.5px, the app's 11.5px. — The third finding again.
  - `[false]` `[reject]` (intent-alignment) No test reads the changed texts, and the diff does not show which checks ran. — The change alters no behaviour of the app. `bundle_check.js` compares the block's code, and the pictures show the texts. Both are under "Verification".
  - `[low]` `[patch]` (intent-alignment) The words around the card's diagram are not in mono, as they are in the app. — The second finding again.
  - `[low]` `[defer]` (intent-alignment) A tooltip in the catalogue still begins with "Fetch failed: ". — True and older. The items name only the design system. It is in `deferred:`.
  - `[low]` `[reject]` (intent-alignment) The description of `leaveNothingRecorded` and a test's name still say "git's reason". — The item names two sentences of the design system and nothing else. The description says where the line stands, below git's lines, and that is still true.
  - `[low]` `[patch]` (intent-alignment) The log entry does not name the dialog's text and the bundle. — The eighth finding again.
  - `[low]` `[patch]` (project-rules) "jj's whole text" is untrue for a push whose refs the remote refused. — True: that failure is only "Failed to push some bookmarks", and the names and hints go elsewhere. The card says so in a sentence of its own, and the words that the item gives stay.
  - `[low]` `[patch]` (project-rules) The example contradicts the new sentence. — The first finding again. The catalogue has the same text, see `deferred:`.
  - `[low]` `[patch]` (project-rules) The card's failed fetch does not look as the app draws it. — The second finding again.
  - `[low]` `[patch]` (design-and-wording) The example still shows the old form, and so does the catalogue. — The first finding again. The catalogue's part is older and outside the items, so it is in `deferred:`.
  - `[low]` `[patch]` (design-and-wording) The card draws jj's message in the sans font. — The second finding again.
  - `[low]` `[patch]` (design-and-wording) The kit's line is one size larger than the app's, and the comment says that only the font changes. — The third finding again. The comment is new.
  - `[low]` `[defer]` (design-and-wording) A tooltip in the catalogue still begins with "Fetch failed: ". — See the fourteenth finding.

The lens `verification-gap` reported no finding.

## Verification

**Commands:**
- `bundle_check.js` on the page `design-system-preview` -- expected: `differing 0, stale hashes 0`
- `render_check.js` in headless Chromium (`design-artifacts`, section E) -- expected: `0 failed`
- `flutter test test/design` in `packages/zanshin_ui` -- expected: all pass
- `cargo make test-app test/widgetbook/ds_manifest_parity_test.dart` -- expected: all pass
- `rg "Fetch failed|origin is unreachable|git's reason (with|in mono)" _bmad-output/implementation-artifacts/design_system` -- expected: no match

**Manual checks (if no CLI):**
- The kit (`ui_kits/desktop/index.html`) with the list of the bell open, in Night and in Paper: the failed fetch is git's line in mono, semibold while new and regular after the list was closed and opened again
- `components/overlays/notifications.card.html`: the first row starts with "Invalid", and the card keeps its height

**Outcomes** (2026-12-19, on the final code unless noted):

- `bundle_check.js` -- `blocks 78, differing 0, stale hashes 0`. Before the bundle was compiled again: one block and its hash, `ui_kits/desktop/app.jsx`
- `render_check.js` in headless Chromium -- `450 passed, 0 failed`, before the review fixes and after them
- `flutter test test/design` in `packages/zanshin_ui` -- 83 passed
- `cargo make test-app test/widgetbook/ds_manifest_parity_test.dart` -- 1 passed, before the review fixes, which touch nothing that it reads
- `rg` for the old texts -- no match
- The kit in headless Chromium, the bell's list open -- in Night, new and unfolded: git's line in mono, 11.5px, semibold, on three lines. In Paper, after the list was closed and opened again: the same, regular, folded to two lines
- The card, in Night and Paper -- the failed fetch begins with "Invalid", in mono, folded to two lines, and the card is as high as before. Unfolded, the diagram scrolls sideways and the words around it do not
- The catalogue was not started: no Dart code changed, so it shows what it showed before
- The full gate was not run (gate rule)

**Witnesses:** none. The run changes documents, the kit and a card of the design system, and no behaviour of the app.

## Auto Run Result

Status: built

**Summary:** Both items are fixed. The design system shows a failed fetch as the app does, and says what the dialog on leaving a project shows after a failure.

1. "Fetch failed — …" in the UI kit and the Notifications card: **fixed**. The kit has git's line in mono, the card's message begins with "Invalid", and `_ds_bundle.js` is compiled again. The card's message is now in mono as well, because the app draws the whole row so.
2. "git's reason" for what the leave dialog shows: **fixed**. Both sentences have the wording that the item gives. The example below the one in `ConfirmDialog.prompt.md` showed a text that the app cannot show, so it has jj's line and git's line now. A further sentence there says what shows when the remote refused some bookmarks or tags.

**Files changed**, all below `_bmad-output/implementation-artifacts/design_system/`:

- `ui_kits/desktop/app.jsx` -- git's line as the kit's failed fetch, and the case `git` in `ZKToastText` that draws it
- `_ds_bundle.js` -- the compiled block of `app.jsx` and its source hash
- `components/overlays/notifications.card.html` -- jj's text without "Fetch failed — ", in mono
- `components/overlays/Notifications.prompt.md` -- the size of git's line in the example, 11.5px as in the app
- `components/controls/ConfirmDialog.prompt.md` -- "Failed" and its example
- `readme.md` -- "Leaving asks about a running push or fetch", and the log entry of 2026-12-19

**Review:** 23 findings of six lenses, one of them without any.

- Patched: 6 entries, all low. The example under "Failed"; the card's message in mono; the size of mono text in a row; the log entry; "the text is then"; what the dialog shows when the remote refused refs.
- Deferred: 2 entries, both low and older than Story 14.130, both in the catalogue: its failed leave dialog shows "Failed to push some refs to 'origin'", and a tooltip begins with "Fetch failed: ". Neither needs a decision of Ralph's. The items name only the design system.
- Rejected: 7 findings, with their reasons in the triage log. The case `git` in a toast; no Retry in the kit; an address that is none of the kit's remotes; no example with several lines of git's; no rule that a fetch has nothing before its text; no test that reads the changed texts; "git's reason" in the description of `leaveNothingRecorded` and in a test's name.

**Follow-up review:** not recommended. Patched: 0 high, 0 medium, 6 low.

**Verification:** the checks and their outcomes are above. The full gate was not run (gate rule of the loop).

**To look at:** no use case of the catalogue changed, and nothing in the app. In the design system: the list behind the bell in `ui_kits/desktop/index.html`, and `components/overlays/notifications.card.html`.

**Residual risks:**

- The design system is not published yet. The loop does that after its gate.
- Until the two deferred items are fixed, the catalogue shows two texts that the app never says.
