---
id: 132
type: story
title: "Every app text uses curly quotes and apostrophes, and a test checks the marks [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R16]
context:
  - _bmad-output/project-context.md
  - _bmad-output/implementation-artifacts/design_system/readme.md
after: []
refined: false
hitl: false
risk: low
---

# Every app text uses curly quotes and apostrophes, and a test checks the marks [fix] [UI]

## Description

*(Added 2026-12-18, Ralph — part 5 of the design "Quality checks in the story loop".)*

31 of the app's texts have a straight apostrophe, 26 a curly one, so "can't" and "won’t" stand side by side. After this
story all have the curly one, and a test fails when a text breaks a rule on marks, such as "..." for "…" or an
exclamation mark.

## Requirements

All of them belong to R16 (one rule, and the code that follows it).

- **REQ-01 — Apostrophe:** Every text in `app_en.arb` and `zs_en.arb`, except those of REQ-08, shall write its
  apostrophes as ’.
- **REQ-02 — Quotes:** Every text in both files, except those of REQ-08, shall write quotes as “ and ”.
- **REQ-03 — The test:** WHEN a text holds a straight quote, a straight apostrophe, "..." or "!", a test shall fail.
- **REQ-04 — Words the rules forbid:** WHEN a text holds "please", "we", "us" or "our", or an emoji, the test shall fail.
- **REQ-05 — The message:** WHEN the test fails, it shall name the key, the text and the rule.
- **REQ-06 — Exceptions:** The test shall accept an exception only with its key, the rule it breaks and a reason.
- **REQ-07 — Unused exception:** IF the text of an exception keeps the rule, THEN the test shall fail and name its key.
- **REQ-08 — jj's own words:** A text that repeats jj's own words shall keep jj's apostrophe and be an exception.
- **REQ-09 — The rule:** The design rules shall say that apostrophes are curly, that a text never says "us" or "our"
  either, and that a test checks all this.
- **REQ-10 — Design system:** The design system's cards and UI kit shall show the app's texts with curly marks.

## Invariants & Boundaries

- Must not change: any word of a text. The words are the next story's.
- Must not change: what jj, git, Dart, macOS or our own crates wrote (AD-12), and commands, revsets and paths.
- Must not change: a symbol that names a button or a key, such as ✕, ↩ or ↗. It is no emoji.
- Out of scope: the `description` beside a text, which only developers read.
- Design changes go to the files in the repo.

## Verification

| Case / ID | Input / Condition | Expected Observable Output | Check Method |
| --- | --- | --- | --- |
| REQ-01, 02, 08 | Both ARB files | No straight mark outside the exceptions | The new test, seen failing first with the 31 texts |
| REQ-03, 04, 05 | One sample text for each rule | A fault that names the key, the text and the rule | Unit test of the check itself |
| REQ-04 | "✕ in the search field", "↩ opens it", "↗", "west", "house", "focus" | No fault | Unit test of the check itself |
| REQ-06, 07 | An exception for the apostrophe whose text also has a "!"; one whose text keeps the rule | A fault for the "!"; a fault that names the key | Unit test of the check itself |
| REQ-09 | Design rules, "CONTENT FUNDAMENTALS", "Punctuation & glyphs" and the rule on "we" and "please" | The sentences stand there | Reading |
| REQ-10 | The changed cards | Curly marks | Bundle check and render checks in the repo |

Verify: the card for a broken setting reads "jj can’t use the setting revsets.log."

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R16
- source — docs/superpowers/specs/2026-12-18-story-loop-quality-checks-design.md, part 5
- design — _bmad-output/implementation-artifacts/design_system/readme.md, "CONTENT FUNDAMENTALS"
- architecture — _bmad-output/initiative-zanshin/architecture-zanshin/architecture-zanshin.md, AD-12

## Notes

- Decision: curly apostrophes in all app texts, and a test for the marks (Ralph, 2026-12-18). The words of the glossary
  are for the reviewers, because jj's own words would need too many exceptions.
- Counted on 2026-12-18: 1,166 texts in `app_en.arb`, 19 in `zs_en.arb`. The 31 straight apostrophes are the only fault
  today; "..." "!" "please" "we" and emoji do not occur.
- jj's own words: `toastRevisionNotFound` ("Revision `{id}` doesn't exist", `lib/src/revset.rs:100`) and
  `toastPushSkippedNotReady` ("Won't push …", `cli/src/commands/git/push.rs:757`). The other 29 quote nothing of jj
  (checked at v0.48.0).
- Straight marks in the design system: `graph-error.card.html:77`, `94`, `99` and `PushDialog.jsx:247`. Look for more.
- The app's Swift code and the Dart code of `zanshin_ui` hold no text with a straight mark.
- Prior art: `app/test/l10n/tooltip_sentences_test.dart` reads the ARB file and checks one rule in the same way, with a
  test of its own scanner. `app/test/l10n/hard_coded_strings_test.dart` keeps texts out of the Dart code.
- An apostrophe inside a command or a setting's value in a text would have to stay straight. None is known today.
- Tests and the catalogue quote many of the 31 texts. They change with them.
