import AppKit
import Combine
import Foundation
import NotchReaderCore

struct ScriptFile: Identifiable, Equatable, Hashable {
    let url: URL
    let modified: Date
    var id: String { url.path }
    var name: String { url.deletingPathExtension().lastPathComponent }
}

/// The scripts folder: security-scoped bookmark, listing, file watching and CRUD.
@MainActor
final class ScriptStore: ObservableObject {
    @Published private(set) var folderURL: URL
    @Published private(set) var files: [ScriptFile] = []
    @Published var search = ""

    private var watcher: DispatchSourceFileSystemObject?
    private var watchedFD: Int32 = -1
    private var scopedAccess = false
    private var refreshDebounce: DispatchWorkItem?
    /// Called after the listing changed because of an external change on disk.
    var onExternalChange: (() -> Void)?

    static var defaultFolder: URL {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let new = home.appendingPathComponent("Documents/Notch Scripts", isDirectory: true)
        let old = home.appendingPathComponent("Documents/Notch Reader Scripts", isDirectory: true)
        // One-time migration from the app's previous name.
        if !FileManager.default.fileExists(atPath: new.path), FileManager.default.fileExists(atPath: old.path) {
            try? FileManager.default.moveItem(at: old, to: new)
        }
        return new
    }

    var filteredFiles: [ScriptFile] {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        return q.isEmpty ? files : files.filter { $0.name.lowercased().contains(q) }
    }

    init(bookmark: Data?) {
        var url = ScriptStore.defaultFolder
        if let data = bookmark {
            var stale = false
            if let resolved = try? URL(resolvingBookmarkData: data, options: [.withSecurityScope], relativeTo: nil, bookmarkDataIsStale: &stale) {
                url = resolved
                scopedAccess = resolved.startAccessingSecurityScopedResource()
            }
        }
        folderURL = url
        ensureFolder()
        refresh()
        watch()
    }

    deinit {
        watcher?.cancel()
    }

    // MARK: - Folder

    /// Creates the folder (and the sample script on first use) if missing.
    func ensureFolder() {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        if !fm.fileExists(atPath: folderURL.path, isDirectory: &isDir) {
            try? fm.createDirectory(at: folderURL, withIntermediateDirectories: true)
        }
        let contents = (try? fm.contentsOfDirectory(at: folderURL, includingPropertiesForKeys: nil)) ?? []
        let hasScripts = contents.contains { ScriptStore.isScript($0) }
        if !hasScripts, folderURL == ScriptStore.defaultFolder {
            let sample = folderURL.appendingPathComponent(SampleScript.fileName)
            try? SampleScript.text.write(to: sample, atomically: true, encoding: .utf8)
        }
    }

    /// Returns bookmark data for persisting the chosen folder.
    func changeFolder(to url: URL) -> Data? {
        if scopedAccess { folderURL.stopAccessingSecurityScopedResource() }
        watcher?.cancel()
        watcher = nil
        folderURL = url
        scopedAccess = url.startAccessingSecurityScopedResource()
        ensureFolder()
        refresh()
        watch()
        return try? url.bookmarkData(options: [.withSecurityScope], includingResourceValuesForKeys: nil, relativeTo: nil)
    }

    func chooseFolder(completion: @escaping (Data?) -> Void) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Use Folder"
        panel.message = "Choose the folder that holds your scripts (.txt and .md files)."
        panel.directoryURL = folderURL
        NSApp.activate(ignoringOtherApps: true)
        panel.begin { [weak self] response in
            guard let self, response == .OK, let url = panel.url else { completion(nil); return }
            completion(self.changeFolder(to: url))
        }
    }

    static func isScript(_ url: URL) -> Bool {
        ["txt", "md", "markdown", "text"].contains(url.pathExtension.lowercased())
    }

    // MARK: - Listing

    func refresh() {
        let fm = FileManager.default
        let urls = (try? fm.contentsOfDirectory(at: folderURL, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles])) ?? []
        let list = urls.filter(ScriptStore.isScript).map { url -> ScriptFile in
            let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return ScriptFile(url: url, modified: date)
        }.sorted { $0.modified > $1.modified }
        if list != files { files = list; Log.v("store: refresh → \(list.map(\.name))") }
    }

    private func watch() {
        watchedFD = open(folderURL.path, O_EVTONLY)
        guard watchedFD >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: watchedFD, eventMask: [.write, .rename, .delete, .attrib], queue: .main)
        let fd = watchedFD
        source.setEventHandler { [weak self] in
            guard let self else { return }
            self.refreshDebounce?.cancel()
            let work = DispatchWorkItem { [weak self] in
                self?.refresh()
                self?.onExternalChange?()
            }
            self.refreshDebounce = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: work)
        }
        source.setCancelHandler { close(fd) }
        source.resume()
        watcher = source
    }

    // MARK: - Files

    func read(_ file: ScriptFile) -> String {
        (try? String(contentsOf: file.url, encoding: .utf8)) ?? ""
    }

    func read(url: URL) -> String? {
        try? String(contentsOf: url, encoding: .utf8)
    }

    @discardableResult
    func write(_ text: String, to url: URL) -> Bool {
        do {
            try text.write(to: url, atomically: true, encoding: .utf8)
            return true
        } catch {
            Log.e("write failed \(url.lastPathComponent): \(error)")
            return false
        }
    }

    func newScript() -> ScriptFile? {
        var name = "Untitled"
        var n = 1
        var url = folderURL.appendingPathComponent("\(name).txt")
        while FileManager.default.fileExists(atPath: url.path) {
            n += 1
            name = "Untitled \(n)"
            url = folderURL.appendingPathComponent("\(name).txt")
        }
        guard write("", to: url) else { return nil }
        refresh()
        return files.first { $0.url == url }
    }

    func rename(_ file: ScriptFile, to newName: String) -> ScriptFile? {
        let clean = newName.replacingOccurrences(of: "/", with: "-").trimmingCharacters(in: .whitespaces)
        guard !clean.isEmpty, clean != file.name else { return file }
        let dest = file.url.deletingLastPathComponent().appendingPathComponent(clean).appendingPathExtension(file.url.pathExtension)
        guard !FileManager.default.fileExists(atPath: dest.path) else { return nil }
        do {
            try FileManager.default.moveItem(at: file.url, to: dest)
        } catch {
            Log.e("rename failed: \(error)")
            return nil
        }
        refresh()
        return files.first { $0.url == dest }
    }

    func trash(_ file: ScriptFile) {
        do {
            try FileManager.default.trashItem(at: file.url, resultingItemURL: nil)
        } catch {
            Log.e("trash failed: \(error)")
        }
        refresh()
    }

    func reveal(_ file: ScriptFile) {
        NSWorkspace.shared.activateFileViewerSelecting([file.url])
    }
}
