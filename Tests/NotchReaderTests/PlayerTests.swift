import XCTest
import AppKit
@testable import NotchReaderCore

final class PlayerTests: XCTestCase {
    let font = NSFont(name: "Menlo", size: 20)!

    func doc(_ text: String, width: CGFloat = 200) -> ScriptDocument {
        let d = ScriptDocument(text: text)
        d.layout(font: font, width: width)
        return d
    }

    func testStateTransitions() {
        let p = Player()
        XCTAssertEqual(p.state, .idle)
        p.play(); XCTAssertEqual(p.state, .idle, "cannot play with nothing loaded")
        p.load(doc(SampleScript.text))
        XCTAssertEqual(p.state, .loaded)
        p.play(); XCTAssertEqual(p.state, .playing)
        p.pause(); XCTAssertEqual(p.state, .paused)
        p.togglePlay(); XCTAssertEqual(p.state, .playing)
        p.togglePlay(); XCTAssertEqual(p.state, .paused)
        p.restart(); XCTAssertEqual(p.state, .playing); XCTAssertEqual(p.lineOffset, 0); XCTAssertEqual(p.cursor, 0)
        p.unload(); XCTAssertEqual(p.state, .idle)
    }

    func testLoadingWhilePlayingPausesFirst() {
        let p = Player()
        p.load(doc("one two three four"))
        p.play()
        p.nudge(lines: 1)
        p.load(doc("five six seven eight nine ten"))
        XCTAssertEqual(p.state, .loaded)
        XCTAssertEqual(p.lineOffset, 0)
    }

    func testNudgeClampsToDocument() {
        let p = Player()
        p.load(doc("a b c d e f g h i j k l m n o p", width: 60))
        p.play()
        let n = p.document!.lines.count
        p.nudge(lines: -3)
        XCTAssertEqual(p.lineOffset, 0)
        p.nudge(lines: 100)
        XCTAssertEqual(p.lineOffset, Double(n - 1))
        XCTAssertEqual(p.state, .playing, "nudging to the last line does not finish")
    }

    func testSmoothTrackingGlidesWithinLine() {
        let p = Player()
        p.smoothTracking = true
        p.load(doc("one two three four five six seven eight nine ten eleven twelve", width: 1000))
        p.play()
        // Single line of 12 words: word k → offset k/12.
        p.setCursor(1); XCTAssertEqual(p.lineOffset, 0, accuracy: 1e-9)
        p.setCursor(4); XCTAssertEqual(p.lineOffset, 3.0 / 12.0, accuracy: 1e-9)
        p.setCursor(12); XCTAssertEqual(p.lineOffset, 11.0 / 12.0, accuracy: 1e-9)
        XCTAssertEqual(p.state, .finished)
        // Multi-line: the offset never decreases along the script and stays within the spoken line.
        let q = Player()
        q.smoothTracking = true
        q.load(doc(SampleScript.text, width: 200))
        q.play()
        var last = -1.0
        for i in 1..<q.document!.tokens.count {
            q.setCursor(i)
            let line = q.document!.lineOf(tokenIndex: i - 1)
            XCTAssertGreaterThanOrEqual(q.lineOffset, last)
            XCTAssertGreaterThanOrEqual(q.lineOffset, Double(line))
            XCTAssertLessThan(q.lineOffset, Double(line + 1))
            last = q.lineOffset
        }
    }

    func testSetCursorMovesAnchorToLineOfWord() {
        let p = Player()
        p.smoothTracking = false
        p.load(doc("one two three four five six seven eight nine ten eleven twelve", width: 120))
        p.play()
        let d = p.document!
        p.setCursor(7)
        // Cursor is the next word to be spoken; the anchor sits on the last spoken word (6).
        XCTAssertEqual(p.lineOffset, Double(d.lineOf(tokenIndex: 6)))
        XCTAssertEqual(p.cursor, 7)
    }

    func testAnchorStaysOnSpokenLineAcrossParagraphBreak() {
        let p = Player()
        p.smoothTracking = false
        p.load(doc("hello world\n\nthank you", width: 400))
        p.play()
        XCTAssertEqual(p.document!.lines.count, 3)
        p.setCursor(2)   // "hello world" fully spoken
        XCTAssertEqual(p.lineOffset, 0, "anchor must stay on the spoken line, not jump past the paragraph gap")
        p.setCursor(3)
        XCTAssertEqual(p.lineOffset, 2)
    }

