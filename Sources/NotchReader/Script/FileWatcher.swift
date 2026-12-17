import Foundation

/// Watches one file for content changes, including atomic saves (write to temp + rename),
/// by re-arming on every event. Callback fires on the main queue, debounced.
final class FileWatcher {
    private let path: String
    private var source: DispatchSourceFileSystemObject?
    private var fd: Int32 = -1
    private var pending: DispatchWorkItem?
    private let onChange: () -> Void

    init(path: String, onChange: @escaping () -> Void) {
        self.path = path
        self.onChange = onChange
        arm()
    }

    deinit { disarm() }

    private func arm() {
        disarm()
        fd = open(path, O_EVTONLY)
        guard fd >= 0 else { return }
        let src = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .extend, .delete, .rename, .attrib], queue: .main)
        let fd = self.fd
        src.setEventHandler { [weak self] in
            guard let self else { return }
            let flags = src.data
            self.pending?.cancel()
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                if flags.contains(.delete) || flags.contains(.rename) { self.arm() }
                self.onChange()
            }
            self.pending = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
        }
        src.setCancelHandler { close(fd) }
        src.resume()
        source = src
    }

    private func disarm() {
        source?.cancel()
        source = nil
        fd = -1
    }
}
