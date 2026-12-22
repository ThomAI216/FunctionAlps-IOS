import SwiftUI

/// "I ate this" and "Swap" from the chat: the same services and the same swap sheet as the Plan.
@MainActor
@Observable
final class CoachPlanActions {
    var swapRequest: SwapRequest?
    private(set) var busy = false
    private(set) var message: String?
    private(set) var loggedMealId: String?
    private(set) var swapped = false

    func ate(slotId: String, date: String, plan: MealPlanService, notifications: NotificationService) async {
        guard !busy, loggedMealId == nil else { return }
        busy = true
        defer { busy = false }
        message = nil
        do {
            let log = try await plan.logPlanned(slotId: slotId, date: date)
            loggedMealId = log.mealLogId
            if log.created { await notifications.mealLogged(id: log.mealLogId, at: Date()) }
        } catch {
            message = Self.words(error)
        }
    }

    func undo(meals: MealService) async {
        guard !busy, let id = loggedMealId else { return }
        busy = true
        defer { busy = false }
        await meals.deleteRelogged(id: id)
        loggedMealId = nil
    }

    /// The sheet needs the planned meal itself, read fresh: the card may be a few minutes old.
    func openSwap(slotId: String, date: String, plan: MealPlanService) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        message = nil
        do {
            let range = try await plan.plan()
            let day = range.days.first { $0.date == date }
            guard let meal = day?.meals.first(where: { $0.slotId == slotId }) else {
                message = String(localized: "coach.card.plan.moved", defaultValue: "Your plan has changed. Ask me again to see it.")
                return
            }
            swapRequest = SwapRequest(meal: meal, date: date, origin: .list)
        } catch {
            message = Self.words(error)
        }
    }

    func swapDone(changed: Bool) {
        swapRequest = nil
        if changed { swapped = true }
    }

    private static func words(_ error: any Error) -> String {
        (error as? AppError)?.userMessage ?? AppError.unknown(detail: "coach.card").userMessage
    }
}

/// The swap sheet, the short notes under a card, and what a finished swap says.
private struct CoachPlanSheet: ViewModifier {
    @Bindable var actions: CoachPlanActions
    let service: MealPlanService
    let life: FoodLifeService

    func body(content: Content) -> some View {
        content.sheet(item: $actions.swapRequest) { request in
            SwapSheet(service: service, life: life, request: request) { changed in actions.swapDone(changed: changed) }
                .presentationDetents([.large])
        }
    }
}

private struct CoachPlanNote: View {
    let text: String

    var body: some View {
        Text(text)
            .font(FATypography.sans(14, relativeTo: .footnote))
            .foregroundStyle(HomeTheme.day.muted)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private enum CoachPlanWords {
    static var swapped: String { String(localized: "coach.card.plan.swapped", defaultValue: "Swapped. Your plan and your groceries follow.") }
}

/// The next planned meal: open the recipe, say it was eaten, or change it.
struct CoachNextMealCard: View {
    let card: CoachNextMeal
    @Environment(AppRouter.self) private var router
    @Environment(AppDependencies.self) private var dependencies
    @State private var actions = CoachPlanActions()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Button { router.push(.recipe(card.recipeId)) } label: { dish }
                .buttonStyle(.plain)
            footer
            if let message = actions.message { CoachPlanNote(text: message) }
        }
        .fuelPane(radius: 28, padding: 14)
        .modifier(CoachPlanSheet(actions: actions, service: dependencies.mealPlan, life: dependencies.foodLife))
    }

    private var dish: some View {
        VStack(alignment: .leading, spacing: 10) {
            CoachPhoto(path: card.imagePath)
                .frame(height: 140)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            Text(CoachCardWords.mealFacts(card))
                .font(FATypography.sans(14, relativeTo: .footnote))
                .foregroundStyle(HomeTheme.day.muted)
            CoachCardTitle(text: card.title)
                .foregroundStyle(HomeTheme.day.ink)
        }
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private var footer: some View {
        if actions.swapped {
            CoachPlanNote(text: CoachPlanWords.swapped)
        } else if actions.loggedMealId != nil {
            HStack(spacing: 10) {
                CoachPlanNote(text: String(localized: "plan.eaten", defaultValue: "Logged from your plan"))
                Button { Task { await actions.undo(meals: dependencies.meals) } } label: {
                    Text(String(localized: "food.relog.undo", defaultValue: "Undo"))
                        .font(FATypography.sans(15, .semibold, relativeTo: .subheadline))
                        .foregroundStyle(HomeTheme.day.green)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(actions.busy)
            }
        } else {
            HStack(spacing: 8) {
                PlanPill(title: String(localized: "plan.ateThis", defaultValue: "I ate this"), busy: actions.busy) { ate() }
                if card.canSwap {
                    PlanPill(title: String(localized: "plan.swap", defaultValue: "Swap"), filled: false, disabled: actions.busy) { swap() }
                }
            }
        }
    }

    private func ate() {
        Task { await actions.ate(slotId: card.slotId, date: card.date, plan: dependencies.mealPlan, notifications: dependencies.notifications) }
    }

    private func swap() {
        Task { await actions.openSwap(slotId: card.slotId, date: card.date, plan: dependencies.mealPlan) }
    }
}

/// Other dinners that fit the plan: the card opens the plan's own swap sheet.
struct CoachSwapCard: View {
    let card: CoachSwap
    @Environment(AppDependencies.self) private var dependencies
    @State private var actions = CoachPlanActions()

    var body: some View {
        CoachPaneCard {
            guard !actions.swapped else { return }
            Task { await actions.openSwap(slotId: card.slotId, date: card.date, plan: dependencies.mealPlan) }
        } content: {
            VStack(alignment: .leading, spacing: 14) {
                CoachCardTitle(text: String(localized: "coach.card.swap", defaultValue: "Instead of \(card.title)"))
                ForEach(card.options) { dish in
                    CoachDishRow(dish: dish, detail: PlanLogic.minutesLabel(dish.minutes))
                }
                if actions.swapped { CoachPlanNote(text: CoachPlanWords.swapped) }
                if let message = actions.message { CoachPlanNote(text: message) }
            }
        }
        .disabled(actions.busy)
        .modifier(CoachPlanSheet(actions: actions, service: dependencies.mealPlan, life: dependencies.foodLife))
    }
}
