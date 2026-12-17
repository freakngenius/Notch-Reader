import AppKit

/// Notch has no Dock icon, so its main menu is never drawn. AppKit still sends every
/// ⌘-key press through `NSApp.mainMenu`, and that is the only route by which ⌘V, ⌘C, ⌘X,
/// ⌘A and ⌘Z reach a text view. With no main menu those shortcuts do nothing, so the app
/// installs a standard one even though nobody sees it.
@MainActor
enum MainMenu {
    private static let target = Target()

    static func install() {
        let main = NSMenu()

        let appMenu = NSMenu()
        let settings = NSMenuItem(title: "Settings…", action: #selector(Target.openSettings), keyEquivalent: ",")
        settings.target = target
        appMenu.addItem(settings)
        appMenu.addItem(.separator())
        appMenu.addItem(NSMenuItem(title: "Quit Notch", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        main.addItem(submenu(appMenu))

        let file = NSMenu(title: "File")
        file.addItem(NSMenuItem(title: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))
        main.addItem(submenu(file))

        let edit = NSMenu(title: "Edit")
        edit.addItem(NSMenuItem(title: "Undo", action: Selector(("undo:")), keyEquivalent: "z"))
        let redo = NSMenuItem(title: "Redo", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(redo)
        edit.addItem(.separator())
        edit.addItem(NSMenuItem(title: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x"))
        edit.addItem(NSMenuItem(title: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c"))
        edit.addItem(NSMenuItem(title: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v"))
        edit.addItem(NSMenuItem(title: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"))
        edit.addItem(.separator())
        edit.addItem(findItem("Find…", .showFindPanel, "f"))
        edit.addItem(findItem("Find Next", .next, "g"))
        let previous = findItem("Find Previous", .previous, "g")
        previous.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(previous)
        main.addItem(submenu(edit))

        NSApp.mainMenu = main
    }

    private static func submenu(_ menu: NSMenu) -> NSMenuItem {
        let item = NSMenuItem(title: menu.title, action: nil, keyEquivalent: "")
        item.submenu = menu
        return item
    }

    /// The editor's text view uses the find bar, which is driven by these tagged actions.
    private static func findItem(_ title: String, _ action: NSFindPanelAction, _ key: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: #selector(NSTextView.performFindPanelAction(_:)), keyEquivalent: key)
        item.tag = Int(action.rawValue)
        return item
    }

    private final class Target: NSObject {
        @MainActor @objc func openSettings() { AppController.shared.openSettings() }
    }
}
