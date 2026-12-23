import SwiftUI

/// The first card of the plan: the meal that comes next, on its own photo. Without a plan, the moving green and a title.
struct PlanHero: View {
    @Bindable var plan: MealPlanViewModel

    var body: some View {
        if let day = plan.selectedDay, let meal = plan.leadMeal(of: day) {
            FoodHero {
                DishGround(path: meal.recipe.imagePath, look: .meal(meal.mealType))
            } content: {
                lead(meal, day: day)
            }
        } else {
            FoodHero {
                FuelGround(.green)
            } content: {
                Text(String(localized: "plan.hero.empty", defaultValue: "Your meals, planned")).font(FATypography.display(36, relativeTo: .largeTitle))
                    .accessibilityAddTraits(.isHeader)
            }
        }
    }

    private func lead(_ meal: PlannedMeal, day: PlanDay) -> some View {
        let isToday = plan.isToday(day)
        return HStack(alignment: .bottom, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Button { plan.openMeal = OpenMeal(slotId: meal.slotId, date: day.date) } label: { words(meal, day: day) }
                    .buttonStyle(.plain)
                    .accessibilityHint(String(localized: "plan.openRecipe.hint", defaultValue: "Opens the recipe"))
                PlanEatPill(meal: meal, canEat: isToday, busy: plan.isBusy(meal.slotId), onEat: { plan.ateThis(meal, on: day.date) }, onUndo: { plan.undoLogged(meal) })
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if plan.canSwap(on: day) && !meal.isLogged {
                DishRoundButton(symbol: "arrow.left.arrow.right", label: String(localized: "plan.swap", defaultValue: "Swap"), size: 56) {
                    plan.askSwap(meal, on: day.date, from: .list)
                }
            }
        }
    }

    private func words(_ meal: PlannedMeal, day: PlanDay) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(PlanWords.line(meal, moment: plan.moments(of: day)[meal.slotId], leads: plan.isToday(day), showsMinutes: true))
                .font(FATypography.sans(15, relativeTo: .subheadline))
            Text(meal.recipe.title).font(FATypography.display(32, relativeTo: .largeTitle))
                .fixedSize(horizontal: false, vertical: true)
            if let swapped = meal.swappedLabel { Text(swapped).font(FATypography.sans(14, relativeTo: .subheadline)) }
            if meal.excluded {
                PlanWarning(text: String(localized: "plan.excluded", defaultValue: "This no longer fits your plan · swap it for another meal"), onDeep: true)
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// "I ate this" on a photo; once eaten, the check that takes it back.
struct PlanEatPill: View {
    let meal: PlannedMeal
    /// Eating is for today; other days are for planning ahead.
    let canEat: Bool
    let busy: Bool
    let onEat: () -> Void
    let onUndo: () -> Void

    var body: some View {
        if meal.isLogged {
            pill(String(localized: "plan.eaten.short", defaultValue: "Eaten"), check: true, action: onUndo)
                .accessibilityHint(String(localized: "food.relog.undo", defaultValue: "Undo"))
        } else if canEat && !meal.excluded {
            pill(String(localized: "plan.ateThis", defaultValue: "I ate this"), check: false, action: onEat)
        }
    }

    private func pill(_ title: String, check: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 7) {
                if busy {
                    ProgressView().controlSize(.small).tint(HomeTheme.day.ink)
                } else if check {
                    Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(HomeTheme.day.green)
                }
                Text(title).font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).lineLimit(1)
            }
            .foregroundStyle(HomeTheme.day.ink)
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .background(Color.white.opacity(0.94), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(busy)
    }
}

/// Another meal of the day on its photo: tap for the recipe; eat, undo and swap stand at the corner.
struct PlannedMealCard: View {
    let meal: PlannedMeal
    let moment: FoodDayMeal?
    let canSwap: Bool
    let canEat: Bool
    let busy: Bool
    /// In place of the meal's own line.
    var caption: String? = nil
    let onOpen: () -> Void
    let onEat: () -> Void
    let onUndo: () -> Void
    let onSwap: () -> Void

