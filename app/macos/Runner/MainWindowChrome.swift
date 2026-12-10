// SPDX-License-Identifier: MIT

import Cocoa
import FlutterMacOS

/// The app's custom window chrome, applied to a window the Flutter engine
/// created on Dart's behalf.
///
/// Before the windowing API this was `MainFlutterWindow`, an `NSWindow`
/// subclass loaded from the nib. Now Dart creates every window and the runner
/// only gets a handle to it, so the same treatment is applied from the outside:
/// `WindowFrameStore` builds one of these for the window that asks for chrome,
/// *before* it restores the saved frame.
///
/// The ordering is load-bearing. With `.fullSizeContentView` the frame equals
/// the content size; applying a saved frame while the titlebar still occupies
/// its own strip would shave the titlebar height off the window on every launch.
///
/// The window is opaque on a colour set, so the system rounds and clips it with
/// its own corner radius and a frame the Flutter view has not drawn yet shows
/// the theme's base; the colour set's appearance variants follow
/// `setWindowAppearance` (paper = aqua, night = darkAqua). The Flutter view
/// stays clear and paints everything, so no view lies below it (Story 11.4,
/// Claude's proposal).
///
/// Two kinds (Story 11.12 item 2):
/// - `main`, the project window: miniaturizable and resizable, the 880 × 560
///   minimum, on `CanvasBase` (`--canvas-base`).
/// - `secondary`, a dialog window (Settings, Projects, Configurations): the
///   engine's style mask (Titled | Closable, Resizable where it asked for it, never
///   Miniaturizable) plus `.fullSizeContentView`, no forced minimum, on
///   `WindowFillBase` (`--fl-bg-solid`, the window fill's base). No vibrancy: the
///   window is opaque and Flutter paints the fill.
/// - `alert`, a confirmation's window: the `secondary` chrome with the close,
///   minimise and zoom buttons hidden; the confirmation's own buttons answer it.
/// All get the transparent titlebar, the hidden title, the empty toolbar and the
/// drag interceptor; `main` and `secondary` also the `--tl-ring` rings, greyed
/// buttons included.
///
/// The project window moves its traffic lights down so they centre on the top
/// bar, 12 × zoom pt from the window's top edge like every other side (Stories
/// 11.26, 11.27): their centre line sits at `buttonMidY` from the top, a value
/// Dart sends with `restore` and on every zoom change. AppKit lays the titlebar
/// out again on hover, resize, key, a theme change and leaving full screen, so
/// the move is re-applied on each and whenever a button's frame changes.
///
/// Never inside a button's own frame notification: AppKit drops a move made
/// there and lays the titlebar out again, a ping-pong of about 25 rounds per
/// hover. A frame change only marks the placement pending and asks the overlay
/// for a layout pass; the move runs in `TrafficLightOverlayView.layout()` and in
/// a main run-loop observer just before Core Animation commits. Dialog windows
/// keep the system's position, and full screen is left to AppKit.
///
/// The titlebar container moves with them: it is twice the line high, pinned to
/// the window's top edge. AppKit decides from its own layout whether the pointer
/// is over the button group, and only shows the × − + symbols then; with moved
/// buttons alone that area stays 8 pt above them (measured 2026-11-16). Electron's
/// `window_buttons_proxy.mm` resizes the container the same way. AppKit resets the
/// container with the buttons, so the same placement restores both.
///
/// Fallback if a macOS update breaks this (buttons jump, symbols missing): own
/// buttons instead of the system's. Take fresh ones from
/// `NSWindow.standardWindowButton(_:for:)`, put them in a view of our own, hide
/// the system buttons, and answer `_mouseInGroup(_:)` (private API) on that view
/// for the symbols. Electron did this until 2021 (`window_buttons_view.mm`); the
/// test project `window_buttons/justatest` shows it working. Its open points:
/// full screen (hide our buttons), anchoring to the top edge, and accessibility
/// (the window's own button attributes then point at the hidden originals).
final class MainWindowChrome {
    /// The project window's traffic-light centre line from the window's top edge:
    /// the top bar's centre (`--tl-mid-y` × zoom, from Dart); nil for a dialog
    /// window, which keeps the system's position. A new line moves the buttons at once.
    var buttonMidY: CGFloat? {
        didSet { placeWindowButtons() }
    }

