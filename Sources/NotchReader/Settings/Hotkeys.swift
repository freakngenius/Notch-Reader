import AppKit
import KeyboardShortcuts

extension KeyboardShortcuts.Name {
    static let playPause = Self("playPause", default: .init(.p, modifiers: [.control, .option]))
    static let restart = Self("restart", default: .init(.r, modifiers: [.control, .option]))
    static let speedUp = Self("speedUp", default: .init(.rightBracket, modifiers: [.control, .option]))
    static let speedDown = Self("speedDown", default: .init(.leftBracket, modifiers: [.control, .option]))
    static let textBigger = Self("textBigger", default: .init(.equal, modifiers: [.control, .option]))
    static let textSmaller = Self("textSmaller", default: .init(.minus, modifiers: [.control, .option]))
    static let nextLine = Self("nextLine", default: .init(.downArrow, modifiers: [.control, .option]))
    static let previousLine = Self("previousLine", default: .init(.upArrow, modifiers: [.control, .option]))
    static let toggleMode = Self("toggleMode", default: .init(.m, modifiers: [.control, .option]))
    static let togglePanel = Self("togglePanel", default: .init(.h, modifiers: [.control, .option]))
    static let openEditor = Self("openEditor", default: .init(.e, modifiers: [.control, .option]))
}

struct HotkeyAction: Identifiable {
    let name: KeyboardShortcuts.Name
    let title: String
    var id: String { name.rawValue }
}

/// Global hotkeys (work while any app is frontmost). All rebindable in Settings › Hotkeys.
@MainActor
enum Hotkeys {
    static let all: [HotkeyAction] = [
        HotkeyAction(name: .playPause, title: "Play / Pause"),
        HotkeyAction(name: .restart, title: "Restart from top"),
        HotkeyAction(name: .speedUp, title: "Speed up"),
        HotkeyAction(name: .speedDown, title: "Speed down"),
        HotkeyAction(name: .textBigger, title: "Text bigger"),
        HotkeyAction(name: .textSmaller, title: "Text smaller"),
        HotkeyAction(name: .nextLine, title: "Next line"),
        HotkeyAction(name: .previousLine, title: "Previous line"),
        HotkeyAction(name: .toggleMode, title: "Toggle follow mode"),
        HotkeyAction(name: .togglePanel, title: "Show / hide panel"),
        HotkeyAction(name: .openEditor, title: "Open editor"),
    ]

    static func register(app: AppController) {
        KeyboardShortcuts.onKeyDown(for: .playPause) { app.togglePlay() }
        KeyboardShortcuts.onKeyDown(for: .restart) { app.restart() }
        KeyboardShortcuts.onKeyDown(for: .speedUp) { app.changeSpeed(0.1) }
        KeyboardShortcuts.onKeyDown(for: .speedDown) { app.changeSpeed(-0.1) }
        KeyboardShortcuts.onKeyDown(for: .textBigger) { app.changeFontSize(1) }
        KeyboardShortcuts.onKeyDown(for: .textSmaller) { app.changeFontSize(-1) }
        KeyboardShortcuts.onKeyDown(for: .nextLine) { app.nudge(1) }
        KeyboardShortcuts.onKeyDown(for: .previousLine) { app.nudge(-1) }
        KeyboardShortcuts.onKeyDown(for: .toggleMode) { app.toggleMode() }
        KeyboardShortcuts.onKeyDown(for: .togglePanel) { app.togglePanelHidden() }
        KeyboardShortcuts.onKeyDown(for: .openEditor) { app.openEditor() }
    }

    /// Human-readable current binding, for the README/QA and menu.
    static func describe(_ name: KeyboardShortcuts.Name) -> String {
        name.shortcut?.description ?? "—"
    }
}
