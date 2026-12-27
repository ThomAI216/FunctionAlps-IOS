import SwiftUI

/// Each signal keeps the drawing and the colours it has on Home (owner, 2026-12-23): the energy bar filling from the left, the
/// night's bars, the mood's dots, the focus ring, the digestion ticks, the stress gauge. Low is restless and red, high is calm.
/// Without a level it waits, as on Home: the drawing at half strength, with no needle and no number beside it.
struct AboutInstrument: View {
    let kind: SignalKind
    /// 1 to 10 as stored (stress as calm); nil when unknown.
    let score: Double?
    var hours: Double? = nil

    /// Large enough to carry its card (owner, 2026-12-27): as wide as the card, the rings about 220 points across.
    var body: some View {
        switch kind {
        case .energy: across(height: 30, scale: 2.2)
        case .sleep: across(height: 104)
        case .mood, .motivation: across(height: 46, scale: 1.7)
        case .focus: round(scale: 1.7)
        case .digestion: round(scale: 1.8)
        case .stress: gauge
        }
    }

    /// As wide as its place. `scale`: what is drawn at one height is drawn narrower and enlarged.
    private func across(height: CGFloat, scale: CGFloat = 1) -> some View {
        GeometryReader { geo in
            drawing(canvas: CGSize(width: geo.size.width / scale, height: height))
                .scaleEffect(scale)
                .frame(width: geo.size.width, height: height * scale)
        }
        .frame(height: height * scale)
    }

    /// The gauge is a half circle: its height follows its width.
    private var gauge: some View {
        GeometryReader { geo in drawing(canvas: geo.size) }
            .aspectRatio(330.0 / 162.0, contentMode: .fit)
            .frame(maxWidth: 330)
            .frame(maxWidth: .infinity)
    }

    /// The rings are drawn at one size and scaled.
    private func round(scale: CGFloat) -> some View {
        let size = SignalInstrument.size(for: kind)
        return drawing(canvas: nil)
            .scaleEffect(scale)
            .frame(width: size.width * scale, height: size.height * scale)
            .frame(maxWidth: .infinity)
    }

    private func drawing(canvas: CGSize?) -> some View {
        SignalInstrument(kind: kind, score: score ?? 7, hours: hours, wide: kind == .sleep, waiting: score == nil, colour: .white, canvas: canvas)
    }
}

/// Home's moving colour of a signal at a level, deepened just enough for the sentences on it to read.
struct AboutSignalGround: View {
    let kind: SignalKind
    let score: Double
    /// Where the words end, from the top (0 to 1): below it the colour is Home's own. Nil = words all over.
    var clearFrom: CGFloat? = nil

    var body: some View {
        let veil = Self.veil(kind, score: score)
        ZStack {
            SignalField(kind: kind, score: score)
            if let clearFrom {
                LinearGradient(stops: [.init(color: veil, location: 0), .init(color: veil, location: clearFrom), .init(color: veil.opacity(0), location: 1)],
                               startPoint: .top, endPoint: .bottom)
            } else {
                veil
            }
        }
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The higher the level the brighter the colour, so the deeper the veil. Energy's yellow needs the most.
    static func veil(_ kind: SignalKind, score: Double) -> Color {
        let part: Double = 1 - SignalPalette.level(score) / 2
        let up: Double = 1 - part * part
        let (color, low, high): (UInt32, Double, Double) = switch kind {
        case .energy, .motivation: (0x6A2200, 0.14, 0.6)
        case .sleep: (0x1A1466, 0.1, 0.31)
        case .mood: (0x3A0A5A, 0.2, 0.31)
        case .digestion: (0x062E28, 0.04, 0.28)
        case .focus: (0x2A1030, 0.04, 0.24)
        case .stress: (0x06203E, 0.04, 0.2)
        }
        return Color(hex: color, opacity: low + (high - low) * up)
    }
}
