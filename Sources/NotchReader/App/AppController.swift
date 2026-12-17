import AppKit
import SwiftUI
import Combine
import ServiceManagement
import NotchReaderCore

/// Wires everything together: settings, player, panel, menu bar, voice pipeline, editor.
@MainActor
final class AppController {
    static let shared = AppController()

    private(set) var options = LaunchOptions()
    let settingsStore = SettingsStore()
    let player = Player()
    let voice = VoiceLevelModel()
    let notchModel = NotchViewModel()
    private(set) var notch: NotchPanelController!
    private(set) var menuBar: MenuBarController!
    private(set) var pipeline: VoicePipeline!
    private(set) var scriptStore: ScriptStore!
    private(set) var editorModel: EditorModel!
    private var editorWindow: EditorWindowController?
    private var settingsWindow: SettingsWindowController?
    private var cancellables = Set<AnyCancellable>()
    private var finishTimer: Timer?
    private var finishedCollapsed = false
    private var fakeVoiceTimer: Timer?
    private(set) var currentScriptPath: String?
    private var currentTitle = ""
    private var loadedFileWatcher: FileWatcher?

    var settings: NotchReaderCore.Settings {
        get { settingsStore.settings }
        set { settingsStore.settings = newValue }
    }

    private init() {}

    func start(options: LaunchOptions) {
        self.options = options
        Log.v("start: options=\(options)")
        applySettingsToModel(settings)
        NotchPanelController.forcePill = options.forcePill
        notch = NotchPanelController(model: notchModel, player: player, voice: voice,
                                     captureVisible: options.captureVisible, forceHover: options.forceHover)
        notch.sideExtension = CGFloat(settings.sideExtension)
        notch.onGeometryChanged = { [weak self] in self?.relayoutDocument() }
        menuBar = MenuBarController(app: self)
        pipeline = VoicePipeline(player: player, voice: voice) { [unowned self] in self.settings }
        pipeline.onNotice = { [weak self] text, action in
            self?.notchModel.notice = text
            self?.notchModel.noticeAction = action
        }
        pipeline.onForceSpeakToScroll = { [weak self] in
            guard let self, self.settings.followMode != .speakToScroll else { return }
            self.settings.followMode = .speakToScroll
        }
        wireModelActions()
        scriptStore = ScriptStore(bookmark: settings.scriptsFolderBookmark)
        editorModel = EditorModel(store: scriptStore)
        editorModel.onLiveEdit = { [weak self] path, text in
            guard let self, path == self.currentScriptPath else { return }
            self.applyLiveEdit(text: text)
        }
        Hotkeys.register(app: self)
        observe()
        if !settings.hasCompletedFirstLaunch {
            settings.hasCompletedFirstLaunch = true
            if !options.playSample {
                editorModel.select(path: scriptStore.files.first?.id)
                openEditor()
            }
        }
        if options.fakeVoice { startFakeVoice() }
        if options.openEditor { openEditor() }
        if options.openSettings { openSettings() }
        if let dir = options.snapshotDir { startSnapshots(to: dir) }
        if options.playSample {
            loadText(SampleScript.text, title: "Sample Script", path: nil)
            player.play()
        }
    }

    func shutdown() {
        editorModel?.flushSave()
        Log.v("shutdown")
    }

    // MARK: - Observation

