import Foundation

/// Command-line flags. All are for development and QA; normal launches pass none.
struct LaunchOptions {
    /// Panel uses sharingType .readOnly so screenshots can capture it (QA only).
    var captureVisible = false
    var verbose = false
    /// Load the built-in sample script and press Play immediately.
    var playSample = false
    /// Force the hover strip visible (for screenshots).
    var forceHover = false
    /// Drive the glow with a synthetic voice level (for screenshots).
    var fakeVoice = false
    /// Write PNGs of every app window into this directory every 2 s (QA self-capture; no screen-recording permission needed).
    var snapshotDir: String? = nil
    var openEditor = false
    var openSettings = false
    /// Append verbose log lines to this file (stderr is lost when launched via `open`).
    var logPath: String? = nil
    /// Pretend no display has a notch (pill fallback QA).
    var forcePill = false

    static func parse(_ args: [String]) -> LaunchOptions {
        var o = LaunchOptions()
        var it = args.dropFirst().makeIterator()
        while let a = it.next() {
            switch a {
            case "--snapshot": o.snapshotDir = it.next()
            case "--open-editor": o.openEditor = true
            case "--open-settings": o.openSettings = true
            case "--log": o.logPath = it.next()
            case "--force-pill": o.forcePill = true
            case "--capture-visible": o.captureVisible = true
            case "--verbose": o.verbose = true
            case "--play-sample": o.playSample = true
            case "--force-hover": o.forceHover = true
            case "--fake-voice": o.fakeVoice = true
            default: break
            }
        }
        return o
    }
}

enum Log {
    static var verbose = false
    static var fileHandle: FileHandle?

    static func open(path: String) {
        FileManager.default.createFile(atPath: path, contents: nil)
        fileHandle = FileHandle(forWritingAtPath: path)
        fileHandle?.seekToEndOfFile()
    }

    private static func write(_ line: String) {
        let data = (line + "\n").data(using: .utf8)!
        FileHandle.standardError.write(data)
        fileHandle?.write(data)
    }

    static func v(_ message: @autoclosure () -> String) {
        guard verbose else { return }
        let t = ISO8601DateFormatter().string(from: Date())
        write("[\(t)] \(message())")
    }
    static func e(_ message: String) {
        write("ERROR: \(message)")
    }
}
