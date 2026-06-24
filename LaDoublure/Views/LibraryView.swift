import SwiftUI
import SwiftData
import AVKit

/// "Mes doublures" — the home. A grid of finished dubs with a prominent "Nouvelle doublure"
/// action, plus Settings. Tapping a dub replays it; long-press / swipe deletes; share re-shares.
struct LibraryView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Doublure.createdAt, order: .reverse) private var doublures: [Doublure]

    @State private var showEditor = false
    @State private var showSettings = false
    @State private var playing: Doublure?
    @State private var shareItem: URL?

    private let columns = [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]

    var body: some View {
        NavigationStack {
            ZStack {
                BoothBackground()
                content
            }
            .navigationTitle("")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("La Doublure")
                            .font(Theme.display(24, weight: .heavy))
                            .foregroundStyle(Theme.cream)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: {
                        Image(systemName: "gearshape.fill")
                            .foregroundStyle(Theme.cream)
                    }
                }
            }
            .sheet(isPresented: $showEditor) {
                EditorFlowView()
            }
            .sheet(isPresented: $showSettings) {
                SettingsView()
            }
            .sheet(item: $playing) { doublure in
                DoublurePlayerSheet(doublure: doublure) { shareItem = doublure.fileURL }
            }
            .sheet(item: Binding(get: { shareItem.map { ShareWrap(url: $0) } },
                                 set: { shareItem = $0?.url })) { wrap in
                ShareSheet(items: [wrap.url])
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if doublures.isEmpty {
            emptyState
        } else {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 14) {
                    ForEach(doublures) { d in
                        DoublureCard(doublure: d)
                            .onTapGesture { playing = d }
                            .contextMenu {
                                Button { playing = d } label: { Label("Lire", systemImage: "play.fill") }
                                Button { shareItem = d.fileURL } label: { Label("Partager", systemImage: "square.and.arrow.up") }
                                Button(role: .destructive) { delete(d) } label: { Label("Supprimer", systemImage: "trash") }
                            }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 110)
            }
            .safeAreaInset(edge: .bottom) { newButton }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 18) {
            Spacer()
            Image(systemName: "theatermasks")
                .font(.system(size: 56, weight: .regular))
                .foregroundStyle(Theme.amber.opacity(0.85))
            Text("Pas encore de doublure")
                .font(Theme.display(24, weight: .bold))
                .foregroundStyle(Theme.cream)
            Text("Importe un clip, trouve une réplique,\net redonne-lui ta voix.")
                .font(Theme.body(15))
                .foregroundStyle(Theme.creamDim)
                .multilineTextAlignment(.center)
            Spacer()
            newButton
        }
        .padding(.horizontal, 28)
        .padding(.bottom, 24)
    }

    private var newButton: some View {
        Button {
            showEditor = true
        } label: {
            Label("Nouvelle doublure", systemImage: "plus.circle.fill")
        }
        .buttonStyle(PrimaryButtonStyle())
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
        .background(
            LinearGradient(colors: [.clear, Theme.ink], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
        )
    }

    private func delete(_ d: Doublure) {
        // Remove the file too, then the record.
        try? FileManager.default.removeItem(at: d.fileURL)
        context.delete(d)
        try? context.save()
    }
}

/// Small Identifiable wrapper so a URL can drive a `.sheet(item:)`.
private struct ShareWrap: Identifiable {
    let url: URL
    var id: String { url.path }
}

/// A single library card: thumbnail + title + meta.
struct DoublureCard: View {
    let doublure: Doublure

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .bottomTrailing) {
                if let ui = UIImage(data: doublure.thumbnailData) {
                    Image(uiImage: ui)
                        .resizable()
                        .scaledToFill()
                        .frame(height: 130)
                        .clipped()
                } else {
                    Rectangle()
                        .fill(Theme.surfaceHi)
                        .frame(height: 130)
                        .overlay(Image(systemName: "film").foregroundStyle(Theme.creamDim))
                }
                Image(systemName: "play.circle.fill")
                    .font(.system(size: 26))
                    .foregroundStyle(Theme.cream)
                    .shadow(radius: 3)
                    .padding(8)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(doublure.title)
                    .font(Theme.body(15, weight: .bold))
                    .foregroundStyle(Theme.cream)
                    .lineLimit(1)
                if !doublure.spokenLine.isEmpty {
                    Text("« \(doublure.spokenLine) »")
                        .font(Theme.body(12.5))
                        .foregroundStyle(Theme.creamDim)
                        .lineLimit(2)
                }
                Text(Fmt.libraryDate(doublure.createdAt))
                    .font(Theme.body(11))
                    .foregroundStyle(Theme.creamDim.opacity(0.8))
            }
            .padding(10)
        }
        .background(Theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardCorner, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.cardCorner, style: .continuous)
                .strokeBorder(Theme.mist, lineWidth: 1)
        )
    }
}

/// Replay a finished dub in-app, with a re-share action.
struct DoublurePlayerSheet: View {
    let doublure: Doublure
    var onShare: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var player: AVPlayer?

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                if let player {
                    PlayerSurface(player: player, showsControls: true)
                        .ignoresSafeArea(edges: .bottom)
                }
            }
            .navigationTitle(doublure.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Fermé") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { onShare(); dismiss() } label: {
                        Image(systemName: "square.and.arrow.up")
                    }
                }
            }
            .onAppear {
                let p = AVPlayer(url: doublure.fileURL)
                player = p
                p.play()
            }
            .onDisappear { player?.pause() }
        }
    }
}
