import Foundation
import Observation
import AVFoundation

/// The shared state for one editing session: the imported clip, its transcript, the marked
/// in/out range, the chosen line, the recorded + processed take, and the chosen FX. Owned by
/// `EditorFlowView` and passed down to each step. Kept on the main actor since it backs UI.
@MainActor
@Observable
final class EditorSession {
    /// The imported clip, copied into the working directory.
    var clipURL: URL?
    /// Total clip duration (seconds), loaded after import.
    var clipDuration: Double = 0

    /// Transcript segments (empty if none / manual).
    var transcript: [TranscriptSegment] = []
    var transcriptAttempted = false
    var transcriptError: String?

    /// The marked range.
    var inPoint: Double = 0
    var outPoint: Double = 0
    /// The original line text for the marked range (from a tapped segment, or empty if manual).
    var originalLine: String = ""

    /// The line the user intends to perform (defaults to original; Souffleur can replace it).
    var lineToPerform: String = ""

    /// The raw recorded take.
    var takeURL: URL?
    /// The selected FX preset.
    var preset: VoicePreset = .naturel
    /// The processed take URL (preset applied). May equal takeURL for .naturel.
    var processedTakeURL: URL?

    var hasRange: Bool { outPoint > inPoint + 0.05 }
    var rangeSeconds: Double { max(0, outPoint - inPoint) }

    /// Reset everything for a brand-new clip.
    func reset() {
        clipURL = nil
        clipDuration = 0
        transcript = []
        transcriptAttempted = false
        transcriptError = nil
        inPoint = 0
        outPoint = 0
        originalLine = ""
        lineToPerform = ""
        takeURL = nil
        preset = .naturel
        processedTakeURL = nil
        DoublureStore.resetWorking()
    }

    /// Adopt a tapped transcript segment as the marked range + original line.
    func adopt(segment: TranscriptSegment) {
        inPoint = segment.start
        outPoint = min(segment.end, clipDuration)
        originalLine = segment.text
        lineToPerform = segment.text
    }

    /// Load the clip duration once it's imported.
    func loadDuration() async {
        guard let clipURL else { return }
        let asset = AVURLAsset(url: clipURL)
        if let dur = try? await asset.load(.duration) {
            clipDuration = dur.seconds
            if outPoint <= inPoint { outPoint = min(clipDuration, 3) }
        }
    }
}
