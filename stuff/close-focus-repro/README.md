# close_focus_repro

Minimal macOS app that reproduces a multi-window focus bug in Flutter's windowing API: after the key window
closes, Flutter makes a window key that is hidden behind another one, instead of the frontmost window.

Reported as https://github.com/flutter/flutter/issues/198395. Seen in Zanshin on Flutter master 3.51.0-1.0.pre-456 (framework 5a1b24f9ad, engine d37fbf7239, 2026-12-01).

## Run

Needs Flutter's main channel and the windowing flag (`flutter config --enable-windowing`). Then:

```bash
flutter run -d macos
```

The console prints one line per key-window change, with who made the window key. A run of the steps below
(timestamps cut):

```text
REPRO key window: A (made key by AppKit); frontmost window: A
REPRO key window: B (made key by AppKit); frontmost window: A
REPRO key window: A (made key by AppKit); frontmost window: B
REPRO key window: C (made key by AppKit); frontmost window: A
REPRO key window: A (made key by AppKit); frontmost window: A
REPRO key window: B (made key by AppKit); frontmost window: B
REPRO key window: A (made key by AppKit, while closing a window); frontmost window: A
REPRO key window: C (made key by Flutter's view focus request); frontmost window: A
```

The last two lines are the bug. "frontmost window" is read when the window becomes key, so a new window
is not yet in front then.

## Steps

``⌘` `` below is "Move focus to next window" (System Settings › Keyboard › Keyboard Shortcuts › Keyboard); on a
German layout it is ⌘´.

1. Window A opens. Click **Open B**: window B opens in front and is key.
2. Click into window A, then click **Open C**: window C opens in front and is key.
3. Press ⌘` until window B is key, in front of A, and C is hidden behind A.
4. Close window B with its red close button.

**Expected:** A, the frontmost window, is key: the Window menu checks A, and ⌘W closes A.

**Actual:** C is key while it stays hidden behind A: the Window menu checks C, and ⌘W closes the hidden C.
C's text reads "Dart focus: elsewhere": Dart focuses C's view scope, not C's focus node.
The console shows AppKit making A key while B closes, then Flutter's view focus request making C key.

## Why (read from the code, not stepped through)

1. Closing B destroys its view while B's focus node holds primary focus. Dart never got B's "unfocused" event,
   because `-[FlutterWindowController destroyWindow:]` clears the window's delegate before it closes the window.
2. `FocusAttachment.detach` moves focus to the most recently focused node in the root scope's history
   (`focus_manager.dart`). That history follows focus, not the window order, so it picks C's view.
3. C's `View` sees its scope gain focus and calls `PlatformDispatcher.requestViewFocusChange` (`view.dart`,
   `_scopeFocusChangeListener`).
4. The engine's `-[FlutterEngine onFocusChangeRequest:]` calls `makeKeyWindow` on C's window, without ordering
   it front (`FlutterEngine.mm`).

Related: flutter/flutter#187436 and PR #188016 (Windows, activation), #197224 (same engine call path).
