import Cocoa
import FlutterMacOS
import XCTest

@testable import zanshin

class RunnerTests: XCTestCase {

  /// A menu bar shaped like the engine's: View with the toggles and Enter Full Screen, Window with the system items.
  private func menuBar() -> NSMenu {
    let bar = NSMenu()
    let view = NSMenu(title: "View")
    view.autoenablesItems = false
    view.addItem(withTitle: "Detailed Cards", action: nil, keyEquivalent: "")
    view.addItem(withTitle: "Group Stacks", action: nil, keyEquivalent: "")
    view.addItem(withTitle: "Enter Full Screen", action: #selector(NSWindow.toggleFullScreen(_:)), keyEquivalent: "")
    let window = NSMenu(title: "Window")
    window.autoenablesItems = false
    window.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "")
    window.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
    window.addItem(
      withTitle: "Bring All to Front", action: #selector(NSApplication.arrangeInFront(_:)), keyEquivalent: "")
    for menu in [view, window] {
      bar.addItem(withTitle: menu.title, action: nil, keyEquivalent: "").submenu = menu
    }
    return bar
  }

  func testApplySetsCheckmarksEnabledStateAndFindsTheWindowMenu() throws {
    let bar = menuBar()
    let payload = try XCTUnwrap(
      MenuStateChannel.Payload([
        "checked": [
          ["menu": "View", "item": "Detailed Cards", "checked": true],
          ["menu": "View", "item": "Group Stacks", "checked": false],
          ["menu": "View", "item": "Missing", "checked": true],
        ],
        "enabled": ["performMiniaturize:": false, "performZoom:": false, "toggleFullScreen:": true],
        "titles": ["toggleFullScreen:": "Exit Full Screen", "missingSelector:": "Missing"],
      ]))
    let view = try XCTUnwrap(bar.item(withTitle: "View")?.submenu)
    let window = try XCTUnwrap(bar.item(withTitle: "Window")?.submenu)
    let fullScreen = try XCTUnwrap(view.items.first { $0.action == #selector(NSWindow.toggleFullScreen(_:)) })
    // NSMenuItem starts enabled: disabled first, so `true` below proves the write.
    fullScreen.isEnabled = false

    let windows = MenuStateChannel.apply(payload, to: bar)

    XCTAssertEqual(view.item(withTitle: "Detailed Cards")?.state, .on)
    XCTAssertEqual(view.item(withTitle: "Group Stacks")?.state, .off)
    XCTAssertEqual(fullScreen.title, "Exit Full Screen")
    XCTAssertEqual(fullScreen.isEnabled, true)
    XCTAssertEqual(window.item(withTitle: "Minimize")?.isEnabled, false)
    XCTAssertEqual(window.item(withTitle: "Zoom")?.isEnabled, false)
    XCTAssertFalse(
      bar.items.compactMap(\.submenu).flatMap(\.items).contains { $0.title == "Missing" },
      "a title for a selector no item has is skipped")
    XCTAssertTrue(windows === window)
  }

  func testAMalformedPayloadIsRejected() {
    XCTAssertNil(MenuStateChannel.Payload(nil))
    XCTAssertNil(MenuStateChannel.Payload(["checked": [], "enabled": ["performZoom:": "yes"], "titles": [:]]))
    XCTAssertNil(
      MenuStateChannel.Payload([
        "checked": [["menu": "View", "item": "Group Stacks"]], "enabled": [:], "titles": [:],
      ]))
    XCTAssertNil(MenuStateChannel.Payload(["checked": [], "enabled": [:]]), "titles is required")
    XCTAssertNil(
      MenuStateChannel.Payload(["checked": [], "enabled": [:], "titles": ["toggleFullScreen:": true]]),
      "a title must be a string")
    XCTAssertNotNil(MenuStateChannel.Payload(["checked": [], "enabled": [:], "titles": [:]]))
  }

  // MARK: - Code fonts

  func testFontsChannelKeepsFixedPitchFamiliesOnly() {
    XCTAssertEqual(FontsChannel.monospacedFamilies(of: ["Helvetica", "Menlo"]), ["Menlo"])
    // CoreText answers a missing family with another font, which must not count.
    XCTAssertEqual(FontsChannel.monospacedFamilies(of: ["Menlo", "Zanshin Gone Mono"]), ["Menlo"])
  }

  func testFontsChannelAnswersMonospacedFamiliesFromTheMac() {
    let messenger = FakeMessenger()
    let channel = FontsChannel(messenger: messenger)
    let codec = FlutterStandardMethodCodec.sharedInstance()
    let answered = expectation(description: "monospacedFamilies answered")
    var families: [String]?
    messenger.handlers["zanshin/fonts"]?(
      codec.encode(FlutterMethodCall(methodName: "monospacedFamilies", arguments: nil))
    ) { data in
      families = data.flatMap { codec.decodeEnvelope($0) } as? [String]
      answered.fulfill()
    }
    wait(for: [answered], timeout: 10)
    XCTAssertTrue(families?.contains("Menlo") ?? false, "Menlo is listed")
    XCTAssertFalse(families?.contains("Helvetica") ?? true, "Helvetica is not")

    var unknown: Data? = Data()
    messenger.handlers["zanshin/fonts"]?(codec.encode(FlutterMethodCall(methodName: "other", arguments: nil))) {
      unknown = $0
    }
    XCTAssertNil(unknown, "an unknown method is not implemented")
    withExtendedLifetime(channel) {}
  }

  // MARK: - Traffic-light position (Story 11.26)

  /// A titled, resizable, full-size-content window, like the engine's.
  private func plainWindow() -> NSWindow {
    let window = NSWindow(
      contentRect: NSRect(x: 100, y: 100, width: 900, height: 600),
      styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
      backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    return window
  }

  /// Lays the titlebar out and lets the chrome's next-turn pass run.
  private func settle(_ window: NSWindow) {
    window.contentView?.superview?.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
    window.contentView?.superview?.layoutSubtreeIfNeeded()
  }

  private func buttons(_ window: NSWindow) -> [NSButton] {
    [.closeButton, .miniaturizeButton, .zoomButton].compactMap { window.standardWindowButton($0) }
  }

  /// Each button's centre y, measured from the window's top edge.
  private func midsFromTop(_ window: NSWindow) -> [CGFloat] {
    buttons(window).map { window.frame.height - $0.convert($0.bounds, to: nil).midY }
  }

  private func assertCentred(_ window: NSWindow, at midY: CGFloat, _ message: String, line: UInt = #line) {
    let mids = midsFromTop(window)
    XCTAssertEqual(mids.count, 3, message, line: line)
    for mid in mids {
      XCTAssertEqual(mid, midY, accuracy: 0.5, message, line: line)
    }
  }

  /// All three buttons stand at the resting opacity.
  private func assertResting(_ window: NSWindow, _ message: String, line: UInt = #line) {
    let alphas = buttons(window).map(\.alphaValue)
    XCTAssertEqual(alphas.count, 3, message, line: line)
    for alpha in alphas {
      XCTAssertEqual(alpha, TrafficLightOverlayView.restingButtonAlpha, accuracy: 0.0001, message, line: line)
    }
  }

  /// The titlebar container is twice the line high and pinned to the top edge, which keeps AppKit's hover area for
  /// the × − + symbols on the moved buttons.
  private func assertContainerFollows(_ window: NSWindow, line midY: CGFloat, _ message: String, line: UInt = #line) {
    guard let container = buttons(window).first?.superview?.superview else {
      return XCTFail("no titlebar container: \(message)", line: line)
    }
    XCTAssertEqual(container.frame.height, midY * 2, accuracy: 0.5, message, line: line)
    XCTAssertEqual(container.frame.maxY, window.frame.height, accuracy: 0.5, message, line: line)
  }

  func testTheProjectWindowCentresItsButtonsOnTheTopBar() {
    let window = plainWindow()
    let chrome = MainWindowChrome(window: window, kind: .main, buttonMidY: 34)
    settle(window)
    assertCentred(window, at: 34, "on open")

    window.setFrame(NSRect(x: 100, y: 100, width: 1200, height: 760), display: false)
    settle(window)
    assertCentred(window, at: 34, "after a resize")
    assertContainerFollows(window, line: 34, "after a resize")

    window.appearance = NSAppearance(named: .darkAqua)
    settle(window)
    assertCentred(window, at: 34, "after switching to darkAqua")
    window.appearance = NSAppearance(named: .aqua)
    settle(window)
    assertCentred(window, at: 34, "after switching to aqua")

    // AppKit puts a button back where it lays it out: 8 pt higher, as the system position (centre 26) would be.
    guard let close = buttons(window).first else { return XCTFail("no close button") }
    let up: CGFloat = (close.superview?.isFlipped ?? false) ? -8 : 8
    close.setFrameOrigin(NSPoint(x: close.frame.minX, y: close.frame.minY + up))
    // AppKit drops a move made inside the button's own frame notification, so the chrome must not make one there.
    XCTAssertEqual(midsFromTop(window).first ?? 0, 26, accuracy: 0.5, "no move inside the frame notification")
    settle(window)
    assertCentred(window, at: 34, "after a button was set back")

    // The overlay's layout pass alone puts it back, without a run-loop turn.
    close.setFrameOrigin(NSPoint(x: close.frame.minX, y: close.frame.minY + up))
    window.contentView?.superview?.layoutSubtreeIfNeeded()
    assertCentred(window, at: 34, "after a layout pass")

    // The run-loop observer alone puts it back, with the overlay's layout path switched off.
    guard let overlay = close.superview?.subviews.compactMap({ $0 as? TrafficLightOverlayView }).first else {
      return XCTFail("no traffic-light overlay")
    }
    overlay.onLayout = nil
    close.setFrameOrigin(NSPoint(x: close.frame.minX, y: close.frame.minY + up))
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
    assertCentred(window, at: 34, "after a run-loop turn")

    // On hover AppKit resets the container to its own height together with the buttons; one placement restores both.
    guard let container = close.superview?.superview else { return XCTFail("no titlebar container") }
    container.frame = NSRect(
      x: container.frame.minX, y: window.frame.height - 66, width: container.frame.width, height: 66)
    close.setFrameOrigin(NSPoint(x: close.frame.minX, y: close.frame.minY + up))
    settle(window)
    assertCentred(window, at: 34, "after the container was reset")
    assertContainerFollows(window, line: 34, "after the container was reset")

    withExtendedLifetime(chrome) { window.close() }
  }

  func testTheButtonsFollowTheLineDartSends() {
    let window = plainWindow()
    let chrome = MainWindowChrome(window: window, kind: .main, buttonMidY: 34)
    settle(window)
    assertCentred(window, at: 34, "at 100 %")
    assertContainerFollows(window, line: 34, "at 100 %")

    // 150 %: the highest line the titlebar holds.
    chrome.buttonMidY = 51
    settle(window)
    assertCentred(window, at: 51, "at 150 %")
    assertContainerFollows(window, line: 51, "at 150 %")
    for button in buttons(window) {
      guard let host = button.superview else { return XCTFail("a button without a superview") }
      XCTAssertTrue(host.bounds.contains(button.frame), "inside the titlebar at 150 %: \(button.frame) in \(host.bounds)")
    }

    chrome.buttonMidY = 30.6
    settle(window)
    assertCentred(window, at: 30.6, "at 90 %")
    assertContainerFollows(window, line: 30.6, "at 90 %")

    withExtendedLifetime(chrome) { window.close() }
  }

  /// macOS keeps a visible toolbar on screen in full screen, a bar over the content; the chrome hides the empty
  /// toolbar while the window is in full screen and shows it again after.
  func testFullScreenHidesTheToolbar() throws {
    let window = plainWindow()
    let chrome = MainWindowChrome(window: window, kind: .main, buttonMidY: 34)
    settle(window)
    let toolbar = try XCTUnwrap(window.toolbar, "the chrome attaches a toolbar")
    XCTAssertTrue(toolbar.isVisible, "visible in a window")

    NotificationCenter.default.post(name: NSWindow.willEnterFullScreenNotification, object: window)
    XCTAssertFalse(toolbar.isVisible, "hidden from the start of the full-screen transition")

    NotificationCenter.default.post(name: NSWindow.didExitFullScreenNotification, object: window)
    settle(window)
    XCTAssertTrue(toolbar.isVisible, "visible again after leaving full screen")
    assertCentred(window, at: 34, "the buttons back on the line after leaving full screen")

    withExtendedLifetime(chrome) { window.close() }
  }

  /// AppKit tells only the window's delegate (the engine's) that a full-screen entry failed, and posts no exit: past
  /// the failure check the chrome shows the toolbar and the overlay again.
  func testAFailedFullScreenEntryRestoresTheToolbarAndTheOverlay() throws {
    let window = plainWindow()
    let chrome = MainWindowChrome(window: window, kind: .main, buttonMidY: 34)
    chrome.fullScreenEntryTimeout = .milliseconds(100)
    settle(window)
    let toolbar = try XCTUnwrap(window.toolbar, "the chrome attaches a toolbar")
    assertResting(window, "the overlay paints the resting buttons")

    NotificationCenter.default.post(name: NSWindow.willEnterFullScreenNotification, object: window)
    XCTAssertFalse(toolbar.isVisible, "hidden from the start of the full-screen transition")
    XCTAssertEqual(buttons(window).map(\.alphaValue), [1, 1, 1], "the overlay suppressed")

    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.3))
    settle(window)
    XCTAssertTrue(toolbar.isVisible, "visible again after the failure check")
    assertResting(window, "the overlay back after the failure check")
    assertCentred(window, at: 34, "the buttons on the line after the failure check")

    withExtendedLifetime(chrome) { window.close() }
  }

  /// A full-screen entry that arrives cancels the failure check: the toolbar and the overlay stay hidden past it.
  func testASuccessfulFullScreenEntryKeepsTheToolbarAndTheOverlayHidden() throws {
    let window = plainWindow()
    let chrome = MainWindowChrome(window: window, kind: .main, buttonMidY: 34)
    chrome.fullScreenEntryTimeout = .milliseconds(100)
    settle(window)
    let toolbar = try XCTUnwrap(window.toolbar, "the chrome attaches a toolbar")

    NotificationCenter.default.post(name: NSWindow.willEnterFullScreenNotification, object: window)
    NotificationCenter.default.post(name: NSWindow.didEnterFullScreenNotification, object: window)
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.3))
    settle(window)
    XCTAssertFalse(toolbar.isVisible, "still hidden past the failure check")
    XCTAssertEqual(buttons(window).map(\.alphaValue), [1, 1, 1], "the overlay still suppressed")

    // Leave full screen, so the window ends as the other tests' windows do.
    NotificationCenter.default.post(name: NSWindow.didExitFullScreenNotification, object: window)
    withExtendedLifetime(chrome) { window.close() }
  }

