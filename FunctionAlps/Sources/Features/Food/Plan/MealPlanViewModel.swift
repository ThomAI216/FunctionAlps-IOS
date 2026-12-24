import Foundation
import Observation

/// Today · Plan · Groceries: the switch under the top of the Food tab.
enum FoodSection: String, CaseIterable, Identifiable, Sendable {
    case logging, plan, groceries
    var id: String { rawValue }

    var title: String {
        switch self {
        case .logging: String(localized: "micros.today", defaultValue: "Today")
        case .plan: String(localized: "food.section.plan", defaultValue: "Plan")
        case .groceries: String(localized: "food.section.groceries", defaultValue: "Groceries")
        }
    }
}

/// A swap sheet to show, and from which surface it was opened (the list and the recipe card each present their own).
struct SwapRequest: Identifiable, Equatable {
    enum Origin: String { case list, card }
    let meal: PlannedMeal
    let date: String
    let origin: Origin
    var id: String { "\(origin.rawValue)-\(meal.slotId)-\(date)" }
}

/// The recipe card to show: a planned meal on a day. Looked up live, so a swap or a log refreshes the card.
struct OpenMeal: Identifiable, Equatable {
    let slotId: String
    let date: String
    var id: String { "\(slotId)-\(date)" }
}

/// The Plan and Groceries views and the "From your plan" strip share this one read of the plan; Home has its own (`HomePlanModel`).
@MainActor
@Observable
final class MealPlanViewModel {
    var plan: Loadable<MealPlanRange> = .loading
    var selectedDate: String?
    var groceries: Loadable<GroceryList> = .loading
    var errorMessage: String?
    var swapRequest: SwapRequest?
    var openMeal: OpenMeal?
    var showShareSheet = false
    private(set) var busySlots: Set<String> = []
    /// Per-serving values by recipe id, for the day's sum (the plan itself carries only kcal).
    private(set) var nutrition: [String: RecipeNutrition] = [:]

    /// The ticked groceries were just put in the kitchen.
    private(set) var putAway = false
    private(set) var puttingAway = false
    /// The added recipe on its way out of the list.
    private(set) var takingOut: String?
    /// Portions cooked for a shared meal, as the stepper shows them before they are saved.
    private(set) var portionsDraft: Double?
    @ObservationIgnored private var portionsSave: Task<Void, Never>?

    /// A meal log was written (id, recipe title, kcal when the plan shows calories): the Food screen shows its toast.
    @ObservationIgnored var onLogged: (@MainActor (String, String, Double?) -> Void)?
    /// The member's meal logs changed under the plan (an undo): the Food screen reloads them.
    @ObservationIgnored var onMealsChanged: (@MainActor () -> Void)?

    private let service: MealPlanService
    private let meals: MealService
    private let members: MemberService
    private let auth: AuthService
    private let life: FoodLifeService

    init(service: MealPlanService, life: FoodLifeService, meals: MealService, members: MemberService, auth: AuthService) {
        self.service = service
        self.life = life
        self.meals = meals
        self.members = members
        self.auth = auth
    }

    // MARK: Derived

    var range: MealPlanRange? { plan.value }

    var selectedDay: PlanDay? {
        guard let range else { return nil }
        return range.days.first { $0.date == selectedDate }
    }

    var todayDay: PlanDay? { range.flatMap { PlanLogic.todayDay(in: $0) } }

    /// "From your plan": today's next uneaten meal that still fits the member.
    var nextMeal: (meal: PlannedMeal, date: String)? {
        guard let day = todayDay, let meal = PlanLogic.nextMeal(in: day) else { return nil }
        return (meal, day.date)
    }

    func isToday(_ day: PlanDay) -> Bool { day.date == range?.from }

    /// Today leads with the first meal still to eat; another day with its first meal.
    func leadMeal(of day: PlanDay) -> PlannedMeal? {
        (isToday(day) ? PlanLogic.nextMeal(in: day) : nil) ?? day.meals.first
    }

