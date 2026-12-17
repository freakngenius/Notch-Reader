// QA helper: post a global key press with modifiers, e.g. `swift Scripts/qa-key.swift ctrl+alt+p`.
import CoreGraphics
import Foundation

let keyCodes: [String: CGKeyCode] = ["p": 35, "r": 15, "m": 46, "h": 4, "e": 14, "]": 30, "[": 33, "=": 24, "-": 27, "down": 125, "up": 126]
guard CommandLine.arguments.count > 1 else { print("usage: qa-key.swift ctrl+alt+p"); exit(1) }
let parts = CommandLine.arguments[1].lowercased().split(separator: "+").map(String.init)
var flags: CGEventFlags = []
var key: CGKeyCode?
for p in parts {
    switch p {
    case "ctrl", "control": flags.insert(.maskControl)
    case "alt", "opt", "option": flags.insert(.maskAlternate)
    case "cmd", "command": flags.insert(.maskCommand)
    case "shift": flags.insert(.maskShift)
    default: key = keyCodes[p]
    }
}
guard let code = key else { print("unknown key"); exit(1) }
// Arrow keys are function keys on real keyboards.
if code == 125 || code == 126 { flags.insert(.maskSecondaryFn); flags.insert(.maskNumericPad) }
let src = CGEventSource(stateID: .hidSystemState)
let down = CGEvent(keyboardEventSource: src, virtualKey: code, keyDown: true)!
let up = CGEvent(keyboardEventSource: src, virtualKey: code, keyDown: false)!
down.flags = flags; up.flags = flags
down.post(tap: .cghidEventTap); usleep(40_000); up.post(tap: .cghidEventTap)
print("posted \(CommandLine.arguments[1])")