  /// A slow entry arrives after the failure check has restored the window: the entry hides the toolbar and the
  /// overlay again, so no bar stays over the full-screen content.
  func testAFullScreenEntryAfterTheFailureCheckHidesTheToolbarAndTheOverlayAgain() throws {
    let window = plainWindow()
    let chrome = MainWindowChrome(window: window, kind: .main, buttonMidY: 34)
    chrome.fullScreenEntryTimeout = .milliseconds(100)
    settle(window)
    let toolbar = try XCTUnwrap(window.toolbar, "the chrome attaches a toolbar")

    NotificationCenter.default.post(name: NSWindow.willEnterFullScreenNotification, object: window)
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.3))
    settle(window)
    XCTAssertTrue(toolbar.isVisible, "restored by the failure check")
    assertResting(window, "the overlay back after the failure check")

    NotificationCenter.default.post(name: NSWindow.didEnterFullScreenNotification, object: window)
    settle(window)
    XCTAssertFalse(toolbar.isVisible, "hidden again once the late entry arrives")
    XCTAssertEqual(buttons(window).map(\.alphaValue), [1, 1, 1], "the overlay suppressed again")

    // Leave full screen, so the window ends as the other tests' windows do.
    NotificationCenter.default.post(name: NSWindow.didExitFullScreenNotification, object: window)
    withExtendedLifetime(chrome) { window.close() }
  }

  /// Two shown windows with the chrome, the first of `kind`, the second of `otherKind`.
  private func twoShownWindows(
    _ kind: WindowChromeKind, _ otherKind: WindowChromeKind
  ) -> (NSWindow, MainWindowChrome, NSWindow, MainWindowChrome) {
    let window = plainWindow()
    let chrome = MainWindowChrome(window: window, kind: kind, buttonMidY: kind == .main ? 34 : nil)
    chrome.fullScreenEntryTimeout = .milliseconds(100)
    let other = plainWindow()
    let otherChrome = MainWindowChrome(window: other, kind: otherKind, buttonMidY: otherKind == .main ? 34 : nil)
    for shown in [window, other] {
      shown.orderFront(nil)
      settle(shown)
    }
    return (window, chrome, other, otherChrome)
  }

  /// Full screen in one project window leaves the other project window's toolbar shown while the entry starts, after
  /// it fails, in full screen and after it. A guard: with one shared identifier this passed too, because AppKit
  /// hands the visibility on only to a toolbar created later.
  func testFullScreenInOneWindowLeavesTheOtherWindowsToolbarShown() throws {
    let (window, chrome, other, otherChrome) = twoShownWindows(.main, .main)
    let toolbar = try XCTUnwrap(window.toolbar, "the chrome attaches a toolbar")
    let otherToolbar = try XCTUnwrap(other.toolbar, "the chrome attaches a toolbar")

    NotificationCenter.default.post(name: NSWindow.willEnterFullScreenNotification, object: window)
    XCTAssertFalse(toolbar.isVisible, "the full-screen window hides its own toolbar")
    XCTAssertTrue(otherToolbar.isVisible, "the other toolbar stays shown as the entry starts")

    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.3))
    settle(window)
    XCTAssertTrue(toolbar.isVisible, "restored by the failure check")
    XCTAssertTrue(otherToolbar.isVisible, "the other toolbar stays shown after a failed entry")

    NotificationCenter.default.post(name: NSWindow.willEnterFullScreenNotification, object: window)
    NotificationCenter.default.post(name: NSWindow.didEnterFullScreenNotification, object: window)
    XCTAssertFalse(toolbar.isVisible, "hidden in full screen")
    XCTAssertTrue(otherToolbar.isVisible, "the other toolbar stays shown in full screen")

    NotificationCenter.default.post(name: NSWindow.didExitFullScreenNotification, object: window)
    settle(window)
    XCTAssertTrue(toolbar.isVisible, "shown again after leaving full screen")
    XCTAssertTrue(otherToolbar.isVisible, "the other toolbar stays shown after leaving full screen")

    withExtendedLifetime((chrome, otherChrome)) {
      window.close()
      other.close()
    }
  }

  func testFullScreenInTheProjectWindowLeavesTheDialogsToolbarShown() throws {
    let (window, chrome, dialog, dialogChrome) = twoShownWindows(.main, .secondary)
    let toolbar = try XCTUnwrap(window.toolbar, "the chrome attaches a toolbar")
    let dialogToolbar = try XCTUnwrap(dialog.toolbar, "the chrome attaches a toolbar")

    NotificationCenter.default.post(name: NSWindow.willEnterFullScreenNotification, object: window)
    NotificationCenter.default.post(name: NSWindow.didEnterFullScreenNotification, object: window)
    XCTAssertFalse(toolbar.isVisible, "the project window hides its own toolbar")
    XCTAssertTrue(dialogToolbar.isVisible, "the dialog's toolbar stays shown")

    NotificationCenter.default.post(name: NSWindow.didExitFullScreenNotification, object: window)
    withExtendedLifetime((chrome, dialogChrome)) {
      window.close()
      dialog.close()
    }
  }

  /// A window opened while a project window is in full screen (Settings from the full-screen window, a second
  /// project) shows its own toolbar: a new toolbar takes over the visibility of toolbars that share its identifier.
  func testAWindowOpenedWhileAnotherIsInFullScreenShowsItsToolbar() throws {
    let window = plainWindow()
    let chrome = MainWindowChrome(window: window, kind: .main, buttonMidY: 34)
    window.orderFront(nil)
    settle(window)
    let toolbar = try XCTUnwrap(window.toolbar, "the chrome attaches a toolbar")
    NotificationCenter.default.post(name: NSWindow.willEnterFullScreenNotification, object: window)
    NotificationCenter.default.post(name: NSWindow.didEnterFullScreenNotification, object: window)

    for kind in [WindowChromeKind.secondary, .main] {
      let opened = plainWindow()
      let openedChrome = MainWindowChrome(window: opened, kind: kind, buttonMidY: kind == .main ? 34 : nil)
      opened.orderFront(nil)
      settle(opened)
      let openedToolbar = try XCTUnwrap(opened.toolbar, "the chrome attaches a toolbar")
      XCTAssertTrue(openedToolbar.isVisible, "a \(kind) window opened during full screen")
      withExtendedLifetime(openedChrome) { opened.close() }
    }
    XCTAssertFalse(toolbar.isVisible, "the full-screen window keeps its toolbar hidden")

    NotificationCenter.default.post(name: NSWindow.didExitFullScreenNotification, object: window)
    withExtendedLifetime(chrome) { window.close() }
  }

  func testADialogWindowKeepsTheSystemPosition() {
    let reference = plainWindow()
    reference.titlebarAppearsTransparent = true
    reference.titleVisibility = .hidden
    reference.toolbar = NSToolbar(identifier: "Reference")
    settle(reference)

    let window = plainWindow()
    let chrome = MainWindowChrome(window: window, kind: .secondary, buttonMidY: nil)
    settle(window)

    let expected = midsFromTop(reference)
    let actual = midsFromTop(window)
    XCTAssertEqual(actual.count, 3)
    for (mid, native) in zip(actual, expected) {
      XCTAssertEqual(mid, native, accuracy: 0.5)
    }
    XCTAssertNotEqual(actual.first ?? 0, 34, accuracy: 0.5)

    withExtendedLifetime(chrome) { window.close() }
    reference.close()
  }

  // MARK: - An accessibility press on the resting buttons

  /// The requests that reach a window without focus, of `kind`, after an accessibility press on each of `types`.
  private func requests(
    pressing types: [NSWindow.ButtonType], in kind: WindowChromeKind
  ) throws -> [String] {
    let window = RecordingWindow(
      contentRect: NSRect(x: 100, y: 100, width: 900, height: 600),
      styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
      backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.delegate = window
    let chrome = MainWindowChrome(window: window, kind: kind, buttonMidY: kind == .main ? 34 : nil)
    // A resizable window's zoom button enters full screen on a click; without full screen it zooms.
    window.collectionBehavior = .fullScreenNone
    window.orderFront(nil)
    settle(window)
    XCTAssertFalse(window.isKeyWindow, "shown without focus")
    for type in types {
      let button = try XCTUnwrap(window.standardWindowButton(type))
      XCTAssertLessThan(button.alphaValue, 1 / 510, "at rest, below half a step of an 8-bit colour channel")
      _ = button.accessibilityPerformPress()
    }
    withExtendedLifetime(chrome) { window.close() }
    return window.requests
  }

  func testAnAccessibilityPressOnTheProjectWindowsRestingButtonsReachesTheWindow() throws {
    XCTAssertEqual(
      try requests(pressing: [.closeButton, .miniaturizeButton, .zoomButton], in: .main),
      ["close", "miniaturize", "zoom"])
  }

  func testAnAccessibilityPressOnADialogsRestingButtonsReachesTheWindow() throws {
    XCTAssertEqual(try requests(pressing: [.closeButton, .zoomButton], in: .secondary), ["close", "zoom"])
  }

  // MARK: - The line over `zanshin/window_frames` (Story 11.27)

  /// Calls `method` on `zanshin/window_frames` through `messenger`; the decoded reply: nil, or the `FlutterError`.
  private func call(_ messenger: FakeMessenger, _ method: String, _ arguments: [String: Any]) -> Any? {
    let codec = FlutterStandardMethodCodec.sharedInstance()
    var reply: Any?
    var replied = false
    messenger.handlers["zanshin/window_frames"]?(
      codec.encode(FlutterMethodCall(methodName: method, arguments: arguments))
    ) { data in
      replied = true
      reply = data.flatMap { codec.decodeEnvelope($0) }
    }
    XCTAssertTrue(replied, "\(method) answered")
    return reply
  }

  private func handle(of window: NSWindow) -> Int {
    Int(bitPattern: Unmanaged.passUnretained(window).toOpaque())
  }

  /// Calls the dialog `window` again; answers whether the runner moved it.
  private func follow(_ messenger: FakeMessenger, _ window: NSWindow) -> Bool? {
    call(messenger, "follow", ["window": handle(of: window)]) as? Bool
  }

  func testTheStoreTakesTheLineWithRestoreAndPlaceButtons() {
    let key = "xctest-story-11-27"
    defer { UserDefaults(suiteName: "\(Bundle.main.bundleIdentifier!).window_frames")?.removeObject(forKey: key) }
    let messenger = FakeMessenger()
    let store = WindowFrameStore(messenger: messenger)
    let window = plainWindow()
    let restore: [String: Any] = [
      "window": handle(of: window), "key": key, "chrome": "main", "frame": "full", "level": "normal",
    ]

    // The main chrome needs a numeric line.
    XCTAssertEqual((call(messenger, "restore", restore) as? FlutterError)?.code, "bad-args")
    let mistyped = restore.merging(["buttonMidY": "34"]) { $1 }
    XCTAssertEqual((call(messenger, "restore", mistyped) as? FlutterError)?.code, "bad-args")

    XCTAssertNil(call(messenger, "restore", restore.merging(["buttonMidY": 34.0]) { $1 }))
    settle(window)
    assertCentred(window, at: 34, "restored on the line Dart sent")

    XCTAssertNil(call(messenger, "placeButtons", ["window": handle(of: window), "buttonMidY": 51.0]))
    settle(window)
    assertCentred(window, at: 51, "moved by placeButtons")

    XCTAssertEqual(
      (call(messenger, "placeButtons", ["window": handle(of: window)]) as? FlutterError)?.code, "bad-args")
    // A window the store does not hold (one closed meanwhile) is skipped, never dereferenced.
    let other = plainWindow()
    XCTAssertNil(call(messenger, "placeButtons", ["window": handle(of: other), "buttonMidY": 30.6]))
    settle(window)
    assertCentred(window, at: 51, "an unknown handle moves nothing")

    withExtendedLifetime(store) { window.close() }
    other.close()
  }

  // MARK: - Dialogs open on the project window's display

  private let frames = UserDefaults(suiteName: "\(Bundle.main.bundleIdentifier!).window_frames")!

  private func primaryScreen() throws -> NSScreen {
    try XCTUnwrap(NSScreen.screens.first, "a screen")
  }

  /// Saves `frame` under `key` as the store does: on the primary screen, or on a display that is not connected.
  private func saveFrame(_ frame: NSRect, key: String, connected: Bool = true) throws {
    let screen = try primaryScreen()
    let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID ?? 0
    let saved = WindowFrameStore.Frame(
      position: frame.origin, size: frame.size, displayId: connected ? id : 0,
      displayOffset: connected ? screen.frame.origin : CGPoint(x: -50000, y: 0), displaySize: screen.frame.size)
    frames.set(try JSONEncoder().encode(saved), forKey: key)
  }

  private func restore(
    _ messenger: FakeMessenger, _ window: NSWindow, key: String, chrome: String, frame: String,
    level: String = "normal", over: Any? = nil
  ) -> Any? {
    var arguments: [String: Any] = [
      "window": handle(of: window), "key": key, "chrome": chrome, "frame": frame, "level": level,
    ]
    if chrome == "main" {
      arguments["buttonMidY"] = 34.0
    }
    if let over = over {
      arguments["over"] = over
    }
    return call(messenger, "restore", arguments)
  }

  /// A project window restored by the store behind `messenger`, shown centred in the primary screen's visible frame.
  private func visibleProjectWindow(_ messenger: FakeMessenger, key: String) throws -> NSWindow {
    let window = plainWindow()
    XCTAssertNil(restore(messenger, window, key: key, chrome: "main", frame: "full"))
    let visible = try primaryScreen().visibleFrame
    window.setFrame(NSRect(x: visible.midX - 500, y: visible.midY - 350, width: 1000, height: 700), display: false)
    window.orderFront(nil)
    return window
  }

  private func assertCentred(_ window: NSWindow, over project: NSWindow, _ message: String, line: UInt = #line) {
    XCTAssertEqual(window.frame.midX, project.frame.midX, accuracy: 1, message, line: line)
    XCTAssertEqual(window.frame.midY, project.frame.midY, accuracy: 1, message, line: line)
  }

  func testTheProjectWindowRestoresItsSavedSizeAndOrigin() throws {
    let key = "xctest-story-11-33-project"
    defer { frames.removeObject(forKey: key) }
    let visible = try primaryScreen().visibleFrame
    let saved = NSRect(x: visible.minX + 40, y: visible.minY + 30, width: 1000, height: 700)
    try saveFrame(saved, key: key)
    let messenger = FakeMessenger()
    let store = WindowFrameStore(messenger: messenger)
    let window = plainWindow()

    XCTAssertNil(restore(messenger, window, key: key, chrome: "main", frame: "full"))

    XCTAssertEqual(window.frame, saved)
    withExtendedLifetime(store) { window.close() }
  }

  func testAFullDialogOpensCentredOverTheProjectWindowAtItsSavedSize() throws {
    let projectKey = "xctest-story-11-33-full-project"
    let key = "xctest-story-11-33-full"
    defer { [projectKey, key].forEach(frames.removeObject(forKey:)) }
    let messenger = FakeMessenger()
    let store = WindowFrameStore(messenger: messenger)
    let project = try visibleProjectWindow(messenger, key: projectKey)
    // Saved far away on a display that is gone: the size still comes back.
    try saveFrame(NSRect(x: 50000, y: 40, width: 700, height: 500), key: key, connected: false)
    let dialog = plainWindow()

    XCTAssertNil(restore(messenger, dialog, key: key, chrome: "secondary", frame: "full"))

    XCTAssertEqual(dialog.frame.size, NSSize(width: 700, height: 500), "the saved size")
    assertCentred(dialog, over: project, "centred over the project window, never at the saved origin")
    withExtendedLifetime(store) {
      dialog.close()
      project.close()
    }
  }

  func testAFullDialogSavedLargerThanTheScreenOpensInsideItsVisibleFrame() throws {
    let projectKey = "xctest-story-11-33-large-project"
    let key = "xctest-story-11-33-large"
    defer { [projectKey, key].forEach(frames.removeObject(forKey:)) }
    let messenger = FakeMessenger()
    let store = WindowFrameStore(messenger: messenger)
    let project = try visibleProjectWindow(messenger, key: projectKey)
    let visible = try primaryScreen().visibleFrame
    try saveFrame(
      NSRect(x: 0, y: 0, width: visible.width + 400, height: visible.height + 300), key: key, connected: false)
    let dialog = plainWindow()

    XCTAssertNil(restore(messenger, dialog, key: key, chrome: "secondary", frame: "full"))

    XCTAssertEqual(dialog.frame.size, visible.size, "shrunk to the visible frame")
    XCTAssertTrue(visible.contains(dialog.frame), "\(dialog.frame) inside \(visible)")
    withExtendedLifetime(store) {
      dialog.close()
      project.close()
    }
  }

  func testAPositionDialogOpensCentredAtItsContentSizeAndAgainOnAResizeBeforeItShows() throws {
    let projectKey = "xctest-story-11-33-position-project"
    let key = "xctest-story-11-33-position"
    defer { [projectKey, key].forEach(frames.removeObject(forKey:)) }
    let messenger = FakeMessenger()
    let store = WindowFrameStore(messenger: messenger)
    let project = try visibleProjectWindow(messenger, key: projectKey)
    let visible = try primaryScreen().visibleFrame
    try saveFrame(NSRect(x: visible.minX, y: visible.minY, width: 300, height: 200), key: key)
    let dialog = plainWindow()
    dialog.setContentSize(NSSize(width: 620, height: 400))

    XCTAssertNil(restore(messenger, dialog, key: key, chrome: "secondary", frame: "position"))

    XCTAssertEqual(dialog.contentRect(forFrameRect: dialog.frame).size, NSSize(width: 620, height: 400), "content size")
    assertCentred(dialog, over: project, "centred, never at the saved origin")
    dialog.setContentSize(NSSize(width: 620, height: 560))
    assertCentred(dialog, over: project, "centred again on a resize before it shows")
    withExtendedLifetime(store) {
      dialog.close()
      project.close()
    }
  }

  func testADialogWithoutAVisibleProjectWindowOpensCentredOnItsScreen() throws {
    let key = "xctest-story-11-33-alone"
    defer { frames.removeObject(forKey: key) }
    let visible = try primaryScreen().visibleFrame
    try saveFrame(NSRect(x: visible.minX, y: visible.minY, width: 700, height: 500), key: key)
    let messenger = FakeMessenger()
    let store = WindowFrameStore(messenger: messenger)
    let dialog = plainWindow()

    XCTAssertNil(restore(messenger, dialog, key: key, chrome: "secondary", frame: "full"))

    let screen = try XCTUnwrap(dialog.screen).visibleFrame
    XCTAssertEqual(dialog.frame.size, NSSize(width: 700, height: 500), "the saved size")
    XCTAssertEqual(dialog.frame.midX, screen.midX, accuracy: 1, "centred in the visible frame")
    XCTAssertEqual(dialog.frame.midY, screen.midY, accuracy: 1, "centred in the visible frame")
    withExtendedLifetime(store) { dialog.close() }
  }

  /// Runs `body` for each kind of dialog window, with the chrome, frame mode and level Dart asks for: restored and
  /// resized while hidden, as the engine does on the first frame of a window sized to its content; not shown yet. All
  /// take one size here, though Projects and Configurations open at a size of their own. `owner` is the window the
  /// dialog opens centred over: the project window, or for the confirmation another dialog in front of it. `messenger`
  /// reaches the store that holds them.
  private func forEachDialog(
    _ body: (_ name: String, _ dialog: NSWindow, _ owner: NSWindow, _ messenger: FakeMessenger) -> Void
  ) throws {
    let keys = ["xctest-first-key-project", "xctest-first-key-owner", "xctest-first-key-dialog"]
    let kinds = [
      ("Push", "secondary", "position", "floating"), ("Settings", "secondary", "position", "normal"),
      ("Projects", "secondary", "full", "normal"), ("Configurations", "secondary", "full", "floating"),
      ("confirmation", "alert", "position", "modal"),
    ]
    for (name, chrome, frame, level) in kinds {
      defer { keys.forEach(frames.removeObject(forKey:)) }
      let messenger = FakeMessenger()
      let store = WindowFrameStore(messenger: messenger)
      let project = try visibleProjectWindow(messenger, key: keys[0])
      let other = plainWindow()
      XCTAssertNil(restore(messenger, other, key: keys[1], chrome: "secondary", frame: "full"))
      other.setFrameOrigin(NSPoint(x: project.frame.minX + 20, y: project.frame.minY + 20))
      other.orderFront(nil)
      let owner = chrome == "alert" ? other : project
      let dialog = plainWindow()
      if chrome == "alert" {
        // The engine's style mask for a window that is not resizable.
        dialog.styleMask = [.titled, .closable, .fullSizeContentView]
      }
      XCTAssertNil(
        restore(
          messenger, dialog, key: keys[2], chrome: chrome, frame: frame, level: level,
          over: chrome == "alert" ? handle(of: other) : nil))
      dialog.setContentSize(NSSize(width: 560, height: 279))
      assertCentred(dialog, over: owner, "\(name): centred before it shows")

      body(name, dialog, owner, messenger)

      withExtendedLifetime(store) { [dialog, other, project].forEach { $0.close() } }
    }
  }

  func testADialogThatGrewOnScreenStaysWhereItIsWhenItFirstBecomesKey() throws {
    try forEachDialog { name, dialog, _, _ in
      // Shown while another app is active, so not key.
      dialog.orderFront(nil)
      let top = dialog.frame.maxY
      dialog.setContentSize(NSSize(width: 560, height: 563))
      let before = dialog.frame
      XCTAssertEqual(before.maxY, top, accuracy: 1, "\(name): grows downwards")

      becameKey(dialog)

      XCTAssertEqual(dialog.frame, before, "\(name): neither moved nor resized")
    }
  }

  func testADialogTheUserHasSeenStaysWhereItIsWhenItFirstBecomesKeyAfterItsOwnerMoved() throws {
    try forEachDialog { name, dialog, owner, _ in
      dialog.orderFront(nil)
      // AppKit posts this on a later turn, and not at all while the display sleeps.
      NotificationCenter.default.post(name: NSWindow.didChangeOcclusionStateNotification, object: dialog)
      let before = dialog.frame
      owner.setFrameOrigin(NSPoint(x: owner.frame.minX - 40, y: owner.frame.minY - 40))

      becameKey(dialog)

      XCTAssertEqual(dialog.frame, before, "\(name): neither moved nor resized")
    }
  }

  /// Runs `body` for each dialog window sized to its content, on each connected display: on screen, 560 × 279 at
  /// `bottom` above the bottom edge of `visible`, the display's visible frame.
  private func forEachContentSizedDialog(
    bottom: CGFloat, _ body: (_ name: String, _ dialog: NSWindow, _ visible: NSRect) -> Void
  ) throws {
    let names = ["Push", "Settings", "confirmation"]
    for screen in NSScreen.screens {
      let visible = screen.visibleFrame
      var ran: [String] = []
      try forEachDialog { name, dialog, _, _ in
        guard names.contains(name) else { return }
        ran.append(name)
        dialog.orderFront(nil)
        dialog.setFrameOrigin(NSPoint(x: visible.midX - 280, y: visible.minY + bottom))
        body("\(name) on \(screen.localizedName)", dialog, visible)
      }
      XCTAssertEqual(ran, names, "each dialog sized to its content ran on \(screen.localizedName)")
    }
  }

  func testADialogThatOpensAtItsMaximumSizeStillMovesUpWhenItGrows() throws {
    let visible = try primaryScreen().visibleFrame
    try forEachDialog { name, dialog, _, _ in
      guard ["Push", "Settings"].contains(name) else { return }
      // AppKit calls a resizable window at its maximum size zoomed, though no user zoomed it.
      dialog.contentMaxSize = NSSize(width: 620, height: 740)
      dialog.setContentSize(NSSize(width: 620, height: 740))
      XCTAssertTrue(dialog.isZoomed, "\(name): at its maximum, still hidden")
      dialog.orderFront(nil)
      dialog.contentMaxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
      dialog.setContentSize(NSSize(width: 620, height: 279))
      dialog.setFrameOrigin(NSPoint(x: visible.midX - 310, y: visible.minY + 20))

      dialog.setContentSize(NSSize(width: 620, height: 563))

      XCTAssertEqual(dialog.frame.height, 563, "\(name): at the height it asks for")
      XCTAssertTrue(visible.contains(dialog.frame), "\(name): \(dialog.frame) inside \(visible)")
    }
  }

  func testADialogThatGrowsPastTheBottomOfItsDisplayMovesUpAtTheHeightItAsksFor() throws {
    try forEachContentSizedDialog(bottom: 20) { name, dialog, visible in
      let before = dialog.frame
      dialog.setContentSize(NSSize(width: 560, height: 563))

      let grown = dialog.frame
      let frames = "\(name): \(before) grew to \(grown) in \(visible)"
      XCTAssertEqual(grown.size, NSSize(width: 560, height: 563), "the size it asks for; \(frames)")
      XCTAssertEqual(grown.minY, visible.minY, accuracy: 1, "no further up than it needs; \(frames)")
      XCTAssertTrue(visible.contains(grown), "inside the visible frame; \(frames)")

      dialog.setContentSize(NSSize(width: 560, height: 400))
      XCTAssertEqual(dialog.frame.maxY, grown.maxY, accuracy: 1, "\(name): shrinks at the top edge it has then")
      XCTAssertEqual(dialog.frame.height, 400, "\(name): shrinks to its content")
    }
  }

  func testADialogThatAsksForMoreThanItsDisplayHasIsAsHighAsTheVisibleFrameAndGoesOnFollowing() throws {
    try forEachContentSizedDialog(bottom: 20) { name, dialog, visible in
      let before = dialog.frame
      for _ in 1...2 {
        dialog.setContentSize(NSSize(width: 560, height: visible.height + 200))
        let limited = dialog.frame
        let frames = "\(name): \(before) grew to \(limited) in \(visible)"
        XCTAssertEqual(limited.height, visible.height, accuracy: 1, "as high as the visible frame; \(frames)")
        XCTAssertTrue(visible.contains(limited), "inside it; \(frames)")

        dialog.setContentSize(NSSize(width: 560, height: 400))
        XCTAssertEqual(dialog.frame.height, 400, "\(name): shrinks to its content again")
        XCTAssertEqual(dialog.frame.maxY, visible.maxY, accuracy: 1, "\(name): at the top edge it has")
      }
    }
  }

  func testADialogThatGrowsWithRoomBelowKeepsItsTopEdge() throws {
    try forEachContentSizedDialog(bottom: 350) { name, dialog, _ in
      let top = dialog.frame.maxY
      dialog.setContentSize(NSSize(width: 560, height: 563))
      XCTAssertEqual(dialog.frame.maxY, top, accuracy: 1, "\(name): grows downwards")
      XCTAssertEqual(dialog.frame.height, 563, "\(name): at the height it asks for")
    }
  }

  func testADialogTheUserResizedOrZoomedGrowsPastTheBottomWhereItIs() throws {
    try forEachContentSizedDialog(bottom: 20) { name, dialog, visible in
      guard dialog.styleMask.contains(.resizable) else { return }
      NotificationCenter.default.post(name: NSWindow.willStartLiveResizeNotification, object: dialog)
      let top = dialog.frame.maxY
      dialog.setContentSize(NSSize(width: 560, height: 563))
      XCTAssertEqual(dialog.frame.maxY, top, accuracy: 1, "\(name), resized: its top edge stays")
      XCTAssertLessThan(dialog.frame.minY, visible.minY, "\(name), resized: past the bottom")
    }
    try forEachContentSizedDialog(bottom: 20) { name, dialog, visible in
      guard dialog.styleMask.contains(.resizable) else { return }
      dialog.zoom(nil)
      XCTAssertTrue(dialog.isZoomed, "\(name): zoomed")
      // As high as the display now; made lower and moved down, it has room to grow past the bottom.
      dialog.setContentSize(NSSize(width: 560, height: 279))
      dialog.setFrameOrigin(NSPoint(x: visible.midX - 280, y: visible.minY + 20))
      let top = dialog.frame.maxY
      dialog.setContentSize(NSSize(width: 560, height: 563))
      XCTAssertEqual(dialog.frame.maxY, top, accuracy: 1, "\(name), zoomed: its top edge stays")
      XCTAssertLessThan(dialog.frame.minY, visible.minY, "\(name), zoomed: past the bottom")
    }
  }

  func testTheDisplayAWindowWasOnBeforeItGrewIsTheOneThatCounts() {
    let upper = (frame: NSRect(x: 0, y: 900, width: 1400, height: 900), visible: NSRect(x: 0, y: 960, width: 1400, height: 810))
    let lower = (frame: NSRect(x: 0, y: 0, width: 1400, height: 900), visible: NSRect(x: 0, y: 60, width: 1400, height: 810))
    let before = NSRect(x: 400, y: 980, width: 560, height: 200)
    // Most of it is on the lower display now.
    let grown = NSRect(x: 400, y: 440, width: 560, height: 740)

    XCTAssertEqual(
      WindowFrameStore.fitted(grown, from: before, displays: [lower, upper]),
      NSRect(x: 400, y: 960, width: 560, height: 740), "inside the upper display")
    XCTAssertEqual(
      WindowFrameStore.fitted(grown, from: before.offsetBy(dx: 5000, dy: 0), displays: [lower, upper]), grown,
      "a window on no display has no visible frame to stay in")
  }

  func testADialogMovedBeyondTheEdgeStaysThereWhileItDoesNotGrow() throws {
    try forEachContentSizedDialog(bottom: -60) { name, dialog, _ in
      let top = dialog.frame.maxY
      dialog.setContentSize(NSSize(width: 600, height: 279))
      XCTAssertEqual(dialog.frame.maxY, top, accuracy: 1, "\(name): wider")
      dialog.setContentSize(NSSize(width: 600, height: 260))
      XCTAssertEqual(dialog.frame.maxY, top, accuracy: 1, "\(name): lower")
      XCTAssertEqual(dialog.frame.height, 260, "\(name): at its content's height")
    }
  }

  func testADialogThatBecomesKeyAsItComesOnScreenIsCentredOverItsOwner() throws {
    try forEachDialog { name, dialog, owner, _ in
      // The owner moves between the dialog's first frame and the moment it shows; hidden, the dialog was not seen yet.
      NotificationCenter.default.post(name: NSWindow.didChangeOcclusionStateNotification, object: dialog)
      owner.setFrameOrigin(NSPoint(x: owner.frame.minX - 40, y: owner.frame.minY - 40))

      // The engine's two calls; AppKit makes the window key inside the second one.
      dialog.setIsVisible(true)
      dialog.makeKeyAndOrderFront(nil)
      becameKey(dialog)

      assertCentred(dialog, over: owner, "\(name): centred over its owner")
      XCTAssertEqual(dialog.frame.size, NSSize(width: 560, height: 279), "\(name): at its own size")
    }
  }

  func testFollowMovesADialogOnAnotherDisplayOverTheProjectWindowOnly() throws {
    let projectKey = "xctest-story-11-33-follow-project"
    let key = "xctest-story-11-33-follow"
    defer { [projectKey, key].forEach(frames.removeObject(forKey:)) }
    frames.removeObject(forKey: key)
    let messenger = FakeMessenger()
    let store = WindowFrameStore(messenger: messenger)
    let project = try visibleProjectWindow(messenger, key: projectKey)
    let visible = try primaryScreen().visibleFrame
    let dialog = plainWindow()
    dialog.setContentSize(NSSize(width: 700, height: 500))
    XCTAssertNil(restore(messenger, dialog, key: key, chrome: "secondary", frame: "full"))

    // On no screen counts as another display. Kept hidden: the window server keeps part of a shown window on a screen.
    dialog.setFrameOrigin(NSPoint(x: -100000, y: -100000))
    XCTAssertNil(dialog.screen)
    XCTAssertEqual(follow(messenger, dialog), true, "answers that it moved")
    assertCentred(dialog, over: project, "moved over the project window")

    let corner = NSPoint(x: visible.minX + 10, y: visible.minY + 10)
    dialog.setFrameOrigin(corner)
    XCTAssertEqual(follow(messenger, dialog), false, "answers that it stayed")
    XCTAssertEqual(dialog.frame.origin, corner, "on the project window's display it stays")

    // A window the store does not hold (one closed meanwhile) is skipped, never dereferenced.
    let other = plainWindow()
    let away = NSPoint(x: -100000, y: -100000)
    other.setFrameOrigin(away)
    XCTAssertEqual(follow(messenger, other), false, "a closed window did not move")
    XCTAssertEqual(other.frame.origin, away)

    // Without a visible project window the dialog stays where it is.
    project.orderOut(nil)
    dialog.setFrameOrigin(away)
    XCTAssertEqual(follow(messenger, dialog), false, "nor did this one")
    XCTAssertEqual(dialog.frame.origin, away, "no visible project window to follow")

    XCTAssertEqual((call(messenger, "follow", [:]) as? FlutterError)?.code, "bad-args")
    XCTAssertEqual((call(messenger, "follow", ["window": "1"]) as? FlutterError)?.code, "bad-args")
    withExtendedLifetime(store) {
      dialog.close()
      project.close()
    }
    other.close()
  }

  /// Runs `body` for each dialog window sized to its content: called again from no screen, which counts as another
  /// display, after it was on screen and then took `height`, resized by the user before that or not. `visible` is the
  /// visible frame of the project window's display.
  private func forEachFollowedDialog(
    height: (_ visible: NSRect) -> CGFloat, userSized: Bool = false,
    _ body: (_ name: String, _ dialog: NSWindow, _ owner: NSWindow, _ visible: NSRect) -> Void
  ) throws {
    let visible = try primaryScreen().visibleFrame
    let names = ["Push", "Settings", "confirmation"]
    var ran: [String] = []
    try forEachDialog { name, dialog, owner, messenger in
      guard names.contains(name) else { return }
      ran.append(name)
      dialog.orderFront(nil)
      // AppKit posts this on a later turn, and not at all while the display sleeps.
      NotificationCenter.default.post(name: NSWindow.didChangeOcclusionStateNotification, object: dialog)
      if userSized {
        NotificationCenter.default.post(name: NSWindow.willStartLiveResizeNotification, object: dialog)
      }
      // Hidden again: the window server keeps part of a shown window on a screen.
      dialog.orderOut(nil)
      dialog.setFrameOrigin(NSPoint(x: -100000, y: -100000))
      dialog.setContentSize(NSSize(width: 560, height: height(visible)))
      XCTAssertNil(dialog.screen, "\(name): on no screen")
      XCTAssertEqual(dialog.frame.height, height(visible), "\(name): at its height there")

      XCTAssertEqual(follow(messenger, dialog), true, "\(name): moved")

      body(name, dialog, owner, visible)
    }
    XCTAssertEqual(ran, names, "each dialog sized to its content ran")
  }

  func testFollowLimitsADialogTooHighForTheProjectWindowsDisplayWhichThenGoesOnFollowingItsContent() throws {
    try forEachFollowedDialog(height: { $0.height + 200 }) { name, dialog, _, visible in
      XCTAssertEqual(dialog.frame.height, visible.height, accuracy: 1, "\(name): as high as the visible frame")
      XCTAssertTrue(visible.contains(dialog.frame), "\(name): \(dialog.frame) inside \(visible)")

      dialog.setContentSize(NSSize(width: 560, height: 400))
      XCTAssertEqual(dialog.frame.height, 400, "\(name): shrinks to its content")
      XCTAssertEqual(dialog.frame.maxY, visible.maxY, accuracy: 1, "\(name): at the top edge it has on that display")
    }
  }

  func testFollowLimitsADialogTheUserResizedToo() throws {
    try forEachFollowedDialog(height: { $0.height + 200 }, userSized: true) { name, dialog, _, visible in
      XCTAssertEqual(dialog.frame.height, visible.height, accuracy: 1, "\(name): as high as the visible frame")
      XCTAssertTrue(visible.contains(dialog.frame), "\(name): \(dialog.frame) inside \(visible)")

      // After a press on the window's edge Dart still follows and asks once more. The store leaves such a window alone
      // then, AppKit limits the resizable ones.
      guard dialog.styleMask.contains(.resizable) else { return }
      dialog.orderFront(nil)
      let limited = dialog.frame
      dialog.setContentSize(NSSize(width: 560, height: visible.height + 200))
      XCTAssertEqual(dialog.frame, limited, "\(name): asking again changes nothing there")
    }
  }

  func testFollowKeepsTheSizeOfADialogThatFits() throws {
    try forEachFollowedDialog(height: { _ in 400 }) { name, dialog, owner, _ in
      XCTAssertEqual(dialog.frame.size, NSSize(width: 560, height: 400), "\(name): at its own size")
      assertCentred(dialog, over: owner, "\(name): centred")
    }
  }

  /// On connected displays of different heights only; without them the tests above check the limit on one display.
  func testFollowBetweenTwoDisplaysLimitsAShownDialogAndLeavesRoomForItsFullHeightOnTheHigherOne() throws {
    let heights = NSScreen.screens.map(\.visibleFrame.height)
    try XCTSkipUnless(
      (heights.min() ?? 0) + 100 < (heights.max() ?? 0), "needs two displays that differ in height by over 100 points")
    for high in NSScreen.screens {
      for low in NSScreen.screens where low.visibleFrame.height + 100 < high.visibleFrame.height {
        for edgeClicked in [false, true] {
          try forEachDialog { kind, dialog, project, messenger in
            guard ["Push", "Settings"].contains(kind) else { return }
            let name = "\(kind), \(high.localizedName) to \(low.localizedName), edge clicked: \(edgeClicked)"
            let (upper, lower) = (high.visibleFrame, low.visibleFrame)
            let asked = NSSize(width: 560, height: lower.height + 60)
            dialog.orderFront(nil)
            dialog.setFrameOrigin(NSPoint(x: upper.midX - 280, y: upper.maxY - 279))
            dialog.setContentSize(asked)
            XCTAssertEqual(dialog.frame.size, asked, "\(name): fits the higher display")
            if edgeClicked {
              // The store reads a press on the window's edge as a resize, Dart only a change of size.
              NotificationCenter.default.post(name: NSWindow.willStartLiveResizeNotification, object: dialog)
            }

            project.setFrameOrigin(NSPoint(x: lower.midX - 500, y: lower.midY - 350))
            XCTAssertEqual(follow(messenger, dialog), true, "\(name): moved to the lower display")
            let limited = dialog.frame
            XCTAssertEqual(limited.height, lower.height, accuracy: 1, "\(name): as high as the visible frame")
            XCTAssertTrue(lower.contains(limited), "\(name): \(limited) inside \(lower)")

            // After a move Dart asks a limited window for the height of its content once more.
            dialog.setContentSize(asked)
            XCTAssertEqual(dialog.frame, limited, "\(name): asking again changes nothing there")

            // Partly below the screen, as the user may drag it.
            dialog.setFrameOrigin(NSPoint(x: limited.minX, y: limited.minY - 100))
            let dragged = dialog.frame
            XCTAssertEqual(follow(messenger, dialog), false, "\(name): on the project window's display already")
            XCTAssertEqual(dialog.frame, dragged, "\(name): it stays where the user dragged it")

            project.setFrameOrigin(NSPoint(x: upper.midX - 500, y: upper.midY - 350))
            XCTAssertEqual(follow(messenger, dialog), true, "\(name): moved back to the higher display")
            dialog.setContentSize(asked)
            XCTAssertEqual(dialog.frame.size, asked, "\(name): its full height back on the higher display")
            XCTAssertTrue(upper.contains(dialog.frame), "\(name): \(dialog.frame) inside \(upper)")
          }
        }
      }
    }
  }

  func testAConfirmationTooHighForItsDisplayKeepsItsHeightWhileItIsPlacedTheFirstTime() throws {
    let visible = try primaryScreen().visibleFrame
    try forEachDialog { name, dialog, _, _ in
      // AppKit itself limits the height of the resizable dialogs.
      guard name == "confirmation" else { return }
      dialog.setContentSize(NSSize(width: 560, height: visible.height + 200))
      XCTAssertEqual(dialog.frame.height, visible.height + 200, "a resize inside the first frame crashes the engine")
      XCTAssertEqual(dialog.frame.maxY, visible.maxY, accuracy: 1, "its title bar first")
    }
  }

  // MARK: - A confirmation's window

  func testTheLevelRuleFloatsAndRaisesOnlyWhileZanshinIsActive() {
    let levels = [WindowLevelMode.normal, .floating, .modal].map {
      [WindowFrameStore.level(for: $0, active: true), WindowFrameStore.level(for: $0, active: false)]
    }
    XCTAssertEqual(levels, [[.normal, .normal], [.floating, .normal], [.modalPanel, .normal]])
  }

  /// A confirmation's window over `owner`, restored by the store behind `messenger` and shown.
  private func modalWindow(_ messenger: FakeMessenger, key: String, over owner: NSWindow) -> KeyRecordingWindow {
    let window = KeyRecordingWindow(
      contentRect: NSRect(x: 100, y: 100, width: 420, height: 200),
      styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    XCTAssertNil(
      restore(messenger, window, key: key, chrome: "alert", frame: "position", level: "modal", over: handle(of: owner)))
    window.makeKeyAndOrderFront(nil)
    // Once another test made the test host active, AppKit posts the key change, and the store answers it next turn.
    turn()
    return window
  }

  private func mouseDown(on window: NSWindow, _ type: NSEvent.EventType = .leftMouseDown) throws -> NSEvent {
    try XCTUnwrap(
      NSEvent.mouseEvent(
        with: type, location: NSPoint(x: 20, y: 20), modifierFlags: [], timestamp: 0,
        windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
  }

  func testAMouseDownOnAnotherWindowWhileAConfirmationIsOpenIsDroppedAndBringsTheConfirmationBack() throws {
    let projectKey = "xctest-confirm-project"
    let key = "xctest-confirm-1"
    defer { [projectKey, key].forEach(frames.removeObject(forKey:)) }
    let messenger = FakeMessenger()
    let store = WindowFrameStore(messenger: messenger)
    let project = try visibleProjectWindow(messenger, key: projectKey)
    let confirm = modalWindow(messenger, key: key, over: project)
    project.makeKeyAndOrderFront(nil)
    confirm.madeKey = 0

    XCTAssertNil(store.admit(try mouseDown(on: project)), "dropped")
    // The test host is not the active app, so `isKeyWindow` stays false: the request to become key is what counts.
    XCTAssertEqual(confirm.madeKey, 1, "the confirmation asked to be key again")
    XCTAssertTrue(NSApp.orderedWindows.first === confirm, "and in front")
    XCTAssertNotNil(store.admit(try mouseDown(on: confirm)), "a click on the confirmation passes")
    XCTAssertNotNil(
      store.admit(try mouseDown(on: project, .leftMouseUp)), "a mouse up on another window passes: its press ends")
    XCTAssertNil(store.admit(try mouseDown(on: project, .leftMouseDragged)), "a drag on it is dropped")

    confirm.close()
    XCTAssertNotNil(store.admit(try mouseDown(on: project)), "nothing is dropped once it closed")
    withExtendedLifetime(store) { project.close() }
  }

  // The test host never runs a local event monitor on a posted or sent event, so the monitor's presence and its
  // event types are what a test can check; `admit` is its rule.
  func testWhileAConfirmationIsOpenTheModalMonitorIsInstalledForTheMouseScrollingAndGestures() throws {
    let projectKey = "xctest-confirm-monitor-project"
    let key = "xctest-confirm-monitor-1"
    defer { [projectKey, key].forEach(frames.removeObject(forKey:)) }
    let messenger = FakeMessenger()
    let store = WindowFrameStore(messenger: messenger)
    let project = try visibleProjectWindow(messenger, key: projectKey)
    XCTAssertFalse(store.monitorsEvents, "no confirmation, no monitor")
    let confirm = modalWindow(messenger, key: key, over: project)

    XCTAssertTrue(store.monitorsEvents, "installed with the confirmation")
    let types: [NSEvent.EventTypeMask] = [
      .leftMouseDown, .leftMouseDragged, .rightMouseDown, .rightMouseDragged, .otherMouseDown, .otherMouseDragged,
      .scrollWheel, .magnify, .rotate, .smartMagnify, .swipe,
    ]
    XCTAssertEqual(
      types.filter { !WindowFrameStore.modalEvents.contains($0) }, [],
      "the mouse, scrolling and the trackpad's gestures, which zoom and pan Flutter's views")

    confirm.close()
    XCTAssertFalse(store.monitorsEvents, "removed once the confirmation closed")
    withExtendedLifetime(store) { project.close() }
  }

  func testWhileAConfirmationIsOpenTheOtherWindowsCannotBeMoved() throws {
    let projectKey = "xctest-confirm-move-project"
    let keys = ["xctest-confirm-move-1", "xctest-confirm-move-2", "xctest-confirm-move-later"]
    defer { ([projectKey] + keys).forEach(frames.removeObject(forKey:)) }
    let messenger = FakeMessenger()
    let store = WindowFrameStore(messenger: messenger)
    let project = try visibleProjectWindow(messenger, key: projectKey)
    let fixed = NSWindow(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: false)
    fixed.isReleasedWhenClosed = false
    fixed.isMovable = false
    fixed.orderFront(nil)
    let older = modalWindow(messenger, key: keys[0], over: project)

    // The window server drags a title bar without the app seeing the events, so the monitor cannot drop that drag.
    XCTAssertFalse(project.isMovable, "the project window stays put")
    XCTAssertTrue(older.isMovable, "the confirmation moves")
    let newer = modalWindow(messenger, key: keys[1], over: project)
    XCTAssertEqual([older.isMovable, newer.isMovable], [false, true], "only the newest confirmation moves")
    let later = plainWindow()
    XCTAssertNil(restore(messenger, later, key: keys[2], chrome: "secondary", frame: "position"))
    XCTAssertFalse(later.isMovable, "a window opened while a confirmation is open stays put too")

    newer.close()
    XCTAssertEqual([project.isMovable, older.isMovable], [false, true])
    older.close()
    XCTAssertEqual([project.isMovable, later.isMovable], [true, true], "movable again once no confirmation is open")
    XCTAssertFalse(fixed.isMovable, "a window that was not movable stays so")
    withExtendedLifetime(store) {
      later.close()
      fixed.close()
      project.close()
    }
  }

  func testLosingFocusKeepsTheWindowsOrderAmongThemselves() throws {
    let keys = ["xctest-resign-project", "xctest-resign-push", "xctest-resign-confirm"]
    defer { keys.forEach(frames.removeObject(forKey:)) }
    // A lowered window lands on top of the normal-level windows, and the store lowers its windows in no fixed order:
    // several rounds, so a store that only lowers them puts Push above the confirmation in at least one.
    for round in 1...8 {
      let messenger = FakeMessenger()
      let store = WindowFrameStore(messenger: messenger)
      let project = try visibleProjectWindow(messenger, key: keys[0])
      let push = plainWindow()
      XCTAssertNil(restore(messenger, push, key: keys[1], chrome: "secondary", frame: "position", level: "floating"))
      push.orderFront(nil)
      let confirm = modalWindow(messenger, key: keys[2], over: project)
      // The levels while Zanshin is active; the test host normally is not.
      push.level = .floating
      confirm.level = .modalPanel
      let ours = { NSApp.orderedWindows.filter { [project, push, confirm].contains($0) } }
      XCTAssertEqual(ours(), [confirm, push, project], "round \(round)")

      NotificationCenter.default.post(name: NSApplication.didResignActiveNotification, object: NSApp)

      XCTAssertEqual([project, push, confirm].map(\.level), [.normal, .normal, .normal], "round \(round)")
      XCTAssertEqual(
        ours(), [confirm, push, project], "round \(round): the confirmation above Push above the project window")

      store.activationChanged(active: true)
      XCTAssertEqual([project, push, confirm].map(\.level), [.normal, .floating, .modalPanel], "round \(round)")
      XCTAssertEqual(ours(), [confirm, push, project], "round \(round): active again, the levels keep the same order")
      withExtendedLifetime(store) {
        confirm.close()
        push.close()
        project.close()
      }
    }
  }

  func testTheAlertChromeHidesTheTitleBarButtons() {
    let key = "xctest-alert-buttons"
    defer { frames.removeObject(forKey: key) }
    let messenger = FakeMessenger()
    let store = WindowFrameStore(messenger: messenger)
    let window = NSWindow(
      contentRect: NSRect(x: 100, y: 100, width: 420, height: 200),
      styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    XCTAssertNil(restore(messenger, window, key: key, chrome: "alert", frame: "position"))
    settle(window)
    XCTAssertFalse(buttons(window).isEmpty)
    XCTAssertTrue(buttons(window).allSatisfy(\.isHidden), "no title-bar buttons")
    XCTAssertTrue(window.isExcludedFromWindowsMenu, "not listed in the Window menu")

    window.styleMask.insert(.resizable)
    settle(window)
    XCTAssertTrue(buttons(window).allSatisfy(\.isHidden), "still none after a style change")
    withExtendedLifetime(store) { window.close() }
  }

  func testOfTwoConfirmationsOnlyTheNewerTakesClicks() throws {
    let projectKey = "xctest-confirm-two-project"
    let keys = ["xctest-confirm-two-1", "xctest-confirm-two-2"]
    defer { ([projectKey] + keys).forEach(frames.removeObject(forKey:)) }
    let messenger = FakeMessenger()
    let store = WindowFrameStore(messenger: messenger)
    let project = try visibleProjectWindow(messenger, key: projectKey)
    let older = modalWindow(messenger, key: keys[0], over: project)
    let newer = modalWindow(messenger, key: keys[1], over: project)

    XCTAssertNil(store.admit(try mouseDown(on: older)), "the older one takes no click")
    XCTAssertNotNil(store.admit(try mouseDown(on: newer)))

    newer.close()
    XCTAssertNotNil(store.admit(try mouseDown(on: older)), "the older one takes clicks once the newer closed")
    XCTAssertNil(store.admit(try mouseDown(on: project)))
    withExtendedLifetime(store) {
      older.close()
      project.close()
    }
  }

  /// A project window, Settings in front of it and a confirmation over Settings, restored by the store behind
  /// `messenger` under `keys` (project, Settings, confirmation).
  private func confirmationOverSettings(_ messenger: FakeMessenger, keys: [String]) throws -> (
    project: NSWindow, settings: NSWindow, confirm: KeyRecordingWindow
  ) {
    let project = try visibleProjectWindow(messenger, key: keys[0])
    let settings = plainWindow()
    settings.setContentSize(NSSize(width: 600, height: 500))
    XCTAssertNil(restore(messenger, settings, key: keys[1], chrome: "secondary", frame: "full"))
    settings.orderFront(nil)
    return (project, settings, modalWindow(messenger, key: keys[2], over: settings))
  }

  /// `windows` in the order they lie on screen, front first.
  private func order(of windows: [NSWindow]) -> [NSWindow] {
    NSApp.orderedWindows.filter { windows.contains($0) }
  }

  /// What AppKit posts when ⌘`, the Window menu, the Dock menu or Mission Control makes `window` key; while the test
  /// host is not the active app, AppKit posts nothing itself. The store answers on the next turn of the main run loop.
  private func becameKey(_ window: NSWindow) {
    NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: window)
    turn()
  }

  /// Runs the main run loop for 50 ms, so what was queued for its next turn has run.
  private func turn() {
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
  }

  func testAMouseDownOnAnotherWindowWhileAConfirmationIsOpenPutsTheWindowItBelongsToBackInFront() throws {
    let keys = ["xctest-restack-click-project", "xctest-restack-click-settings", "xctest-restack-click-confirm"]
    defer { keys.forEach(frames.removeObject(forKey:)) }
    let messenger = FakeMessenger()
    let store = WindowFrameStore(messenger: messenger)
    let (project, settings, confirm) = try confirmationOverSettings(messenger, keys: keys)
    // The window server may order the clicked window front before the app sees the click.
    project.orderFront(nil)
    confirm.madeKey = 0

    XCTAssertNil(store.admit(try mouseDown(on: project)), "dropped")

    XCTAssertEqual(order(of: [project, settings, confirm]), [confirm, settings, project], "Settings back in front")
    XCTAssertEqual(confirm.madeKey, 1, "the confirmation asked to be key again")

    confirm.close()
    project.orderFront(nil)
    XCTAssertNotNil(store.admit(try mouseDown(on: project)), "passes once the confirmation closed")
    XCTAssertEqual(order(of: [project, settings]), [project, settings], "and the order stays as it is")
    withExtendedLifetime(store) {
      settings.close()
      project.close()
    }
  }

  func testAnotherWindowBecomingKeyWhileAConfirmationIsOpenPutsTheWindowsBack() throws {
    let keys = ["xctest-restack-key-project", "xctest-restack-key-settings", "xctest-restack-key-confirm"]
    defer { keys.forEach(frames.removeObject(forKey:)) }
    let messenger = FakeMessenger()
    let store = WindowFrameStore(messenger: messenger)
    let (project, settings, confirm) = try confirmationOverSettings(messenger, keys: keys)
    project.makeKeyAndOrderFront(nil)
    turn()
    confirm.madeKey = 0

    becameKey(project)

    XCTAssertEqual(order(of: [project, settings, confirm]), [confirm, settings, project], "Settings back in front")
    XCTAssertEqual(confirm.madeKey, 1, "the confirmation asked to be key again")

    becameKey(settings)
    XCTAssertEqual(confirm.madeKey, 2, "the window the confirmation belongs to takes no keys either")
    project.orderFront(nil)
    becameKey(confirm)
    XCTAssertEqual(
      order(of: [project, settings, confirm]), [confirm, settings, project],
      "the confirmation becoming key brings the window it belongs to in front behind it")

    confirm.close()
    project.makeKeyAndOrderFront(nil)
    becameKey(project)
    XCTAssertEqual(order(of: [project, settings]), [project, settings], "left alone once the confirmation closed")
    withExtendedLifetime(store) {
      settings.close()
      project.close()
    }
  }

  func testAConfirmationOpenedOverAWindowBehindAnotherBringsThatWindowInFrontWhenItBecomesKey() throws {
    let keys = ["xctest-restack-new-project", "xctest-restack-new-settings", "xctest-restack-new-confirm"]
    defer { keys.forEach(frames.removeObject(forKey:)) }
    let messenger = FakeMessenger()
    let store = WindowFrameStore(messenger: messenger)
    let project = try visibleProjectWindow(messenger, key: keys[0])
    let settings = plainWindow()
    XCTAssertNil(restore(messenger, settings, key: keys[1], chrome: "secondary", frame: "full"))
    settings.orderFront(nil)
    // Like the leave sheet on quit: asked over the project window while Settings still lies in front of it.
    let confirm = modalWindow(messenger, key: keys[2], over: project)

    becameKey(confirm)

    XCTAssertEqual(order(of: [project, settings, confirm]), [confirm, project, settings])
    withExtendedLifetime(store) {
      confirm.close()
      settings.close()
      project.close()
    }
  }

  func testAConfirmationNotShownYetIsNotShownByAKeyChange() throws {
    let keys = ["xctest-restack-hidden-project", "xctest-restack-hidden-settings", "xctest-restack-hidden-confirm"]
    defer { keys.forEach(frames.removeObject(forKey:)) }
    let messenger = FakeMessenger()
    let store = WindowFrameStore(messenger: messenger)
    let project = try visibleProjectWindow(messenger, key: keys[0])
    let settings = plainWindow()
    XCTAssertNil(restore(messenger, settings, key: keys[1], chrome: "secondary", frame: "full"))
    settings.orderFront(nil)
    // Held by the store from its restore on, but hidden until its first frame.
    let confirm = KeyRecordingWindow(
      contentRect: NSRect(x: 100, y: 100, width: 420, height: 200),
      styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
    confirm.isReleasedWhenClosed = false
    XCTAssertNil(
      restore(
        messenger, confirm, key: keys[2], chrome: "alert", frame: "position", level: "modal", over: handle(of: settings)))

    becameKey(project)
    XCTAssertNil(store.admit(try mouseDown(on: project)), "the click is still dropped")

    XCTAssertFalse(confirm.isVisible, "no empty confirmation window shows")
    XCTAssertEqual(confirm.madeKey, 0)
    withExtendedLifetime(store) {
      confirm.close()
      settings.close()
      project.close()
    }
  }

  func testOfTwoConfirmationsTheChainComesBackNewestFirst() throws {
    let keys = [
      "xctest-restack-chain-project", "xctest-restack-chain-settings", "xctest-restack-chain-older",
      "xctest-restack-chain-newer",
    ]
    defer { keys.forEach(frames.removeObject(forKey:)) }
    let messenger = FakeMessenger()
    let store = WindowFrameStore(messenger: messenger)
    let (project, settings, older) = try confirmationOverSettings(messenger, keys: keys)
    let newer = modalWindow(messenger, key: keys[3], over: older)
    project.makeKeyAndOrderFront(nil)
    turn()
    older.madeKey = 0
    newer.madeKey = 0

    becameKey(project)

    XCTAssertEqual(order(of: [project, settings, older, newer]), [newer, older, settings, project])
    XCTAssertEqual([newer.madeKey, older.madeKey], [1, 0], "only the newest is made key")
    withExtendedLifetime(store) {
      newer.close()
      older.close()
      settings.close()
      project.close()
    }
  }

  func testAWindowTheStoreDoesNotHoldBecomingKeyIsLeftAlone() throws {
    let keys = ["xctest-restack-foreign-project", "xctest-restack-foreign-settings", "xctest-restack-foreign-confirm"]
    defer { keys.forEach(frames.removeObject(forKey:)) }
    let messenger = FakeMessenger()
    let store = WindowFrameStore(messenger: messenger)
    let (project, settings, confirm) = try confirmationOverSettings(messenger, keys: keys)
    // Like the About panel, which the store never restores.
    let about = plainWindow()
    about.makeKeyAndOrderFront(nil)
    confirm.madeKey = 0

    becameKey(about)

    XCTAssertEqual(order(of: [about, settings, project]), [about, settings, project], "nothing reordered")
    XCTAssertEqual(confirm.madeKey, 0, "nothing made key")
    withExtendedLifetime(store) {
      about.close()
      confirm.close()
      settings.close()
      project.close()
    }
  }

  func testAfterAnotherWindowBecameKeyWhileAConfirmationIsOpenTheKeysReachTheConfirmation() throws {
    let keys = ["xctest-restack-focus-project", "xctest-restack-focus-settings", "xctest-restack-focus-confirm"]
    defer { keys.forEach(frames.removeObject(forKey:)) }
    let messenger = FakeMessenger()
    let store = WindowFrameStore(messenger: messenger)
    let (project, settings, confirm) = try confirmationOverSettings(messenger, keys: keys)
    // As in the app, the engine's window owners start observing their windows after the store did.
    let focus = ViewFocus()
    [project, settings, confirm].forEach { $0.delegate = focus }
    let keyChanges = KeyChanges()
    confirm.onMakeKey = keyChanges.makeKey
    keyChanges.makeKey(confirm)
    turn()
    XCTAssertIdentical(focus.focused, confirm)

    // A click on the project window, or ⌘`.
    keyChanges.makeKey(project)
    turn()
    XCTAssertIdentical(focus.focused, confirm, "an Esc or a Tab reaches the confirmation, not the project window")
    keyChanges.makeKey(settings)
    turn()
    XCTAssertIdentical(focus.focused, confirm, "nor Settings")

    confirm.close()
    keyChanges.makeKey(settings)
    turn()
    XCTAssertIdentical(focus.focused, settings, "once it closed, the keys reach the window it belonged to")
    withExtendedLifetime((store, focus)) {
      settings.close()
      project.close()
    }
  }

  /// A window restored by the store behind `messenger` with `chrome`, whose key state `keyChanges` keeps as AppKit
  /// would; not shown yet.
  private func keyedWindow(
    _ messenger: FakeMessenger, key: String, chrome: String, level: String = "normal", _ keyChanges: KeyChanges
  ) -> KeyRecordingWindow {
    let window = KeyRecordingWindow(
      contentRect: NSRect(x: 100, y: 100, width: 700, height: 500), styleMask: [.titled, .closable, .resizable],
      backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    XCTAssertNil(restore(messenger, window, key: key, chrome: chrome, frame: "full", level: level))
    window.isKey = keyChanges.isKey
    window.onMakeKey = keyChanges.makeKey
    return window
  }

  /// `windows` in the window server's order, front first; unlike `order(of:)` with panels.
  private func screenOrder(of windows: [NSWindow]) -> [NSWindow] {
    (NSWindow.windowNumbers(options: []) ?? []).compactMap { NSApp.window(withWindowNumber: $0.intValue) }
      .filter { windows.contains($0) }
  }

  func testClosingTheKeyWindowMakesTheFrontmostRemainingWindowKey() throws {
    let keys = ["xctest-close-key-project", "xctest-close-key-settings", "xctest-close-key-projects"]
    defer { keys.forEach(frames.removeObject(forKey:)) }
    let messenger = FakeMessenger()
    let store = WindowFrameStore(messenger: messenger)
    let keyChanges = KeyChanges()
    let project = keyedWindow(messenger, key: keys[0], chrome: "main", keyChanges)
    let settings = keyedWindow(messenger, key: keys[1], chrome: "secondary", keyChanges)
    let projects = keyedWindow(messenger, key: keys[2], chrome: "secondary", keyChanges)
    // As in the app, the engine's window owners start observing their windows after the store did.
    let focus = ViewFocus()
    [project, settings, projects].forEach { $0.delegate = focus }
    // After ⌘` cycling: Settings over the project window, Projects hidden behind them and key last before Settings.
    projects.makeKeyAndOrderFront(nil)
    project.orderFront(nil)
    settings.makeKeyAndOrderFront(nil)
    turn()
    XCTAssertEqual(order(of: [project, settings, projects]), [settings, project, projects])

    keyChanges.close(settings)
    XCTAssertIdentical(keyChanges.key, projects, "AppKit made the hidden window key")
    turn()

    XCTAssertIdentical(keyChanges.key, project, "the frontmost remaining window is key")
    XCTAssertEqual(project.madeKey, 1, "made key and main, so the Window menu checks it")
    XCTAssertIdentical(focus.focused, project, "typed keys and ⌘W reach the project window, not the hidden Projects")
    XCTAssertEqual(order(of: [project, projects]), [project, projects], "nothing reordered")
    withExtendedLifetime((store, focus)) {
      project.close()
      projects.close()
    }
  }

  func testClosingTheKeyWindowLeavesAFloatingWindowInFrontUnkeyed() throws {
    let keys = ["xctest-close-floating-project", "xctest-close-floating-settings", "xctest-close-floating-push"]
    defer { keys.forEach(frames.removeObject(forKey:)) }
    let messenger = FakeMessenger()
    let store = WindowFrameStore(messenger: messenger)
    let keyChanges = KeyChanges()
    let project = keyedWindow(messenger, key: keys[0], chrome: "main", keyChanges)
    let settings = keyedWindow(messenger, key: keys[1], chrome: "secondary", keyChanges)
    let push = keyedWindow(messenger, key: keys[2], chrome: "secondary", level: "floating", keyChanges)
    // Push floats while Zanshin is active; the test host normally is not.
    push.level = .floating
    project.makeKeyAndOrderFront(nil)
    push.orderFront(nil)
    settings.makeKeyAndOrderFront(nil)
    turn()
    XCTAssertEqual(order(of: [project, settings, push]), [push, settings, project])

    keyChanges.close(settings)
    turn()

    XCTAssertIdentical(keyChanges.key, project, "the frontmost normal window stays key")
    XCTAssertEqual(push.madeKey, 0, "Push, floating in front, is not made key")
    XCTAssertEqual(project.madeKey, 1, "the window AppKit made key is not made key again")
    withExtendedLifetime(store) {
      push.close()
      project.close()
    }
  }

  func testClosingTheKeyWindowMakesTheFrontmostNormalWindowKeyUnderAFloatingWindow() throws {
    let keys = [
      "xctest-close-under-floating-project", "xctest-close-under-floating-settings",
      "xctest-close-under-floating-projects", "xctest-close-under-floating-push",
    ]
    defer { keys.forEach(frames.removeObject(forKey:)) }
    let messenger = FakeMessenger()
    let store = WindowFrameStore(messenger: messenger)
    let keyChanges = KeyChanges()
    let project = keyedWindow(messenger, key: keys[0], chrome: "main", keyChanges)
    let settings = keyedWindow(messenger, key: keys[1], chrome: "secondary", keyChanges)
    let projects = keyedWindow(messenger, key: keys[2], chrome: "secondary", keyChanges)
    let push = keyedWindow(messenger, key: keys[3], chrome: "secondary", level: "floating", keyChanges)
    // Push floats while Zanshin is active; the test host normally is not.
    push.level = .floating
    projects.makeKeyAndOrderFront(nil)
    project.orderFront(nil)
    push.orderFront(nil)
    settings.makeKeyAndOrderFront(nil)
    turn()
    XCTAssertEqual(order(of: [project, settings, projects, push]), [push, settings, project, projects])

    keyChanges.close(settings)
    XCTAssertIdentical(keyChanges.key, projects, "AppKit made the hidden window key")
    turn()

    XCTAssertIdentical(keyChanges.key, project, "the frontmost normal window is key")
    XCTAssertEqual(push.madeKey, 0, "Push, floating in front, is not made key")
    withExtendedLifetime(store) {
      push.close()
      project.close()
      projects.close()
    }
  }

  func testClosingTheKeyWindowLeavesAPanelTheStoreDoesNotHoldInFront() throws {
    let keys = ["xctest-close-foreign-project", "xctest-close-foreign-settings", "xctest-close-foreign-projects"]
    defer { keys.forEach(frames.removeObject(forKey:)) }
    let messenger = FakeMessenger()
    let store = WindowFrameStore(messenger: messenger)
    let keyChanges = KeyChanges()
    let project = keyedWindow(messenger, key: keys[0], chrome: "main", keyChanges)
    let settings = keyedWindow(messenger, key: keys[1], chrome: "secondary", keyChanges)
    let projects = keyedWindow(messenger, key: keys[2], chrome: "secondary", keyChanges)
    // Like the About panel, which the store never restores.
    let about = NSPanel(
      contentRect: NSRect(x: 100, y: 100, width: 300, height: 200), styleMask: [.titled, .closable],
      backing: .buffered, defer: false)
    about.isReleasedWhenClosed = false
    about.hidesOnDeactivate = false
    projects.makeKeyAndOrderFront(nil)
    project.orderFront(nil)
    settings.makeKeyAndOrderFront(nil)
    about.orderFront(nil)
    turn()
    XCTAssertEqual(screenOrder(of: [about, settings, project]), [about, settings, project])

    keyChanges.close(settings)
    // When macOS made the test host the active app, AppKit itself raised the project window over the panel inside
    // `close`. The store must find the panel in front either way.
    about.orderFront(nil)
    turn()

    XCTAssertEqual(project.madeKey, 0, "nothing is made key while a window the store does not hold is in front")
    XCTAssertEqual(screenOrder(of: [about, project]), [about, project], "the store raises nothing over the panel")
    withExtendedLifetime(store) {
      about.close()
      project.close()
      projects.close()
    }
  }

  func testClosingAWindowThatIsNotKeyMakesNoWindowKey() throws {
    let keys = ["xctest-close-other-project", "xctest-close-other-push", "xctest-close-other-projects"]
    defer { keys.forEach(frames.removeObject(forKey:)) }
    let messenger = FakeMessenger()
    let store = WindowFrameStore(messenger: messenger)
    let keyChanges = KeyChanges()
    let project = keyedWindow(messenger, key: keys[0], chrome: "main", keyChanges)
    let push = keyedWindow(messenger, key: keys[1], chrome: "secondary", keyChanges)
    let projects = keyedWindow(messenger, key: keys[2], chrome: "secondary", keyChanges)
    // The project window key behind Push; Projects, behind both, closes once a project opened.
    projects.orderFront(nil)
    project.makeKeyAndOrderFront(nil)
    push.orderFront(nil)
    turn()

    keyChanges.close(projects)
    turn()

    XCTAssertIdentical(keyChanges.key, project, "the key window stays key")
    XCTAssertEqual(push.madeKey, 0, "Push in front is not made key")
    withExtendedLifetime(store) {
      push.close()
      project.close()
    }
  }

  func testWhileAConfirmationIsOpenTheWindowMenuShowsTheOtherWindowsEntriesDisabled() throws {
    let keys = ["xctest-restack-menu-project", "xctest-restack-menu-settings", "xctest-restack-menu-confirm"]
    defer { keys.forEach(frames.removeObject(forKey:)) }
    let (mainMenu, windowsMenu) = (NSApp.mainMenu, NSApp.windowsMenu)
    defer {
      NSApp.mainMenu = mainMenu
      NSApp.windowsMenu = windowsMenu
    }
    let messenger = FakeMessenger()
    let store = WindowFrameStore(messenger: messenger)
    let (project, settings, confirm) = try confirmationOverSettings(messenger, keys: keys)
    // AppKit takes a Window menu only from the menu bar, as `MenuStateChannel` sets it; one entry per window.
    let bar = menuBar()
    let menu = try XCTUnwrap(bar.item(withTitle: "Window")?.submenu)
    for window in [project, settings] {
      menu.addItem(withTitle: "entry", action: #selector(NSWindow.makeKeyAndOrderFront(_:)), keyEquivalent: "")
        .target = window
    }
    NSApp.mainMenu = bar
    NSApp.windowsMenu = menu
    let entries = { menu.items.filter { item in [project, settings].contains { $0 === item.target } }.map(\.isEnabled) }

    NotificationCenter.default.post(name: NSMenu.didBeginTrackingNotification, object: bar)

    XCTAssertTrue(NSApp.windowsMenu === menu, "the test's Window menu is the app's")
    XCTAssertFalse(entries().isEmpty)
    XCTAssertEqual(entries().filter { $0 }, [], "the project window's and Settings' entries are disabled")
    XCTAssertEqual(menu.item(withTitle: "Minimize")?.isEnabled, true, "an entry for no window is left alone")

    confirm.close()
    NotificationCenter.default.post(name: NSMenu.didBeginTrackingNotification, object: bar)
    XCTAssertEqual(entries().filter { !$0 }, [], "enabled again once the confirmation closed")
    withExtendedLifetime(store) {
      settings.close()
      project.close()
    }
  }

  func testAConfirmationOpensCentredOverTheWindowItBelongsTo() throws {
    let keys = ["xctest-over-project", "xctest-over-settings", "xctest-over-confirm"]
    defer { keys.forEach(frames.removeObject(forKey:)) }
    let messenger = FakeMessenger()
    let store = WindowFrameStore(messenger: messenger)
    let project = try visibleProjectWindow(messenger, key: keys[0])
    let settings = plainWindow()
    settings.setContentSize(NSSize(width: 600, height: 500))
    XCTAssertNil(restore(messenger, settings, key: keys[1], chrome: "secondary", frame: "full"))
    let visible = try primaryScreen().visibleFrame
    settings.setFrameOrigin(NSPoint(x: visible.minX + 20, y: visible.minY + 20))
    settings.orderFront(nil)

    let confirm = modalWindow(messenger, key: keys[2], over: settings)

    assertCentred(confirm, over: settings, "over Settings, not over the project window")
    withExtendedLifetime(store) {
      confirm.close()
      settings.close()
      project.close()
    }
  }

  func testABadOverIsRefusedAndAnUnknownOneFallsBackToTheProjectWindow() throws {
    let keys = ["xctest-bad-over-project", "xctest-bad-over-confirm"]
    defer { keys.forEach(frames.removeObject(forKey:)) }
    let messenger = FakeMessenger()
    let store = WindowFrameStore(messenger: messenger)
    let project = try visibleProjectWindow(messenger, key: keys[0])
    let confirm = plainWindow()
    confirm.setContentSize(NSSize(width: 420, height: 200))

    XCTAssertEqual(
      (restore(messenger, confirm, key: keys[1], chrome: "alert", frame: "position", level: "modal", over: "1")
        as? FlutterError)?.code, "bad-args")
    // A window the store does not hold (one closed meanwhile) is never dereferenced.
    let other = plainWindow()
    // Shown away from the project window, so a dialog centred over it would not be centred over the project window.
    let visible = try primaryScreen().visibleFrame
    other.setFrameOrigin(NSPoint(x: visible.minX + 20, y: visible.minY + 20))
    other.orderFront(nil)
    XCTAssertNil(
      restore(
        messenger, confirm, key: keys[1], chrome: "alert", frame: "position", level: "modal", over: handle(of: other)))
    assertCentred(confirm, over: project, "over the project window")
    withExtendedLifetime(store) {
      confirm.close()
      project.close()
    }
    other.close()
  }

  func testOrderAnswersTheWindowHandlesFrontFirst() throws {
    let messenger = FakeMessenger()
    let store = WindowFrameStore(messenger: messenger)
    let back = plainWindow()
    let front = plainWindow()
    back.orderFront(nil)
    front.orderFront(nil)

    let order = try XCTUnwrap(call(messenger, "order", [:]) as? [Int])

    let places = [front, back].map { window in order.firstIndex(of: handle(of: window)) }
    XCTAssertNotNil(places[0])
    XCTAssertLessThan(try XCTUnwrap(places[0]), try XCTUnwrap(places[1]), "front first")
    withExtendedLifetime(store) {
      front.close()
      back.close()
    }
  }

  func testEditedMarksAndClearsTheWindowsDocumentEditedState() {
    let key = "xctest-edited"
    defer { frames.removeObject(forKey: key) }
    let messenger = FakeMessenger()
    let store = WindowFrameStore(messenger: messenger)
    let window = plainWindow()
    XCTAssertNil(restore(messenger, window, key: key, chrome: "secondary", frame: "position"))

    XCTAssertNil(call(messenger, "edited", ["window": handle(of: window), "edited": true]))
    XCTAssertTrue(window.isDocumentEdited, "edited true marks the window")
    XCTAssertNil(call(messenger, "edited", ["window": handle(of: window), "edited": false]))
    XCTAssertFalse(window.isDocumentEdited, "edited false clears the mark")

    XCTAssertEqual((call(messenger, "edited", ["window": handle(of: window)]) as? FlutterError)?.code, "bad-args")
    XCTAssertEqual(
      (call(messenger, "edited", ["window": handle(of: window), "edited": "true"]) as? FlutterError)?.code, "bad-args")
    XCTAssertEqual((call(messenger, "edited", ["edited": true]) as? FlutterError)?.code, "bad-args")
    XCTAssertFalse(window.isDocumentEdited, "a refused call marks nothing")

    // A window the store does not hold (one closed meanwhile) is skipped, never dereferenced.
    let other = plainWindow()
    XCTAssertNil(call(messenger, "edited", ["window": handle(of: other), "edited": true]))
    XCTAssertFalse(other.isDocumentEdited, "an unknown handle marks nothing")

    withExtendedLifetime(store) { window.close() }
    other.close()
  }
}

/// A window that notes what its title-bar buttons ask for and does none of it.
private final class RecordingWindow: NSWindow, NSWindowDelegate {
  var requests: [String] = []

  func windowShouldClose(_ sender: NSWindow) -> Bool {
    requests.append("close")
    return false
  }

  func windowShouldZoom(_ window: NSWindow, toFrame newFrame: NSRect) -> Bool {
    requests.append("zoom")
    return false
  }

  override func miniaturize(_ sender: Any?) {
    requests.append("miniaturize")
  }
}

/// A window that counts its requests to become key and come to the front.
private final class KeyRecordingWindow: NSWindow {
  var madeKey = 0
  /// What AppKit would do to make the window key, which it does not in the inactive test host.
  var onMakeKey: ((NSWindow) -> Void)?
  /// Whether AppKit counts the window as key, which it does for no window in the inactive test host.
  var isKey: ((NSWindow) -> Bool)?

  override var isKeyWindow: Bool { isKey?(self) ?? super.isKeyWindow }

  override func makeKeyAndOrderFront(_ sender: Any?) {
    madeKey += 1
    super.makeKeyAndOrderFront(sender)
    onMakeKey?(self)
  }
}

/// Stands in for AppKit's key changes, which the inactive test host does not get: the key window resigns, then the new
/// one becomes key, both posted at once; a window that is already key changes nothing.
///
/// macOS can make the test host the active app. AppKit then also makes a window of its own choice key when the key
/// window closes, and raises it: a test that needs a window order after `close` sets it again.
private final class KeyChanges {
  private(set) var key: NSWindow?
  /// The window that was key before `key`; one step of history only.
  private(set) weak var previous: NSWindow?

  func makeKey(_ window: NSWindow) {
    guard window !== key else { return }
    let center = NotificationCenter.default
    if let old = key {
      center.post(name: NSWindow.didResignKeyNotification, object: old)
    }
    previous = key
    key = window
    center.post(name: NSWindow.didBecomeKeyNotification, object: window)
  }

  func isKey(_ window: NSWindow) -> Bool {
    window === key
  }

  /// Closes `window`. When it was key, the window that was key before it becomes key, also when another window lies
  /// in front of it: what the app showed after ⌘` cycling. One step of history only, so it does not model a second
  /// close in a row.
  func close(_ window: NSWindow) {
    window.close()
    if window === key, let previous = previous {
      makeKey(previous)
    }
  }
}

/// Stands in for the engine's window owner, a delegate that tells the engine when its window becomes or resigns key,
/// and for the framework's view focus: a view that gains focus takes the keyboard focus, and a view that loses it
/// parks the focus in no view. `focused` is the window whose view a typed key reaches.
private final class ViewFocus: NSObject, NSWindowDelegate {
  private(set) var focused: NSWindow?

  func windowDidBecomeKey(_ notification: Notification) {
    focused = notification.object as? NSWindow
  }

  func windowDidResignKey(_ notification: Notification) {
    focused = nil
  }
}

/// Stands in for the engine's messenger: keeps each channel's handler so a test can call it.
private final class FakeMessenger: NSObject, FlutterBinaryMessenger {
  var handlers: [String: FlutterBinaryMessageHandler] = [:]

  func send(onChannel channel: String, message: Data?) {}

  func send(onChannel channel: String, message: Data?, binaryReply callback: FlutterBinaryReply?) {}

  func setMessageHandlerOnChannel(
    _ channel: String, binaryMessageHandler handler: FlutterBinaryMessageHandler?
  ) -> FlutterBinaryMessengerConnection {
    handlers[channel] = handler
    return 1
  }

  func cleanUpConnection(_ connection: FlutterBinaryMessengerConnection) {}
}
