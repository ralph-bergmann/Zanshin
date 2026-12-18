---
title: "Story 14.132 closing run: the delete sheet's warning has the right verb for several remotes"
type: bugfix
ticket: ''
created: '2026-12-18'
status: built
baseline_revision: 'a72c0f82c1f0b48f9c208d825b7110dc8deec2d0'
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
  - _bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md
warnings: []
deferred:
  - summary: >-
      The delete sheet's note under "Only here" has the wrong verb when a bookmark or tag is on two remotes: "origin,
      upstream keeps it; it stays here as an untracked remote tag."
    evidence: |-
      `refDeleteOnlyHereNote` and `refDeleteOnlyHereNoteTag` take the remotes as one joined text and always say "keeps".
      Seen in the catalogue, `bookmarks/bookmarks/delete-sheet,-tag-on-two-remotes`. Older than Story 14.132, and Story
      14.133 does not name them. The same plural as in `refDeleteNowNoteTag` would do: `_ChoiceList` in
      `app/lib/src/features/bookmarks/ref_delete_sheet.dart` has the count already.
    location: >-
      app/lib/l10n/app_en.arb, refDeleteOnlyHereNote and refDeleteOnlyHereNoteTag
    severity: low
---

<intent-contract>

## Intent

**Problem:** One item that Story 14.132 deferred. When a bookmark or tag is on two remotes, the warning of the delete sheet's choice "Here and on … now" has the wrong verb: "Can’t be undone: origin, upstream loses the tag." The texts `refDeleteNowNoteBookmark` and `refDeleteNowNoteTag` get the remotes as one joined text and always say "loses".

**Approach:** Both texts also take the number of remotes. They say "loses" for one remote and "lose" for several. Nothing else in the sheet changes, because this run works off this one item only.

</intent-contract>

## Implementation Notes

Oneshot: two texts, the one call that fills them in, and their tests.

- The item is real, read in the code: `ref_delete_sheet.dart` joins the remotes with a comma for every text of the sheet, and neither warning knows how many there are.
- `pushStopped` in `app_en.arb` shows the form to use: `{count, plural, =1{has} other{have}}` with `count` as an `int`.
- The card `ConfirmDialog.prompt.md` shows the sheet with one remote only, "origin loses the bookmark.". That stays true, so the design system needs no change.
- The texts `refDeleteOnlyHereNote` and `refDeleteOnlyHereNoteTag` of the same sheet have the same flaw: "origin, upstream keeps it". The item does not name them and this run must do nothing else, so they go into `deferred:`.

Files: `app/lib/l10n/app_en.arb` with its two generated files, `app/lib/src/features/bookmarks/ref_delete_sheet.dart`, `app/test/features/bookmarks/ref_delete_flow_test.dart`.

## Plan Change Log

## Review Triage Log

### 2026-12-18 — Review pass

The lenses got the diff without this plan file, because only the edge-case lens may see it. Some found the plan on their own and say that its `deferred:` list names the "keeps" notes already.

- verdicts: 14 findings — high 0, medium 0, low 9, false 5, maybe-false 0
- findings:
  - `[low]` `[defer]` (blind-hunter) The "Only here" notes say "origin, upstream keeps it". — True, seen in the catalogue, and older than this change. The intent allows no other item. It is in `deferred:`.
  - `[low]` `[reject]` (blind-hunter) "origin, upstream lose" is a list with a comma, where the Push window and the leave sheet join names with "and". — The comma is older, in five more texts of the sheet, and the item itself quotes it. Other texts of the app and the design system ("Pushed main to origin, upstream") have it too. The intent asks for the verb only.
  - `[low]` `[patch]` (blind-hunter) The descriptions of the two texts do not say how the remotes are joined or that the count belongs to them. — They say so now, as the one of `pushStopped` does, and their examples show two remotes.
  - `[false]` `[reject]` (blind-hunter) A wrong or missing warning in the spoken label would pass the tests. — The label and the visible text get the same `note` in `_ChoiceRow`. A wrong warning fails the new tests. A label without its note fails the VoiceOver test of the middle choice, which compares the whole label, and the three rows share that code.
  - `[low]` `[patch]` (blind-hunter) The table of the new test leaves out the tag on two remotes. — The fourth row is there now, seen failing with the old verb.
  - `[false]` `[reject]` (blind-hunter) `count` is a vague name, and the text and its number come from two places. — Both come from `request.remotes` of the same request, so they cannot differ. `count` is the name that the text's placeholder has, here and in the app's other plurals.
  - `[low]` `[defer]` (edge-case-hunter) The "Only here" notes have the wrong verb for several remotes. — The first finding again.
  - `[low]` `[defer]` (verification-gap) The "Only here" notes have the wrong verb for several remotes. — The first finding again. The lens found no gap in the tests of the change.
  - `[false]` `[reject]` (intent-alignment) No test checks the warning in the spoken label. — See the fourth finding.
  - `[false]` `[reject]` (intent-alignment) No test goes from a list with two remotes to the sentence. — The sheet reads nothing but the request, and the test of `RefDeleteRequest.of` checks which remotes a request gets.
  - `[low]` `[reject]` (intent-alignment) The catalogue shows no bookmark on two remotes. — The widget test covers it, and the sheet looks as it does for the tag on two remotes. A use case for one word is not worth it.
  - `[low]` `[defer]` (intent-alignment) The "keeps" notes now stand beside the corrected warning. — The first finding again.
  - `[false]` `[reject]` (intent-alignment) The plan has no outcomes and no result yet. — It was not finished when the lens read it. This names no defect in the code.
  - `[low]` `[defer]` (design-and-wording) The "Only here" notes have the wrong verb for several remotes. — The first finding again.

