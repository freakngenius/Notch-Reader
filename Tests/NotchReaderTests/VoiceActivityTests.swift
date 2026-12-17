import XCTest
@testable import NotchReaderCore

final class VoiceActivityTests: XCTestCase {
    /// Feed `level` every 20 ms for `ms` milliseconds starting at `t`.
    func feed(_ vad: inout VoiceActivity, level: Double, ms: Double, from t: inout TimeInterval) -> VoiceActivity.State {
        var state = vad.state
        let steps = Int(ms / 20)
        for _ in 0..<steps { t += 0.02; state = vad.process(level: level, at: t) }
        return state
    }

    func testChatterUnder80msIgnored() {
        var vad = VoiceActivity()
        var t: TimeInterval = 0
        XCTAssertEqual(feed(&vad, level: 0.6, ms: 40, from: &t), .silent)
        XCTAssertEqual(feed(&vad, level: 0.0, ms: 40, from: &t), .silent)
        XCTAssertEqual(feed(&vad, level: 0.6, ms: 60, from: &t), .silent)
        XCTAssertEqual(feed(&vad, level: 0.0, ms: 40, from: &t), .silent)
    }

    func testOnsetAfter80ms() {
        var vad = VoiceActivity()
        var t: TimeInterval = 0
        XCTAssertEqual(feed(&vad, level: 0.6, ms: 100, from: &t), .speaking)
    }

    func testHysteresisShortDipsDoNotEndSpeech() {
        var vad = VoiceActivity()
        var t: TimeInterval = 0
        _ = feed(&vad, level: 0.6, ms: 200, from: &t)
        XCTAssertEqual(feed(&vad, level: 0.05, ms: 400, from: &t), .speaking)
        XCTAssertEqual(feed(&vad, level: 0.6, ms: 100, from: &t), .speaking)
        XCTAssertEqual(feed(&vad, level: 0.05, ms: 400, from: &t), .speaking)
    }

    func testSilenceTimeoutEndsSpeech() {
        var vad = VoiceActivity(speakThreshold: 0.18, onsetMs: 80, silenceTimeoutMs: 700)
        var t: TimeInterval = 0
        _ = feed(&vad, level: 0.6, ms: 200, from: &t)
        XCTAssertEqual(feed(&vad, level: 0.1, ms: 680, from: &t), .speaking)
        XCTAssertEqual(feed(&vad, level: 0.1, ms: 40, from: &t), .silent)
    }

    func testThresholdIsExclusive() {
        var vad = VoiceActivity(speakThreshold: 0.18, onsetMs: 80, silenceTimeoutMs: 700)
        var t: TimeInterval = 0
        XCTAssertEqual(feed(&vad, level: 0.18, ms: 200, from: &t), .silent)
        XCTAssertEqual(feed(&vad, level: 0.19, ms: 200, from: &t), .speaking)
    }
}
