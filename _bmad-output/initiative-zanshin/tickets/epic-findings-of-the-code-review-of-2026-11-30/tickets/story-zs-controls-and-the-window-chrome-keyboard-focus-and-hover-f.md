---
id: 6
type: story
title: "Zs controls and the window chrome — keyboard, focus and hover [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R6]
after: []
refined: true
hitl: false
risk: low
---

# Zs controls and the window chrome — keyboard, focus and hover [fix] [UI]

## Description

*(Added 2026-11-30, Claude — code review.)*

**Motivation.** Six findings in `packages/zanshin_ui` and the runner (report §2.6), and four of the second pass (N6–N9, report §9.2).

**Scope.**
1. U1: a keyboard move of the highlight scrolls it into view, in `ZsMenuPanel` and `ZsSelect`.
2. U2: an open menu or select list closes when its window stops being key.
3. U3: typeahead ignores a key pressed with ⌘, ⌃ or ⌥. Check first that Flutter reports a character with ⌘ held.
4. U4: hover follows disable and enable; the "disabled with a reason" wrapper keeps one tree shape.
5. U5: the tabs variant of `ZsSegmented` has the tab role; `_CoreSemantics` forwards `role`.
6. U6: `MainWindowChrome` undoes its full-screen changes when the entry fails, as `WindowChromeHost` does.
7. N6: the disabled large primary button keeps its glass blur. It fades through `ZsFade`, not through the `Opacity` of `ZsControlCore`. Reproduce first in the catalogue, over a busy backdrop.
8. N7: the resize-edge line stays after a drag is released while the pointer is on the edge.
9. N8: a chosen `ZsRadio` takes no hover from its row, and a radio's own hover does not depend on the highlight mode. N9: a split-button part shows `--text` on keyboard focus.
10. (Ralph, 2026-12-05, from the refine of 14.19, D9) A disabled Zs control keeps a keyboard focus it already has, for every control; it takes no new focus while disabled.

**Non-goals.** The token tables (14.15).

**Depends on.** Nothing.

**Witnesses.**
- Widget tests for U1, U3, U4, U5 and N7–N9.
- Marionette on the catalogue: a select with more rows than fit the window; the disabled large primary beside the enabled one.

**Related:** 14.15, 14.19.


## Requirements

Each finding is reproduced first (C1); its witness taps, hovers or types into the control and reads the
control, seen failing before the change (C2). U1–U5 and N7–N9 get widget tests in
`packages/zanshin_ui/test/controls/`, U6 an XCTest in `app/macos/RunnerTests/`, N6 a widget test and a
Marionette run on the catalogue. A finding that does not reproduce gets no fix: the plan's
`## Auto Run Result` names it with the reason.

1. **A keyboard move scrolls the highlighted row into view** (R6, U1)
   **Given** a menu or a `ZsSelect` list taller than its window, so that it scrolls
   **When** ↓, ↑, Home, End or a typeahead letter moves the highlight to a row outside the visible part
   **Then** the list scrolls until that row is fully visible
   **And** ↩ activates the row the user sees highlighted
   **And** a highlight that is already fully visible does not scroll the list

2. **A menu closes when its window stops being key** (R6, U2)
   **Given** an open menu with an open submenu, or an open `ZsSelect` list
   **When** its window stops being key (another app, or another Zanshin window, becomes key)
   **Then** the menu, its submenu and the select list close
   **And** no row is activated, and the select's value stays as it was
   **And** when the window is key again, the keyboard focus is on the menu's trigger, as after Esc

3. **Typeahead ignores a key held with ⌘, ⌃ or ⌥** (R6, U3)
   **Given** an open menu with the highlight on its first row and a row starting with "W" further down
   **When** ⌘W, ⌃W or ⌥W is pressed
   **Then** the highlight does not move
   **And** the menu does not handle the key, so ⌘W and ⌘, still reach the app's menu commands
   **And** W and ⇧W alone still move the highlight to the row starting with "W"

4. **Hover comes back when a control is enabled under the pointer** (R6, U4)
   **Given** the pointer resting on an enabled Zs control that shows its hover look
   **When** the control is disabled and then enabled again, without the pointer moving
   **Then** it shows no hover while disabled
   **And** it shows its hover look again once enabled
   **And** the same holds when it is disabled with a reason and enabled again

5. **A disabled reason does not reset the control** (R6, U4)
   **Given** a Zs control whose painted content holds state of its own (a running fade, a stateful child)
   **When** a disabled reason is added to it or taken away
   **Then** that content keeps its state: a stateful child is not built anew
   **And** the reason's tooltip shows on hover, and the control takes no pointer, no key and no Tab stop, as now

