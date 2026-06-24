import SwiftUI
import AVKit

/// The booth background used behind every screen.
struct BoothBackground: View {
    var body: some View {
        Theme.boothGradient.ignoresSafeArea()
    }
}

/// A live VU-meter bar cluster driven by a 0…1 level. The signature recording motif.
struct VUMeter: View {
    var level: Double          // 0…1
    var active: Bool
    var barCount: Int = 13

    var body: some View {
        GeometryReader { geo in
            let spacing: CGFloat = 5
            let totalSpacing = spacing * CGFloat(barCount - 1)
            let barW = max(2, (geo.size.width - totalSpacing) / CGFloat(barCount))
            HStack(alignment: .center, spacing: spacing) {
                ForEach(0..<barCount, id: \.self) { i in
                    bar(index: i, width: barW, maxH: geo.size.height)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
    }

    private func bar(index i: Int, width: CGFloat, maxH: CGFloat) -> some View {
        // Center bars react most; outer bars need a higher level to light up.
        let mid = Double(barCount - 1) / 2
        let distance = abs(Double(i) - mid) / mid       // 0 center … 1 edges
        let threshold = distance * 0.85
        let lit = active && level > threshold
        let amount = active ? max(0.12, min(1, (level - threshold * 0.6))) : 0.12
        let h = maxH * CGFloat(0.18 + 0.82 * amount)
        let color: Color = !lit ? Theme.surfaceHi
            : (level > 0.85 && distance < 0.25 ? Theme.live : Theme.amber)
        return RoundedRectangle(cornerRadius: width / 2, style: .continuous)
            .fill(color)
            .frame(width: width, height: h)
            .animation(.easeOut(duration: 0.08), value: h)
    }
}

/// A standard AVPlayer surface for SwiftUI.
struct PlayerSurface: UIViewControllerRepresentable {
    let player: AVPlayer
    var showsControls: Bool = false

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let vc = AVPlayerViewController()
        vc.player = player
        vc.showsPlaybackControls = showsControls
        vc.videoGravity = .resizeAspect
        vc.view.backgroundColor = .black
        return vc
    }

    func updateUIViewController(_ vc: AVPlayerViewController, context: Context) {
        vc.player = player
        vc.showsPlaybackControls = showsControls
    }
}

/// A pill-shaped step badge for the editor header ("Étape 2 / 4").
struct StepBadge: View {
    var step: Int
    var total: Int
    var title: String
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Étape \(step) / \(total)")
                .font(Theme.body(12, weight: .bold))
                .tracking(1.5)
                .foregroundStyle(Theme.amber)
            Text(title)
                .font(Theme.display(26, weight: .heavy))
                .foregroundStyle(Theme.cream)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A share-sheet wrapper.
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}
