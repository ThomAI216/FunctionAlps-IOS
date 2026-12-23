import Foundation

/// The kitchen's photos, the member's own recipes and the recipes on this week's groceries. A part of `FunctionAlpsBackend`
/// kept in its own file. Defaults: absent from a backend that does not model it.
protocol KitchenBackend: Sendable {
    /// Whether the server reads kitchen photos at the moment. Sends nothing of the member's.
    func kitchenPhotosOn() async throws -> Bool
    /// `kitchen-photo`: one to three base64 JPEGs, read once and never stored. Called only after the member agreed to where they go.
    func readFridge(imagesBase64: [String], locale: String) async throws -> FridgeRead
    func readRecipePhoto(imagesBase64: [String], locale: String) async throws -> RecipeRead
    /// `member_recipe_put`; answers the recipe's id.
    func saveOwnRecipe(_ draft: OwnRecipeDraft) async throws -> String
    func ownRecipes() async throws -> [OwnRecipe]
    func deleteOwnRecipe(id: String) async throws
    /// `member_grocery_recipe`: nil portions = only look, 0 = take it out, else that many portions on the list.
    func recipeBasket(id: String, portions: Double?) async throws -> RecipeBasket
}

extension KitchenBackend {
    private func absent() -> AppError { .unknown(detail: "kitchen not supported") }
    func kitchenPhotosOn() async throws -> Bool { false }
    func readFridge(imagesBase64: [String], locale: String) async throws -> FridgeRead { throw absent() }
    func readRecipePhoto(imagesBase64: [String], locale: String) async throws -> RecipeRead { throw absent() }
    func saveOwnRecipe(_ draft: OwnRecipeDraft) async throws -> String { throw absent() }
    func ownRecipes() async throws -> [OwnRecipe] { [] }
    func deleteOwnRecipe(id: String) async throws { throw absent() }
    func recipeBasket(id: String, portions: Double?) async throws -> RecipeBasket { throw absent() }
}
