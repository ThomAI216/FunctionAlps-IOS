import SwiftUI

/// "Food for your sport": the trainings of the week, one at a time, and what goes before, during and after each. The food
/// side comes from the server's worked-out day; this page only edits when, how long and how hard.
struct LifeSportView: View {
    @Environment(AppDependencies.self) private var dependencies
    @State private var model = LifeEditModel(parts: [.training], previews: true)
    @State private var sessions: [LifeSession] = []
    @State private var chosen: UUID?

    private var session: LifeSession? { sessions.first { $0.id == chosen } ?? sessions.first }

    /// The server's days hold a workout the practice scheduled.
    private var practicePlans: Bool { model.preview?.days.contains { $0.training.contains(where: \.isPractice) } ?? false }

    private var title: String {
        guard model.phase == .ready, let session else { return String(localized: "lifeSport.title", defaultValue: "Food for your sport") }
        return DayWords.sport(session.training.kind)
    }

    var body: some View {
        FuelScene(title: title, look: .energy) {
            if model.phase == .ready { hero }
        } sheet: {
            if model.phase == .ready {
                week
                if practicePlans {
                    LifeSourceLine(text: String(localized: "lifeSport.practice", defaultValue: "Workouts your practice schedules are added on their day by themselves."))
                }
                if let session {
                    LifeSessionEditor(session: session, change: update, remove: remove)
                    LifeSessionFood(session: session, day: model.day(weekday: session.weekday), week: model.preview, loading: model.previewing)
                    if model.previewFailed { LifePreviewFailed { model.askPreview(after: .zero) } }
                    LifeLinkRow(symbol: "clock", title: String(localized: "lifeSport.rhythm", defaultValue: "Before, after or both?"),
                                detail: String(localized: "lifeSport.rhythm.sub", defaultValue: "How your meals sit around training"), route: .foodLife(.rhythm))
                }
                LifeSaveBar(title: String(localized: "lifeSport.save", defaultValue: "Save my trainings"), model: model)
            } else {
                LifePhaseView(phase: model.phase) { Task { await load() } }
            }
        }
        .task { await load() }
        .onChange(of: model.saves) { sync() }
    }

    private func load() async {
        await model.load(dependencies)
        sync()
    }

    /// The cards keep their identity while the stored week is the one they show.
    private func sync() {
        guard LifeSession.placing(sessions, in: model.draft) != model.draft || sessions.isEmpty else { return }
        let open = session
        sessions = LifeSession.list(model.draft)
        let same = sessions.first { $0.weekday == open?.weekday && $0.training.at == open?.training.at }
        chosen = (same ?? sessions.first)?.id
    }

    // MARK: The training on the colour

    @ViewBuilder
    private var hero: some View {
        if let session {
            VStack(alignment: .leading, spacing: 8) {
                Text(when(session)).font(FATypography.sans(17, relativeTo: .body))
                FuelNumber(value: DialWords.hours(session.training.minutes).value, unit: DialWords.hours(session.training.minutes).unit, size: 72)
                FuelInstrument(kind: .grain, value: max(0.03, Double(session.training.minutes) / 300)).frame(height: 56)
                LifeSlider(label: String(localized: "lifeSport.howLong", defaultValue: "How long"), value: Double(session.training.minutes), range: 10...300, step: 5,
                           spoken: DialWords.duration(session.training.minutes), low: DialWords.duration(10), high: DialWords.duration(300)) { value in
                    var next = session
                    next.training.minutes = Int(value.rounded())
                    update(next)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 20) {
                Text(String(localized: "lifeSport.none", defaultValue: "No training in your week yet. That's fine, your meals are spread evenly."))
                    .font(FATypography.sans(17, relativeTo: .body)).lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
                FuelButton(title: String(localized: "lifeSport.add", defaultValue: "Add a training"), onDeep: true, action: add)
            }
            .padding(.top, 8)
        }
    }

    private func when(_ session: LifeSession) -> String {
        String(localized: "lifeSport.when", defaultValue: "\(DayWords.weekday(session.weekday)) at \(session.training.at)")
    }

    // MARK: The week

    @ViewBuilder
    private var week: some View {
        if !sessions.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                FuelHeading(String(localized: "home.week.title", defaultValue: "Your week"))
                FuelFlow {
                    ForEach(LifeSession.sorted(sessions)) { item in
                        FuelChip(title: "\(DayWords.shortWeekday(item.weekday)) \(item.training.at)", on: item.id == session?.id) { chosen = item.id }
                            .accessibilityLabel("\(when(item)), \(RhythmWords.session(item.training))")
                    }
                    Button(action: add) {
                        Image(systemName: "plus").font(.system(size: 16, weight: .semibold)).foregroundStyle(HomeTheme.day.green)
                            .frame(width: 44, height: 44)
                            .background(HomeTheme.day.green.opacity(0.1), in: Circle())
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(String(localized: "lifeSport.add", defaultValue: "Add a training"))
                }
                LifeSourceLine(text: model.source("training"))
            }
        }
    }

