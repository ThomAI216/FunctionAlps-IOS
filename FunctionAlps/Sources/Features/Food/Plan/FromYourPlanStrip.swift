import SwiftUI

/// "From your plan" inside the capture card: today's next planned meal, one tap to log it.
struct FromYourPlanStrip: View {
    let meal: PlannedMeal
    let canSwap: Bool
    let busy: Bool
    let onOpen: () -> Void
    let onEat: () -> Void
    let onSwap: () -> Void
    let onSomethingElse: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(String(localized: "plan.strip.caption", defaultValue: "From your plan · \(meal.mealType.localizedName.lowercased())"))
                        .font(FATypography.sans(12.5, relativeTo: .caption)).foregroundStyle(HomeTheme.day.muted)
                    Text(meal.recipe.title).font(FATypography.sans(16, .semibold, relativeTo: .headline)).foregroundStyle(HomeTheme.day.ink)
                        .multilineTextAlignment(.leading)
                    if let minutes = PlanLogic.minutesLabel(meal.recipe.totalMinutes) {
                        Text(minutes).font(FATypography.caption).foregroundStyle(HomeTheme.day.muted)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            HStack(spacing: 10) {
                PlanPill(title: String(localized: "plan.ateThis", defaultValue: "I ate this"), busy: busy, action: onEat)
                if canSwap {
                    PlanPill(title: String(localized: "plan.swap", defaultValue: "Swap"), filled: false, disabled: busy, action: onSwap)
                }
            }
            Button(action: onSomethingElse) {
                Text(String(localized: "plan.strip.somethingElse", defaultValue: "I ate something else"))
                    .font(FATypography.sans(13, .semibold, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.green)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.bottom, 12)
        .overlay(alignment: .bottom) { PlanHairline() }
        .padding(.bottom, 12)
    }
}
