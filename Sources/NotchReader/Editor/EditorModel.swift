import AppKit
import Combine
import Foundation
import NotchReaderCore

/// State of the editor window: selected file, its text, autosave and live-edit propagation.
@MainActor
final class EditorModel: ObservableObject {
    @Published var selection: String? {
        didSet { if selection != oldValue { selectionChanged() } }
    }
    @Published var text: String = "" {
        didSet { if text != oldValue, !loadingText { textChanged() } }
    }
    @Published private(set) var wordCount = 0
    @Published private(set) var readTime: TimeInterval = 0
    @Published var renaming: String? = nil

    let store: ScriptStore
    private var loadingText = false
    private var saveTimer: Timer?
    private var liveEditTimer: Timer?
    private var dirty = false
    private var lastSavedText = ""
    private var fileWatcher: FileWatcher?
    /// Called (debounced) when the text of the selected file changes; path + text.
    var onLiveEdit: ((String, String) -> Void)?
    var onSelectionChanged: ((String?) -> Void)?

    init(store: ScriptStore) {
        self.store = store
        store.onExternalChange = { [weak self] in self?.externalChange() }
    }

    var selectedFile: ScriptFile? {
        guard let selection else { return nil }
        return store.files.first { $0.id == selection }
    }

    func select(path: String?) {
        selection = path
    }

    private func selectionChanged() {
        Log.v("editor: selection → \(selection.map { ($0 as NSString).lastPathComponent } ?? "nil") files=\(store.files.count)")
        // A rename field left open in another row would take focus back and re-select that row.
        if let renaming, renaming != selection { self.renaming = nil }
        flushSave()
        fileWatcher = selectedFile.map { file in
            FileWatcher(path: file.url.path) { [weak self] in self?.externalChange() }
        }
        if let file = selectedFile {
            loadingText = true
            text = store.read(file)
            lastSavedText = text
            loadingText = false
        } else {
            loadingText = true
            text = ""
            lastSavedText = ""
            loadingText = false
        }
        dirty = false
        updateCounts()
        onSelectionChanged?(selection)
    }

    private func textChanged() {
        dirty = true
        updateCounts()
        saveTimer?.invalidate()
        saveTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.flushSave() }
        }
        liveEditTimer?.invalidate()
        liveEditTimer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: false) { [weak self] _ in
            Task { @MainActor in
                guard let self, let path = self.selection else { return }
                self.onLiveEdit?(path, self.text)
            }
        }
    }

    private func updateCounts() {
        let doc = ScriptDocument(text: text)
        wordCount = doc.wordCount
        readTime = doc.estimatedReadTime
    }

    /// Writes pending changes now (window close, quit, selection change).
    func flushSave() {
        saveTimer?.invalidate()
        saveTimer = nil
        guard dirty, let file = selectedFile else { return }
        if store.write(text, to: file.url) {
            lastSavedText = text
            dirty = false
        }
    }

    private func externalChange() {
        Log.v("editor: externalChange selection=\(selection.map { ($0 as NSString).lastPathComponent } ?? "nil") selectedFile=\(selectedFile?.name ?? "nil") dirty=\(dirty)")
        guard let file = selectedFile else {
            if selection != nil { selection = nil }
            return
        }
        // File removed or renamed externally.
        if !FileManager.default.fileExists(atPath: file.url.path) {
            selection = nil
            return
        }
        // Reload only when we have nothing unsaved and the disk copy differs.
        guard !dirty else { return }
        let disk = store.read(file)
        if disk != text {
            loadingText = true
            text = disk
            lastSavedText = disk
            loadingText = false
            updateCounts()
            if let path = selection { onLiveEdit?(path, disk) }
        }
    }

    // MARK: - Actions

    func newScript() {
        flushSave()
        Log.v("editor: newScript")
        if let f = store.newScript() {
            selection = f.id
            renaming = f.id
        }
    }

    func rename(_ file: ScriptFile, to name: String) {
        renaming = nil
        let wasSelected = selection == file.id
        if wasSelected { flushSave() }
        if let renamed = store.rename(file, to: name), wasSelected {
            loadingText = true
            selection = renamed.id
            loadingText = false
        }
    }

    func delete(_ file: ScriptFile) {
        if selection == file.id {
            dirty = false
            selection = nil
        }
        store.trash(file)
    }

    static func formatReadTime(_ t: TimeInterval) -> String {
        let s = Int(t.rounded())
        if s < 60 { return "\(s) s" }
        return String(format: "%d:%02d min", s / 60, s % 60)
    }
}
