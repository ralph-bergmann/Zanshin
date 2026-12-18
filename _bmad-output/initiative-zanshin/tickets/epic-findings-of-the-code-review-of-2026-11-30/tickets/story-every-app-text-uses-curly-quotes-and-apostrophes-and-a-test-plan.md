---
title: 'Every app text uses curly quotes and apostrophes, and a test checks the marks [fix] [UI]'
type: bugfix
ticket: '132'
created: '2026-12-18'
status: built
baseline_revision: '7da3c129c52cc40f1db7feed360a40e732ee5ce0'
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
  - _bmad-output/implementation-artifacts/design_system/readme.md
  - _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-every-app-text-uses-curly-quotes-and-apostrophes-and-a-test.md
  - .claude/skills/design-artifacts/SKILL.md
  - _bmad-output/implementation-artifacts/design_system/components/push/PushDialog.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/content/DiffView.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/settings/ImmutablePage.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/overlays/Toast.prompt.md
warnings: [oversized]
deferred:
  - summary: >-
      For Ralph: project-context.md does not name the test that checks the marks and words of the app's texts.
    evidence: |-
      `_bmad-output/project-context.md`, section "UI", describes `hard_coded_strings_test.dart` for the ARB texts, but
      not the new `text_marks_test.dart`, so whoever adds a text learns of the rule only from a red test.
      New text, at the end of the paragraph that begins "A word of jj's or the name Zanshin stays in the Dart code",
      after "Nothing finds the others.":
      `app/test/l10n/text_marks_test.dart` checks the marks and some words of every text in both ARB files. The design
      rules name them ("CONTENT FUNDAMENTALS").
    location: >-
      _bmad-output/project-context.md, section "UI"
    severity: low
  - summary: >-
      The delete sheet's warning has the wrong verb when a bookmark or tag is on two remotes: "Can’t be undone: origin,
      upstream loses the tag."
    evidence: |-
      `refDeleteNowNoteBookmark` and `refDeleteNowNoteTag` take the remotes as one joined text and always say "loses".
      With more than one remote it must be "lose", so the texts need the number of remotes. Older than this change;
      `app/test/features/bookmarks/ref_delete_flow_test.dart` expects the wrong verb. Story 14.133 does not name them.
    location: >-
      app/lib/l10n/app_en.arb:1893 and 1898
    severity: low
    resolved: >-
      2026-12-18 — fixed (plan-14-132-closing-run, commit 7d9cb2c9): both texts take the number of remotes and choose
      the verb with it.
---

<intent-contract>

## Intent

**Traces:** R16, REQ-01, REQ-02, REQ-03, REQ-04, REQ-05, REQ-06, REQ-07, REQ-08, REQ-09, REQ-10

**Problem:** 31 of the app's texts have a straight apostrophe and 26 a curly one, so "can't" and "won’t" stand side by side. Nothing fails when a text breaks a rule on marks.

**Approach:** Give 29 of the 31 texts the curly apostrophe. The other two repeat jj's own words, keep jj's apostrophe and become exceptions. A new test reads both ARB files and fails on a straight mark, "...", "!", a forbidden word or an emoji. The design rules say so, and the design system shows the app's texts with the same marks.

## Boundaries & Constraints

**Always:**
- Only marks change. No word of a text changes.
- What jj, git, Dart, macOS or our own crates wrote stays as it is (AD-12), and so do commands, revsets, paths and the settings' names and values.
- A symbol that names a button or a key, such as ✕, ↩ or ↗, is no emoji.
- Design changes go to the files under `_bmad-output/implementation-artifacts/design_system/` only.

