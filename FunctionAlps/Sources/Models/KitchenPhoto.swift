import Foundation

// What a photo of a kitchen or of a recipe says, the member's own recipes, and a recipe on this week's groceries.
// Shapes: docs/FOOD_LIFE.md.

/// `kitchen-photo`, kind `fridge`.
struct FridgeRead: Codable, Sendable, Equatable {
    let items: [FridgeFind]
}

/// One food seen in the photo. Nothing is stored before the member has checked it.
struct FridgeFind: Codable, Sendable, Equatable {
    enum Unit: String, Codable, Sendable, CaseIterable { case piece, pack, jar, bottle, tin, bunch }
    let name: String
    let foodItemId: String?
    let place: PantryItem.Place
    let grams: Double?
    let count: Int?
    let unit: Unit?
    /// False = the photo does not show clearly what it is: the member is asked.
    let sure: Bool
}

/// `kitchen-photo`, kind `recipe`: what the page says, and nil or empty where it says nothing.
struct RecipeRead: Codable, Sendable, Equatable {
    let title: String
    let portions: Int?
    let minutes: Int?
    let ingredients: [OwnRecipeLine]
    let steps: [String]
}

/// An ingredient of the member's own recipe, for the whole dish. No grams = to taste.
struct OwnRecipeLine: Codable, Sendable, Equatable {
    var name: String
    var grams: Double?
    var foodItemId: String?
}

/// `member_recipe_put`: a recipe only this member sees.
struct OwnRecipeDraft: Codable, Sendable, Equatable {
    let title: String
    let portions: Int
    let minutes: Int?
    let ingredients: [OwnRecipeLine]
    let steps: [String]
}

struct OwnRecipe: Codable, Sendable, Equatable, Identifiable {
    let id: String
    let title: String
    let servings: Double?
    let cookMinutes: Int?
}

/// `member_grocery_recipe`: this recipe on this week's list, with what it adds to it.
struct RecipeBasket: Codable, Sendable, Equatable {
    let inList: Bool
    var portions: Double? = nil
    /// Its foods that are at home already.
    var atHome: Int? = nil
    var toBuy: Int? = nil
    /// About what the rest costs; nil = too few prices known.
    var chf: Double? = nil
}

/// Why a photo got no answer.
enum KitchenPhotoError: Error, Equatable, Sendable {
    /// `choiceRequired`: the health consent is there, the yes to kitchen photos is not.
    case consentRequired, choiceRequired, aiOff, dailyLimit, unreadable, closed
}

/// "Photos of your kitchen" (`kitchen_photo_ai`): the server's words and where the member stands, in the shape of Orbi's choice.
typealias KitchenPhotoConsent = OrbiConsent