    var body: some View {
        DishCard(title: meal.recipe.title, lines: lines, path: meal.recipe.imagePath, look: .meal(meal.mealType), warning: warning, onOpen: onOpen) {
            controls
        }
    }

    private var lines: [String] { [caption ?? PlanWords.line(meal, moment: moment), meal.swappedLabel].compactMap { $0 } }

    private var warning: String? {
        meal.excluded ? String(localized: "plan.excluded", defaultValue: "This no longer fits your plan · swap it for another meal") : nil
    }

    @ViewBuilder
    private var controls: some View {
        if meal.isLogged {
            PlanEatPill(meal: meal, canEat: canEat, busy: busy, onEat: onEat, onUndo: onUndo)
        } else {
            HStack(spacing: 8) {
                if canSwap {
                    DishRoundButton(symbol: "arrow.left.arrow.right", label: String(localized: "plan.swap", defaultValue: "Swap"), size: 44, busy: false, action: onSwap)
                        .accessibilityHint(meal.recipe.title)
                }
                if canEat && !meal.excluded {
                    DishRoundButton(symbol: "checkmark", label: String(localized: "plan.ateThis", defaultValue: "I ate this"), size: 44, busy: busy, action: onEat)
                        .accessibilityHint(meal.recipe.title)
                }
            }
        }
    }
}

/// The training of the day, between the meals it moves. The practice's own opens that day; the member's opens their sport.
struct PlanTrainingCard: View {
    let training: LifeTraining
    let weekday: Int?
    @Environment(AppRouter.self) private var router

    private var detail: String {
        let minutes = String(localized: "plan.minutes", defaultValue: "\(training.minutes) min")
        return training.isPractice ? DayWords.fromPractice + ", " + minutes : minutes
    }

    private func open() {
        guard training.isPractice else { router.push(.foodLife(.sport)); return }
        if let weekday { LifeDayPick.ask(weekday) }
        router.push(.foodLife(.day))
    }

    var body: some View {
        Button(action: open) {
            HStack(alignment: .firstTextBaseline, spacing: 16) {
                Text(verbatim: training.at).font(.system(size: 34, weight: .light)).tracking(-0.8).monospacedDigit()
                VStack(alignment: .leading, spacing: 2) {
                    Text(DayWords.training(training)).font(FATypography.sans(17, relativeTo: .body)).multilineTextAlignment(.leading)
                    Text(detail).font(FATypography.sans(14, relativeTo: .subheadline)).opacity(0.9)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).accessibilityHidden(true)
            }
            .foregroundStyle(Color.white)
            .padding(.horizontal, 20).padding(.vertical, 18)
            .background { FuelGround(.green) }
            .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}

enum PlanWords {
    /// "Tonight, 35 min, 580 kcal" · "16:30, snack, before training, 190 kcal". The time and the role come from the
    /// member's own day, when it is known.
    static func line(_ meal: PlannedMeal, moment: FoodDayMeal?, leads: Bool = false, showsMinutes: Bool = false) -> String {
        var parts: [String] = []
        if let at = moment?.at {
            parts.append(at)
            parts.append(meal.slotLabel.lowercased(with: .current))
        } else if leads && meal.mealType == .dinner {
            parts.append(String(localized: "plan.tonight", defaultValue: "Tonight"))
        } else {
            parts.append(meal.slotLabel)
        }
        if let role = role(moment) { parts.append(role) }
        let rest: [String?] = [showsMinutes ? PlanLogic.minutesLabel(meal.recipe.totalMinutes) : nil, meal.kcalLabel, PlanLogic.portionsLabel(meal.portions)]
        return (parts + rest.compactMap { $0 }).joined(separator: ", ")
    }

    static func role(_ moment: FoodDayMeal?) -> String? {
        switch moment?.role {
        case .before: String(localized: "plan.role.before", defaultValue: "before training")
        case .after: String(localized: "plan.role.after", defaultValue: "after training")
        case nil: nil
        }
    }
}
