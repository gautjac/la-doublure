import Foundation
import AVFoundation
import UIKit

/// Generates a first-frame thumbnail JPEG for a video asset. Used for library cards.
enum VideoThumb {
    /// Make a JPEG thumbnail near the start of the clip. Returns nil on failure.
    static func jpeg(for url: URL, maxPixel: CGFloat = 600, at seconds: Double = 0.1) async -> Data? {
        let asset = AVURLAsset(url: url)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: maxPixel, height: maxPixel)
        let time = CMTime(seconds: seconds, preferredTimescale: 600)
        do {
            let cg = try await image(generator, at: time)
            let ui = UIImage(cgImage: cg)
            return ui.jpegData(compressionQuality: 0.8)
        } catch {
            Log.media.error("Thumbnail failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    private static func image(_ generator: AVAssetImageGenerator, at time: CMTime) async throws -> CGImage {
        try await withCheckedThrowingContinuation { cont in
            generator.generateCGImageAsynchronously(for: time) { cg, _, error in
                if let cg {
                    cont.resume(returning: cg)
                } else {
                    cont.resume(throwing: error ?? NSError(domain: "VideoThumb", code: -1))
                }
            }
        }
    }
}
