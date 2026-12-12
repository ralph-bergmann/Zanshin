---
id: 92
type: bug
title: "After a window closes, Flutter's focus request still makes a hidden window key [fix] [UI]"
parent: epic-findings-of-the-code-review-of-2026-11-30
covers: [R3]
after: []
refined: true
hitl: false
risk: medium
---

# After a window closes, Flutter's focus request still makes a hidden window key [fix] [UI]

## Description

*(Added 2026-12-11, Ralph — Bug 14.90's fix did not work on the real screen; a diagnostic log and a minimal Flutter app
showed the cause.)*

**Observed.** Bug 14.90's steps still fail on the real screen: after ⌘´ cycling, closing Settings leaves the Window
menu's checkmark on the hidden Projects window, and ⌘W closes it. Bug 14.90's runner tests pass: they simulate AppKit
picking the hidden window, which is not what happens.

**Expected.** As in TextEdit: when a window closes, the frontmost remaining window becomes key and main, and stays so.

**Reproduction in Zanshin.**
1. Open the project window of `alpha`; open Settings, then All Projects.
2. Press ⌘´ (⌘` on a US layout) until Settings lies over `alpha` and Projects is hidden behind them.
3. Close Settings with its red close button.
4. Observed: the Window menu checks Projects; ⌘W closes the hidden Projects window.

**Cause (seen in a diagnostic log of the runner, 2026-12-11, and in the minimal app).**
1. Closing Settings runs `-[FlutterWindowController destroyWindow:]` → `-[NSWindow _close]`; AppKit makes `alpha`, the
   frontmost window, key. Correct.
2. Bug 14.90's `keyFrontmost()` runs on the next run-loop turn, finds `alpha` already key and does nothing. Correct.
3. Then `-[FlutterEngine onFocusChangeRequest:]` → `-[NSWindow makeKeyWindow]` makes Projects key, without ordering it
   front. The request comes from Dart (`PlatformDispatcher.requestViewFocusChange`).

Read from the Flutter code, not stepped through: Settings' view unmounts while its focus node holds primary focus (Dart
never got its "unfocused" event: the engine clears the window's delegate before it closes the window).
`FocusAttachment.detach` moves focus to the most recently focused node in the root scope's history, which follows focus,
not the window order, so it picks Projects' view; that view's `_scopeFocusChangeListener` asks the engine to focus it.

**Minimal reproduction outside Zanshin.** `stuff/close-focus-repro/` (README.md has the steps and the console output);
Ralph reproduced it twice on 2026-12-11, and Flutter's triage reproduced it on master. It is a Flutter bug.

## Requirements

1. **R3 — Reproduced first (epic C1):** The plan shall record a test that fails because a focus request after a close
   makes a hidden window key.
2. **R3 — The side of the fix:** The plan shall state whether the fix acts on the Dart focus, on the runner, or on
   both, and why.
3. **R3 — Frontmost window is key:** WHEN one of Zanshin's windows closes, the frontmost remaining visible window shall
   become key and main.
4. **R3 — It stays key:** WHEN Flutter sends its focus request after the close, the window of requirement 3 shall stay
   key and main.
5. **R3 — Typing follows:** WHEN the user types after the close, the window of requirement 3 shall receive the keys.
6. **R3 — Focus requests that are right still work:** WHEN Flutter asks to focus a window for another reason than a
   close, that window shall become key as today.
7. **R3 — Bug 14.90's code:** IF no test shows a case that only `keyFrontmost()` handles, THEN the story shall remove it
   with its tests.
8. **R3 — The workaround names its cause:** WHERE the fix works around Flutter, a code comment shall name the Flutter
   issue, so that the workaround can go with it.
9. **R3 — Proof instead of a fix:** IF the pinned Flutter no longer shows the bug, THEN the plan shall record that
   evidence and change no behaviour.

## Invariants & Boundaries

- Must not change: what ⌘´ and ⇧⌘´ cycle through; Bugs 14.86 and 14.88 (confirmations keep the window order and the
  keys); Story 14.77's window order when Zanshin loses focus.
- Non-goal: changing Flutter; a window the user minimised; the About panel that AppKit itself puts behind the project
  window when Settings closes.

## Verification

| Requirement | Condition | Expected | Check |
| --- | --- | --- | --- |
| 1, 3, 4 | Three windows, one hidden; the front one closes; the focus request follows | The frontmost visible window is key and main | A test at the level of the cause (a widget test of the focus path, or a runner XCTest that sends the engine's focus request), seen failing before the change |
| 5 | Typing after the close | The text lands in the frontmost window | The same test, or a widget test of the focus |
| 6 | A focus request without a close (a window opened or brought forward) | That window is key | Runner XCTest or widget test |
| 7 | `keyFrontmost()` taken out | A test fails, or the code goes | The plan names the test or the removal |

Verify: The reproduction above: the Window menu checks `alpha`, ⌘W closes `alpha` (Ralph, after the loop; it does not
hold up the story).

## References

- parent — _bmad-output/initiative-zanshin/tickets/epic-findings-of-the-code-review-of-2026-11-30/epic-findings-of-the-code-review-of-2026-11-30.md, R3, C1–C2, decision of 2026-12-10 (the Mac way)
- issue — https://github.com/flutter/flutter/issues/198395
- related — 14.90, 14.88, 14.86

## Notes

- Flutter issue filed by Ralph 2026-12-11. State on 2026-12-12: open, reproduced on master by Flutter's triage, no fix.
  A workaround is needed.
- Diagnostic log (2026-12-11, runner build with a temporary log of every didBecomeKey with its call stack): WILL CLOSE
  'alpha Settings' (key) → BECAME KEY 'alpha' from -[NSWindow _close] in -[FlutterWindowController destroyWindow:] →
  KEY FRONTMOST does nothing → BECAME KEY 'Projects' from -[NSWindow makeKeyWindow] in
  -[FlutterEngine onFocusChangeRequest:] ← flutter::Shell::RequestViewFocusChange.
- Minimal app: stuff/close-focus-repro (windows A, B, C; Open B, click A, Open C, ⌘´ until B is over A, close B → C is
  key and hidden; C's text reads 'Dart focus: elsewhere'). Its console log names who made each window key.
- Flutter code: packages/flutter/lib/src/widgets/view.dart (_scopeFocusChangeListener, didChangeViewFocus),
  focus_manager.dart (FocusAttachment.detach, unfocus previouslyFocusedChild), engine FlutterEngine.mm
  onFocusChangeRequest:, FlutterWindowController.mm destroyWindow: (delegate cleared before close); SDK of 2026-12-01.
- Decided (Ralph, 2026-12-10): windows behave as a Mac user expects them to.
- Seen 2026-12-12: while Zanshin is active, AppKit puts the project window over the About panel when Settings closes.
  That is AppKit's own choice and stays.
