import Foundation

/// Voice activity state machine for speak-to-scroll.
/// silent → speaking when level > threshold for at least `onset` (default 80 ms).
/// speaking → silent when level < threshold for at least `silenceTimeout` (default 700 ms).
public struct VoiceActivity: Equatable {
    public enum State: Equatable { case silent, speaking }

    public var speakThreshold: Double
    public var onset: TimeInterval
    public var silenceTimeout: TimeInterval
    public private(set) var state: State = .silent

    private var aboveSince: TimeInterval?
    private var belowSince: TimeInterval?

    public init(speakThreshold: Double = 0.18, onsetMs: Double = 80, silenceTimeoutMs: Double = 700) {
        self.speakThreshold = speakThreshold
        self.onset = onsetMs / 1000
        self.silenceTimeout = silenceTimeoutMs / 1000
    }

    @discardableResult
    public mutating func process(level: Double, at t: TimeInterval) -> State {
        switch state {
        case .silent:
            if level > speakThreshold {
                if aboveSince == nil { aboveSince = t }
                if t - aboveSince! >= onset {
                    state = .speaking
                    aboveSince = nil
                    belowSince = nil
                }
            } else {
                aboveSince = nil
            }
        case .speaking:
            if level < speakThreshold {
                if belowSince == nil { belowSince = t }
                if t - belowSince! >= silenceTimeout {
                    state = .silent
                    belowSince = nil
                    aboveSince = nil
                }
            } else {
                belowSince = nil
            }
        }
        return state
    }

    public mutating func reset() {
        state = .silent
        aboveSince = nil
        belowSince = nil
    }
}
