import SwiftUI

/// Light, skippable first-run screen explaining the four steps. Persists "seen" in
/// UserDefaults so it never blocks a returning user.
struct OnboardingView: View {
    var onDone: () -> Void

    private struct Step: Identifiable {
        let id = UUID()
        let symbol: String
        let title: String
        let blurb: String
    }

    private let steps: [Step] = [
        .init(symbol: "film.stack",
              title: "Importe",
              blurb: "Choisis un court clip vidéo dans ta photothèque."),
        .init(symbol: "text.bubble",
              title: "Trouve la réplique",
              blurb: "La Doublure transcrit l'audio sur l'appareil. Tape une ligne — ou marque le passage à la main."),
        .init(symbol: "mic.fill",
              title: "Double-la",
              blurb: "Le passage joue en boucle pendant que tu enregistres ta voix. Ajoute un effet de voix si le cœur t'en dit."),
        .init(symbol: "square.and.arrow.up",
              title: "Exporte",
              blurb: "La Doublure remplace l'audio et te rend un clip à partager."),
    ]

    var body: some View {
        ZStack {
            BoothBackground()
            VStack(spacing: 0) {
                Spacer(minLength: 24)

                VStack(spacing: 10) {
                    Image(systemName: "theatermasks.fill")
                        .font(.system(size: 44, weight: .bold))
                        .foregroundStyle(Theme.amberGradient)
                    Text("La Doublure")
                        .font(Theme.display(38, weight: .heavy))
                        .foregroundStyle(Theme.cream)
                    Text("Redouble n'importe quel clip — dans ta propre voix.")
                        .font(Theme.body(16))
                        .foregroundStyle(Theme.creamDim)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 36)
                }

                Spacer(minLength: 28)

                VStack(spacing: 14) {
                    ForEach(Array(steps.enumerated()), id: \.element.id) { idx, step in
                        HStack(spacing: 16) {
                            ZStack {
                                Circle()
                                    .fill(Theme.surfaceHi)
                                    .frame(width: 52, height: 52)
                                Image(systemName: step.symbol)
                                    .font(.system(size: 21, weight: .semibold))
                                    .foregroundStyle(Theme.amber)
                            }
                            VStack(alignment: .leading, spacing: 3) {
                                Text("\(idx + 1). \(step.title)")
                                    .font(Theme.body(17, weight: .bold))
                                    .foregroundStyle(Theme.cream)
                                Text(step.blurb)
                                    .font(Theme.body(13.5))
                                    .foregroundStyle(Theme.creamDim)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(14)
                        .cardSurface()
                    }
                }
                .padding(.horizontal, 22)

                Spacer(minLength: 20)

                VStack(spacing: 10) {
                    Button("Commencer") { finish() }
                        .buttonStyle(PrimaryButtonStyle())
                    Text("Tout se passe sur l'appareil. Aucun clonage de voix, aucun lip-sync.")
                        .font(Theme.body(12))
                        .foregroundStyle(Theme.creamDim)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 24)
            }
        }
    }

    private func finish() {
        UserDefaults.standard.set(true, forKey: "onboarding.seen")
        onDone()
    }
}
