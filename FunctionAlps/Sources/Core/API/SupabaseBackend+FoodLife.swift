import Foundation

// The CM OS names behind `FoodLifeBackend`: RPCs of `20261222_food_life.sql` and three edge functions.
// Every RPC runs as the signed-in member and answers their own rows only.
extension SupabaseBackend {
    private struct LifeBody: Encodable, Sendable { let pLife: FoodLife }
    private struct ChangeBody: Encodable, Sendable { let pDay: String; let pChange: DayChange? }
    private struct DaysBody: Encodable, Sendable { let from: String?; let days: Int; let preview: FoodLife?; let timeZone: String }
    private struct TalkBody: Encodable, Sendable { let text: String; let life: FoodLife; let asked: [String]; let locale: String }
    private struct PutBody: Encodable, Sendable { let pItems: [PantryDraft] }
    private struct ItemBody: Encodable, Sendable { let pId: String; let pGrams: Double?; let pPortions: Double?; let pPlace: String?; let pFinished: Bool }
    private struct StockBody: Encodable, Sendable { let pPlan: String?; let pPeriodStart: String? }
    private struct CookedBody: Encodable, Sendable { let pRecipe: String; let pPortions: Double; let pKept: Double; let pPlace: String }
    private struct RecipesBody: Encodable, Sendable {
        let pQuery: String?; let pMeal: String?; let pTags: [String]?; let pMaxMinutes: Int?; let pNutrient: String?; let pPantryFirst: Bool; let pLimit: Int
    }
    private struct FavouriteBody: Encodable, Sendable { let pRecipe: String; let pOn: Bool }
    private struct PaidBody: Encodable, Sendable { let pPaid: PaidDraft }
    private struct MenuBody: Encodable, Sendable { let imageBase64: String; let locale: String; let timeZone: String }
    private struct GroceryLineBody: Encodable, Sendable { let patientId: String; let planId: String; let periodStart: String; let customLabel: String; let customQtyText: String? }
    private struct GroceryLineRow: Decodable, Sendable { let id: String }
    private struct Refusal: Decodable, Sendable { let error: String? }
    private struct Done: Decodable, Sendable { let ok: Bool? }

    func foodLife() async throws -> FoodLifeRead { try await rest.rpc("member_food_life", body: EmptyBody()) }
    func saveFoodLife(_ life: FoodLife) async throws -> FoodLifeRead { try await rest.rpc("member_food_life_save", body: LifeBody(pLife: life)) }

    func foodDays(from: String?, count: Int, preview: FoodLife?) async throws -> FoodDays {
        try await functions.invoke("food-day", body: DaysBody(from: from, days: count, preview: preview, timeZone: TimeZone.current.identifier))
    }

    func setDayChange(_ change: DayChange?, day: String) async throws {
        let _: Done = try await rest.rpc("member_day_change", body: ChangeBody(pDay: day, pChange: change))
    }

    func foodLifeTalk(text: String, life: FoodLife, asked: [String], locale: String) async throws -> FoodLifeTalk {
        try await askAI("food-life-extract", body: TalkBody(text: text, life: life, asked: asked, locale: locale))
    }

    func scanMenu(imageBase64: String, locale: String, timeZone: String) async throws -> MenuScan {
        try await askAI("menu-scan", body: MenuBody(imageBase64: imageBase64, locale: locale, timeZone: timeZone))
    }

    /// The two AI helpers refuse in the same words as the coach: consent, "AI off", the day's limit.
    private func askAI<Body: Encodable & Sendable, Result: Decodable & Sendable>(_ name: String, body: Body) async throws -> Result {
        let reply = try await functions.invokeAccepting([403, 422, 429], name, body: body)
        if reply.status == 429 { throw FoodLifeError.dailyLimit }
        if reply.status == 422 { throw FoodLifeError.unreadable }
        if reply.status == 403 {
            switch (try? JSON.decode(Refusal.self, from: reply.body))?.error {
            case "consent_required": throw FoodLifeError.consentRequired
            case "ai_off": throw FoodLifeError.aiOff
            default: throw AppError.fromStatus(403, body: reply.body)
            }
        }
        return try JSON.decode(Result.self, from: reply.body)
    }

    func pantry() async throws -> Pantry { try await rest.rpc("member_pantry", body: EmptyBody()) }
    func addToPantry(_ drafts: [PantryDraft]) async throws -> Pantry { try await rest.rpc("member_pantry_put", body: PutBody(pItems: drafts)) }

    func updatePantryItem(id: String, grams: Double?, portions: Double?, place: PantryItem.Place?, finished: Bool) async throws -> Pantry {
        try await rest.rpc("member_pantry_update", body: ItemBody(pId: id, pGrams: grams, pPortions: portions, pPlace: place?.rawValue, pFinished: finished))
    }

    func stockPantry(planId: String?, periodStart: String?) async throws -> Pantry {
        try await rest.rpc("member_pantry_stock", body: StockBody(pPlan: planId, pPeriodStart: periodStart))
    }

    func cooked(recipeId: String, portions: Double, kept: Double, place: PantryItem.Place) async throws -> Pantry {
        try await rest.rpc("member_pantry_cooked", body: CookedBody(pRecipe: recipeId, pPortions: portions, pKept: kept, pPlace: place.rawValue))
    }

    func homeGroceries() async throws -> GroceryList {
        let wire: MealPlanWire.Grocery = try await rest.rpc("member_home_groceries", body: EmptyBody())
        return wire.model
    }

    func addGroceryItem(patientId: String, planId: String, periodStart: String, label: String, qty: String?) async throws -> String {
        let row: GroceryLineRow = try await rest.insert("member_grocery_state", body: GroceryLineBody(
            patientId: patientId, planId: planId, periodStart: periodStart, customLabel: String(label.prefix(80)), customQtyText: qty.map { String($0.prefix(40)) }))
        return row.id
    }

    func removeGroceryItem(id: String) async throws {
        // Only a line of the member's own: a row of the plan's food keeps its ticks.
        try await rest.delete("member_grocery_state", query: [PG.eq("id", id), URLQueryItem(name: "custom_label", value: "not.is.null")])
    }

    func recipes(_ query: RecipeQuery) async throws -> [RecipeSuggestion] {
        try await rest.rpc("member_recipes", body: RecipesBody(
            pQuery: query.text, pMeal: query.meal, pTags: query.tags.isEmpty ? nil : query.tags, pMaxMinutes: query.maxMinutes,
            pNutrient: query.nutrient, pPantryFirst: query.pantryFirst, pLimit: query.limit))
    }

    func setRecipeFavourite(id: String, on: Bool) async throws {
        let _: Done = try await rest.rpc("member_recipe_favourite", body: FavouriteBody(pRecipe: id, pOn: on))
    }

    func foodBudget() async throws -> FoodBudgetWeek { try await rest.rpc("member_food_budget", body: EmptyBody()) }
    func addPaid(_ draft: PaidDraft) async throws -> FoodBudgetWeek { try await rest.rpc("member_paid_add", body: PaidBody(pPaid: draft)) }
    func prepPlan() async throws -> PrepPlan { try await rest.rpc("member_prep_plan", body: EmptyBody()) }
}
