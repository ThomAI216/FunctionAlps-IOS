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

/// What stands beside the day's name: its coffees, and the supplements taken of those planned.
struct FoodDayCounts: Equatable, Sendable {
    /// Nil while the drinks are not known: a zero is only said once it is one.
    let coffees: Int?
    let taken: Int
    let planned: Int

    init(drinks: DrinkDay?, supplements: [SupplementLogic.Row]) {
        coffees = drinks.map { CaffeineCourse.coffees($0.drinks) }
        taken = supplements.filter(\.taken).count
        planned = supplements.count
    }

    var isEmpty: Bool { coffees == nil && planned == 0 }

    static func coffees(_ count: Int) -> String {
        switch count {
        case 0: String(localized: "food.coffees.none", defaultValue: "No coffee yet")
        case 1: String(localized: "food.coffees.one", defaultValue: "One coffee")
        default: String(localized: "food.coffees.many", defaultValue: "\(count) coffees")
        }
    }

    /// Both in words, for VoiceOver.
    var spoken: [String] {
        var lines: [String] = []
        if let coffees { lines.append(Self.coffees(coffees)) }
        if planned > 0 { lines.append(String(localized: "life.dial.a11y.supplements", defaultValue: "Supplements today: \(taken) of \(planned) taken.")) }
        return lines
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
