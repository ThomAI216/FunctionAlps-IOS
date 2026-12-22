import Foundation
import Observation

/// The member's week and everything their food follows. One shared copy, so a change on the dial shows on the plan, the
/// targets and the groceries. Rules live on the server (`food-day`, the RPCs); this keeps the last answers and the writes.
@MainActor
@Observable
final class FoodLifeService {
    private(set) var read: FoodLifeRead?
    /// The worked-out days by date.
    private(set) var days: [String: FoodDay] = [:]
    private(set) var amountsMove = false
    private(set) var reason: String?
    private(set) var pantry: Pantry?
    /// Bumped by every write that changes the plan's surroundings: pages reload what they show.
    private(set) var version = 0

    let backend: any FunctionAlpsBackend

    init(backend: any FunctionAlpsBackend) { self.backend = backend }

    var life: FoodLife { read?.life ?? .standard }

    func reset() { read = nil; days = [:]; pantry = nil; amountsMove = false; reason = nil }

    @discardableResult
    func loadLife(refresh: Bool = false) async throws -> FoodLifeRead {
        if let read, !refresh { return read }
        let fresh = try await backend.foodLife()
        read = fresh
        return fresh
    }

    func save(_ life: FoodLife) async throws {
        read = try await backend.saveFoodLife(life)
        days = [:]
        version += 1
    }

    /// Today and the days after it, as the server works them out.
    @discardableResult
    func loadDays(from: String? = nil, count: Int = 7) async throws -> [FoodDay] {
        let answer = try await backend.foodDays(from: from, count: count, preview: nil)
        for day in answer.days { days[day.date] = day }
        amountsMove = answer.amountsMove
        reason = answer.reason
        return answer.days
    }

    /// A life not saved yet: nothing is kept.
    func preview(_ life: FoodLife, from: String? = nil, count: Int = 1) async throws -> FoodDays {
        try await backend.foodDays(from: from, count: count, preview: life)
    }

    func setChange(_ change: DayChange?, day: String) async throws {
        try await backend.setDayChange(change, day: day)
        days[day] = nil
        version += 1
    }

    func talk(_ text: String, life: FoodLife, asked: [String]) async throws -> FoodLifeTalk {
        try await backend.foodLifeTalk(text: text, life: life, asked: asked, locale: ConsentLogic.locale())
    }

    // MARK: Pantry

    @discardableResult
    func loadPantry() async throws -> Pantry { try await keep(backend.pantry()) }
    func add(_ drafts: [PantryDraft]) async throws { try await keep(backend.addToPantry(drafts)); version += 1 }
    func update(_ id: String, grams: Double? = nil, portions: Double? = nil, place: PantryItem.Place? = nil, finished: Bool = false) async throws {
        try await keep(backend.updatePantryItem(id: id, grams: grams, portions: portions, place: place, finished: finished)); version += 1
    }
    func stock(planId: String, periodStart: String) async throws { try await keep(backend.stockPantry(planId: planId, periodStart: periodStart)); version += 1 }
    func cooked(recipeId: String, portions: Double, kept: Double, place: PantryItem.Place) async throws {
        try await keep(backend.cooked(recipeId: recipeId, portions: portions, kept: kept, place: place)); version += 1
    }

    @discardableResult
    private func keep(_ fresh: Pantry) -> Pantry { pantry = fresh; return fresh }

    // MARK: Recipes, money, the cooking hour, menus

    func recipes(_ query: RecipeQuery) async throws -> [RecipeSuggestion] { try await backend.recipes(query) }
    func setFavourite(_ id: String, on: Bool) async throws { try await backend.setRecipeFavourite(id: id, on: on) }
    func budget() async throws -> FoodBudgetWeek { try await backend.foodBudget() }
    func addPaid(_ draft: PaidDraft) async throws -> FoodBudgetWeek { try await backend.addPaid(draft) }
    func prep() async throws -> PrepPlan { try await backend.prepPlan() }
    func scanMenu(_ jpeg: Data) async throws -> MenuScan {
        try await backend.scanMenu(imageBase64: jpeg.base64EncodedString(), locale: ConsentLogic.locale(), timeZone: TimeZone.current.identifier)
    }
}
