# App check

What no test of ours can show, because only macOS itself does it. In a test we hand our code the event macOS would send;
whether macOS really sends it, and what it then does with our windows, shows only in the running app.

Claude goes through all entries after an update of Flutter (the gate names this file when Flutter is new), and tells Ralph
the result of each. An entry marked "Ralph" needs Ralph. Use a copy of the app with a bundle id and a home folder of its
own, so that Ralph's windows, settings and projects stay as they are.

Our own part of each entry has tests; the entry names the main one. An entry goes when a test can show all of it.

## 1. Clicks beside an open dialog do nothing

- **Do:** Open About Zanshin, jj log Configurations with an unsaved edit, and Projects. In Projects, right-click a group
  and choose Delete group. While the dialog asks, click Clone… and Add folder in Projects, Apply in jj log Configurations,
  and into the About window. Then press Cancel and click Clone….
- **Must happen:** No click does anything, and no window comes in front of the dialog. After Cancel, Clone… opens its
  form.
- **Our part:** `RunnerTests.swift`, `testTheModalMonitorSwallowsTheEventsOfAnotherWindowAndLeavesItTheMouseUp`

## 2. A dialog stays in front

- **Do:** Open About Zanshin, Settings and Projects. In Projects, right-click a group and choose Delete group. Then, one
  after another: switch to another app and back; open Mission Control and leave it; open Mission Control and click another
  window of Zanshin there.
- **Must happen:** Each time the dialog is in front of all windows of Zanshin, About included, and Esc still answers it.
- **Our part:** `RunnerTests.swift`, `testAnotherWindowBecomingKeyWhileAConfirmationIsOpenPutsTheWindowsBack`

## 3. ⌃↩ is the Mac's key for the context menu

- **Do:** Press ⌃↩ on a project's row in Projects, and on the parent's id in the inspector. Then open Delete group and
  press ⌃↩ twice: with the focus on Cancel and, after Tab, on Delete group.
- **Must happen:** The row and the id open their context menu. The dialog stays open, and the group is still there.
- **Our part:** `RunnerTests.swift`, `testTheContextMenuKeyReachesFlutterAsThatKeyWithoutModifiersAndOnceWhileHeld`;
  `zs_confirm_dialog_test.dart`, the two tests that name ⌃↩

## 4. VoiceOver reads the open dialog, and all windows after it (Ralph)

Cannot pass before Story 14.148 is done: until then VoiceOver gets nothing from our windows but their three buttons.

- **Do:** Switch VoiceOver on and open Projects and the project window. In Projects, choose Delete group and walk through
  everything VoiceOver reaches. Press Cancel and walk again.
- **Must happen:** With the dialog open, VoiceOver reads its title, its text and its buttons, and nothing of the other
  windows but their three window buttons. Afterwards it reaches all windows again.
- **Our part:** `sheet_windows_test.dart`, "VoiceOver finds only the newest dialog…"
