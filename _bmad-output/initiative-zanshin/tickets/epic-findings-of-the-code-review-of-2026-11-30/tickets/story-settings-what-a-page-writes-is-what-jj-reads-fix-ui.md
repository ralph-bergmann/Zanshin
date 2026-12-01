---
id: 20
type: story
title: "Settings — what a page writes is what jj reads [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R20]
after: []
refined: true
hitl: false
risk: low
---

# Settings — what a page writes is what jj reads [fix] [UI]

## Description

What a Settings page writes is what jj reads back: revset symbols are quoted by jj's identifier rule and string
values reach `jj config set` as TOML strings (D24, D25). The Config file, Remotes and Immutable pages and the
boot splash lose their smaller faults (D26–D34), three reviewer reports are checked (T5 and two more), and the
Settings stand-ins learn jj's rules (T6, T7, T14). Each finding is reproduced first, in a test where possible;
one that does not reproduce is recorded in the plan's `## Auto Run Result` with its reason and gets no fix
(epic C1). What jj reads or writes is shown against a real worker (C2).

## Requirements

1. **Revset symbols are quoted by jj's rule** (R20; D24)
   **Given** bookmark chips or a trunk choice whose name is not a jj identifier (for example `c++20`, `foo-`,
   `a@b`, or `name@remote` with such a part)
   **When** the page writes the alias
   **Then** each such name, and each part of `name@remote`, is quoted, so jj parses the alias
   **And** a name that is a jj identifier stays unquoted, as today

2. **String values reach jj as TOML strings** (R20; D25)
   **Given** a string-typed key (Identity › Name, Trunk › Custom, …)
   **When** the user saves a value such as `Jane Doe [C]` or `"my trunk"`
   **Then** jj stores exactly that text, and reading it back shows it unchanged, quotes included
   **And** `git.fetch` and the integer keys are sent as today
   **And** the Result line shows the bytes that are sent

3. **A bookmark chip warns when a tag has its name** (R20; D31, decision 14.j)
   **Given** a bookmark chip on the Immutable page whose name a tag also has
   **When** the page is shown
   **Then** the chip keeps writing `present(<name>)` and shows the `tag` glyph in `--warn` before its ✕, with the
   tooltip "A tag is named ‹name› too. jj reads present(‹name›) as the tag."
   **And** VoiceOver reads that sentence with the chip
   **And** the DS card of the Immutable page shows it (`design-artifacts`)

4. **Only a plain `present(…)` term becomes a chip** (R20; D32)
   **Given** an alias with a `present(…)` term
   **When** the page reads it
   **Then** the term is a chip only when its inner text is one identifier or one string literal; anything else
   stays custom
   **And** reading an alias and writing it back unchanged gives the same text

5. **The Config file page shows and tracks the file** (R20; D26, D29)
   **Given** a marked line out of view (Show, or the jump after a refused save)
   **When** the page marks it
   **Then** the line is scrolled into view
   **And** given an edit, when the file on disk changes to X and back and the user reloads, the page holds the
   saved text, and the changed-on-disk notice is gone once the file equals the saved text

6. **Remote forms stay with their remote** (R20; D27, D28, D30)
   **Given** an open remote form
   **When** the list above it changes, or its remote is renamed or gone
   **Then** the form keeps its text while its remote exists, and closes when its remote is gone (the empty-list
   text then shows)
   **And** after a successful rename the form is closed, and does not reopen when a remote with the old name
   appears
   **And** VoiceOver reads a remote's push URL when it differs from its fetch URL

7. **The author fact and the splash** (R20; D33, D34, decision 14.m)
   **Given** the author fact shows nothing
   **When** the page lays out
   **Then** it takes no gap
   **And** a failing splash call does not block the main window, and a failing main window does not leave the
   splash up, if either call can fail (found out first; recorded if not)
   **And** once shown, the splash stays at least 1 s

8. **Three reviewer reports, reproduced first** (R20; T5, report §11.2; report §11.7)
   **Given** each of these reports
   **When** it reproduces
   **Then** it is fixed: the Custom field of Immutable commits is checked as the whole alias the page would write
   (T5); a value with a backslash is saved and read back unchanged; Trunk › Custom with an empty field does not remove, in
   the repo scope, a value the user scope holds

9. **One path from a page through a real worker** (R20; C2)
   **Given** a real worker on a test repository
   **When** a Settings page writes a name and a trunk alias
   **Then** `jj config get` reads the name unchanged, and the alias resolves

## Boundaries

- Must not change: what Settings writes for a value that already reached jj correctly; the keys and scopes it
  writes to.
- Non-goal: a source hint for a value a workspace-scope or environment value overrides; a "jj's default" entry in
  the trunk select (report §10.7).
- Non-goal: moving the quoting rule to one home (14.13 item 5 does that, and takes this copy too).

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R20, C1–C3, decisions 14.j, 14.m
- research — _bmad-output/initiative-zanshin/research/technical-code-review-2026-11-30.md, §10.5 (D24–D34), §11.2 (T3, T4, T5), §11.3 (T6, T7, T14), §11.7 (two possible product faults)
- design — _bmad-output/implementation-artifacts/design_system/components/settings/ImmutablePage.prompt.md
- design — _bmad-output/implementation-artifacts/design_system/components/settings/immutable-page.card.html (the card of item 3)
- design — _bmad-output/implementation-artifacts/design_system/components/settings/ConfigFilePage.prompt.md (item 5)
- design — _bmad-output/implementation-artifacts/design_system/components/settings/RemotesGroup.prompt.md, remotes-config.card.html (item 6)
- related — 14.1 (J1: all switches off writes `none()`), 14.13, 14.17

## Notes

- Decision: 2026-12-01 — the config stand-in (T6): the Settings tests that read a value back move to a real
  worker; the stand-in stops interpreting values and records the bytes it was sent, which widget tests check. No
  copy of jj's TOML rule in Dart (Ralph).
- Decision: 2026-12-01 — Story 11.7's witness "with the typed value" (archive-v6/epics.md) now means: the typed
  value, sent as a TOML string (criterion 2). The archive stays unchanged; this line is the record (Ralph).
- Witness hints (from the ticket's first version): D24: `const ImmutableHeads(bookmarks: ['c++20', 'foo-',
  'a@b']).compose()` quotes all three; with the stock CLI `jj log -r 'present(c++20)'` is a syntax error. D25:
  Identity › Name `Jane Doe [C]` is saved and read back unchanged; Trunk › Custom `"my trunk"` is stored with its
  quotes. D29: edit, change the file to X and back, Reload, expect the saved text. `repo_settings_reads_test.dart`
  already starts a real worker.
- Decision 14.m in code: `splashIndicatorMinShow` in `zanshin_boot_sequence.dart` becomes 1 s, and its comment
  loses the sentence about the card being worked on (`zanshin_boot_sequence.dart:18-21`).
- T4 (added after the Ticket check): `immutable_heads_test.dart:25-32` and `settings_window_test.dart:782-795` use
  only names that the old rule and jj's rule quote alike; they get names that differ (criterion 1).
- The tests that pin the raw text change with criterion 2 (T3: `settings_window_test.dart:273`, `:309`, `:793`,
  `:806`, `:897`).
- Stand-ins (T6, T7, T14): the config stand-in records the bytes it was sent (decision above); `configUnset` fails for a key the file does not hold, as jj does, and a write records
  its repository. The revset stand-in refuses a symbol the test did not register, and offers a bookmark whose name
  needs quotes. A stand-in can hold its answer, so a test sees the page between two verbs (D28).
- Check in the running app (Marionette): add the bookmark `c++20` on Immutable commits, then open the graph.
