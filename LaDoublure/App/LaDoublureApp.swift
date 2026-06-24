import SwiftUI
import SwiftData

@main
struct LaDoublureApp: App {
    private let container = DoublureStore.makeContainer()

    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(.dark)   // the booth is dark
                .tint(Theme.amber)
        }
        .modelContainer(container)
    }
}
