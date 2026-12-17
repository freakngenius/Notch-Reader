import AppKit
import SwiftUI
import Speech
import KeyboardShortcuts
import NotchReaderCore

struct SettingsRootView: View {
    @ObservedObject var store: SettingsStore
    unowned let app: AppController

    var body: some View {
        TabView {
            GeneralSettings(store: store, app: app).tabItem { Label("General", systemImage: "gearshape") }
            LookSettings(store: store).tabItem { Label("Look", systemImage: "paintbrush") }
            VoiceSettings(store: store).tabItem { Label("Voice", systemImage: "waveform") }
            HotkeySettings().tabItem { Label("Hotkeys", systemImage: "keyboard") }
        }
        .frame(width: 560, height: 520)
        .padding(.top, 8)
    }
}

/// Shared styling: grouped form, fixed width so nothing spills outside the window.
struct SettingsForm<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        Form { content }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct GeneralSettings: View {
    @ObservedObject var store: SettingsStore
    unowned let app: AppController

    var body: some View {
        SettingsForm {
            Picker("Voice follow", selection: $store.settings.followMode) {
                ForEach(FollowMode.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.radioGroup)
            Text("Word tracking listens for the words you say and moves the script to them. Speak to scroll rolls at a fixed speed while you talk.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Picker("Tracking motion", selection: $store.settings.trackingMotion) {
                ForEach(TrackingMotion.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 320)
            .disabled(store.settings.followMode != .wordTracking)
            Text("Smooth glides through each line as you speak it. Step by line jumps when you reach the next line.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Slider(value: $store.settings.scrollSpeed, in: 0.3...3.0, step: 0.1) {
                Text("Scroll speed  \(store.settings.scrollSpeed, specifier: "%.1f") lines/s")
            }
            Slider(value: Binding(get: { Double(store.settings.silenceTimeoutMs) }, set: { store.settings.silenceTimeoutMs = Int($0) }), in: 200...2000, step: 50) {
                Text("Silence timeout  \(store.settings.silenceTimeoutMs) ms")
            }
            Slider(value: $store.settings.speakThreshold, in: 0.05...0.6, step: 0.01) {
                Text("Speak threshold  \(store.settings.speakThreshold, specifier: "%.2f")")
            }
            HStack {
                Text("Scripts folder")
                Spacer()
                Text(app.scriptStore.folderURL.path.replacingOccurrences(of: FileManager.default.homeDirectoryForCurrentUser.path, with: "~"))
                    .lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary)
                Button("Change…") { app.changeFolder() }
            }
            Toggle("Launch at login", isOn: $store.settings.launchAtLogin)
        }
    }
}

struct LookSettings: View {
    @ObservedObject var store: SettingsStore

    var body: some View {
        SettingsForm {
            Picker("Font", selection: $store.settings.fontFamily) {
                ForEach(FontFamily.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            Slider(value: $store.settings.fontSize, in: 14...36, step: 1) { Text("Text size  \(Int(store.settings.fontSize)) pt") }
            Stepper("Visible lines  \(store.settings.visibleLines)", value: $store.settings.visibleLines, in: 2...6)
            Picker("Current line", selection: $store.settings.anchorIndex) {
                ForEach(0..<store.settings.visibleLines, id: \.self) { i in
                    Text(i == 0 ? "Top" : i == store.settings.visibleLines - 1 ? "Bottom" : "Line \(i + 1)").tag(i)
                }
            }
            Slider(value: $store.settings.sideExtension, in: 40...300, step: 5) { Text("Panel side extension  \(Int(store.settings.sideExtension)) pt") }
            Slider(value: $store.settings.cornerRadius, in: 0...40, step: 1) { Text("Bottom corner radius  \(Int(store.settings.cornerRadius)) pt") }
            Toggle("Glow", isOn: $store.settings.glowEnabled)
            ColorPicker("Glow colour", selection: Binding(
                get: { Color(nsColor: NSColor(hex: store.settings.glowColorHex) ?? NSColor(hex: "#3B6CFF")!) },
                set: { store.settings.glowColorHex = NSColor($0).hexString }
            ), supportsOpacity: false)
            .disabled(!store.settings.glowEnabled)
            Text("Changes apply to the notch immediately.").font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct VoiceSettings: View {
    @ObservedObject var store: SettingsStore
    @State private var devices: [AudioInputDevice] = []
    @State private var locales: [Locale] = []

    var body: some View {
        SettingsForm {
            Picker("Microphone", selection: Binding(get: { store.settings.micDeviceUID ?? "" }, set: { store.settings.micDeviceUID = $0.isEmpty ? nil : $0 })) {
                Text("System default").tag("")
                ForEach(devices) { d in Text(d.name).tag(d.uid) }
            }
            Picker("Language", selection: $store.settings.localeIdentifier) {
                ForEach(locales, id: \.identifier) { l in
                    Text(name(for: l)).tag(l.identifier)
                }
            }
            LabeledContent("Microphone access") {
                HStack {
                    Text(micStatusText)
                    Button("System Settings…") { Permissions.openMicrophoneSettings() }.controlSize(.small)
                }
            }
            LabeledContent("Speech recognition access") {
                HStack {
                    Text(speechStatusText)
                    Button("System Settings…") { Permissions.openSpeechSettings() }.controlSize(.small)
                }
            }
            Text("Recognition runs on device. Languages without on-device support fall back to speak-to-scroll.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .onAppear {
            devices = AudioDevices.inputDevices()
            var list = Array(SFSpeechRecognizer.supportedLocales())
            if !list.contains(where: { $0.identifier == store.settings.localeIdentifier }) {
                list.append(Locale(identifier: store.settings.localeIdentifier))
            }
            locales = list.sorted { name(for: $0) < name(for: $1) }
        }
    }

    private func name(for l: Locale) -> String {
        Locale.current.localizedString(forIdentifier: l.identifier) ?? l.identifier
    }

    private var micStatusText: String {
        switch Permissions.micStatus {
        case .authorized: return "allowed"
        case .notDetermined: return "asked on first Play"
        default: return "denied"
        }
    }

    private var speechStatusText: String {
        switch Permissions.speechStatus {
        case .authorized: return "allowed"
        case .notDetermined: return "asked on first Play"
        default: return "denied"
        }
    }
}

struct HotkeySettings: View {
    var body: some View {
        SettingsForm {
            ForEach(Hotkeys.all) { action in
                KeyboardShortcuts.Recorder(action.title, name: action.name)
            }
            Text("Hotkeys work while any app is frontmost, including full-screen apps.").font(.caption).foregroundStyle(.secondary)
        }
    }
}

@MainActor
final class SettingsWindowController: NSWindowController {
    init(store: SettingsStore, app: AppController) {
        let host = NSHostingController(rootView: SettingsRootView(store: store, app: app))
        let window = NSWindow(contentViewController: host)
        window.title = "Notch Settings"
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.setFrameAutosaveName("SettingsWindow")
        window.center()
        super.init(window: window)
    }

    required init?(coder: NSCoder) { fatalError() }

    func show() {
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}
