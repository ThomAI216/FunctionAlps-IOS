import Foundation

// The CM OS names behind `KitchenBackend`: RPCs of `20261223123000_member_recipes.sql` and the function `kitchen-photo`.
extension SupabaseBackend {
    private struct PhotoBody: Encodable, Sendable { let kind: String; let imagesBase64: [String]; let locale: String }
    private struct ConsentBody: Encodable, Sendable { let pLocale: String }
    private struct StatusBody: Encodable, Sendable { let kind = "status" }
    private struct Status: Decodable, Sendable { let on: Bool }
    private struct RecipeBody: Encodable, Sendable { let pRecipe: OwnRecipeDraft }
    private struct BasketBody: Encodable, Sendable { let pRecipe: String; let pPortions: Double? }
    private struct TickBody: Encodable, Sendable { let pRef: String; let pOn: Bool }
    private struct Refusal: Decodable, Sendable { let error: String? }
    private struct Saved: Decodable, Sendable { let id: String }
    private struct Done: Decodable, Sendable { let ok: Bool? }

    func kitchenPhotosOn() async throws -> Bool {
        let status: Status = try await functions.invoke("kitchen-photo", body: StatusBody())
        return status.on
    }

    func kitchenPhotoConsent(locale: String) async throws -> KitchenPhotoConsent? {
        let rows: [KitchenPhotoConsent] = try await rest.rpc("member_kitchen_photo_consent", body: ConsentBody(pLocale: locale))
        return rows.first
    }

    func readFridge(imagesBase64: [String], locale: String) async throws -> FridgeRead {
        try await readPhoto(PhotoBody(kind: "fridge", imagesBase64: imagesBase64, locale: locale))
    }

    func readRecipePhoto(imagesBase64: [String], locale: String) async throws -> RecipeRead {
        try await readPhoto(PhotoBody(kind: "recipe", imagesBase64: imagesBase64, locale: locale))
    }

    private func readPhoto<Result: Decodable & Sendable>(_ body: PhotoBody) async throws -> Result {
        let reply = try await functions.invokeAccepting([403, 422, 429, 503], "kitchen-photo", body: body)
        switch reply.status {
        case 422: throw KitchenPhotoError.unreadable
        case 429: throw KitchenPhotoError.dailyLimit
        case 503: throw KitchenPhotoError.closed
        case 403:
            switch (try? JSON.decode(Refusal.self, from: reply.body))?.error {
            case "consent_required": throw KitchenPhotoError.consentRequired
            case "choice_required": throw KitchenPhotoError.choiceRequired
            case "ai_off": throw KitchenPhotoError.aiOff
            default: throw AppError.fromStatus(403, body: reply.body)
            }
        default: return try JSON.decode(Result.self, from: reply.body)
        }
    }

    func saveOwnRecipe(_ draft: OwnRecipeDraft) async throws -> String {
        let saved: Saved = try await rest.rpc("member_recipe_put", body: RecipeBody(pRecipe: draft))
        return saved.id
    }

    /// RLS answers this member's own recipes only.
    func ownRecipes() async throws -> [OwnRecipe] {
        try await rest.select("recipes", query: [
            PG.select("id,title,servings,cook_minutes"), PG.eq("source_kind", "member"), PG.eq("is_active", "true"),
            PG.order("created_at", descending: true), PG.limit(200),
        ])
    }

    func deleteOwnRecipe(id: String) async throws {
        try await rest.delete("recipes", query: [PG.eq("id", id), PG.eq("source_kind", "member")])
    }

    /// RLS lets a member delete lines of their own recipes only.
    func deleteOwnRecipeLine(id: String, recipeId: String) async throws {
        try await rest.delete("recipe_ingredients", query: [PG.eq("id", id), PG.eq("recipe_id", recipeId)])
    }

    func recipeBasket(id: String, portions: Double?) async throws -> RecipeBasket {
        try await rest.rpc("member_grocery_recipe", body: BasketBody(pRecipe: id, pPortions: portions))
    }

    /// A line of a list without a plan, or of an added recipe: `ref` is the food, or the ingredient line.
    func tickGrocery(ref: String, on: Bool) async throws {
        let _: Done = try await rest.rpc("member_grocery_tick", body: TickBody(pRef: ref, pOn: on))
    }
}
