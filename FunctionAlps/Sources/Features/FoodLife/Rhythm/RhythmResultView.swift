import SwiftUI

/// The answers as a day and a week (boards RhythmDay and RhythmWeek): move the training and the server moves the meals.
struct RhythmResultView: View {
    let model: LifeEditModel
    let ask: (LifeRhythmView.Step) -> Void
    /// Nil = the first training day of the coming week.
    @State private var picked: Int?

    private var life: FoodLife { model.draft }
    private var training: [Int] { (1...7).filter { !life.day(weekday: $0).training.isEmpty } }
    private var weekday: Int { picked ?? model.preview?.days.first { !$0.training.isEmpty }?.weekday ?? training.first ?? 1 }
    private var session: LifeTraining? { life.day(weekday: weekday).training.first }
    /// The member's own session, which can be moved here, else the practice's of that date.
    private var shown: LifeTraining? { session ?? model.day(weekday: weekday)?.training.first }
    private var trains: Bool { !training.isEmpty || model.preview?.days.contains { !$0.training.isEmpty } == true }

    var body: some View {
        FuelScene(title: shown == nil ? DayWords.weekday(weekday) : String(localized: "rhythm.day.title", defaultValue: "Your training day"), look: .green) {
            hero
        } sheet: {
            if model.previewFailed { LifePreviewFailed { model.askPreview(after: .zero) } }
            RhythmFromTargets(model: model)
            if trains { around }
            if let day = model.day(weekday: weekday) {
                RhythmDayMeals(day: day)
                    .opacity(model.previewing ? 0.55 : 1)
                    .animation(.easeOut(duration: 0.2), value: model.previewing)
            } else if model.previewing {
                FALoadingState().padding(.vertical, 24)
            }
            if let week = model.preview { RhythmWeekPanel(week: week) }
            follow
            if let week = model.preview, week.amountsMove { RhythmDayPair(week: week) }
            LifeSaveBar(title: String(localized: "rhythm.use", defaultValue: "Use this rhythm"), model: model)
            answers
            practitioner
        }
    }

    // MARK: The day on the colour

