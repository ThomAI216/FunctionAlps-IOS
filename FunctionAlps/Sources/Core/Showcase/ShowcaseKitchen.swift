#if DEBUG
import Foundation

/// A photographed fridge, a photographed recipe and a recipe on the groceries, for the screenshot build.
enum ShowcaseKitchen {
    static let ownId = "r-own-tart"

    static let fridge = FridgeRead(items: [
        find("Milk", .fridge, grams: 1000), find("Eggs", .fridge, count: 6, .piece), find("Red peppers", .fridge, count: 3, .piece),
        find("Spinach", .fridge, grams: 200), find("Greek yogurt", .fridge, count: 2, .pack), find("Tomato sauce", .cupboard, count: 1, .jar),
        find("Lentils", .cupboard, count: 2, .tin), find("Peas", .freezer, grams: 500),
        find("Pesto", .fridge, count: 1, .jar, sure: false), find("Leftover rice", .fridge, sure: false),
    ])

    private static func find(_ name: String, _ place: PantryItem.Place, grams: Double? = nil, count: Int? = nil, _ unit: FridgeFind.Unit? = nil, sure: Bool = true) -> FridgeFind {
        FridgeFind(name: name, foodItemId: sure ? "food-" + name : nil, place: place, grams: grams, count: count, unit: unit, sure: sure)
    }

    static let recipe = RecipeRead(title: "Leek and mountain cheese tart", portions: 4, minutes: 50, ingredients: [
        line("Leeks", 600), line("Shortcrust pastry", 270), line("Mountain cheese", 150), line("Eggs", 165), line("Cream", 200), line("Nutmeg", nil),
    ], steps: ["Slice the leeks and soften them in butter for ten minutes.", "Beat the eggs with the cream and the nutmeg.", "Line the tin, fill it, add the cheese and bake for thirty minutes."])

    private static func line(_ name: String, _ grams: Double?) -> OwnRecipeLine { OwnRecipeLine(name: name, grams: grams, foodItemId: nil) }

    static func basket(portions: Double) -> RecipeBasket {
        RecipeBasket(inList: portions > 0, portions: portions > 0 ? portions : nil, atHome: 3, toBuy: 4, chf: 2.1 * portions)
    }

    static let extras = [GroceryExtra(recipeId: "r-bowl", title: "Chickpea, quinoa and avocado bowl", portions: 4, atHome: 3, toBuy: 3, chf: 8.4)]
    static let loose = [GroceryLooseItem(id: "loose-sumac", label: "Sumac", recipe: "Chickpea, quinoa and avocado bowl", qtyText: nil, checked: false)]
}

extension ShowcaseBackend {
    func kitchenPhotosOn() async throws -> Bool { true }
    func kitchenPhotoConsent(locale: String) async throws -> KitchenPhotoConsent? {
        KitchenPhotoConsent(consentKey: "kitchen_photo_ai", version: "v1", locale: "en", title: "Photos of your kitchen",
                            summary: "To recognise the food in a photo of your fridge, or to read a recipe, we use an AI made by OpenAI, in the United States. We need your agreement, and you can change your mind.",
                            bodyMd: "**What is sent.** The photo and your language, nothing else.\n\n**What we keep.** Never the photo.", contentHash: nil, accepted: false, decided: false)
    }
    func readFridge(imagesBase64: [String], locale: String) async throws -> FridgeRead { ShowcaseKitchen.fridge }
    func readRecipePhoto(imagesBase64: [String], locale: String) async throws -> RecipeRead { ShowcaseKitchen.recipe }
    func saveOwnRecipe(_ draft: OwnRecipeDraft) async throws -> String { "r-soup" }
    func ownRecipes() async throws -> [OwnRecipe] { [OwnRecipe(id: ShowcaseKitchen.ownId, title: ShowcaseKitchen.recipe.title, servings: 4, cookMinutes: 50)] }
    func deleteOwnRecipe(id: String) async throws {}
    /// The bowl is on the list already, so its page shows the basket filled.
    func recipeBasket(id: String, portions: Double?) async throws -> RecipeBasket {
        if let portions { return ShowcaseKitchen.basket(portions: portions) }
        return id == "r-bowl" ? ShowcaseKitchen.basket(portions: 4) : RecipeBasket(inList: false)
    }
}
#endif
