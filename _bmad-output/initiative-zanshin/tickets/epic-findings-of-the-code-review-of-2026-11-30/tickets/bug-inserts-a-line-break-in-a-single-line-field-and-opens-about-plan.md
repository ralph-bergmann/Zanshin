---
title: "⌃↩ opens a text field's menu instead of inserting a line break, and runs no menu command where no menu is"
type: bugfix # feature | bugfix | refactor | chore
ticket: '116' # the entry id from the ticket tree, or the story file's stem when the entry has no id; empty outside it
created: '2026-12-15'
status: built # draft | ready-for-dev | in-progress | in-review | built | done | blocked | dropped
baseline_revision: '0321e5b3bad4afa045fb69f4d956f7356a98f414' # the commit the work starts from, set before any code change
route: 'full' # oneshot | full — set by step-02
route_source: 'auto' # pinned | auto — set with route by step-02
risk: 'low' # low | medium | high — set by step-02; a CI process can read it to decide how much review the change gets
review: thorough # none | quick | thorough — set by step-04
review_source: pinned # pinned | auto — set with review by step-04
lenses_ran: [blind-hunter, edge-case-hunter, verification-gap, intent-alignment] # ids of the lenses launched, set by step-04
review_loop_iteration: 0 # incremented by step-04 before each review loopback
followup_review_recommended: false # set by step-04 at Finalize — true if the LLM decided another review pass is worthwhile
context:
  - _bmad-output/project-context.md
  - _bmad-output/implementation-artifacts/design_system/components/forms/TextField.prompt.md
warnings: [oversized]
deferred: # append-only machine-readable deferred review findings; each item carries summary/evidence and optional location/severity
  - summary: >-
      VoiceOver may say nothing while the arrows move through a text field's menu opened by key, because the focus stays in the field.
    evidence: |-
      The panel marks the highlighted row as selected, but nothing in `zanshin_ui` sends an announcement, and the focus does not move. The lists attached to a field (search menu, suggestions) work the same way. Not tried with VoiceOver. To settle it: turn VoiceOver on, press ⌃↩ in the Bookmarks search, then ↓, and listen; compare the graph search's suggestions. If both are silent, one fix in the shared controls serves both.
    location: >-
      packages/zanshin_ui/lib/src/controls/zs_menu_panel.dart (_earlyPanelKey)
    severity: medium (unverified)
---

<intent-contract>

## Intent

**Traces:** R19

