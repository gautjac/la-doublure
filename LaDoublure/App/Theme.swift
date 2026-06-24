import SwiftUI

/// La Doublure's visual identity: a backstage / dubbing-booth mood. Near-black warm
/// charcoal grounds, a single warm film-amber (sodium-vapor) accent for the marked
/// line and the record glow, cream type. The display face leans on SF Pro Rounded with
/// strong weights and tight tracking for a bold, cinematic feel; body stays rounded for
/// warmth. A subtle VU-meter / waveform motif carries the recording moments.
enum Theme {
    // MARK: Palette

    /// The booth ground — a warm near-black charcoal, never pure black.
    static let ink = Color(red: 0.071, green: 0.067, blue: 0.063)        // #121110
    /// A softer raised surface for cards and panels.
    static let surface = Color(red: 0.118, green: 0.110, blue: 0.102)    // #1E1C1A
    /// A slightly lighter surface for nested fields / chips.
    static let surfaceHi = Color(red: 0.157, green: 0.149, blue: 0.137)  // #282623
    /// Cream for primary text.
    static let cream = Color(red: 0.965, green: 0.945, blue: 0.906)      // #F6F1E7
    /// Dim cream for secondary text.
    static let creamDim = Color(red: 0.965, green: 0.945, blue: 0.906).opacity(0.60)
    /// The film-amber / sodium-vapor accent — the marked line, the record glow, the spark.
    static let amber = Color(red: 0.949, green: 0.659, blue: 0.235)      // #F2A83C
    /// A lighter amber for highlights and gradients.
    static let amberHi = Color(red: 0.984, green: 0.792, blue: 0.451)    // #FBCA73
    /// A live "recording" red for the meter and record state.
    static let live = Color(red: 0.902, green: 0.337, blue: 0.310)       // #E6564F
    /// A faint divider / border mist.
    static let mist = Color(red: 0.965, green: 0.945, blue: 0.906).opacity(0.12)

    /// The booth gradient behind the whole app — charcoal settling into black.
    static let boothGradient = LinearGradient(
        colors: [
            Color(red: 0.106, green: 0.098, blue: 0.090),   // warm charcoal
            Color(red: 0.071, green: 0.067, blue: 0.063),   // ink
            Color(red: 0.043, green: 0.043, blue: 0.039),   // near-black
        ],
        startPoint: .top,
        endPoint: .bottom
    )

    /// The amber sweep used on primary actions.
    static let amberGradient = LinearGradient(
        colors: [amberHi, amber],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    // MARK: Type

    /// Bold display — for the app name, screen titles, step headings. Tight tracking.
    static func display(_ size: CGFloat, weight: Font.Weight = .heavy) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }

    /// Rounded body — for prose, labels, controls.
    static func body(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }

    /// Monospaced digits for clocks and timecodes.
    static func mono(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }

    // MARK: Metrics

    static let corner: CGFloat = 22
    static let cardCorner: CGFloat = 18
}

/// A raised card surface with a faint border.
struct CardSurface: ViewModifier {
    var corner: CGFloat = Theme.cardCorner
    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(Theme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .strokeBorder(Theme.mist, lineWidth: 1)
            )
    }
}

extension View {
    func cardSurface(corner: CGFloat = Theme.cardCorner) -> some View {
        modifier(CardSurface(corner: corner))
    }
}

/// A big amber primary button used for the main step actions.
struct PrimaryButtonStyle: ButtonStyle {
    var enabled: Bool = true
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.body(17, weight: .bold))
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(enabled ? AnyShapeStyle(Theme.amberGradient)
                                  : AnyShapeStyle(Theme.surfaceHi))
            )
            .opacity(enabled ? (configuration.isPressed ? 0.85 : 1) : 0.5)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// A quieter outlined secondary button.
struct GhostButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.body(16, weight: .semibold))
            .foregroundStyle(Theme.cream)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Theme.surfaceHi)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Theme.mist, lineWidth: 1)
            )
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}
