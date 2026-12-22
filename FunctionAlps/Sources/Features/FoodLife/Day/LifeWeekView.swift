import SwiftUI

/// "A week that fits your life": seven dials next to each other, then what each day asks of the food.
struct LifeWeekView: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    /// Owns no part: this page only reads, and has the server work out the seven days.
    @State private var model = LifeEditModel(parts: [], previews: true)
    @State private var plan: [String: [PlannedMeal]] = [:]
    @State private var width: CGFloat = 350

    private var life: FoodLife { model.draft }
    private var days: [FoodDay] { model.preview?.days ?? [] }

    var body: some View {
        FuelScene(title: String(localized: "life.week.title", defaultValue: "A week that fits your life"), look: .fibre) {
            if model.phase == .ready { hero }
        } sheet: {
            if model.phase == .ready {
                amounts
                week
                basis
                LifeDifferentAsk()
            } else {
                LifePhaseView(phase: model.phase) { Task { await model.load(dependencies) } }
            }
        }
        .task(id: dependencies.foodLife.version) { await model.load(dependencies) }
        .task { plan = await LifePlan.meals(dependencies) }
    }

    // MARK: Seven dials

    private static let rows: [[Int]] = [[1, 2, 3], [4, 5, 6], [7]]

    private var hero: some View {
        VStack(alignment: .leading, spacing: 16) {
            if !model.isStored { LifeSourceLine(text: model.source("sleep") ?? model.source("meals"), onDeep: true) }
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Self.rows, id: \.self) { row in
                    HStack(alignment: .center, spacing: 10) {
                        ForEach(row, id: \.self) { weekday in small(weekday) }
                        if row.count == 1 { asleep }
                    }
                }
            }
        }
        .padding(.top, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { measured in
            if measured > 0 { width = measured }
        }
    }

    private var dialSize: CGFloat { min(140, max(90, (width - 20) / 3)) }

    private func small(_ weekday: Int) -> some View {
        Button { open(weekday) } label: {
            VStack(spacing: 6) {
                DayDial(day: DialDay(life.day(weekday: weekday)), size: dialSize).allowsHitTesting(false)
                Text(DayWords.shortWeekday(weekday)).font(FATypography.sans(15, .medium, relativeTo: .subheadline))
            }
            .frame(width: dialSize)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(DayWords.weekday(weekday) + ", " + LifeSummary.day(life.day(weekday: weekday)))
        .accessibilityValue(DialWords.summary(DialDay(life.day(weekday: weekday))))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { open(weekday) }
    }

    @ViewBuilder
    private var asleep: some View {
        let nights: [Int] = (1...7).compactMap { DialDay(life.day(weekday: $0)).asleepMinutes }
        if nights.count == 7 {
            let average: Int = nights.reduce(0, +) / 7
            let shown = DialWords.hours(DialClock.step * Int((Double(average) / Double(DialClock.step)).rounded()))
            VStack(alignment: .leading, spacing: 0) {
                FuelNumber(value: shown.value, unit: shown.unit, size: 46)
                Text(String(localized: "life.week.asleep", defaultValue: "in bed on an average night")).font(FATypography.sans(15, relativeTo: .subheadline))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.leading, 8)
            .accessibilityElement(children: .combine)
        }
    }

    private func open(_ weekday: Int) {
        LifeDayPick.ask(weekday)
        router.push(.foodLife(.day))
    }

    // MARK: The amounts

    @ViewBuilder
    private var amounts: some View {
        if model.previewFailed {
            LifePreviewFailed { model.askPreview(after: .zero) }
        } else if let answer = model.preview {
            VStack(alignment: .leading, spacing: 16) {
                FuelHeading(String(localized: "life.week.amounts", defaultValue: "Your carbs over the week"))
                if answer.amountsMove {
                    LifeWeekBars(days: answer.days)
                    if let line = moving(answer.days) { quiet(line) }
                } else {
                    quiet(FoodDayCopy.still(answer.reason))
                    still(answer.reason)
                }
            }
            .opacity(model.previewing ? 0.6 : 1)
        } else {
            FALoadingState().padding(.vertical, 20)
        }
    }

    /// Only what the numbers show: a long day may add to the week, so "the same" is checked and not promised.
    private func moving(_ days: [FoodDay]) -> String? {
        if days.contains(where: { day in day.notes.contains { $0.code == "long_day_more" } }) {
            return String(localized: "life.week.long", defaultValue: "Training days get more. A long day out gets extra on top.")
        }
        guard RhythmWeekMath.addsUp(days) == true, days.contains(where: RhythmWeekMath.differs) else { return nil }
        return String(localized: "life.week.same", defaultValue: "Training days get more, quiet days a little less. The week adds up to the same.")
    }

    @ViewBuilder
    private func still(_ reason: String?) -> some View {
        switch reason {
        case "practitioner", "under_18": EmptyView()
        case "no_targets":
            LifeLinkRow(symbol: "scope", title: String(localized: "life.week.targets", defaultValue: "Your targets"), detail: String(localized: "life.week.targets.sub", defaultValue: "Set them first"), route: .nutritionTargets)
        default:
            LifeLinkRow(symbol: "waveform.path", title: String(localized: "rhythm.title", defaultValue: "Your rhythm"), detail: String(localized: "life.talk.toRhythm", defaultValue: "Food that follows your training"), route: .foodLife(.rhythm))
        }
    }

    private func quiet(_ text: String) -> some View {
        Text(text).font(FATypography.sans(16, relativeTo: .body)).lineSpacing(3).foregroundStyle(HomeTheme.day.ink2)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Day by day

    private var week: some View {
        VStack(alignment: .leading, spacing: 18) {
            FuelHeading(String(localized: "life.week.days", defaultValue: "Day by day"))
            ForEach(1...7, id: \.self) { weekday in row(weekday) }
        }
    }

    private func row(_ weekday: Int) -> some View {
        Button { open(weekday) } label: {
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(DayWords.weekday(weekday)).font(FATypography.display(21, relativeTo: .title3)).foregroundStyle(HomeTheme.day.ink)
                    Text(LifeSummary.day(life.day(weekday: weekday))).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                }
                let meals = planned(weekday)
                if !meals.isEmpty {
                    HStack(alignment: .top, spacing: 14) {
                        ForEach(meals) { meal in dish(meal) }
                    }
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// Lunch and dinner of the plan on that date, when there is a plan.
    private func planned(_ weekday: Int) -> [PlannedMeal] {
        guard let date = model.day(weekday: weekday)?.date, let meals = plan[date] else { return [] }
        let wanted: [String] = ["lunch", "dinner"]
        return wanted.compactMap { slot in meals.first { $0.mealType.rawValue == slot } }
    }

    private func dish(_ meal: PlannedMeal) -> some View {
        HStack(alignment: .center, spacing: 10) {
            if let path = meal.recipe.imagePath, RecipePhoto.canShow(path) { LifePhotoThumb(path: path, side: 54) }
            Text(meal.recipe.title).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink2)
                .lineLimit(3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: What it is built on

    private var basis: some View {
        VStack(alignment: .leading, spacing: 4) {
            FuelHeading(String(localized: "life.week.basis", defaultValue: "What it is built on"))
            LifeTopicRows(life: life, weekday: PlanDates.isoWeekday(Date()), topics: [.work, .sleep, .training, .prep, .budget], known: model.isStored)
        }
    }
}

/// The carbs of each day as seven bars, training days said in words too.
struct LifeWeekBars: View {
    let days: [FoodDay]

    private var most: Int { days.compactMap { $0.target?.carbsG }.max() ?? 0 }

    var body: some View {
        if most > 0 {
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(days) { day in column(day) }
            }
        }
    }

    @ViewBuilder
    private func column(_ day: FoodDay) -> some View {
        if let carbs = day.target?.carbsG {
            let height: CGFloat = max(6, 120 * CGFloat(carbs) / CGFloat(most))
            let session = day.training.first
            VStack(spacing: 6) {
                Text("\(carbs)").font(.system(size: 15, weight: .regular)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(LinearGradient(stops: FuelTint.carbs.stops, startPoint: .bottom, endPoint: .top))
                    .frame(height: height)
                Text(DayWords.shortWeekday(day.weekday)).font(FATypography.sans(14, .medium, relativeTo: .subheadline)).lineLimit(1).minimumScaleFactor(0.7)
                Text(session.map(DayWords.training) ?? " ").font(FATypography.sans(12, relativeTo: .caption)).foregroundStyle(HomeTheme.day.muted)
                    .lineLimit(1).minimumScaleFactor(0.6)
            }
            .foregroundStyle(HomeTheme.day.ink)
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(DayWords.weekday(day.weekday))
            .accessibilityValue(spoken(carbs, session))
        }
    }

    private func spoken(_ carbs: Int, _ session: LifeTraining?) -> String {
        let amount = String(localized: "life.week.carbs", defaultValue: "\(carbs) g of carbs")
        guard let session else { return amount }
        return amount + ", " + (session.isPractice ? DayWords.byPractice(DayWords.training(session)) : DayWords.sport(session.kind))
    }
}
