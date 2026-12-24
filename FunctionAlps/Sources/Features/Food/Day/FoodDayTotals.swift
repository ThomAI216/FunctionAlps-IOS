import Foundation

/// Today's sums. Nil where no meal today carries the value, so "no data" is never drawn as zero.
struct FoodDayTotals: Equatable, Sendable {
    let kcal: Double?
    let protein: Double?
    let carbs: Double?
    let fat: Double?
    let fibre: Double?

    init(meals: [MealLog]) {
        func sum(_ values: [Double]) -> Double? { values.isEmpty ? nil : values.reduce(0, +) }
        kcal = sum(meals.compactMap(\.totalCalories))
        protein = sum(meals.compactMap(\.totalProteinG))
        carbs = sum(meals.compactMap(\.totalCarbsG))
        fat = sum(meals.compactMap(\.totalFatG))
        fibre = sum(meals.compactMap { $0.totalFiberG ?? $0.micros["fiber_g"] })
    }

    /// How full a line or ring is; empty without a value or a target.
    static func fraction(_ value: Double?, of target: Int?) -> Double {
        guard let value, let target, target > 0 else { return 0 }
        return value / Double(target)
    }
}

/// The day's energy in one line: "1,240 of 2,000 kcal · 760 left".
enum FoodDayEnergy {
    /// Nil while no meal of today carries its energy.
    static func line(_ kcal: Double?, target: Int?) -> String? {
        guard let kcal else { return nil }
        let eaten = Int(kcal.rounded())
        guard let target else { return eaten.formatted() + " " + String(localized: "recipe.kcal", defaultValue: "kcal") }
        let goal = String(localized: "food.today.ofKcal", defaultValue: "of \(target.formatted()) kcal")
        return eaten.formatted() + " " + goal + " · " + rest(target - eaten)
    }

    private static func rest(_ left: Int) -> String {
        if left >= 0 { return String(localized: "food.today.left", defaultValue: "\(left.formatted()) left") }
        return String(localized: "food.today.over", defaultValue: "\((-left).formatted()) above target")
    }
}
