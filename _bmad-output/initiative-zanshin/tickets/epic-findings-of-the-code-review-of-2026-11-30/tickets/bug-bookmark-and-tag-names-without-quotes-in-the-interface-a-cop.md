---
id: 114
type: bug
title: "Bookmark and tag names without quotes in the interface; a copied name works in a jj command [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R19]
after: [111]
refined: true
hitl: false
risk: low
severity: P3
---

# Bookmark and tag names without quotes in the interface; a copied name works in a jj command [fix] [UI]

## Description

*(Added 2026-12-15, Ralph — deferred by Story 14.111.)*

jj puts quotes around a bookmark or tag name that its command syntax would misread, such as `"fix/#123"@origin`. Zanshin shows these quotes in some places and not in others, so one click shows `fix/#123@origin` in the card's menu and `"fix/#123"@origin` in the Undo item. In a graphical interface the quotes say nothing to the user. The interface must show every bookmark and tag by its bare name. Quotes stay where the text is a jj command, a revset or jj's own output.

A name the user copies must work when pasted behind a jj command in the terminal. Today a copied `fix/#123@origin` gives a syntax error.

## Reproduction

A repository with the bookmarks `fix/#123`, `foo--bar` and `main`, local and on `origin`. From the code on 2026-12-15:

1. Untrack `foo--bar@origin` in the card's menu. Actual: the menu says `foo--bar@origin`; the toast and the Undo item say `"foo--bar"@origin`. Expected: `foo--bar@origin` in all three.
2. Look at the card of `fix/#123`. Actual: the chip says `"fix/#123"`; the list and the menu say `fix/#123`. Expected: `fix/#123` everywhere.
3. Copy the name of `fix/#123@origin` in the Bookmarks list, then type `jj log -r ` in a terminal and paste. Actual: "Failed to parse revset: Syntax error" (checked with jj 0.48.0). Expected: jj finds the commit.

## Cause Hypothesis

Each place builds the shown name itself: nine join name and remote by hand, others use a function for jj's output or for revsets. Copy takes the shown name.

## Acceptance Criteria

- **BUG-01 — Bare names (R19):** The app shall show each bookmark and tag name without added quotes on cards, in menus, lists, search, peek, inspector, Immutable page, push sheet, toasts and bell messages.
- **BUG-02 — VoiceOver and tooltips:** The app shall use the name of BUG-01 in tooltips and in what VoiceOver reads.
- **BUG-03 — Undo and Redo:** The Undo and Redo items shall name a bookmark or tag as the toast of the same action does.
- **BUG-04 — jj's text stays:** The app shall keep jj's spelling in shown commands, revsets, jj's own messages and the view of an operation's changes.
- **BUG-05 — Copy (R19):** WHEN the user copies a bookmark or tag name, the clipboard shall hold it as one shell word that jj reads as that bookmark or tag.
- **BUG-06 — Plain names:** WHEN the user copies a name that needs no quotes, the clipboard shall hold the bare name.
- **BUG-07 — One source:** Every place of BUG-01 that shows name and remote shall take the text from one shared function.
- **BUG-08 — Regression tests:** WHEN the test suite runs, each new regression test shall fail without its fix and pass with it.
- **BUG-09 — No-change proof:** IF a place meets its criterion on current code, THEN the implementer shall record the proof in the plan, which supersedes the criterion there.

## Invariants & Boundaries

- Must not change: what the app sends to jj, and what a click, Track, Untrack or a go-to acts on.
- Must not change: the marks jj puts behind a name on the card (`*`, `??`).
- Must not change: names in jj's messages stay links to their bookmark or tag.
- Supersedes item 4 of 14.111 (quotes in Undo and Redo). Item 3 (the view of an operation's changes, which shows what `jj op show` prints) stays.
- Out of scope: workspace names; one function for the command spelling (Story 14.117).

## Verification

| Input / Condition | Expected output | Check method |
| --- | --- | --- |
| `fix/#123` and `foo--bar` on `origin`, in each place of BUG-01 | No quotes | Widget or model test per place; a place that is right today is recorded |
| Local `fix/#123` on a card | `fix/#123` | Widget test |
| Untrack `foo--bar@origin`, then the toast and the Undo item | `foo--bar@origin` | Widget or model test |
| The same untrack in the view of the operation's changes | `"foo--bar"@origin:` | Existing test stays green |
| Copy `fix/#123@origin` in the list and on the inspector's chip | `'"fix/#123"@origin'` | Widget test |
| Copy local `fix/#123` | `'"fix/#123"'` | Widget test |
| Copy `main@origin` and `foo--bar@origin` | unchanged, without quotes | Widget test |
| The copied text of `fix/#123@origin`, unwrapped as a shell does, given to jj | The bookmark's commit | Test against a real worker |
| A search through `app/lib` for name and remote joined by hand | Only the shared functions, the inspector's internal menu key and the reader of jj's output | Recorded in the plan |

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R19
- story — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/story-leftovers-of-14-106-to-14-108-the-ignore-dialog-names-as-jj.md, items 3 and 4

## Notes

- Decided (Ralph, 2026-12-15): make this a story. The first version asked for jj's quotes everywhere.
- Decision (Ralph, 2026-12-15): bare names in the interface (BUG-01 to BUG-04), proposed by Claude after Ralph asked whether the quotes can go.
- Decision (Ralph, 2026-12-15): Copy gives a local name in the same form as a remote one. In a Git command or on GitHub such a rare name then carries quotes that have to go.
- Checked on 2026-12-15 with jj 0.48.0 in a throwaway repository: `jj bookmark list` and `jj log` print `"fix/#123"` and a plain `foo--bar`; only `jj op show` also quotes `foo--bar`. In a terminal the name needs both quotes, `'"fix/#123"@origin'`, because the shell takes the outer ones away.
- Joined by hand, right as shown: `graph_card_menu.dart` 792 and 940, `list_model.dart` 553, `bookmark_row_tile.dart` 531, `graph_peek.dart` 358, `graph_search_index.dart` 306, `graph_inspector.dart` 5432 (Copy) and 5518, `settings/immutable_heads.dart` 243, and the text `pushSheetSplitNote` (`push_sheet.dart` 641).
- Shown with quotes: `graph_layout.dart` 297 and `graph_card.dart` 553 (the card), `app_menu_model.dart` 195 to 204 (Undo, Redo), `graph_toasts.dart` 553, `sync_model.dart` 1459 (bell), and the push sheet's labels and help texts with `remoteBookmarkSymbol`, whose commands keep it.
- `ref_links.dart` 40 finds a name in jj's text by jj's spelling and keeps it.
- For Copy: `shellQuote` with `remoteBookmarkSymbol` or `revsetSymbol` (`graph_actions.dart`). Copy lives in `bookmark_row_tile.dart` 596 and `graph_inspector.dart` 5432.
