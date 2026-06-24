import SwiftUI
import PhotosUI
import AVFoundation

/// The multi-step editor: Import → Mark the line → Record → Export. Owns the shared
/// `EditorSession`. Each step pushes the next onto a NavigationStack; the final export
/// saves into the library and dismisses the whole flow.
struct EditorFlowView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var session = EditorSession()
    @State private var path: [EditorStep] = []

    var body: some View {
        NavigationStack(path: $path) {
            ImportStepView(session: session) {
                path.append(.mark)
            }
            .navigationDestination(for: EditorStep.self) { step in
                switch step {
                case .mark:
                    MarkStepView(session: session) { path.append(.record) }
                case .record:
                    RecordStepView(session: session) { path.append(.export) }
                case .export:
                    ExportStepView(session: session) { dismiss() }
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Annuler") {
                        session.reset()
                        dismiss()
                    }
                    .foregroundStyle(Theme.creamDim)
                }
            }
        }
        .onAppear { session.reset() }
    }
}

enum EditorStep: Hashable {
    case mark, record, export
}

// MARK: - Step 1: Import

struct ImportStepView: View {
    @Bindable var session: EditorSession
    var onNext: () -> Void

    @State private var pickerItem: PhotosPickerItem?
    @State private var importing = false
    @State private var importError: String?

    var body: some View {
        ZStack {
            BoothBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    StepBadge(step: 1, total: 4, title: "Importe un clip")

                    Text("Choisis un court clip vidéo. La Doublure en copie une version dans l'app pour travailler dessus.")
                        .font(Theme.body(15))
                        .foregroundStyle(Theme.creamDim)

                    if let clipURL = session.clipURL {
                        ImportedClipPreview(url: clipURL, duration: session.clipDuration)
                    }

                    let pickLabel = session.clipURL == nil ? "Choisir un clip" : "Choisir un autre clip"
                    PhotosPicker(selection: $pickerItem, matching: .videos, photoLibrary: .shared()) {
                        Label(pickLabel, systemImage: "film.stack")
                    }
                    .buttonStyle(GhostButtonStyle())

                    if importing {
                        HStack(spacing: 10) {
                            ProgressView().tint(Theme.amber)
                            Text("Importation…").foregroundStyle(Theme.creamDim).font(Theme.body(14))
                        }
                    }
                    if let importError {
                        Text(importError).font(Theme.body(13)).foregroundStyle(Theme.live)
                    }

                    Spacer(minLength: 12)
                }
                .padding(20)
            }
            .safeAreaInset(edge: .bottom) {
                Button("Continuer") { onNext() }
                    .buttonStyle(PrimaryButtonStyle(enabled: session.clipURL != nil))
                    .disabled(session.clipURL == nil)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 8)
            }
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            Task { await importVideo(item) }
        }
    }

    private func importVideo(_ item: PhotosPickerItem) async {
        importing = true
        importError = nil
        defer { importing = false }
        do {
            guard let movie = try await item.loadTransferable(type: VideoFile.self) else {
                importError = "Ce clip n'a pas pu être lu. Réessaie avec un autre."
                return
            }
            // Copy into the working directory under a stable name.
            let dest = DoublureStore.workingDirectory
                .appendingPathComponent("clip-\(Int(Date().timeIntervalSince1970)).mov")
            try? FileManager.default.removeItem(at: dest)
            try FileManager.default.copyItem(at: movie.url, to: dest)
            session.clipURL = dest
            await session.loadDuration()
        } catch {
            importError = "Importation impossible : \(error.localizedDescription)"
            Log.media.error("Import failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}

/// A `Transferable` that copies a picked video into a temp file we own.
struct VideoFile: Transferable {
    let url: URL
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { video in
            SentTransferredFile(video.url)
        } importing: { received in
            let temp = FileManager.default.temporaryDirectory
                .appendingPathComponent("picked-\(UUID().uuidString).mov")
            try? FileManager.default.removeItem(at: temp)
            try FileManager.default.copyItem(at: received.file, to: temp)
            return VideoFile(url: temp)
        }
    }
}

/// A compact preview of the imported clip.
struct ImportedClipPreview: View {
    let url: URL
    let duration: Double
    @State private var player: AVPlayer?

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Color.black
                if let player {
                    PlayerSurface(player: player, showsControls: true)
                }
            }
            .frame(height: 200)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            HStack {
                Image(systemName: "clock").foregroundStyle(Theme.creamDim)
                Text("Durée : \(Fmt.clock(duration))")
                    .font(Theme.body(13)).foregroundStyle(Theme.creamDim)
                Spacer()
            }
            .padding(.top, 8)
        }
        .onAppear { player = AVPlayer(url: url) }
        .onDisappear { player?.pause() }
    }
}
