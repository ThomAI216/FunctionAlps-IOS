import Foundation

// What is at home, the recipes, the week's food money and the cooking hour. Shapes: docs/FOOD_LIFE.md.

struct Pantry: Codable, Sendable, Equatable {
    let items: [PantryItem]
    /// Recipes that use what is there, best match first.
    let cookNow: [RecipeSuggestion]
    static let empty = Pantry(items: [], cookNow: [])
}

struct PantryItem: Codable, Sendable, Equatable, Identifiable {
    enum Place: String, Codable, Sendable, CaseIterable { case fridge, freezer, cupboard }
    let id: String
    let foodItemId: String?
    let name: String
    let nameFr: String?
    let aisleCode: String?
    let place: Place
    /// Grams left, nil = an amount nobody measured (`qtyText`).
    let grams: Double?
    /// What was there when it came in: the bar's full length.
    let gramsStart: Double?
    let qtyText: String?
    /// A cooked dish kept for later: portions left, and its recipe.
    let portions: Double?
    let recipeId: String?
    let imagePath: String?
    let useBy: String?
    let daysLeft: Int?
    /// groceries · hand · voice · cooked
    let source: String
}

/// What the member adds by hand, by voice or after cooking.
struct PantryDraft: Codable, Sendable, Equatable {
    var name: String
    var grams: Double?
    var qtyText: String?
    var place: PantryItem.Place?
    var foodItemId: String?
    var source: String
}

/// `member_recipes`: a recipe card the member may cook. The server leaves out what breaks their exclusions.
struct RecipeSuggestion: Codable, Sendable, Equatable, Identifiable {
    let id: String
    let title: String
    let imagePath: String?
    let prepMinutes: Int?
    let cookMinutes: Int?
    let servings: Double?
    let tags: [String]
    /// Per portion. `kcal` is nil when the member's plan hides calories.
    let kcal: Double?
    let proteinG: Double?
    let carbsG: Double?
    let fatG: Double?
    let fiberG: Double?
    /// Per portion, of the nutrient asked for.
    let nutrientAmount: Double?
    /// Ingredients at home, out of the ones that count (staples and "to taste" left out).
    let atHome: Int?
    let needed: Int?
    let missing: [String]?
    /// About, per portion; nil = too few prices known.
    let chfPerPortion: Double?
    let favourite: Bool

    var totalMinutes: Int? { let m = (prepMinutes ?? 0) + (cookMinutes ?? 0); return m > 0 ? m : nil }
}

struct RecipeQuery: Sendable, Equatable, Hashable {
    var text: String?
    /// breakfast · lunch · dinner · snack
    var meal: String?
    var tags: [String] = []
    var maxMinutes: Int?
    /// A key of `computed_nutrition.micros` ("magnesium_mg"), or protein_g · fiber_g.
    var nutrient: String?
    /// What is at home first.
    var pantryFirst = false
    var limit = 30
}

struct FoodBudgetWeek: Codable, Sendable, Equatable {
    struct Meal: Codable, Sendable, Equatable, Identifiable {
        let date: String
        let slotId: String
        let mealType: String
        let title: String
        let chf: Double?
        var id: String { date + slotId }
    }
    struct Swap: Codable, Sendable, Equatable, Identifiable {
        let date: String
        let slotId: String
        let fromTitle: String
        let recipeId: String
        let title: String
        let imagePath: String?
        let savesChf: Double
        var id: String { date + slotId }
    }
    let from: String
    let to: String
    let weeklyChf: Int?
    /// About what the week's plan costs; nil without a plan or prices.
    let estimateChf: Double?
    let spentChf: Double
    /// The share of the ingredients (by weight) that have a price, 0 … 1.
    let pricedShare: Double
    let meals: [Meal]
    let swaps: [Swap]
    /// Nothing cheaper fits: the meals never get smaller to save money.
    let atFloor: Bool
}

struct PaidDraft: Codable, Sendable, Equatable {
    var chf: Double
    var label: String?
    var foodItemId: String?
    var grams: Double?
    var paidOn: String?
}

/// `member_prep_plan`: what to cook ahead in one go.
struct PrepPlan: Codable, Sendable, Equatable {
    struct Dish: Codable, Sendable, Equatable, Identifiable {
        let recipeId: String
        let title: String
        let imagePath: String?
        let portions: Double
        let prepMinutes: Int?
        let cookMinutes: Int?
        let freezes: Bool
        /// The days it feeds, "yyyy-MM-dd".
        let dates: [String]
        let steps: [String]
        var id: String { recipeId }
    }
    let day: String?
    let minutes: Int?
    let dishes: [Dish]
}

/// `menu-scan`: a restaurant menu, read for this member's day.
struct MenuScan: Codable, Sendable, Equatable {
    struct Dish: Codable, Sendable, Equatable, Identifiable {
        enum Fit: String, Codable, Sendable { case best, good, other }
        let name: String
        let price: String?
        let fit: Fit
        /// protein · vegetables · carbs_before · carbs_after · light_evening · rich · fried
        let marks: [String]
        /// Something on it matches what the member avoids: the app says "ask the kitchen", never "safe".
        let avoid: Bool
        var id: String { name + (price ?? "") }
    }
    let dishes: [Dish]
    /// We know of no food this member avoids: the page says to tell the restaurant about an allergy.
    var nothingNoted: Bool?
}
