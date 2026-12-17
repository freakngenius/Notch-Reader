import AppKit
import SwiftUI
import NotchReaderCore

enum FontResolver {
    static func nsFont(_ family: FontFamily, size: CGFloat) -> NSFont {
        switch family {
        case .sfMono:
            return NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
        case .menlo:
            return NSFont(name: "Menlo", size: size) ?? NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
        case .sfPro:
            return NSFont.systemFont(ofSize: size)
        case .newYork:
            let desc = NSFont.systemFont(ofSize: size).fontDescriptor.withDesign(.serif)
            return desc.flatMap { NSFont(descriptor: $0, size: size) } ?? NSFont.systemFont(ofSize: size)
        }
    }

    static func swiftUIFont(_ ns: NSFont) -> Font {
        Font(ns as CTFont)
    }
}

extension NSColor {
    convenience init?(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        self.init(srgbRed: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: 1)
    }

    var hexString: String {
        guard let c = usingColorSpace(.sRGB) else { return "#3B6CFF" }
        return String(format: "#%02X%02X%02X", Int(round(c.redComponent * 255)), Int(round(c.greenComponent * 255)), Int(round(c.blueComponent * 255)))
    }
}
