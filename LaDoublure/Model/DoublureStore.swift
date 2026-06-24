import Foundation
import SwiftData

/// Builds the SwiftData container for the library and owns the on-disk locations for the
/// app's media. Local-first: a plain on-disk store (no CloudKit). Falls back to in-memory
/// on failure so the app always launches.
enum DoublureStore {
    static func makeContainer() -> ModelContainer {
        let schema = Schema([Doublure.self])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
        do {
            return try ModelContainer(for: schema, configurations: [config])
        } catch {
            Log.app.error("SwiftData container failed (\(error.localizedDescription, privacy: .public)); falling back to in-memory.")
            let mem = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
            return try! ModelContainer(for: schema, configurations: [mem])
        }
    }

    // MARK: - Media directories (Application Support, excluded from iCloud backup churn)

    private static var appSupport: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = base.appendingPathComponent("LaDoublure", isDirectory: true)
        ensure(dir)
        return dir
    }

    /// Where finished dubs live. Stable across launches.
    static var doubluresDirectory: URL {
        let dir = appSupport.appendingPathComponent("Doublures", isDirectory: true)
        ensure(dir)
        return dir
    }

    /// Where the in-progress imported clip + recordings live while editing.
    static var workingDirectory: URL {
        let dir = appSupport.appendingPathComponent("Working", isDirectory: true)
        ensure(dir)
        return dir
    }

    /// Clear the working directory (called when an editor session starts fresh).
    static func resetWorking() {
        try? FileManager.default.removeItem(at: workingDirectory)
        ensure(workingDirectory)
    }

    private static func ensure(_ url: URL) {
        if !FileManager.default.fileExists(atPath: url.path) {
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        }
    }
}
