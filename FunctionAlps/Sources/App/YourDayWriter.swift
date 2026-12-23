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
        let day = planned.adding(dependencies.walks.walks)
        guard let made = snapshot(day, actions: HomeRows.dots(dependencies), arts: arts(dependencies), plan: plan(dependencies, today: date), date: date) else { return }
        guard made != YourDayStore.read() else { return }
        YourDayStore.write(made)
        WidgetCenter.shared.reloadTimelines(ofKind: "YourDay")
    }

    /// The member signed out: nothing of them stays on the phone's screen.
    static func clear() {
        YourDayStore.clear()
        WidgetCenter.shared.reloadTimelines(ofKind: "YourDay")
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
    nonisolated static func snapshot(_ day: DialDay, actions: [DialAction], arts: [String: YourDaySnapshot.Art] = [:], plan: YourDaySnapshot.Plan? = nil, date: String) -> YourDaySnapshot? {
        guard let wake = day.wake, let bed = day.bed, wake != bed else { return nil }
        let stops: [YourDaySnapshot.Stop] = day.moments.compactMap { moment in
            guard let drawn = Self.kind(moment.kind) else { return nil }
            return YourDaySnapshot.Stop(kind: drawn, name: moment.title ?? DialWords.name(moment), minute: moment.start, length: moment.length, done: moment.counted ? true : nil,
                                        art: DialIcons.symbol(moment) == "figure.walk" ? .walk : nil)
        }
        let list: [YourDaySnapshot.Action] = actions.filter { !$0.name.isEmpty }.map { action in
            YourDaySnapshot.Action(id: action.id, name: action.name, minute: DialClock.wrap(Int((action.hour * 60).rounded())), timed: action.timed, done: action.done, art: arts[action.id])
        }
        return YourDaySnapshot(date: date, wake: wake, bed: bed, stops: stops, actions: list, plan: plan)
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
