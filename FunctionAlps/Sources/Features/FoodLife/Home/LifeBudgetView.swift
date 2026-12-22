import SwiftUI

/// The week's food money: the number, what the plan costs about, what was paid, and dinners that cost less. A smaller
/// budget changes the dishes, never the size of the meals.
struct LifeBudgetView: View {
    @Environment(AppDependencies.self) private var dependencies
    @State private var model: LifeBudgetModel?

    var body: some View {
        FuelScene(title: String(localized: "budget.title", defaultValue: "Your food budget"), look: .kcal) {
            if let model, model.week != nil { hero(model) }
        } sheet: {
            if let model { sheet(model) } else { FALoadingState().frame(height: 200) }
        }
        .task {
            if model == nil { model = LifeBudgetModel(life: dependencies.foodLife, plans: dependencies.mealPlan, auth: dependencies.auth) }
            await model?.load()
        }
    }

    // MARK: The number

    @ViewBuilder
    private func hero(_ model: LifeBudgetModel) -> some View {
        HStack(alignment: .center, spacing: 12) {
            FuelNumber(value: model.weekly.map { "\($0)" } ?? "–", unit: String(localized: "budget.unit", defaultValue: "CHF a week"), size: 76)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 10) {
                round("minus", label: String(localized: "budget.less", defaultValue: "Less"), enabled: (model.weekly ?? Int.max) > BudgetLogic.range.lowerBound) { model.change(by: -BudgetLogic.step) }
                round("plus", label: String(localized: "budget.more", defaultValue: "More"), enabled: (model.weekly ?? 0) < BudgetLogic.range.upperBound) { model.change(by: BudgetLogic.step) }
            }
        }
        .padding(.top, 6)
        Text(people(model.household)).font(FATypography.sans(16, relativeTo: .body))
    }

    private func round(_ symbol: String, label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 17, weight: .semibold)).foregroundStyle(Color.white)
                .frame(width: 48, height: 48)
                .background(Color.white.opacity(0.16), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
        .accessibilityLabel(label)
    }

    private func people(_ household: FoodHousehold?) -> String {
        guard let household else { return String(localized: "budget.for.home", defaultValue: "for everything you eat at home") }
        let count = household.adults + household.children
        return count == 1
            ? String(localized: "budget.for.one", defaultValue: "for one person, everything you eat at home")
            : String(localized: "budget.for.many", defaultValue: "for \(count) people, everything you eat at home")
    }

    // MARK: Sheet

    @ViewBuilder
    private func sheet(_ model: LifeBudgetModel) -> some View {
        if let message = model.errorMessage {
            PlanNotice(message: message) { model.errorMessage = nil }
        }
        switch model.state {
        case .loading, .empty:
            FALoadingState().frame(height: 200)
        case .failed(let error):
            KitchenProblem(title: String(localized: "budget.error", defaultValue: "I can't open your budget"), message: error.userMessage) {
                Task { await model.load() }
            }
        case .loaded(let week):
            BudgetVerdict(state: BudgetLogic.state(week, weekly: model.weekly), week: week, weekly: model.weekly, busy: model.saving)
            if !week.swaps.isEmpty { swaps(week.swaps, model: model) }
            if !week.meals.isEmpty { dinners(BudgetLogic.shown(week.meals)) }
            BudgetPaidBlock(model: model, spent: week.spentChf)
            BudgetTips()
            KitchenNote(String(localized: "budget.estimates", defaultValue: "Prices are estimates. They get better when you add what you really paid."))
        }
    }

    private func swaps(_ swaps: [FoodBudgetWeek.Swap], model: LifeBudgetModel) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            FuelHeading(String(localized: "budget.swaps", defaultValue: "Dinners that cost less"))
            ForEach(swaps) { swap in
                BudgetSwapRow(swap: swap, busy: model.applying == swap.id, disabled: model.applying != nil) { Task { await model.apply(swap) } }
                if swap.id != swaps.last?.id { PlanHairline() }
            }
        }
    }

    private func dinners(_ meals: [FoodBudgetWeek.Meal]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            FuelHeading(String(localized: "budget.week", defaultValue: "Your week"))
            ForEach(meals) { meal in
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(meal.title).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                        Text(PlanDates.weekday(meal.date)).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Text(meal.chf.map(Kitchen.about) ?? String(localized: "budget.noPrice", defaultValue: "no price yet"))
                        .font(FATypography.sans(15, relativeTo: .subheadline)).monospacedDigit().foregroundStyle(HomeTheme.day.muted)
                }
                .padding(.vertical, 10)
                .accessibilityElement(children: .combine)
                if meal.id != meals.last?.id { PlanHairline() }
            }
        }
    }
}
