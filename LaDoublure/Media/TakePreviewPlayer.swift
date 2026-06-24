import Foundation
import AVFoundation
import Observation

/// A tiny one-shot player for previewing a recorded / processed take. Wraps AVAudioPlayer
/// and publishes a simple isPlaying flag for the UI.
@MainActor
@Observable
final class TakePreviewPlayer: NSObject {
    private(set) var isPlaying = false
    private var player: AVAudioPlayer?

    func play(url: URL) {
        stop()
        // Make sure we route to the speaker for preview.
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default)
        try? session.setActive(true)
        do {
            let p = try AVAudioPlayer(contentsOf: url)
            p.delegate = self
            p.prepareToPlay()
            guard p.play() else { return }
            player = p
            isPlaying = true
        } catch {
            Log.media.error("Take preview failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    func stop() {
        player?.stop()
        player = nil
        isPlaying = false
    }
}

extension TakePreviewPlayer: AVAudioPlayerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in self.isPlaying = false }
    }
}
