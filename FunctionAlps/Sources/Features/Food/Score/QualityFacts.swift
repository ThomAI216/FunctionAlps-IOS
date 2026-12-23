import Foundation

/// The short fact under each quality: what the meals hold, counted from their own foods. Nil where it is not known.
struct QualityFacts: Equatable, Sendable {
    let fibre: Int?
    let carbs: Int?
    let plants: Int
    /// The one or two foods that bring most of the fat.
    let fatFoods: [String]

    init(meals: [MealLog]) {
        let totals = FoodDayTotals(meals: meals)
        let items = meals.flatMap(\.items)
        fibre = totals.fibre.map { Int($0.rounded()) }
        carbs = totals.carbs.map { Int($0.rounded()) }
        plants = MealScoring.plantCount(in: items)
        fatFoods = Self.fatFoods(items)
    }

    /// Named only when they bring at least half of it together; the second only when it counts.
    static func fatFoods(_ items: [MealItem]) -> [String] {
        var grams: [String: Double] = [:]
        for item in items where !item.name.isEmpty { grams[lowered(item.name), default: 0] += max(0, item.fatG ?? 0) }
        let total: Double = grams.values.reduce(0, +)
        guard total >= 1 else { return [] }
        let ranked = grams.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }
        let named = ranked.prefix(2).enumerated().filter { $0.offset == 0 || $0.element.value >= total * 0.2 }.map(\.element)
        guard named.reduce(0, { $0 + $1.value }) >= total * 0.5 else { return [] }
        return named.map(\.key)
    }

    /// "Olive oil" inside a sentence; "BBQ sauce" stays as it is.
    private static func lowered(_ name: String) -> String {
        let second = name.dropFirst().first
        return second?.isUppercase == true ? name : name.prefix(1).lowercased() + name.dropFirst()
    }

    func line(_ kind: MealScoreKind) -> String? {
        switch kind {
        case .digestion:
            let parts = [fibre.map { String(localized: "meal.why.fibre", defaultValue: "\($0) g of fibre") }, plantsWord].compactMap { $0 }
            return parts.isEmpty ? nil : parts.joined(separator: ", ")
        case .inflammation:
            switch fatFoods.count {
            case 0: return nil
            case 1: return String(localized: "quality.fats.one", defaultValue: "Mostly \(fatFoods[0])")
            default: return String(localized: "quality.fats.two", defaultValue: "Mostly \(fatFoods[0]) and \(fatFoods[1])")
            }
        case .glycemic:
            guard let carbs, carbs > 0, let fibre else { return nil }
            return String(localized: "quality.carbs", defaultValue: "\(carbs) g of carbs, \(fibre) g of fibre")
        }
    }

    private var plantsWord: String? {
        switch plants {
        case 0: nil
        case 1: String(localized: "quality.plants.one", defaultValue: "1 plant")
        default: String(localized: "quality.plants.many", defaultValue: "\(plants) plants")
        }
    }
}
