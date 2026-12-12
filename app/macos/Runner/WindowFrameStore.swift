// SPDX-License-Identifier: MIT

import Cocoa
import FlutterMacOS

/// The chrome a window asks for in `restore` (Story 11.12 item 2): the project
/// window's, a dialog window's, or a confirmation's (no title-bar buttons).
enum WindowChromeKind: String {
    case main
    case secondary
    case alert
}

/// What the store reads back of a window's saved frame: the
/// project window's size and position; a dialog's size (`full`), or nothing for a
/// dialog sized to its content (`position`).
enum WindowFrameMode: String {
    case full
    case position
}

/// The level a window takes (Story 11.12 item 6): normal, floating while
/// Zanshin is active (jj log Configurations), or modal while Zanshin is active
/// (a confirmation, which also keeps mouse input from the app's other windows).
enum WindowLevelMode: String {
    case normal
    case floating
    case modal
}

/// Remembers the frame of every Dart-created window that asks for it, keyed by
/// a stable name (`main` for the one project window, whichever project it
/// shows; `projects`, `settings`, `revset-configs`, `push`
/// for the dialog windows), and puts the project window back where it was when
/// the same key comes around again. A dialog window gets back only its size: it
/// always opens centred over the visible project window, so it shows on the
/// display the user works on. It is also where a window asks for its chrome and
/// its level, because the chrome has to be in place before the frame is applied.
///
/// Native half of the `zanshin/window_frames` channel. Persists the way the
/// pre-windowing runner did: in UserDefaults, with the display the window was
/// on, so a frame saved on a display that is no longer connected is ignored
/// instead of restored off screen. It also forwards the Dock's reopen to Dart
/// (`reopen`).
///
/// `restore {window, key, chrome: main|secondary|alert, frame: full|position,
/// level: normal|floating|modal, buttonMidY, over}` runs, in this order: the
/// chrome (`MainWindowChrome` of that kind) → `isRestorable = false` → the frame
/// → the observers. The `main` chrome requires `buttonMidY`, the traffic-light
/// centre line from the top edge (`ZsMetrics.standard.tlMidY` × zoom); the
/// others take none and keep the system's position. A dialog's optional `over`
/// is the handle of the window it opens centred over; a handle the store does
/// not hold (a window closed meanwhile) is ignored.
///
/// `order` answers the handles of the app's windows, front first.
///
/// `placeButtons {window, buttonMidY}` moves an open window's traffic lights to
/// a new line (a zoom change); a window that has closed in the meantime is
/// skipped.
///
/// `follow {window}` moves an open dialog to centre over the visible project
/// window when it sits on another display (or on none), and does nothing
/// otherwise; Dart sends it when the user calls an open dialog again. A dialog
/// of any kind that is too large for the visible frame there is limited to it,
/// never below its content minimum, so its footer buttons stay on the screen. It
/// answers whether it moved the window: after a move Dart asks once more for the
/// height the content needs, which only Dart knows. A window that has closed in
/// the meantime is skipped (false).
///
/// Every window's frame is saved on each move and resize; `restore` reads back:
/// - **The project window** (`main` chrome): the saved size and origin, or the
///   first placement (`placeForFirstLaunch`) without a saved frame on a
///   connected display.
/// - **A dialog** (`secondary` chrome, and a confirmation with the `alert`
///   chrome the same way), frame `full`: only the saved size, at
///   least the content minimum, also when the display it was saved on is gone.
///   Frame `position`: nothing; the content decides the size.
/// - **Dialog placement**, always: centred over its visible `over` window, else
///   the visible project window, else the screen's visible frame, clamped into it — a sized dialog at once, a
///   content-sized one again on each resize before it shows (its frame means
///   nothing before its first frame), and once more when it becomes key as it
///   comes on screen. A dialog that opened without becoming key (another app was
///   active) stays where it is when it first becomes key, once it was seen, moved
///   or resized on screen.
/// - **Top edge**: a position-only dialog keeps it on every resize on screen
///   (re-anchored on `didResize`, the frame updated on `didMove`). AppKit's
///   `setContentSize`, which the engine calls for a window sized to its content,
///   keeps it too and then posts no move.
/// - **Bottom edge**: a position-only dialog that grows on screen past the bottom
///   of its display's visible frame moves up as far as it needs, so its footer
///   buttons stay on the screen (`fitted`). Only when the visible frame is too low
///   for the whole window is its height limited to it; the content then scrolls.
///   A window that does not grow stays where the user moved it, also beyond the edge.
/// - **The user's frame**: once the user resized (a live resize) or zoomed a
///   position-only dialog, it keeps the frame they gave it (Settings, Push), past
///   the bottom too, until `follow` moves it to another display. One that `follow`
///   limited keeps the lower height when it is called back to a higher display, as
///   a `full` dialog does.
/// - **Level `floating`**: `.floating` while `NSApp.isActive`, `.normal` once it
///   resigns, as the splash does (decisions 16.19, 16.42 b).
/// - **Level `modal`**: `.modalPanel` while `NSApp.isActive`, `.normal` once it
///   resigns. While a modal window is open, one local event monitor drops the
///   mouse and scroll events of the app's other windows (`admit`); a dropped
///   mouse down, or another window of the store becoming key (⌘`, the Window
///   menu, the Dock menu, Mission Control), puts the stack back: the window the
///   modal window belongs to in front of the app's other windows, the newest
///   modal window key and in front of it (`restack`; after a key change on the
///   next turn of the run loop, so Flutter's keyboard focus ends in the modal
///   window too). The Window menu's entries for the other windows are disabled
///   while it is open. Not `runModal`: it would block the Flutter engine's run
///   loop.
/// - **The key window closes**: on the next turn of the run loop the frontmost
///   window at the level of the new key window becomes key and main when the
///   store holds it (`keyFrontmost`).
/// In debug builds each restore and each level change logs
/// `zanshin.window <key>: styleMask … collection … restorable … level …`, the
/// readout of what CGWindowList cannot see.
final class WindowFrameStore {
    /// One window's frame on disk; the pre-windowing `WindowState`, per key.
    /// Internal so a test can write a saved frame.
    struct Frame: Codable {
        let position: CGPoint
        let size: CGSize
        let displayId: CGDirectDisplayID
        let displayOffset: CGPoint
        let displaySize: CGSize
    }

