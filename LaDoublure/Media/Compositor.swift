import Foundation
import AVFoundation

enum CompositorError: LocalizedError {
    case noVideoTrack
    case trackInsertFailed(String)
    case exportFailed(String)
    case noExporter

    var errorDescription: String? {
        switch self {
        case .noVideoTrack:          return "Ce clip n'a pas de piste vidéo lisible."
        case .trackInsertFailed(let m): return "Montage : \(m)"
        case .exportFailed(let m):   return "Export : \(m)"
        case .noExporter:            return "Impossible de préparer l'export."
        }
    }
}

/// Builds the dubbed clip. It assembles an `AVMutableComposition` with:
///   1. the full original video track,
///   2. the original audio track, DUCKED to ~0 across [in,out] via an audio mix (1.0 elsewhere),
///   3. a second audio track holding the processed user take, inserted at the in-point.
/// Then exports the highest-quality .mov to temp and copies it into the app container.
///
/// Honest scope: this is audio REPLACEMENT over a marked range — no lip-sync, no cloning.
enum Compositor {

    /// - Parameters:
    ///   - videoURL: the imported source clip.
    ///   - takeURL: the processed user voice take (m4a).
    ///   - inPoint: range start, seconds.
    ///   - outPoint: range end, seconds.
    ///   - destinationName: filename to save under in the Doublures directory.
    /// - Returns: the saved .mov URL inside the Doublures directory.
    static func build(videoURL: URL,
                      takeURL: URL,
                      inPoint: Double,
                      outPoint: Double,
                      destinationName: String) async throws -> URL {

        let sourceAsset = AVURLAsset(url: videoURL)
        let takeAsset = AVURLAsset(url: takeURL)

        let composition = AVMutableComposition()

        // Durations / timing.
        let sourceDuration = try await sourceAsset.load(.duration)
        let timescale: CMTimeScale = 600
        let inT = CMTime(seconds: max(0, inPoint), preferredTimescale: timescale)
        let rawOut = CMTime(seconds: max(inPoint + 0.05, outPoint), preferredTimescale: timescale)
        let outT = min(rawOut, sourceDuration)
        let rangeDuration = CMTimeSubtract(outT, inT)

        // --- Video track (full) ---
        guard let srcVideo = try await sourceAsset.loadTracks(withMediaType: .video).first else {
            throw CompositorError.noVideoTrack
        }
        guard let compVideo = composition.addMutableTrack(withMediaType: .video,
                                                          preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw CompositorError.trackInsertFailed("piste vidéo")
        }
        let fullRange = CMTimeRange(start: .zero, duration: sourceDuration)
        do {
            try compVideo.insertTimeRange(fullRange, of: srcVideo, at: .zero)
            compVideo.preferredTransform = try await srcVideo.load(.preferredTransform)
        } catch {
            throw CompositorError.trackInsertFailed(error.localizedDescription)
        }

        // --- Original audio track (full), to be ducked across [in,out] ---
        var originalAudioParams: AVMutableAudioMixInputParameters?
        if let srcAudio = try await sourceAsset.loadTracks(withMediaType: .audio).first,
           let compOriginalAudio = composition.addMutableTrack(withMediaType: .audio,
                                                              preferredTrackID: kCMPersistentTrackID_Invalid) {
            do {
                try compOriginalAudio.insertTimeRange(fullRange, of: srcAudio, at: .zero)
            } catch {
                throw CompositorError.trackInsertFailed("audio original : \(error.localizedDescription)")
            }
            let params = AVMutableAudioMixInputParameters(track: compOriginalAudio)
            // 1.0 everywhere, with a short fade down into the range and back up after it,
            // so the original line drops out cleanly under the user's take.
            let fade = CMTime(seconds: 0.06, preferredTimescale: timescale)
            params.setVolume(1.0, at: .zero)
            params.setVolumeRamp(fromStartVolume: 1.0, toEndVolume: 0.0,
                                 timeRange: CMTimeRange(start: CMTimeSubtract(inT, fade), duration: fade))
            params.setVolume(0.0, at: inT)
            params.setVolumeRamp(fromStartVolume: 0.0, toEndVolume: 1.0,
                                 timeRange: CMTimeRange(start: outT, duration: fade))
            originalAudioParams = params
        }

        // --- User take track, inserted at the in-point ---
        var takeParams: AVMutableAudioMixInputParameters?
        if let takeTrack = try await takeAsset.loadTracks(withMediaType: .audio).first,
           let compTake = composition.addMutableTrack(withMediaType: .audio,
                                                      preferredTrackID: kCMPersistentTrackID_Invalid) {
            let takeDuration = try await takeAsset.load(.duration)
            // Insert the take, capped to the source's remaining length so it never runs past the clip.
            let maxLen = CMTimeSubtract(sourceDuration, inT)
            let useLen = min(takeDuration, maxLen)
            let takeRange = CMTimeRange(start: .zero, duration: useLen)
            do {
                try compTake.insertTimeRange(takeRange, of: takeTrack, at: inT)
            } catch {
                throw CompositorError.trackInsertFailed("take : \(error.localizedDescription)")
            }
            let p = AVMutableAudioMixInputParameters(track: compTake)
            p.setVolume(1.0, at: inT)
            takeParams = p
        }

        // --- Audio mix ---
        let mix = AVMutableAudioMix()
        var params: [AVMutableAudioMixInputParameters] = []
        if let originalAudioParams { params.append(originalAudioParams) }
        if let takeParams { params.append(takeParams) }
        mix.inputParameters = params

        // --- Export ---
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("export-\(UUID().uuidString).mov")
        try? FileManager.default.removeItem(at: tempURL)

        guard let exporter = AVAssetExportSession(asset: composition,
                                                  presetName: AVAssetExportPresetHighestQuality) else {
            throw CompositorError.noExporter
        }
        exporter.outputURL = tempURL
        exporter.outputFileType = .mov
        exporter.audioMix = mix
        exporter.shouldOptimizeForNetworkUse = true

        // Use the modern async export on iOS 18+, fall back to the status callback otherwise.
        if #available(iOS 18.0, *) {
            do {
                try await exporter.export(to: tempURL, as: .mov)
            } catch {
                throw CompositorError.exportFailed(error.localizedDescription)
            }
        } else {
            await exporter.export()
            if exporter.status != .completed {
                throw CompositorError.exportFailed(exporter.error?.localizedDescription ?? "statut \(exporter.status.rawValue)")
            }
        }

        // Move into the container's Doublures directory under the requested name.
        let dest = DoublureStore.doubluresDirectory.appendingPathComponent(destinationName)
        try? FileManager.default.removeItem(at: dest)
        do {
            try FileManager.default.moveItem(at: tempURL, to: dest)
        } catch {
            // If move fails (cross-volume), fall back to copy.
            try FileManager.default.copyItem(at: tempURL, to: dest)
            try? FileManager.default.removeItem(at: tempURL)
        }
        _ = rangeDuration
        return dest
    }
}
