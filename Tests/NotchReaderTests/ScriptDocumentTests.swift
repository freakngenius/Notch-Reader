import XCTest
import AppKit
@testable import NotchReaderCore

final class ScriptDocumentTests: XCTestCase {
    let font = NSFont(name: "Menlo", size: 20)!

    func testLinesFitWidthAndCoverAllTokens() {
        let text = SampleScript.text
        let doc = ScriptDocument(text: text)
        doc.layout(font: font, width: 340)
        XCTAssertGreaterThan(doc.lines.count, 5)
        var next = 0
        for (i, line) in doc.lines.enumerated() where !line.isParagraphBreak {
            XCTAssertEqual(line.tokenRange.lowerBound, next, "line \(i) starts at wrong token")
            next = line.tokenRange.upperBound
            let w = (line.text as NSString).size(withAttributes: [.font: font]).width
            XCTAssertLessThanOrEqual(w, 340 + 0.5, "line \(i) too wide: \(line.text)")
        }
        XCTAssertEqual(next, doc.tokens.count)
    }

    func testLineOfAndTokenRangeRoundTrip() {
        let doc = ScriptDocument(text: "one two three four five six seven eight nine ten eleven twelve")
        doc.layout(font: font, width: 120)
        for i in 0..<doc.tokens.count {
            let line = doc.lineOf(tokenIndex: i)
            XCTAssertTrue(doc.tokenRange(line: line).contains(i))
        }
        XCTAssertEqual(doc.lineOf(tokenIndex: doc.tokens.count), doc.lines.count - 1)
        XCTAssertEqual(doc.lineOf(tokenIndex: -5), 0)
    }

    func testParagraphBreakBecomesEmptyLine() {
        let doc = ScriptDocument(text: "first para\nstill first\n\nsecond para")
        doc.layout(font: font, width: 800)
        XCTAssertEqual(doc.lines.map(\.text), ["first para still first", "", "second para"])
        XCTAssertTrue(doc.lines[1].isParagraphBreak)
        XCTAssertEqual(doc.lines[2].tokenRange, 4..<6)
    }

    func testMarkdownIsStrippedBeforeTokenizing() {
        let doc = ScriptDocument(text: "# Intro\n**Hello** there")
        XCTAssertEqual(doc.tokens.map(\.text), ["intro", "hello", "there"])
        XCTAssertEqual(doc.wordCount, 3)
    }

    func testLayoutIsStableForSameInputs() {
        let doc = ScriptDocument(text: SampleScript.text)
        doc.layout(font: font, width: 300)
        let a = doc.lines
        doc.layout(font: font, width: 300)
        XCTAssertEqual(a, doc.lines)
    }

    func testEmptyDocument() {
        let doc = ScriptDocument(text: "")
        doc.layout(font: font, width: 300)
        XCTAssertEqual(doc.lines.count, 0)
        XCTAssertEqual(doc.lineOf(tokenIndex: 0), 0)
    }
}
