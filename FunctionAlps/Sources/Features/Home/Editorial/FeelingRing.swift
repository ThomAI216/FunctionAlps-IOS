import SwiftUI

/// "How do you feel?": five arcs, one per answer of the check-in, and the average in the middle.
struct FeelingRing: View {
    let values: FeelingValues
    let theme: HomeTheme
    /// On the photo the arcs are lighter and the track is white.
    var onPhoto = false
    var size: CGFloat = 112

    private static let arc: CGFloat = 46.0 / 301.6

    var body: some View {
        ZStack {
            ForEach(Array(FeelingValues.order.enumerated()), id: \.element) { index, kind in
                segment(kind).rotationEffect(.degrees(-81.5 + 72 * Double(index)))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private func segment(_ kind: SignalKind) -> some View {
        let scale = size / 112
        let style = StrokeStyle(lineWidth: 8 * scale, lineCap: .round)
        let value = values[kind] ?? 0
        let tone = theme.tone(kind, max(1, value), light: onPhoto || theme.dark)
        let filled = Self.arc * CGFloat(value) / 10
        return ZStack {
            Circle().trim(from: 0, to: Self.arc)
                .stroke(onPhoto ? Color.white.opacity(0.28) : theme.tint.opacity(0.14), style: style)
            if value > 0 {
                Circle().trim(from: 0, to: filled)
                    .stroke(LinearGradient(colors: [tone.from, tone.to], startPoint: UnitPoint(x: 0.93, y: 0.5), endPoint: UnitPoint(x: 0.79, y: 0.8)), style: style)
            }
        }
        .padding(8 * scale)
        .animation(.easeOut(duration: 0.35), value: value)
    }
}
