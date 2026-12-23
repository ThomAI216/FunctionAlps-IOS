import SwiftUI

/// "How do you feel?": six arcs, one per answer of the check-in, and the average in the middle.
struct FeelingRing: View {
    let values: FeelingValues
    let theme: HomeTheme
    /// On the photo the arcs are lighter and the track is white.
    var onPhoto = false
    var size: CGFloat = 112
    /// One arc is chosen: the others step back.
    var picked: SignalKind? = nil
    /// Without them only the filled arcs are drawn (the ring's own glow on Trends).
    var tracks = true
    /// A coloured ground the arcs stand on: each keeps its colour, lifted only as far as it needs to stand out.
    var ground: SignalRGB? = nil

    private static let arc: CGFloat = 36.0 / 301.6

    var body: some View {
        ZStack {
            ForEach(Array(FeelingValues.order.enumerated()), id: \.element) { index, kind in
                segment(kind).rotationEffect(.degrees(-81.5 + 60 * Double(index)))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private func segment(_ kind: SignalKind) -> some View {
        let scale = size / 112
        let style = StrokeStyle(lineWidth: 8 * scale, lineCap: .round)
        let value = values[kind] ?? 0
        let tone = self.tone(kind, max(1, value))
        let filled = Self.arc * CGFloat(value) / 10
        return ZStack {
            if tracks {
                Circle().trim(from: 0, to: Self.arc)
                    .stroke(onPhoto ? Color.white.opacity(0.28) : theme.tint.opacity(0.14), style: style)
            }
            if value > 0 {
                Circle().trim(from: 0, to: filled)
                    .stroke(LinearGradient(colors: [tone.from, tone.to], startPoint: UnitPoint(x: 0.93, y: 0.5), endPoint: UnitPoint(x: 0.79, y: 0.8)), style: style)
                    .opacity(picked == nil || picked == kind ? 1 : 0.25)
            }
        }
        .padding(8 * scale)
        .animation(.easeOut(duration: 0.35), value: value)
    }

    private func tone(_ kind: SignalKind, _ value: Int) -> (from: Color, to: Color) {
        guard let ground else { return theme.tone(kind, value, light: onPhoto || theme.dark) }
        let line = SignalPalette.line(kind, score: Double(value), standingOn: ground)
        return (Color(line.from), Color(line.to))
    }
}
