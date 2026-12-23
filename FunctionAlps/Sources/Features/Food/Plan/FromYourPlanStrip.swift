import SwiftUI

/// "From your plan" on the food tab: today's next planned meal on its photo, one tap to log it.
struct FromYourPlanStrip: View {
    let meal: PlannedMeal
    let canSwap: Bool
    let busy: Bool
    let onOpen: () -> Void
    let onEat: () -> Void
    let onSwap: () -> Void
    let onSomethingElse: () -> Void
    @Environment(\.groundInk) private var ground

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            PlannedMealCard(meal: meal, moment: nil, canSwap: canSwap, canEat: true, busy: busy, caption: Self.caption(meal), onOpen: onOpen, onEat: onEat, onUndo: {}, onSwap: onSwap)
            Button(action: onSomethingElse) {
                Text(String(localized: "plan.strip.somethingElse", defaultValue: "I ate something else"))
                    .font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).foregroundStyle(ground.way)
                    .groundShade()
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    static func caption(_ meal: PlannedMeal) -> String {
        let from = String(localized: "plan.strip.caption", defaultValue: "From your plan · \(meal.mealType.localizedName.lowercased())")
        guard let minutes = PlanLogic.minutesLabel(meal.recipe.totalMinutes) else { return from }
        return from + ", " + minutes
    }
}
