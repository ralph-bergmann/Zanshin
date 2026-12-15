---
id: 116
type: bug
title: "⌃↩ inserts a line break in a single-line field and opens About where no menu is [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R19]
context:
  - _bmad-output/implementation-artifacts/design_system/components/forms/TextField.prompt.md
after: [113]
refined: true
hitl: true
risk: low
severity: P3
---

# ⌃↩ inserts a line break in a single-line field and opens About where no menu is [fix] [UI]

## Description

*(Added 2026-12-15, Ralph — found in the app check of Story 14.113.)*

⌃↩ is the Mac's key for a context menu, from macOS 15. In Zanshin it opens the menu of a focused card or file row, as ⇧F10 does. In two places it does something else: it inserts a line break into a single-line field, and it opens the About window on a button without a menu. ⌃↩ must open the menu of what has the keyboard, and do nothing where there is none. In a text field that is the field's own menu (Undo, Cut, Copy, Paste, Select all), as in a native field.

A person does one part: the check in the running app after the build.

## Reproduction

In the app check of 2026-12-15 (isolated copy, Zanshin in front, real key presses), each seen twice:

1. **A line break.** The Bookmarks panel's search field: `b`, then ⌃↩. Actual: the field holds `b` and a line break, and the list says "No bookmark matches "b⏎"". The same in the empty field. Expected: the text stays `b` and the field's menu opens.
2. **About.** In the same panel: `b`, Tab to the field's clear button (✕), ⌃↩. Actual: the window "About zanshin-check" opens. Expected: nothing, as ⇧F10 there.

## Cause Hypothesis

Not checked:

1. While a text view has the keyboard, the runner leaves the command to AppKit. AppKit reads ⌃↩ as its command for a line break that ignores the field editor, and Flutter's text input inserts it even into a single-line field.
2. The runner sends Flutter a context-menu key with empty characters. Where no widget takes it, the engine hands the event back to AppKit, and the main menu may match an item by its empty key equivalent; the first such item is About.

## Acceptance Criteria

- **BUG-01 — No text (R19):** WHEN the user presses ⌃↩ in a text field, the app shall leave the field's text unchanged.
- **BUG-02 — The field's menu (R19):** WHEN the user presses ⌃↩ in a text field that has a context menu, the app shall open that menu at the caret.
- **BUG-03 — By keyboard:** WHILE a field's menu opened by ⌃↩ is open, the arrow keys shall move through it.
- **BUG-04 — Run:** WHEN the user presses ↩ on an item of that menu, the app shall run the item on the field.
- **BUG-05 — Esc:** WHEN the user presses Esc in that menu, the app shall close it and leave the focus in the field.
- **BUG-06 — No menu, no effect (R19):** WHEN the user presses ⌃↩ on a control without a menu, the app shall run no menu command.
- **BUG-07 — Regression tests:** WHEN the test suite runs, each new regression test shall fail without its fix and pass with it.
- **BUG-08 — No-change proof:** IF a reproduction passes on current code, THEN the implementer shall record the proof in the plan, which supersedes that item's criteria.

## Invariants & Boundaries

- Must not change: ⌃↩ on cards, file rows, bookmark and tag rows and the inspector's chips (14.113).
- Must not change: ↩ and ⇧↩ in single-line and multi-line fields.
- Must not change: the field's menu by right-click takes the pointer only; the focus stays in the field.
- A field without a context menu does nothing on ⌃↩.
- Supersedes 14.113's boundary "⌃↩ in a text field does what it does today".
- Out of scope: VoiceOver's "Show menu".

## Verification

| Item | Input / Condition | Expected output | Check method |
| --- | --- | --- | --- |
| 1 | ⌃↩ in a focused single-line field holding `b` | The text is `b` | Test at the level of the cause: a runner XCTest if it lies in AppKit |
| 1 | The context-menu key in a focused single-line field, the search field and a multi-line field | The field's menu opens; arrows, ↩ and Esc work | Widget test |
| 2 | ⌃↩ on a focused control without a menu | No menu item runs | Runner XCTest if the cause lies in AppKit; else widget test |
| 2 | ⌃↩ on a focused card | The card's menu, once | Existing tests stay green |

14.113 found that AppKit sends its context-menu command only for a real key event, and not to a window that was never shown. Where a test cannot reach the cause, the plan says what was tried, and the app check covers it.

Verify, in the running app after the story loop: ⌃↩ in the Bookmarks search, on its clear button, and in the inspector's description (multi-line).

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R19
- design — _bmad-output/implementation-artifacts/design_system/components/forms/TextField.prompt.md, "Text context menu"
- plan — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/tickets/bug-leftovers-of-14-111-the-next-failure-s-dialog-waits-for-projects-plan.md, Implementation Notes and the first `deferred:` item

## Notes

- Decided (Ralph, 2026-12-15): make the two ⌃↩ findings of 14.113's app check a story.
- Decision (Ralph, 2026-12-15): in a text field ⌃↩ opens the field's own menu, as on the Mac, and the menu then works by keyboard (BUG-02 to BUG-05). Today that menu takes only the pointer. The smaller choice is that ⌃↩ does nothing in a text field (BUG-01 and BUG-06 only).
- Not checked in the refinement: ⌃↩ in a native field such as TextEdit's.
- Where it lives: `contextMenuKeyDown(_:)` in `app/macos/Runner/AppDelegate.swift` calls `super` while the first responder is an `NSTextView`; the field's menu is `zsTextContextMenu` in `packages/zanshin_ui/lib/src/controls/zs_text_field.dart`, also used by the search field and the config file editor.
- Not known: since when ⌃↩ inserts the line break. It may predate 14.111; no older build was compared.
- hitl: the app check above is Ralph's, after the loop.
