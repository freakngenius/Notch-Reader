import SwiftUI
import NotchReaderCore

/// Control strip shown under the text while the mouse is over the panel.
struct HoverControls: View {
    @ObservedObject var model: NotchViewModel
    @ObservedObject var player: Player

    var body: some View {
        HStack(spacing: 6) {
            if let notice = model.notice {
                Text(notice).font(.system(size: 11)).foregroundStyle(.white.opacity(0.8)).lineLimit(1)
                if let action = model.noticeAction {
                    Button("Open Settings", action: action).buttonStyle(.plain).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white)
                }
            } else {
                control(player.state == .playing ? "pause.fill" : "play.fill", help: "Play / Pause", action: model.onTogglePlay)
                control("arrow.counterclockwise", help: "Restart", action: model.onRestart)
                Divider().frame(height: 14).overlay(Color.white.opacity(0.3))
                control("minus", help: "Slower", action: { model.onSpeed(-0.1) })
                Text(String(format: "%.1fx", model.scrollSpeed)).font(.system(size: 11, weight: .medium, design: .monospaced)).foregroundStyle(.white.opacity(0.8)).frame(width: 30)
                control("plus", help: "Faster", action: { model.onSpeed(0.1) })
                Divider().frame(height: 14).overlay(Color.white.opacity(0.3))
                control("textformat.size.smaller", help: "Text smaller", action: { model.onFontSize(-1) })
                control("textformat.size.larger", help: "Text bigger", action: { model.onFontSize(1) })
                Divider().frame(height: 14).overlay(Color.white.opacity(0.3))
                control(model.mode == .wordTracking ? "waveform" : "metronome", help: model.mode.title, action: model.onToggleMode)
                Text(model.scriptTitle).font(.system(size: 11)).foregroundStyle(.white.opacity(0.7)).lineLimit(1).truncationMode(.tail)
                    .frame(minWidth: 60, alignment: .leading).layoutPriority(1)
                Spacer(minLength: 2)
                control("chevron.up", help: "Minimize (pause and hide the panel; Play, ⌃⌥H or the menu bar brings it back)", action: model.onMinimize)
            }
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func control(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
        HoverButton(symbol: symbol, help: help, action: action)
    }
}

struct HoverButton: View {
    let symbol: String
    let help: String
    let action: () -> Void
    @State private var over = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white.opacity(over ? 1.0 : 0.8))
                .frame(width: 20, height: 20)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { over = $0 }
        .help(help)
    }
}
