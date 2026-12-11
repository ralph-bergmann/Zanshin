import Cocoa
import FlutterMacOS

// As in Flutter's examples/multiple_windows: a headless engine; Dart creates the windows.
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
    // Logs every key-window change and who made it: AppKit (on close) or Flutter (a view focus request).
    NotificationCenter.default.addObserver(
      forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main
    ) { note in
      guard let window = note.object as? NSWindow else { return }
      let stack = Thread.callStackSymbols.joined(separator: "\n")
      let by = stack.contains("onFocusChangeRequest") ? "Flutter's view focus request"
        : stack.contains("_close") ? "AppKit, while closing a window" : "AppKit"
      let front = NSApp.orderedWindows.first(where: \.isVisible)?.title ?? "-"
      // NSLog, not print: `flutter run` shows the app's unified log, not its stdout.
      NSLog("REPRO key window: %@ (made key by %@); frontmost window: %@", window.title, by, front)
    }
  }
}
