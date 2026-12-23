import SwiftUI

/// One of the three qualities as a slim, long card in its colour (owner, 2026-12-23): its name with one fact, its own drawing filled
/// to the score where a bar used to be, and the score. The same card wherever the three show; a tap explains the score.
struct QualityCard: View {
    let kind: MealScoreKind
    /// Nil = nothing scored yet.
    let value: Int?
    var fact: String? = nil
    let open: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    private var share: Double { Double(value ?? 0) / 100 }
    private var line: String? { value == nil ? String(localized: "data.none.title", defaultValue: "No data yet") : fact }

    private var spoken: String {
        let score = value.map { "\($0) " + String(localized: "meal.share.of100", defaultValue: "of 100") }
        return [kind.title, score, line].compactMap { $0 }.joined(separator: ", ")
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
        return Button(action: open) {
            content
                .foregroundStyle(Color.white)
                .padding(.horizontal, 18).padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)
                .background { FuelGround(kind.look) }
                .clipShape(shape)
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityHint(ScoreLegal.aboutTitle)
        .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder
    private var content: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 10) {
                words
                HStack(spacing: 16) {
                    drawing.frame(height: 48)
                    number
                }
            }
        } else {
            HStack(spacing: 12) {
                words
                drawing.frame(width: 92, height: 46)
                number.frame(minWidth: 40, alignment: .trailing)
            }
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(kind.title).font(FATypography.display(18, relativeTo: .headline)).lineLimit(2).minimumScaleFactor(0.85)
            if let line { Text(line).font(FATypography.sans(13, relativeTo: .footnote)).lineLimit(typeSize.isAccessibilitySize ? nil : 2) }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var drawing: some View { FuelInstrument(kind: kind.drawing, value: share, fills: true) }

    private var number: some View {
        Text(value.map { "\($0)" } ?? "–").font(.system(size: 32, weight: .light)).tracking(-1).monospacedDigit()
            .contentTransition(.numericText())
            .lineLimit(1).fixedSize()
    }
}

/// The three together, on one clock, each opening its explanation (with "About this score" in it).
struct QualityCards: View {
    let scores: MealScores?
    /// The scores are one meal's: the explanation shows that meal's number too.
    var ofOneMeal = false
    let fact: (MealScoreKind) -> String?
    @State private var explaining: MealScoreKind?

    var body: some View {
        VStack(spacing: 10) {
            ForEach(MealScoreKind.allCases) { kind in
                QualityCard(kind: kind, value: scores.map { kind.value(in: $0) }, fact: fact(kind)) { explaining = kind }
            }
        }
        .fuelClock()
        .sheet(item: $explaining) { kind in
            ScoreExplainerView(kind: kind, mealScore: ofOneMeal ? scores.map { kind.value(in: $0) } : nil)
        }
    }
}