    // The member's own day around the meals, when it has been read: the plan never waits for it.
    func foodDay(_ date: String) -> FoodDay? { life.days[date] }
    func trains(on date: String) -> Bool { life.days[date]?.training.isEmpty == false }
    func moments(of day: PlanDay) -> [String: FoodDayMeal] { PlanRhythm.moments(day.meals, in: life.days[day.date]) }
    func sum(of day: PlanDay) -> PlanRhythm.Sum {
        PlanRhythm.sum(day.meals, nutrition: nutrition, showCalories: summary(for: day)?.showCalories ?? false)
    }

    func summary(for day: PlanDay?) -> PlanSummary? {
        guard let range, let day else { return nil }
        return range.plan(for: day)
    }

    func meal(slotId: String, date: String) -> PlannedMeal? {
        range?.days.first { $0.date == date }?.meals.first { $0.slotId == slotId }
    }

    func canSwap(on day: PlanDay?) -> Bool { summary(for: day)?.allowSwaps ?? false }

    func isBusy(_ slotId: String) -> Bool { busySlots.contains(slotId) }

    // MARK: Plan

    func load(refresh: Bool = false) async {
        if !refresh, plan.value == nil { plan = .loading }
        do {
            let range = try await service.plan()
            if range.isEmpty {
                plan = .empty
                selectedDate = nil
            } else {
                plan = .loaded(range)
                selectedDate = PlanLogic.selectedDate(days: range.days, today: range.from, preferred: selectedDate)
            }
        } catch {
            await handle(error, context: "plan.load", keepScreen: plan.value != nil)
        }
    }

    /// The member's week around the plan. A bonus: without it the meals stand in their order, without times.
    func loadLife() async {
        _ = try? await life.loadLife()
        _ = try? await life.loadDays(from: range?.from, count: 7)
    }

    /// The member's life, kitchen or budget was written, here or on another page: what hangs on it is read again.
    func lifeChanged() async {
        await loadLife()
        if groceries.value != nil { await loadGroceries(refresh: true) }
    }

    /// For the day's sum: a failed read just leaves the sum out.
    func loadNutrition(of day: PlanDay) async {
        for id in Set(day.meals.map(\.recipe.id)) {
            guard !Task.isCancelled else { return }
            await loadNutrition(recipe: id)
        }
    }

    func loadNutrition(recipe id: String) async {
        guard nutrition[id] == nil else { return }
        if let card = try? await service.recipe(id: id), let values = card.nutrition { nutrition[id] = values }
    }

    /// "I ate this": the server writes the meal log; the toast offers Undo (which deletes it through the existing path).
    func ateThis(_ meal: PlannedMeal, on date: String) {
        guard !busySlots.contains(meal.slotId), !meal.isLogged else { return }
        busySlots.insert(meal.slotId)
        let showCalories = summary(for: range?.days.first { $0.date == date })?.showCalories ?? false
        Task {
            defer { busySlots.remove(meal.slotId) }
            do {
                let result = try await service.logPlanned(slotId: meal.slotId, date: date)
                if result.created {
                    let kcal = showCalories ? meal.recipe.kcalPerServing.map { $0 * (meal.portions ?? 1) } : nil
                    onLogged?(result.mealLogId, meal.recipe.title, kcal)
                }
                await load(refresh: true)
            } catch {
                await handle(error, context: "plan.ateThis", keepScreen: true)
            }
        }
    }

    /// Takes a logged planned meal back: the log is deleted through the same path as the toast's Undo.
    func undoLogged(_ meal: PlannedMeal) {
        guard let id = meal.loggedMealId, !busySlots.contains(meal.slotId) else { return }
        busySlots.insert(meal.slotId)
        Task {
            defer { busySlots.remove(meal.slotId) }
            await meals.deleteRelogged(id: id)
            await load(refresh: true)
            onMealsChanged?()
        }
    }

    func askSwap(_ meal: PlannedMeal, on date: String, from origin: SwapRequest.Origin) {
        swapRequest = SwapRequest(meal: meal, date: date, origin: origin)
    }

    // MARK: Groceries

