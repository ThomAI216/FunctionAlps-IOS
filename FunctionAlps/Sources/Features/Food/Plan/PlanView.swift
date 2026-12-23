import SwiftUI

/// Food › Plan, under the photo of the next meal: the week strip, the rest of the day with its times and training, and
/// what the day adds up to.
struct PlanView: View {
    @Bindable var plan: MealPlanViewModel
    let onGroceries: () -> Void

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
            KitchenLink(title: String(localized: "recipes.title", defaultValue: "Recipes"), line: String(localized: "food.recipes.line", defaultValue: "Something good, with what you have"), route: .foodLife(.recipes))
                .modifier(FoodRowsPane())
        case .loaded(let range):
            content(range)
        }
    }

    private func content(_ range: MealPlanRange) -> some View {
        VStack(alignment: .leading, spacing: 32) {
            VStack(alignment: .leading, spacing: 14) {
                PlanWeekStrip(days: range.days, today: range.from, selected: plan.selectedDate, trains: { plan.trains(on: $0) }) { plan.selectedDate = $0 }
                if let message = plan.errorMessage {
                    PlanNotice(message: message) { plan.errorMessage = nil }
                }
            }
            if let day = plan.selectedDay { PlanDayView(plan: plan, day: day) }
            FuelButton(title: String(localized: "plan.toGroceries", defaultValue: "See the shopping list"), action: onGroceries)
        }
    }
}

/// One day of the plan, without the meal already on top.
private struct PlanDayView: View {
    let plan: MealPlanViewModel
    let day: PlanDay

    private var isToday: Bool { plan.isToday(day) }
    private var life: FoodDay? { plan.foodDay(day.date) }

    var body: some View {
        VStack(alignment: .leading, spacing: 32) {
            if day.meals.isEmpty {
                KitchenNote(String(localized: "plan.day.empty", defaultValue: "Nothing planned for this day."))
            } else {
                rest
                sum
            }
            ask.modifier(FoodRowsPane(vertical: 12))
        }
        .task(id: day.meals.map(\.recipe.id)) { await plan.loadNutrition(of: day) }
    }

    // MARK: The other meals

    @ViewBuilder
    private var rest: some View {
        let lead = plan.leadMeal(of: day)?.slotId
        let rows = PlanRhythm.rows(day.meals, in: life).filter { $0.id != lead }
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                FuelHeading(heading)
                if let note { KitchenNote(note) }
                ForEach(rows) { row in
                    switch row {
                    case .meal(let meal, let moment): card(meal, moment: moment)
                    case .training(let training): PlanTrainingCard(training: training, weekday: life?.weekday)
                    }
                }
            }
        }
    }

    private var heading: String {
        if isToday { return String(localized: "plan.also.today", defaultValue: "Also today") }
        let weekday = PlanDates.weekday(day.date)
        return String(localized: "plan.also.day", defaultValue: "Also on \(weekday)")
    }

    /// The first thing the day itself changes, in the server's words.
    private var note: String? { life?.notes.lazy.compactMap(FoodDayCopy.text).first }

    private func card(_ meal: PlannedMeal, moment: FoodDayMeal?) -> some View {
        PlannedMealCard(
            meal: meal,
            moment: moment,
            canSwap: plan.canSwap(on: day),
            canEat: isToday,
            busy: plan.isBusy(meal.slotId),
            onOpen: { plan.openMeal = OpenMeal(slotId: meal.slotId, date: day.date) },
            onEat: { plan.ateThis(meal, on: day.date) },
            onUndo: { plan.undoLogged(meal) },
            onSwap: { plan.askSwap(meal, on: day.date, from: .list) }
        )
    }

    // MARK: The day's sum

    @ViewBuilder
    private var sum: some View {
        let total = plan.sum(of: day)
        if !total.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                FuelHeading(String(localized: "plan.sum", defaultValue: "What the day adds up to"))
                DishNumbers(kcal: total.kcal, kcalLabel: kcalLabel, protein: total.protein, carbs: total.carbs, fat: total.fat, fibre: total.fibre)
            }
        }
    }

    private var kcalLabel: String {
        guard let target = life?.target?.kcal else { return String(localized: "recipe.kcal", defaultValue: "kcal") }
        let amount = Kitchen.whole(Double(target))
        return String(localized: "plan.sum.of", defaultValue: "of \(amount) kcal")
    }

    @ViewBuilder
    private var ask: some View {
        if isToday && plan.trains(on: day.date) {
            KitchenAsk(question: String(localized: "plan.ask.moved", defaultValue: "Training moved today?"),
                       line: String(localized: "plan.ask.moved.line", defaultValue: "Tell me the new time and I move your meals"), route: .foodLife(.different))
        } else {
            KitchenAsk(question: String(localized: "plan.ask.life", defaultValue: "A week that fits your life?"),
                       line: String(localized: "plan.ask.life.line", defaultValue: "Work, sleep, sport, cooking time and budget"), route: .foodLife(.hub))
        }
    }
}

/// The days of the plan: a week shares the width, a longer range scrolls. A small bar marks a day with training.
private struct PlanWeekStrip: View {
    let days: [PlanDay]
    let today: String
    let selected: String?
    let trains: (String) -> Bool
    let onSelect: (String) -> Void
    @Environment(\.groundInk) private var ground

    var body: some View {
        Group {
            if days.count <= 7 {
                HStack(spacing: 0) {
                    ForEach(days) { day in cell(day).frame(maxWidth: .infinity) }
                }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 2) {
                        ForEach(days) { day in cell(day).frame(width: 50) }
                    }
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .padding(6)
        .groundPane()
    }

    private func cell(_ day: PlanDay) -> some View {
        let on = day.date == selected
        let isToday = day.date == today
        let label = PlanLogic.stripLabel(for: day.date)
        // A day with nothing planned stays readable, only quieter.
        let ink: Color = day.meals.isEmpty ? ground.muted.opacity(ground.onDark ? 0.9 : 0.7) : ground.ink
        // The chosen day: green on cream, white on a ground.
        let filled: Color = ground.onDark ? Color.white : HomeTheme.day.button
        let onFilled: Color = ground.onDark ? HomeTheme.day.ink : Color.white
        let bar: Color = on ? onFilled : ground.way
        return Button { onSelect(day.date) } label: {
            VStack(spacing: 4) {
                Text(label.weekday).font(FATypography.sans(13, isToday ? .bold : .regular, relativeTo: .footnote))
                Text(label.number).font(.system(size: 23, weight: .light)).tracking(-0.5).monospacedDigit()
                Capsule().fill(trains(day.date) ? bar : Color.clear).frame(width: 14, height: 4)
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            .foregroundStyle(on ? onFilled : ink)
            .frame(maxWidth: .infinity, minHeight: 70)
            .background(on ? filled : Color.clear, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel(day))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func accessibilityLabel(_ day: PlanDay) -> String {
        let heading = PlanLogic.dayHeading(for: day.date)
        let name = day.date == today ? String(localized: "plan.day.today", defaultValue: "Today · \(heading)") : heading
        return trains(day.date) ? name + ", " + String(localized: "plan.day.training", defaultValue: "training") : name
    }
}
