import Foundation
import Speech
import AVFoundation

/// One transcribed segment of speech with its time window in the clip.
struct TranscriptSegment: Identifiable, Equatable {
    let id = UUID()
    var text: String
    var start: Double   // seconds
    var end: Double     // seconds
    var duration: Double { max(0, end - start) }
}

enum TranscribeError: LocalizedError {
    case permissionDenied
    case recognizerUnavailable
    case noSpeech
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .permissionDenied:
            return "La transcription a besoin de ta permission. Tu peux quand même marquer la réplique à la main."
        case .recognizerUnavailable:
            return "La reconnaissance vocale n'est pas dispo ici. Marque la réplique à la main."
        case .noSpeech:
            return "Aucune parole détectée dans ce clip. Marque la réplique à la main."
        case .failed(let m):
            return "Transcription : \(m)"
        }
    }
}

/// On-device speech transcription of a clip's audio into timed segments. Uses the Speech
/// framework with `requiresOnDeviceRecognition = true` where the device supports it (so the
/// audio never leaves the phone). Groups word-level timings into readable segments split on
/// pauses. Honest about its limits: if there's no speech or permission is denied, it throws a
/// friendly error and the UI lets the user mark the range by hand.
@MainActor
final class Transcriber {

    /// Request speech-recognition authorization, returning whether it's now authorized.
    static func requestAuthorization() async -> Bool {
        await withCheckedContinuation { cont in
            SFSpeechRecognizer.requestAuthorization { status in
                cont.resume(returning: status == .authorized)
            }
        }
    }

    static var isAuthorized: Bool {
        SFSpeechRecognizer.authorizationStatus() == .authorized
    }

    /// Transcribe the clip at `url` into timed segments.
    func transcribe(url: URL, lang: AppLang) async throws -> [TranscriptSegment] {
        guard Self.isAuthorized else { throw TranscribeError.permissionDenied }

        let localeID = lang == .fr ? "fr_CA" : "en_US"
        let recognizer = SFSpeechRecognizer(locale: Locale(identifier: localeID))
            ?? SFSpeechRecognizer()
        guard let recognizer, recognizer.isAvailable else {
            throw TranscribeError.recognizerUnavailable
        }

        let request = SFSpeechURLRecognitionRequest(url: url)
        request.shouldReportPartialResults = false
        request.taskHint = .dictation
        if recognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true
        }

        let result: SFSpeechRecognitionResult = try await withCheckedThrowingContinuation { cont in
            var resumed = false
            recognizer.recognitionTask(with: request) { res, error in
                if let error {
                    if !resumed { resumed = true; cont.resume(throwing: TranscribeError.failed(error.localizedDescription)) }
                    return
                }
                guard let res else { return }
                if res.isFinal {
                    if !resumed { resumed = true; cont.resume(returning: res) }
                }
            }
        }

        let segments = Self.segments(from: result.bestTranscription)
        if segments.isEmpty { throw TranscribeError.noSpeech }
        return segments
    }

    /// Group word-level segments into readable lines, splitting on long pauses or sentence
    /// punctuation, and capping segment length so each is tappable.
    private static func segments(from transcription: SFTranscription) -> [TranscriptSegment] {
        let words = transcription.segments
        guard !words.isEmpty else { return [] }

        var out: [TranscriptSegment] = []
        var currentWords: [String] = []
        var segStart: Double = words[0].timestamp
        var lastEnd: Double = words[0].timestamp + words[0].duration

        let pauseThreshold = 0.55        // seconds of silence that starts a new line
        let maxWordsPerSegment = 12

        func flush(end: Double) {
            let text = currentWords.joined(separator: " ").trimmingCharacters(in: .whitespaces)
            guard !text.isEmpty else { return }
            out.append(TranscriptSegment(text: text, start: segStart, end: max(end, segStart + 0.2)))
            currentWords.removeAll()
        }

        for (i, w) in words.enumerated() {
            let start = w.timestamp
            let end = w.timestamp + w.duration
            if i > 0 {
                let gap = start - lastEnd
                let endsSentence = currentWords.last.map { $0.hasSuffix(".") || $0.hasSuffix("?") || $0.hasSuffix("!") } ?? false
                if (gap >= pauseThreshold || endsSentence || currentWords.count >= maxWordsPerSegment),
                   !currentWords.isEmpty {
                    flush(end: lastEnd)
                    segStart = start
                }
            } else {
                segStart = start
            }
            currentWords.append(w.substring)
            lastEnd = end
        }
        flush(end: lastEnd)
        return out
    }
}