    private func observe() {
        settingsStore.$settings
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] s in self?.settingsChanged(s) }
            .store(in: &cancellables)

        player.$state
            .receive(on: RunLoop.main)
            .sink { [weak self] state in self?.playerStateChanged(state) }
            .store(in: &cancellables)
    }

    private func applySettingsToModel(_ s: NotchReaderCore.Settings) {
        notchModel.font = FontResolver.nsFont(s.fontFamily, size: CGFloat(s.fontSize))
        notchModel.fontSize = s.fontSize
        notchModel.lineHeight = NotchGeometry.lineHeight(fontSize: CGFloat(s.fontSize))
        notchModel.visibleLines = max(2, min(6, s.visibleLines))
        notchModel.anchorIndex = s.clampedAnchorIndex
        notchModel.cornerRadius = CGFloat(s.cornerRadius)
        notchModel.glowEnabled = s.glowEnabled
        notchModel.glowColor = Color(nsColor: NSColor(hex: s.glowColorHex) ?? NSColor(hex: "#3B6CFF")!)
        notchModel.mode = s.followMode
        notchModel.trackingMotion = s.trackingMotion
        notchModel.scrollSpeed = s.scrollSpeed
        player.mode = s.followMode
        player.smoothTracking = s.trackingMotion == .smooth
        player.scrollSpeed = s.scrollSpeed
    }

    private var lastAppliedLayoutKey = ""
    private var lastMode: FollowMode = .wordTracking
    private var lastMic: String? = nil
    private var lastLocale = "en-US"
    private var lastLaunchAtLogin = false

    private func applyLaunchAtLogin(_ on: Bool) {
        guard Bundle.main.bundlePath.hasSuffix(".app") else { return }
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            Log.e("launch at login: \(error.localizedDescription)")
        }
    }

    private func settingsChanged(_ s: NotchReaderCore.Settings) {
        applySettingsToModel(s)
        guard notch != nil else { return }
        notch.sideExtension = CGFloat(s.sideExtension)
        let key = "\(s.fontFamily.rawValue)|\(s.fontSize)|\(s.sideExtension)|\(s.visibleLines)"
        notch.relayout()
        if key != lastAppliedLayoutKey {
            lastAppliedLayoutKey = key
            relayoutDocument()
        }
        if s.followMode != lastMode {
            lastMode = s.followMode
            pipeline?.resyncCursor()
            pipeline?.modeChanged()
        }
        if s.launchAtLogin != lastLaunchAtLogin {
            lastLaunchAtLogin = s.launchAtLogin
            applyLaunchAtLogin(s.launchAtLogin)
        }
        if s.micDeviceUID != lastMic || s.localeIdentifier != lastLocale {
            lastMic = s.micDeviceUID
            lastLocale = s.localeIdentifier
            pipeline?.deviceChanged()
        }
        updateExpanded()
        menuBar?.updateIcon(state: player.state)
    }

    private func playerStateChanged(_ state: PlayerState) {
        Log.v("player state → \(state)")
        menuBar?.updateIcon(state: state)
        finishTimer?.invalidate()
        finishTimer = nil
        if state == .finished {
            finishTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: false) { [weak self] _ in
                Task { @MainActor in
                    guard let self, self.player.state == .finished else { return }
                    self.finishedCollapsed = true
                    self.updateExpanded()
                }
            }
        } else {
            finishedCollapsed = false
        }
        updateExpanded()
        voiceStateChanged(state)
    }

    private func updateExpanded() {
        let expanded = player.state != .idle && !finishedCollapsed && !settings.panelHidden
        notch?.setExpanded(expanded)
    }

    private func voiceStateChanged(_ state: PlayerState) {
        pipeline?.playerStateChanged(state)
    }

    // MARK: - Scripts

    var currentFont: NSFont { notchModel.font }

    func loadText(_ text: String, title: String, path: String?) {
        let doc = ScriptDocument(text: text)
        doc.layout(font: currentFont, width: notch.innerWidth)
        player.load(doc)
        pipeline?.documentChanged()
        currentTitle = title
        currentScriptPath = path
        notchModel.scriptTitle = title
        // Follow the file on disk while it is loaded (edits from other apps, Dropbox sync).
        loadedFileWatcher = path.map { p in
            FileWatcher(path: p) { [weak self] in
                guard let self, self.currentScriptPath == p else { return }
                // The editor propagates its own edits; only react when it is not editing this file.
                if self.editorModel?.selection == p { return }
                if let text = try? String(contentsOfFile: p, encoding: .utf8) { self.applyLiveEdit(text: text) }
            }
        }
        Log.v("loaded '\(title)': \(doc.tokens.count) words, \(doc.lines.count) lines, innerWidth=\(notch.innerWidth)")
    }

    func relayoutDocument() {
        guard let doc = player.document else { return }
        doc.layout(font: currentFont, width: notch.innerWidth)
        player.applyLiveEdit(doc)
        pipeline?.documentChanged()
    }

    /// The loaded script's text changed (editor or disk): rebuild and keep position.
    func applyLiveEdit(text: String) {
        let doc = ScriptDocument(text: text)
        doc.layout(font: currentFont, width: notch.innerWidth)
        player.applyLiveEdit(doc)
        pipeline?.documentChanged()
        Log.v("live edit: \(doc.tokens.count) words, \(doc.lines.count) lines, cursor \(player.cursor), line \(player.lineOffset)")
    }

    func recentScriptPaths() -> [String] { settings.recentScripts }

    func loadScript(atPath path: String, andPlay: Bool) {
        guard let text = try? String(contentsOfFile: path, encoding: .utf8) else { return }
        loadText(text, title: ((path as NSString).lastPathComponent as NSString).deletingPathExtension, path: path)
        settingsStore.noteRecent(path)
        if andPlay { player.play() }
    }

    // MARK: - Transport and controls

    func togglePlay() {
        if player.document == nil, let path = settings.lastScriptPath { loadScript(atPath: path, andPlay: false) }
        if settings.panelHidden, player.state != .playing {
            settings.panelHidden = false   // Play brings a minimized panel back
        }
        player.togglePlay()
        Log.v("togglePlay → \(player.state)")
    }
    func restart() {
        if settings.panelHidden { settings.panelHidden = false }
        player.restart()
        pipeline?.resyncCursor()
    }
    func nudge(_ lines: Int) {
        player.nudge(lines: lines)
        pipeline?.resyncCursor()
        Log.v("nudge \(lines) → line \(player.lineOffset), cursor \(player.cursor)")
    }
    func changeSpeed(_ delta: Double) {
        settings.scrollSpeed = min(3.0, max(0.3, (settings.scrollSpeed + delta).rounded(toPlaces: 2)))
    }
    func changeFontSize(_ delta: Double) {
        settings.fontSize = min(36, max(14, settings.fontSize + delta))
    }
    func toggleMode() {
        settings.followMode = settings.followMode == .wordTracking ? .speakToScroll : .wordTracking
    }
    func togglePanelHidden() {
        settings.panelHidden.toggle()
    }

    /// Hover-strip minimize: pause (stops the mic) and collapse the panel to the notch.
    func minimizePanel() {
        player.pause()
        settings.panelHidden = true
        Log.v("minimize → panel hidden")
    }
    func openEditor() {
        if editorWindow == nil {
            editorWindow = EditorWindowController(model: editorModel, store: scriptStore, player: player, app: self)
        }
        if editorModel.selection == nil {
            editorModel.select(path: currentScriptPath ?? settings.lastScriptPath ?? scriptStore.files.first?.id)
        }
        editorWindow?.show()
    }

    func openSettings() {
        if settingsWindow == nil {
            settingsWindow = SettingsWindowController(store: settingsStore, app: self)
        }
        settingsWindow?.show()
    }

    func changeFolder() {
        scriptStore.chooseFolder { [weak self] bookmark in
            guard let self, let bookmark else { return }
            self.settings.scriptsFolderBookmark = bookmark
            self.editorModel.select(path: self.scriptStore.files.first?.id)
        }
    }

    func sendToNotch(file: ScriptFile, play: Bool) {
        if editorModel.selection == file.id {
            editorModel.flushSave()
            loadText(editorModel.text, title: file.name, path: file.id)
        } else {
            loadText(scriptStore.read(file), title: file.name, path: file.id)
        }
        settingsStore.noteRecent(file.id)
        if play {
            if settings.panelHidden { settings.panelHidden = false }
            player.play()
        }
    }

    func sendCurrentEditorToNotch(play: Bool) {
        guard let file = editorModel.selectedFile else { return }
        sendToNotch(file: file, play: play)
    }

    /// Editor Play button: loads the selected script if it is not the loaded one, then toggles.
    func playFromEditor() {
        if let file = editorModel.selectedFile, file.id != currentScriptPath {
            sendToNotch(file: file, play: true)
        } else {
            togglePlay()
        }
    }

    private func wireModelActions() {
        notchModel.onTogglePlay = { [weak self] in self?.togglePlay() }
        notchModel.onRestart = { [weak self] in self?.restart() }
        notchModel.onSpeed = { [weak self] d in self?.changeSpeed(d) }
        notchModel.onFontSize = { [weak self] d in self?.changeFontSize(d) }
        notchModel.onToggleMode = { [weak self] in self?.toggleMode() }
        notchModel.onMinimize = { [weak self] in self?.minimizePanel() }
    }

    // MARK: - Dev helpers

    private var snapshotTimer: Timer?

    /// Captures our own panel window (composited pixels) with CGWindowListCreateImage, which
    /// needs no Screen Recording permission for the calling app's own windows.
    private func startSnapshots(to dir: String) {
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        snapshotTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.snapshotAllWindows(to: dir) }
        }
    }

    func snapshotAllWindows(to dir: String) {
        Log.v("windows: " + NSApp.windows.map { "'\($0.title)' visible=\($0.isVisible) key=\($0.isKeyWindow) n=\($0.windowNumber) frame=\($0.frame)" }.joined(separator: ", "))
        for window in NSApp.windows where window.isVisible && window.windowNumber > 0 {
            let name: String
            if window === notch.panel { name = "panel" }
            else if window.title.isEmpty { continue }
            else { name = window.title.lowercased().replacingOccurrences(of: " ", with: "-") }
            snapshot(window: window, to: "\(dir)/\(name).png")
        }
    }

    private func snapshot(window: NSWindow, to path: String) {
        let rep: NSBitmapImageRep
        if window === notch.panel {
            // Composited pixels (includes the blurred glow). Own windows need no permission.
            let id = CGWindowID(window.windowNumber)
            guard let cg = CGWindowListCreateImage(.null, .optionIncludingWindow, id, [.boundsIgnoreFraming, .bestResolution]) else {
                Log.e("snapshot failed for \(path)"); return
            }
            rep = NSBitmapImageRep(cgImage: cg)
        } else {
            // Regular windows: render the frame view (title bar, toolbar, content) in-process.
            guard let view = window.contentView?.superview ?? window.contentView,
                  let r = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
            view.cacheDisplay(in: view.bounds, to: r)
            rep = r
        }
        if let data = rep.representation(using: .png, properties: [:]) {
            try? data.write(to: URL(fileURLWithPath: path))
            Log.v("snapshot \(rep.pixelsWide)x\(rep.pixelsHigh) → \(path)")
        }
    }

    private func startFakeVoice() {
        var t = 0.0
        fakeVoiceTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            t += 1.0 / 30.0
            let level = 0.5 + 0.5 * sin(t * 2.5)
            Task { @MainActor in self?.voice.level = level }
        }
    }
}

extension Double {
    func rounded(toPlaces places: Int) -> Double {
        let p = pow(10.0, Double(places))
        return (self * p).rounded() / p
    }
}
