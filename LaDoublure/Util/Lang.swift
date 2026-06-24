import Foundation

/// The app's working language for AI prose. FR-first: defaults to French unless the device's
/// preferred language is English. (The model gets told which to answer in.)
enum AppLang: String {
    case fr
    case en

    static var current: AppLang {
        let pref = Locale.preferredLanguages.first ?? "fr"
        return pref.lowercased().hasPrefix("en") ? .en : .fr
    }
}