    private weak var window: NSWindow?
    private let kind: WindowChromeKind

    /// The buttons `placeWindowButtons()` watches, re-observed when AppKit replaces them.
    private var placedButtons: [NSButton] = []

    /// Frame observers of `placedButtons`.
    private var buttonFrameObservers: [NSObjectProtocol] = []

    /// A button's frame changed since the last placement.
    private var placementPending = false

    /// Places pending buttons just before Core Animation commits (order 2_000_000).
    private var placementObserver: CFRunLoopObserver?

    /// Click-through overlay that paints the neutral resting state of the window
    /// control buttons (close, minimize, zoom). Kept as a strong reference so the
    /// overlay can be re-attached whenever AppKit rebuilds the titlebar.
    private var trafficLightOverlay: TrafficLightOverlayView?

    /// How long after `willEnterFullScreen` a window that is still not in full screen counts as having failed to
    /// enter it; tests shorten it.
    var fullScreenEntryTimeout: DispatchTimeInterval = .seconds(2)

    /// The pending check that ends the current full-screen entry as failed. Only the window's delegate (the engine's)
    /// hears `windowDidFailToEnterFullScreen(_:)`, and AppKit posts no exit after a failed entry.
    private var failedEntryCheck: DispatchWorkItem?

    init(window: NSWindow, kind: WindowChromeKind, buttonMidY: CGFloat?) {
        self.window = window
        self.kind = kind
        self.buttonMidY = buttonMidY

        setupWindowAppearance()
        setupWindowButtons()
    }

    /// Removes the notification and run-loop observers when the chrome is deallocated
    deinit {
        NotificationCenter.default.removeObserver(self)
        failedEntryCheck?.cancel()
        buttonFrameObservers.forEach { NotificationCenter.default.removeObserver($0) }
        if let placementObserver = placementObserver {
            CFRunLoopObserverInvalidate(placementObserver)
        }
    }

    /// Add a toolbar to move the window control buttons (close, minimize, zoom) a little bit down.
    /// Without this, the buttons would appear too close to the top border. The toolbar contains
    /// a custom invisible item that prevents window dragging in the titlebar area, as this
    /// functionality is handled by Flutter instead. This is necessary because Flutter UI elements
    /// in the toolbar area need to receive mouse events without interference from the native
    /// window dragging behavior.
    private func setupWindowAppearance() {
        guard let window = self.window else { return }

        switch kind {
        case .main:
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            window.backgroundColor = NSColor(named: "CanvasBase") ?? .windowBackgroundColor
            // No minimum here: Dart's constraints set the content minimum (decision 16.37), scaled with the zoom
            // (Story 11.20) — a fixed 880 × 560 would block 90 %.
        case .secondary, .alert:
            // The engine's dialog mask stays (no minimise; zoom only where resizable); the dialog passes its own
            // minimum through its constraints.
            window.styleMask.insert(.fullSizeContentView)
            window.backgroundColor = NSColor(named: "WindowFillBase") ?? .windowBackgroundColor
            // A confirmation is a question, not a window to pick from the Window menu, as with a system alert.
            if kind == .alert {
                window.isExcludedFromWindowsMenu = true
            }
        }
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isOpaque = true
        window.hasShadow = true

        // See-through, so the window's base shows until the first Flutter frame.
        (window.contentViewController as? FlutterViewController)?.backgroundColor = .clear

        // An empty toolbar moves the window buttons down; the accessory view blocks the native window drag.
        // An identifier of its own: AppKit gives a new toolbar the visibility of toolbars that share its
        // identifier, so a window opened while another hides its toolbar in full screen would open without one.
        let toolbar = NSToolbar(identifier: "Toolbar-\(UUID().uuidString)")
        let accessoryController = TitlebarAccessoryController()
        accessoryController.layoutAttribute = .top
        window.addTitlebarAccessoryViewController(accessoryController)

        window.toolbar = toolbar
    }

