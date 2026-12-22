import SwiftUI

/// "Where do you eat on workdays?": office, home or off for each day, the hours, what there is to eat with at work, and the
/// lunch each day gets from it (the lunch's `place`, which the plan reads).
struct LifeWorkView: View {
    @Environment(AppDependencies.self) private var dependencies
    @State private var model = LifeEditModel(parts: [.work, .kitchen, .places])
    @State private var weekend = false
    @State private var perDay = false

    private var life: FoodLife { model.draft }
    private var weekdays: [Int] { weekend || life.day(weekday: 6).works || life.day(weekday: 7).works ? Array(1...7) : Array(1...5) }
    private var working: [Int] { (1...7).filter { life.day(weekday: $0).works } }

    var body: some View {
        OrbiAskPage(title: String(localized: "lifeWork.title", defaultValue: "Where do you eat on workdays?"),
                    subtitle: String(localized: "lifeWork.subtitle", defaultValue: "Tell me where you are, and I plan a lunch that works there.")) {
            if model.phase == .ready {
                days
                if !working.isEmpty { hours }
                if !LunchPlan.officeDays(life).isEmpty { kitchen }
                lunches
                LifeSaveBar(title: String(localized: "lifeWork.save", defaultValue: "Save my work week"), model: model)
            } else {
                LifePhaseView(phase: model.phase) { Task { await model.load(dependencies) } }
            }
        }
        .task {
            await model.load(dependencies)
            perDay = !sameHours
        }
    }

    // MARK: Where

    private var days: some View {
        VStack(alignment: .leading, spacing: 10) {
            LifeSourceLine(text: model.source("work"))
            ForEach(weekdays, id: \.self) { weekday in
                LifeWorkDayRow(weekday: weekday, kind: life.day(weekday: weekday).work?.kind) { setKind($0, on: weekday) }
            }
            if weekdays.count == 5 {
                Button { weekend = true } label: {
                    Text(String(localized: "lifeWork.weekend", defaultValue: "I work at the weekend too"))
                        .font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.green)
                        .frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func setKind(_ kind: LifeWork.Kind, on weekday: Int) {
        guard life.day(weekday: weekday).work?.kind != kind else { return }
        // A new working day starts with the hours of the others.
        let like = working.lazy.compactMap { life.day(weekday: $0).work }.first
        model.edit { life in
            life.editDays([weekday]) { day in
                if kind == .off {
                    day.work = LifeWork(kind: .off, start: nil, end: nil)
                } else {
                    day.work = LifeWork(kind: kind, start: day.work?.start ?? like?.start ?? "08:30", end: day.work?.end ?? like?.end ?? "17:30")
                }
            }
            life = LunchPlan.placing(life, weekdays: [weekday])
        }
    }

    // MARK: When

    private var sameHours: Bool {
        let all = working.compactMap { life.day(weekday: $0).work }
        return Set(all.map { "\($0.start ?? "")-\($0.end ?? "")" }).count <= 1
    }

    private var hours: some View {
        VStack(alignment: .leading, spacing: 14) {
            FuelHeading(String(localized: "lifeWork.hours", defaultValue: "Your hours"))
            if perDay {
                ForEach(working, id: \.self) { weekday in
                    LifeHoursRow(title: DayWords.weekday(weekday), work: life.day(weekday: weekday).work) { setHours($0, $1, on: [weekday]) }
                }
            } else {
                LifeHoursRow(title: DayWords.weekdays(working), work: working.first.flatMap { life.day(weekday: $0).work }) { setHours($0, $1, on: working) }
            }
            Toggle(isOn: Binding(get: { perDay }, set: { setPerDay($0) })) {
                Text(String(localized: "lifeWork.perDay", defaultValue: "Different hours each day")).font(FATypography.sans(16, relativeTo: .body))
            }
            .tint(HomeTheme.day.button)
            .frame(minHeight: 44)
        }
    }

    private func setPerDay(_ on: Bool) {
        perDay = on
        // Back to one line: every working day takes the first one's hours.
        guard !on, let first = working.first, let work = life.day(weekday: first).work, let start = work.start, let end = work.end else { return }
        setHours(start, end, on: working)
    }

    private func setHours(_ start: String, _ end: String, on weekdays: [Int]) {
        model.edit { life in
            life.editDays(weekdays) { day in
                guard let kind = day.work?.kind else { return }
                day.work = LifeWork(kind: kind, start: start, end: end)
            }
        }
    }

    // MARK: With what

    private var kitchen: some View {
        VStack(alignment: .leading, spacing: 14) {
            FuelHeading(String(localized: "lifeWork.kitchen", defaultValue: "What is there at work?"))
            FuelFlow {
                chip(String(localized: "lifeWork.fridge", defaultValue: "Fridge"), \.fridge)
                chip(String(localized: "lifeWork.microwave", defaultValue: "Microwave"), \.microwave)
                chip(DayWords.place(.canteen), \.canteen)
                chip(String(localized: "lifeWork.restaurants", defaultValue: "Restaurants nearby"), \.restaurants)
            }
        }
    }

    private func chip(_ title: String, _ key: WritableKeyPath<WorkKitchen, Bool>) -> some View {
        let on = (life.kitchen ?? LunchPlan.nothing)[keyPath: key]
        return FuelChip(title: title, on: on) {
            model.edit { life in
                var kitchen = life.kitchen ?? LunchPlan.nothing
                kitchen[keyPath: key].toggle()
                life.kitchen = kitchen
                // A microwave changes how the lunchbox is eaten, not where.
                if key != \WorkKitchen.microwave { life = LunchPlan.placing(life) }
            }
        }
    }

    // MARK: So

    private var lunches: some View {
        VStack(alignment: .leading, spacing: 18) {
            FuelHeading(String(localized: "lifeWork.plan", defaultValue: "So I plan"))
            if working.isEmpty {
                LifeFreeWeekLine()
            } else {
                ForEach(LifeMeal.Place.allCases, id: \.self) { place in
                    let on = working.filter { (life.day(weekday: $0).place(of: .lunch) ?? .home) == place }
                    if !on.isEmpty { LifeLunchRow(place: place, kitchen: life.kitchen ?? LunchPlan.nothing, days: DayWords.weekdays(on)) }
                }
                FuelDisclosure(title: String(localized: "lifeWork.changeLunch", defaultValue: "Change a lunch")) {
                    VStack(spacing: 4) {
                        ForEach(working, id: \.self) { weekday in lunchPicker(weekday) }
                    }
                }
            }
        }
    }

    private func lunchPicker(_ weekday: Int) -> some View {
        let chosen = life.day(weekday: weekday).place(of: .lunch) ?? .home
        return LifeSettingRow(title: DayWords.weekday(weekday)) {
            Picker(DayWords.weekday(weekday), selection: Binding(get: { chosen }, set: { setLunch($0, on: weekday) })) {
                ForEach(LifeMeal.Place.allCases, id: \.self) { place in Text(DayWords.place(place)).tag(place) }
            }
            .pickerStyle(.menu)
            .tint(HomeTheme.day.green)
            .frame(minHeight: 44)
        }
    }

    private func setLunch(_ place: LifeMeal.Place, on weekday: Int) {
        model.edit { life in
            life.editDays([weekday]) { day in day.meals = day.meals.map { $0.slot == .lunch ? $0.placed(place) : $0 } }
        }
    }
}

/// One day: office, home or off.
private struct LifeWorkDayRow: View {
    let weekday: Int
    let kind: LifeWork.Kind?
    let choose: (LifeWork.Kind) -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                title.frame(minWidth: 92, maxWidth: .infinity, alignment: .leading)
                choices
            }
            VStack(alignment: .leading, spacing: 6) {
                title
                FuelFlow(spacing: 6) { ForEach(LifeWork.Kind.allCases, id: \.self) { option in chip(option) } }
            }
        }
    }

