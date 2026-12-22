import SwiftUI

/// The day's leading meal, on the page's one deep card.
struct PlanLeadCard: View {
    let meal: PlannedMeal
    let nutrition: RecipeNutrition?
    let canSwap: Bool
    /// "I ate this" is for today; other days are for planning ahead.
    let canEat: Bool
    let busy: Bool
    let onOpen: () -> Void
    let onEat: () -> Void
    let onUndo: () -> Void
    let onSwap: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: onOpen) { summary }
                .buttonStyle(.plain)
                .accessibilityHint(String(localized: "plan.openRecipe.hint", defaultValue: "Opens the recipe"))
            actions
                .padding(.horizontal, 22)
                .padding(.bottom, 20)
        }
        .fuelDeep(.kcal)
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let path = meal.recipe.imagePath, RecipePhoto.canShow(path) {
                RecipePhotoBand(path: path)
            }
            VStack(alignment: .leading, spacing: 10) {
                Text(slotLine).font(FATypography.sans(14, relativeTo: .subheadline)).opacity(0.75)
                Text(meal.recipe.title).font(FATypography.display(28, relativeTo: .title)).multilineTextAlignment(.leading)
                if let swapped = meal.swappedLabel {
                    Text(swapped).font(FATypography.sans(13, relativeTo: .footnote)).opacity(0.75)
                }
                if meal.excluded {
                    PlanWarning(text: String(localized: "plan.excluded", defaultValue: "This no longer fits your plan · swap it for another meal"), onDeep: true)
                }
                // Calories show only when the plan allows them.
                PlanMacros(kcal: meal.recipe.kcalPerServing, nutrition: nutrition)
                    .padding(.top, 4)
            }
            .padding(.horizontal, 22)
            .padding(.top, 20)
            .padding(.bottom, 16)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private var slotLine: String {
        let parts: [String?] = [meal.slotLabel, PlanLogic.minutesLabel(meal.recipe.totalMinutes), PlanLogic.portionsLabel(meal.portions)]
        return parts.compactMap { $0 }.joined(separator: " · ")
    }

    @ViewBuilder
    private var actions: some View {
        if meal.isLogged {
            HStack(spacing: 8) {
                Label(String(localized: "plan.eaten", defaultValue: "Logged from your plan"), systemImage: "checkmark.circle.fill")
                    .font(FATypography.sans(14, .semibold, relativeTo: .subheadline)).foregroundStyle(FuelTint.kcal.light)
                    .frame(maxWidth: .infinity, alignment: .leading)
                PlanPill(title: String(localized: "food.relog.undo", defaultValue: "Undo"), filled: false, onDeep: true, busy: busy, action: onUndo)
                    .frame(width: 110)
            }
        } else {
            HStack(spacing: 10) {
                if canEat && !meal.excluded {
                    PlanPill(title: String(localized: "plan.ateThis", defaultValue: "I ate this"), onDeep: true, busy: busy, action: onEat)
                }
                if canSwap {
                    PlanPill(title: String(localized: "plan.swap", defaultValue: "Swap"), filled: false, onDeep: true, disabled: busy, action: onSwap)
                }
            }
        }
    }
}

/// Another meal of the day: tap for the recipe; eat, undo and swap sit at the end of the row.
struct PlannedMealRow: View {
    let meal: PlannedMeal
    let canSwap: Bool
    let canEat: Bool
    let busy: Bool
    let onOpen: () -> Void
    let onEat: () -> Void
    let onUndo: () -> Void
    let onSwap: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            Button(action: onOpen) { text }
                .buttonStyle(.plain)
                .accessibilityHint(String(localized: "plan.openRecipe.hint", defaultValue: "Opens the recipe"))
            controls
        }
    }

    private var text: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(meta).font(FATypography.sans(12.5, relativeTo: .caption)).foregroundStyle(HomeTheme.day.muted)
            Text(meal.recipe.title).font(FATypography.sans(16, .semibold, relativeTo: .headline)).foregroundStyle(HomeTheme.day.ink)
                .multilineTextAlignment(.leading)
            if let swapped = meal.swappedLabel {
                Text(swapped).font(FATypography.sans(12.5, relativeTo: .caption)).foregroundStyle(HomeTheme.day.green)
            }
            if meal.excluded {
                PlanWarning(text: String(localized: "plan.excluded", defaultValue: "This no longer fits your plan · swap it for another meal"))
            }
            if meal.isLogged {
                Text(String(localized: "plan.eaten", defaultValue: "Logged from your plan"))
                    .font(FATypography.sans(12.5, .semibold, relativeTo: .caption)).foregroundStyle(HomeTheme.day.green)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }

    private var meta: String {
        let parts: [String?] = [meal.slotLabel, meal.kcalLabel, PlanLogic.portionsLabel(meal.portions)]
        return parts.compactMap { $0 }.joined(separator: " · ")
    }

    @ViewBuilder
    private var controls: some View {
        if busy {
            ProgressView().frame(width: 44, height: 44)
        } else if meal.isLogged {
            // The check says it is logged; a tap takes it back.
            icon("checkmark.circle.fill", size: 24, color: HomeTheme.day.green,
                 label: String(localized: "food.relog.undo", defaultValue: "Undo"), action: onUndo)
        } else {
            if canSwap {
                icon("arrow.left.arrow.right", size: 15, color: HomeTheme.day.muted,
                     label: String(localized: "plan.swap", defaultValue: "Swap"), action: onSwap)
            }
            if canEat && !meal.excluded {
                icon("circle", size: 24, color: HomeTheme.day.muted,
                     label: String(localized: "plan.ateThis", defaultValue: "I ate this"), action: onEat)
            }
        }
    }

    private func icon(_ symbol: String, size: CGFloat, color: Color, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: size, weight: .regular)).foregroundStyle(color)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityHint(meal.recipe.title)
    }
}
