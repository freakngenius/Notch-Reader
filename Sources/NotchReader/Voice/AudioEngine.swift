import AVFoundation
import Accelerate
import CoreAudio

enum AudioEngineError: Error { case noInputDevice }

/// Single AVAudioEngine with a tap on the input node. Publishes a smoothed voice level
/// (RMS → dB → 0…1, attack 40 ms, release 350 ms) and forwards buffers to the recogniser.
/// Runs only while playing or paused; stopped when idle.
final class AudioEngine {
    private let engine = AVAudioEngine()
    private(set) var isRunning = false
    private var smoothed = 0.0
    private let attack = 0.040
    private let release = 0.350

    /// Called on the audio thread with the smoothed level and a monotonic time.
    var onLevel: ((Double, TimeInterval) -> Void)?
    /// Called on the audio thread with each raw buffer.
    var onBuffer: ((AVAudioPCMBuffer) -> Void)?

    func start(deviceUID: String?) throws {
        if isRunning { return }
        let input = engine.inputNode
        if let uid = deviceUID, let id = AudioDevices.deviceID(forUID: uid), let unit = input.audioUnit {
            var deviceID = id
            let status = AudioUnitSetProperty(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0,
                                              &deviceID, UInt32(MemoryLayout<AudioDeviceID>.size))
            Log.v("audio: select input \(uid) → \(status == noErr ? "ok" : "status \(status)")")
        }
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw AudioEngineError.noInputDevice }
        smoothed = 0
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            self?.process(buffer)
        }
        engine.prepare()
        try engine.start()
        isRunning = true
        Log.v("audio: started \(format.sampleRate) Hz, \(format.channelCount) ch, interleaved=\(format.isInterleaved), device=\(deviceUID ?? "default")")
    }

    func stop() {
        guard isRunning else { return }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        isRunning = false
        smoothed = 0
        Log.v("audio: stopped")
    }

    /// Multichannel inputs (audio interfaces) often carry the microphone on one channel and
    /// silence on the others. Track per-channel energy and follow the loudest channel, with
    /// hysteresis so it does not flip on noise.
    private var channelEnergy: [Double] = []
    private var gatedSeen: [Bool] = []
    private(set) var activeChannel = 0
    /// Latest per-channel level in dBFS (diagnostics).
    private(set) var lastChannelDB: [Double] = []

    private func process(_ buffer: AVAudioPCMBuffer) {
        guard let data = buffer.floatChannelData, buffer.frameLength > 0 else { return }
        let n = vDSP_Length(buffer.frameLength)
        let channels = Int(buffer.format.channelCount)
        let dt = Double(buffer.frameLength) / buffer.format.sampleRate
        var rmsPerChannel = [Double](repeating: 0, count: channels)
        for c in 0..<channels {
            var meanSquare: Float = 0
            vDSP_measqv(data[c], 1, &meanSquare, n)
            rmsPerChannel[c] = Double(sqrt(meanSquare))
        }
        if channelEnergy.count != channels {
            channelEnergy = rmsPerChannel
            gatedSeen = [Bool](repeating: false, count: channels)
            activeChannel = rmsPerChannel.indices.max { rmsPerChannel[$0] < rmsPerChannel[$1] } ?? 0
        } else {
            let k = 1 - exp(-dt / 0.25)
            for c in 0..<channels {
                channelEnergy[c] += (rmsPerChannel[c] - channelEnergy[c]) * k
                // A channel that reaches digital silence is a real, gated microphone channel.
                // A channel that never does is a constant floor (noise reference) — once a
                // gated channel is known, only gated channels are candidates for the level.
                if rmsPerChannel[c] < 1e-5 { gatedSeen[c] = true }
            }
            let candidates = gatedSeen.contains(true) ? channelEnergy.indices.filter { gatedSeen[$0] } : Array(channelEnergy.indices)
            if let best = candidates.max(by: { channelEnergy[$0] < channelEnergy[$1] }), best != activeChannel {
                let forced = !candidates.contains(activeChannel)
                if forced || channelEnergy[best] > channelEnergy[activeChannel] * 1.5 + 1e-5 {
                    activeChannel = best
                    Log.v("audio: voice channel → \(best) of \(channels)\(forced ? " (gated channel preferred)" : "")")
                }
            }
        }
        lastChannelDB = rmsPerChannel.map { 20 * log10(max($0, 1e-7)) }
        let rms = rmsPerChannel[activeChannel]
        let db = 20 * log10(max(rms, 1e-7))
        let norm = min(1, max(0, (db + 50) / 35))   // −50 dB → 0, −15 dB → 1
        let tau = norm > smoothed ? attack : release
        smoothed += (norm - smoothed) * (1 - exp(-dt / tau))
        onLevel?(smoothed, ProcessInfo.processInfo.systemUptime)
        if channels == 1 {
            onBuffer?(buffer)
        } else if let mono = monoMix(of: buffer) {
            onBuffer?(mono)
        }
    }

    /// Mono float32 mix of all channels (scaled by 1/√n) for the recogniser, so speech is
    /// heard from the first word whichever channel carries it.
    private func monoMix(of buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        guard let src = buffer.floatChannelData,
              let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: buffer.format.sampleRate, channels: 1, interleaved: false),
              let mono = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: buffer.frameLength),
              let dst = mono.floatChannelData else { return nil }
        let n = vDSP_Length(buffer.frameLength)
        let channels = Int(buffer.format.channelCount)
        vDSP_vclr(dst[0], 1, n)
        for c in 0..<channels { vDSP_vadd(dst[0], 1, src[c], 1, dst[0], 1, n) }
        var scale = Float(1.0 / sqrt(Double(channels)))
        vDSP_vsmul(dst[0], 1, &scale, dst[0], 1, n)
        mono.frameLength = buffer.frameLength
        return mono
    }
}
