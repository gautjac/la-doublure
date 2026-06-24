import Foundation
import Security

/// A tiny generic-password Keychain wrapper for the one secret La Doublure holds: the
/// user's Anthropic API key (used only by the optional Souffleur). The key never touches
/// `UserDefaults` or disk in the clear, and nothing else leaves the device except the
/// original line text the user explicitly asks Claude to riff on.
/// (Pattern lifted verbatim from the Atelier house style — Pareidolia / Le Volet.)
enum Keychain {
    private static let service = "app.atelier.ladoublure"
    private static let account = "anthropic-api-key"

    /// Store (or overwrite) the API key. An empty/whitespace value deletes it.
    @discardableResult
    static func setAPIKey(_ value: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return deleteAPIKey() }
        guard let data = trimmed.data(using: .utf8) else { return false }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        let attrs: [String: Any] = [kSecValueData as String: data]
        let s = SecItemUpdate(query as CFDictionary, attrs as CFDictionary)
        if s == errSecSuccess { return true }
        if s == errSecItemNotFound {
            var add = query
            add[kSecValueData as String] = data
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
        }
        return false
    }

    static func apiKey() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              let key = String(data: data, encoding: .utf8) else { return nil }
        return key
    }

    static var hasAPIKey: Bool { apiKey() != nil }

    @discardableResult
    static func deleteAPIKey() -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        let st = SecItemDelete(query as CFDictionary)
        return st == errSecSuccess || st == errSecItemNotFound
    }
}