    /// Installs the neutral overlay on top of the window control buttons
    /// (close, minimize, zoom) and registers the window notifications that keep
    /// the overlay attached and correctly positioned.
    private func setupWindowButtons() {
        guard let window = self.window else { return }

        let center = NotificationCenter.default
        center.addObserver(
            self,
            selector: #selector(handleWindowDidBecomeKey),
            name: NSWindow.didBecomeKeyNotification,
            object: window
        )
        center.addObserver(
            self,
            selector: #selector(handleWindowWillEnterFullScreen),
            name: NSWindow.willEnterFullScreenNotification,
            object: window
        )
        center.addObserver(
            self,
            selector: #selector(handleWindowDidEnterFullScreen),
            name: NSWindow.didEnterFullScreenNotification,
            object: window
        )
        center.addObserver(
            self,
            selector: #selector(handleWindowDidExitFullScreen),
            name: NSWindow.didExitFullScreenNotification,
            object: window
        )
        center.addObserver(
            self,
            selector: #selector(handleWindowDidResize),
            name: NSWindow.didResizeNotification,
            object: window
        )

        if kind == .main {
            observeRunLoop()
        }
        placeWindowButtons()
        installTrafficLightOverlay()

        // The toolbar and the titlebar accessory view controller are attached
        // lazily, which can rebuild the titlebar view hierarchy after this method
        // has returned. Both calls are idempotent, so simply run them once more
        // after the current run loop turn.
        DispatchQueue.main.async { [weak self] in
            self?.placeWindowButtons()
            self?.installTrafficLightOverlay()
        }
    }

    /// Moves the project window's standard buttons so their centre sits
    /// `buttonMidY` below the window's top edge; x stays where AppKit put it.
    ///
    /// Idempotent: a button within 0.5 pt of the target is left alone, so the
    /// frame change a move posts ends at the next call. In full screen, and for a
    /// button AppKit moved into another window (the full-screen reveal bar), AppKit
    /// owns the position.
    private func placeWindowButtons() {
        placementPending = false
        guard kind == .main, let midY = buttonMidY, let window = self.window else { return }

        let buttons = [
            window.standardWindowButton(.closeButton),
            window.standardWindowButton(.miniaturizeButton),
            window.standardWindowButton(.zoomButton),
        ].compactMap { $0 }
        observeFrames(of: buttons)

        guard !window.styleMask.contains(.fullScreen) else { return }
        // Window coordinates have their origin bottom left.
        let targetMidY = window.frame.height - midY
        // The container keeps AppKit's hover area for the symbols on the buttons (see the class doc).
        if let container = buttons.first(where: { $0.window === window })?.superview?.superview {
            let frame = NSRect(
                x: container.frame.minX, y: window.frame.height - midY * 2,
                width: container.frame.width, height: midY * 2)
            if container.frame != frame {
                container.frame = frame
            }
        }
        for button in buttons where !button.isHidden && button.window === window {
            guard let host = button.superview else { continue }
            let dy = targetMidY - button.convert(button.bounds, to: nil).midY
            guard abs(dy) > 0.5 else { continue }
            button.setFrameOrigin(
                NSPoint(x: button.frame.minX, y: button.frame.minY + (host.isFlipped ? -dy : dy)))
        }
    }

    /// Re-applies the move whenever AppKit lays a button out again; observes the
    /// current buttons only, so replaced ones are dropped.
    ///
    /// The observer only marks the placement pending: a move inside the button's
    /// own frame notification is dropped by AppKit, which then lays the titlebar
    /// out again. The overlay's next layout pass or the run-loop observer moves it.
    private func observeFrames(of buttons: [NSButton]) {
        guard buttons.count != placedButtons.count || !zip(buttons, placedButtons).allSatisfy({ $0 === $1 })
        else { return }

        buttonFrameObservers.forEach { NotificationCenter.default.removeObserver($0) }
        placedButtons = buttons
        buttonFrameObservers = buttons.map { button in
            button.postsFrameChangedNotifications = true
            return NotificationCenter.default.addObserver(
                forName: NSView.frameDidChangeNotification,
                object: button,
                queue: nil
            ) { [weak self] _ in
                self?.placementPending = true
                self?.trafficLightOverlay?.needsLayout = true
            }
        }
    }

