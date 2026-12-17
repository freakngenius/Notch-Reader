import Foundation
import Combine

public enum PlayerState: Equatable {
    case idle, loaded, playing, paused, finished
}

public enum FollowMode: String, Codable, CaseIterable, Equatable {
    case wordTracking
    case speakToScroll

    public var title: String {
        switch self {
        case .wordTracking: return "Word tracking"
        case .speakToScroll: return "Speak to scroll"
        }
    }
}

/// Drives the scroll position. Word tracking sets the cursor (token index) and the anchor line
/// follows; speak-to-scroll integrates a constant speed while the speaker is talking.
public final class Player: ObservableObject {
    @Published public private(set) var state: PlayerState = .idle
    /// Fractional line index sitting on the anchor line.
    @Published public private(set) var lineOffset: Double = 0
    @Published public private(set) var document: ScriptDocument?
    @Published public private(set) var cursor: Int = 0
    @Published public var mode: FollowMode = .wordTracking

    /// Lines per second in speak-to-scroll.
    public var scrollSpeed: Double = 1.0
    /// Word tracking: glide within the line (true) or land on whole lines (false).
    public var smoothTracking: Bool = true
    /// Seconds to ease scrolling in and out.
    public var easeDuration: Double = 0.2
    public var onStateChange: ((PlayerState) -> Void)?

    private var scrollGain: Double = 0

    public init() {}

    public var lastLineIndex: Int { max(0, (document?.lines.count ?? 1) - 1) }

    // MARK: - Loading

    /// Loads a laid-out document. Pauses first if playing. Position resets to the top.
    public func load(_ doc: ScriptDocument) {
        if state == .playing { pause() }
        document = doc
        cursor = 0
        lineOffset = 0
        scrollGain = 0
        setState(.loaded)
    }

    public func unload() {
        document = nil
        cursor = 0
        lineOffset = 0
        scrollGain = 0
        setState(.idle)
    }

    // MARK: - Transport

    public func play() {
        guard document != nil else { return }
        switch state {
        case .loaded, .paused:
            setState(.playing)
        case .finished:
            restart()
        default:
            break
        }
    }

    public func pause() {
        guard state == .playing else { return }
        setState(.paused)
    }

    public func togglePlay() {
        if state == .playing { pause() } else { play() }
    }

    public func restart() {
        guard document != nil else { return }
        cursor = 0
        lineOffset = 0
        scrollGain = 0
        setState(.playing)
    }

    /// Manual nudge by whole lines. Clamped; never finishes the script by itself.
    public func nudge(lines: Int) {
        guard let doc = document, !doc.lines.isEmpty else { return }
        let target = (lineOffset.rounded() + Double(lines))
        lineOffset = min(max(0, target), Double(lastLineIndex))
        // Keep the cursor in step so word tracking resumes from here.
        let range = doc.tokenRange(line: Int(lineOffset))
        if !range.isEmpty { cursor = range.lowerBound } else if let next = doc.lines[Int(lineOffset)...].first(where: { !$0.tokenRange.isEmpty }) { cursor = next.tokenRange.lowerBound }
        if state == .finished { setState(.playing) }
    }

    /// Word tracking: the aligner's cursor moved. `cursor` is the next token to be spoken, so
    /// the anchor line is the line of the last spoken token (cursor − 1).
    public func setCursor(_ tokenIndex: Int) {
        guard let doc = document else { return }
        cursor = max(0, min(tokenIndex, doc.tokens.count))
        if cursor >= doc.tokens.count, !doc.tokens.isEmpty {
            lineOffset = trackingOffset(doc, spoken: doc.tokens.count - 1)
            if state == .playing { setState(.finished) }
            return
        }
        lineOffset = trackingOffset(doc, spoken: max(0, cursor - 1))
    }

