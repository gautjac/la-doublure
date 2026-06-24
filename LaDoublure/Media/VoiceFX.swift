import Foundation
import AVFoundation

/// A voice-FX preset. Honest scope: these are pitch / rate / EQ-flavoured transforms on the
/// user's own recorded take — NOT voice cloning. Each is a quick, fun character.
enum VoicePreset: String, CaseIterable, Identifiable {
    case naturel    // no change
    case lutin      // high pitch (elf)
    case geant      // low pitch (giant)
    case radio      // slight pitch + telephone band feel
    case ralenti    // slower (and a touch lower)

    var id: String { rawValue }

    var title: String {
        switch self {
        case .naturel: return "Naturel"
        case .lutin:   return "Lutin"
        case .geant:   return "Géant"
        case .radio:   return "Radio"
        case .ralenti: return "Ralenti"
        }
    }

    var symbol: String {
        switch self {
        case .naturel: return "person.wave.2"
        case .lutin:   return "sparkles"
        case .geant:   return "tortoise"
        case .radio:   return "antenna.radiowaves.left.and.right"
        case .ralenti: return "gauge.with.dots.needle.33percent"
        }
    }

    /// Pitch shift in cents (100 cents = one semitone).
    var pitchCents: Float {
        switch self {
        case .naturel: return 0
        case .lutin:   return 650
        case .geant:   return -550
        case .radio:   return 120
        case .ralenti: return -180
        }
    }

    /// Playback-rate factor for the time-pitch unit (1 = unchanged). Below 1 = slower/longer.
    var rate: Float {
        switch self {
        case .ralenti: return 0.78
        default:       return 1.0
        }
    }

    /// Whether to apply the "telephone band" EQ flavour.
    var radioBand: Bool { self == .radio }

    var isIdentity: Bool { self == .naturel }
}

enum VoiceFXError: LocalizedError {
    case readFailed(String)
    case engineFailed(String)
    case writeFailed(String)

    var errorDescription: String? {
        switch self {
        case .readFailed(let m):   return "Lecture du take : \(m)"
        case .engineFailed(let m): return "Traitement audio : \(m)"
        case .writeFailed(let m):  return "Écriture du take traité : \(m)"
        }
    }
}

/// Processes a recorded take through AVAudioEngine in OFFLINE manual-rendering mode,
/// applying an `AVAudioUnitTimePitch` (pitch + rate) and an optional band-pass EQ for the
/// "Radio" preset, then writes the result to a new m4a. Pure on-device DSP.
enum VoiceFX {

    /// Apply `preset` to the take at `input`, writing a processed m4a and returning its URL.
    /// "Naturel" simply returns the original URL (no-op) so we don't re-encode needlessly.
    static func process(input: URL, preset: VoicePreset) throws -> URL {
        if preset.isIdentity { return input }

        let inFile: AVAudioFile
        do {
            inFile = try AVAudioFile(forReading: input)
        } catch {
            throw VoiceFXError.readFailed(error.localizedDescription)
        }
        let format = inFile.processingFormat
        let totalFrames = inFile.length

        let engine = AVAudioEngine()
        let player = AVAudioPlayerNode()
        let timePitch = AVAudioUnitTimePitch()
        timePitch.pitch = preset.pitchCents
        timePitch.rate = preset.rate

        engine.attach(player)
        engine.attach(timePitch)

        // Optional "radio" band-pass EQ.
        let eq = AVAudioUnitEQ(numberOfBands: 2)
        if preset.radioBand {
            let low = eq.bands[0]
            low.filterType = .highPass
            low.frequency = 500
            low.bypass = false
            let high = eq.bands[1]
            high.filterType = .lowPass
            high.frequency = 3000
            high.bypass = false
            eq.globalGain = 3
            engine.attach(eq)
            engine.connect(player, to: timePitch, format: format)
            engine.connect(timePitch, to: eq, format: format)
            engine.connect(eq, to: engine.mainMixerNode, format: format)
        } else {
            engine.connect(player, to: timePitch, format: format)
            engine.connect(timePitch, to: engine.mainMixerNode, format: format)
        }

        // Offline manual rendering.
        let sampleRate = format.sampleRate
        let renderBufferFrames: AVAudioFrameCount = 4096
        do {
            try engine.enableManualRenderingMode(.offline,
                                                 format: format,
                                                 maximumFrameCount: renderBufferFrames)
        } catch {
            throw VoiceFXError.engineFailed(error.localizedDescription)
        }

        do {
            try engine.start()
        } catch {
            throw VoiceFXError.engineFailed(error.localizedDescription)
        }
        player.scheduleFile(inFile, at: nil)
        player.play()

        // Output file: AAC m4a alongside the source.
        let outURL = DoublureStore.workingDirectory
            .appendingPathComponent("fx-\(preset.rawValue)-\(Int(Date().timeIntervalSince1970)).m4a")
        try? FileManager.default.removeItem(at: outURL)

        let outSettings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: Int(format.channelCount),
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
        ]
        let outFile: AVAudioFile
        do {
            outFile = try AVAudioFile(forWriting: outURL, settings: outSettings)
        } catch {
            engine.stop()
            throw VoiceFXError.writeFailed(error.localizedDescription)
        }

        guard let buffer = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat,
                                            frameCapacity: renderBufferFrames) else {
            engine.stop()
            throw VoiceFXError.engineFailed("buffer init")
        }

        // Estimate output frame count, padded for the rate stretch + a tail.
        let stretched = Double(totalFrames) / Double(max(0.1, preset.rate))
        let estimatedOutFrames = AVAudioFramePosition(stretched) + AVAudioFramePosition(sampleRate)  // +1s tail

        do {
            while engine.manualRenderingSampleTime < estimatedOutFrames {
                let remaining = estimatedOutFrames - engine.manualRenderingSampleTime
                let toRender = AVAudioFrameCount(min(Int64(buffer.frameCapacity), remaining))
                let status = try engine.renderOffline(toRender, to: buffer)
                switch status {
                case .success:
                    if buffer.frameLength > 0 {
                        try outFile.write(from: buffer)
                    }
                case .insufficientDataFromInputNode:
                    // Player exhausted — stop once we've drained.
                    if !player.isPlaying { return finish(engine, outURL) }
                case .cannotDoInCurrentContext, .error:
                    engine.stop()
                    throw VoiceFXError.engineFailed("render status \(status.rawValue)")
                @unknown default:
                    engine.stop()
                    throw VoiceFXError.engineFailed("unknown render status")
                }
                if !player.isPlaying && buffer.frameLength == 0 {
                    break
                }
            }
        } catch let e as VoiceFXError {
            throw e
        } catch {
            engine.stop()
            throw VoiceFXError.engineFailed(error.localizedDescription)
        }

        return finish(engine, outURL)
    }

    private static func finish(_ engine: AVAudioEngine, _ url: URL) -> URL {
        engine.stop()
        return url
    }
}