    /// Places pending buttons on every main run-loop turn, just before Core
    /// Animation commits (order 2_000_000), so a frame AppKit set back outside a
    /// layout pass is corrected before it reaches the screen.
    private func observeRunLoop() {
        let observer = CFRunLoopObserverCreateWithHandler(
            nil, CFRunLoopActivity.beforeWaiting.rawValue, true, 1_999_999
        ) { [weak self] _, _ in
            guard let self = self, self.placementPending else { return }
            self.placeWindowButtons()
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
        placementObserver = observer
    }

    /// Creates - or re-attaches - the overlay that paints the resting state of the
    /// window control buttons.
    ///
    /// AppKit owns the titlebar view hierarchy and is free to rebuild it (when the
    /// toolbar attaches, when the style mask changes or when the window leaves
    /// fullscreen), which can move the standard window buttons into a fresh
    /// superview or replace them outright. This method is therefore idempotent: it
    /// reuses the existing overlay as long as it is still attached to the current
    /// buttons and only rebuilds it otherwise, so it can safely be called from
    /// several notifications without piling up overlays or tracking areas.
    private func installTrafficLightOverlay() {
        guard let window = self.window else { return }

        let buttons = [
            window.standardWindowButton(.closeButton),
            window.standardWindowButton(.miniaturizeButton),
            window.standardWindowButton(.zoomButton),
        ].compactMap { $0 }

        // A titlebar rebuild shows the buttons again, so an alert hides them on every pass that re-attaches the overlay.
        if kind == .alert {
            buttons.forEach { $0.isHidden = true }
            return
        }
        guard !buttons.isEmpty, let host = buttons[0].superview else { return }

        if let overlay = trafficLightOverlay {
            if overlay.superview === host, overlay.tracks(buttons) {
                // Only re-stack when AppKit put something on top of the overlay -
                // re-adding an existing subview would needlessly tear down and
                // rebuild its tracking area.
                if host.subviews.last !== overlay {
                    host.addSubview(overlay, positioned: .above, relativeTo: nil)
                }
                overlay.syncGeometry()
                // A titlebar rebuild resets the buttons to full opacity, so push the
                // resting state back onto them instead of assuming it survived.
                overlay.reassertState()
                return
            }
            // Hand the old buttons back before dropping the overlay that owns their
            // transparency, so they cannot be orphaned invisible.
            overlay.restoreButtons()
            overlay.removeFromSuperview()
            trafficLightOverlay = nil
        }

        let overlay = TrafficLightOverlayView(buttons: buttons)
        overlay.onLayout = { [weak self] in self?.placeWindowButtons() }
        // Stack the overlay above every existing titlebar subview so that it covers
        // the buttons. It never becomes the hit-test result, so the buttons keep
        // receiving all mouse events.
        host.addSubview(overlay, positioned: .above, relativeTo: nil)
        overlay.syncGeometry()
        overlay.setSuppressed(window.styleMask.contains(.fullScreen))
        overlay.reassertState()
        trafficLightOverlay = overlay
    }

    /// Re-attaches the overlay when the window becomes key, because a preceding
    /// titlebar rebuild may have orphaned it
    @objc private func handleWindowDidBecomeKey(_ notification: Notification) {
        placeWindowButtons()
        installTrafficLightOverlay()
    }

    /// Hides the overlay before the fullscreen transition starts so it cannot
    /// interfere with the fullscreen titlebar, and hides the empty toolbar: macOS
    /// keeps a window's toolbar on screen in full screen (a 66 pt bar over the
    /// Flutter content), unless the app asks for `.autoHideToolbar`, which needs
    /// the window delegate the engine owns.
    /// Schedules the entry's failure check, which restores the window as an exit does.
    @objc private func handleWindowWillEnterFullScreen(_ notification: Notification) {
        trafficLightOverlay?.setSuppressed(true)
        window?.toolbar?.isVisible = false
        failedEntryCheck?.cancel()
        let check = DispatchWorkItem { [weak self] in
            guard let self, let window = self.window, !window.styleMask.contains(.fullScreen) else { return }
            self.failedEntryCheck = nil
            self.restoreAfterFullScreen()
        }
        failedEntryCheck = check
        DispatchQueue.main.asyncAfter(deadline: .now() + fullScreenEntryTimeout, execute: check)
    }

    /// The entry arrived: no failure check. Hides the toolbar and the overlay again, because a slow entry can arrive
    /// after the failure check has restored them.
    @objc private func handleWindowDidEnterFullScreen(_ notification: Notification) {
        failedEntryCheck?.cancel()
        failedEntryCheck = nil
        trafficLightOverlay?.setSuppressed(true)
        window?.toolbar?.isVisible = false
    }

    /// Ends the entry's failure check and restores the window after leaving full screen.
    @objc private func handleWindowDidExitFullScreen(_ notification: Notification) {
        failedEntryCheck?.cancel()
        failedEntryCheck = nil
        restoreAfterFullScreen()
    }

    /// Shows the toolbar again, then re-attaches and shows the overlay after
    /// leaving fullscreen (or failing to enter it), where AppKit has rebuilt the titlebar
    private func restoreAfterFullScreen() {
        window?.toolbar?.isVisible = true
        placeWindowButtons()
        installTrafficLightOverlay()
        trafficLightOverlay?.setSuppressed(false)
    }

    // Window resize event handler
    @objc private func handleWindowDidResize(_ notification: Notification) {
        placeWindowButtons()
        trafficLightOverlay?.syncGeometry()
    }
}

/// Click-through overlay that paints the resting state of the three standard window
/// buttons (close, minimize, zoom): a 1 pt ring in the theme's `--tl-ring` with a
/// fully transparent interior, so whatever the window paints underneath shows
/// through it - a deliberate deviation from the system (decision 16.5).
///
/// The view is a *sibling* of the buttons, stacked above them inside the titlebar.
/// It never returns itself from `hitTest(_:)`, so the real buttons keep every bit of
/// their native behaviour - glyph rollover, clicks and the zoom button's fullscreen
/// and tiling menu.
///
/// Because the ring interior is transparent, the native colored circles must not be
/// visible underneath it at rest. They are therefore faded out via `alphaValue`, down
/// to `restingButtonAlpha` and never to 0: AppKit ignores an accessibility press and
/// `performClick(_:)` on a fully transparent button. `isHidden` is no way either: a
/// hidden view drops out of hit testing and out of the accessibility tree.
///
/// Hovering anywhere over the cluster cross fades the whole group at once (group
/// semantics, like macOS itself): the rings fade out while the native buttons fade
/// in. A single tracking area spanning the whole cluster provides that.
///
/// An earlier revision painted an opaque, theme colored disc behind each ring to
/// hide the native color. That could never line up: the Flutter UI paints its own
/// theme derived titlebar background, so a disc matching the *system* light/dark
/// palette clashed with it. A transparent interior sidesteps the problem entirely.
///
/// The ring colour is the `TrafficLightRing` colour set (night and paper). A
/// `CGColor` does not follow appearance changes, so the overlay resolves the named
/// colour in its effective appearance - which follows the app theme through
/// `setWindowAppearance` - on attach and on every appearance change.
final class TrafficLightOverlayView: NSView {
    /// Stroke width of a single ring in points.
    ///
    /// The ring *diameter* is deliberately not a constant: the native traffic light
    /// size varies by macOS version, so it is derived from the button geometry in
    /// `syncGeometry()`.
    private static let ringLineWidth: CGFloat = 1.0

