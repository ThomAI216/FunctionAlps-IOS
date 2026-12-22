import SwiftUI

/// One thing Orbi understood. A tap opens it to put it right by hand, or to say it again.
struct LifeTalkLine: View {
    let topic: LifeTopic
    let flow: LifeTalkFlow
    let open: Bool
    let toggle: () -> Void
    let change: (FoodLife) -> Void
    let again: () -> Void

    private var life: FoodLife { flow.life }
    /// The days the words were about; the day on the dial when they named none.
    private var days: [Int] { flow.days[topic] ?? [flow.weekday] }
    private var reference: Int { days.contains(flow.weekday) ? flow.weekday : (days.first ?? flow.weekday) }
    private var day: LifeDay { life.day(weekday: reference) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button(action: toggle) { label }.buttonStyle(.plain)
                .accessibilityHint(open ? "" : String(localized: "life.talk.a11y.fix", defaultValue: "Opens it to put it right"))
            if open {
                fix
                FuelChip(title: String(localized: "life.talk.again", defaultValue: "Say it again"), action: again)
                    .padding(.bottom, 12)
            }
        }
        .disabled(flow.busy)
    }

    private var label: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(LifeSummary.title(topic)).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                Text(value).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                if let when { Text(when).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted) }
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: open ? "chevron.up" : "pencil").font(.system(size: 15, weight: .medium)).foregroundStyle(HomeTheme.day.green).accessibilityHidden(true)
        }
        .frame(minHeight: 60)
        .contentShape(Rectangle())
    }

    private var value: String { LifeSummary.line(topic, life, weekday: reference) ?? LifeSummary.notTold }

    /// Only times differ from day to day here: work and training already name their days.
    private var when: String? {
        guard topic == .sleep || topic == .meals, let days = flow.days[topic] else { return nil }
        return DayWords.weekdays(days)
    }

    // MARK: By hand

    @ViewBuilder
    private var fix: some View {
        switch topic {
        case .sleep: times([.bed, .wake])
        case .work: work
        case .meals: times(day.meals.indices.map { LifeDayPart.meal($0) })
        case .training: training
        case .household: household
        case .kitchen: kitchen
        case .cooking: cooking
        case .budget: budget
        case .coffee: coffee
        }
    }

    private func times(_ parts: [LifeDayPart]) -> some View {
        VStack(spacing: 8) {
            ForEach(parts, id: \.self) { part in time(part) }
        }
    }

    @ViewBuilder
    private func time(_ part: LifeDayPart) -> some View {
        if let minute = LifeDayEdit.minute(of: part, in: day) {
            let name = LifeDayNames.name(part, in: day)
            LifeSettingRow(title: name) {
                FuelStepper(label: name, value: DialClock.text(minute), less: { move(part, minute - DialClock.step) }, more: { move(part, minute + DialClock.step) })
            }
        }
    }

    private func move(_ part: LifeDayPart, _ minute: Int) {
        change(LifeTalkEdit.move(part, to: minute, reference: reference, days: days, in: life))
    }

    private var work: some View {
        VStack(alignment: .leading, spacing: 10) {
            FuelFlow {
                ForEach(LifeWork.Kind.allCases, id: \.self) { kind in
                    FuelChip(title: DayWords.work(kind), on: day.work?.kind == kind) { setWork(kind) }
                }
            }
            times([.workStart, .workEnd])
        }
    }

    private func setWork(_ kind: LifeWork.Kind) {
        var next = life
        for weekday in days { next = LifeDayEdit.setWork(kind, weekday: weekday, in: next) }
        change(next)
    }

    private var training: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(day.training.indices, id: \.self) { i in
                time(.training(i))
                FuelChip(title: String(localized: "life.talk.remove", defaultValue: "Not this one")) {
                    change(LifeTalkEdit.remove(.training(i), reference: reference, days: days, in: life))
                }
            }
        }
    }

    private var household: some View {
        let home = life.household ?? .usual(adults: 1, children: 0)
        return VStack(spacing: 8) {
            count(String(localized: "lifeHouse.adults", defaultValue: "Adults"), String(home.adults), home.adults, 1...12, by: 1) { value in
                update { $0.household = .usual(adults: value, children: home.children) }
            }
            count(String(localized: "lifeHouse.children", defaultValue: "Children"), String(home.children), home.children, 0...12, by: 1) { value in
                update { $0.household = .usual(adults: home.adults, children: value) }
            }
        }
    }

    private var kitchen: some View {
        FuelFlow {
            thing(String(localized: "lifeWork.fridge", defaultValue: "Fridge"), \.fridge)
            thing(String(localized: "lifeWork.microwave", defaultValue: "Microwave"), \.microwave)
            thing(DayWords.place(.canteen), \.canteen)
            thing(String(localized: "lifeWork.restaurants", defaultValue: "Restaurants nearby"), \.restaurants)
        }
    }

    private func thing(_ title: String, _ key: WritableKeyPath<WorkKitchen, Bool>) -> some View {
        let now = life.kitchen ?? WorkKitchen(fridge: false, microwave: false, canteen: false, restaurants: false)
        return FuelChip(title: title, on: now[keyPath: key]) {
            var next = now
            next[keyPath: key].toggle()
            update { $0.kitchen = next }
        }
    }

    private var cooking: some View {
        let now = life.cooking ?? CookingTime(weekdayMinutes: 30, weekendMinutes: 30, prepWeekday: nil, prepMinutes: nil)
        return VStack(spacing: 8) {
            count(String(localized: "lifeHouse.weekdays", defaultValue: "On weekdays"), DialWords.duration(now.weekdayMinutes), now.weekdayMinutes, 5...180, by: 5) { value in
                var next = now
                next.weekdayMinutes = value
                update { $0.cooking = next }
            }
            count(String(localized: "lifeHouse.weekends", defaultValue: "At the weekend"), DialWords.duration(now.weekendMinutes), now.weekendMinutes, 5...180, by: 5) { value in
                var next = now
                next.weekendMinutes = value
                update { $0.cooking = next }
            }
        }
    }

    private var budget: some View {
        let now = life.budget?.weeklyChf ?? 150
        return count(String(localized: "life.talk.perWeek", defaultValue: "A week"), "\(now) CHF", now, 10...2000, by: 10) { value in
            update { $0.budget = FoodBudgetGoal(weeklyChf: value) }
        }
    }

    private var coffee: some View {
        let now = DialClock.minutes(life.lastCoffee) ?? 840
        let name = String(localized: "life.day.lastCoffee", defaultValue: "Last coffee")
        return LifeSettingRow(title: name) {
            FuelStepper(label: name, value: DialClock.text(now), less: { update { $0.lastCoffee = DialClock.text(now - DialClock.step) } }, more: { update { $0.lastCoffee = DialClock.text(now + DialClock.step) } })
        }
    }

    private func count(_ name: String, _ shown: String, _ value: Int, _ range: ClosedRange<Int>, by step: Int, _ apply: @escaping (Int) -> Void) -> some View {
        LifeSettingRow(title: name) {
            FuelStepper(label: name, value: shown, canLess: value > range.lowerBound, canMore: value < range.upperBound,
                        less: { apply(max(range.lowerBound, value - step)) }, more: { apply(min(range.upperBound, value + step)) })
        }
    }

    private func update(_ edit: (inout FoodLife) -> Void) {
        var next = life
        edit(&next)
        change(next)
    }
}
