import AVFoundation
import Speech

/// On-device speech recognition wrapper. Apple ends buffer requests after roughly a minute,
/// so the task is restarted every 50 s (and on any error) without touching the audio tap.
/// The last words of each finished task are kept so the aligner sees a continuous stream.
final class Recognizer {
    let locale: Locale
    private let recognizer: SFSpeechRecognizer?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var restartTimer: Timer?
    private var generation = 0
    private var committed: [String] = []
    private var current: [String] = []
    private let lock = NSLock()
    private var lastResultLog = Date.distantPast
    private(set) var isRunning = false

    var contextualStrings: [String] = []
    /// Most recent words (committed tail + current partial), on the main queue.
    var onWords: (([String]) -> Void)?
    var onError: ((Error) -> Void)?

    static let restartInterval: TimeInterval = 50

    init(locale: Locale) {
        self.locale = locale
        recognizer = SFSpeechRecognizer(locale: locale)
        recognizer?.queue = .main
    }

    static func isAvailable(locale: Locale) -> Bool {
        guard let r = SFSpeechRecognizer(locale: locale) else { return false }
        return r.isAvailable && r.supportsOnDeviceRecognition
    }

    func start() {
        guard !isRunning else { return }
        isRunning = true
        committed = []
        current = []
        startTask()
        restartTimer = Timer.scheduledTimer(withTimeInterval: Recognizer.restartInterval, repeats: true) { [weak self] _ in
            Log.v("recognizer: scheduled restart")
            self?.rotate()
        }
    }

    func stop() {
        guard isRunning else { return }
        isRunning = false
        restartTimer?.invalidate()
        restartTimer = nil
        generation += 1
        lock.lock(); let r = request; request = nil; lock.unlock()
        r?.endAudio()
        task?.cancel()
        task = nil
        committed = []
        current = []
    }

    /// Audio thread.
    func append(_ buffer: AVAudioPCMBuffer) {
        lock.lock(); let r = request; lock.unlock()
        r?.append(buffer)
    }

    // MARK: - Task lifecycle

    private func startTask() {
        guard let recognizer, recognizer.isAvailable else {
            onError?(NSError(domain: "NotchReader", code: 1, userInfo: [NSLocalizedDescriptionKey: "Speech recognizer unavailable"]))
            return
        }
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        req.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition
        req.taskHint = .dictation
        if !contextualStrings.isEmpty { req.contextualStrings = contextualStrings }
        lock.lock(); request = req; lock.unlock()
        generation += 1
        let gen = generation
        current = []
        task = recognizer.recognitionTask(with: req) { [weak self] result, error in
            guard let self, gen == self.generation else { return }
            if let result {
                self.current = result.bestTranscription.segments.map(\.substring)
                if Log.verbose, Date().timeIntervalSince(self.lastResultLog) > 1 {
                    self.lastResultLog = Date()
                    Log.v("recognizer: \(self.current.count) words …\(self.current.suffix(8).joined(separator: " "))")
                }
                self.onWords?(self.committed + self.current)
                if result.isFinal { self.taskEnded(error: nil) }
            } else if let error {
                self.taskEnded(error: error)
            }
        }
        Log.v("recognizer: task \(gen) started (onDevice=\(req.requiresOnDeviceRecognition))")
    }

    /// Ends the current task gracefully; the final result triggers a fresh task.
    private func rotate() {
        lock.lock(); let r = request; lock.unlock()
        if r != nil { r?.endAudio() } else { startTask() }
    }

    private func taskEnded(error: Error?) {
        committed = Array((committed + current).suffix(12))
        current = []
        task = nil
        lock.lock(); request = nil; lock.unlock()
        if let error {
            let ns = error as NSError
            // 216 = task cancelled, 1110 = no speech detected: both routine.
            if !(ns.code == 216 || ns.code == 1110) { Log.v("recognizer: error \(ns.domain) \(ns.code): \(ns.localizedDescription)") }
        }
        guard isRunning else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            guard let self, self.isRunning, self.task == nil else { return }
            self.startTask()
        }
    }
}
