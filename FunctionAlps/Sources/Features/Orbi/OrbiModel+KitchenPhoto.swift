import Foundation

// THE JOIN with the kitchen's own service (`kitchen-photo`: FoodLifeService.readFridge and setBasket, KitchenPhotoView), built in another branch (ca9d55c).
// Orbi has no reader of his own: this file is the only place that hands over a picture of a kitchen or puts a recipe on the list. That service has its own
// consent (`kitchen_photo_ai`: the picture goes to another recipient, so Orbi's consent never stands in for it) and its own daily count. Until it is here, and
// whenever it is closed, Orbi asks the member to say what they have: "I have eggs, spinach and rice" finds the same recipes.
// docs/orbi.md, "To join", has the lines that replace the bodies marked JOIN.
extension OrbiModel {
    enum KitchenRead: Sendable, Equatable {
        case foods([OrbiFood])
        /// Their yes to photos of the kitchen is missing. Nothing was sent.
        case needsYes
        /// The server reads no such photos at the moment.
        case closed
        case failed(String)
    }

    /// JOIN 1: the picture → its foods, through the kitchen's service, its consent first.
    func kitchenPhoto(_ jpeg: Data) async -> KitchenRead { .closed }

    /// JOIN 2: the reading of a photographed recipe, as a cover over this page (`OrbiCover`). Until it is here, its name finds it.
    func openRecipePhoto(_ ref: String) {
        ready(ref)
        offerErrors[ref] = String(localized: "orbi.recipe.tell", defaultValue: "I can't read this recipe for now. Tell me its name, and I'll look for it.")
    }

    /// JOIN 3: a recipe's missing foods on this week's list. The service puts the recipe on it less what is at home, also without a plan; until then they
    /// go on it as the member's own lines.
    func putOnList(_ recipe: OrbiRecipe, key: String) async throws {
        _ = try await shop(recipe.missing.map { ($0, nil) }, key: key)
    }

    func takeOffList(_ key: String) async -> Bool { await removeLines(key) }

    static var kitchenTell: String {
        String(localized: "orbi.fridge.tell", defaultValue: "I can't read this photo for now. Tell me what you have, and I'll go from there.")
    }
}
