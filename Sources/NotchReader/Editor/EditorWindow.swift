import AppKit
import SwiftUI
import NotchReaderCore

struct EditorRootView: View {
    @ObservedObject var model: EditorModel
    @ObservedObject var store: ScriptStore
    @ObservedObject var player: Player
    unowned let app: AppController

    var body: some View {
        NavigationSplitView {
            SidebarView(model: model, store: store, loadedPath: app.currentScriptPath) { file in
                app.sendToNotch(file: file, play: false)
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 240, max: 360)
        } detail: {
            EditorPane(model: model)
        }
        .toolbar {
            ToolbarItemGroup(placement: .navigation) {
                Button { model.newScript() } label: { Label("New", systemImage: "plus") }.help("New script")
                Button { app.changeFolder() } label: { Label("Change Folder", systemImage: "folder") }.help("Change scripts folder")
            }
            ToolbarItemGroup(placement: .primaryAction) {
                Button { app.sendCurrentEditorToNotch(play: false) } label: { Label("Send to Notch", systemImage: "rectangle.topthird.inset.filled") }
                    .help("Load this script in the notch")
                    .disabled(model.selectedFile == nil)
                Button { app.playFromEditor() } label: {
                    Label(player.state == .playing ? "Pause" : "Play", systemImage: player.state == .playing ? "pause.fill" : "play.fill")
                }
                .help("Play / Pause")
                .disabled(model.selectedFile == nil && player.document == nil)
                Button { app.openSettings() } label: { Label("Settings", systemImage: "gearshape") }.help("Settings")
            }
        }
        .frame(minWidth: 720, minHeight: 440)
    }
}

@MainActor
final class EditorWindowController: NSWindowController, NSWindowDelegate {
    private let model: EditorModel

    init(model: EditorModel, store: ScriptStore, player: Player, app: AppController) {
        self.model = model
        let root = EditorRootView(model: model, store: store, player: player, app: app)
        let host = NSHostingController(rootView: root)
        let window = NSWindow(contentViewController: host)
        window.title = "Notch"
        window.setContentSize(NSSize(width: 960, height: 600))
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.toolbarStyle = .unified
        window.setFrameAutosaveName("EditorWindow")
        window.isReleasedWhenClosed = false
        window.center()
        super.init(window: window)
        window.delegate = self
    }

    required init?(coder: NSCoder) { fatalError() }

    func show() {
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        Log.v("editor: windowWillClose")
        model.flushSave()
    }
    func windowDidResignKey(_ notification: Notification) { Log.v("editor: didResignKey visible=\(window?.isVisible ?? false)") }
    func windowDidBecomeKey(_ notification: Notification) { Log.v("editor: didBecomeKey") }
    func windowWillMiniaturize(_ notification: Notification) { Log.v("editor: willMiniaturize") }
    func windowDidChangeOcclusionState(_ notification: Notification) { Log.v("editor: occlusion=\(window?.occlusionState.rawValue ?? 0) visible=\(window?.isVisible ?? false)") }
}
