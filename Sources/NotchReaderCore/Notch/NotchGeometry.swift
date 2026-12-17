import Foundation
import CoreGraphics

/// What we know about the display the panel lives on.
public struct NotchInfo: Equatable {
    public var screenFrame: CGRect
    public var hasNotch: Bool
    public var notchWidth: CGFloat
    /// Height of the physical notch (0 when there is none).
    public var notchHeight: CGFloat
    public var notchCenterX: CGFloat
    public var menuBarHeight: CGFloat

    public init(screenFrame: CGRect, hasNotch: Bool, notchWidth: CGFloat, notchHeight: CGFloat, notchCenterX: CGFloat, menuBarHeight: CGFloat) {
        self.screenFrame = screenFrame
        self.hasNotch = hasNotch
        self.notchWidth = notchWidth
        self.notchHeight = notchHeight
        self.notchCenterX = notchCenterX
        self.menuBarHeight = menuBarHeight
    }
}

/// Where the panel goes and where the text sits inside it.
public struct PanelLayout: Equatable {
    /// Window frame in AppKit screen coordinates (origin bottom-left).
    public var frame: CGRect
    /// Black region at the top of the panel covering the physical notch (0 in pill mode).
    public var notchHeight: CGFloat
    /// Text area in panel-local coordinates with origin at the top-left (SwiftUI space).
    public var textArea: CGRect
    public var hasNotch: Bool
    public var hoverHeight: CGFloat

    public init(frame: CGRect, notchHeight: CGFloat, textArea: CGRect, hasNotch: Bool, hoverHeight: CGFloat) {
        self.frame = frame
        self.notchHeight = notchHeight
        self.textArea = textArea
        self.hasNotch = hasNotch
        self.hoverHeight = hoverHeight
    }
}

public enum NotchGeometry {
    /// Width used for the pill when the display has no notch.
    public static let nominalNotchWidth: CGFloat = 200
    /// Vertical padding around the text area (total).
    public static let textPadding: CGFloat = 16
    public static let horizontalPadding: CGFloat = 24
    /// Gap between the menu bar and the pill.
    public static let pillGap: CGFloat = 6
    public static let hoverStripHeight: CGFloat = 34

    public static func lineHeight(fontSize: CGFloat) -> CGFloat {
        (fontSize * 1.45).rounded()
    }

    public static func notchInfo(screenFrame: CGRect, auxLeft: CGRect?, auxRight: CGRect?, safeTop: CGFloat, menuBarHeight: CGFloat) -> NotchInfo {
        if let l = auxLeft, let r = auxRight, safeTop > 0 {
            let width = screenFrame.width - l.width - r.width
            return NotchInfo(screenFrame: screenFrame, hasNotch: true, notchWidth: width, notchHeight: safeTop,
                             notchCenterX: screenFrame.minX + l.width + width / 2, menuBarHeight: menuBarHeight)
        }
        return NotchInfo(screenFrame: screenFrame, hasNotch: false, notchWidth: nominalNotchWidth, notchHeight: 0,
                         notchCenterX: screenFrame.midX, menuBarHeight: menuBarHeight)
    }

    public static func innerWidth(notchWidth: CGFloat, sideExtension: CGFloat) -> CGFloat {
        notchWidth + 2 * sideExtension - 2 * horizontalPadding
    }

    public static func panelLayout(info: NotchInfo, sideExtension: CGFloat, visibleLines: Int, lineHeight: CGFloat, hoverHeight: CGFloat, collapsed: Bool) -> PanelLayout {
        let top = info.hasNotch ? info.screenFrame.maxY : info.screenFrame.maxY - info.menuBarHeight - pillGap
        if collapsed {
            if info.hasNotch {
                let frame = CGRect(x: info.notchCenterX - info.notchWidth / 2, y: top - info.notchHeight,
                                   width: info.notchWidth, height: info.notchHeight)
                return PanelLayout(frame: frame, notchHeight: info.notchHeight, textArea: .zero, hasNotch: true, hoverHeight: 0)
            }
            return PanelLayout(frame: CGRect(x: info.notchCenterX, y: top, width: 0, height: 0), notchHeight: 0,
                               textArea: .zero, hasNotch: false, hoverHeight: 0)
        }
        let width = info.notchWidth + 2 * sideExtension
        let textHeight = CGFloat(visibleLines) * lineHeight + textPadding
        let height = info.notchHeight + textHeight + hoverHeight
        let frame = CGRect(x: info.notchCenterX - width / 2, y: top - height, width: width, height: height)
        let textArea = CGRect(x: horizontalPadding, y: info.notchHeight, width: width - 2 * horizontalPadding, height: textHeight)
        return PanelLayout(frame: frame, notchHeight: info.notchHeight, textArea: textArea, hasNotch: info.hasNotch, hoverHeight: hoverHeight)
    }
}
