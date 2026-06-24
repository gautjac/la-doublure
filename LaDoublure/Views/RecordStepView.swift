import SwiftUI
import AVFoundation

/// Step 3: record your take while the marked segment loops, then pick a voice FX preset and
/// preview the processed take.
struct RecordStepView: View {
    @Bindable var session: EditorSession
    var onNext: () -> Void

    @State private var recorder = AudioRecorder()
    @State private var preview = TakePreviewPlayer()

    // Looping player for the marked segment.
    @State private var loopPlayer = AVPlayer()
    @State private var boundaryObserver: Any?

    @State private var micDenied = false
    @State private var processing = false
    @State private var fxError: String?

    var body: some View {
        ZStack {
            BoothBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    StepBadge(step: 3, total: 4, title: "Double-la")

                    lineCard

                    loopPreview

                    recorderCard

                    if session.takeURL != nil {
                        fxSection
                    }

                    Color.clear.frame(height: 8)
                }
                .padding(20)
            }
            .safeAreaInset(edge: .bottom) {
                Button("Préparer l'export") {
                    Task { await prepareAndAdvance() }
                }
                .buttonStyle(PrimaryButtonStyle(enabled: session.takeURL != nil && !processing))
                .disabled(session.takeURL == nil || processing)
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
            }
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { setupLoop() }
        .onDisappear { teardown() }
        .alert("Micro refusé", isPresented: $micDenied) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("La Doublure a besoin du micro pour enregistrer ta voix. Active-le dans Réglages > La Doublure.")
        }
    }

    // MARK: Line card

    private var lineCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("À dire").font(Theme.body(12, weight: .bold)).tracking(1).foregroundStyle(Theme.amber)
            Text("« \(performLine) »")
                .font(Theme.display(20, weight: .bold))
                .foregroundStyle(Theme.cream)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .cardSurface()
    }

    private var performLine: String {
        session.lineToPerform.isEmpty ? (session.originalLine.isEmpty ? "(ta réplique)" : session.originalLine) : session.lineToPerform
    }

    // MARK: Loop preview of the marked segment

    private var loopPreview: some View {
        VStack(spacing: 8) {
            ZStack {
                Color.black
                PlayerSurface(player: loopPlayer, showsControls: false)
            }
            .frame(height: 180)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            HStack {
                Image(systemName: "repeat").foregroundStyle(Theme.amber)
                Text("Le passage joue en boucle pour t'aider à caler le timing.")
                    .font(Theme.body(12.5)).foregroundStyle(Theme.creamDim)
                Spacer()
            }
        }
    }

    // MARK: Recorder

    private var recorderCard: some View {
        VStack(spacing: 14) {
            VUMeter(level: recorder.level, active: recorder.isRecording)
                .frame(height: 64)

            Text(Fmt.clock(recorder.elapsed, tenths: true))
                .font(Theme.mono(22, weight: .bold))
                .foregroundStyle(recorder.isRecording ? Theme.live : Theme.creamDim)

            HStack(spacing: 14) {
                Button {
                    Task { await toggleRecord() }
                } label: {
                    HStack {
                        Image(systemName: recorder.isRecording ? "stop.fill" : "mic.fill")
                        Text(recorder.isRecording ? "Arrêter" : (session.takeURL == nil ? "Enregistrer" : "Recommencer"))
                    }
                }
                .buttonStyle(PrimaryButtonStyle())

                if let take = session.takeURL, !recorder.isRecording {
                    Button {
                        if preview.isPlaying { preview.stop() }
                        else { preview.play(url: session.processedTakeURL ?? take) }
                    } label: {
                        Image(systemName: preview.isPlaying ? "stop.circle" : "play.circle")
                            .font(.system(size: 30)).foregroundStyle(Theme.amber)
                    }
                }
            }
        }
        .padding(16)
        .cardSurface()
    }

    // MARK: FX

    private var fxSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Effet de voix", systemImage: "waveform")
                .font(Theme.body(15, weight: .bold)).foregroundStyle(Theme.cream)
            Text("Des transformations de pitch / débit sur ta propre voix — pas de clonage.")
                .font(Theme.body(12)).foregroundStyle(Theme.creamDim)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(VoicePreset.allCases) { preset in
                        Button {
                            Task { await choose(preset) }
                        } label: {
                            VStack(spacing: 6) {
                                Image(systemName: preset.symbol).font(.system(size: 20))
                                Text(preset.title).font(Theme.body(12, weight: .semibold))
                            }
                            .frame(width: 78, height: 70)
                            .background(RoundedRectangle(cornerRadius: 14)
                                .fill(session.preset == preset ? Theme.amber.opacity(0.22) : Theme.surfaceHi))
                            .overlay(RoundedRectangle(cornerRadius: 14)
                                .strokeBorder(session.preset == preset ? Theme.amber : Theme.mist, lineWidth: 1.5))
                            .foregroundStyle(session.preset == preset ? Theme.amber : Theme.cream)
                        }
                    }
                }
            }

            if processing {
                HStack(spacing: 8) { ProgressView().tint(Theme.amber); Text("Traitement…").font(Theme.body(13)).foregroundStyle(Theme.creamDim) }
            }
            if let fxError {
                Text(fxError).font(Theme.body(13)).foregroundStyle(Theme.live)
            }
            if session.processedTakeURL != nil || session.preset == .naturel {
                Button {
                    if preview.isPlaying { preview.stop() }
                    else if let url = session.processedTakeURL ?? session.takeURL { preview.play(url: url) }
                } label: {
                    Label(preview.isPlaying ? "Arrêter l'aperçu" : "Écouter le take traité",
                          systemImage: preview.isPlaying ? "stop.fill" : "play.fill")
                }
                .buttonStyle(GhostButtonStyle())
            }
        }
        .padding(16)
        .cardSurface()
    }

    // MARK: Actions

    private func toggleRecord() async {
        if recorder.isRecording {
            recorder.stop()
            session.takeURL = recorder.recordedURL
            session.processedTakeURL = nil
            // Apply the current preset (default naturel = no-op).
            await applyPreset(session.preset)
            return
        }
        preview.stop()
        let granted = AudioRecorder.hasPermission ? true : await AudioRecorder.requestPermission()
        guard granted else { micDenied = true; return }
        recorder.clearTake()
        session.takeURL = nil
        session.processedTakeURL = nil
        loopPlayer.seek(to: CMTime(seconds: session.inPoint, preferredTimescale: 600),
                        toleranceBefore: .zero, toleranceAfter: .zero,
                        completionHandler: { _ in })
        loopPlayer.play()
        _ = recorder.start()
    }

    private func choose(_ preset: VoicePreset) async {
        session.preset = preset
        await applyPreset(preset)
    }

    private func applyPreset(_ preset: VoicePreset) async {
        guard let take = session.takeURL else { return }
        preview.stop()
        fxError = nil
        if preset.isIdentity {
            session.processedTakeURL = take
            return
        }
        processing = true
        defer { processing = false }
        do {
            let url = try await Task.detached(priority: .userInitiated) {
                try VoiceFX.process(input: take, preset: preset)
            }.value
            session.processedTakeURL = url
        } catch {
            fxError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            session.processedTakeURL = take   // fall back to the raw take
        }
    }

    private func prepareAndAdvance() async {
        // Make sure a processed take exists (naturel = raw take).
        if session.processedTakeURL == nil {
            await applyPreset(session.preset)
        }
        if session.processedTakeURL == nil { session.processedTakeURL = session.takeURL }
        teardown()
        onNext()
    }

    // MARK: Loop plumbing

    private func setupLoop() {
        guard let url = session.clipURL else { return }
        let item = AVPlayerItem(url: url)
        loopPlayer.replaceCurrentItem(with: item)
        let inSeconds = session.inPoint
        loopPlayer.seek(to: CMTime(seconds: inSeconds, preferredTimescale: 600),
                        toleranceBefore: .zero, toleranceAfter: .zero)
        let outTime = NSValue(time: CMTime(seconds: session.outPoint, preferredTimescale: 600))
        let player = loopPlayer
        boundaryObserver = loopPlayer.addBoundaryTimeObserver(forTimes: [outTime], queue: .main) {
            player.seek(to: CMTime(seconds: inSeconds, preferredTimescale: 600),
                        toleranceBefore: .zero, toleranceAfter: .zero)
            player.play()
        }
        loopPlayer.isMuted = false
        loopPlayer.play()
    }

    private func teardown() {
        if let boundaryObserver { loopPlayer.removeTimeObserver(boundaryObserver) }
        boundaryObserver = nil
        loopPlayer.pause()
        preview.stop()
        if recorder.isRecording { recorder.stop() }
    }
}