    func loadGroceries(refresh: Bool = false) async {
        if !refresh, groceries.value == nil { groceries = .loading }
        do {
            let list = try await service.groceries()
            groceries = list.isEmpty ? .empty : .loaded(list)
        } catch {
            await handle(error, context: "groceries.load", keepScreen: groceries.value != nil, grocery: true)
        }
    }

    /// Ticks a line at once and saves it; a failed save puts the tick back and says so.
    func toggle(_ target: GroceryTarget, checked: Bool) {
        guard let before = groceries.value else { return }
        groceries = .loaded(GroceryLogic.setting(target, checked: checked, in: before))
        putAway = false
        Task {
            do {
                let member = try await members.currentMember()
                try await service.setChecked(patientId: member.patientId, list: before, target: target, checked: checked)
            } catch {
                groceries = .loaded(before)
                await handle(error, context: "groceries.tick", keepScreen: true)
            }
        }
    }

    /// Something ticked that the kitchen can take in. A line without a food of the catalogue stays a tick.
    func canPutAway(_ list: GroceryList) -> Bool {
        let foods = list.aisles.contains { $0.items.contains { $0.checked && !$0.have } }
        return foods || list.custom.contains(where: \.checked)
    }

    /// Takes an added recipe out of the list; the list is read again when the kitchen says it changed.
    func takeOut(_ extra: GroceryExtra) async {
        guard takingOut == nil else { return }
        takingOut = extra.id
        defer { takingOut = nil }
        do { _ = try await life.setBasket(extra.recipeId, portions: 0) } catch {
            await handle(error, context: "groceries.takeOut", keepScreen: true)
        }
    }

    /// Everything ticked goes into the kitchen; the server counts each line once.
    func putAllAway() async {
        guard let list = groceries.value, !puttingAway else { return }
        puttingAway = true
        defer { puttingAway = false }
        do {
            try await life.stock(planId: list.planId, periodStart: list.periodStart)
            putAway = true
        } catch {
            await handle(error, context: "groceries.putAway", keepScreen: true)
        }
    }

    // MARK: Who the member cooks for

    static let portionsRange = 0.5...12.0

    /// Nil until the member's life has been read: the stepper then stays away.
    var portions: Double? {
        guard life.read != nil else { return nil }
        return portionsDraft ?? life.life.household?.portions ?? range?.plans.first?.people ?? 1
    }

    /// One tap moves the number; the last tap of a run is saved.
    func changePortions(by delta: Double) {
        guard let portions else { return }
        portionsDraft = min(Self.portionsRange.upperBound, max(Self.portionsRange.lowerBound, portions + delta))
        portionsSave?.cancel()
        portionsSave = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(900))
            guard !Task.isCancelled else { return }
            self?.portionsSave = nil
            await self?.savePortions()
        }
    }

    private func savePortions() async {
        guard let value = portionsDraft else { return }
        do {
            var next = try await life.loadLife().life
            var household = next.household ?? .usual(adults: max(1, Int(value)), children: 0)
            household.portions = value
            next.household = household
            // The Food screen follows the write: it reads the days and the list again.
            try await life.save(next)
        } catch {
            await handle(error, context: "groceries.portions", keepScreen: true)
        }
        // Another tap may have come while this one was saved.
        if portionsSave == nil { portionsDraft = nil }
    }

    // MARK: Errors

    private func handle(_ error: any Error, context: StaticString, keepScreen: Bool, grocery: Bool = false) async {
        if let app = error as? AppError {
            Log.error(app, in: Log.data, context: context)
            if case .unauthorized = app { await auth.handleUnauthorized(); return }
            if keepScreen { errorMessage = app.userMessage } else if grocery { groceries = .failed(app) } else { plan = .failed(app) }
        } else {
            Log.data.error("\(context, privacy: .public): \(String(describing: error), privacy: .public)")
            let app = AppError.unknown(detail: String(describing: error))
            if keepScreen { errorMessage = app.userMessage } else if grocery { groceries = .failed(app) } else { plan = .failed(app) }
        }
    }
}
