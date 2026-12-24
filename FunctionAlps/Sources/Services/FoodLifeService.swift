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

    /// The member's own recipes, newest first; nil until read.
    private(set) var ownRecipes: [OwnRecipe]?
    /// The words of the choice before a kitchen photo, and the member's answer. The yes is kept by the server, never by the phone.
    private(set) var photoConsent: KitchenPhotoConsent?
    var photoAgreed: Bool { photoConsent?.accepted == true }

    /// The server reads kitchen photos and has a text to agree to; kept for the session, nil until it answered. Only a yes shows a photo button.
    private(set) var photosOn: Bool?
    private typealias PhotoWord = (on: Bool, consent: KitchenPhotoConsent?)
    @ObservationIgnored private var askingPhotos: Task<PhotoWord?, Never>?

    let backend: any FunctionAlpsBackend
    @ObservationIgnored private let members: MemberService?
    @ObservationIgnored private let defaults: UserDefaults
    private static let shortNightKey = "fa.foodLife.shortNightAnswered"

    init(backend: any FunctionAlpsBackend, members: MemberService? = nil, defaults: UserDefaults = .standard) {
        self.backend = backend
        self.members = members
        self.defaults = defaults
        shortNightAnswered = defaults.string(forKey: Self.shortNightKey)
    }

    var life: FoodLife { read?.life ?? .standard }

    func reset() {
        read = nil; days = [:]; pantry = nil; amountsMove = false; reason = nil
        shortNightAnswered = nil
        defaults.removeObject(forKey: Self.shortNightKey)
        photoConsent = nil
        askingPhotos?.cancel()
        askingPhotos = nil; photosOn = nil
        ownRecipes = nil
    }

    @discardableResult
    func loadLife(refresh: Bool = false) async throws -> FoodLifeRead {
        if let read, !refresh { return read }
        let fresh = try await backend.foodLife()
        read = fresh
        return fresh
    }

    /// Stores the week. When its usual day has another number of meals or snacks, or the page settles them, the two numbers of
    /// My targets follow.
    func save(_ life: FoodLife, settlesCounts: Bool = false) async throws {
        let before = read.map { MealCounts.usual($0.life) }
        let answer = try await backend.saveFoodLife(life)
        read = answer
        days = [:]
        let after = MealCounts.usual(answer.life)
        if settlesCounts || (before != nil && before != after) { await keepCounts(after) }
        version += 1
    }

    // MARK: Meals and snacks a day, one number for the week and for My targets

    /// What My targets says, for this week. Nil when it says nothing or could not be read.
    func targetCounts(for life: FoodLife) async -> MealCounts? {
        guard let profile = try? await members?.currentMember().profile, profile.mealsPerDay != nil || profile.snacksPerDay != nil else { return nil }
        return MealCounts.wanted(meals: profile.mealsPerDay, snacks: profile.snacksPerDay, in: life)
    }

    /// My targets was validated: the days of the saved week get as many meals and snacks. A week nobody saved yet stays
    /// unsaved, the rhythm starts from these numbers when it opens.
    func followTargets(meals: Int?, snacks: Int?) async {
        guard meals != nil || snacks != nil, let read = try? await loadLife(refresh: true), read.saved else { return }
        let next = MealCounts.wanted(meals: meals, snacks: snacks, in: read.life).applied(to: read.life)
        guard next != read.life else { return }
        do { try await save(next) } catch { Log.data.error("foodLife.followTargets: the week was not saved") }
    }

    /// The week is stored already: a miss here is logged, and the next save of the rhythm writes them again.
    private func keepCounts(_ counts: MealCounts) async {
        guard let members, let member = try? await members.currentMember(), let profile = member.profile,
              profile.mealsPerDay != counts.meals || profile.snacksPerDay != counts.snacks else { return }
        do {
            try await backend.saveMealCounts(patientId: member.patientId, meals: counts.meals, snacks: counts.snacks)
            await members.invalidate()
        } catch {
            Log.data.error("foodLife.keepCounts: the numbers of My targets were not saved")
        }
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
    func stock(planId: String?, periodStart: String?) async throws { try await keep(backend.stockPantry(planId: planId, periodStart: periodStart)); version += 1 }
    func cooked(recipeId: String, portions: Double, kept: Double, place: PantryItem.Place) async throws {
        try await keep(backend.cooked(recipeId: recipeId, portions: portions, kept: kept, place: place)); version += 1
    }

    @discardableResult
    private func keep(_ fresh: Pantry) -> Pantry { pantry = fresh; return fresh }

    // MARK: Recipes, money, the cooking hour, menus

    func recipes(_ query: RecipeQuery) async throws -> [RecipeSuggestion] { try await backend.recipes(query).filter { !OrbiOwnList.isList($0.title) } }
    func setFavourite(_ id: String, on: Bool) async throws { try await backend.setRecipeFavourite(id: id, on: on) }
    func budget() async throws -> FoodBudgetWeek { try await backend.foodBudget() }
    func addPaid(_ draft: PaidDraft) async throws -> FoodBudgetWeek { try await backend.addPaid(draft) }
    func prep() async throws -> PrepPlan { try await backend.prepPlan() }
    func scanMenu(_ jpeg: Data) async throws -> MenuScan {
        try await backend.scanMenu(imageBase64: jpeg.base64EncodedString(), locale: ConsentLogic.locale(), timeZone: TimeZone.current.identifier)
    }

    // MARK: Kitchen photos, own recipes, a recipe on this week's groceries

    /// Asked once: pages that open together share the question. No answer is not a no, the next page asks again.
    func learnPhotos() async {
        guard photosOn == nil else { return }
        let asking = askingPhotos ?? Task { [backend] in
            // Not `try?`: it would fold "no text published", which is an answer, into "no answer".
            do {
                guard try await backend.kitchenPhotosOn() else { return (false, nil) }
                return (true, try await backend.kitchenPhotoConsent(locale: ConsentLogic.locale()))
            } catch { return nil }
        }
        askingPhotos = asking
        let answer = await asking.value
        guard askingPhotos == asking else { return }
        askingPhotos = nil
        guard let answer else { return }
        photoConsent = answer.consent
        photosOn = answer.on && answer.consent != nil
    }

    /// The member's choice, written down by the server and read again: only what it says counts.
    func choosePhotos(_ granted: Bool, channel: String = "app_kitchen") async throws {
        guard let row = photoConsent else { throw KitchenPhotoError.closed }
        let account = AccountService(backend: backend)
        if !granted, row.accepted { try await account.withdraw(key: row.consentKey) } else { try await account.decide(row, granted: granted, channel: channel) }
        try await loadPhotoConsent()
    }

    func loadPhotoConsent() async throws {
        photoConsent = try await backend.kitchenPhotoConsent(locale: ConsentLogic.locale())
    }

    func readFridge(_ jpegs: [Data]) async throws -> FridgeRead {
        guard photoAgreed else { throw KitchenPhotoError.choiceRequired }
        return try await backend.readFridge(imagesBase64: jpegs.map { $0.base64EncodedString() }, locale: ConsentLogic.locale())
    }

    func readRecipe(_ jpegs: [Data]) async throws -> RecipeRead {
        guard photoAgreed else { throw KitchenPhotoError.choiceRequired }
        return try await backend.readRecipePhoto(imagesBase64: jpegs.map { $0.base64EncodedString() }, locale: ConsentLogic.locale())
    }

    @discardableResult
    func loadOwnRecipes() async throws -> [OwnRecipe] {
        // Orbi's small shopping lists are kept the same way and are no recipes.
        let list = try await backend.ownRecipes().filter { !OrbiOwnList.isList($0.title) }
        ownRecipes = list
        return list
    }

    func saveOwnRecipe(_ draft: OwnRecipeDraft) async throws -> String {
        let id = try await backend.saveOwnRecipe(draft)
        // The recipe is stored: a failed read of the list only means it is read again later.
        ownRecipes = nil
        _ = try? await loadOwnRecipes()
        return id
    }

    func deleteOwnRecipe(_ id: String) async throws {
        try await backend.deleteOwnRecipe(id: id)
        ownRecipes?.removeAll { $0.id == id }
        version += 1
    }

    /// One line of a small shopping list of Orbi's; the last one takes the list with it.
    func removeOwnLine(_ id: String, of recipeId: String) async throws {
        if let card = try await backend.recipeCard(id: recipeId), !card.ingredients.contains(where: { $0.id != id }) {
            _ = try await backend.recipeBasket(id: recipeId, portions: 0)
            try await backend.deleteOwnRecipe(id: recipeId)
        } else {
            try await backend.deleteOwnRecipeLine(id: id, recipeId: recipeId)
        }
        version += 1
    }

    func basket(_ recipeId: String) async throws -> RecipeBasket { try await backend.recipeBasket(id: recipeId, portions: nil) }

    /// Puts the recipe on this week's list for so many portions; 0 takes it out.
    func setBasket(_ recipeId: String, portions: Int) async throws -> RecipeBasket {
        let basket = try await backend.recipeBasket(id: recipeId, portions: Double(portions))
        version += 1
        return basket
    }
}
