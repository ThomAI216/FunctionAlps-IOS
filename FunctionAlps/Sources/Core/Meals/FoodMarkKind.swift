import SwiftUI

/// The small drawing that stands for a food the photo never showed — salt, the spices, the oil, a
/// dressing, the sugar in a coffee (owner, 2026-12-23). Chosen from the food's OWN name and drawn in
/// the app's thin hand: never a cut-out or a photograph of something else, which would show the member
/// a picture of a food they did not eat.
enum FoodMarkKind: String, Sendable, Equatable, CaseIterable {
    case salt, spice, herb, oil, dressing, sugar, other

    /// Matched in this order, so "salted caramel" is sugar and "salted butter" is the oil it is.
    private static let words: [(FoodMarkKind, [String])] = [
        (.sugar, ["sugar", "sucre", "honey", "miel", "syrup", "sirop", "maple", "erable", "agave", "caramel", "jam", "confiture", "sweetener", "edulcorant", "stevia"]),
        (.dressing, ["dressing", "vinaigrette", "sauce", "mayonnaise", "mayo", "ketchup", "mustard", "moutarde", "pesto", "aioli", "vinegar", "vinaigre", "tamari", "dip", "coulis", "assaisonnement"]),
        (.oil, ["oil", "huile", "butter", "beurre", "ghee", "margarine"]),
        (.salt, ["salt", "sel", "salted", "sale", "salee"]),
        (.spice, ["pepper", "poivre", "spice", "spices", "epice", "epices", "cumin", "paprika", "curry", "cinnamon", "cannelle", "turmeric", "curcuma", "ginger", "gingembre", "chilli", "chili", "piment", "nutmeg", "muscade", "cardamom", "cardamome"]),
        (.herb, ["herb", "herbs", "herbe", "herbes", "parsley", "persil", "basil", "basilic", "thyme", "thym", "rosemary", "romarin", "oregano", "origan", "mint", "menthe", "coriander", "coriandre", "dill", "aneth", "chive", "chives", "ciboulette", "bay", "laurier"]),
    ]

    /// The mark for a food's name. Falls to `.other` — a neutral mark — rather than guessing.
    static func forName(_ name: String) -> FoodMarkKind {
        let tokens = MealScoring.tokenise(name)
        guard !tokens.isEmpty else { return .other }
        for (kind, list) in words where list.contains(where: { tokens.contains($0) }) { return kind }
        return .other
    }
}

/// One colour per food group, for the bar a meal with no photo gets and for the rim of a round crop.
/// Descriptive, never a verdict: greens for plants, browns for grains, gold for fats, rose for the
/// protein foods, stone for anything we did not place.
enum FoodGroupTint {
    static func color(for group: MealScoring.FoodGroup) -> Color {
        switch group {
        case .vegetable, .fruit, .herbSpice: Color(hex: 0x2E6B46)
        case .legume: Color(hex: 0xBE3C68)
        case .wholeGrain, .refinedGrain: Color(hex: 0x8A6322)
        case .nutSeed: Color(hex: 0xA8702A)
        case .fishOily, .fishLean, .poultry, .redMeat, .processedMeat, .egg, .dairy: Color(hex: 0xC1543F)
        case .oilUnsat, .oilSat: Color(hex: 0xC99A18)
        case .sweet, .sweetDrink, .friedFast: Color(hex: 0xB07A3A)
        case .other: Color(hex: 0x6E7B72)
        }
    }

    /// The colour for a food by name, through the app's own classifier — the same one that scores it.
    static func color(name: String, category: String? = nil) -> Color {
        color(for: MealScoring.classify(name: name, category: category))
    }
}
