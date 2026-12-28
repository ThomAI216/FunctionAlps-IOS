import Foundation
import WidgetKit

/// Hands the member's day to the widget: what the app already holds, never a read of its own.
@MainActor
enum YourDayWriter {
    static func write(_ dependencies: AppDependencies) {
        let life = dependencies.foodLife
        guard life.read != nil else { return }   // nothing read yet: what the widget has stays
        guard YourDay.told(life.read) else { return clear() }
        let date = PlanLogic.dayKey(Date())
        let planned = YourDay.dial(read: life.read, today: life.days[date], weekday: YourDay.weekday(date))
        dependencies.walks.setMeals(planned)
        let day = YourDay.live(dependencies, date: date, minute: HomeClock.minuteOfDay())
        guard let made = snapshot(day, usual: planned, actions: HomeRows.dots(dependencies, day: day), arts: arts(dependencies), plan: plan(dependencies, today: date), date: date) else { return }
        guard made != YourDayStore.read() else { return }
        YourDayStore.write(made)
        YourDayKind.all.forEach { WidgetCenter.shared.reloadTimelines(ofKind: $0) }
    }

    /// The member signed out: nothing of them stays on the phone's screen.
    static func clear() {
        YourDayStore.clear()
        YourDayKind.all.forEach { WidgetCenter.shared.reloadTimelines(ofKind: $0) }
    }

    /// Which drawing belongs to each action.
    private static func arts(_ dependencies: AppDependencies) -> [String: YourDaySnapshot.Art] {
        let rows = HomeRows.own(dependencies, hour: HomeClock.hour(), showsTrack: true, showsRoutine: true, whole: true)
        return Dictionary(rows.compactMap { row in art(row.look).map { (row.id, $0) } }, uniquingKeysWith: { first, _ in first })
    }

    nonisolated static func art(_ look: HomeActionLook) -> YourDaySnapshot.Art? {
        switch look {
        case .light: .sun
        case .breath: .breath
        case .mind, .writing, .reading: .mind
        case .movement, .strength: .move
        case .food, .water: .food
        case .night: .sleep
        case .checkin, .other: nil
        }
    }

    /// The programme the member is in, when the app has read it.
    private static func plan(_ dependencies: AppDependencies, today: String) -> YourDaySnapshot.Plan? {
        guard let raw = dependencies.clientPlan.plan, let programme = ClientCarePlanLogic.leadProgramme(raw), programme.isActive else { return nil }
        let title = programme.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !title.isEmpty else { return nil }
        return YourDaySnapshot.Plan(title: title, week: ClientCarePlanLogic.week(of: programme, today: today))
    }

    /// Nil without a night: a day needs its two ends.
    /// `usual`: the day as it was planned, for the next one.
    nonisolated static func snapshot(_ day: DialDay, usual: DialDay? = nil, actions: [DialAction], arts: [String: YourDaySnapshot.Art] = [:], plan: YourDaySnapshot.Plan? = nil, date: String) -> YourDaySnapshot? {
        guard let wake = day.wake, let bed = day.bed, wake != bed else { return nil }
        let list: [YourDaySnapshot.Action] = actions.filter { !$0.name.isEmpty }.map { action in
            YourDaySnapshot.Action(id: action.id, name: action.name, minute: DialClock.wrap(Int((action.hour * 60).rounded())), timed: action.timed, done: action.done, art: arts[action.id])
        }
        var next: YourDaySnapshot.Usual?
        if let usual, let up = usual.wake, let down = usual.bed, up != down { next = .init(wake: up, bed: down, stops: usual.moments.compactMap(stop)) }
        var night = day.night
        night?.reached = nil   // the widget has its own clock
        return YourDaySnapshot(date: date, wake: wake, bed: bed, stops: day.moments.compactMap(stop), actions: list, plan: plan, night: night, usual: next)
    }

    nonisolated private static func stop(_ moment: DialDay.Moment) -> YourDaySnapshot.Stop? {
        guard let drawn = kind(moment.kind) else { return nil }
        return YourDaySnapshot.Stop(kind: drawn, name: moment.title ?? DialWords.name(moment), minute: moment.start, length: moment.length, done: moment.counted ? true : nil,
                                    art: DialIcons.symbol(moment) == "figure.walk" ? .walk : nil, open: moment.kind == .meal && !moment.counted ? MealTruth.grace : nil)
    }

    nonisolated private static func kind(_ kind: DialKind) -> YourDaySnapshot.Kind? {
        switch kind {
        case .meal: .meal
        case .training: .move
        case .calm: .calm
        case .writing: .writing
        case .sleep, .awake, .work, .digesting: nil
        }
    }
}
