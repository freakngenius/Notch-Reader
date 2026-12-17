import Foundation
import AppKit
import CoreText

/// One displayed line of the script. `tokenRange` is empty for a paragraph gap.
public struct ScriptLine: Equatable {
    public let text: String
    public let tokenRange: Range<Int>
    public var isParagraphBreak: Bool { text.isEmpty }

    public init(text: String, tokenRange: Range<Int>) {
        self.text = text
        self.tokenRange = tokenRange
    }
}

/// The script as words plus a stable line layout for a given font and width.
/// Line breaking is done here with CoreText so line indices are deterministic and testable.
public final class ScriptDocument {
    public let rawText: String
    public let plainText: String
    public let tokens: [Token]
    public private(set) var lines: [ScriptLine] = []
    public private(set) var layoutFont: NSFont?
    public private(set) var layoutWidth: CGFloat = 0

    private var lineOfToken: [Int] = []

    public init(text: String) {
        rawText = text
        plainText = MarkdownStrip.strip(text)
        tokens = Tokenizer.tokenize(plainText)
    }

    public var wordCount: Int { Tokenizer.wordCount(tokens) }

    /// Estimated read time at 150 words per minute.
    public var estimatedReadTime: TimeInterval { Double(wordCount) / 150.0 * 60.0 }

    /// Breaks the text into lines that fit `width` in `font`. Single newlines inside a paragraph
    /// reflow; blank lines become one empty line.
    public func layout(font: NSFont, width: CGFloat) {
        layoutFont = font
        layoutWidth = width
        var result: [ScriptLine] = []
        var tokenCursor = 0

        // Paragraphs: split plainText on blank lines. Track utf16 offsets for token mapping.
        let paragraphs = plainText.components(separatedBy: "\n\n")
        var paraOffset = 0 // utf16 offset of the paragraph start within plainText
        for (pi, para) in paragraphs.enumerated() {
            if pi > 0 { result.append(ScriptLine(text: "", tokenRange: tokenCursor..<tokenCursor)) }
            let joined = para.replacingOccurrences(of: "\n", with: " ")
            let paraLen = (para as NSString).length
            if joined.trimmingCharacters(in: .whitespaces).isEmpty {
                paraOffset += paraLen + 2
                continue
            }
            let attr = NSAttributedString(string: joined, attributes: [.font: font])
            let typesetter = CTTypesetterCreateWithAttributedString(attr)
            let ns = joined as NSString
            let total = ns.length
            var start = 0
            while start < total {
                // Skip leading spaces so lines don't start with whitespace.
                while start < total, ns.character(at: start) == 0x20 { start += 1 }
                if start >= total { break }
                var count = CTTypesetterSuggestLineBreak(typesetter, start, Double(width))
                if count <= 0 { count = 1 }
                let lineStart = start
                let lineEnd = start + count
                var text = ns.substring(with: NSRange(location: lineStart, length: count))
                text = text.trimmingCharacters(in: .whitespaces)
                // Tokens whose start falls inside [lineStart, lineEnd) in plainText coordinates.
                let absStart = paraOffset + lineStart
                let absEnd = paraOffset + lineEnd
                let first = tokenCursor
                while tokenCursor < tokens.count, tokens[tokenCursor].utf16Range.lowerBound < absEnd {
                    if tokens[tokenCursor].utf16Range.lowerBound < absStart { break }
                    tokenCursor += 1
                }
                result.append(ScriptLine(text: text, tokenRange: first..<tokenCursor))
                start = lineEnd
            }
            paraOffset += paraLen + 2
        }
        // Any tokens not consumed (should not happen) attach to the last line.
        if tokenCursor < tokens.count, let last = result.last {
            result[result.count - 1] = ScriptLine(text: last.text, tokenRange: last.tokenRange.lowerBound..<tokens.count)
        }
        lines = result

        var map = [Int](repeating: 0, count: tokens.count)
        for (li, line) in lines.enumerated() {
            for t in line.tokenRange { map[t] = li }
        }
        lineOfToken = map
    }

    /// Line index holding `tokenIndex`. Indices past the end map to the last line; negatives to 0.
    public func lineOf(tokenIndex: Int) -> Int {
        guard !lines.isEmpty else { return 0 }
        if tokenIndex < 0 { return 0 }
        if tokenIndex >= lineOfToken.count { return lines.count - 1 }
        return lineOfToken[tokenIndex]
    }

    public func tokenRange(line: Int) -> Range<Int> {
        guard line >= 0, line < lines.count else { return 0..<0 }
        return lines[line].tokenRange
    }

    /// The 200 least common words, for the recogniser's contextual strings.
    public func contextualStrings(limit: Int = 200) -> [String] {
        var counts: [String: Int] = [:]
        var originals: [String: String] = [:]
        for t in tokens where t.text.count > 2 && !t.isContinuation {
            counts[t.text, default: 0] += 1
            originals[t.text] = t.original
        }
        return counts.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value < $1.value }
            .prefix(limit)
            .compactMap { originals[$0.key] }
    }
}
