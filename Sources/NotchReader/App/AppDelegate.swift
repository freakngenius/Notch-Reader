import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    let options: LaunchOptions

    init(options: LaunchOptions) {
        self.options = options
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        MainMenu.install()
        AppController.shared.start(options: options)
    }

    func applicationWillTerminate(_ notification: Notification) {
        AppController.shared.shutdown()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        AppController.shared.openEditor()
        return false
    }
}