    /// The native buttons' opacity at rest: above 0, so they act on an accessibility
    /// press, and below half a step of an 8-bit colour channel (1/510), so no pixel
    /// changes colour.
    static let restingButtonAlpha: CGFloat = 0.001

    /// Duration of the cross fade between the rings and the native buttons on hover
    private static let hoverAnimationDuration: CFTimeInterval = 0.1

    /// The standard window buttons this overlay is painted on top of
    private let buttons: [NSButton]

    /// Stroke only rings, one per button. A single layer is enough: all rings share
    /// their color and are shown and hidden as a group.
    private let ringLayer = CAShapeLayer()

    /// The tracking area covering the whole button cluster.
    /// Recreated by `updateTrackingAreas()`, never accumulated.
    private var clusterTrackingArea: NSTrackingArea?

    /// Observer tokens that keep the overlay aligned with the buttons
    private var frameObservers: [NSObjectProtocol] = []

    /// `true` while the pointer is inside the button cluster
    private var isHovered = false

    /// `true` while the rings must stay hidden regardless of hover (fullscreen)
    private var isSuppressed = false

    /// Runs after each layout pass of the overlay: the chrome places the buttons
    /// there, outside their own frame notifications.
    var onLayout: (() -> Void)?

    /// `true` while the native buttons are the visible representation of the
    /// cluster, i.e. on hover and while suppressed
    private var revealsNativeButtons: Bool {
        return isHovered || isSuppressed
    }

