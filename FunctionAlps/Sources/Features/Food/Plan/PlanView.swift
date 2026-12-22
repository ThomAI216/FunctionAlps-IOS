import SwiftUI

/// Food › Plan: the week strip, the day's next meal on the deep card, then the rest of the day as rows.
struct PlanView: View {
    @Bindable var plan: MealPlanViewModel

    var body: some View {
        switch plan.plan {
        case .loading:
            FALoadingState().frame(height: 240)
        case .failed(let error):
            FAErrorState(title: String(localized: "plan.error.title", defaultValue: "Couldn't load your plan"), message: error.userMessage) {
                Task { await plan.load() }
            }
            .frame(height: 280)
        case .empty:
            FAEmptyState(
                title: String(localized: "plan.empty.title", defaultValue: "No meal plan yet"),
                message: String(localized: "plan.empty.message", defaultValue: "When your practitioner shares a meal plan, it appears here with its recipes and your grocery list."),
                systemImage: "fork.knife"
            )
            .padding(.vertical, 40)
        case .loaded(let range):
            content(range)
        }
    }

    private func content(_ range: MealPlanRange) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            PlanWeekStrip(days: range.days, today: range.from, selected: plan.selectedDate) { plan.selectedDate = $0 }
            if let message = plan.errorMessage {
                PlanNotice(message: message) { plan.errorMessage = nil }
            }
            if let day = plan.selectedDay {
                dayView(day, isToday: day.date == range.from)
            }
        }
    }

    @ViewBuilder
    private func dayView(_ day: PlanDay, isToday: Bool) -> some View {
        dayHeading(day, isToday: isToday)
        // Today leads with the first meal still to eat; another day with its first meal.
        let next: PlannedMeal? = isToday ? PlanLogic.nextMeal(in: day) : nil
        if let lead = next ?? day.meals.first {
            leadCard(lead, day: day, isToday: isToday)
            let rest: [PlannedMeal] = day.meals.filter { $0.slotId != lead.slotId }
            if !rest.isEmpty { restPane(rest, day: day, isToday: isToday) }
        } else {
            Text(String(localized: "plan.day.empty", defaultValue: "Nothing planned for this day."))
                .font(FATypography.callout).foregroundStyle(HomeTheme.day.muted)
                .fuelPane()
        }
    }

    private func dayHeading(_ day: PlanDay, isToday: Bool) -> some View {
        let heading = PlanLogic.dayHeading(for: day.date)
        return FuelSectionTitle(isToday ? String(localized: "plan.day.today", defaultValue: "Today · \(heading)") : heading)
    }

    private func leadCard(_ meal: PlannedMeal, day: PlanDay, isToday: Bool) -> some View {
        PlanLeadCard(
            meal: meal,
            nutrition: plan.nutrition[meal.recipe.id],
            canSwap: plan.canSwap(on: day),
            canEat: isToday,
            busy: plan.isBusy(meal.slotId),
            onOpen: { plan.openMeal = OpenMeal(slotId: meal.slotId, date: day.date) },
            onEat: { plan.ateThis(meal, on: day.date) },
            onUndo: { plan.undoLogged(meal) },
            onSwap: { plan.askSwap(meal, on: day.date, from: .list) }
        )
        .task(id: meal.recipe.id) { await plan.loadNutrition(recipeId: meal.recipe.id) }
    }

    private func restPane(_ meals: [PlannedMeal], day: PlanDay, isToday: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(String(localized: "plan.rest", defaultValue: "Rest of the day"))
                .font(FATypography.sans(14, .semibold, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, 4)
            ForEach(meals) { meal in
                PlannedMealRow(
                    meal: meal,
                    canSwap: plan.canSwap(on: day),
                    canEat: isToday,
                    busy: plan.isBusy(meal.slotId),
                    onOpen: { plan.openMeal = OpenMeal(slotId: meal.slotId, date: day.date) },
                    onEat: { plan.ateThis(meal, on: day.date) },
                    onUndo: { plan.undoLogged(meal) },
                    onSwap: { plan.askSwap(meal, on: day.date, from: .list) }
                )
                if meal.slotId != meals.last?.slotId { PlanHairline() }
            }
        }
        .fuelPane()
    }
}

/// The days of the plan: a week shares the width, a longer range scrolls.
private struct PlanWeekStrip: View {
    let days: [PlanDay]
    let today: String
    let selected: String?
    let onSelect: (String) -> Void

    var body: some View {
        Group {
            if days.count <= 7 {
                HStack(spacing: 4) {
                    ForEach(days) { day in cell(day).frame(maxWidth: .infinity) }
                }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(days) { day in cell(day).frame(width: 46) }
                    }
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func cell(_ day: PlanDay) -> some View {
        let on = day.date == selected
        let isToday = day.date == today
        let label = PlanLogic.stripLabel(for: day.date)
        let letter = String(label.weekday.prefix(1)).uppercased()
        // A day with nothing planned stays readable, only quieter.
        let ink: Color = day.meals.isEmpty ? HomeTheme.day.muted.opacity(0.7) : HomeTheme.day.ink
        let dot: Color = on ? Color.white : HomeTheme.day.green
        return Button { onSelect(day.date) } label: {
            VStack(spacing: 4) {
                Text(letter).font(FATypography.sans(12, relativeTo: .caption)).opacity(0.75)
                Text(label.number).font(FATypography.sans(17, .semibold, relativeTo: .headline)).monospacedDigit()
                Circle().fill(isToday ? dot : Color.clear).frame(width: 5, height: 5)
            }
            .foregroundStyle(on ? Color.white : ink)
            .frame(maxWidth: .infinity, minHeight: 66)
            .background(on ? HomeTheme.day.button : Color.clear, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel(day))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func accessibilityLabel(_ day: PlanDay) -> String {
        let heading = PlanLogic.dayHeading(for: day.date)
        guard day.date == today else { return heading }
        return String(localized: "plan.day.today", defaultValue: "Today · \(heading)")
    }
}
