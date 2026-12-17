import AVFoundation
import Foundation
import NotchReaderCore

/// Owns the audio engine, recogniser, aligner and VAD, and drives the Player in both follow modes.
@MainActor
final class VoicePipeline {
    private let audio = AudioEngine()
    private var recognizer: Recognizer?
    private var aligner: Aligner?
    private var vad = VoiceActivity()
    private var scrollTimer: Timer?
    private var lastTick: TimeInterval = 0
    private(set) var isSpeaking = false
    private var starting = false

    private unowned let player: Player
    private let voice: VoiceLevelModel
    var settings: () -> NotchReaderCore.Settings
    /// Notice to show in the hover strip (nil clears it), with an optional action.
    var onNotice: (String?, (() -> Void)?) -> Void = { _, _ in }
    /// The pipeline had to force speak-to-scroll because speech recognition is unavailable.
    var onForceSpeakToScroll: () -> Void = {}

    init(player: Player, voice: VoiceLevelModel, settings: @escaping () -> NotchReaderCore.Settings) {
        self.player = player
        self.voice = voice
        self.settings = settings
    }

    var isAudioRunning: Bool { audio.isRunning }

    // MARK: - Lifecycle driven by player state

    func playerStateChanged(_ state: PlayerState) {
        switch state {
        case .playing, .paused:
            startIfNeeded()
            updateScrollTimer()
        case .idle, .loaded, .finished:
            stop()
        }
    }

    func modeChanged() {
        guard audio.isRunning else { return }
        configureMode()
    }

    /// New document or live edit: rebuild the aligner around the player's cursor.
    func documentChanged() {
        guard let doc = player.document else { return }
        aligner = Aligner(scriptTokens: doc.tokens.map(\.text))
        aligner?.reset(cursor: player.cursor)
        recognizer?.contextualStrings = doc.contextualStrings()
    }

    /// Manual nudge or restart: the aligner follows the player.
    func resyncCursor() {
        aligner?.reset(cursor: player.cursor)
    }

    func deviceChanged() {
        guard audio.isRunning else { return }
        stop()
        startIfNeeded()
    }

    // MARK: - Start / stop

    private func startIfNeeded() {
        guard !audio.isRunning, !starting else { return }
        starting = true
        Task { @MainActor in
            defer { starting = false }
            let mic = await Permissions.requestMic()
            guard mic else {
                onNotice("Microphone access denied — enable it in System Settings", { Permissions.openMicrophoneSettings() })
                return
            }
            guard player.state == .playing || player.state == .paused else { return }
            do {
                try audio.start(deviceUID: settings().micDeviceUID)
            } catch {
                onNotice("No microphone input available", nil)
                Log.e("audio start failed: \(error)")
                return
            }
            audio.onLevel = { [weak self] level, t in
                DispatchQueue.main.async { self?.level(level, at: t) }
            }
            audio.onBuffer = { [weak self] buffer in
                self?.recognizer?.append(buffer)
            }
            await configureModeAsync()
        }
    }

    private func stop() {
        scrollTimer?.invalidate()
        scrollTimer = nil
        recognizer?.stop()
        recognizer = nil
        audio.stop()
        vad.reset()
        isSpeaking = false
        voice.level = 0
    }

    private func configureMode() {
        Task { @MainActor in await configureModeAsync() }
    }

    private func configureModeAsync() async {
        let s = settings()
        if s.followMode == .wordTracking {
            let status = await Permissions.requestSpeech()
            let locale = Locale(identifier: s.localeIdentifier)
            if status != .authorized {
                onNotice("Speech recognition denied — using speak-to-scroll", { Permissions.openSpeechSettings() })
                onForceSpeakToScroll()
                return
            }
            if !Recognizer.isAvailable(locale: locale) {
                onNotice("On-device recognition unavailable for \(s.localeIdentifier) — using speak-to-scroll", nil)
                onForceSpeakToScroll()
                return
            }
            onNotice(nil, nil)
            startRecognizer(locale: locale)
        } else {
            onNotice(nil, nil)
            recognizer?.stop()
            recognizer = nil
        }
        updateScrollTimer()
    }

    private func startRecognizer(locale: Locale) {
        if let r = recognizer, r.locale == locale, r.isRunning { return }
        recognizer?.stop()
        let r = Recognizer(locale: locale)
        r.contextualStrings = player.document?.contextualStrings() ?? []
        if aligner == nil { documentChanged() }
        aligner?.reset(cursor: player.cursor)
        r.onWords = { [weak self] words in self?.recognized(words) }
        r.onError = { [weak self] error in
            Log.e("recognizer: \(error.localizedDescription)")
            self?.onNotice("Speech recognition failed — using speak-to-scroll", nil)
            self?.onForceSpeakToScroll()
        }
        recognizer = r
        r.start()
    }

    // MARK: - Per-sample handlers

    private var lastLevelLog: TimeInterval = 0

    /// Slow-rising, fast-falling estimate of the steady background level, so a constant noise
    /// floor (a fan, an interface channel that never goes quiet) does not read as speech.
    private var noiseFloor = 0.0
    private var effectiveThreshold = 0.18

    private func level(_ level: Double, at t: TimeInterval) {
        voice.level = level
        noiseFloor += (level - noiseFloor) * (level < noiseFloor ? 0.3 : 0.003)
        effectiveThreshold = max(settings().speakThreshold, noiseFloor + 0.12)
        if Log.verbose, t - lastLevelLog > 2 {
            lastLevelLog = t
            let dbs = audio.lastChannelDB.map { String(format: "%.0f", $0) }.joined(separator: "/")
            Log.v(String(format: "voice: level=%.2f floor=%.2f thr=%.2f vad=%@ channel=%d dB=[%@] recognizer=%@", level, noiseFloor, effectiveThreshold, isSpeaking ? "speaking" : "silent", audio.activeChannel, dbs, recognizer?.isRunning == true ? "on" : "off"))
        }
        let s = settings()
        if vad.silenceTimeout != Double(s.silenceTimeoutMs) / 1000 {
            vad = VoiceActivity(speakThreshold: effectiveThreshold, onsetMs: 80, silenceTimeoutMs: Double(s.silenceTimeoutMs))
        }
        vad.speakThreshold = effectiveThreshold
        isSpeaking = vad.process(level: level, at: t) == .speaking
    }

    private func recognized(_ words: [String]) {
        guard player.state == .playing, let aligner else { return }
        if let cursor = aligner.update(words: words, at: ProcessInfo.processInfo.systemUptime) {
            Log.v("align: cursor → \(cursor) score=\(String(format: "%.2f", aligner.lastScore)) words=\(words.suffix(6).joined(separator: " "))")
            player.setCursor(cursor)
        }
    }

    /// 60 Hz integrator, only while playing in speak-to-scroll.
    private func updateScrollTimer() {
        let want = player.state == .playing && settings().followMode == .speakToScroll && audio.isRunning
        if want, scrollTimer == nil {
            lastTick = ProcessInfo.processInfo.systemUptime
            scrollTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.tick() }
            }
            scrollTimer?.tolerance = 0.002
        } else if !want {
            scrollTimer?.invalidate()
            scrollTimer = nil
        }
    }

    private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        let dt = min(0.1, now - lastTick)
        lastTick = now
        player.advance(dt: dt, speaking: isSpeaking)
    }
}
