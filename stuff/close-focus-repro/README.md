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
C's text read "Dart focus: elsewhere" in the reported run. In scripted runs it read "Dart focus: here". A
window reads "elsewhere" once another app is active, which may explain the difference.
The console shows AppKit making A key while B closes, then Flutter's view focus request making C key.

## Why

Flutter's `WindowManager` builds its `Window` widgets without keys (`_WindowManagerState.build` in
`packages/flutter/lib/src/widgets/_window.dart`). So when a window closes, the next window in the list takes over
its place in the widget tree:

1. AppKit makes A key while B closes, and Dart moves the focus to A. This is correct.
2. B leaves the list of windows `[A, B, C]`. C's `Window` widget now updates the element that was B's, and C gets B's
   `View` state with B's focus scope.
3. C's content moves to the new place and keeps its state, because the widget inside `View` has a global key. The move
   makes its `Focus(autofocus: true)` run again (`_FocusState.deactivate` resets `_didAutofocus`, `focus_scope.dart`).
   Flutter applies an autofocus after the build, and only if the scope has no focused child. B's content is gone by
   then, so the focus goes from A to C.
4. The `View` sees its scope gain focus and calls `PlatformDispatcher.requestViewFocusChange` for C (`view.dart`,
   `_scopeFocusChangeListener`).
5. The engine's `-[FlutterEngine onFocusChangeRequest:]` calls `makeKeyWindow` on C's window, without ordering
   it front (`FlutterEngine.mm`).

The fix is a widget key in `_WindowManagerState.build`:

```dart
return Window(
  key: ObjectKey(entry.controller),
  controller: entry.controller,
  child: entry.builder(context),
);
```

Zanshin has it in its own `AppWindowManager` (`app/lib/src/features/window/app_window_manager.dart`), which can go once
Flutter's widget has it.

A scripted copy of this app on the real engine (2026-12-12, framework 5a1b24f9ad) showed the cause. The script brought
the windows into the order of the steps and closed B with `performClose:`, as its red button does. With Flutter's
`WindowManager`, C became the key window. With a copy of `WindowManager` that has this widget key, A stayed the key
window and Flutter sent no focus request. With Flutter's `WindowManager` and `autofocus: false`, A stayed the key window
too. An app does not need its own `autofocus` to hit the bug, because every `Navigator` has one.

The filed issue names another cause: `FocusAttachment.detach` picks C from the focus history. That is wrong: B no longer
holds the focus when its content goes. `flutter-issue-draft.md` has a draft of a comment that corrects it.

Related: flutter/flutter#187436 and PR #188016 (Windows, activation), #197224 (same engine call path).