    /// Creates an overlay for the given standard window buttons
    /// - Parameter buttons: The standard window buttons to cover. They must all
    ///   share the same superview, which is the case for the traffic light cluster.
    init(buttons: [NSButton]) {
        self.buttons = buttons
        super.init(frame: .zero)

        // Do not let AppKit resize the overlay behind our back: `syncGeometry()` is
        // the single place that positions it.
        autoresizingMask = []

        // Ring only: the interior stays transparent so the window's own background
        // shows through. The stroke colour is set on attach (`syncRingColor()`).
        ringLayer.lineWidth = Self.ringLineWidth
        ringLayer.fillColor = nil

        // Layer hosting view: the layer belongs to us, so managing its sublayers is
        // legal - unlike doing the same to the system buttons.
        let hostLayer = CALayer()
        hostLayer.addSublayer(ringLayer)
        self.layer = hostLayer
        self.wantsLayer = true

        // The ring's outer edge sits exactly on the overlay bounds, so keep its
        // antialiased rim from being clipped. `false` is the default, set it
        // explicitly.
        hostLayer.masksToBounds = false
        ringLayer.masksToBounds = false

        observeButtonFrames()

        // Establish the resting state immediately: rings visible, native buttons at
        // their resting opacity.
        applyState(animated: false)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        frameObservers.forEach { NotificationCenter.default.removeObserver($0) }

        // Safety net: this overlay owns the buttons' transparency, so it must never
        // go away while leaving them invisible.
        restoreButtons()
    }

    // MARK: - Event transparency

    /// Never becomes the hit-test result so that all mouse events reach the real
    /// window buttons underneath
    override func hitTest(_ point: NSPoint) -> NSView? {
        return nil
    }

    override func layout() {
        super.layout()
        onLayout?()
    }

    override var acceptsFirstResponder: Bool {
        return false
    }

    override var mouseDownCanMoveWindow: Bool {
        return false
    }

    // MARK: - Geometry

