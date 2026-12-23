import Foundation

extension MealNutrients.Group {
    var title: String {
        switch self {
        case .vitamins: return String(localized: "nutrientGroup.vitamins.name", defaultValue: "Vitamins")
        case .minerals: return String(localized: "nutrientGroup.minerals.name", defaultValue: "Minerals")
        case .aminoAcids: return String(localized: "meal.nutrients.group.aminoAcids", defaultValue: "Amino acids")
        case .fattyAcids: return String(localized: "meal.nutrients.group.fattyAcids", defaultValue: "Fatty acids")
        case .carotenoids: return String(localized: "meal.nutrients.group.carotenoids", defaultValue: "Carotenoids")
        case .other: return String(localized: "meal.nutrients.group.other", defaultValue: "Other")
        }
    }
}

/// Amounts across six orders of magnitude (grams of fat, micrograms of selenium) in the member's locale.
enum NutrientAmount {
    static func number(_ value: Double) -> String {
        if value == 0 { return "0" }
        if value < 0.001 { return "<" + 0.001.formatted(.number.precision(.fractionLength(3))) }
        if value >= 100 { return "\(Int(value.rounded()))" }
        let digits = value >= 1 ? 1 : value >= 0.1 ? 2 : 3
        return value.formatted(.number.precision(.fractionLength(0...digits)))
    }

    static func text(_ value: Double, unit: String) -> String {
        unit.isEmpty || unit == "ratio" ? number(value) : "\(number(value)) \(unit)"
    }
}
