import Foundation
import Observation

enum BudgetLogic {
    static let step = 10
    static let range = 40...800

    enum State: Equatable, Sendable {
        /// Nothing planned: nothing to price.
        case noPlan
        /// A plan, but too few prices to say what it costs.
        case noPrices
        /// The member has not said what a week may cost.
        case noBudget
        case fits
        case over(Double)
        /// Nothing cheaper fits; the meals never get smaller to save money.
        case floor
    }

    static func state(_ week: FoodBudgetWeek, weekly: Int?) -> State {
        if week.meals.isEmpty && week.estimateChf == nil { return .noPlan }
        guard let estimate = week.estimateChf else { return .noPrices }
        guard let weekly else { return .noBudget }
        let over = estimate - Double(weekly)
        if over <= 0 { return .fits }
        return week.atFloor ? .floor : .over(over)
    }

    /// Where the stepper starts for a member who never set a budget: near what the plan costs.
    static func start(estimate: Double?) -> Int {
        guard let estimate else { return 150 }
        return clamp(Int((estimate / Double(step)).rounded(.up)) * step)
    }

    static func clamp(_ value: Int) -> Int { min(range.upperBound, max(range.lowerBound, value)) }

    /// "62.50", "62,5", "CHF 62": what was paid; nil when it is no amount.
    static func amount(_ text: String) -> Double? {
        let kept = text.filter { $0.isNumber || $0 == "." || $0 == "," }.replacingOccurrences(of: ",", with: ".")
        guard let value = Double(kept), value > 0, value < 5000 else { return nil }
        return (value * 100).rounded() / 100
    }

    /// The dinners when there are some, else every meal that is planned.
    static func shown(_ meals: [FoodBudgetWeek.Meal]) -> [FoodBudgetWeek.Meal] {
        let dinners = meals.filter { PlanLogic.mealType($0.mealType) == .dinner }
        return dinners.isEmpty ? meals : dinners
    }
}

@MainActor
@Observable
final class LifeBudgetModel {
    private(set) var state: Loadable<FoodBudgetWeek> = .loading
    /// The number on the stepper; nil until the member sets one.
    private(set) var weekly: Int?
    private(set) var household: FoodHousehold?
    private(set) var saving = false
    private(set) var applying: String?
    private(set) var adding = false
    var errorMessage: String?
    var paidText = ""
    var paidLabel = ""
    private var pending: Task<Void, Never>?

    private let life: FoodLifeService
    private let plans: MealPlanService
    private let auth: AuthService

    init(life: FoodLifeService, plans: MealPlanService, auth: AuthService) {
        self.life = life
        self.plans = plans
        self.auth = auth
    }

    var week: FoodBudgetWeek? { state.value }
    var paid: Double? { BudgetLogic.amount(paidText) }

    func load() async {
        if state.value == nil { state = .loading }
        do {
            let read = try await life.loadLife()
            let week = try await life.budget()
            household = read.life.household
            if pending == nil { weekly = read.life.budget?.weeklyChf ?? week.weeklyChf }
            state = .loaded(week)
        } catch {
            guard !Task.isCancelled else { return }
            let app = await handle(error)
            if state.value == nil { state = .failed(app) } else { errorMessage = app.userMessage }
        }
    }

    /// One tap moves the number; the last tap of a run is what is saved.
    func change(by delta: Int) {
        let next: Int = weekly.map { BudgetLogic.clamp($0 + delta) } ?? BudgetLogic.start(estimate: week?.estimateChf)
        guard next != weekly else { return }
        weekly = next
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(900))
            guard !Task.isCancelled else { return }
            // From here on a new tap no longer stops this save: it asks for the next one.
            self?.pending = nil
            await self?.save()
        }
    }

    private func save() async {
        guard !saving else { return }
        saving = true
        defer { saving = false }
        errorMessage = nil
        do {
            var saved: Int?
            while let value = weekly, value != saved {
                // The life as it is now, so a change made on another page is kept.
                var next = try await life.loadLife().life
                next.budget = FoodBudgetGoal(weeklyChf: value)
                try await life.save(next)
                saved = value
            }
            state = .loaded(try await life.budget())
        } catch {
            errorMessage = await handle(error).userMessage
            weekly = life.life.budget?.weeklyChf
        }
    }

    func apply(_ swap: FoodBudgetWeek.Swap) async {
        guard applying == nil else { return }
        applying = swap.id
        defer { applying = nil }
        errorMessage = nil
        do {
            _ = try await plans.swap(slotId: swap.slotId, recipeId: swap.recipeId, date: swap.date)
            state = .loaded(try await life.budget())
        } catch {
            errorMessage = await handle(error).userMessage
        }
    }

    func addPaid() async {
        guard let paid, !adding else { return }
        adding = true
        defer { adding = false }
        errorMessage = nil
        let label = paidLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            state = .loaded(try await life.addPaid(PaidDraft(chf: paid, label: label.isEmpty ? nil : label)))
            paidText = ""
            paidLabel = ""
        } catch {
            errorMessage = await handle(error).userMessage
        }
    }

    private func handle(_ error: any Error) async -> AppError {
        let app = Kitchen.appError(error)
        Log.error(app, in: Log.data, context: "budget")
        if case .unauthorized = app { await auth.handleUnauthorized() }
        return app
    }
}