**Never:**
- Change the `description` beside a text in an ARB file.
- Correct the words of a text: the next story does that (14.133).
- Change the prototype in `_bmad-output/implementation-artifacts/design/`, the captions in the cards that only explain a specimen, code comments, or older entries in the Sync list of the design system's `readme.md`.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| REQ-01, 02, 08 | Both ARB files | All texts | No fault | The test names each fault |
| REQ-03, 05 | One sample text per mark: `"`, `'`, `...`, `!` | key `k`, the text | One fault with the key, the text and the rule | Test fails |
| REQ-04, 05 | One sample per word ("Please", "we", "us", "our") and an emoji | key `k`, the text | One fault with the key, the text and the rule | Test fails |
| REQ-04 | No false alarm | "✕ in the search field", "↩ opens it", "↗", "west", "house", "focus", "your", "can’t", "“main”", "…" | No fault | — |
| REQ-06 | An exception covers only its rule | Exception for the apostrophe, the text also has "!" | A fault for "!" only | Test fails |
| REQ-06 | An exception without a reason | Reason empty or blank | A fault that names the key | Test fails |
| REQ-07 | An unused exception | The text keeps the rule, or no text has the key | A fault that names the key | Test fails |

</intent-contract>

## Code Map

- `app/lib/l10n/app_en.arb` -- 31 texts with `'`: lines 301, 308, 310, 496, 520, 645, 879, 1023, 1035, 1106, 1108, 1110, 1754, 1893, 1898, 1943, 2056, 2058, 2090, 2110, 2531, 2897, 2901, 2943, 3154, 3282, 3287, 3289, 3301, 3306, 3375. Line 879 (`toastRevisionNotFound`, jj: `lib/src/revset.rs:100`) and line 2943 (`toastPushSkippedNotReady`, jj: `cli/src/commands/git/push.rs:757`) keep it. No text has `"`, `...`, `!`, a forbidden word or an emoji. ICU quoting is off (`l10n.yaml`), so `'` is an ordinary character there.
- `packages/zanshin_ui/lib/l10n/zs_en.arb` -- 19 texts, no fault. No key is in both files.
- `app/lib/l10n/app_localizations.dart`, `app_localizations_en.dart` -- generated: `flutter gen-l10n` in `app/`.
- `app/test/l10n/tooltip_sentences_test.dart` -- prior art: reads the ARB file and tests its own scanner. Its sample at line 15 quotes a changed text.
- Tests in `app/test/` that quote a changed text: `features/sync/` (`sync_model`, `leave_sheet_model`, `leave_sheet_host`, `push_two_remotes`, `sync_island`, `push_sheet`), `features/home/home_page`, `features/undo_timeline/operation_changes_model`, `features/settings/settings_window`, `features/graph/` (`graph_error_card`, `graph_error_real_worker`, `inspector_diff_view`, `graph_search_field`, `graph_move_sheet`, `graph_view`, `graph_view_controls`, `ignore_dialog`, `graph_inspector`, `project_files`, `graph_card_menu`). The same files quote jj ("doesn't exist", "Won't push"): those stay straight.
- Negative checks would pass silently with the old mark: `settings_window_test.dart:727`, `graph_error_real_worker_test.dart:282` and `474` (`findsNothing`). Look for more.
- `app/widgetbook/`, `app/integration_test/`, the Swift code: no changed text is quoted there. What has `'` in the catalogue is jj's text or a name.
- `crates/xtask/src/tasks/gate_plan.rs` -- no change: a change in `packages/zanshin_ui/` already runs the app's tests.
- Design system, all under `_bmad-output/implementation-artifacts/design_system/`:
  - `components/overlays/graph-error.card.html` 77, 94, 99 (lines 79, 85, 112 are jj's words); `components/settings/immutable-page.card.html` 51 (*Reset to jj's default* only)
  - `components/push/PushDialog.jsx` 27, 28, 247; `components/content/DiffView.jsx` 72, 73; `ui_kits/desktop/search.jsx` 234, `chrome.jsx` 183, `inspector.jsx` 172; their blocks and source hashes in `_ds_bundle.js`
  - Quoted app texts in the cards `*.prompt.md`: `ConfirmDialog` 17, 33; `PushDialog` 41, 57, 58; `DiffView` 15; `ImmutablePage` 13, 14, 15, 17 (the labels, the button and the copy); `Toast` 22 (line 17 "Won't push 30 …" is jj's); `ui_kits/desktop/README.md` 28
  - `readme.md` (too long for one read; only the lines named here matter), "CONTENT FUNDAMENTALS": *Person* (line 203), *Punctuation & glyphs* (line 213), *No emoji* (line 215); the Sync list ends at line 176
- `.claude/skills/design-artifacts/render_check.js` 276, 362, 630 -- expect three of the changed texts. `SKILL.md` section E there says how the bundle and the checks work.

## Tasks & Acceptance

**Execution:**
- [x] `app/test/l10n/text_marks_test.dart` -- new: the check, its exceptions, its own unit tests for every row of the matrix, and one test over both ARB files -- write it first and see it fail with the 31 texts
- [x] `app/lib/l10n/app_en.arb` and the generated files -- ’ for ' in the 29 texts, then `flutter gen-l10n`
- [x] `app/test/` -- the tests that quote a changed text quote it with ’, the negative checks too
- [x] Design system: cards, components, kit, `*.prompt.md` files, `_ds_bundle.js` and `render_check.js` -- ’ in each text of the app that they show or quote; look for places the Code Map misses
- [x] `design_system/readme.md` -- the rules (wording below) and one dated entry at the end of the Sync list

**Acceptance Criteria:**
- REQ-01, REQ-02: The system shall show ’, “ and ” in every text of both ARB files, except the two exceptions.
- REQ-01: WHEN a setting of jj's config is broken, the card over the graph shall read "jj can’t use the setting revsets.log."
- REQ-08: WHEN a revision is not found or a push skips refs, the toast shall keep jj's straight apostrophe.
- REQ-09: The design rules shall say that apostrophes are curly, that a text never says "us" or "our" either, and that a test checks all this.
- REQ-10: WHEN a card or the UI kit shows a text of the app, it shall show it with curly marks, and the bundle shall match its sources.

## Implementation Notes

- Places the Code Map did not name: `app/test/features/bookmarks/ref_delete_flow_test.dart` and `list_rail_item_test.dart` quote changed texts too. In the design system the search found no others.
- The test prints every fault as the reason of its one expectation, because the matcher cuts a long list off.
- Left as it was: the made-up configuration name "Lena's changes" in the kit's `data.js`, which is no text of the app.

## Plan Change Log

## Review Triage Log

### 2026-12-18 — Review pass
- verdicts: 36 findings — high 0, medium 0, low 27, false 9, maybe-false 0
- findings:
  - `[low]` `[patch]` (blind-hunter) The design rule names only jj as the source of straight marks, but AD-12 also shows the words of Git, our crates, Dart and macOS as they are. — True: AD-12 and "Names" in the same section say so. "Punctuation & glyphs" and the Sync entry now name jj, Git, macOS, our crates, commands, revsets and setting values.
  - `[low]` `[reject]` (blind-hunter) An exception covers its key in both ARB files. — Only a key that both files use would show it, and none is in both. The fix adds a field to every entry and exception.
  - `[low]` `[reject]` (blind-hunter) The fault message does not name the ARB file. — It names the key and the whole text, as REQ-05 asks, and a search for either finds one place. The fix adds the file to every entry.
  - `[low]` `[patch]` (blind-hunter) The reason "jj says it so" is wrong for `toastPushSkippedNotReady`. — jj v0.48.0 prints "Won't push {kind} {name}: commit {id} {message}" (`push.rs:757`). The reason now says that the text sums up jj's warnings in its words, and the comments say "repeat or follow".
  - `[low]` `[reject]` (blind-hunter) Nothing notices when an exception is out of date with jj. — A jj sentence that changes makes the app's text stale with or without an exception, as before this change. A check against jj's source would be a new mechanism.
  - `[low]` `[reject]` (blind-hunter) ‘, ´, ′ and reversed double quotes pass. — REQ-03 names the straight marks, and neither file holds one of the others (searched). The fix widens the rule beyond the ticket.
  - `[low]` `[reject]` (blind-hunter) The word rule flags "US" and misses "ours", "ourselves" and "let’s". — REQ-04 names exactly four words. No text has "US", and one that needs it fails loudly and gets an exception.
  - `[low]` `[patch]` (blind-hunter) An emoji character without U+FE0F passes. — Unicode shows such a character as text, and a wider pattern needs a list of allowed symbols (↩, ↗, ↕, ©). The comment at the pattern now names this limit with a bare ⚠.
  - `[low]` `[patch]` (blind-hunter) The readme says the test checks more than it does, and "these words" points to nothing near it. — True: nothing checks `−`, `·`, `‥` or a missing `…`. The paragraph now lists what the test checks and says that nothing checks the rest.
  - `[false]` `[reject]` (blind-hunter) The test's name promises more than both ARB files. — AD-12 puts every text of the app and of its controls into exactly these two files, and `project-context.md` already says what finds a literal outside them.
  - `[low]` `[defer]` (blind-hunter) `project-context.md` does not mention the new check. — True, and its paragraph on ARB texts names the neighbouring check. The ticket does not name this document, so the correction is in `deferred:`.
  - `[low]` `[reject]` (blind-hunter) Nothing keeps the design system's marks in step. — REQ-10 asks for correct cards, checked by the bundle and render checks. A guard over cards, captions and jj's words would need many exceptions.
  - `[low]` `[reject]` (blind-hunter) The `DiffView` note has other words than the app's text. — Older than this change, and no word may change here. Story 14.133 rewrites `diffOptionsNote` and takes it into the design system (its REQ-09).
  - `[false]` `[reject]` (blind-hunter) The negative checks in `graph_error_real_worker_test.dart` would pass silently after the next change of wording. — The same file expects the same phrase to be there (lines 272, 365, 395, 525), so a new wording fails it, and a search for the phrase finds all of them.
  - `[low]` `[patch]` (blind-hunter) The `example` of `filesStartFailed` no longer matches the text it repeats. — It repeats `filesStartNotFound`. It has ’ now; the generated files did not change.
  - `[false]` `[reject]` (blind-hunter) Code comments still quote the old texts, so a search for the shown text does not find them. — The search finds the entry in the ARB file, and its key leads to the code right below each comment. No comment says anything untrue.
  - `[false]` `[reject]` (blind-hunter) Nothing proves that the test reads `zs_en.arb`. — Seen red with "Can't undo" put into that file for one run: `textMenuUndo: "Can't undo" breaks the rule: apostrophes are curly, ’`.
  - `[low]` `[defer]` (blind-hunter) "Can’t be undone: origin, upstream loses the tag." has the wrong verb for two remotes. — True, and older than this change. No word may change here, and Story 14.133 does not name the two texts.
  - `[low]` `[patch]` (edge-case-hunter) Sentences of our own crates reach toasts with a straight apostrophe, though the readme says every text has curly ones. — The sentences stay: the ticket excludes what our crates wrote. The readme now names our crates among the words that keep their marks.
  - `[low]` `[patch]` (edge-case-hunter) An emoji with text presentation and no U+FE0F passes. — Same as the blind-hunter's emoji row.
  - `[low]` `[reject]` (edge-case-hunter) Other wrong marks pass: ‘, ´, „, ″. — Same as the blind-hunter's row on ‘ and ´.
  - `[low]` `[reject]` (edge-case-hunter) "ours", "ourselves" and "let’s" pass. — Same as the blind-hunter's row on the words.
  - `[low]` `[reject]` (edge-case-hunter) A key in both ARB files would share an exception. — Same as the blind-hunter's row on the key.
  - `[low]` `[patch]` (edge-case-hunter) The reason for `toastPushSkippedNotReady` misstates its source. — Same as the blind-hunter's row on the reason.
  - `[low]` `[patch]` (verification-gap) `TextRule.emoji` does not flag a bare ❤, ⚠, ✔ or ☺, and nothing says whether they count. — Same as the blind-hunter's emoji row: the comment now says that they pass.
  - `[low]` `[patch]` (intent-alignment) The test never reads the design system, and the Sync entry's "every text … a test checks it" reads wider than that. — The entry now says "every text of the app". A guard for the design system is rejected above.
  - `[false]` `[reject]` (intent-alignment) The test sees the raw text, before a value such as jj's reason is inserted. — As it must be: inserted words are jj's, and AD-12 keeps them as they are.
  - `[low]` `[patch]` (intent-alignment) A bare ❤, ⚠ or ✔ passes. — Same as the blind-hunter's emoji row.
  - `[low]` `[reject]` (intent-alignment) "US" would be a fault, "ours" and "let’s" are none. — Same as the blind-hunter's row on the words.
  - `[false]` `[reject]` (intent-alignment) An exception frees the whole text from its rule. — REQ-06 defines an exception by its key and its rule, so this is the intended scope.
  - `[false]` `[reject]` (intent-alignment) The caption in `immutable-page.card.html:51` still has straight marks beside the changed button name. — What has them there explains the specimen ("the window's title", "a tag's name") and repeats no text of the app. REQ-10 asks for the app's texts.
  - `[low]` `[patch]` (intent-alignment) The `example` value in `app_en.arb` stays straight. — Same as the blind-hunter's row on the `example`.
  - `[false]` `[reject]` (intent-alignment) No catalogue file changes, although the ticket's notes expect it. — The catalogue quotes none of the 29 texts (searched); the straight marks in it are jj's words, names and comments.
  - `[false]` `[reject]` (intent-alignment) `render_check.js` is not named in the intent. — REQ-10 names the render checks as its check, and three of them expect changed texts.
  - `[low]` `[patch]` (design-and-wording) The new paragraph says the test checks more than it does. — Same as the blind-hunter's row on the paragraph.
  - `[low]` `[patch]` (design-and-wording) The exception for straight marks names only jj. — Same as the blind-hunter's first row.

## Design Notes

**The check** lives in the test file, as in the two tests beside it. Shape:

```dart
enum TextRule { quote(…), apostrophe(…), ellipsis(…), exclamation(…), word(…), emoji(…) } // pattern and what the rule says
typedef TextException = ({String key, TextRule rule, String reason});
List<String> textFaults(Iterable<MapEntry<String, String>> texts, List<TextException> exceptions)
```

- Entries instead of a map, so that a key which both files use one day hides no text.
- Words: whole words, upper or lower case.
- Emoji: what Unicode shows as an emoji by default (`\p{Emoji_Presentation}`), or a symbol made one by U+FE0F. `\p{Emoji}` would also match ↩, ↗ and digits.

**Wording for `readme.md`:**
- *Person*, last sentence: No "we", "us" or "our", no "please", no exclamation marks.
- *Punctuation & glyphs*: curly quotes around messages (“…”) and curly apostrophes (*can’t*); the words of jj, Git, macOS and our crates, commands, revsets and setting values keep their straight marks.
- After *No emoji*: **A test checks part of this** in every text of the app and its controls (`app/test/l10n/text_marks_test.dart`): straight quotes and apostrophes, three dots for `…`, exclamation marks, "please", "we", "us", "our" and emoji. Nothing checks the other marks. An exception names its text, the rule and a reason.

The last two are as the review corrected them.

## Verification

**Commands:**
- `cargo make test-app test/l10n` -- expected: green; red with the 31 texts before the ARB file changes
- `cargo make test-app` -- expected: green. The whole package, because the texts show in every part of the app
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `dart format --set-exit-if-changed app/lib/l10n app/test` -- expected: nothing changed
- `flutter test test/design` in `packages/zanshin_ui` -- expected: green, the bundle's source hashes match
- `bundle_check.js` and `render_check.js` as `.claude/skills/design-artifacts/SKILL.md`, section E, says -- expected: `differing 0, stale hashes 0`; `render checks: 448 passed, 0 failed`

**Outcomes (implementer, 2026-12-18):**
- `cargo make test-app test/l10n`: red before the ARB change, green after it (22 tests)
- `cargo make test-app`: green, 5468 tests. After it only a doc comment in the new test changed
- `test-dart-analyze`: 0 findings. `dart format`: nothing changed
- `flutter test test/design` in `packages/zanshin_ui`: green, 83 tests
- `bundle_check.js`: `blocks 78, differing 0, stale hashes 0`
- `render_check.js` in headless Chromium: `render checks: 448 passed, 0 failed`

**Witnesses:**
- `text_marks_test.dart`, "every text of the app and its controls keeps the rules": before the ARB change `Expected: empty`, with one line per fault, such as `graphSettingFault: "jj can't use the setting {setting}." breaks the rule: apostrophes are curly, ’`. 31 faults without the exceptions, 29 with them.
- The same test reads `zs_en.arb` too: with "Can't undo" in that file for one run, `textMenuUndo: "Can't undo" breaks the rule: apostrophes are curly, ’`.

**Manual checks (the run itself, not the implementer):**
- Catalogue pictures in light and dark of the use cases that show a changed text, such as `graph/load-error/variants`: curly apostrophes, no changed layout

**Outcomes (the run itself, 2026-12-18):**
- `cargo make test-app`: green, 5468 tests, run again on the finished change; `test/l10n` is part of it
- `test-dart-analyze`: 0 findings. `dart format`: nothing changed. `flutter test test/design`: green, 83 tests
- `bundle_check.js`: `blocks 78, differing 0, stale hashes 0`
- Catalogue pictures, light and dark, none reported as old: `graph/load-error/variants`, `graph/inspector/file-menu`, `bookmarks/bookmarks/delete-sheet,-bookmark`, `sync/opened-toast/after-a-conversion`, `sync/push-sheet/git-switcher`, `sync/push-sheet/two-remotes`. The app's sentences have ’, jj's words beside them keep ', and the layout is whole in all of them

**Outcomes after the review fixes (the run itself, 2026-12-18):**
- `cargo make test-app`: green, 5468 tests
- `test-dart-analyze`: 0 findings. `dart format`: nothing changed. `flutter test test/design`: green, 83 tests, the bundle's source hashes among them
- `render_check.js` in headless Chromium: `render checks: 448 passed, 0 failed`
- `bundle_check.js` and the pictures were not repeated: the fixes changed only `readme.md`, comments and a reason in the test, and a placeholder's `example`, which nothing shows

## Auto Run Result

Status: built

**What changed:** 29 of the app's texts have ’ instead of '. `toastRevisionNotFound` and `toastPushSkippedNotReady` repeat or follow jj's words and keep '. A new test reads both ARB files and fails on a straight quote or apostrophe, "...", "!", "please", "we", "us", "our" or an emoji. The design rules say so, and the design system shows the app's texts with the same marks. No word changed.

**Files:**
- `app/test/l10n/text_marks_test.dart` (new): the check, its two exceptions and its own tests
- `app/lib/l10n/app_en.arb`, `app_localizations.dart`, `app_localizations_en.dart`: the marks of 29 texts, and one placeholder's `example`
- 23 test files in `app/test/`: the changed texts as they quote them, the `findsNothing` checks too
- `_bmad-output/implementation-artifacts/design_system/`: the rules and a Sync entry in `readme.md`; the marks in two cards, two components, the UI kit, five `*.prompt.md` files and `_ds_bundle.js`
- `.claude/skills/design-artifacts/render_check.js`: three expected texts

**Review:** 36 findings from six reviewers; `project-rules` had none.
- Patched: 14 findings, 5 entries, all low. The rule names all sources of straight marks, the paragraph on the test says what it checks, the reason of one exception is right, the comment at the emoji pattern names its limit, and one `example` has ’.
- Deferred: 2, both low: a sentence for `project-context.md` (for Ralph), and "loses" for two remotes in the delete sheet.
- Rejected: 11 low and 9 false. The reason of each stands in its row of the Review Triage Log.

**Follow-up review:** not recommended. Patched: 0 high, 0 medium, 5 low.

**To look at in the catalogue, in light and dark:**
- `graph/load-error/variants`: "jj can’t use the setting revsets.log."
- `graph/inspector/file-menu`: the note at the end
- `bookmarks/bookmarks/delete-sheet,-bookmark`: the red line of the third choice
- `sync/opened-toast/after-a-conversion`: the second and the third toast
- `sync/push-sheet/git-switcher` and `sync/push-sheet/two-remotes`: the help below jj's "Won't push commit …", which stays straight

Nothing needs a click in them. The other changed texts were not looked at: they need a certain state or the whole app, such as the note of the diff options menu, the gap legend, the error in Settings for a value jj can’t read, and the toasts after a failed start of an editor. The tests expect them with ’.

**Residual risks:** The test lets through a symbol that Unicode shows as text, such as a bare ⚠, and wrong curly marks such as ‘. Nothing checks the marks in the design system beyond the three texts of the render checks.