The lens `project-rules` reported no finding.

## Verification

**Commands:**
- `flutter gen-l10n` in `app/` -- expected: only the two texts change in the generated files
- `cargo make test-app test/features/bookmarks` -- expected: all pass
- `cargo make test-app test/l10n` -- expected: all pass
- `cargo make test-app test/widgetbook` -- expected: all pass
- `cargo make --allow-private test-dart-analyze` -- expected: no finding
- `dart format --set-exit-if-changed` on the touched Dart files -- expected: no change

**Manual checks (if no CLI):**
- The catalogue's use cases of the delete sheet, in light and in dark: "origin loses the bookmark." for one remote, "origin, upstream lose the tag." for two

**Outcomes** (2026-12-18, on the final code):

- `flutter gen-l10n` -- only the two texts and their comments changed in the two generated files
- `cargo make test-app test/features/bookmarks` -- 92 passed
- `cargo make test-app test/l10n` -- 22 passed
- `cargo make test-app test/widgetbook` -- 693 passed
- `cargo make test-app test/features/home/project_graph_host_test.dart` -- 16 passed
- `cargo make --allow-private test-dart-analyze` -- 0 findings. The first run had two, `prefer_moving_to_variable`, so the number of remotes is in a variable now
- `dart format --set-exit-if-changed` on the sheet, the test and `lib/l10n` -- no change
- The catalogue, both use cases in light and in dark -- both sentences are right, on one line, in the red of the danger row, as the card `ConfirmDialog.prompt.md` says. Taken again after the review fixes: the four pictures are byte for byte the same
- No Rust, FFI, schema or design system file changed. The full gate was not run (gate rule)

**Witnesses**, all in `app/test/features/bookmarks/ref_delete_flow_test.dart`:

- "the sheet: title, body, three choices with commands and notes, the middle one chosen; ⌘↩ confirms": `Expected: exactly one matching candidate`, `Found 0 widgets with text "Can’t be undone: origin, upstream lose the tag."`, before the change
- "a bookmark on origin and upstream: the warning has the verb for that many remotes": the same with "lose the bookmark.", before the change
- "a tag on origin and upstream: the warning has the verb for that many remotes", added after the review: the same with "lose the tag.", with the old verb put back for one run
- The two tests of the same name with one remote passed before the change too. They guard "loses"

## Auto Run Result

Status: built

**Summary:** The one item is fixed. The warning of the delete sheet says "origin loses the tag." for one remote and "origin, upstream lose the tag." for several, the same for a bookmark.

1. The wrong verb in the delete sheet's warning for several remotes: **fixed**. Both texts take the number of remotes and choose the verb with it.

**Files changed:**

- `app/lib/l10n/app_en.arb` -- the two texts with a plural, and their descriptions
- `app/lib/l10n/app_localizations.dart`, `app/lib/l10n/app_localizations_en.dart` -- generated from it
- `app/lib/src/features/bookmarks/ref_delete_sheet.dart` -- gives the number of remotes to the two texts
- `app/test/features/bookmarks/ref_delete_flow_test.dart` -- the corrected expectation, and a test for a bookmark and a tag on one and on two remotes

**Review:** 14 findings of six lenses. Patched: 2 entries, both low (the descriptions of the two texts; the fourth case of the new test). Deferred: 1 entry, low, reported by five lenses and older than this run (the "Only here" notes say "origin, upstream keeps it"). Rejected: 7, with their reasons in the triage log (the comma between the remotes; the spoken label, twice; the name `count`; a test from the list to the sentence; a use case for a bookmark on two remotes; the unfinished plan).

**Follow-up review:** not recommended. No patched entry was above low.

**Verification:** the checks and their outcomes are above. The full gate was not run (gate rule of the loop).

**To look at:**

- `bookmarks/bookmarks/delete-sheet,-bookmark` -- one remote, nothing to click
- `bookmarks/bookmarks/delete-sheet,-tag-on-two-remotes` -- two remotes, nothing to click
- Nothing of this shows only in the whole app.

**Residual risks:**

- Until the deferred item is fixed, the sheet for two remotes has "origin, upstream keeps it" above the corrected "origin, upstream lose the tag."