    /// One open window's placement state.
    private final class Placement {
        let key: String
        let mode: WindowFrameMode
        /// The window, for `follow`, which finds it by address only.
        weak var window: NSWindow?

        /// The window a dialog opens centred over while it is visible, instead of the project window.
        weak var over: NSWindow?

        /// The frame a position-only window has had since its last move or resize, once known: it keeps the top edge,
        /// and the display it is on is the one it must fit when it grows.
        var frame: NSRect?

        /// A dialog is centred until it first becomes key, or is seen, moved or resized on screen before that.
        var centring = false

        /// The user resized or zoomed the window (Story 11.19): a position-only
        /// window then keeps the frame they gave it instead of its top edge.
        var userSized = false

        init(key: String, mode: WindowFrameMode, window: NSWindow) {
            self.key = key
            self.mode = mode
            self.window = window
        }
    }

    private let channel: FlutterMethodChannel
    private let defaults = UserDefaults(suiteName: "\(Bundle.main.bundleIdentifier!).window_frames")!
    /// Notification observers per window, removed when the window closes.
    private var observers: [ObjectIdentifier: [NSObjectProtocol]] = [:]
    /// The chrome per window, kept alive for as long as the window is.
    private var chrome: [ObjectIdentifier: MainWindowChrome] = [:]
    private var placements: [ObjectIdentifier: Placement] = [:]
    /// The project window a dialog is first centred over, while it is open.
    private weak var projectWindow: NSWindow?
    /// The open modal windows in the order they opened; the last one takes the clicks.
    private var modals: [ObjectIdentifier: NSWindow] = [:]
    private var modalOrder: [ObjectIdentifier] = []
    /// The local event monitor, installed while a modal window is open.
    private var modalMonitor: Any?
    /// Whether the modal monitor is installed.
    var monitorsEvents: Bool { modalMonitor != nil }
    /// The windows whose level follows Zanshin's activation, with their level mode and key.
    private var levelled: [ObjectIdentifier: (window: NSWindow, mode: WindowLevelMode, key: String)] = [:]
    /// The windows made immovable while a modal window is open.
    private let pinned = NSHashTable<NSWindow>.weakObjects()
    /// The app-wide observers: activation, key changes and menu tracking.
    private var appObservers: [NSObjectProtocol] = []

