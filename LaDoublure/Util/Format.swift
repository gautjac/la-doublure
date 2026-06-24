import Foundation

/// Small formatting helpers shared across the editor and library.
enum Fmt {
    /// A tight clock for timeline positions: "0:04", "1:23", or "0:04.2" with tenths.
    static func clock(_ seconds: Double, tenths: Bool = false) -> String {
        let s = max(0, seconds)
        let whole = Int(s)
        let m = whole / 60
        let sec = whole % 60
        if tenths {
            let frac = Int((s - Double(whole)) * 10)
            return String(format: "%d:%02d.%d", m, sec, frac)
        }
        return String(format: "%d:%02d", m, sec)
    }

    /// A friendly relative-ish date for library cards.
    static func libraryDate(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: AppLang.current == .fr ? "fr_CA" : "en_CA")
        f.dateStyle = .medium
        f.timeStyle = .short
        return f.string(from: date)
    }
}