    /// Aligns the overlay with the current button frames.
    ///
    /// The overlay spans the union of the button frames, which is exactly the region
    /// the hover tracking area has to cover, and draws one centered ring per visible
    /// button.
    func syncGeometry() {
        guard let host = superview else { return }

        let visibleButtons = buttons.filter { !$0.isHidden }
        guard let first = visibleButtons.first else {
            ringLayer.path = nil
            return
        }

        let clusterFrame = visibleButtons.dropFirst().reduce(first.frame) {
            $0.union($1.frame)
        }
        if frame != clusterFrame {
            frame = clusterFrame
        }

        // Layer geometry must not animate while it follows the buttons
        CATransaction.begin()
        CATransaction.setDisableActions(true)

        ringLayer.frame = bounds

        let ringPath = CGMutablePath()
        for button in visibleButtons {
            // `convert(_:from:)` keeps this correct no matter whether the titlebar
            // view uses flipped coordinates
            let buttonRect = convert(button.frame, from: host)

            // Size the ring from the button instead of hardcoding a diameter: the
            // native traffic lights are drawn larger on newer macOS versions than the
            // 12 pt this used to assume. The stroke is centered on the path, so
            // subtracting the line width puts the ring's *outer* edge exactly on the
            // button's shorter side - which is what makes the ring and the native
            // circle line up during the hover cross fade.
            let nativeDiameter = min(buttonRect.width, buttonRect.height)
            let ringDiameter = nativeDiameter - Self.ringLineWidth
            guard ringDiameter > 0 else { continue }

            ringPath.addEllipse(
                in: Self.circle(ofDiameter: ringDiameter, centeredIn: buttonRect))
        }
        ringLayer.path = ringPath

        CATransaction.commit()
    }

    /// - Parameters:
    ///   - diameter: The diameter of the circle in points
    ///   - rect: The rect to center the circle in
    /// - Returns: The bounding rect of a circle of `diameter` centered in `rect`
    private static func circle(ofDiameter diameter: CGFloat, centeredIn rect: CGRect)
        -> CGRect
    {
        return CGRect(
            x: rect.midX - diameter / 2,
            y: rect.midY - diameter / 2,
            width: diameter,
            height: diameter
        )
    }

    /// - Parameter candidates: The standard window buttons to compare against
    /// - Returns: `true` when this overlay was built for exactly these button
    ///   instances, i.e. when AppKit has not replaced them in the meantime
    func tracks(_ candidates: [NSButton]) -> Bool {
        guard candidates.count == buttons.count else { return false }
        return zip(buttons, candidates).allSatisfy { $0 === $1 }
    }

    override func viewDidMoveToSuperview() {
        super.viewDidMoveToSuperview()

        if superview != nil {
            syncGeometry()
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()

        if window != nil {
            // Do not rely on AppKit invoking this on its own before the first
            // hover; `updateTrackingAreas()` replaces the area instead of adding
            // another one, so calling it explicitly is safe.
            updateTrackingAreas()

            // AppKit does not reliably call `viewDidChangeBackingProperties()` on
            // the initial attach, so sync the scale here as well.
            syncContentsScale()

            syncRingColor()
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()

        syncRingColor()
    }

    /// Resolves the `TrafficLightRing` colour set in the overlay's effective
    /// appearance and strokes the rings with it, without an implicit animation.
    private func syncRingColor() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            ringLayer.strokeColor = NSColor(named: "TrafficLightRing")?.cgColor
            CATransaction.commit()
        }
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()

        syncContentsScale()
    }

    /// Matches the ring layer's `contentsScale` to the screen the window is on.
    ///
    /// A layer hosting view does not get its sublayers' `contentsScale` updated for
    /// free; without this the rings would be rasterized at 1x on Retina.
    private func syncContentsScale() {
        guard let scale = window?.backingScaleFactor else { return }

        layer?.contentsScale = scale
        ringLayer.contentsScale = scale
    }

    /// Keeps the overlay glued to the buttons if AppKit moves or resizes them, for
    /// example when the titlebar height changes
    private func observeButtonFrames() {
        frameObservers = buttons.map { button in
            // Defaults to `true` for `NSView`, set explicitly to be safe
            button.postsFrameChangedNotifications = true
            return NotificationCenter.default.addObserver(
                forName: NSView.frameDidChangeNotification,
                object: button,
                queue: nil
            ) { [weak self] _ in
                self?.syncGeometry()
            }
        }
    }

    // MARK: - Hover

    override func updateTrackingAreas() {
        super.updateTrackingAreas()

        if let existing = clusterTrackingArea {
            removeTrackingArea(existing)
            clusterTrackingArea = nil
        }

        // `.inVisibleRect` makes AppKit keep the tracked region in sync with the
        // view, `.activeAlways` makes hovering work while the window is not key.
        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        clusterTrackingArea = area

        // A fresh tracking area does not report a pointer that is already inside it,
        // so resolve the current hover state explicitly and push it onto the rings
        // *and* the buttons. This prevents rings from staying hidden - or buttons
        // from staying invisible - after the overlay was re-attached mid hover.
        reassertState()
    }