    /// Anchor offset for the spoken token: the whole line, or in smooth mode the line plus
    /// the word's progress through it, so the text glides as the speaker moves along the line.
    func trackingOffset(_ doc: ScriptDocument, spoken: Int) -> Double {
        let line = doc.lineOf(tokenIndex: spoken)
        guard smoothTracking else { return Double(line) }
        let range = doc.tokenRange(line: line)
        guard range.count > 1, range.contains(spoken) else { return Double(line) }
        return Double(line) + Double(spoken - range.lowerBound) / Double(range.count)
    }

    /// Speak-to-scroll integrator. Call at ~60 Hz while playing.
    public func advance(dt: Double, speaking: Bool) {
        guard state == .playing, let doc = document, !doc.lines.isEmpty else { return }
        let step = easeDuration > 0 ? dt / easeDuration : 1
        scrollGain = speaking ? min(1, scrollGain + step) : max(0, scrollGain - step)
        guard scrollGain > 0 else { return }
        lineOffset += scrollSpeed * scrollGain * dt
        let last = Double(lastLineIndex)
        if lineOffset >= last + 1 {
            lineOffset = last
            setState(.finished)
        }
        // Keep cursor roughly in step for mode switches.
        let range = doc.tokenRange(line: min(Int(lineOffset), lastLineIndex))
        if !range.isEmpty { cursor = range.lowerBound }
    }

    // MARK: - Live edit

    /// The text changed while loaded: keep the position by finding the same words in the new document.
    public func applyLiveEdit(_ newDoc: ScriptDocument) {
        let old = document?.tokens.map(\.text) ?? []
        let new = newDoc.tokens.map(\.text)
        let remapped = Player.remapCursor(cursor, from: old, to: new)
        document = newDoc
        cursor = remapped
        switch mode {
        case .wordTracking:
            lineOffset = trackingOffset(newDoc, spoken: max(0, cursor - 1))
        case .speakToScroll:
            lineOffset = min(lineOffset, Double(lastLineIndex))
        }
        if state == .idle { setState(.loaded) }
    }

    /// Finds `cursor`'s position in `new` by matching up to 3 tokens of context on each side,
    /// searching outward from the old index. Falls back to a clamp.
    public static func remapCursor(_ cursor: Int, from old: [String], to new: [String]) -> Int {
        if new.isEmpty { return 0 }
        if old.isEmpty { return 0 }
        if cursor >= old.count {
            // Cursor at end: keep it at the end of the longest common prefix, or end.
            var i = 0
            while i < old.count, i < new.count, old[i] == new[i] { i += 1 }
            return i == old.count ? min(old.count, new.count) : min(cursor, new.count)
        }
        let c = max(0, cursor)
        func find(_ ctx: [String], offset: Int) -> Int? {
            guard !ctx.isEmpty else { return nil }
            let maxD = max(new.count, old.count)
            for d in 0...maxD {
                for candidate in (d == 0 ? [c] : [c - d, c + d]) {
                    let start = candidate - offset
                    guard start >= 0, start + ctx.count <= new.count else { continue }
                    if Array(new[start..<(start + ctx.count)]) == ctx { return candidate }
                }
            }
            return nil
        }
        // 1. Context around the cursor token.
        for span in [3, 2, 1, 0] {
            let lo = max(0, c - span)
            let hi = min(old.count, c + span + 1)
            if let hit = find(Array(old[lo..<hi]), offset: c - lo) { return hit }
        }
        // 2. The cursor token itself may have been deleted: use the words before it, then after it.
        for k in [3, 2, 1] where c - k >= 0 {
            if let hit = find(Array(old[(c - k)..<c]), offset: k) { return hit }
        }
        for k in [3, 2, 1] where c + 1 + k <= old.count {
            if let hit = find(Array(old[(c + 1)..<(c + 1 + k)]), offset: 0) { return hit }
        }
        return min(c, new.count)
    }

    private func setState(_ s: PlayerState) {
        guard s != state else { return }
        state = s
        onStateChange?(s)
    }
}
