import SwiftUI
import NotchReaderCore

struct SidebarView: View {
    @ObservedObject var model: EditorModel
    @ObservedObject var store: ScriptStore
    var loadedPath: String?
    var onSendToNotch: (ScriptFile) -> Void

    var body: some View {
        VStack(spacing: 0) {
            List(selection: $model.selection) {
                ForEach(store.filteredFiles) { file in
                    SidebarRow(file: file, isLoaded: file.id == loadedPath, isRenaming: model.renaming == file.id,
                               onRename: { model.rename(file, to: $0) },
                               onCancelRename: { model.renaming = nil })
                        .tag(file.id)
                        .contextMenu {
                            Button("Send to Notch") { onSendToNotch(file) }
                            Button("Rename") { model.renaming = file.id }
                            Button("Reveal in Finder") { store.reveal(file) }
                            Divider()
                            Button("Delete", role: .destructive) { model.delete(file) }
                        }
                }
            }
            .listStyle(.sidebar)
            .searchable(text: $store.search, placement: .sidebar, prompt: "Search scripts")
            Divider()
            HStack(spacing: 6) {
                Image(systemName: "folder").foregroundStyle(.secondary)
                Text(store.folderURL.path.replacingOccurrences(of: FileManager.default.homeDirectoryForCurrentUser.path, with: "~"))
                    .lineLimit(1).truncationMode(.middle)
                    .font(.caption).foregroundStyle(.secondary)
                    .help(store.folderURL.path)
            }
            .padding(8)
        }
        .frame(minWidth: 200)
    }
}

struct SidebarRow: View {
    let file: ScriptFile
    let isLoaded: Bool
    let isRenaming: Bool
    let onRename: (String) -> Void
    let onCancelRename: () -> Void
    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: isLoaded ? "text.line.first.and.arrowtriangle.forward" : "doc.text")
                .foregroundStyle(isLoaded ? Color.accentColor : .secondary)
            if isRenaming {
                TextField("Name", text: $draft)
                    .textFieldStyle(.plain)
                    .focused($focused)
                    .onSubmit { onRename(draft) }
                    .onExitCommand { onCancelRename() }
                    .onAppear { draft = file.name; focused = true }
                    .onChange(of: focused) { _, hasFocus in
                        // Clicking elsewhere commits the name, like Finder.
                        if !hasFocus, isRenaming { onRename(draft) }
                    }
            } else {
                VStack(alignment: .leading, spacing: 1) {
                    Text(file.name).lineLimit(1)
                    Text(file.modified, style: .relative).font(.caption2).foregroundStyle(.tertiary)
                }
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }
}
