import Foundation
import SwiftData

/// A finished dub the user saved into "Mes doublures". Stores the saved .mov file (by
/// relative filename within the app container — absolute URLs aren't stable across launches),
/// a JPEG thumbnail of the first frame, a title, the original line that was replaced, and
/// when it was made.
@Model
final class Doublure {
    @Attribute(.unique) var id: UUID
    var title: String
    /// The original transcribed line that was dubbed over (may be empty if marked manually).
    var originalLine: String
    /// The replacement line that was performed (Souffleur suggestion or the user's own).
    var spokenLine: String
    /// Filename (NOT absolute path) of the saved .mov inside the Doublures directory.
    var fileName: String
    /// A JPEG thumbnail of the first frame.
    @Attribute(.externalStorage) var thumbnailData: Data
    var createdAt: Date
    /// Duration of the dubbed range, seconds, for the card subtitle.
    var rangeSeconds: Double

    init(title: String,
         originalLine: String,
         spokenLine: String,
         fileName: String,
         thumbnailData: Data,
         rangeSeconds: Double,
         createdAt: Date = .now) {
        self.id = UUID()
        self.title = title
        self.originalLine = originalLine
        self.spokenLine = spokenLine
        self.fileName = fileName
        self.thumbnailData = thumbnailData
        self.rangeSeconds = rangeSeconds
        self.createdAt = createdAt
    }

    /// The resolved on-disk URL, rebuilt from the stable container directory each launch.
    var fileURL: URL {
        DoublureStore.doubluresDirectory.appendingPathComponent(fileName)
    }
}
