import SwiftUI
import SwiftData
import AVKit

/// Step 4: composite the dubbed clip, save it into the library, and offer the share sheet.
struct ExportStepView: View {
    @Bindable var session: EditorSession
    var onFinish: () -> Void

    @Environment(\.modelContext) private var context

    @State private var title = ""
    @State private var exporting = false
    @State private var exportError: String?
    @State private var resultURL: URL?
    @State private var savedDoublure: Doublure?
    @State private var player: AVPlayer?
    @State private var showShare = false

    var body: some View {
        ZStack {
            BoothBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    StepBadge(step: 4, total: 4, title: "Exporte")

                    if resultURL == nil {
                        preExportCard
                    } else {
                        resultCard
                    }

                    if let exportError {
                        Text(exportError).font(Theme.body(13)).foregroundStyle(Theme.live)
                    }

                    Color.clear.frame(height: 8)
                }
                .padding(20)
            }
            .safeAreaInset(edge: .bottom) { bottomBar }
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showShare) {
            if let url = resultURL { ShareSheet(items: [url]) }
        }
        .onDisappear { player?.pause() }
        .onAppear {
            if title.isEmpty {
                title = defaultTitle()
            }
        }
    }

    // MARK: Pre-export

    private var preExportCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Titre").font(Theme.body(12, weight: .bold)).tracking(1).foregroundStyle(Theme.amber)
                TextField("Titre de la doublure", text: $title)
                    .font(Theme.body(16, weight: .semibold))
                    .foregroundStyle(Theme.cream)
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Theme.surfaceHi))
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.mist, lineWidth: 1))
            }

            summaryRow(symbol: "scissors", label: "Plage",
                       value: "\(Fmt.clock(session.inPoint)) → \(Fmt.clock(session.outPoint))")
            summaryRow(symbol: "waveform", label: "Effet", value: session.preset.title)
            if !performLine.isEmpty {
                summaryRow(symbol: "quote.bubble", label: "Réplique", value: "« \(performLine) »")
            }

            Text("La Doublure va remplacer l'audio original sur la plage par ta voix, puis exporter un .mov haute qualité.")
                .font(Theme.body(12.5)).foregroundStyle(Theme.creamDim)
        }
        .padding(16)
        .cardSurface()
    }

    private func summaryRow(symbol: String, label: String, value: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol).foregroundStyle(Theme.amber).frame(width: 22)
            Text(label).font(Theme.body(13, weight: .semibold)).foregroundStyle(Theme.creamDim).frame(width: 64, alignment: .leading)
            Text(value).font(Theme.body(13)).foregroundStyle(Theme.cream).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: Result

    private var resultCard: some View {
        VStack(spacing: 12) {
            ZStack {
                Color.black
                if let player { PlayerSurface(player: player, showsControls: true) }
            }
            .frame(height: 230)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

            HStack(spacing: 8) {
                Image(systemName: "checkmark.seal.fill").foregroundStyle(Theme.amber)
                Text("Doublure enregistrée dans Mes doublures.")
                    .font(Theme.body(13, weight: .semibold)).foregroundStyle(Theme.cream)
                Spacer()
            }
        }
    }

    // MARK: Bottom bar

    @ViewBuilder
    private var bottomBar: some View {
        VStack(spacing: 10) {
            if resultURL == nil {
                Button {
                    Task { await runExport() }
                } label: {
                    HStack {
                        if exporting { ProgressView().tint(Theme.ink) }
                        Text(exporting ? "Export en cours…" : "Exporter la doublure")
                    }
                }
                .buttonStyle(PrimaryButtonStyle(enabled: !exporting))
                .disabled(exporting)
            } else {
                HStack(spacing: 12) {
                    Button { showShare = true } label: {
                        Label("Partager", systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    Button("Terminé") {
                        session.reset()
                        onFinish()
                    }
                    .buttonStyle(GhostButtonStyle())
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
    }

    private var performLine: String {
        session.lineToPerform.isEmpty ? session.originalLine : session.lineToPerform
    }

    // MARK: Export

    private func runExport() async {
        guard let clipURL = session.clipURL,
              let takeURL = session.processedTakeURL ?? session.takeURL else {
            exportError = "Il manque le clip ou ta voix. Reviens en arrière."
            return
        }
        exporting = true
        exportError = nil
        defer { exporting = false }

        let fileName = "doublure-\(Int(Date().timeIntervalSince1970)).mov"
        do {
            let saved = try await Compositor.build(
                videoURL: clipURL,
                takeURL: takeURL,
                inPoint: session.inPoint,
                outPoint: session.outPoint,
                destinationName: fileName
            )
            // Thumbnail.
            let thumb = await VideoThumb.jpeg(for: saved) ?? Data()
            // Persist.
            let doublure = Doublure(
                title: title.trimmingCharacters(in: .whitespaces).isEmpty ? defaultTitle() : title,
                originalLine: session.originalLine,
                spokenLine: performLine,
                fileName: fileName,
                thumbnailData: thumb,
                rangeSeconds: session.rangeSeconds
            )
            context.insert(doublure)
            try? context.save()
            savedDoublure = doublure
            resultURL = saved
            let p = AVPlayer(url: saved)
            player = p
            p.play()
        } catch {
            exportError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            Log.media.error("Export failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func defaultTitle() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "fr_CA")
        f.dateFormat = "d MMM, HH:mm"
        return "Doublure · \(f.string(from: .now))"
    }
}
