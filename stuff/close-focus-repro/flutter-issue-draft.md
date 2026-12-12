**Title:** [macOS][windowing] After the key window closes, a framework focus request makes a hidden window key

### Steps to reproduce

1. On the master channel with `flutter config --enable-windowing`, create a macOS app and set up the runner as in
   `examples/multiple_windows`: a headless `FlutterEngine` in `AppDelegate`, no window in `MainMenu.xib`.
   Replace `lib/main.dart` with the code sample below. Run `flutter run -d macos`.
2. Window A opens. Click **Open B**.
3. Click into window A, then click **Open C**.
4. Press ⌘` (Move focus to next window; on a US keyboard the key left of 1) until B is key, in front of A, and C is hidden behind A.
5. Close B with its red close button.

### Expected results

A, the frontmost remaining window, is key, as in other Mac apps (TextEdit with three documents behaves so).
The Window menu checks A, and ⌘W closes A.

### Actual results

C is key although it stays hidden behind A. The Window menu checks C, and ⌘W closes the hidden C. C's text
reads "Dart focus: elsewhere".

A `didBecomeKey` observer that logs the call stack shows two key changes when B closes:

1. AppKit makes A key inside `-[NSWindow _close]`, called from `-[FlutterWindowController destroyWindow:]`.
   This is correct.
2. Right after, `-[FlutterEngine onFocusChangeRequest:]` calls `-[NSWindow makeKeyWindow]` on C, without
   ordering it front. The request comes from `PlatformDispatcher.requestViewFocusChange` in Dart.

My reading of the code (I did not step through it):

- `destroyWindow:` clears the window's delegate before it closes the window, so B's view never gets an
  "unfocused" event and B's focus node still holds primary focus when the view unmounts.
- `FocusAttachment.detach` then moves focus to the most recently focused node in the root scope's history.
  That history follows focus, not the window order, so it picks C's view scope.
- C's `View` sees its scope gain focus in `_scopeFocusChangeListener` and requests view focus for C. The engine
  makes C's window key.

Related: #187436 and #188016 (Windows: a framework focus request activated the wrong window; the fix covered
activation, not closing) and #197224 (the same `onFocusChangeRequest:` path on macOS, a different symptom).

### Code sample

<details><summary>lib/main.dart</summary>

```dart
// ignore_for_file: invalid_use_of_internal_member, implementation_imports

import 'package:flutter/src/widgets/_window.dart';
import 'package:flutter/widgets.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runWidget(const ReproApp());
}

class ReproApp extends StatefulWidget {
  const ReproApp({super.key});

  @override
  State<ReproApp> createState() => _ReproAppState();
}

class _ReproAppState extends State<ReproApp> {
  final WindowController main = WindowController(size: const Size(700, 500), title: 'A');

  @override
  Widget build(BuildContext context) => WindowManager(
    initialWindows: [WindowEntry(controller: main, builder: (context) => const MainContent())],
  );
}

class _Delegate with WindowControllerDelegate {
  _Delegate(this.onDestroyed);

  final VoidCallback onDestroyed;

  @override
  void onWindowDestroyed() {
    onDestroyed();
    super.onWindowDestroyed();
  }
}

class MainContent extends StatelessWidget {
  const MainContent({super.key});

  void _open(BuildContext context, String title) {
    final WindowRegistry registry = WindowRegistry.of(context);
    late final WindowEntry entry;
    final WindowController controller = WindowController(
      size: const Size(420, 300),
      title: title,
      delegate: _Delegate(() => registry.unregister(entry)),
    );
    entry = WindowEntry(controller: controller, builder: (context) => Pane(title: title));
    registry.register(entry);
  }

  @override
  Widget build(BuildContext context) => Pane(
    title: 'A',
    children: [
      _Button(label: 'Open B', onTap: () => _open(context, 'B')),
      _Button(label: 'Open C', onTap: () => _open(context, 'C')),
    ],
  );
}

class Pane extends StatelessWidget {
  const Pane({super.key, required this.title, this.children = const []});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.ltr,
    child: DefaultTextStyle(
      style: const TextStyle(fontSize: 18, color: Color(0xFF000000)),
      child: ColoredBox(
        color: const Color(0xFFF2F2F2),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              Text('Window $title', style: const TextStyle(fontSize: 32)),
              Focus(
                autofocus: true,
                child: Builder(
                  builder: (context) => Text(
                    Focus.of(context).hasPrimaryFocus ? 'Dart focus: here' : 'Dart focus: elsewhere',
                  ),
                ),
              ),
              ...children,
            ],
          ),
        ),
      ),
    ),
  );
}

