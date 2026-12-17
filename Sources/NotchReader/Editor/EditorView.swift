import AppKit
import SwiftUI
import NotchReaderCore

/// Plain-text editor: NSTextView in a scroll view, SF Pro 17, line spacing 1.35, 680 pt max width.
struct PlainTextEditor: NSViewRepresentable {
    @Binding var text: String

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = false
        scroll.autohidesScrollers = true
        scroll.drawsBackground = true
        scroll.backgroundColor = .textBackgroundColor

        let textView = CenteredTextView()
        textView.delegate = context.coordinator
        textView.isRichText = false
        textView.allowsUndo = true
        textView.usesFindBar = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = true
        textView.font = EditorStyle.font
        textView.textColor = .textColor
        textView.backgroundColor = .textBackgroundColor
        textView.defaultParagraphStyle = EditorStyle.paragraphStyle
        textView.typingAttributes = EditorStyle.attributes
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.lineFragmentPadding = 0
        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.string = text
        textView.applyStyle()
        scroll.documentView = textView
        context.coordinator.textView = textView
        return scroll
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {
        guard let tv = context.coordinator.textView else { return }
        if tv.string != text {
            let caret = tv.selectedRange().location
            tv.string = text
            tv.applyStyle()
            // NSTextView throws on an empty selection array, so always hand it one range,
            // clamped to the new text (switching to a shorter script, or a new empty one).
            let length = (text as NSString).length
            tv.setSelectedRange(NSRange(location: min(caret, length), length: 0))
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: PlainTextEditor
        weak var textView: CenteredTextView?
        init(_ parent: PlainTextEditor) { self.parent = parent }

        func textDidChange(_ notification: Notification) {
            guard let tv = textView else { return }
            parent.text = tv.string
        }
    }
}

enum EditorStyle {
    static let font = NSFont.systemFont(ofSize: 17)
    static let maxWidth: CGFloat = 680
    static var paragraphStyle: NSParagraphStyle {
        let p = NSMutableParagraphStyle()
        p.lineHeightMultiple = 1.35
        return p
    }
    static var attributes: [NSAttributedString.Key: Any] {
        [.font: font, .paragraphStyle: paragraphStyle, .foregroundColor: NSColor.textColor]
    }
}

/// Keeps the text column at most 680 pt wide and centred.
final class CenteredTextView: NSTextView {
    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        updateInsets()
    }

    override func viewDidMoveToSuperview() {
        super.viewDidMoveToSuperview()
        updateInsets()
    }

    private func updateInsets() {
        let width = enclosingScrollView?.contentSize.width ?? bounds.width
        let side = max(28, (width - EditorStyle.maxWidth) / 2)
        if textContainerInset.width != side {
            textContainerInset = NSSize(width: side, height: 28)
        }
    }

    func applyStyle() {
        guard let storage = textStorage else { return }
        storage.beginEditing()
        storage.setAttributes(EditorStyle.attributes, range: NSRange(location: 0, length: storage.length))
        storage.endEditing()
        typingAttributes = EditorStyle.attributes
    }
}

/// Editor pane with footer (word count, read time).
struct EditorPane: View {
    @ObservedObject var model: EditorModel

    var body: some View {
        VStack(spacing: 0) {
            if model.selectedFile != nil {
                PlainTextEditor(text: $model.text)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "doc.text").font(.system(size: 40)).foregroundStyle(.secondary)
                    Text("Select a script or create a new one").foregroundStyle(.secondary)
                    Text("Paste your text, then press Play. Markdown is fine.").font(.caption).foregroundStyle(.tertiary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(nsColor: .textBackgroundColor))
            }
            Divider()
            HStack {
                Text("\(model.wordCount) words")
                Text("·").foregroundStyle(.tertiary)
                Text("about \(EditorModel.formatReadTime(model.readTime)) at 150 wpm")
                Spacer()
                if let f = model.selectedFile { Text(f.url.lastPathComponent).foregroundStyle(.tertiary) }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
        }
    }
}
