import Foundation

/// One of the five small instruments of a meal: what it brought, and how much of the day's target that is.
struct MealShare: Sendable, Equatable, Identifiable {
    enum Part: String, Sendable, CaseIterable { case protein, carbs, fats, fibre, micros }

    let part: Part
    /// Grams, or out of 100 for the micronutrients. Nil = not known.
    let value: Int?
    /// 0 to 1. Nil without a target or a value: an instrument is never drawn empty for something nobody knows.
    let share: Double?
    var id: String { part.rawValue }

    static func of(_ meal: MealLog, profile: MemberProfile?) -> [MealShare] {
        func grams(_ part: Part, _ value: Double?, _ target: Int?) -> MealShare {
            MealShare(part: part, value: value.map { Int($0.rounded()) }, share: Self.share(value, target))
        }
        // The same measure as the day's on Home and the Food tab.
        let micros = MicroCoverage.overall(meals: [meal], sex: profile?.sex)
        return [
            grams(.protein, meal.totalProteinG, profile?.targetProteinG),
            grams(.carbs, meal.totalCarbsG, profile?.targetCarbsG),
            grams(.fats, meal.totalFatG, profile?.targetFatG),
            grams(.fibre, meal.totalFiberG, NutritionMath.fiberTarget(for: profile)),
            MealShare(part: .micros, value: micros, share: micros.map { Double($0) / 100 }),
        ]
    }

    static func share(_ value: Double?, _ target: Int?) -> Double? {
        guard let value, let target, target > 0 else { return nil }
        return max(0, value / Double(target))
    }
}
