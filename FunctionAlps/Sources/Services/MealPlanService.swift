import Foundation

/// The clinician's meal plan for the member: read the days, "I ate this", swap, the recipe card, the grocery list.
/// Every rule that matters (what fits the member, what a swap does, how much to buy) is the server's; this is the seam.
struct MealPlanService: Sendable {
    private let backend: any FunctionAlpsBackend
    private let freshness: DataFreshness?

    init(backend: any FunctionAlpsBackend, freshness: DataFreshness? = nil) {
        self.backend = backend
        self.freshness = freshness
    }

    /// The plan from the member's today. An empty range = no delivered plan (the screens say so).
    func plan() async throws -> MealPlanRange { try await backend.mealPlan() }

    /// "I ate this": the server writes the meal log. Returns the log's id so the toast can undo it.
    func logPlanned(slotId: String, date: String) async throws -> PlannedMealLog {
        let result = try await backend.logPlannedMeal(slotId: slotId, planDate: date)
        if result.created { freshness?.homeChanged() }
        return result
    }

    func candidates(slotId: String, date: String, anyMeal: Bool) async throws -> [SwapCandidate] {
        try await backend.swapCandidates(slotId: slotId, planDate: date, anyMeal: anyMeal)
    }

    func swap(slotId: String, recipeId: String, date: String) async throws -> SwapOutcome {
        try await backend.swapPlannedMeal(slotId: slotId, recipeId: recipeId, planDate: date)
    }

    func recipe(id: String) async throws -> RecipeCard? { try await backend.recipeCard(id: id) }

    /// The week's list for this household, with what is at home marked. When that one can't be read, the plan's own list:
    /// the member still has something to shop with.
    func groceries() async throws -> GroceryList {
        do {
            return try await backend.homeGroceries()
        } catch AppError.unauthorized {
            throw AppError.unauthorized
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            return try await backend.groceryList()
        }
    }

    func setChecked(patientId: String, list: GroceryList, target: GroceryTarget, checked: Bool) async throws {
        try await backend.setGroceryChecked(patientId: patientId, list: list, target: target, checked: checked)
    }

    /// Puts a line of the member's own on this week's list. The list belongs to a plan week: without a plan there is none (`notFound`).
    func addItem(patientId: String, to list: GroceryList, label: String, qty: String?) async throws -> String {
        guard let planId = list.planId, let start = list.periodStart else { throw AppError.notFound }
        return try await backend.addGroceryItem(patientId: patientId, planId: planId, periodStart: start, label: label, qty: qty)
    }

    func removeItem(id: String) async throws { try await backend.removeGroceryItem(id: id) }
}
