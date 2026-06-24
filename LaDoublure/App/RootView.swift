import SwiftUI

/// Decides between the first-run onboarding and the main library. Once onboarding is seen,
/// the library is the home.
struct RootView: View {
    @State private var seenOnboarding = UserDefaults.standard.bool(forKey: "onboarding.seen")

    var body: some View {
        Group {
            if seenOnboarding {
                LibraryView()
            } else {
                OnboardingView { seenOnboarding = true }
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: seenOnboarding)
    }
}
