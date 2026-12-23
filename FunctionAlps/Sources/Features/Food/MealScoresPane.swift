import SwiftUI

/// "The quality of this plate": the three qualities, each with one short fact from its own foods. A tap explains the score.
struct MealScoresPane: View {
    static let anchor = "meal.quality"

    let meal: MealLog
    let scores: MealScores

    var body: some View {
        let facts = QualityFacts(meals: [meal])
        let why: MealScoring.Composition? = meal.items.isEmpty ? nil : MealScoring.composition(of: meal.items)
        VStack(alignment: .leading, spacing: 14) {
            FuelHeading(String(localized: "meal.quality.title", defaultValue: "The quality of this plate"))
            QualityCards(scores: scores, ofOneMeal: true) { kind in facts.line(kind) ?? why.flatMap { kind.result(in: $0).reason } }
        }
        .id(Self.anchor)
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
