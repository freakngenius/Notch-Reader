import AppKit
import SwiftUI
import Combine
import NotchReaderCore

/// Microphone level (0…1), published separately so the glow can redraw without touching the text.
final class VoiceLevelModel: ObservableObject {
    @Published var level: Double = 0
}

/// Everything the notch view needs besides the Player: layout, style, hover state and actions.
final class NotchViewModel: ObservableObject {
    @Published var layout = PanelLayout(frame: .zero, notchHeight: 0, textArea: .zero, hasNotch: true, hoverHeight: 0)
    @Published var expanded = false
    @Published var hovered = false
    @Published var font: NSFont = NSFont.monospacedSystemFont(ofSize: 20, weight: .regular)
    @Published var lineHeight: CGFloat = 29
    @Published var visibleLines = 3
    @Published var anchorIndex = 1
    @Published var cornerRadius: CGFloat = 20
    @Published var glowEnabled = true
    @Published var glowColor: Color = Color(nsColor: NSColor(hex: "#3B6CFF")!)
    @Published var scriptTitle = ""
    @Published var mode: FollowMode = .wordTracking
    @Published var trackingMotion: TrackingMotion = .smooth
    @Published var scrollSpeed: Double = 1.0
    @Published var fontSize: Double = 20
    /// One-line notice shown in the hover strip (for example, speech recognition denied).
    @Published var notice: String? = nil
    @Published var noticeAction: (() -> Void)? = nil

    /// Word-tracking moves animate (short ease for steps, longer glide for smooth);
    /// speak-to-scroll moves every frame without animation.
    var offsetAnimation: Animation? {
        guard mode == .wordTracking else { return nil }
        return trackingMotion == .smooth ? .easeInOut(duration: 0.55) : .easeOut(duration: 0.25)
    }

    // Actions wired by AppController.
    var onTogglePlay: () -> Void = {}
    var onRestart: () -> Void = {}
    var onSpeed: (Double) -> Void = { _ in }
    var onFontSize: (Double) -> Void = { _ in }
    var onToggleMode: () -> Void = {}
    var onMinimize: () -> Void = {}
}
