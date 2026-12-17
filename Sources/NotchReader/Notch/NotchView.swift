import SwiftUI
import NotchReaderCore

/// Rectangle with square top corners (merging into the bezel) and rounded bottom corners.
/// In pill mode all four corners are rounded.
struct PanelShape: Shape {
    var radius: CGFloat
    var roundTop: Bool

    func path(in rect: CGRect) -> Path {
        let r = min(radius, rect.width / 2, rect.height / 2)
        return Path(roundedRect: rect, cornerRadii: RectangleCornerRadii(topLeading: roundTop ? r : 0, bottomLeading: r, bottomTrailing: r, topTrailing: roundTop ? r : 0))
    }
}

struct NotchView: View {
    @ObservedObject var model: NotchViewModel
    @ObservedObject var player: Player
    @ObservedObject var voice: VoiceLevelModel

    var body: some View {
        let layout = model.layout
        let shape = PanelShape(radius: model.cornerRadius, roundTop: !layout.hasNotch)
        ZStack(alignment: .top) {
            shape.fill(Color.black)
            if model.expanded {
                if model.glowEnabled {
                    GlowView(voice: voice, color: model.glowColor, panelWidth: layout.frame.width, panelHeight: layout.frame.height)
                }
                VStack(spacing: 0) {
                    Color.clear.frame(height: layout.notchHeight)
                    ScriptLinesView(offset: player.lineOffset,
                                    lines: player.document?.lines ?? [],
                                    anchorIndex: model.anchorIndex,
                                    visibleLines: model.visibleLines,
                                    lineHeight: model.lineHeight,
                                    font: FontResolver.swiftUIFont(model.font),
                                    width: layout.textArea.width)
                        .frame(width: layout.textArea.width, height: layout.textArea.height)
                        .animation(model.offsetAnimation, value: player.lineOffset)
                    if model.hovered {
                        HoverControls(model: model, player: player)
                            .frame(width: layout.frame.width - 16, height: NotchGeometry.hoverStripHeight)
                    }
                }
            }
        }
        .frame(width: max(layout.frame.width, 1), height: max(layout.frame.height, 1), alignment: .top)
        .clipShape(shape)
        .ignoresSafeArea()
    }
}

/// Renders the visible window of pre-broken lines. `offset` is animatable so word-tracking
/// jumps ease smoothly; speak-to-scroll feeds it every frame.
struct ScriptLinesView: View, Animatable {
    var offset: Double
    var lines: [ScriptLine]
    var anchorIndex: Int
    var visibleLines: Int
    var lineHeight: CGFloat
    var font: Font
    var width: CGFloat

    var animatableData: Double {
        get { offset }
        set { offset = newValue }
    }

    private var textHeight: CGFloat { CGFloat(visibleLines) * lineHeight + NotchGeometry.textPadding }

    var body: some View {
        let base = Int(floor(offset))
        let frac = CGFloat(offset - floor(offset))
        let first = base - anchorIndex
        let last = base - anchorIndex + visibleLines + 1
        ZStack(alignment: .top) {
            VStack(spacing: 0) {
                ForEach(first...last, id: \.self) { i in
                    Text(text(i))
                        .font(font)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.9)
                        .opacity(opacity(i))
                        .frame(width: width, height: lineHeight, alignment: .center)
                }
            }
            .offset(y: -frac * lineHeight)
            .padding(.top, NotchGeometry.textPadding / 2)
        }
        .frame(width: width, height: textHeight, alignment: .top)
        .clipped()
        .mask(fadeMask)
    }

    private var fadeMask: some View {
        let h = textHeight
        return LinearGradient(stops: [
            .init(color: .clear, location: 0),
            .init(color: .black, location: 10 / h),
            .init(color: .black, location: 1 - 14 / h),
            .init(color: .clear, location: 1),
        ], startPoint: .top, endPoint: .bottom)
    }

    private func text(_ i: Int) -> String {
        guard i >= 0, i < lines.count else { return " " }
        let t = lines[i].text
        return t.isEmpty ? " " : t
    }

    /// Anchor line 1.0, neighbours 0.55, further 0.35. Interpolated on the fractional distance.
    private func opacity(_ i: Int) -> Double {
        let d = abs(Double(i) - offset)
        if d <= 1 { return 1.0 - 0.45 * d }
        if d <= 2 { return 0.55 - 0.20 * (d - 1) }
        return 0.35
    }
}
