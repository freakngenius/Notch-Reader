// QA helper: move the mouse to a screen point (top-left origin, points) or read its position.
// Usage: swift Scripts/qa-mouse.swift move X Y   |   swift Scripts/qa-mouse.swift where
import CoreGraphics
import Foundation

let args = CommandLine.arguments
if args.count >= 4, args[1] == "move", let x = Double(args[2]), let y = Double(args[3]) {
    let p = CGPoint(x: x, y: y)
    if let e = CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: p, mouseButton: .left) {
        e.post(tap: .cghidEventTap)
        print("moved to \(p)")
    }
} else {
    let loc = CGEvent(source: nil)?.location ?? .zero
    print("mouse at \(loc)")
}