**Problem:** ⌃↩ is the Mac's key for a context menu. In a text field Flutter leaves the key to AppKit's text input, which inserts a line separator (U+2028; Flutter's single-line filter removes only `\n`). On a focused control without a menu, the context-menu key that the runner sends Flutter comes back unhandled with empty characters, and AppKit matches it to the first menu item without a shortcut: About.

**Approach:** Every text field takes ⌃↩ (and the context-menu key and ⇧F10) itself and opens its own text menu at the caret; that menu then works by keyboard while the focus stays in the field. The runner gives its context-menu key the character such a key really has, which matches no menu item.

## Boundaries & Constraints

**Always:**
- Witness rule for this run (Ralph, 2026-12-01; project-context.md, Testing Rules): every change of behaviour gets a test that you saw failing without the change. Work test-first (TDD): write the test, run it red, then make the change. Where a test comes after its change, take the change back for one run of that test and put it back. The test runs at the level of the defect: a widget test taps or types into the control and reads the control; what jj reads, writes or refuses is shown against a real worker or the parity oracle, with arguments that differ from jj's defaults. A stand-in the test leans on follows the rule of what it stands in for; correct it in this run if it does not. Under the plan's verification notes, list each of these tests under "Witnesses": its name and the failure you saw (the assertion line is enough). A run that changes no behaviour (a refactoring, comments, documents) says so there in one line.
- ⌃↩ on cards, file rows, bookmark and tag rows and the inspector's chips stays as it is. ↩ and ⇧↩ in single-line and multi-line fields stay as they are.
- The field's menu opened by right-click takes the pointer only: the keys go on to the field, and the focus stays there.
- A field without a context menu does nothing on ⌃↩, and its text stays unchanged.
- Comments say why, in plain language, and name no story, ticket or item. Follow the lint rules in the lines you write (one public widget per file, no new `StatefulWidget` without a reason).
- Edit files with Edit/Write and read them with Read: no `sed`, `awk`, `perl`, `python`, `cat`, `head`, `tail` on files or heredocs through Bash, and no inline scripts. Run every command synchronously, never in the background. Never edit git config, never push, never ask. Make no git commit: the parent run commits.

**Never:**
- Gate rule for this run (Ralph, 2026-10-20): do NOT run the full quality gate — no `cargo make test`, `cargo make test-full` or `cargo make coverage`; the story loop runs it once after its last story. This overrides CLAUDE.md's "the quality gate is the definition of done" and build-auto's gate steps for this run. Verify with targeted checks instead, as far as the change reaches: `cargo test -p <crate>` (or `--test <name>`; in `zanshin-jj` and `zanshin-ffi` all integration tests are one target, `it`, so run `--test it <module>::` to select one former test file) for every touched crate and its dependents' affected tests, `cargo clippy -p <crate> --all-targets -- -D warnings`, `cargo fmt --all --check`, `cargo make codegen` when the FFI or the schema changed (commit what it generates), the parity oracle (`cargo test -p zanshin-parity --test oracle`) when a jj verb changed, and the tests / the gate's analyze step / `dart format --set-exit-if-changed` for each touched Dart package. The tests are `cargo make test-app <path>` for `app` and `cargo make test-core <path>` for `packages/zanshin_core` (paths relative to the package; a plain `flutter test` or `dart test` there fails every test that starts a real worker), and `flutter test` for the other Dart packages. The analyze step is `cargo make --allow-private test-<pkg>-analyze`, `<pkg>` = `dart` for `app`, `core`, `ui`, `settings`, `shell`, `shell-pi` or `shell-macos`; it runs the analyzer plugins and fails on every finding. Coverage is not measured here: still add the tests a new or changed line needs. Record every check you ran and its outcome under the plan's verification notes.
- VoiceOver's "Show menu"; ⌥↩ in fields; a change to the Flutter engine or a method swizzled into it; moving the focus out of the field when its menu opens (fields save or close on losing focus); publishing the design system to claude.ai.

## I/O & Edge-Case Matrix

| ID | Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----|----------|--------------|---------------------------|----------------|
| BUG-01 | ⌃↩ in a single-line, search and multi-line field | Field focused, text `b`, ⌃ held, ↩ down and repeated | Flutter reports the key handled each time; text stays `b`; menu opens once | — |
| BUG-01b | Field without a menu | `contextMenu: false`, ⌃↩ | Key handled, no menu, text unchanged | — |
| BUG-02 | Place | Caret after `b`, after an earlier right-click elsewhere in the field | Menu's top left at the caret's bottom (clamped 8 inside the window), not at the old click | — |
| BUG-02b | Other menu keys | Context-menu key, ⇧F10 in a focused field | Same menu | — |
| BUG-03 | Arrows | Menu open by key, ↓ ↓ | Highlight moves over the enabled rows; caret and an attached list do not move | — |
| BUG-03b | Other keys | Menu open by key, a letter, ⌫ | Typeahead or nothing; text unchanged. A key held with ⌘ goes on to the app | — |
| BUG-04 | Run | Highlight on Select all, ↩ | All text selected, menu closed, focus in the field, `onSubmitted` not called | — |
| BUG-05 | Esc | Menu open by key in a search field with a query | Menu closed, query kept, focus in the field | — |
| INV-a | Right-click | Menu open by right-click, ↓ and Esc | As today: the keys go to the field, also when a menu was opened by key before | — |
| BUG-06 | No menu | Runner's context-menu key comes back unhandled to the window while the main menu has an item without a shortcut | No item runs; the window gets no second context-menu command | — |

</intent-contract>

## Code Map

`$UI` = `packages/zanshin_ui/lib/src/controls/`, `$FL` = `/Users/ralph.bergmann/development/sdks/flutter/packages/flutter/lib/src/widgets/`.

- `$UI/zs_text_field.dart` -- `zsFieldKeys` (201): the `Focus.onKeyEvent` of `ZsTextField` (704) and `ZsSearchField` (`zs_search_field.dart:158`), so the menu key goes first in it, before an attached list takes ↩. `zsTextContextMenu` (272): the builder all fields share; its doc (264-269) says "the menu takes the pointer only". `_textMenuEntries` / `_runAndHide` (339-392) stay.
- `$UI/zs_menu_panel.dart` -- `ZsMenuPanel.takeFocus` (99), `ZsMenuPanelState` (167-249), `ZsMenuPanelController._handleKey` (642; ignores key-ups, `_typeKey` ignores keys held with ⌘ ⌃ ⌥), called in `_Panel.build` (774).
- `packages/zanshin_ui/lib/zanshin_ui.dart:62` -- exports of `zs_text_field.dart`.
- `app/lib/src/features/graph/graph_search_field.dart` -- `_SearchFieldController` (`_text` 174, `_tapGroup` 180, `dispose` 311), `_onKey` (788), `_SearchInput`'s `TextField` (1034) with `groupId: field._tapGroup` and no `contextMenuBuilder`: it shows material's toolbar, not the Zs menu.
- `app/lib/src/features/settings/settings_config_file_page.dart` -- `_EditorField` (831), its `TextField` (871) has no key handler around it; `page.undo` (257).
- `app/macos/Runner/AppDelegate.swift:38-66` -- `contextMenuKeyDown(_:)`. `app/macos/RunnerTests/RunnerTests.swift:1636-1701` -- its tests, `KeyRecordingController`, `ContextMenuWindow`.
- Tests: `packages/zanshin_ui/test/controls/zs_text_field_test.dart` (right-click menu tests at 263-329, `_field`, `TargetPlatformVariant.only(TargetPlatform.macOS)`), `app/test/features/graph/graph_search_field_test.dart` (`_start`, `_testWidgets`, `_key`), `app/test/features/settings/settings_config_file_page_test.dart` (right-click test at 351).
- Flutter: `$FL/editable_text.dart` -- `toggleToolbar` (5301; creates the selection overlay when there is none, which `showToolbar` does not), `hideToolbar` (5288), `contextMenuAnchors` (3262; answers the last right-click's place for good). `$FL/focus_manager.dart:1838` -- `addEarlyKeyEventHandler`. `TextFieldTapRegion` takes a `groupId` (`$FL/tap_region.dart:851`); `EditableText.groupId`.
- Engine (read only): a key Flutter reports handled never reaches the text input; an unhandled one goes to `NSTextInputContext`, whose key bindings turn ⌃↩ into `insertLineBreak:`. Function-key characters (U+F700–U+F7FF) are dropped before Flutter sees them, and key code 0x6E alone gives `LogicalKeyboardKey.contextMenu`.
- Already right, do not touch: `graph_view.dart`, `bookmark_row_tile.dart`, `graph_inspector.dart` (their own menu keys), `zs_control_core.dart` (leaves ⌃↩ alone), `zs_menu_anchor.dart`.
- Design system (`_bmad-output/implementation-artifacts/design_system/`): `components/forms/TextField.prompt.md:11-12`, `readme.md:274` (menu highlight), `readme.md` sync log (last entries at ~155-158).

## Tasks & Acceptance

**Execution:**
- [x] `packages/zanshin_ui/test/controls/zs_text_field_test.dart` -- red first: the rows BUG-01 to BUG-05 and INV-a for `ZsTextField` (single and multi-line) and `ZsSearchField`. A helper presses ⌃↩ and follows the engine's rule: when Flutter reports the key unhandled, it puts U+2028 into the field through `tester.testTextInput`, as AppKit's text input does.
- [x] `$UI/zs_menu_panel.dart` -- a flag (beside `takeFocus`) for a panel that takes the keys while the focus stays elsewhere: its state registers an early key handler for its life, gives the keys to `_handleKey`, and also takes the keys the panel does not use, except key-ups and keys held with ⌘, ⌃ or ⌥. Share the one call of `_handleKey` with `_Panel`.
- [x] `$UI/zs_text_field.dart` -- `zsTextMenuKey(KeyEvent)` (see Design Notes), called first in `zsFieldKeys`; `zsTextContextMenu` places a menu opened by key at the caret and lets it take the keys; its tap region takes the field's own `groupId`. Update the doc comments. Export the function.
- [x] `app/test/features/graph/graph_search_field_test.dart`, then `graph_search_field.dart` -- red first: ⌃↩ opens the Zs text menu in the graph search, ↓ and ↩ run an item by key, a click on an item runs it and keeps the field focused, Esc closes only the menu. The field gets an `UndoHistoryController`, `zsTextContextMenu`, and `zsTextMenuKey` first in `_onKey`.
- [x] `app/test/features/settings/settings_config_file_page_test.dart`, then `settings_config_file_page.dart` -- red first: ⌃↩ in the config file editor opens the menu and leaves the text unchanged. A `Focus` (no focus of its own, no semantics) around the `TextField` calls `zsTextMenuKey`.
- [x] `app/macos/RunnerTests/RunnerTests.swift`, then `AppDelegate.swift` -- red first: a test for BUG-06 whose controller follows the engine's rule (an unhandled key goes to `nextResponder`'s `keyDown:`) while `NSApp.mainMenu` is a menu with an item without a shortcut (put the old menu back afterwards). Then the events carry `NSMenuFunctionKey` (U+F735) as characters. The `NSTextView` guard goes: with another combination set in System Settings the command reaches the runner in a field too, and the field now has a menu for it; `testTheContextMenuKeyInATextFieldGoesOnToAppKit` changes to expect the key in Flutter. If the window does not match the main menu in the never-shown test window, hand the recorded event to `NSApp.mainMenu`'s `performKeyEquivalent(with:)` instead and say so in Implementation Notes.
- [x] Design system -- `TextField.prompt.md`: ⌃↩, the context-menu key and ⇧F10 open the text menu at the caret; arrows, ↩ and Esc work in it, the focus stays in the field; by right-click it takes the pointer only. `readme.md:274`: the text menu's exception in one clause. One sync-log line.
- [x] `flutter test`, analyze and format for `zanshin_ui`; the touched app tests, analyze and format; the runner's XCTests -- as listed under Verification, outcomes recorded there.

**Acceptance Criteria:**
- R19: WHEN the user presses ⌃↩ in any text field of the app, the app shall leave the field's text unchanged.
- R19: WHEN the user presses ⌃↩ in a text field that has a context menu, the app shall open that menu at the caret and keep the focus in the field.
- R19: WHEN the user presses ⌃↩ on a control without a menu, the app shall run no menu command.
- R19: WHEN the user right-clicks a text field, the app shall open its menu at the pointer and leave the keys to the field.

## Implementation Notes

- The new flag is `ZsMenuPanel.takeKeys`. `_panelKey` holds the one call of `_handleKey`; `_earlyPanelKey` wraps it for a panel without the focus.
- Added to the sketch: `zsTextMenuKey` calls `bringIntoView` for the caret before it opens the menu. Flutter makes the menu of a caret outside the field's visible part transparent, and that invisible menu would still take the keys.
- The graph search's `TextField` moved into a small private widget, `_InputText`: the two new arguments put `_SearchInput.build` over the 50-line limit.
- BUG-06 did not need the plan's fallback: the never-shown test window does match its keys against the main menu. Two details of the stand-ins matter. The menu item needs an empty modifier mask, as About has from `MainMenu.xib`; an item made in code asks for ⌘, and the test then passed without the fix. The controller answers `isDispatchingKeyEvent:` as the engine does; without it the event went round in a loop until the test app crashed.
- `testTheContextMenuKeyInATextFieldGoesOnToAppKit` is now `testTheContextMenuKeyInATextFieldReachesFlutterToo`.
- The app has four text fields on Flutter's `TextField` (`ZsTextField`, `ZsSearchField`, the graph search, the config file editor). All four call `zsTextMenuKey`.
- The line break has no XCTest. It comes from AppKit's text input with a running engine in a window on screen, and the runner's tests never show a window (it would start a second engine). The change is in Flutter, which now reports the key handled; the widget tests put U+2028 into the field whenever it does not, as AppKit does. The running app stays the final check.
- Changed in review: only keys held with ⌘ go on to the app while the menu is open by key. The task above also let ⌃ and ⌥ through, but ⌥ types characters (`@` is ⌥L on a German keyboard), and the matrix names ⌘ only.

## Plan Change Log

## Review Triage Log

### 2026-12-15 — Review pass
- verdicts: 31 findings — high 0, medium 4, low 17, false 9, maybe-false 1
- findings:
  - Blind Hunter
    - `[medium]` `[patch]` ⌥ characters reach the field under a menu opened by key — real: ⌥L is `@` on a German keyboard. Only ⌘ keys pass now; tested.
    - `[medium]` `[patch]` ⌘ or ⌃ with ↩, arrows or Esc is taken as a menu key — real for ⌘, which the contract sends to the app; same fix. A second ⌃↩ runs the highlighted row like ↩, as in every Zs menu.
    - `[low]` `[reject]` the menu fades when the caret is scrolled out of view, and still takes the keys — real, but needs a trackpad scroll through a long text with the menu open; Esc ends it. The fix would have to rebuild the menu from a value that changes while painting.
    - `[low]` `[patch]` ⌃↩ during an input method's composition opens the menu — real: the menu would take the composition's keys. It stays closed now, the text unchanged; tested.
    - `[low]` `[reject]` near the window's bottom the menu covers the caret line — real and as the contract says (moved 8 inside the window). Flipping it adds a layout rule nobody asked for.
    - `[low]` `[reject]` the caret's place is kept from the opening — true; only a window resized with the menu open shows it, and the menu follows a scrolled page through Flutter's link.
    - `[low]` `[patch]` the design system's state model card still has the old rule — real; card text and sync log line corrected.
    - `[maybe-false]` `[defer]` VoiceOver hears neither the menu nor its highlighted row — needs a run with VoiceOver; see `deferred`.
    - `[low]` `[patch]` no test that a menu by key over a right-click menu takes the keys — assertion added; it passed at once.
    - `[low]` `[patch]` the graph search's undo history and right-click menu are untested — test added.
    - `[false]` `[reject]` a menu by key could outlive its window's key state — `didChangeDependencies` closes every panel when its window turns inactive (tested in `zs_menu_anchor_test.dart`), and `dispose` removes the handler.
    - `[low]` `[reject]` a field without a menu is tested with ⌃↩ only, a read-only field not at all — a test gap without a defect: all keys take one branch, and the rows' enabled state is the right-click menu's.
    - `[low]` `[reject]` the menu keys are listed in four files — three lists are older and private to their features; a shared public constant is a refactoring outside this bug.
    - `[false]` `[reject]` the handler needs no closure field — adding and removing work; the finding names no harm.
    - `[low]` `[patch]` the Swift test leans on a private engine method without checking that it exists — real: a rename would bring the endless recursion and the crash dialog back. The test now fails with a message first.
  - Edge Case Hunter
    - `[false]` `[reject]` an invalid selection after `controller.text = …` makes the menu invisible — a focused `EditableText` puts an invalid selection at the text's end at once (`editable_text.dart:4982`).
    - `[low]` `[reject]` a scroll moves the caret out of view with the menu open — same as above.
    - `[medium]` `[patch]` ⌥ types under the menu — same as above.
    - `[low]` `[reject]` ↩ or Esc held past the menu's closing repeats into the field — real, but needs the key held past the repeat delay, and Undo takes it back. The fix would need key state that outlives the menu.
    - `[low]` `[patch]` ⌃↩ during a composition — same as above.
    - `[low]` `[patch]` a press on the scope pill leaves the text menu open, and it takes the scope menu's keys — real. A press outside a menu opened by key closes it now; tested.
    - `[medium]` `[patch]` ⌘ keys do not go on to the app for ↩, arrows and Esc — same as above.
  - Verification Gap Reviewer
    - `[low]` `[patch]` no test checks Undo in the graph search's menu — test added; it fails without `undoController`.
    - `[low]` `[patch]` `zsTextMenuKey` runs before the composition check — same as above.
  - Intent Alignment Auditor
    - `[false]` `[reject]` the line break has no test at the level of its cause — the ticket allows it where a test cannot reach the cause; Implementation Notes say why, and the app check covers it.
    - `[false]` `[reject]` the runner's text-field test covers another route than the reproduced one — true and intended: it covers a combination the user changed in System Settings.
    - `[low]` `[patch]` the two halves of the About case do not meet — the widget test now also sends the runner's context-menu key to the ✕ and sees it unhandled, where the XCTest starts.
    - `[false]` `[reject]` the screens of the app check have no test of their own — they use the tested `ZsSearchField` and `ZsTextField` unchanged.
    - `[false]` `[reject]` "do nothing" is shown as "no menu command" — that is BUG-06's wording.
    - `[false]` `[reject]` ↩ and ⇧↩ are only partly shown unchanged — the new function returns null for them, and the existing tests of both stay green.
    - `[false]` `[reject]` the diff does not show that the tests failed first — the Witnesses below do.

## Design Notes

**Why Dart takes ⌃↩ in a field.** Flutter can only report a key as handled (nothing else gets it) or not (AppKit's text input gets it first and inserts the line separator). AppKit never reaches its context-menu command in a field, so the runner cannot open the menu there.

**The key function**, one for all fields; the clear button of a search field lies inside the same `Focus`, so the focused widget decides:

```dart
/// Opens the focused text field's menu at its caret …; null for another key, or when no text field has the focus.
KeyEventResult? zsTextMenuKey(KeyEvent event) {
  if (!_textMenuKeys.any((key) => key.accepts(event, HardwareKeyboard.instance))) return null;
  final state = FocusManager.instance.primaryFocus?.context?.findAncestorStateOfType<EditableTextState>();
  if (state == null) return null;
  if (event is KeyDownEvent && state.widget.contextMenuBuilder != null) { /* note the opening, hide, toggleToolbar */ }
  return KeyEventResult.handled; // a repeat too, or AppKit inserts the line break
}
```

`_textMenuKeys`: ⌃↩, ⌃ with the keypad's Enter (the same AppKit binding), the context-menu key, ⇧F10.

**How the builder knows the menu was opened by key.** Flutter calls `contextMenuBuilder` again on every rebuild and gives it no reason. An `Expando` on the `EditableTextState` keeps the caret's place in global coordinates together with the right-click place of that moment (`renderEditable.lastSecondaryTapDownPosition`); the menu counts as opened by key while that place is still the identical object. A later right-click sets a new one.

**Why the keys come through an early handler.** The focus must stay in the field (fields save, collapse or close their list when they lose it), and Flutter's editing shortcuts sit above the field. `FocusManager.addEarlyKeyEventHandler` gives the open panel the keys first, in every field, without a hook per field.

## Verification

**Commands:**
- `flutter test` in `packages/zanshin_ui` -- expected: pass
- `cargo make --allow-private test-ui-analyze`, `dart format --set-exit-if-changed` on the touched files -- expected: clean
- `cargo make test-app test/features/graph/graph_search_field_test.dart test/features/settings test/features/bookmarks test/features/graph/graph_view_test.dart test/widgetbook test/l10n test/architecture` -- expected: pass
- `cargo make --allow-private test-dart-analyze` -- expected: 0 findings
- `cargo make --allow-private test-runner` -- expected: the runner's XCTests pass

**Manual checks (if no CLI):**
- In the running app after the loop (Ralph): ⌃↩ in the Bookmarks search, on its clear button, and in the inspector's description (multi-line).

**Outcomes (2026-12-15), all on the final code:**
- `flutter test` in `packages/zanshin_ui`: 677 passed.
- `cargo make --allow-private test-ui-analyze`: 0 findings (first 3, then 2, about the new handler's place in the state; fixed).
- `cargo make --allow-private test-dart-analyze`: 0 findings (first 1, `build` over 50 lines; fixed).
- `dart format --set-exit-if-changed` on the 8 touched Dart files: clean.
- `cargo make test-app` with the paths above: 1104 passed.
- `cargo make --allow-private test-runner`: 60 passed.
- Not run: the full gate (gate rule) and the manual check in the running app.

**Outcomes after the review's patches (2026-12-15):** `flutter test` in `packages/zanshin_ui` 678 passed; `cargo make test-app` with the paths above, in two runs, 414 + 692 passed; `test-ui-analyze` and `test-dart-analyze` 0 findings; `dart format` clean; `test-runner` 60 passed, no new crash report.

**Witnesses** (each seen failing without the change):

`packages/zanshin_ui/test/controls/zs_text_field_test.dart`, group "the text menu by key", without the change:
- "⌃↩ in a single-line / multi-line / search field, also held: the menu opens once and the text stays": Expected `[true, true, true]`, Actual `[false, false, false]`
- "the menu of a single-line / multi-line / search field opened by key: ↓ and ↩ run a row, the focus stays": StateError, no menu row found
- "↩ in the menu does not submit the field": Expected empty, Actual `['b ']`
- "a field without a menu: ⌃↩ does nothing": Expected `[true, true]`, Actual `[false, false]`
- "the menu opens at the caret's bottom, not at an earlier right-click; the keypad's ⌃⌅ opens it too": found 0 `ZsMenuPanel`
- "the menu by key stays 8 inside the window": no menu found
- "the context-menu key and ⇧F10 open the same menu": Expected true, Actual false
- "with a field list attached the arrows move in the menu, not in the list": Expected empty, Actual `[1]` (⌃↩ ran the list's row)
- "other keys leave the text alone: a letter is typeahead, ⌫ nothing, ⌘ keys go on": Expected true, Actual false
- "Esc closes the menu of a search field and keeps its query": Expected `'b'`, Actual `''`

Same group, with one part of the change taken back:
- "a caret scrolled out of the field: ⌃↩ brings it back and shows the menu there", without `bringIntoView`: Expected `<1>`, Actual `<0.0>` (the menu's opacity)
- "by right-click the keys go to the field, also after a menu by key", without the comparison of the right-click's place: Expected false, Actual true

"the clear button keeps ⌃↩ to itself: it has no menu and opens none" passed without the change too. It guards against a wrong fix and is no witness.

`app/test/features/graph/graph_search_field_test.dart`, group "the text menu", without the app change:
- "⌃↩ opens it over the suggestions; ↓ and ↩ run a row, and no suggestion": found 0 widgets with text "⌘A"
- "a click on a row runs it and keeps the field focused and its suggestions open": no "Select all" to tap. Also with only the menu's `groupId` taken back: Expected selection 0–4, Actual collapsed at 0
- "Esc closes it only; the next Esc closes the suggestions": Expected non-empty, Actual `[]`

`app/test/features/settings/settings_config_file_page_test.dart`, without the app change:
- "⌃↩ opens the text menu and leaves the text as it is; ↩ in it runs a row": Expected true, Actual false

`app/macos/RunnerTests/RunnerTests.swift`, without the change in `AppDelegate.swift`:
- `testAContextMenuKeyThatFlutterLeavesRunsNoMenuCommand`: `("1") is not equal to ("0") - the key is no shortcut of an item that has none`
- `testTheContextMenuKeyInATextFieldReachesFlutterToo`: `("[]") is not equal to ("["down 6e 0", "up 6e 0"]")` and `("1") is not equal to ("0")`

Added in review, each without its patch:
- "during an input method's composition ⌃↩ opens no menu: its keys are the composition's": Expected no matching candidates, Actual 1 `ZsMenuPanel`
- "other keys leave the text alone …", ⌥L: Expected true, Actual false ("⌥ types characters too"); then ⌘↩, with only ⌥ fixed: Expected false, Actual true ("the app's shortcut")
- graph search, "a press on the scope pill closes it: the keys are the scope menu's": Expected no matching candidates, Actual 1 widget with text "⌘A"
- graph search, "a right-click opens it too; its Undo brings back the query before the last edit", without `undoController`: Expected `'le'`, Actual `'lena'`

## Auto Run Result

Status: built

**Summary.** ⌃↩, the context-menu key and ⇧F10 open a text field's own menu at the caret, and the arrows, ↩ and Esc work in it while the focus stays in the field. The text stays unchanged. On a control without a menu the key runs no menu command, so About no longer opens.

**Files changed**
- `packages/zanshin_ui/lib/src/controls/zs_text_field.dart`: `zsTextMenuKey` opens the menu; `zsTextContextMenu` places it at the caret and closes it on a press elsewhere
- `packages/zanshin_ui/lib/src/controls/zs_menu_panel.dart`: `takeKeys`, a panel that takes the keys without the focus
- `packages/zanshin_ui/lib/zanshin_ui.dart`: the export
- `app/lib/src/features/graph/graph_search_field.dart`: the graph search calls `zsTextMenuKey` and shows the Zs text menu, by right-click too (before: Flutter's own), with its undo history
- `app/lib/src/features/settings/settings_config_file_page.dart`: the config file editor calls `zsTextMenuKey`
- `app/macos/Runner/AppDelegate.swift`: the runner's context-menu key carries its real character and goes to Flutter in a text field too
- Tests: `zs_text_field_test.dart`, `graph_search_field_test.dart`, `settings_config_file_page_test.dart`, `RunnerTests.swift`
- Design system, repo files only: `TextField.prompt.md`, `readme.md`, `components/controls/state-model.card.html`

**Review.** 31 findings. Patched: 8 entries (1 medium, 7 low) from 14 findings. Deferred: 1 (VoiceOver). Rejected: 16, each with its reason in the Review Triage Log.

**Follow-up review:** no. One medium entry was patched, none high, and its test was seen failing first.

**Verification.** See the outcomes above; all targeted checks pass. The full gate was not run (gate rule).

**Residual risks**
- Not checked in the running app, neither by key nor by eye. Ralph's check after the loop: ⌃↩ in the Bookmarks search, on its clear button, and in the inspector's description. The menu's look is the existing one; only its place is new.
- The composition guard was not tried with a real input method.
- If the caret is scrolled out of view while the menu is open by key, the menu fades but keeps the keys until Esc.
- While the red run of the runner test was prepared, the test app crashed three times (20:25 to 20:26) from an endless recursion in the stand-in controller. The stand-in now follows the engine's rule, and the failure listed under Witnesses is the assertion, not a crash.
