import SwiftUI

/// "The quality of this plate": the three scores, each with one short reason from its own foods. A tap explains the score.
struct MealScoresPane: View {
    let scores: MealScores
    let items: [MealItem]
    @State private var explaining: MealScoreKind?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            FuelHeading(String(localized: "meal.quality.title", defaultValue: "The quality of this plate"))
            let why = MealScoring.composition(of: items)
            ForEach(MealScoreKind.allCases) { line($0, why: items.isEmpty ? nil : $0.result(in: why).reason) }
        }
        .sheet(item: $explaining) { kind in
            ScoreExplainerView(kind: kind, mealScore: kind.value(in: scores))
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
    }

    private func line(_ kind: MealScoreKind, why: String?) -> some View {
        let value = kind.value(in: scores)
        let words = why ?? kind.verdict(value)
        return Button { explaining = kind } label: {
            VStack(alignment: .leading, spacing: 7) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(kind.title).font(FATypography.sans(17, relativeTo: .body))
                    Spacer(minLength: 8)
                    FuelNumber(value: "\(value)", unit: String(localized: "meal.share.of100", defaultValue: "of 100"), size: 26)
                }
                .foregroundStyle(HomeTheme.day.ink)
                FuelLine(fraction: Double(value) / 100, tint: kind.fuelTint, height: 8, onDeep: false)
                Text(words).font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(kind.title): \(value) \(String(localized: "meal.share.of100", defaultValue: "of 100")). \(words)")
        .accessibilityAddTraits(.isButton)
    }
}

private extension MealScoreKind {
    func result(in composition: MealScoring.Composition) -> MealScoring.ScoreResult {
        switch self {
        case .digestion: composition.plantsFibre
        case .inflammation: composition.fatQuality
        case .glycemic: composition.carbQuality
        }
    }
}