    override func mouseEntered(with event: NSEvent) {
        setHovered(true, animated: true)
    }

    override func mouseExited(with event: NSEvent) {
        setHovered(false, animated: true)
    }

    /// Hides or shows the rings independently of the hover state.
    ///
    /// While suppressed the native buttons are handed back at full opacity: in
    /// fullscreen AppKit owns them inside the reveal bar.
    /// - Parameter suppressed: `true` while the window is in fullscreen
    func setSuppressed(_ suppressed: Bool) {
        guard suppressed != isSuppressed else { return }

        isSuppressed = suppressed
        applyState(animated: false)
    }

    /// - Parameters:
    ///   - hovered: `true` when the pointer is inside the button cluster
    ///   - animated: Whether the change should be cross faded
    private func setHovered(_ hovered: Bool, animated: Bool) {
        guard hovered != isHovered else { return }

        isHovered = hovered
        applyState(animated: animated)
    }

    // MARK: - Resting state

    /// Re-resolves the hover state from the current pointer position and re-applies
    /// it to the rings and the buttons, bypassing the change guards.
    ///
    /// Whenever AppKit rebuilds the titlebar it hands out *fresh* buttons at
    /// `alphaValue == 1`, so every install and re-attach path has to push the
    /// current state onto them again - otherwise the colored circles would pop back
    /// in and stay.
    func reassertState() {
        resolveHoverFromPointer()
        applyState(animated: false)
    }

    /// Restores the buttons to their native, fully visible state.
    ///
    /// Called before this overlay is discarded, so a replaced overlay cannot leave
    /// the buttons it used to own invisible.
    func restoreButtons() {
        buttons.forEach { $0.alphaValue = 1 }
    }

    /// Derives `isHovered` from where the pointer currently is, because a freshly
    /// created tracking area never reports a pointer that is already inside it
    private func resolveHoverFromPointer() {
        guard let window = self.window, window.isVisible else { return }

        let pointInView = convert(
            window.mouseLocationOutsideOfEventStream, from: nil)
        isHovered = bounds.contains(pointInView)
    }

    /// Applies the current hover and suppression state to both representations.
    ///
    /// The rings and the native buttons are exact opposites of each other, so this
    /// is a cross fade: whatever fades out, the other fades in over the same
    /// duration, which keeps the two circles visually locked together.
    /// - Parameter animated: Whether the change should be cross faded
    private func applyState(animated: Bool) {
        let showsNative = revealsNativeButtons
        let ringOpacity: Float = showsNative ? 0.0 : 1.0
        let buttonAlpha: CGFloat = showsNative ? 1.0 : Self.restingButtonAlpha

        CATransaction.begin()
        CATransaction.setDisableActions(!animated)
        if animated {
            CATransaction.setAnimationDuration(Self.hoverAnimationDuration)
        }
        ringLayer.opacity = ringOpacity
        CATransaction.commit()

        if animated {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = Self.hoverAnimationDuration
                buttons.forEach { $0.animator().alphaValue = buttonAlpha }
            }
        } else {
            buttons.forEach { $0.alphaValue = buttonAlpha }
        }
    }
}

/// Custom titlebar accessory controller that creates a full-width interactive area
/// in the window's titlebar. This prevents window dragging in specific regions while
/// maintaining a clean, invisible appearance. We need this because Flutter UI elements
/// are placed in the toolbar area and the native window dragging would interfere with
/// their interaction. Window dragging is instead handled by the Flutter application itself.
class TitlebarAccessoryController: NSTitlebarAccessoryViewController {
    override func loadView() {
        self.view = DragInterceptorView(frame: .zero)
    }
}

class DragInterceptorView: NSView {
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var acceptsFirstResponder: Bool {
        return false
    }

    override var mouseDownCanMoveWindow: Bool {
        return false
    }
}