    // MARK: Changes

    private func add() {
        let busy = Set(sessions.map(\.weekday))
        let weekday = [2, 4, 6, 1, 3, 5, 7].first { !busy.contains($0) } ?? 1
        let fresh = LifeSession.usual(on: weekday)
        sessions.append(fresh)
        chosen = fresh.id
        push()
    }

    private func update(_ next: LifeSession) {
        guard let index = sessions.firstIndex(where: { $0.id == next.id }) else { return }
        sessions[index] = next
        push()
    }

    private func remove(_ gone: LifeSession) {
        sessions.removeAll { $0.id == gone.id }
        chosen = sessions.first?.id
        push()
    }

    private func push() {
        let list = sessions
        model.edit { $0 = LifeSession.placing(list, in: $0) }
    }
}

/// What, which day, when and how hard.
private struct LifeSessionEditor: View {
    let session: LifeSession
    let change: (LifeSession) -> Void
    let remove: (LifeSession) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            FuelFlow {
                ForEach(LifeTraining.Kind.allCases, id: \.self) { kind in
                    FuelChip(title: DayWords.sport(kind), on: session.training.kind == kind) { edit { $0.training.kind = kind } }
                }
            }
            WeekdayStrip(on: [session.weekday]) { weekday in edit { $0.weekday = weekday } }
            LifeSettingRow(title: String(localized: "lifeSport.starts", defaultValue: "Starts at")) {
                FuelStepper(label: String(localized: "lifeSport.starts", defaultValue: "Starts at"), value: session.training.at, less: { move(-15) }, more: { move(15) })
            }
            VStack(alignment: .leading, spacing: 10) {
                Text(String(localized: "lifeSport.effort", defaultValue: "How hard is it?")).font(FATypography.sans(17, relativeTo: .body))
                FuelFlow {
                    ForEach(LifeTraining.Effort.allCases, id: \.self) { effort in
                        FuelChip(title: DayWords.effort(effort), on: session.training.effort == effort) { edit { $0.training.effort = effort } }
                    }
                }
            }
            Button { remove(session) } label: {
                Text(String(localized: "lifeSport.remove", defaultValue: "Remove this training")).font(FATypography.sans(15, .semibold, relativeTo: .subheadline))
                    .foregroundStyle(HomeTheme.day.muted)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private func edit(_ change: (inout LifeSession) -> Void) {
        var next = session
        change(&next)
        self.change(next)
    }

    private func move(_ delta: Int) { edit { $0.training.at = RhythmClock.shift($0.training.at, by: delta) } }
}

/// Before, during, after, then what the training does to the day: all read from the server's day.
private struct LifeSessionFood: View {
    let session: LifeSession
    let day: FoodDay?
    let week: FoodDays?
    let loading: Bool

