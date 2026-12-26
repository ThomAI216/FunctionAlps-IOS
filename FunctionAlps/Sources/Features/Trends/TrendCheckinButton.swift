import SwiftUI

/// The way to the check-in, on the row of the days (owner, 2026-12-25): a small piece of the signal's own card, with its ground, its slow
/// glows and its white edge, coloured by the same score. The functional score has no card: its button wears the ring's six colours around the
/// page's navy. Once answered today it carries a check mark and still opens, to change an answer.
struct TrendCheckinButton: View {
    let line: TrendLine
    /// nil = the functional score.
    let kind: SignalKind?
    let action: () -> Void

    private static let height: CGFloat = 34
    /// The ground is drawn taller than the pill, so that the card's deep middle lies under the words.
    private static let field: CGFloat = 58

    /// The score the card's ground is drawn at; a good day where there is none yet.
    private var score: Double { line.last.flatMap { line.scores[$0] } ?? 7 }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if line.answeredToday { Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)) }
                Text(String(localized: "trends.checkin", defaultValue: "Check in"))
                    .font(FATypography.sans(14, .semibold, relativeTo: .subheadline))
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(Color.white)
            .shadow(color: Color.black.opacity(0.4), radius: 2)
            .padding(.horizontal, 15)
            .frame(minHeight: Self.height)
            .background { ground }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue(line.answeredToday ? String(localized: "trends.pill.done", defaultValue: "Answered today")
                                               : String(localized: "trends.pill.open", defaultValue: "Not answered today yet"))
    }

    /// As large as the pill whatever is drawn in it: the taller ground lies over a clear one and is cut to it.
    private var ground: some View {
        Color.clear
            .overlay {
                ZStack {
                    if let kind {
                        SignalField(kind: kind, score: score).frame(height: Self.field)
                        Color.black.opacity(0.12)
                    } else {
                        Color(hex: 0x14286A)
                    }
                }
            }
            .overlay { if kind == nil { Capsule().stroke(Self.ring, lineWidth: 14).blur(radius: 7) } }
            .overlay { Capsule().stroke(Color.white.opacity(0.28), lineWidth: 8).blur(radius: 5) }
            .clipShape(Capsule())
            .overlay { Capsule().strokeBorder(Color.white.opacity(0.34), lineWidth: 1) }
            .shadow(color: glow.opacity(0.5), radius: 8)
            .allowsHitTesting(false)
    }

    private var glow: Color {
        guard let kind else { return Color(hex: 0x5C74E0) }
        return Color(SignalPalette.line(kind, score: score, light: false).to)
    }

    /// The six signals around it, where the ring has them: sleep first, clockwise from the top.
    private static let ring = AngularGradient(
        colors: (FeelingValues.order + [FeelingValues.order[0]]).map { Color(SignalPalette.line($0, score: 8, light: false).to) },
        center: .center, startAngle: .degrees(-60), endAngle: .degrees(300))

    private var label: String {
        let word = String(localized: "trends.checkin", defaultValue: "Check in")
        return kind.map { word + ", " + SignalText.title($0) } ?? word
    }
}
