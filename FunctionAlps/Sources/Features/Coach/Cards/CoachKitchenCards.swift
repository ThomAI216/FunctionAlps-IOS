import SwiftUI

/// What is at home, the things to use first on top.
struct CoachPantryCard: View {
    let card: CoachPantry
    @Environment(AppRouter.self) private var router

    var body: some View {
        CoachPaneCard { router.push(.foodLife(.pantry)) } content: {
            VStack(alignment: .leading, spacing: 12) {
                CoachCardTitle(text: String(localized: "coach.card.pantry", defaultValue: "What you have at home"))
                if card.count == 0 {
                    Text(String(localized: "coach.card.pantry.empty", defaultValue: "Nothing noted yet. Add what is in your kitchen."))
                        .font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                        .multilineTextAlignment(.leading)
                } else {
                    ForEach(card.items) { item in
                        CoachCardLine(name: CoachCardWords.pantryName(item), detail: CoachCardWords.daysLeft(item.daysLeft))
                    }
                    if card.count > card.items.count { more }
                }
            }
        }
    }

    private var more: some View {
        let rest: Int = card.count - card.items.count
        return Text(String(localized: "coach.card.pantry.more", defaultValue: "and \(rest) more"))
            .font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
    }
}

/// The shopping list: how far it is, what comes next. Opens the list itself over the conversation.
struct CoachGroceriesCard: View {
    let card: CoachGroceries
    @State private var open = false

    private var fraction: Double { card.total > 0 ? Double(card.got) / Double(card.total) : 0 }

    var body: some View {
        CoachPaneCard { open = true } content: {
            VStack(alignment: .leading, spacing: 12) {
                CoachCardTitle(text: String(localized: "grocery.title", defaultValue: "Your groceries"))
                if let period = GroceryLogic.periodLabel(start: card.periodStart, end: card.periodEnd) {
                    Text(period).font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
                }
                FuelLine(fraction: fraction, tint: .kcal, onDeep: false)
                Text(String(localized: "grocery.progress", defaultValue: "\(card.got) of \(card.total) in the basket"))
                    .font(FATypography.sans(15, .medium, relativeTo: .subheadline))
                if !card.next.isEmpty {
                    Text(card.next.formatted(.list(type: .and, width: .narrow)))
                        .font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                        .multilineTextAlignment(.leading)
                }
            }
        }
        .sheet(isPresented: $open) { CoachGroceriesSheet() }
    }
}

/// The Food tab's own grocery list in a sheet: there is no route to that section.
private struct CoachGroceriesSheet: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(\.dismiss) private var dismiss
    @State private var plan: MealPlanViewModel?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                CoachCloseButton { dismiss() }
            }
            .padding(.horizontal, 20)
            .padding(.top, 14)
            if let plan { CoachGroceriesList(plan: plan) } else { Spacer() }
        }
        .fuelSheet()
        .preferredColorScheme(.light)
        .presentationDetents([.large])
        .task {
            guard plan == nil else { return }
            let model = MealPlanViewModel(service: dependencies.mealPlan, life: dependencies.foodLife, meals: dependencies.meals, members: dependencies.members, auth: dependencies.auth)
            plan = model
            await model.loadGroceries()
        }
    }
}

private struct CoachGroceriesList: View {
    @Bindable var plan: MealPlanViewModel

    var body: some View {
        ScrollView(showsIndicators: false) {
            GroceriesView(plan: plan)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
        }
        .sheet(isPresented: $plan.showShareSheet) {
            if let list = plan.groceries.value {
                GrocerySaveShareSheet(list: list) { plan.showShareSheet = false }
                    .presentationDetents([.large])
            }
        }
    }
}

/// The week's food money: what was noted, about what the plan costs, and one cheaper dish.
struct CoachBudgetCard: View {
    let card: CoachBudget
    @Environment(AppRouter.self) private var router

    var body: some View {
        CoachPaneCard { router.push(.foodLife(.budget)) } content: {
            VStack(alignment: .leading, spacing: 12) {
                CoachCardTitle(text: String(localized: "coach.card.budget", defaultValue: "Food money this week"))
                if let estimate = card.estimateChf {
                    CoachCardLine(name: String(localized: "coach.card.budget.plan", defaultValue: "Your plan, about"), detail: CoachCardWords.money(estimate))
                }
                if let budget = card.weeklyChf {
                    CoachCardLine(name: String(localized: "coach.card.budget.goal", defaultValue: "Your budget"), detail: CoachCardWords.money(Double(budget)))
                }
                if let spent = card.spentChf {
                    CoachCardLine(name: String(localized: "coach.card.budget.spent", defaultValue: "Noted so far"), detail: CoachCardWords.money(spent))
                }
                if let swap = card.swap { cheaper(swap) }
            }
        }
    }

    private func cheaper(_ swap: CoachBudget.Swap) -> some View {
        let saved: String = CoachCardWords.money(swap.savesChf)
        return Text(String(localized: "coach.card.budget.swap", defaultValue: "\(swap.title) instead of \(swap.fromTitle) saves about \(saved)."))
            .font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// What to cook ahead in one go.
struct CoachPrepCard: View {
    let card: CoachPrep
    @Environment(AppRouter.self) private var router

    private var when: String {
        let day: String? = card.day.map { PlanLogic.dayHeading(for: $0) }
        return [day, PlanLogic.minutesLabel(card.minutes)].compactMap { $0 }.joined(separator: " · ")
    }

    var body: some View {
        CoachPaneCard { router.push(.foodLife(.prep)) } content: {
            VStack(alignment: .leading, spacing: 14) {
                CoachCardTitle(text: String(localized: "coach.card.prep", defaultValue: "Cook ahead"))
                if !when.isEmpty {
                    Text(when).font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
                }
                ForEach(card.dishes) { dish in
                    CoachDishRow(dish: dish, detail: dish.portions.map(CoachCardWords.portions))
                }
            }
        }
    }
}
