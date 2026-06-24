import SwiftUI
import AVFoundation

/// Step 2: find and mark the line. Shows the player with a scrubber, an on-device transcript
/// (tappable segments auto-fill in/out), manual in/out marking, and the optional Souffleur.
struct MarkStepView: View {
    @Bindable var session: EditorSession
    var onNext: () -> Void

    @State private var player = AVPlayer()
    @State private var currentTime: Double = 0
    @State private var timeObserver: Any?
    @State private var isScrubbing = false

    @State private var transcribing = false

    // Souffleur
    @State private var showSouffleur = false
    @State private var souffleurLines: [String] = []
    @State private var souffleurBusy = false
    @State private var souffleurError: String?
    @State private var routeToSettings = false

    var body: some View {
        ZStack {
            BoothBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    StepBadge(step: 2, total: 4, title: "Trouve la réplique")

                    // Player
                    ZStack {
                        Color.black
                        PlayerSurface(player: player, showsControls: false)
                    }
                    .frame(height: 210)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                    scrubber

                    rangeBar

                    transcriptSection

                    lineEditor

                    Color.clear.frame(height: 8)
                }
                .padding(20)
            }
            .safeAreaInset(edge: .bottom) {
                Button("Passer à l'enregistrement") {
                    session.lineToPerform = session.lineToPerform.isEmpty ? session.originalLine : session.lineToPerform
                    teardown()
                    onNext()
                }
                .buttonStyle(PrimaryButtonStyle(enabled: session.hasRange))
                .disabled(!session.hasRange)
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
            }
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented: $routeToSettings) { SettingsView() }
        .onAppear { setup() }
        .onDisappear { teardown() }
        .task { await autoTranscribe() }
    }

    // MARK: Scrubber

    private var scrubber: some View {
        VStack(spacing: 6) {
            Slider(value: Binding(
                get: { currentTime },
                set: { newValue in
                    currentTime = newValue
                    seek(to: newValue)
                }
            ), in: 0...max(0.1, session.clipDuration), onEditingChanged: { editing in
                isScrubbing = editing
                if editing { player.pause() }
            })
            .tint(Theme.amber)
            HStack {
                Text(Fmt.clock(currentTime, tenths: true)).font(Theme.mono(12)).foregroundStyle(Theme.creamDim)
                Spacer()
                Button {
                    if player.timeControlStatus == .playing { player.pause() }
                    else { player.play() }
                } label: {
                    Image(systemName: player.timeControlStatus == .playing ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size: 30)).foregroundStyle(Theme.amber)
                }
                Spacer()
                Text(Fmt.clock(session.clipDuration)).font(Theme.mono(12)).foregroundStyle(Theme.creamDim)
            }
        }
    }

    // MARK: In / Out range

    private var rangeBar: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                markButton(title: "Entrée", value: session.inPoint, symbol: "arrow.down.to.line") {
                    session.inPoint = min(currentTime, max(0, session.outPoint - 0.1))
                }
                markButton(title: "Sortie", value: session.outPoint, symbol: "arrow.up.to.line") {
                    session.outPoint = max(currentTime, session.inPoint + 0.1)
                }
            }
            if session.hasRange {
                HStack {
                    Image(systemName: "scissors").foregroundStyle(Theme.amber)
                    Text("Plage marquée : \(Fmt.clock(session.inPoint, tenths: true)) → \(Fmt.clock(session.outPoint, tenths: true))  (\(Fmt.clock(session.rangeSeconds, tenths: true)))")
                        .font(Theme.body(13, weight: .semibold)).foregroundStyle(Theme.cream)
                    Spacer()
                    Button {
                        player.seek(to: CMTime(seconds: session.inPoint, preferredTimescale: 600))
                        player.play()
                    } label: { Image(systemName: "play.fill").foregroundStyle(Theme.amber) }
                }
                .padding(12)
                .cardSurface()
            }
        }
    }

    private func markButton(title: String, value: Double, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Label(title, systemImage: symbol).font(Theme.body(13, weight: .bold))
                Text(Fmt.clock(value, tenths: true)).font(Theme.mono(13)).foregroundStyle(Theme.amber)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.surfaceHi))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.mist, lineWidth: 1))
            .foregroundStyle(Theme.cream)
        }
    }

    // MARK: Transcript

    @ViewBuilder
    private var transcriptSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Transcription", systemImage: "text.bubble")
                    .font(Theme.body(15, weight: .bold)).foregroundStyle(Theme.cream)
                Spacer()
                if transcribing { ProgressView().tint(Theme.amber) }
            }

            if !session.transcript.isEmpty {
                Text("Tape une réplique pour caler la plage dessus.")
                    .font(Theme.body(12.5)).foregroundStyle(Theme.creamDim)
                VStack(spacing: 8) {
                    ForEach(session.transcript) { seg in
                        Button {
                            session.adopt(segment: seg)
                            player.seek(to: CMTime(seconds: seg.start, preferredTimescale: 600))
                        } label: {
                            HStack(alignment: .top, spacing: 10) {
                                Text(Fmt.clock(seg.start))
                                    .font(Theme.mono(11)).foregroundStyle(Theme.amber)
                                    .frame(width: 38, alignment: .leading)
                                Text(seg.text)
                                    .font(Theme.body(14)).foregroundStyle(Theme.cream)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                if abs(seg.start - session.inPoint) < 0.05 && abs(seg.end - session.outPoint) < 0.6 {
                                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.amber)
                                }
                            }
                            .padding(11)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.surfaceHi))
                        }
                    }
                }
            } else if !transcribing {
                VStack(alignment: .leading, spacing: 8) {
                    if let err = session.transcriptError {
                        Text(err).font(Theme.body(13)).foregroundStyle(Theme.creamDim)
                    } else {
                        Text("Marque la réplique à la main avec les boutons Entrée / Sortie ci-dessus.")
                            .font(Theme.body(13)).foregroundStyle(Theme.creamDim)
                    }
                    Button {
                        Task { await autoTranscribe(force: true) }
                    } label: { Label("Réessayer la transcription", systemImage: "arrow.clockwise") }
                        .buttonStyle(GhostButtonStyle())
                }
            }
        }
    }

    // MARK: Line editor + Souffleur

    private var lineEditor: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("La réplique à performer", systemImage: "quote.bubble")
                .font(Theme.body(15, weight: .bold)).foregroundStyle(Theme.cream)

            TextField("Ta réplique…", text: Binding(
                get: { session.lineToPerform.isEmpty ? session.originalLine : session.lineToPerform },
                set: { session.lineToPerform = $0 }
            ), axis: .vertical)
            .lineLimit(2...4)
            .font(Theme.body(15))
            .foregroundStyle(Theme.cream)
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.surfaceHi))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.mist, lineWidth: 1))

            Button {
                Task { await runSouffleur() }
            } label: {
                HStack {
                    if souffleurBusy { ProgressView().tint(Theme.ink) }
                    Label("Propose-moi des répliques", systemImage: "sparkles")
                }
            }
            .buttonStyle(PrimaryButtonStyle(enabled: !souffleurBusy))
            .disabled(souffleurBusy)

            if let souffleurError {
                Text(souffleurError).font(Theme.body(13)).foregroundStyle(Theme.live)
            }

            if showSouffleur && !souffleurLines.isEmpty {
                VStack(spacing: 8) {
                    ForEach(souffleurLines, id: \.self) { line in
                        Button {
                            session.lineToPerform = line
                        } label: {
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: "wand.and.stars").foregroundStyle(Theme.amber)
                                Text(line).font(Theme.body(14)).foregroundStyle(Theme.cream)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(11)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.surfaceHi))
                            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.amber.opacity(0.4), lineWidth: 1))
                        }
                    }
                }
            }
        }
    }

    // MARK: Souffleur action

    private func runSouffleur() async {
        souffleurError = nil
        guard Keychain.hasAPIKey else {
            routeToSettings = true
            return
        }
        souffleurBusy = true
        defer { souffleurBusy = false }
        let original = session.lineToPerform.isEmpty ? session.originalLine : session.lineToPerform
        do {
            let lines = try await Souffleur().propose(original: original, lang: AppLang.current)
            souffleurLines = lines
            showSouffleur = true
        } catch {
            souffleurError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    // MARK: Transcription

    private func autoTranscribe(force: Bool = false) async {
        guard let clipURL = session.clipURL else { return }
        if session.transcriptAttempted && !force { return }
        if !force && !session.transcript.isEmpty { return }
        session.transcriptAttempted = true
        transcribing = true
        session.transcriptError = nil
        defer { transcribing = false }

        let granted = Transcriber.isAuthorized ? true : await Transcriber.requestAuthorization()
        guard granted else {
            session.transcriptError = TranscribeError.permissionDenied.errorDescription
            return
        }
        do {
            let segs = try await Transcriber().transcribe(url: clipURL, lang: AppLang.current)
            session.transcript = segs
        } catch {
            session.transcriptError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    // MARK: Player plumbing

    private func setup() {
        guard let url = session.clipURL else { return }
        let item = AVPlayerItem(url: url)
        player.replaceCurrentItem(with: item)
        let interval = CMTime(seconds: 0.05, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { t in
            if !isScrubbing { currentTime = t.seconds }
        }
    }

    private func teardown() {
        if let timeObserver { player.removeTimeObserver(timeObserver) }
        timeObserver = nil
        player.pause()
    }

    private func seek(to seconds: Double) {
        player.seek(to: CMTime(seconds: seconds, preferredTimescale: 600),
                    toleranceBefore: .zero, toleranceAfter: .zero)
    }
}
