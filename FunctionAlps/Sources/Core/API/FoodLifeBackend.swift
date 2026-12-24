import Foundation

/// "Food that fits your life": the member's week, their pantry, recipes, food money. A part of `FunctionAlpsBackend`
/// kept in its own file. Defaults: absent from a backend that does not model it.
protocol FoodLifeBackend: Sendable {
    /// `member_food_life()`
    func foodLife() async throws -> FoodLifeRead
    /// `member_food_life_save(p_life)`: the whole life; the server validates it and answers what it stored.
    func saveFoodLife(_ life: FoodLife) async throws -> FoodLifeRead
    /// `food-day`: the days worked out by the server. `preview` = a life not saved yet (the dial, a question's answer).
    func foodDays(from: String?, count: Int, preview: FoodLife?) async throws -> FoodDays
    /// `member_day_change(p_day, p_change)`; nil puts the usual day back.
    func setDayChange(_ change: DayChange?, day: String) async throws
    /// `food-life-extract`: words → the life they describe. `asked`: the questions already asked, never repeated.
    func foodLifeTalk(text: String, life: FoodLife, asked: [String], locale: String) async throws -> FoodLifeTalk

    /// `member_pantry()`: first takes off what was eaten since the last read.
    func pantry() async throws -> Pantry
    func addToPantry(_ drafts: [PantryDraft]) async throws -> Pantry
    /// Nil keeps a value; `finished` takes the item away.
    func updatePantryItem(id: String, grams: Double?, portions: Double?, place: PantryItem.Place?, finished: Bool) async throws -> Pantry
    /// The ticked lines of this grocery week go into the pantry, each once. Both nil = the list of a member without a plan.
    func stockPantry(planId: String?, periodStart: String?) async throws -> Pantry
    /// Cooked `portions`, of which `kept` go to the fridge or freezer: takes the ingredients off, adds the dish.
    func cooked(recipeId: String, portions: Double, kept: Double, place: PantryItem.Place) async throws -> Pantry
    /// The plan week's list for this household, less what is at home. Same shape as `groceryList()`.
    func homeGroceries() async throws -> GroceryList
    /// One line of the member's own on this plan week's list (`member_grocery_state`, as the web's "+ Add an item"). Answers its id.
    func addGroceryItem(patientId: String, planId: String, periodStart: String, label: String, qty: String?) async throws -> String
    /// Takes one of the member's own lines off again; never a line of the plan.
    func removeGroceryItem(id: String) async throws

    func recipes(_ query: RecipeQuery) async throws -> [RecipeSuggestion]
    func setRecipeFavourite(id: String, on: Bool) async throws
    func foodBudget() async throws -> FoodBudgetWeek
    func addPaid(_ draft: PaidDraft) async throws -> FoodBudgetWeek
    func prepPlan() async throws -> PrepPlan
    /// `menu-scan`: base64 JPEG. The photo is read once and never stored.
    func scanMenu(imageBase64: String, locale: String, timeZone: String) async throws -> MenuScan
}

/// The refusals the two AI helpers name.
enum FoodLifeError: Error, Equatable, Sendable {
    case consentRequired, aiOff, dailyLimit, unreadable
}

extension FoodLifeBackend {
    private func absent() -> AppError { .unknown(detail: "food life not supported") }
    func foodLife() async throws -> FoodLifeRead { FoodLifeRead(life: .standard, saved: false, fromAnswers: []) }
    func saveFoodLife(_ life: FoodLife) async throws -> FoodLifeRead { throw absent() }
    func foodDays(from: String?, count: Int, preview: FoodLife?) async throws -> FoodDays { throw absent() }
    func setDayChange(_ change: DayChange?, day: String) async throws { throw absent() }
    func foodLifeTalk(text: String, life: FoodLife, asked: [String], locale: String) async throws -> FoodLifeTalk { throw absent() }
    func pantry() async throws -> Pantry { .empty }
    func addToPantry(_ drafts: [PantryDraft]) async throws -> Pantry { throw absent() }
    func updatePantryItem(id: String, grams: Double?, portions: Double?, place: PantryItem.Place?, finished: Bool) async throws -> Pantry { throw absent() }
    func stockPantry(planId: String?, periodStart: String?) async throws -> Pantry { throw absent() }
    func cooked(recipeId: String, portions: Double, kept: Double, place: PantryItem.Place) async throws -> Pantry { throw absent() }
    func homeGroceries() async throws -> GroceryList { .empty }
    func addGroceryItem(patientId: String, planId: String, periodStart: String, label: String, qty: String?) async throws -> String { throw absent() }
    func removeGroceryItem(id: String) async throws { throw absent() }
    func recipes(_ query: RecipeQuery) async throws -> [RecipeSuggestion] { [] }
    func setRecipeFavourite(id: String, on: Bool) async throws { throw absent() }
    func foodBudget() async throws -> FoodBudgetWeek { throw absent() }
    func addPaid(_ draft: PaidDraft) async throws -> FoodBudgetWeek { throw absent() }
    func prepPlan() async throws -> PrepPlan { PrepPlan(day: nil, minutes: nil, dishes: []) }
    func scanMenu(imageBase64: String, locale: String, timeZone: String) async throws -> MenuScan { throw absent() }
}
