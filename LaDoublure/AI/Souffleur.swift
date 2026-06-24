import Foundation

// MARK: - Errors

enum SouffleurError: LocalizedError {
    case missingKey
    case http(status: Int, message: String)
    case noToolUse
    case decoding(String)
    case transport(String)

    var errorDescription: String? {
        switch self {
        case .missingKey:
            return "Aucune clé API. Ajoute-la dans les Réglages pour réveiller le Souffleur."
        case .http(let status, let message):
            return "Erreur \(status) : \(message)"
        case .noToolUse:
            return "Le Souffleur n'a rien renvoyé de lisible. Réessaie."
        case .decoding(let detail):
            return "Lecture impossible : \(detail)"
        case .transport(let detail):
            return "Réseau : \(detail)"
        }
    }
}

// MARK: - Client

/// The optional "Souffleur" (prompter). Given the original line the user marked, it asks
/// `claude-opus-4-8` for three funnier alternate French lines to perform — kept to roughly
/// the same length/timing so they still fit the marked range. A forced `tool_use` makes the
/// model return STRICT structured JSON (`{ lines: [string, string, string] }`) instead of
/// prose. This is the ONLY thing that ever leaves the device, and only when the user taps
/// the button with their own API key in the Keychain.
///
/// `Sendable` + `async` so the UI can await proposals without blocking.
struct Souffleur: Sendable {
    private let model = "claude-opus-4-8"
    private let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!
    private let anthropicVersion = "2023-06-01"

    /// Propose three funnier alternate dub lines for `original`.
    func propose(original: String, lang: AppLang) async throws -> [String] {
        guard let key = Keychain.apiKey(), !key.isEmpty else { throw SouffleurError.missingKey }

        let trimmed = original.trimmingCharacters(in: .whitespacesAndNewlines)
        let lineForPrompt = trimmed.isEmpty
            ? "(Aucune réplique transcrite — invente une réplique courte et punchée à doubler.)"
            : trimmed

        let schema: [String: Any] = [
            "type": "object",
            "additionalProperties": false,
            "properties": [
                "lines": [
                    "type": "array",
                    "description": "Exactement trois répliques de rechange, plus drôles, à performer.",
                    "minItems": 3,
                    "maxItems": 3,
                    "items": ["type": "string"],
                ],
            ],
            "required": ["lines"],
        ]

        let body: [String: Any] = [
            "model": model,
            "max_tokens": 1024,
            "system": systemPrompt(lang),
            "tools": [[
                "name": "propose_lines",
                "description": "Renvoie exactement trois répliques de rechange, plus drôles, de longueur comparable à l'originale.",
                "input_schema": schema,
            ]],
            "tool_choice": ["type": "tool", "name": "propose_lines"],
            "messages": [[
                "role": "user",
                "content": [[
                    "type": "text",
                    "text": "Réplique originale à doubler :\n\n« \(lineForPrompt) »\n\nPropose-moi trois répliques de rechange, plus drôles, à dire par-dessus.",
                ]],
            ]],
        ]

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue(key, forHTTPHeaderField: "x-api-key")
        request.setValue(anthropicVersion, forHTTPHeaderField: "anthropic-version")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        request.timeoutInterval = 90

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw SouffleurError.transport(error.localizedDescription)
        }

        guard let http = response as? HTTPURLResponse else {
            throw SouffleurError.transport("réponse non-HTTP")
        }
        guard (200..<300).contains(http.statusCode) else {
            throw SouffleurError.http(status: http.statusCode, message: Self.errorMessage(from: data))
        }

        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let content = root["content"] as? [[String: Any]],
              let toolUse = content.first(where: { ($0["type"] as? String) == "tool_use" }),
              let input = toolUse["input"] as? [String: Any] else {
            throw SouffleurError.noToolUse
        }
        guard let lines = input["lines"] as? [String] else {
            throw SouffleurError.decoding("clé « lines » manquante")
        }
        let cleaned = lines
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !cleaned.isEmpty else { throw SouffleurError.noToolUse }
        return cleaned
    }

    // MARK: System prompt

    private func systemPrompt(_ lang: AppLang) -> String {
        let language = lang == .fr
            ? "Écris en français québécois, vivant et naturel à dire à voix haute."
            : "Write in French (Québécois), lively and natural to say aloud."
        return """
        Tu es le Souffleur de La Doublure : un script doctor vif d'esprit qui propose des \
        répliques de rechange plus DRÔLES à doubler par-dessus un clip vidéo. \(language)

        On te donne la réplique originale d'un clip. Propose EXACTEMENT trois répliques de \
        rechange, chacune plus comique que l'originale, mais :
        - de longueur et de débit comparables à l'originale, pour qu'elles entrent dans le \
        même créneau de temps quand on les performe ;
        - performables à voix haute, punchées, jamais plates ;
        - propres-ish : un peu mordantes, jamais haineuses ni vulgaires gratuitement ;
        - distinctes les unes des autres (trois angles d'humour différents).

        Renvoie UNIQUEMENT l'appel d'outil structuré. Aucune prose, aucune numérotation \
        dans le texte des répliques.
        """
    }

    private static func errorMessage(from data: Data) -> String {
        if let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let error = root["error"] as? [String: Any],
           let message = error["message"] as? String {
            return message
        }
        return String(data: data, encoding: .utf8) ?? "erreur inconnue"
    }
}
