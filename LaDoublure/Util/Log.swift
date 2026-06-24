import Foundation
import os

/// One unified logger for the app, mirroring the rest of the Atelier native stack.
enum Log {
    static let app = Logger(subsystem: "app.atelier.ladoublure", category: "app")
    static let ai = Logger(subsystem: "app.atelier.ladoublure", category: "ai")
    static let media = Logger(subsystem: "app.atelier.ladoublure", category: "media")
}