    private var hero: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let shown {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    FuelNumber(value: shown.at, size: 68)
                    Text(RhythmWords.session(shown)).font(FATypography.sans(16, relativeTo: .body)).fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Text(String(localized: "rhythm.day.quiet", defaultValue: "No training, so your meals are spread evenly."))
                    .font(FATypography.sans(16, relativeTo: .body)).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
            }
            if let day = model.day(weekday: weekday) {
                RhythmDayCurve(day: day).frame(height: 128)
            }
            if let session { slider(session) }
            WeekdayStrip(on: [weekday], onDeep: true) { picked = $0 }
        }
        .padding(.top, 2)
    }

    private func slider(_ session: LifeTraining) -> some View {
        let label = String(localized: "rhythm.day.move", defaultValue: "Move your training")
        return LifeSlider(label: label, value: Double(RhythmClock.minutes(session.at) ?? 1080), range: 360...1320, step: 30,
                          spoken: session.at, low: "06:00", high: "22:00") { value in
            let at = RhythmClock.text(Int(value.rounded())), day = weekday
            guard at != session.at else { return }
            model.edit { life in
                life.editDays([day]) { if !$0.training.isEmpty { $0.training[0].at = at } }
            }
        }
    }

    // MARK: Answers on the sheet

    private var around: some View {
        VStack(alignment: .leading, spacing: 14) {
            FuelHeading(String(localized: "rhythm.likeToEat", defaultValue: "You like to eat"))
            FuelFlow {
                ForEach(TrainingFood.allCases, id: \.self) { choice in
                    FuelChip(title: RhythmWords.trainingFood(choice), on: life.trainingFood == choice) { model.edit { $0.trainingFood = choice } }
                }
            }
        }
    }

    private var withPractitioner: Bool { life.safety == .practitioner }

    private var follow: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: Binding(get: { life.followRhythm && !withPractitioner }, set: { on in model.edit { $0.followRhythm = on } })) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(String(localized: "rhythm.follow", defaultValue: "Follow my training")).font(FATypography.display(25, relativeTo: .title2))
                    Text(String(localized: "rhythm.follow.sub", defaultValue: "More carbs on training days, fewer on the others"))
                        .font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .tint(HomeTheme.day.button)
            .disabled(withPractitioner)
            if let week = model.preview, !week.amountsMove {
                LifeNoticeLine(text: FoodDayCopy.still(week.reason))
                if week.reason == "no_targets" {
                    LifeLinkRow(symbol: "slider.horizontal.3", title: String(localized: "rhythm.setTargets", defaultValue: "Set my targets"),
                                detail: String(localized: "rhythm.setTargets.sub", defaultValue: "Then the amounts can follow too"), route: .nutritionTargets)
                }
            }
        }
    }

    private var answers: some View {
        VStack(alignment: .leading, spacing: 0) {
            FuelHeading(String(localized: "rhythm.answers", defaultValue: "Your answers")).padding(.bottom, 8)
            row(String(localized: "rhythm.answers.meals", defaultValue: "When you eat"), .meals)
            PaneDivider()
            row(String(localized: "rhythm.answers.training", defaultValue: "When you train"), .training)
            PaneDivider()
            row(String(localized: "lifeSport.rhythm", defaultValue: "Before, after or both?"), .around)
        }
    }

    /// The brake: the meal times still follow the week, the amounts wait.
    private var practitioner: some View {
        Toggle(isOn: Binding(get: { withPractitioner }, set: { on in model.edit { $0.practitionerFirst(on) } })) {
            VStack(alignment: .leading, spacing: 3) {
                Text(String(localized: "rhythm.practitionerFirst", defaultValue: "My practitioner looks at my changes first"))
                    .font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink2)
                if withPractitioner {
                    Text(String(localized: "rhythm.safety.yes.sub", defaultValue: "Only your meal times follow your week"))
                        .font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .tint(HomeTheme.day.button)
        .frame(minHeight: 56)
    }

    private func row(_ title: String, _ step: LifeRhythmView.Step) -> some View {
        Button { ask(step) } label: {
            HStack {
                Text(title).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(HomeTheme.day.muted).accessibilityHidden(true)
            }
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// The meals and the training in the order of the day, then what the server moved.
struct RhythmDayMeals: View {
    let day: FoodDay

    private enum Item: Identifiable {
        case meal(FoodDayMeal)
        case training(Int, LifeTraining)

        var id: String {
            switch self {
            case .meal(let meal): "meal-" + meal.id
            case .training(let index, let session): "training-\(index)-" + session.id
            }
        }

        var at: String {
            switch self {
            case .meal(let meal): meal.at
            case .training(_, let session): session.at
            }
        }
    }

    private var items: [Item] {
        let meals: [Item] = day.meals.map { .meal($0) }
        let sessions: [Item] = day.training.enumerated().map { .training($0.offset, $0.element) }
        // A meal after midnight still ends the day.
        return (meals + sessions).sorted { sinceWaking($0.at) < sinceWaking($1.at) }
    }

    private func sinceWaking(_ at: String) -> Int { RhythmClock.span(from: day.wake, to: at) ?? 0 }

    private var names: [String: String] {
        let list = day.meals.sorted { sinceWaking($0.at) < sinceWaking($1.at) }
        return Dictionary(zip(list.map(\.id), RhythmWords.meals(list.map { ($0.slot, $0.at) }))) { first, _ in first }
    }

    private var moved: [String] { day.notes.compactMap { (note: FoodDayNote) -> String? in FoodDayCopy.text(note) } }

    var body: some View {
        let names = self.names
        return VStack(alignment: .leading, spacing: 28) {
            VStack(alignment: .leading, spacing: 20) {
                ForEach(items) { item in
                    switch item {
                    case .meal(let meal): mealRow(meal, names[meal.id] ?? DayWords.meal(meal.slot))
                    case .training(_, let session): trainingRow(session)
                    }
                }
            }
            if !moved.isEmpty || day.target != nil { words }
        }
    }

    private func trainingRow(_ session: LifeTraining) -> some View {
        HStack(spacing: 16) {
            Text(session.at).font(.system(size: 28, weight: .light)).monospacedDigit()
            VStack(alignment: .leading, spacing: 2) {
                Text(RhythmWords.session(session)).font(FATypography.sans(16, relativeTo: .body))
                if session.isPractice { Text(DayWords.fromPractice).font(FATypography.sans(14, relativeTo: .subheadline)).opacity(0.9) }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .fuelGroundCard(.green, padding: 18, radius: 30)
        .accessibilityElement(children: .combine)
    }

    private func mealRow(_ meal: FoodDayMeal, _ name: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                Text(meal.at).font(.system(size: 28, weight: .light)).monospacedDigit()
                Text(name).font(FATypography.sans(17, relativeTo: .body))
                Spacer(minLength: 8)
                if let role = meal.role {
                    Text(roleWords(role)).font(FATypography.sans(14, .semibold, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.green)
                }
            }
            if let amounts = meal.amounts {
                HStack(spacing: 18) {
                    amount("protein", amounts.proteinG, of: day.target?.proteinG)
                    amount("carbs", amounts.carbsG, of: day.target?.carbsG)
                }
            }
        }
        .foregroundStyle(HomeTheme.day.ink)
        .accessibilityElement(children: .combine)
    }

    private func roleWords(_ role: FoodDayMeal.Role) -> String {
        switch role {
        case .before: String(localized: "rhythm.role.before", defaultValue: "Before training")
        case .after: String(localized: "rhythm.role.after", defaultValue: "After training")
        }
    }

    private func amount(_ key: String, _ grams: Int, of total: Int?) -> some View {
        let whole = Double(max(1, total ?? grams))
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(MacroPageStyle.name(key)).foregroundStyle(HomeTheme.day.muted)
                Spacer(minLength: 4)
                Text("\(grams) g").monospacedDigit()
            }
            .font(FATypography.sans(14, relativeTo: .subheadline))
            FuelLine(fraction: Double(grams) / whole, tint: FuelTint(macroKey: key), height: 5, onDeep: false)
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 12) {
            FuelHeading(String(localized: "rhythm.moved", defaultValue: "What this day looks like"))
            ForEach(moved, id: \.self) { LifeNoticeLine(text: $0) }
            if let target = day.target {
                Text(String(localized: "rhythm.dayTotal", defaultValue: "The day comes to \(target.kcal) kcal, with \(target.proteinG) g of protein."))
                    .font(FATypography.sans(16, relativeTo: .body)).lineSpacing(3).foregroundStyle(HomeTheme.day.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// The week in carbs, one bar a day: the training days are filled and named under the bars.
struct RhythmWeekPanel: View {
    let week: FoodDays
    @ScaledMetric(relativeTo: .body) private var barWidth: CGFloat = 32

    private var days: [FoodDay] { week.days.sorted { $0.weekday < $1.weekday } }
    private var most: Int { max(1, days.compactMap { $0.target?.carbsG }.max() ?? 1) }

    var body: some View {
        // Without amounts for every day there is no week to draw.
        if days.count == 7, days.allSatisfy({ $0.target != nil }) {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(String(localized: "rhythm.week.title", defaultValue: "Your week in carbs")).font(FATypography.display(25, relativeTo: .title2))
                        .accessibilityAddTraits(.isHeader)
                    Text(lead).font(FATypography.sans(15, relativeTo: .subheadline)).fixedSize(horizontal: false, vertical: true)
                }
                HStack(alignment: .bottom, spacing: 6) {
                    ForEach(days) { day in bar(day) }
                }
            }
            .fuelGroundCard(.carbs, padding: 22)
        }
    }

    private var lead: String {
        if !week.amountsMove { return String(localized: "rhythm.week.same", defaultValue: "The same amounts every day") }
        if RhythmWeekMath.addsUp(week.days) == true { return String(localized: "rhythm.week.adds", defaultValue: "More on training days, and your week stays the same") }
        return String(localized: "rhythm.week.more", defaultValue: "More on training days")
    }

    private func bar(_ day: FoodDay) -> some View {
        let grams: Int = day.target?.carbsG ?? 0
        let trains = !day.training.isEmpty
        let height: CGFloat = 120 * CGFloat(grams) / CGFloat(most)
        return VStack(spacing: 6) {
            Text("\(grams)").font(FATypography.sans(13, .medium, relativeTo: .footnote)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
            Capsule().fill(Color.white.opacity(trains ? 1 : 0.35)).frame(maxWidth: barWidth).frame(height: max(16, height))
            Text(RhythmWords.weekdayLetter(day.weekday)).font(FATypography.sans(14, trains ? .bold : .regular, relativeTo: .subheadline))
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(DayWords.weekday(day.weekday) + (trains ? ", " + String(localized: "rhythm.training.day", defaultValue: "Training day") : ""))
        .accessibilityValue(String(localized: "lifeSport.carbs", defaultValue: "\(grams) g of carbs"))
    }
}

/// A training day beside another day, in the server's numbers.
struct RhythmDayPair: View {
    let week: FoodDays

    var body: some View {
        let days = week.days.sorted { $0.weekday < $1.weekday }
        if let trained = days.first(where: { !$0.training.isEmpty && $0.target != nil }), let other = days.first(where: { $0.training.isEmpty && $0.target != nil }) {
            HStack(alignment: .top, spacing: 20) {
                column(trained, String(localized: "rhythm.training.day", defaultValue: "Training day"))
                column(other, String(localized: "rhythm.otherDay", defaultValue: "Other day"))
            }
        }
    }

    @ViewBuilder
    private func column(_ day: FoodDay, _ kind: String) -> some View {
        if let target = day.target {
            VStack(alignment: .leading, spacing: 4) {
                Text(kind).font(FATypography.sans(16, relativeTo: .body))
                Text(DayWords.weekday(day.weekday)).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                FuelNumber(value: "\(target.kcal)", unit: "kcal", size: 38)
                line("carbs", target.carbsG)
                line("protein", target.proteinG)
                line("fat", target.fatG)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        }
    }

    private func line(_ key: String, _ grams: Int) -> some View {
        Text("\(MacroPageStyle.name(key)) \(grams) g").font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink2)
    }
}