    init(messenger: FlutterBinaryMessenger) {
        channel = FlutterMethodChannel(name: "zanshin/window_frames", binaryMessenger: messenger)
        channel.setMethodCallHandler { [weak self] call, result in
            self?.handle(call, result: result)
        }
        let center = NotificationCenter.default
        appObservers = [
            (NSApplication.didBecomeActiveNotification, true), (NSApplication.didResignActiveNotification, false),
        ].map { name, active in
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.activationChanged(active: active)
            }
        } + [
            // ⌘`, the Window menu, the Dock menu and Mission Control all make a window key without an event the modal
            // monitor sees, and AppKit offers no public way to stop them short of `runModal`.
            center.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main) {
                [weak self] note in
                guard let window = note.object as? NSWindow else { return }
                self?.keyChanged(to: window)
            },
            center.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main) {
                [weak self] _ in
                self?.updateWindowsMenu()
            },
        ]
    }

    deinit {
        appObservers.forEach(NotificationCenter.default.removeObserver)
    }

    /// The Dock was clicked while no window is visible: Dart brings the
    /// project window back, or shows Projects.
    func reopen() {
        channel.invokeMethod("reopen", arguments: nil)
    }

    private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        switch call.method {
        case "restore":
            handleRestore(call.arguments, result: result)
        case "placeButtons":
            handlePlaceButtons(call.arguments, result: result)
        case "follow":
            handleFollow(call.arguments, result: result)
        case "order":
            result(NSApp.orderedWindows.map { Int(bitPattern: Unmanaged.passUnretained($0).toOpaque()) })
        case "edited":
            handleEdited(call.arguments, result: result)
        default:
            result(FlutterMethodNotImplemented)
        }
    }

    private func handleRestore(_ arguments: Any?, result: @escaping FlutterResult) {
        // Every argument is parsed strictly: defaulting a missing or mistyped
        // one would silently hand back a stock titled window - no custom chrome,
        // and `isRestorable` left on, which lets AppKit's state restoration
        // override the frame restored just below.
        guard let args = arguments as? [String: Any],
            let handle = args["window"] as? Int,
            let key = args["key"] as? String,
            let kind = (args["chrome"] as? String).flatMap(WindowChromeKind.init(rawValue:)),
            let mode = (args["frame"] as? String).flatMap(WindowFrameMode.init(rawValue:)),
            let level = (args["level"] as? String).flatMap(WindowLevelMode.init(rawValue:)),
            // The project window's line comes from Dart (required); a dialog keeps the system's position (none).
            case let buttonMidY = kind == .main ? (args["buttonMidY"] as? Double).map({ CGFloat($0) }) : nil,
            kind != .main || buttonMidY != nil,
            // Optional, but never mistyped.
            case let overHandle = args["over"] as? Int,
            args["over"] == nil || overHandle != nil,
            let pointer = UnsafeRawPointer(bitPattern: handle)
        else {
            result(
                FlutterError(
                    code: "bad-args",
                    message: "expected a window handle, a key, a chrome (main|secondary|alert), a frame "
                        + "(full|position), a level (normal|floating|modal), for main a numeric buttonMidY, and "
                        + "optionally an over window handle",
                    details: nil))
            return
        }
        let window = Unmanaged<NSWindow>.fromOpaque(pointer).takeUnretainedValue()
        let over = overHandle.flatMap(placement(of:))?.window
        restore(window, key: key, kind: kind, mode: mode, level: level, buttonMidY: buttonMidY, over: over)
        result(nil)
    }

    /// The open window's placement, found by the window's address, never by dereferencing the handle: the window may
    /// have closed since Dart sent it.
    private func placement(of handle: Int) -> Placement? {
        placements.first { UInt(bitPattern: $0.key) == UInt(bitPattern: handle) }?.value
    }

    /// Moves the open window's traffic lights to the new line. The window is found
    /// among the open chromes by its address, never by dereferencing the handle:
    /// it may have closed since Dart sent it.
    private func handlePlaceButtons(_ arguments: Any?, result: @escaping FlutterResult) {
        guard let args = arguments as? [String: Any],
            let handle = args["window"] as? Int,
            let buttonMidY = args["buttonMidY"] as? Double
        else {
            result(
                FlutterError(
                    code: "bad-args", message: "expected a window handle and a numeric buttonMidY", details: nil))
            return
        }
        chrome.first { UInt(bitPattern: $0.key) == UInt(bitPattern: handle) }?.value.buttonMidY = CGFloat(buttonMidY)
        result(nil)
    }

    /// Moves the open dialog over the visible project window when it sits on
    /// another display, limited to the visible frame there; a dialog on no screen
    /// counts as another display. Answers whether it moved it. Found among the
    /// open placements by its address, as in `handlePlaceButtons`.
    private func handleFollow(_ arguments: Any?, result: @escaping FlutterResult) {
        guard let args = arguments as? [String: Any], let handle = args["window"] as? Int else {
            result(FlutterError(code: "bad-args", message: "expected a window handle", details: nil))
            return
        }
        guard let placement = placement(of: handle), let window = placement.window,
            let project = projectWindow, project.isVisible, window.screen != project.screen
        else {
            result(false)
            return
        }
        centre(window, placement, limited: true)
        result(true)
    }

    /// Sets whether the open window holds unsaved edits; AppKit then draws the dot in its close button and marks it in
    /// the Window menu. Found among the open placements by its address, as in `handlePlaceButtons`.
    private func handleEdited(_ arguments: Any?, result: @escaping FlutterResult) {
        guard let args = arguments as? [String: Any],
            let handle = args["window"] as? Int,
            let edited = args["edited"] as? Bool
        else {
            result(FlutterError(code: "bad-args", message: "expected a window handle and a bool edited", details: nil))
            return
        }
        placement(of: handle)?.window?.isDocumentEdited = edited
        result(nil)
    }

    /// Applies the chrome of `kind` (its traffic lights on `buttonMidY`, nil for
    /// the system's position), takes the geometry away from AppKit's state
    /// restoration, applies what `mode` reads back of the frame saved under `key`
    /// (see the class) and the placement (centred over `over` when given), sets
    /// the `level`, and keeps saving this window's frame under that key from now on.
    ///
    /// Chrome first, always: `.fullSizeContentView` redefines what a frame
    /// means, so a saved frame applied under the old style mask would lose the
    /// titlebar height on every launch.
    private func restore(
        _ window: NSWindow, key: String, kind: WindowChromeKind, mode: WindowFrameMode, level: WindowLevelMode,
        buttonMidY: CGFloat?, over: NSWindow?
    ) {
        let id = ObjectIdentifier(window)
        chrome[id] = MainWindowChrome(window: window, kind: kind, buttonMidY: buttonMidY)

        // The store is the single owner of every window's geometry. AppKit's
        // own state restoration would restore its stale frame asynchronously
        // ~300ms after launch, silently overriding both the saved frame and the
        // first placement.
        window.isRestorable = false

        let placement = Placement(key: key, mode: mode, window: window)
        placement.over = over
        placements[id] = placement
        if kind == .main {
            if let saved = load(key) {
                // A frame saved at a smaller zoom grows, its top edge kept.
                let size = Self.atLeastMinimum(saved.size, of: window)
                let top = saved.position.y + saved.size.height
                window.setFrame(
                    NSRect(origin: NSPoint(x: saved.position.x, y: top - size.height), size: size), display: true)
            } else {
                placeForFirstLaunch(window)
            }
            projectWindow = window
        } else {
            // A dialog never gets its saved origin back, so it opens on the project window's display; the size does
            // not depend on the display it was saved on.
            if mode == .full, let saved = decode(key) {
                window.setFrame(
                    NSRect(origin: window.frame.origin, size: Self.atLeastMinimum(saved.size, of: window)), display: true)
            }
            placement.centring = true
            centre(window, placement)
        }

        observers[id] = observe(window, placement)
        if level != .normal {
            levelled[id] = (window, level, key)
            window.level = Self.level(for: level, active: NSApp.isActive)
        }
        if level == .modal {
            modals[id] = window
            modalOrder.append(id)
            installModalMonitor()
        }
        if !modalOrder.isEmpty {
            pinOthers()
        }
        #if DEBUG
            Self.log(window, key: key)
        #endif
    }

    /// Saves the frame on every move and resize, keeps a position-only
    /// window's top edge, finishes a dialog's first placement and forgets the
    /// window when it closes.
    private func observe(_ window: NSWindow, _ placement: Placement) -> [NSObjectProtocol] {
        let center = NotificationCenter.default
        let id = ObjectIdentifier(window)
        return [
            center.addObserver(forName: NSWindow.didMoveNotification, object: window, queue: .main) {
                [weak self, weak window] _ in
                guard let self = self, let window = window else { return }
                if placement.mode == .position {
                    placement.frame = window.frame
                }
                // A shown window that moved (the user dragged it before it ever became key) stays where it is.
                if window.isVisible {
                    placement.centring = false
                }
                self.save(window, key: placement.key)
            },
            center.addObserver(forName: NSWindow.didResizeNotification, object: window, queue: .main) {
                [weak self, weak window] _ in
                guard let self = self, let window = window else { return }
                // A live resize starts with willStartLiveResize; a zoom ends zoomed. `isZoomed` is also true without a
                // zoom by the user: for a window that is not resizable (a confirmation), and for one at its maximum
                // size, which Settings can have when it is created, still hidden.
                if window.inLiveResize
                    || (window.isVisible && window.styleMask.contains(.resizable) && window.isZoomed) {
                    placement.userSized = true
                }
                if window.isVisible {
                    // A dialog that grows before it ever became key is on screen already.
                    placement.centring = false
                }
                if placement.centring {
                    self.centre(window, placement)
                } else if !placement.userSized, let last = placement.frame {
                    let fitted = Self.fitted(
                        window.frame, from: last, displays: NSScreen.screens.map { ($0.frame, $0.visibleFrame) })
                    // Before the window takes it: AppKit posts that move and resize inside the call.
                    placement.frame = fitted
                    if fitted.height != window.frame.height || abs(fitted.minY - window.frame.minY) > 0.5 {
                        window.setFrame(fitted, display: true)
                    }
                }
                self.save(window, key: placement.key)
            },
            center.addObserver(forName: NSWindow.willStartLiveResizeNotification, object: window, queue: .main) {
                _ in
                placement.userSized = true
            },
            // The user sees the dialog: it stays put, also when its project window moves before it becomes key. AppKit
            // was seen to post this on a later turn than the one that shows the window, so a dialog that opens key is
            // centred by the key change below first.
            center.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main) {
                [weak window] _ in
                if window?.isVisible == true {
                    placement.centring = false
                }
            },
            center.addObserver(forName: NSWindow.didBecomeKeyNotification, object: window, queue: .main) {
                [weak self, weak window] _ in
                guard let self = self, let window = window, placement.centring else { return }
                placement.centring = false
                self.centre(window, placement)
            },
            center.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) {
                [weak self, weak window] _ in
                self?.forget(id)
                // AppKit picks the next key window inside `close`, after this notification.
                if window?.isKeyWindow == true {
                    DispatchQueue.main.async { self?.keyFrontmost() }
                }
            },
        ]
    }

    /// After the key window closed, makes the frontmost window at the level of the window AppKit made key into the key
    /// and main window, when the store holds it: after ⌘` cycling AppKit can pick the window that was key before,
    /// hidden behind another one. Within one level only, so a floating window (Push) never takes the keys of the normal
    /// windows below it.
    private func keyFrontmost() {
        // The window server's order, front first: unlike `NSApp.orderedWindows` it counts panels (the About panel).
        let windows = (NSWindow.windowNumbers(options: []) ?? []).compactMap {
            NSApp.window(withWindowNumber: $0.intValue)
        }
        guard let key = windows.first(where: \.isKeyWindow),
            let front = windows.first(where: {
                $0.level == key.level && $0.isVisible && $0.canBecomeKey && $0.isOnActiveSpace
            }),
            front !== key, placements[ObjectIdentifier(front)] != nil
        else { return }
        front.makeKeyAndOrderFront(nil)
    }

    /// The window level of `mode` while Zanshin is `active` or not: the
    /// floating and the modal-panel level are global, so a window must never
    /// hover over other apps' windows with them.
    static func level(for mode: WindowLevelMode, active: Bool) -> NSWindow.Level {
        switch mode {
        case .normal: return .normal
        case .floating: return active ? .floating : .normal
        case .modal: return active ? .modalPanel : .normal
        }
    }

    /// Moves the levelled windows to the level their mode asks for while Zanshin is `active` or not. Once Zanshin is
    /// no longer active, Zanshin's windows keep their order among themselves: a lowered window would otherwise land
    /// anywhere among the normal-level windows (the Push window behind the project window). Active, the levels alone
    /// order them (modal above floating above normal).
    func activationChanged(active: Bool) {
        // Taken before any level changes.
        let order = NSApp.orderedWindows.filter(\.isVisible)
        var lowered = false
        for (window, mode, key) in levelled.values {
            let wanted = Self.level(for: mode, active: active)
            guard window.level != wanted else { continue }
            lowered = lowered || wanted < window.level
            window.level = wanted
            #if DEBUG
                Self.log(window, key: key)
            #endif
        }
        guard lowered else { return }
        // Back to front, each window goes right above the one that was behind it: it never rises above a window of
        // another app, and nothing is made key.
        for (front, behind) in zip(order, order.dropFirst()).reversed() {
            front.order(.above, relativeTo: behind.windowNumber)
        }
    }

    /// Places a window that has no remembered frame: its requested size,
    /// clamped to the screen's usable area, centred in that area.
    ///
    /// Not `window.center()` - that neither clamps the size nor keeps the
    /// window clear of the menu bar, so on a display smaller than the
    /// requested size it lands partly off screen. The pre-windowing runner's
    /// `defaultFrame()` clamped and centred, and the frame saved on the first
    /// move would otherwise persist the off-screen placement.
    private func placeForFirstLaunch(_ window: NSWindow) {
        guard let screen = window.screen ?? NSScreen.main ?? NSScreen.screens.first else {
            window.center()
            return
        }

        // `visibleFrame` excludes the menu bar and the Dock, so the window is
        // centered in - and fits inside - the actually usable area.
        let visible = screen.visibleFrame
        let size = NSSize(
            width: min(window.frame.width, visible.width),
            height: min(window.frame.height, visible.height)
        )
        let origin = NSPoint(
            x: visible.midX - size.width / 2,
            y: visible.midY - size.height / 2
        )
        window.setFrame(NSRect(origin: origin, size: size), display: true)
    }

    /// Centres a dialog over its visible `over` window, else the visible project
    /// window, else in its screen's visible frame, and keeps it inside that visible frame — its title bar
    /// first when it is taller (Claude's proposal). The size stays the
    /// dialog's own; a frame-`full` dialog, and with `limited` any dialog,
    /// shrinks to the visible frame, never below its content minimum.
    private func centre(_ window: NSWindow, _ placement: Placement, limited: Bool = false) {
        let over = [placement.over, projectWindow].lazy.compactMap { $0 }.first { $0.isVisible }
        guard let screen = over?.screen ?? window.screen ?? NSScreen.main ?? NSScreen.screens.first else {
            window.center()
            return
        }
        let visible = screen.visibleFrame
        let anchor = over?.frame ?? visible
        var size = window.frame.size
        if placement.mode == .full || limited {
            // A size saved on a larger display, or brought from one by `follow`, shrinks to this visible frame. Not a
            // content-sized window at its first placement: the engine has limited its content to the display already,
            // and a change of size inside its first frame crashes the engine.
            size = Self.atLeastMinimum(
                NSSize(width: min(size.width, visible.width), height: min(size.height, visible.height)), of: window)
        }
        let x = max(visible.minX, min(anchor.midX - size.width / 2, visible.maxX - size.width))
        let y = min(visible.maxY - size.height, max(anchor.midY - size.height / 2, visible.minY))
        if size == window.frame.size {
            window.setFrameOrigin(NSPoint(x: x, y: y))
        } else {
            let frame = NSRect(origin: NSPoint(x: x, y: y), size: size)
            if placement.mode == .position {
                // Before the window takes it: the resize observer runs inside the call and would put the window back at
                // the top edge it had on the other display.
                placement.frame = frame
            }
            window.setFrame(frame, display: true)
        }
        if placement.mode == .position {
            placement.frame = window.frame
        }
    }

    /// The frame for a window sized to its content that was resized to `frame` and had `last` before: at the top edge
    /// of `last`. One that grew in height also stays above the bottom of the visible frame of the display it was on
    /// (its frame may reach onto another one by now): it moves up as far as it needs, and its height is reduced only
    /// when it is higher than that visible frame. A window that was on no display keeps only its top edge.
    static func fitted(
        _ frame: NSRect, from last: NSRect, displays: [(frame: NSRect, visible: NSRect)]
    ) -> NSRect {
        var fitted = frame
        fitted.origin.y = last.maxY - frame.height
        func shared(_ display: NSRect) -> CGFloat {
            let part = display.intersection(last)
            return part.width * part.height
        }
        guard frame.height > last.height + 0.5,
            let display = displays.max(by: { shared($0.frame) < shared($1.frame) }), shared(display.frame) > 0
        else { return fitted }
        if frame.height > display.visible.height {
            fitted.size.height = display.visible.height
            fitted.origin.y = display.visible.minY
        } else {
            fitted.origin.y = max(fitted.minY, display.visible.minY)
        }
        return fitted
    }

    private func forget(_ id: ObjectIdentifier) {
        observers.removeValue(forKey: id)?.forEach(NotificationCenter.default.removeObserver)
        chrome.removeValue(forKey: id)
        placements.removeValue(forKey: id)
        levelled.removeValue(forKey: id)
        if modals.removeValue(forKey: id) != nil {
            modalOrder.removeAll { $0 == id }
            if modalOrder.isEmpty, let monitor = modalMonitor {
                NSEvent.removeMonitor(monitor)
                modalMonitor = nil
            }
            pinOthers()
        }
    }

    /// While a modal window is open, only the newest one can be moved. The window server moves a window dragged by
    /// its title bar without the app seeing the drag, so the modal monitor cannot drop that drag.
    private func pinOthers() {
        let modal = modalOrder.last.flatMap { modals[$0] }
        for window in pinned.allObjects where modal == nil || window === modal {
            window.isMovable = true
            pinned.remove(window)
        }
        guard let modal = modal else { return }
        // A child window moves with its parent.
        for window in NSApp.windows where window !== modal && window.parent == nil && window.isMovable {
            window.isMovable = false
            pinned.add(window)
        }
    }

    /// The events the modal monitor sees: the mouse, scrolling and the trackpad's gestures, which Flutter turns into
    /// zooms and pans as it does scrolling.
    static let modalEvents: NSEvent.EventTypeMask = [
        .leftMouseDown, .leftMouseUp, .leftMouseDragged, .rightMouseDown, .rightMouseUp, .rightMouseDragged,
        .otherMouseDown, .otherMouseUp, .otherMouseDragged, .scrollWheel, .magnify, .rotate, .smartMagnify, .swipe,
    ]

    private func installModalMonitor() {
        guard modalMonitor == nil else { return }
        modalMonitor = NSEvent.addLocalMonitorForEvents(matching: Self.modalEvents) { [weak self] event in
            self?.admit(event) ?? event
        }
    }

    /// The modal monitor's rule: `event`, or nil to drop it. While a modal
    /// window is open, the mouse, scroll and gesture events of the app's other windows
    /// are dropped, and a dropped mouse down puts the stack back (`restack`).
    /// Events on the newest modal window (or a window it
    /// owns), events without a window (the menu bar) and mouse ups pass: a press
    /// that began before the modal window opened must still end in its view.
    func admit(_ event: NSEvent) -> NSEvent? {
        guard let modal = modalOrder.last.flatMap({ modals[$0] }), let target = event.window,
            ![.leftMouseUp, .rightMouseUp, .otherMouseUp].contains(event.type)
        else { return event }
        if Self.belongs(target, to: modal) { return event }
        if [.leftMouseDown, .rightMouseDown, .otherMouseDown].contains(event.type) {
            // The window server may already have ordered the clicked window front.
            restack()
        }
        return nil
    }

    /// Whether `window` is `modal` or a window it owns.
    private static func belongs(_ window: NSWindow, to modal: NSWindow) -> Bool {
        var owner: NSWindow? = window
        while let next = owner {
            if next === modal { return true }
            owner = next.parent
        }
        return false
    }

    /// While a confirmation is open, a store window becoming key puts the stack back; the newest confirmation becoming
    /// key brings the window it belongs to in front behind it. A window the store does not hold (the About panel), or
    /// one the confirmation owns, is left alone.
    ///
    /// On the next turn of the main run loop: the engine tells Flutter which view has the keyboard focus from each
    /// window's delegate, which hears of the key change after this observer. Making the confirmation key here would
    /// reach Flutter first, and the other window's focus after it, so typed keys would go to that window.
    private func keyChanged(to window: NSWindow) {
        guard let modal = modalOrder.last.flatMap({ modals[$0] }), placements[ObjectIdentifier(window)] != nil,
            window === modal || !Self.belongs(window, to: modal)
        else { return }
        DispatchQueue.main.async { [weak self] in
            self?.restack()
        }
    }

    /// Brings the newest modal window back key and to the front, with the windows it belongs to right behind it: an
    /// older modal window it was opened over, and so on down to the first window that is not modal (Settings). Levels
    /// already keep a modal window above the floating ones; this orders the windows within a level.
    private func restack() {
        // A modal window is held from its restore on, but stays hidden until its first frame: showing it early would
        // show an empty window.
        guard let newest = modalOrder.last.flatMap({ modals[$0] }), newest.isVisible else { return }
        var chain = [newest]
        while let next = chain.last.flatMap({ placements[ObjectIdentifier($0)]?.over }), next.isVisible,
            !chain.contains(next)
        {
            chain.append(next)
            if modals[ObjectIdentifier(next)] == nil { break }
        }
        chain.dropFirst().reversed().forEach { $0.orderFront(nil) }
        newest.makeKeyAndOrderFront(nil)
    }

    /// Disables the Window menu's entries for every window but the newest modal one while a modal window is open, and
    /// enables them again once none is. The engine's Window menu does not auto-enable, so the value stays as set.
    private func updateWindowsMenu() {
        let modal = modalOrder.last.flatMap { modals[$0] }
        for item in NSApp.windowsMenu?.items ?? [] {
            guard let window = item.target as? NSWindow else { continue }
            item.isEnabled = modal.map { Self.belongs(window, to: $0) } ?? true
        }
    }

    private func save(_ window: NSWindow, key: String) {
        // Not on any screen yet (hidden until the first frame), or in full
        // screen (the last normal frame is the one to come back to).
        guard let screen = window.screen, !window.styleMask.contains(.fullScreen) else { return }
        let frame = Frame(
            position: window.frame.origin,
            size: window.frame.size,
            displayId: Self.displayId(of: screen),
            displayOffset: screen.frame.origin,
            displaySize: screen.frame.size
        )
        if let data = try? JSONEncoder().encode(frame) {
            defaults.set(data, forKey: key)
        }
    }

    /// The saved frame, if its display is still connected: an exact display
    /// match first, then the same display id at the same x offset (display
    /// moved up or down). The pre-windowing runner's two strategies.
    private func load(_ key: String) -> Frame? {
        guard let frame = decode(key) else {
            return nil
        }
        let screens = NSScreen.screens
        if screens.contains(where: { $0.frame.origin == frame.displayOffset && $0.frame.size == frame.displaySize }) {
            return frame
        }
        if screens.contains(where: {
            Self.displayId(of: $0) == frame.displayId && $0.frame.origin.x == frame.displayOffset.x
        }) {
            return frame
        }
        return nil
    }

    /// The saved frame, wherever its display is.
    private func decode(_ key: String) -> Frame? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(Frame.self, from: $0) }
    }

    /// `size`, at least the window's content minimum, which Dart scales with the zoom.
    private static func atLeastMinimum(_ size: NSSize, of window: NSWindow) -> NSSize {
        let minimum = window.frameRect(forContentRect: NSRect(origin: .zero, size: window.contentMinSize)).size
        return NSSize(width: max(size.width, minimum.width), height: max(size.height, minimum.height))
    }

    private static func displayId(of screen: NSScreen) -> CGDirectDisplayID {
        return screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as! CGDirectDisplayID
    }

    #if DEBUG
        /// The window properties the CGWindowList probe cannot read.
        private static func log(_ window: NSWindow, key: String) {
            let masks: [(NSWindow.StyleMask, String)] = [
                (.titled, "titled"), (.closable, "closable"), (.miniaturizable, "miniaturizable"),
                (.resizable, "resizable"), (.fullSizeContentView, "fullSizeContentView"), (.fullScreen, "fullScreen"),
            ]
            let behaviors: [(NSWindow.CollectionBehavior, String)] = [
                (.managed, "managed"), (.transient, "transient"), (.moveToActiveSpace, "moveToActiveSpace"),
                (.fullScreenPrimary, "fullScreenPrimary"), (.fullScreenAuxiliary, "fullScreenAuxiliary"),
                (.fullScreenNone, "fullScreenNone"),
            ]
            let style = masks.filter { window.styleMask.contains($0.0) }.map { $0.1 }.joined(separator: "|")
            let collection = behaviors.filter { window.collectionBehavior.contains($0.0) }.map { $0.1 }
                .joined(separator: "|")
            NSLog(
                "zanshin.window %@: styleMask %@ collection %@ restorable %@ level %ld", key, style,
                collection.isEmpty ? "none" : collection, window.isRestorable ? "true" : "false",
                window.level.rawValue)
        }
    #endif
}
