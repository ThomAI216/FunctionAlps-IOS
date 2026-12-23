#if DEBUG
import Foundation

/// What the pages of a meal show in the showcase.
extension ShowcaseData {
    /// A sample profile: carbs first, protein, fats last.
    static var digestion: MealDigestionProfile {
        func hump(_ peak: Double) -> [Double] { (0...32).map { pow(Double($0) * 15 / peak, 2) * exp(2 * (1 - Double($0) * 15 / peak)) } }
        let left: [Double] = (0...32).map { pow(2, -pow(Double($0) * 15 / 108, 1.8)) }
        return MealDigestionProfile(from: 2.5, to: 4.5, drawnMinutes: 210, digestion: left, protein: hump(150), carbs: hump(70), fat: hump(180), grams: .init(protein: 32, carbs: 60, fat: 21),
                                    reasons: [.init(key: "fibre_high", value: 9), .init(key: "protein_rich", value: 32)], own: [.init(part: .energy, times: 5, of: 6)])
    }

    /// Sample references, from the amounts the nutrient pages already use, so the share lines have something to say.
    static var nutrientReferences: [NutrientReference] {
        MicroCoverage.nutrients.compactMap { nutrient in
            guard let amount = nutrient.rdaFemale else { return nil }
            return NutrientReference(nutrientKey: nutrient.field, setCode: "showcase", sex: "any", lifeStage: "adult", kind: "AI", amount: amount, unit: MealNutrients.unit(fromKey: nutrient.field))
        }
    }
}
#endif
