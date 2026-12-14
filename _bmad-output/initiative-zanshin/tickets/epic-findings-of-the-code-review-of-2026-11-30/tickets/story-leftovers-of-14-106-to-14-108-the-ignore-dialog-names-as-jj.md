---
id: 111
type: story
title: "Leftovers of 14.106 to 14.108: the ignore dialog, names as jj quotes them, menus without a mouse, Settings after a failure [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R3, R19]
context:
  - _bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md
  - _bmad-output/implementation-artifacts/design_system/components/controls/ignore-dialog.card.html
after: []
refined: true
hitl: false
risk: low
---

# Leftovers of 14.106 to 14.108: the ignore dialog, names as jj quotes them, menus without a mouse, Settings after a failure [fix] [UI]

## Description

*(Added 2026-12-14, Ralph — deferred by Stories 14.106, 14.107 and 14.108; items 8 and 9 from the check in the running app.)*

Nine small flaws that the story loop of 2026-12-14 and the check in the running app left are gone. None blocks daily work; each is a visible flaw or a test that fails by chance.

## Requirements

1. **The list's height** (R19): The ignore dialog shall show its list of matched files at most 160 high. Today it is 150, and two new and two committed files need 156.
2. **A linked `.gitignore`** (R19): IF a `.gitignore` is a symbolic link, THEN the ignore dialog shall not offer it as a place for the rule, because jj does not read it.
   - WHEN the project's `.gitignore` is a link, the dialog shall preselect the next file in its order that fits the choice.
   - IF no ignore file is left, THEN a toast shall say "No ignore file can take the rule", and no dialog shall open.
   - IF the link appears while the dialog is open, THEN the backend shall refuse the rule, as today.
   - The app shall go on writing `info/exclude` and the global file through a link.
3. **Names in an operation's changes** (R19): The view of an operation's changes shall head a bookmark or tag as `jj op show` does: `"foo--bar"@origin:`. Today it is `foo--bar@origin:`.
4. **Names in Undo and Redo** (R19): The Undo and Redo menu items shall name a tracked or untracked bookmark or tag as the toast of the same action does: `"foo--bar"@origin`.
5. **VoiceOver on a file row** (R19): The inspector's file rows shall offer VoiceOver the action "Show menu", which opens the row's menu.
6. **⌃↩ opens the menu** (R19): WHEN the user presses the Mac's key for a context menu (⌃↩ unless changed in System Settings), the app shall open the menu that the context-menu key and ⇧F10 open today: for graph cards, bookmark and tag rows, and the inspector's chips and file list.
7. **The "top" test**: The Projects window test that searches for "top" shall pass whatever the name of its temporary folder is.
8. **Settings after the last failure** (R3): WHEN the user chose "Open config file" in one failure's dialog and the last waiting failure's dialog closes, Settings shall be in front, whichever button closed that dialog.
9. **Two extensions** (R19): WHEN a file's name has two extensions, the ignore dialog shall offer "All *.g.dart files anywhere" (here for `model_1.g.dart`) directly after the choice for the last extension.
   - A name has two extensions when it has a name before them and the first of the two starts with a letter: `model_1.g.dart`, `jquery.min.js`, `archive.tar.gz`.
   - `main.dart`, `Makefile`, `.env`, `.env.local` and `notes.1.2.txt` shall not get the choice.
   - The rule in a folder's own `.gitignore` shall read "All *.g.dart files in ‹folder› and below", as the choice for one extension does there.

## Invariants & Boundaries

- Must not change: jj's warning in the toast after the Undo of an ignore ("… of those updates were skipped …").
- Must not change: a menu that does not open from the keyboard today gets no key, and ⌃↩ in a text field does what it does today.
- Must not change: the choice "directly in ‹folder›" stays with the last extension only.

## Verification