    private var title: some View { Text(DayWords.weekday(weekday)).font(FATypography.sans(17, relativeTo: .body)).fixedSize() }

    private var choices: some View {
        HStack(spacing: 6) { ForEach(LifeWork.Kind.allCases, id: \.self) { option in chip(option) } }
    }

    /// Short names: three of them stand beside the day.
    private func name(_ option: LifeWork.Kind) -> String {
        option == .off ? String(localized: "lifeWork.off", defaultValue: "Off") : DayWords.work(option)
    }

    private func chip(_ option: LifeWork.Kind) -> some View {
        FuelChip(title: name(option), on: kind == option, oneLine: true) { choose(option) }
            .accessibilityLabel("\(DayWords.weekday(weekday)), \(name(option))")
    }
}

/// Start and end of work, a quarter of an hour at a time.
private struct LifeHoursRow: View {
    let title: String
    let work: LifeWork?
    let change: (String, String) -> Void

    var body: some View {
        let start = work?.start ?? "08:30", end = work?.end ?? "17:30"
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.green)
            row(String(localized: "lifeWork.from", defaultValue: "From"), start) { change(RhythmClock.shift(start, by: $0), end) }
            row(String(localized: "lifeWork.to", defaultValue: "To"), end) { change(start, RhythmClock.shift(end, by: $0)) }
        }
    }

    private func row(_ label: String, _ value: String, _ step: @escaping (Int) -> Void) -> some View {
        LifeSettingRow(title: label) {
            FuelStepper(label: "\(title), \(label)", value: value, less: { step(-15) }, more: { step(15) })
        }
    }
}

/// What a lunch becomes, and on which days.
private struct LifeLunchRow: View {
    let place: LifeMeal.Place
    let kitchen: WorkKitchen
    let days: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Image(systemName: symbol).font(.system(size: 17, weight: .medium)).foregroundStyle(HomeTheme.day.green).frame(width: 28).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(line).font(FATypography.sans(17, relativeTo: .body))
                Text(days).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private var symbol: String {
        switch place {
        case .home: "house"
        case .lunchbox: "takeoutbag.and.cup.and.straw"
        case .canteen: "tray"
        case .restaurant: "fork.knife"
        }
    }

    private var line: String {
        switch place {
        case .home: String(localized: "lifeWork.lunch.home", defaultValue: "Cooked fresh at home")
        case .canteen: String(localized: "lifeWork.lunch.canteen", defaultValue: "The canteen, and I help you choose")
        case .restaurant: String(localized: "lifeWork.lunch.restaurant", defaultValue: "Something nearby, and I help you choose")
        case .lunchbox:
            if kitchen.microwave { String(localized: "lifeWork.lunch.warm", defaultValue: "A lunchbox, warm or cold") }
            else if kitchen.fridge { String(localized: "lifeWork.lunch.cold", defaultValue: "A cold lunchbox") }
            else { String(localized: "lifeWork.lunch.bag", defaultValue: "A lunch that travels in a cool bag") }
        }
    }
}

private struct LifeFreeWeekLine: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(String(localized: "lifeWork.free", defaultValue: "A free week")).font(FATypography.sans(17, relativeTo: .body))
            Text(String(localized: "lifeWork.free.sub", defaultValue: "Lunch follows your day")).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
        }
        .accessibilityElement(children: .combine)
    }
}