    var body: some View {
        if let day {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 22) {
                    part(RhythmWords.trainingFood(.before), before(day))
                    if let fuel = fuelDuring(day) { part(String(localized: "lifeSport.during", defaultValue: "During"), (fuel, nil)) }
                    part(RhythmWords.trainingFood(.after), after(day))
                }
                statement(day)
            }
            .opacity(loading ? 0.55 : 1)
            .animation(.easeOut(duration: 0.2), value: loading)
        } else if loading {
            FALoadingState().padding(.vertical, 24)
        }
    }

    private func part(_ name: String, _ words: (String, String?)) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 16) {
                heading(name).frame(width: 84, alignment: .leading)
                sentence(words).frame(minWidth: 180, maxWidth: .infinity, alignment: .leading)
            }
            VStack(alignment: .leading, spacing: 4) {
                heading(name)
                sentence(words)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func heading(_ name: String) -> some View {
        Text(name).font(FATypography.display(23, relativeTo: .title3)).lineLimit(1).fixedSize()
    }

    private func sentence(_ words: (String, String?)) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(words.0).font(FATypography.sans(17, relativeTo: .body))
            if let more = words.1 { Text(more).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted) }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func before(_ day: FoodDay) -> (String, String?) {
        let start = RhythmClock.minutes(session.training.at) ?? 0
        let meals = day.meals.filter { $0.role == .before }
        guard let meal = meals.last(where: { (RhythmClock.minutes($0.at) ?? 0) <= start }) ?? meals.last else {
            return (String(localized: "lifeSport.before.none", defaultValue: "Your usual meals"), nil)
        }
        return (RhythmWords.meal(meal), meal.amounts.map { String(localized: "lifeSport.carbs", defaultValue: "\($0.carbsG) g of carbs") })
    }

    private func after(_ day: FoodDay) -> (String, String?) {
        let start = RhythmClock.minutes(session.training.at) ?? 0
        let meals = day.meals.filter { $0.role == .after }
        guard let meal = meals.first(where: { (RhythmClock.minutes($0.at) ?? 0) >= start }) ?? meals.first else {
            return (String(localized: "lifeSport.after.none", defaultValue: "Your next meal, as planned"), nil)
        }
        return (RhythmWords.meal(meal), meal.amounts.map { String(localized: "lifeSport.proteinCarbs", defaultValue: "\($0.proteinG) g of protein, \($0.carbsG) g of carbs") })
    }

    private func fuelDuring(_ day: FoodDay) -> String? {
        day.notes.first { $0.code == "fuel_during" || $0.code == "water_only" }.flatMap { FoodDayCopy.text($0) }
    }

    @ViewBuilder
    private func statement(_ day: FoodDay) -> some View {
        let words = statementWords(day)
        VStack(alignment: .leading, spacing: 8) {
            FuelHeading(words.0)
            Text(words.1).font(FATypography.sans(16, relativeTo: .body)).lineSpacing(4).foregroundStyle(HomeTheme.day.ink2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private func statementWords(_ day: FoodDay) -> (String, String) {
        if let long = day.notes.first(where: { $0.code == "long_day_more" }), let text = FoodDayCopy.text(long) {
            return (String(localized: "lifeSport.more", defaultValue: "This day gets more food"), text)
        }
        if let target = day.target, let base = day.base, week?.amountsMove == true, RhythmWeekMath.differs(day) {
            let body = String(localized: "lifeSport.moved", defaultValue: "This day brings \(target.carbsG) g of carbs. Your usual day has \(base.carbsG) g.")
            if RhythmWeekMath.addsUp(week?.days ?? []) == true {
                return (String(localized: "rhythm.weekSame", defaultValue: "Your week stays the same"), body)
            }
            return (String(localized: "lifeSport.ownAmounts", defaultValue: "This day has its own amounts"), body)
        }
        let same = String(localized: "lifeSport.same", defaultValue: "Same amounts, better placed")
        if week?.amountsMove == false { return (same, FoodDayCopy.still(week?.reason)) }
        return (same, String(localized: "lifeSport.sameBody", defaultValue: "Only the timing moves."))
    }
}
