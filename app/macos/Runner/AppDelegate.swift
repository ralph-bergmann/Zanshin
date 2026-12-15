import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  /// The view-less engine; Dart creates every window (WindowingBootstrap.swift).
  private var windowing: WindowingBootstrap?

  override func applicationDidFinishLaunching(_ notification: Notification) {
    windowing = WindowingBootstrap()
    windowing?.start()
  }

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    // AppKit runs this check deferred, so a transient gap between two Dart
    // windows - the splash going away after the main window opened - would
    // quit the app. Dart's window registry owns the rule instead: it exits the
    // process when a window unregisters and none that keeps the app alive is
    // left (Story 11.12).
    return false
  }

  override func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    // A Dock click with no visible window: Dart brings back the minimised
    // project window or shows Projects (Story 11.12 item 7). AppKit itself has
    // nothing to reopen - every window is Dart's.
    if !flag {
      windowing?.reopen()
    }
    return false
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}

extension FlutterViewController {
  /// AppKit turns the Mac's combination for the context menu (⌃↩ unless the
  /// user changed it) into this command, which the engine does not know. Flutter
  /// gets it as the context-menu key of other keyboards, which opens the
  /// app's menus, a text field's too.
  @available(macOS 15.0, *)
  open override func contextMenuKeyDown(_ event: NSEvent) {
    // A held key must not open the menu again after Esc.
    if event.isARepeat {
      return
    }
    // Without modifiers: the framework takes the context-menu key only so, and
    // the engine then releases the ⌃ that is still held.
    // With the character such a key has (NSMenuFunctionKey): where Flutter has
    // no use for the key, AppKit looks for it in the main menu, and no
    // character at all matches an item without a shortcut, About.
    let characters = "\u{F735}"
    func key(_ type: NSEvent.EventType) -> NSEvent? {
      NSEvent.keyEvent(
        with: type, location: .zero, modifierFlags: [], timestamp: event.timestamp, windowNumber: event.windowNumber,
        context: nil, characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: 0x6E)
    }
    if let down = key(.keyDown), let up = key(.keyUp) {
      keyDown(with: down)
      keyUp(with: up)
    }
  }
}
