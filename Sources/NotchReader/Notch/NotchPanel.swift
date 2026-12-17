import AppKit
import SwiftUI
import Combine
import NotchReaderCore

/// Borderless, non-activating, always-on-top panel that extends the notch downward.
final class NotchPanel: NSPanel {
    init(captureVisible: Bool) {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)) + 1)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        ignoresMouseEvents = true
        isMovable = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        // Excluded from screen capture and screen share unless QA asks otherwise.
        sharingType = captureVisible ? .readOnly : .none
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Hosting view that accepts the first click so hover controls work without activating the app.
final class NotchHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Owns the panel, computes its geometry, and manages hover.
@MainActor
final class NotchPanelController {
    let panel: NotchPanel
    let model: NotchViewModel
    let player: Player
    let voice: VoiceLevelModel
    private(set) var info: NotchInfo
    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var leaveTimer: Timer?
    private var pollTimer: Timer?
    private var forceHover = false
    private var cancellables = Set<AnyCancellable>()

    init(model: NotchViewModel, player: Player, voice: VoiceLevelModel, captureVisible: Bool, forceHover: Bool) {
        self.model = model
        self.player = player
        self.voice = voice
        self.forceHover = forceHover
        panel = NotchPanel(captureVisible: captureVisible)
        info = NotchPanelController.detectNotch()
        let root = NotchView(model: model, player: player, voice: voice)
        let hosting = NotchHostingView(rootView: root)
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = NSColor.clear.cgColor
        panel.contentView = hosting
        if forceHover { model.hovered = true }

        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.screenChanged() }
            .store(in: &cancellables)
        installMouseMonitors()
        relayout()
        panel.orderFrontRegardless()
    }

    // MARK: - Geometry

    /// Prefers the built-in display with a notch; otherwise the primary display (pill mode).
    static var forcePill = false

    static func detectNotch() -> NotchInfo {
        let screens = NSScreen.screens
        let notched = forcePill ? nil : screens.first { $0.auxiliaryTopLeftArea != nil && $0.auxiliaryTopRightArea != nil && $0.safeAreaInsets.top > 0 }
        let screen = notched ?? screens.first ?? NSScreen.main!
        let menuBar = screen.frame.maxY - screen.visibleFrame.maxY
        let info = NotchGeometry.notchInfo(screenFrame: screen.frame,
                                           auxLeft: notched.flatMap { $0.auxiliaryTopLeftArea },
                                           auxRight: notched.flatMap { $0.auxiliaryTopRightArea },
                                           safeTop: screen.safeAreaInsets.top,
                                           menuBarHeight: menuBar)
        Log.v("notch: screen=\(screen.frame) hasNotch=\(info.hasNotch) width=\(info.notchWidth) height=\(info.notchHeight) centerX=\(info.notchCenterX) menuBar=\(menuBar)")
        return info
    }

    var innerWidth: CGFloat {
        NotchGeometry.innerWidth(notchWidth: info.notchWidth, sideExtension: sideExtension)
    }

    var sideExtension: CGFloat = 110

    func screenChanged() {
        info = NotchPanelController.detectNotch()
        relayout()
        onGeometryChanged?()
    }

    /// Called after the inner width may have changed so the document can be re-wrapped.
    var onGeometryChanged: (() -> Void)?

    func relayout() {
        let collapsed = !model.expanded
        let hover: CGFloat = (model.hovered && model.expanded) ? NotchGeometry.hoverStripHeight : 0
        let layout = NotchGeometry.panelLayout(info: info, sideExtension: sideExtension, visibleLines: model.visibleLines,
                                               lineHeight: model.lineHeight, hoverHeight: hover, collapsed: collapsed)
        model.layout = layout
        if !info.hasNotch && collapsed {
            panel.orderOut(nil)
            return
        }
        panel.setFrame(layout.frame, display: true)
        if !panel.isVisible { panel.orderFrontRegardless() }
        Log.v("relayout: frame=\(layout.frame) collapsed=\(collapsed) hover=\(hover)")
    }

    // MARK: - Hover

    /// Global mouse monitors only deliver events when the app has Input Monitoring access, so
    /// a light 10 Hz poll of the cursor position runs while the panel is expanded as the
    /// permission-free path. Both feed the same handler.
    private func updatePolling() {
        let want = model.expanded && !forceHover
        if want, pollTimer == nil {
            pollTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.mouseMoved() }
            }
            pollTimer?.tolerance = 0.03
        } else if !want {
            pollTimer?.invalidate()
            pollTimer = nil
        }
    }

    private func installMouseMonitors() {
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self] _ in
            self?.mouseMoved()
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged, .mouseExited]) { [weak self] event in
            self?.mouseMoved()
            return event
        }
    }

    private func mouseMoved() {
        guard model.expanded, !forceHover else { return }
        let inside = panel.frame.contains(NSEvent.mouseLocation)
        if inside {
            leaveTimer?.invalidate()
            leaveTimer = nil
            if !model.hovered {
                model.hovered = true
                panel.ignoresMouseEvents = false
                relayout()
            }
        } else if model.hovered, leaveTimer == nil {
            leaveTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: false) { [weak self] _ in
                Task { @MainActor in self?.endHover() }
            }
        }
    }

    private func endHover() {
        leaveTimer = nil
        guard !forceHover else { return }
        if panel.frame.contains(NSEvent.mouseLocation) { return }
        model.hovered = false
        panel.ignoresMouseEvents = true
        relayout()
    }

    func setExpanded(_ expanded: Bool) {
        guard model.expanded != expanded else { return }
        model.expanded = expanded
        updatePolling()
        if !expanded && !forceHover {
            model.hovered = false
            panel.ignoresMouseEvents = true
        }
        relayout()
    }
}
