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

    /// The day the short night question was answered, yes or no: it is asked once a day.
    private(set) var shortNightAnswered: String?

    let backend: any FunctionAlpsBackend
    @ObservationIgnored private let defaults: UserDefaults
    private static let shortNightKey = "fa.foodLife.shortNightAnswered"

    init(backend: any FunctionAlpsBackend, defaults: UserDefaults = .standard) {
        self.backend = backend
        self.defaults = defaults
        shortNightAnswered = defaults.string(forKey: Self.shortNightKey)
    }

    var life: FoodLife { read?.life ?? .standard }

    func reset() {
        read = nil; days = [:]; pantry = nil; amountsMove = false; reason = nil
        shortNightAnswered = nil
        defaults.removeObject(forKey: Self.shortNightKey)
    }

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

    // MARK: Links to the rest of the app

    /// A workout was logged on this date: its food day is read again, and every page that shows it follows `version`.
    func workoutDone(on day: String) async {
        days[day] = nil
        _ = try? await loadDays(from: day, count: 1)
        version += 1
    }

    /// The food day of a date for another page's line. Nil when the meal times are not the member's own, or when a read fails.
    func ownDay(_ date: String) async -> FoodDay? {
        guard let read = try? await loadLife(), read.tellsMeals else { return nil }
        if let day = days[date] { return day }
        return try? await loadDays(from: date, count: 1).first
    }

    func answerShortNight(day: String) {
        shortNightAnswered = day
        defaults.set(day, forKey: Self.shortNightKey)
    }

    /// The member's tap on the short night question. The answer counts once it is stored.
    func sleptBadly(day: String) async throws {
        try await setChange(DayChange(kind: .sleptBadly), day: day)
        answerShortNight(day: day)
        _ = try? await loadDays(from: day, count: 1)
    }

    /// Lunch and dinner times for the reminders; nil when the life could not be read (keep what was known).
    func reminderTimes(today: String) async -> MealReminderTimes? {
        guard let read = try? await loadLife() else { return nil }
        if read.tellsMeals, days[today] == nil { _ = try? await loadDays(count: 7) }
        return MealReminderTimes(read: read, days: Array(days.values)) ?? MealReminderTimes()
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