6. **Tabs read as tabs** (R6, U5)
   **Given** a `ZsSegmented` in the tabs variant (the Settings window's scope tabs)
   **When** VoiceOver reads it
   **Then** each segment has the tab role and its selected state, and is not a button
   **And** the track has the tab-bar role, with the segments as its children
   **And** a segment disabled with a reason is still a tab, read as dimmed with the reason
   **And** the standard and inset variants still read as a radio group of radios

7. **A failed full-screen entry brings the project window's toolbar back** (R6, U6)
   **Given** the project window has started to enter full screen, so its toolbar is hidden and the traffic-light
   overlay is suppressed
   **When** the entry fails: the window is still not in full screen when the failure check runs
   **Then** the toolbar is visible again and the overlay shows, as after leaving full screen
   **And** an entry that succeeds still hides both for the whole time in full screen

8. **The disabled large primary keeps its glass blur** (R6, N6)
   **Given** the large primary button ("New change") disabled over a busy backdrop
   **When** it is shown
   **Then** the backdrop under it is blurred as under the enabled button
   **And** the whole button (glass, gold fill, ring, icon and label) shows at `--disabled-opacity`, as CSS
   `opacity` on the button would
   **And** no `Opacity` or `FadeTransition` lies above its blur (the rule of `ZsFade`)

9. **The catalogue shows both cases** (R6, U1, N6)
   **Given** the catalogue (`app/widgetbook`)
   **When** Ralph opens the controls
   **Then** one use case shows a select with more rows than fit the window
   **And** one shows the disabled large primary beside the enabled one, over a busy backdrop
   **And** a Marionette run moves the select's highlight with ↓ past the window edge, and a screenshot shows the
   disabled large primary's backdrop blurred

10. **The resize line stays after a release on the edge** (R6, N7)
    **Given** a `ZsResizeEdge` dragged with the pointer
    **When** the pointer is released while it is over the edge's strip
    **Then** the line stays visible, without fading out and without waiting `--delay-resize`
    **And** released off the strip, the line fades out on `--dur-hover`, as now

11. **A chosen radio takes no hover from its row** (R6, N8)
    **Given** a radio group with one option chosen
    **When** the pointer is over the chosen option's row but not over its circle
    **Then** the chosen radio shows no `--fill-on-hover` veil
    **And** the pointer over an unchosen option's row still lifts that radio's edge to `--text-muted`
    **And** the pointer over the chosen circle itself shows the veil

12. **A radio's own hover does not depend on the highlight mode** (R6, N8)
    **Given** a radio after a click (Flutter's touch highlight mode, which hides focus rings)
    **When** the pointer moves over a radio circle that has no row
    **Then** the radio shows its hover look: an unchosen one the `--text-muted` edge, a chosen one the veil
    **And** the same after a key press (the traditional highlight mode)

13. **A split-button part brightens on keyboard focus** (R6, N9)
    **Given** a quiet `ZsSplitButton`
    **When** Tab moves keyboard focus to its label part, then to its chevron
    **Then** the focused part's text and glyph are `--text`, and the other part's are `--text-muted`
    **And** the focused part shows no hover fill
    **And** the primary variant's parts stay `--text`, as now

14. **A disabled control keeps the keyboard focus it has** (R6, decision from 14.19 D9)
    **Given** a Zs control (a button, a split-button part, a checkbox, a radio, a segment, a select) that has the
    keyboard focus and shows its focus ring
    **When** it is disabled, with or without a reason
    **Then** it keeps the focus and its ring, and Tab moves on from it as from an enabled control
    **And** it takes no key, no pointer and no activation while disabled
    **And** a disabled control that has no focus takes none: Tab skips it, and a click on it moves no focus
    **And** enabled again, it acts on keys at once, without a new Tab

## Boundaries

- Must not change: which keys activate a control. Space only for checkboxes, chips, switches and radios, and ↩ to
  the default button, are 14.27's, which runs after this story. The seam: 14.6 owns hover, the focus look,
  typeahead modifiers and semantics roles; 14.27 owns the activation keys. Both touch `ZsControlCore` and
  `ZsRadio`; 14.27 keeps this story's witnesses green.
- Must not change: the menu's own keys (↑ ↓ Home End ↩ Space → ← Esc Tab) and the typeahead's timing.
- Must not change: what `WindowChromeHost` reports to Dart.
- Not in this story: one menu session for `ZsMenuAnchor` and `ZsSelect`, one drag core for `ZsResizeEdge` and
  `ZsSplitDivider`, and the token tables (14.15, which runs after 14.6). Each fix lands where the defect is.
- No design-system change: the DS already says what the criteria ask (controls.css:26, :29; actions.css:68).

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md
- research — _bmad-output/initiative-zanshin/research/technical-code-review-2026-11-30.md, §2.6 and §9.2
- design system — _bmad-output/implementation-artifacts/design_system/components/controls/controls.css:19-34
  (Radio); components/actions/actions.css:56-69 (SplitButton); components/base.css:33-40 (disabled with a reason);
  components/forms/Segmented.jsx; components/menus/menus.css
- code — packages/zanshin_ui/lib/src/controls/: zs_menu_panel.dart, zs_select.dart, zs_menu_anchor.dart,
  zs_control_core.dart, zs_segmented.dart, zs_button.dart, zs_resize_edge.dart, zs_radio.dart,
  zs_split_button.dart; materials/zs_fade.dart; app/macos/Runner/MainWindowChrome.swift;
  packages/zanshin_shell_macos/macos/zanshin_shell_macos/Sources/zanshin_shell_macos/WindowChromeHost.swift
- related — 14.27 (activation keys), 14.15 (token tables, merged state machines)

## Notes

- Decision: 2026-12-05 (Ralph) — from the refine of 14.19 (D9, the Undo button loses its focus while an undo runs):
  every disabled Zs control keeps a focus it already has (criterion 14); 14.6 runs before 14.19, whose Undo
  criterion relies on it. Today `ZsControlCore` drops the focus on disable: `FocusableActionDetector(enabled:
  !disabled)` turns its node's `canRequestFocus` off (zs_control_core.dart:521-522), and the reason wrapper's
  `ExcludeFocus` (:457-461) drops it as well.
- Checked against the code on 2026-12-05: no finding is fixed yet. U1: no keyboard move scrolls
  (zs_menu_panel.dart:545-564, :503-519; the list is a plain `SingleChildScrollView`, :708). U2: no close on the
  window's key state in `zs_menu_anchor.dart` or `zs_select.dart`; `ZsAppearance.inactive` carries it already
  (zs_control_core.dart:189). U3: `_typeKey` reads `event.character` without modifiers (zs_menu_panel.dart:611-618).
  U4: disabling clears hover (zs_control_core.dart:302-310), enabling does not set it again; the reason wrapper
  is a second tree shape (:457-463). U5: `_CoreSemantics` has no `role` (:574-599); tabs set `button: true`
  (zs_segmented.dart:341-347). U6: MainWindowChrome.swift:342-354. N6: zs_control_core.dart:488-490 over
  zs_button.dart:346-357. N7: zs_resize_edge.dart:376-391, :544-545. N8: zs_radio.dart:141. N9:
  zs_split_button.dart:271-275.
- Source conflict: item 6 says "as `WindowChromeHost` does". `WindowChromeHost` undoes nothing: AppKit posts no
  failure notification outside the engine's window delegate, so it counts an entry as failed when the window is
  not in full screen 2 s after `willEnterFullScreen`, and measures again (WindowChromeHost.swift:107-109,
  :192-218). Criterion 7 reads item 6 as "detect the failure the same way, then undo".
- Source conflict: the report says hover is wrong after any disable and enable (U4). By reading, the path without
  a reason is the broken one. With a reason the tree changes and the new `MouseRegion` gets an enter from the
  mouse tracker. Criterion 4 tests both paths.
- Decision: 2026-12-05 (Ralph) — a menu that closes because its window stopped being key gives the focus back
  to its trigger, as Esc does (zs_select.dart:294), not nowhere as a click outside (:672); criterion 2.
- Decision: 2026-12-05 (Ralph) — U6 stays in this story.
- U3's first check: if Flutter reports no character with ⌘ held, the ⌘ case does not reproduce; record that in
  `## Auto Run Result`. The ⌥ case likely reproduces either way, because ⌥ with a letter types a character on
  macOS (⌥W gives "∑"). `ZsControlCore` already skips activation keys held with ⌘, ⌃ or ⌥
  (zs_control_core.dart:226-230).
- N8, second part: `ZsRadio` takes its own hover from `RawRadio`'s hover highlight, which Flutter turns off in
  touch highlight mode, and `zsRingFollowsInput` sets that mode on every press (zs_focus_ring.dart:181-184).
  `ZsControlCore` avoids this with its own `MouseRegion` (zs_control_core.dart:22-24). The second `ZsRadio` user
  with a row is the ref delete sheet (app/lib/src/features/bookmarks/ref_delete_sheet.dart:205).
- U5: whether the macOS engine passes the tab role on to VoiceOver is not checked. The witness reads the
  semantics tree; the story's [UI] check listens to the Settings window's tabs with VoiceOver. Flutter checks
  that a tab has a selected state and a tap action, and that a tab bar holds only tabs.
- Tests that change with the fixes: zs_segmented_test.dart:131-148 checks only the selected state of a tab;
  zs_select_test.dart:82 covers the list opened at the chosen row, not a keyboard move.
