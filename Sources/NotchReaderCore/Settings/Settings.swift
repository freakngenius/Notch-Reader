import Foundation
import Combine

/// How word tracking moves the text.
public enum TrackingMotion: String, Codable, CaseIterable {
    /// Jump to the spoken line (short ease).
    case step
    /// Glide continuously, using the spoken word's position within its line.
    case smooth

    public var title: String {
        switch self {
        case .step: return "Step by line"
        case .smooth: return "Smooth"
        }
    }
}

public enum FontFamily: String, Codable, CaseIterable {
    case sfMono = "SF Mono"
    case menlo = "Menlo"
    case sfPro = "SF Pro"
    case newYork = "New York"
}

/// Persisted user settings. Every field has a default so older saved blobs still decode.
public struct Settings: Codable, Equatable {
    public var fontFamily: FontFamily = .sfMono
    public var fontSize: Double = 20
    public var visibleLines: Int = 4
    public var anchorIndex: Int = 1
    public var trackingMotion: TrackingMotion = .smooth
    public var scrollSpeed: Double = 1.0
    public var sideExtension: Double = 110
    public var cornerRadius: Double = 20
    public var glowEnabled: Bool = true
    public var glowColorHex: String = "#3B6CFF"
    public var micDeviceUID: String? = nil
    public var localeIdentifier: String = "en-US"
    public var followMode: FollowMode = .wordTracking
    public var speakThreshold: Double = 0.18
    public var silenceTimeoutMs: Int = 700
    public var launchAtLogin: Bool = false
    public var scriptsFolderBookmark: Data? = nil
    public var lastScriptPath: String? = nil
    public var recentScripts: [String] = []
    public var panelHidden: Bool = false
    public var hasCompletedFirstLaunch: Bool = false

    public init() {}

    public static let key = "settings.v1"

    public var clampedAnchorIndex: Int { max(0, min(anchorIndex, visibleLines - 1)) }

    // Tolerant decoding: missing keys keep defaults.
    private enum CodingKeys: String, CodingKey {
        case fontFamily, fontSize, visibleLines, anchorIndex, scrollSpeed, sideExtension, cornerRadius,
             glowEnabled, glowColorHex, micDeviceUID, localeIdentifier, followMode, speakThreshold,
             silenceTimeoutMs, launchAtLogin, scriptsFolderBookmark, lastScriptPath, recentScripts,
             panelHidden, hasCompletedFirstLaunch, trackingMotion
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Settings()
        fontFamily = (try? c.decodeIfPresent(FontFamily.self, forKey: .fontFamily)) ?? d.fontFamily
        fontSize = (try? c.decodeIfPresent(Double.self, forKey: .fontSize)) ?? d.fontSize
        visibleLines = (try? c.decodeIfPresent(Int.self, forKey: .visibleLines)) ?? d.visibleLines
        anchorIndex = (try? c.decodeIfPresent(Int.self, forKey: .anchorIndex)) ?? d.anchorIndex
        trackingMotion = (try? c.decodeIfPresent(TrackingMotion.self, forKey: .trackingMotion)) ?? d.trackingMotion
        scrollSpeed = (try? c.decodeIfPresent(Double.self, forKey: .scrollSpeed)) ?? d.scrollSpeed
        sideExtension = (try? c.decodeIfPresent(Double.self, forKey: .sideExtension)) ?? d.sideExtension
        cornerRadius = (try? c.decodeIfPresent(Double.self, forKey: .cornerRadius)) ?? d.cornerRadius
        glowEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .glowEnabled)) ?? d.glowEnabled
        glowColorHex = (try? c.decodeIfPresent(String.self, forKey: .glowColorHex)) ?? d.glowColorHex
        micDeviceUID = try? c.decodeIfPresent(String.self, forKey: .micDeviceUID)
        localeIdentifier = (try? c.decodeIfPresent(String.self, forKey: .localeIdentifier)) ?? d.localeIdentifier
        followMode = (try? c.decodeIfPresent(FollowMode.self, forKey: .followMode)) ?? d.followMode
        speakThreshold = (try? c.decodeIfPresent(Double.self, forKey: .speakThreshold)) ?? d.speakThreshold
        silenceTimeoutMs = (try? c.decodeIfPresent(Int.self, forKey: .silenceTimeoutMs)) ?? d.silenceTimeoutMs
        launchAtLogin = (try? c.decodeIfPresent(Bool.self, forKey: .launchAtLogin)) ?? d.launchAtLogin
        scriptsFolderBookmark = try? c.decodeIfPresent(Data.self, forKey: .scriptsFolderBookmark)
        lastScriptPath = try? c.decodeIfPresent(String.self, forKey: .lastScriptPath)
        recentScripts = (try? c.decodeIfPresent([String].self, forKey: .recentScripts)) ?? []
        panelHidden = (try? c.decodeIfPresent(Bool.self, forKey: .panelHidden)) ?? false
        hasCompletedFirstLaunch = (try? c.decodeIfPresent(Bool.self, forKey: .hasCompletedFirstLaunch)) ?? false
    }
}

/// Observable wrapper that persists to UserDefaults under `settings.v1`.
public final class SettingsStore: ObservableObject {
    @Published public var settings: Settings {
        didSet { save() }
    }
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Settings.key),
           let decoded = try? JSONDecoder().decode(Settings.self, from: data) {
            settings = decoded
        } else {
            settings = Settings()
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(settings) {
            defaults.set(data, forKey: Settings.key)
        }
    }

    public func noteRecent(_ path: String) {
        var r = settings.recentScripts.filter { $0 != path }
        r.insert(path, at: 0)
        settings.recentScripts = Array(r.prefix(10))
        settings.lastScriptPath = path
    }
}
