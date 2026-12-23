import Foundation

/// Which food on the plate brought most of a nutrient, from what the food tables gave each food.
enum MealNutrientSource {
    /// The dictionary's finer keys and the ones a food carries.
    private static let same: [String: String] = ["folate_dfe_mcg": "folate_mcg", "vitamin_a_re_mcg": "vitamin_a_mcg", "vitamin_d3_mcg": "vitamin_d_mcg", "omega3_total_g": "omega3_g"]
    private static let units: [(suffix: String, inMg: Double)] = [("_mcg", 0.001), ("_mg", 1), ("_g", 1000)]

    /// Nil when the foods carry no value for it, or together explain less than half of the meal's amount.
    static func food(_ key: String, total: Double, items: [MealItem]) -> String? {
        let parts = items.compactMap { item in amount(key, in: item).map { (name: item.name, amount: $0) } }.filter { $0.amount > 0 }
        let sum: Double = parts.reduce(0) { $0 + $1.amount }
        guard sum > 0, sum >= total * 0.5 else { return nil }
        return parts.max { $0.amount < $1.amount }?.name
    }

    /// The food's amount in the key's own unit.
    private static func amount(_ key: String, in item: MealItem) -> Double? {
        for name in [key, same[key]].compactMap({ $0 }) {
            if let value = item.micros[name] { return value }
            guard let unit = units.first(where: { name.hasSuffix($0.suffix) }) else { continue }
            let stem = String(name.dropLast(unit.suffix.count))
            for other in units where other.suffix != unit.suffix {
                if let value = item.micros[stem + other.suffix] { return value * other.inMg / unit.inMg }
            }
        }
        return nil
    }
}
