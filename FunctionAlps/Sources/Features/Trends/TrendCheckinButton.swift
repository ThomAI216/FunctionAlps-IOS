import SwiftUI

/// The way to the check-in, on the row of the days (owner, 2026-12-25): white for the functional score, in the signal's own colours for a
/// signal. Once answered today it carries a check mark and still opens, to change an answer.
struct TrendCheckinButton: View {
    let line: TrendLine
    /// nil = the functional score.
    let kind: SignalKind?
    let action: () -> Void

    nonisolated private static let dark = SignalRGB(hex: 0x1A1A16)
    nonisolated private static let white = SignalRGB(r: 1, g: 1, b: 1)

    /// One plain colour: the bright end of the signal's own curve at its last score.
    nonisolated static func color(_ kind: SignalKind?, score: Double?) -> SignalRGB {
        kind.map { SignalPalette.line($0, score: score ?? 7, light: false).to } ?? white
    }

    /// White or dark words, whichever stand out more.
    nonisolated static func ink(on color: SignalRGB) -> SignalRGB {
        MealInk.contrast(white, color) >= MealInk.contrast(dark, color) ? white : dark
    }

    var body: some View {
        let color = Self.color(kind, score: line.last.flatMap { line.scores[$0] })
        Button(action: action) {
            HStack(spacing: 5) {
                if line.answeredToday { Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)) }
                Text(String(localized: "trends.checkin", defaultValue: "Check in"))
                    .font(FATypography.sans(14, .semibold, relativeTo: .subheadline))
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(Color(Self.ink(on: color)))
            .padding(.horizontal, 14)
            .frame(minHeight: 32)
            .background {
                Capsule().fill(Color(color))
                    .overlay { Capsule().strokeBorder(Color.white.opacity(0.3), lineWidth: 1) }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue(line.answeredToday ? String(localized: "trends.pill.done", defaultValue: "Answered today")
                                               : String(localized: "trends.pill.open", defaultValue: "Not answered today yet"))
    }

    private var label: String {
        let word = String(localized: "trends.checkin", defaultValue: "Check in")
        return kind.map { word + ", " + SignalText.title($0) } ?? word
    }
}
