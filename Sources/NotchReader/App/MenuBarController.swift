import AppKit
import NotchReaderCore

/// Status item and its menu. Play/pause, recent scripts, editor, settings, quit.
@MainActor
final class MenuBarController: NSObject, NSMenuDelegate {
    private let item: NSStatusItem
    private let menu = NSMenu()
    private unowned let app: AppController
    static let autosaveName = "NotchStatusItem"

    init(app: AppController) {
        self.app = app
        // New status items land next to the notch, which the expanded panel covers. Ask for a
        // spot well to the right of the panel on first run; the user can ⌘-drag it afterwards.
        let positionKey = "NSStatusItem Preferred Position \(MenuBarController.autosaveName)"
        if UserDefaults.standard.object(forKey: positionKey) == nil {
            UserDefaults.standard.set(300.0, forKey: positionKey)
        }
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.autosaveName = MenuBarController.autosaveName
        super.init()
        menu.delegate = self
        item.menu = menu
        updateIcon(state: .idle)
    }

    func updateIcon(state: PlayerState) {
        item.button?.image = MenuBarController.icon(state: state)
        item.button?.toolTip = "Notch — \(state)"
    }

    /// Template icon: a screen outline with a notch tab; text lines when a script is loaded,
    /// a filled play triangle while playing.
    static func icon(state: PlayerState) -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { _ in
            NSColor.black.set()
            let screen = NSBezierPath(roundedRect: NSRect(x: 1.5, y: 2.5, width: 15, height: 12), xRadius: 2.5, yRadius: 2.5)
            screen.lineWidth = 1.5
            screen.stroke()
            NSBezierPath(roundedRect: NSRect(x: 6, y: 11.5, width: 6, height: 3), xRadius: 1, yRadius: 1).fill()
            switch state {
            case .idle:
                break
            case .playing:
                let tri = NSBezierPath()
                tri.move(to: NSPoint(x: 7, y: 5)); tri.line(to: NSPoint(x: 7, y: 10)); tri.line(to: NSPoint(x: 12, y: 7.5)); tri.close()
                tri.fill()
            case .loaded, .paused, .finished:
                NSBezierPath(rect: NSRect(x: 5, y: 8, width: 8, height: 1.5)).fill()
                NSBezierPath(rect: NSRect(x: 6, y: 5, width: 6, height: 1.5)).fill()
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let playing = app.player.state == .playing
        let hasDoc = app.player.document != nil
        let play = NSMenuItem(title: playing ? "Pause" : "Play", action: #selector(togglePlay), keyEquivalent: "")
        play.target = self
        play.isEnabled = hasDoc
        menu.addItem(play)
        let restart = NSMenuItem(title: "Restart from Top", action: #selector(restart), keyEquivalent: "")
        restart.target = self
        restart.isEnabled = hasDoc
        menu.addItem(restart)
        let mode = NSMenuItem(title: "Mode: \(app.settings.followMode.title)", action: #selector(toggleMode), keyEquivalent: "")
        mode.target = self
        menu.addItem(mode)
        let hide = NSMenuItem(title: app.settings.panelHidden ? "Show Panel" : "Hide Panel", action: #selector(togglePanel), keyEquivalent: "")
        hide.target = self
        menu.addItem(hide)
        menu.addItem(.separator())

        let recent = NSMenuItem(title: "Scripts", action: nil, keyEquivalent: "")
        let sub = NSMenu()
        let recents = app.recentScriptPaths()
        if recents.isEmpty {
            let none = NSMenuItem(title: "No recent scripts", action: nil, keyEquivalent: "")
            none.isEnabled = false
            sub.addItem(none)
        }
        for path in recents {
            let mi = NSMenuItem(title: (path as NSString).deletingPathExtension.components(separatedBy: "/").last ?? path, action: #selector(openRecent(_:)), keyEquivalent: "")
            mi.target = self
            mi.representedObject = path
            if path == app.currentScriptPath { mi.state = .on }
            sub.addItem(mi)
        }
        recent.submenu = sub
        menu.addItem(recent)
        menu.addItem(.separator())

        let editor = NSMenuItem(title: "Open Editor…", action: #selector(openEditor), keyEquivalent: "e")
        editor.target = self
        menu.addItem(editor)
        let settings = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit Notch", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
    }

    @objc private func togglePlay() { app.togglePlay() }
    @objc private func restart() { app.restart() }
    @objc private func toggleMode() { app.toggleMode() }
    @objc private func togglePanel() { app.togglePanelHidden() }
    @objc private func openEditor() { app.openEditor() }
    @objc private func openSettings() { app.openSettings() }
    @objc private func openRecent(_ sender: NSMenuItem) {
        if let path = sender.representedObject as? String { app.loadScript(atPath: path, andPlay: true) }
    }
    @objc private func quit() { NSApp.terminate(nil) }
}