    func testRemapWhenCursorTokenDeleted() {
        XCTAssertEqual(Player.remapCursor(5, from: ["a","b","c","d","e","f","g","h"], to: ["d","e","g","h"]), 2)
        XCTAssertEqual(Player.remapCursor(5, from: ["a","b","c","d","e","f","g","h"], to: ["a","b","c","d","e","g","h"]), 5)
    }

    func testSpeakToScrollAdvancesOnlyWhileSpeakingWithEasing() {
        let p = Player()
        p.mode = .speakToScroll
        p.scrollSpeed = 1.0
        p.load(doc(SampleScript.text))
        p.play()
        for _ in 0..<60 { p.advance(dt: 1.0 / 60.0, speaking: false) }
        XCTAssertEqual(p.lineOffset, 0)
        for _ in 0..<60 { p.advance(dt: 1.0 / 60.0, speaking: true) }
        // 1 s at 1 line/s with a 200 ms ease-in: ~0.9 lines
        XCTAssertGreaterThan(p.lineOffset, 0.85)
        XCTAssertLessThan(p.lineOffset, 1.0)
        let before = p.lineOffset
        for _ in 0..<60 { p.advance(dt: 1.0 / 60.0, speaking: false) }
        // eases out over 200 ms: small residual motion, then stops
        XCTAssertLessThan(p.lineOffset - before, 0.15)
        let stopped = p.lineOffset
        p.advance(dt: 1.0 / 60.0, speaking: false)
        XCTAssertEqual(p.lineOffset, stopped)
    }

    func testAdvanceIgnoredWhenPaused() {
        let p = Player()
        p.mode = .speakToScroll
        p.load(doc(SampleScript.text))
        p.play(); p.pause()
        for _ in 0..<60 { p.advance(dt: 1.0 / 60.0, speaking: true) }
        XCTAssertEqual(p.lineOffset, 0)
    }

    func testFinishWhenLastLinePassesAnchor() {
        let p = Player()
        p.mode = .speakToScroll
        p.scrollSpeed = 3.0
        p.load(doc("one two three four five six", width: 80))
        p.play()
        var finished = false
        p.onStateChange = { if $0 == .finished { finished = true } }
        for _ in 0..<(60 * 20) { p.advance(dt: 1.0 / 60.0, speaking: true); if p.state == .finished { break } }
        XCTAssertTrue(finished)
        XCTAssertEqual(p.state, .finished)
        XCTAssertEqual(p.lineOffset, Double(p.document!.lines.count - 1), "holds on the last line")
    }

    func testFinishWhenCursorConsumesAllTokens() {
        let p = Player()
        p.load(doc("one two three"))
        p.play()
        p.setCursor(3)
        XCTAssertEqual(p.state, .finished)
        p.restart()
        XCTAssertEqual(p.state, .playing)
        XCTAssertEqual(p.cursor, 0)
    }

    func testLiveEditRemapsCursorByContext() {
        let p = Player()
        p.load(doc("a b c d e f g h", width: 1000))
        p.play()
        p.setCursor(5)   // "f"
        p.applyLiveEdit(doc("a b c NEW d e f g h", width: 1000))
        XCTAssertEqual(p.cursor, 6)
        XCTAssertEqual(p.state, .playing)
        p.applyLiveEdit(doc("a b c d e f g h", width: 1000))
        XCTAssertEqual(p.cursor, 5)
    }

    func testLiveEditFallsBackToClampWhenContextLost() {
        let p = Player()
        p.load(doc("a b c d e f g h", width: 1000))
        p.play()
        p.setCursor(7)
        p.applyLiveEdit(doc("x y z", width: 1000))
        XCTAssertLessThanOrEqual(p.cursor, 3)
        XCTAssertGreaterThanOrEqual(p.cursor, 0)
    }

    func testRemapCursorStatic() {
        XCTAssertEqual(Player.remapCursor(5, from: ["a","b","c","d","e","f","g","h"], to: ["a","b","c","NEW","d","e","f","g","h"]), 6)
        XCTAssertEqual(Player.remapCursor(0, from: ["a","b"], to: ["z","a","b"]), 1)
        XCTAssertEqual(Player.remapCursor(2, from: ["a","b"], to: ["a","b","c"]), 2, "cursor at end stays at end of unchanged prefix")
        XCTAssertEqual(Player.remapCursor(3, from: [], to: ["a"]), 0)
    }
}
