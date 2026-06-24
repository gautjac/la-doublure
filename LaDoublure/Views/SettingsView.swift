import SwiftUI

/// Set/clear the Anthropic API key (Keychain) and read the honest "À propos" note.
struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var keyField = ""
    @State private var hasKey = Keychain.hasAPIKey
    @State private var savedFlash = false

    var body: some View {
        NavigationStack {
            ZStack {
                BoothBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {

                        // MARK: Souffleur key
                        VStack(alignment: .leading, spacing: 12) {
                            Label("Le Souffleur", systemImage: "sparkles")
                                .font(Theme.body(17, weight: .bold))
                                .foregroundStyle(Theme.cream)
                            Text("Le Souffleur propose des répliques plus drôles à performer. Il a besoin de ta propre clé API Anthropic. C'est la seule fonction qui sort de l'appareil — et seulement quand tu la lances.")
                                .font(Theme.body(13.5))
                                .foregroundStyle(Theme.creamDim)

                            if hasKey {
                                HStack(spacing: 10) {
                                    Image(systemName: "checkmark.seal.fill").foregroundStyle(Theme.amber)
                                    Text("Clé enregistrée").foregroundStyle(Theme.cream)
                                    Spacer()
                                    Button(role: .destructive) {
                                        Keychain.deleteAPIKey()
                                        hasKey = false
                                        keyField = ""
                                    } label: { Text("Retirer").font(Theme.body(14, weight: .semibold)) }
                                }
                                .padding(12)
                                .cardSurface()
                            } else {
                                SecureField("sk-ant-…", text: $keyField)
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                                    .font(Theme.mono(14))
                                    .foregroundStyle(Theme.cream)
                                    .padding(12)
                                    .background(RoundedRectangle(cornerRadius: 12).fill(Theme.surfaceHi))
                                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.mist, lineWidth: 1))
                                Button("Enregistrer la clé") {
                                    if Keychain.setAPIKey(keyField) {
                                        hasKey = Keychain.hasAPIKey
                                        savedFlash = true
                                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { savedFlash = false }
                                    }
                                }
                                .buttonStyle(PrimaryButtonStyle(enabled: !keyField.trimmingCharacters(in: .whitespaces).isEmpty))
                                .disabled(keyField.trimmingCharacters(in: .whitespaces).isEmpty)
                                if savedFlash {
                                    Text("Enregistrée ✓").font(Theme.body(13)).foregroundStyle(Theme.amber)
                                }
                            }
                        }
                        .padding(16)
                        .cardSurface()

                        // MARK: À propos
                        VStack(alignment: .leading, spacing: 10) {
                            Label("À propos", systemImage: "info.circle")
                                .font(Theme.body(17, weight: .bold))
                                .foregroundStyle(Theme.cream)
                            Text(about)
                                .font(Theme.body(13.5))
                                .foregroundStyle(Theme.creamDim)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(16)
                        .cardSurface()

                        Text("La Doublure \(Bundle.main.shortVersion) · Atelier")
                            .font(Theme.body(12))
                            .foregroundStyle(Theme.creamDim.opacity(0.7))
                            .frame(maxWidth: .infinity, alignment: .center)
                    }
                    .padding(18)
                }
            }
            .navigationTitle("Réglages")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Fermé") { dismiss() }
                }
            }
        }
    }

    private var about: String {
        """
        La Doublure te laisse réenregistrer une réplique d'un clip dans TA voix, avec des effets de voix optionnels, puis exporter le résultat.

        Honnêtement : il n'y a PAS de clonage de voix et PAS de lip-sync. La magie réelle, c'est la transcription sur l'appareil pour repérer la ligne, le remplacement précis de l'audio sur la plage marquée, les effets de voix, et le Souffleur optionnel propulsé par Claude.

        Tout le traitement se fait sur l'appareil, sauf le Souffleur — la seule fonction qui appelle un service externe, et seulement avec ta propre clé.
        """
    }
}

extension Bundle {
    var shortVersion: String {
        (infoDictionary?["CFBundleShortVersionString"] as? String) ?? "0.1.0"
    }
}