class _Button extends StatelessWidget {
  const _Button({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: ColoredBox(
      color: const Color(0xFF3366CC),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Text(label, style: const TextStyle(color: Color(0xFFFFFFFF))),
      ),
    ),
  );
}
```

</details>

<details><summary>macos/Runner/AppDelegate.swift (with the key-window log)</summary>

```swift
import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  var engine: FlutterEngine?

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }

  override func applicationDidFinishLaunching(_ notification: Notification) {
    engine = FlutterEngine(name: "project", project: nil)
    RegisterGeneratedPlugins(registry: engine!)
    engine!.run(withEntrypoint: nil)
    NotificationCenter.default.addObserver(
      forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main
    ) { note in
      guard let window = note.object as? NSWindow else { return }
      let stack = Thread.callStackSymbols.joined(separator: "\n")
      let by = stack.contains("onFocusChangeRequest") ? "Flutter's view focus request"
        : stack.contains("_close") ? "AppKit, while closing a window" : "AppKit"
      let front = NSApp.orderedWindows.first(where: \.isVisible)?.title ?? "-"
      NSLog("REPRO key window: %@ (made key by %@); frontmost window: %@", window.title, by, front)
    }
  }
}
```

</details>

### Logs

<details><summary>Console output of the steps above (timestamps cut)</summary>

"frontmost window" is read when the window becomes key, so a newly opened window is not in front yet.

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

</details>

### Flutter Doctor output

<details><summary>Doctor output</summary>

```console
❯ flutter doctor -v
[✓] Flutter (Channel master, 3.51.0-1.0.pre-456, on macOS 27.2.1 26B131 darwin-arm64, locale de-DE) [2,9s]
    • Flutter version 3.51.0-1.0.pre-456 on channel master at /Users/ralph.bergmann/development/sdks/flutter
    • Upstream repository https://github.com/flutter/flutter.git
    • Framework revision 5a1b24f9ad (10 days ago), 2026-12-01 11:43:25 +0000
    • Engine revision 92dd8d7b91
    • Dart version 3.15.0 (build 3.15.0-197.0.dev)
    • DevTools version 2.63.0-dev.0
    • Feature flags: enable-web, enable-linux-desktop, enable-macos-desktop, enable-windows-desktop, enable-android, enable-ios, cli-animations, enable-native-assets, enable-record-use, enable-swift-package-manager,
      omit-legacy-version-file, enable-windowing, enable-lldb-debugging, enable-uiscene-migration, enable-riscv64, enable-macos-arm64-only, enable-hcpp

[!] Xcode - develop for iOS and macOS (Xcode 27.2) [2,7s]
    • Xcode at /Applications/Xcode.app/Contents/Developer
    • Build 27B52
    ✗ Unable to get list of installed Simulator runtimes.
    • CocoaPods version 1.17.0
```

</details>

---

# Draft of a follow-up comment

The text above is the issue as filed (https://github.com/flutter/flutter/issues/198395). Its "My reading of the code" is
wrong; this comment corrects it. Not posted yet.

Before you post it: Flutter's AI policy (`CONTRIBUTING.ai.md` in the Flutter repo) asks you to verify AI output yourself
and to edit its text. To verify it, run this app with `flutter run -d macos` and repeat the steps three times:

1. With `debugFocusChanges = true;` in `main()`. The lines quoted in the comment must appear while B closes, among others
   and without the nodes' names. C becomes the key window.
2. With `autofocus: false` in `Pane`. A must stay the key window.
3. With `autofocus: true` again, and the `return Window(...)` line in your Flutter checkout replaced by the fixed one. A must stay the key window, and
   the log's last line ("made key by Flutter's view focus request") must be missing.

Then take the changes back.

The comment:

I found the cause, and it is not the one in my description: the focus history is not involved.

`_WindowManagerState.build` (`packages/flutter/lib/src/widgets/_window.dart`) builds its `Window` widgets without keys.
When B closes, C is the next window in the list and takes over B's element, with B's `View` state and focus scope. That
move schedules the `Focus(autofocus: true)` in C's content again. When it is applied, B's node has left the scope, so C
gets the focus and the `View` requests focus for C's window.

This is `debugFocusChanges` while B closes, from a scripted copy of the sample on 5a1b24f9ad (shortened, nodes named
after their windows):

```text
Updating focus from node B to node A
Autofocus scheduled for node C: scope View Scope (focusedChildren: [node B])
Applying autofocus: node C
Updating focus from node A to node C
REPRO key window: C (made key by Flutter's view focus request); frontmost window: A
```

C's text then reads "Dart focus: here", not "elsewhere" as in my description.

A widget key fixes it (the line is unchanged on master at 9c854ec4f0):

```diff
-            return Window(controller: entry.controller, child: entry.builder(context));
+            return Window(
+              key: ObjectKey(entry.controller),
+              controller: entry.controller,
+              child: entry.builder(context),
+            );
```

With it, A stays the key window after the same steps, and no focus request follows. Without it but with
`autofocus: false` in the sample, A stays the key window too. An app does not need its own `autofocus` to hit this:
every `Navigator` has a `Focus(autofocus: true)`.
