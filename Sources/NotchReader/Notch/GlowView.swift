import SwiftUI

/// Soft radial glow rising from the bottom centre of the panel. Radius and opacity follow the voice level.
struct GlowView: View {
    @ObservedObject var voice: VoiceLevelModel
    var color: Color
    var panelWidth: CGFloat
    var panelHeight: CGFloat

    var body: some View {
        let level = min(1, max(0, voice.level))
        let base = 0.35 * panelWidth
        let radius = base * (0.6 + 0.6 * level)
        let opacity = 0.35 + 0.5 * level
        Color.clear
            .frame(width: panelWidth, height: panelHeight)
            .overlay(
                RadialGradient(stops: [
                    .init(color: color.opacity(0.95), location: 0),
                    .init(color: color.opacity(0.85), location: 0.35),
                    .init(color: color.opacity(0.35), location: 0.7),
                    .init(color: color.opacity(0), location: 1),
                ], center: .center, startRadius: 0, endRadius: radius)
                    .frame(width: radius * 2, height: radius * 2)
                    .position(x: panelWidth / 2, y: panelHeight + 10)
                    .opacity(opacity)
                    .blur(radius: 18)
            )
            .allowsHitTesting(false)
    }
}
