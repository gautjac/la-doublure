import Foundation
import AVFoundation
import Observation

/// Records the user's voice take to an m4a, exposing a live normalized level (0–1) and an
/// elapsed-time readout for the VU meter UI. Runs the recorder on the main actor for simple
/// UI state; AVAudioRecorder itself is lightweight enough not to need a background queue.
@MainActor
@Observable
final class AudioRecorder: NSObject {
    /// Live normalized input level, 0…1, smoothed for the meter.
    private(set) var level: Double = 0
    /// Elapsed recording time, seconds.
    private(set) var elapsed: Double = 0
    private(set) var isRecording = false
    /// The most recent finished recording, if any.
    private(set) var recordedURL: URL?

    private var recorder: AVAudioRecorder?
    private var meterTimer: Timer?

    /// Request microphone permission. Returns whether granted.
    static func requestPermission() async -> Bool {
        await withCheckedContinuation { cont in
            AVAudioApplication.requestRecordPermission { granted in
                cont.resume(returning: granted)
            }
        }
    }

    static var hasPermission: Bool {
        AVAudioApplication.shared.recordPermission == .granted
    }

    /// Configure the shared audio session for play-and-record (so the clip can loop while
    /// recording the take).
    func configureSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playAndRecord,
                                    mode: .default,
                                    options: [.defaultToSpeaker])
            try session.setActive(true)
        } catch {
            Log.media.error("Audio session config failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Start a fresh recording to a unique m4a in the working directory.
    @discardableResult
    func start() -> Bool {
        stop()
        configureSession()
        let url = DoublureStore.workingDirectory
            .appendingPathComponent("take-\(Int(Date().timeIntervalSince1970)).m4a")
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 44_100.0,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
        ]
        do {
            let rec = try AVAudioRecorder(url: url, settings: settings)
            rec.isMeteringEnabled = true
            rec.delegate = self
            guard rec.record() else {
                Log.media.error("AVAudioRecorder.record() returned false")
                return false
            }
            recorder = rec
            isRecording = true
            elapsed = 0
            level = 0
            startMeter()
            return true
        } catch {
            Log.media.error("Recorder start failed: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    /// Stop recording; keeps `recordedURL` pointing at the finished file.
    func stop() {
        meterTimer?.invalidate()
        meterTimer = nil
        if let rec = recorder, rec.isRecording {
            rec.stop()
            recordedURL = rec.url
        }
        recorder = nil
        isRecording = false
        level = 0
    }

    /// Forget the current take (used before a re-record so stale state doesn't linger).
    func clearTake() {
        recordedURL = nil
        elapsed = 0
    }

    private func startMeter() {
        meterTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    private func tick() {
        guard let rec = recorder, rec.isRecording else { return }
        rec.updateMeters()
        let power = rec.averagePower(forChannel: 0)   // dB, ~ -160…0
        // Map dB to 0…1 with a usable noise floor.
        let floor: Float = -50
        let clamped = max(floor, min(0, power))
        let norm = Double((clamped - floor) / (0 - floor))
        // Smooth a touch for a calmer meter.
        level = level * 0.4 + norm * 0.6
        elapsed = rec.currentTime
    }
}

extension AudioRecorder: AVAudioRecorderDelegate {
    nonisolated func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        Task { @MainActor in
            if flag { self.recordedURL = recorder.url }
        }
    }
}