| Item | Input / Condition | Expected output | Check method |
| --- | --- | --- | --- |
| 1 | Two new and two committed files; then one more | Unfolded; folded | Widget test |
| 2 | The project's `.gitignore` is a link; a subfolder's is one; `info/exclude` is one | The first two are not offered, the third is and gets the rule | Rust test on a real repository |
| 2 | The project's `.gitignore` is a link; no target is left | The next place is preselected; the toast, no dialog | Widget test |
| 3 | `foo--bar` on origin, a local `foo--bar`, `main` | The first two in quotes, `main` without | Widget test |
| 4 | `foo--bar` and `main` on origin | `"foo--bar"@origin`, `main@origin` | Test of the menu model |
| 5 | The semantics action on a file row | The row's menu opens | Widget test |
| 6 | AppKit's command for the context-menu key | Flutter gets the context-menu key; a focused card's menu opens | Runner test (XCTest) for the key, and the existing widget tests for the menus |
| 7 | A temporary folder whose name contains "top" | The test passes | The test, run once with such a folder |
| 8 | Two failures, "Open config file" in the first, Cancel and then OK in the second | Settings is asked to the front after the second dialog is gone | Widget test |
| 9 | The names of item 9 | The choice, or none, and the rule `*.g.dart` | Rust test; widget test that picks the choice |

Every test except item 7's is seen failing before its change.

Verify, in the running app after the story loop: ⌃↩ on a card and on a file row, VoiceOver's actions on a file row, and Settings in front after item 8.

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R3 and R19
- design — _bmad-output/implementation-artifacts/design_system/components/controls/ConfirmDialog.prompt.md and ignore-dialog.card.html

## Notes

- Decided (Ralph, 2026-12-14): one ticket for these leftovers, with the list at 160 and a linked `.gitignore` not offered (both Claude's proposals). Items 8 and 9 joined after the check in the running app.
- Decision: 2026-12-14 (Ralph) — item 9: one more choice, only "anywhere", and only when the first of the two extensions starts with a letter.
- Checked (2026-12-14), item 6: ⌃↩ does not reach Flutter. In a copy of the app the arrow key and ⌃E arrived as key events, ⌃↩ did not. AppKit (macOS 15 and later) takes the key and sends `contextMenuKeyDown:`, then `showContextMenuForSelection:`; both are in `NSResponder.h`. So the runner (`app/macos/Runner`) needs code. A way that needs no change in Dart: hand Flutter a key event of the context-menu key (key code 0x6E), which the menus already listen to. That also follows a key the user changed in System Settings. Not tried.
- Checked (2026-12-14), item 8: it also happens with Zanshin in front. After "Open config file" and OK in the next dialog the windows stand Projects, Settings, project from front to back.
- Item 1 is also in the design system: 150 in `ConfirmDialog.prompt.md`, and `ignore-dialog.card.html`. Item 9 belongs there too.
- Where it is in the code: item 1 `_Files._maxHeight` in `app/lib/src/features/graph/ignore_dialog.dart`; item 2 `targets` in `crates/zanshin-jj/src/ignore.rs`, and the Rust test `a_gitignore_that_is_a_link_is_refused_and_restored` for the refusal that stays; item 3 `app/lib/src/features/undo_timeline/operation_changes_model.dart`; item 4 `_refOrOperationName` in `app/lib/src/app/menu/app_menu_model.dart`; items 3 and 4 use `jjRemoteRefSymbol` and `jjRefSymbol` in `app/lib/src/features/graph/graph_layout.dart`; items 5 and 6 `graph_inspector.dart`, `graph_view.dart` and `bookmark_row_tile.dart`; item 7 `_Rig.pump` in `app/test/features/projects/projects_window_test.dart`; item 8 `_failureClosed` and `_openBrokenFile` in `app/lib/src/features/projects/projects_window.dart`; item 9 `extension`, `compose` and `IgnoreChoice` in `crates/zanshin-jj/src/ignore.rs`, and the choices' labels in `ignore_dialog.dart`. A new `IgnoreChoice` changes the FFI schema.
- `app/test/features/home/unsaved_drafts_leave_test.dart` fails by chance under load. That is Spike 14.112.
