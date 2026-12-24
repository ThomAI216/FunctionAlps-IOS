import Foundation
import Observation

/// One recipe of the book, outside the plan. The card is the page; what is at home, today's plan and the heart arrive
/// after it and never hold it back.
@MainActor
@Observable
final class RecipePageModel {
    private(set) var state: Loadable<RecipeCard> = .loading
    /// The same recipe as the book lists it: photo, price, what is at home, kcal when the plan shows calories.
    private(set) var listed: RecipeSuggestion?
    /// The plan's picture of this dish, when the book did not list it.
    private(set) var plannedImage: String?
    /// This recipe on today's plan, still to eat.
    private(set) var planned: OpenMeal?
    private(set) var favourite = false
    private(set) var household: Double?
    private(set) var logging = false
    private(set) var logged = false
    private(set) var saving = false
    /// This recipe on this week's groceries; nil = not known, and the basket stays away.
    private(set) var basket: RecipeBasket?
    private(set) var basketBusy = false
    /// Added on this visit: taking it out is then an undo.
    private(set) var basketFresh = false
    private(set) var isOwn = false
    private(set) var deleting = false
    /// "2 portions are in the fridge."
    private(set) var cookedLine: String?
    var servings = 1
    var part: RecipeMethodPart = .preparation
    var errorMessage: String?

    let recipeId: String
    private let recipes: MealPlanService
    private let life: FoodLifeService
    private let auth: AuthService

    init(recipeId: String, recipes: MealPlanService, life: FoodLifeService, auth: AuthService) {
        self.recipeId = recipeId
        self.recipes = recipes
        self.life = life
        self.auth = auth
    }

    func load() async {
        if state.value == nil { state = .loading }
        do {
            // A failed read of the household only means the recipe opens on its own portions.
            household = (try? await life.loadLife())?.life.household?.portions
            guard let card = try await recipes.recipe(id: recipeId) else { state = .empty; return }
            servings = RecipesLogic.servings(household: household, recipe: card)
            part = RecipeMethodPart.first(of: card)
            state = .loaded(card)
            await loadAround(card)
        } catch {
            guard !Task.isCancelled else { return }
            let app = Kitchen.appError(error)
            Log.error(app, in: Log.data, context: "recipe.page")
            if case .unauthorized = app { await auth.handleUnauthorized() }
            state = .failed(app)
        }
    }

    private func loadAround(_ card: RecipeCard) async {
        let life = life, recipes = recipes, title = card.title, recipeId = recipeId
        async let book = try? await life.recipes(RecipeQuery(text: title, limit: 10))
        async let plan = try? await recipes.plan()
        async let list = try? await life.basket(recipeId)
        async let own = try? await life.loadOwnRecipes()
        let suggestions: [RecipeSuggestion] = await book ?? []
        if let found = suggestions.first(where: { $0.id == recipeId }) {
            listed = found
            favourite = found.favourite
        }
        basket = await list
        let mine: [OwnRecipe] = await own ?? []
        isOwn = mine.contains { $0.id == recipeId }
        let range: MealPlanRange? = await plan
        plannedImage = range?.days.lazy.flatMap(\.meals).first { $0.recipe.id == recipeId }?.recipe.imagePath
        guard let range, let day = PlanLogic.todayDay(in: range) else { return }
        if let meal = day.meals.first(where: { $0.recipe.id == recipeId && !$0.isLogged && !$0.excluded }) {
            planned = OpenMeal(slotId: meal.slotId, date: day.date)
        }
    }

    func toggleFavourite() {
        let on = !favourite
        favourite = on
        Task {
            do { try await life.setFavourite(recipeId, on: on) } catch {
                favourite = !on
                errorMessage = Kitchen.message(error)
            }
        }
    }

    // MARK: This week's groceries

    func addToGroceries() async { await setBasket(servings, fresh: basket?.inList != true) }
    func takeOutOfGroceries() async { await setBasket(0, fresh: false) }

    private func setBasket(_ portions: Int, fresh: Bool) async {
        guard !basketBusy else { return }
        basketBusy = true
        defer { basketBusy = false }
        errorMessage = nil
        do {
            basket = try await life.setBasket(recipeId, portions: portions)
            basketFresh = fresh && portions > 0
        } catch {
            errorMessage = Kitchen.message(error)
        }
    }

    /// The member's own recipe goes away; true when it did.
    func deleteOwn() async -> Bool {
        guard isOwn, !deleting else { return false }
        deleting = true
        defer { deleting = false }
        do {
            try await life.deleteOwnRecipe(recipeId)
            return true
        } catch {
            errorMessage = Kitchen.message(error)
            return false
        }
    }

    /// The planned meal of today is logged as the plan does it.
    func logPlanned() async {
        guard let planned, !logging else { return }
        logging = true
        defer { logging = false }
        do {
            _ = try await recipes.logPlanned(slotId: planned.slotId, date: planned.date)
            self.planned = nil
            logged = true
        } catch {
            errorMessage = Kitchen.message(error)
        }
    }

    /// True when it was saved.
    func cooked(portions: Int, kept: Int, place: PantryItem.Place) async -> Bool {
        guard !saving else { return false }
        saving = true
        defer { saving = false }
        errorMessage = nil
        do {
            try await life.cooked(recipeId: recipeId, portions: Double(portions), kept: Double(kept), place: place)
            cookedLine = Self.line(kept: kept, place: place)
            return true
        } catch {
            errorMessage = Kitchen.message(error)
            return false
        }
    }

    private static func line(kept: Int, place: PantryItem.Place) -> String {
        guard kept > 0 else { return String(localized: "cooked.done", defaultValue: "Enjoy. What you used is taken off your kitchen.") }
        let amount = Kitchen.portionsText(Double(kept))
        return place == .freezer
            ? String(localized: "cooked.done.freezer", defaultValue: "\(amount) in the freezer.")
            : String(localized: "cooked.done.fridge", defaultValue: "\(amount) in the fridge.")
    }
}
