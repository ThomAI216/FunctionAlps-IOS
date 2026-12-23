import Foundation
import Observation
import UIKit
import WidgetKit

/// Today's movement, from Apple Health (the iPhone, the Apple Watch, any app that writes there) and from the wearables connected to the
/// member's account (WHOOP, Oura…): walks found in the steps, and every workout one of them recorded. It shows on the
/// member's day and ticks the walking action it answers. A walk after a meal, a long one or a hike is greeted once with a notification
/// that asks how they feel. It never changes an amount of food.
/// Apple hands steps to an app at most once an hour in the background, so the greeting can come up to an hour late.
@MainActor
@Observable
final class WalkService {
    private(set) var walks: [FoundWalk] = []

    private let wearables: WearableService
    private let members: MemberService
    private let habits: HabitsService
    private let notifications: NotificationService
    private let defaults: UserDefaults
    private var running = false

    private enum Key {
        static let meals = "fa.walks.meals"
        static let logged = "fa.walks.logged"
        static let greeted = "fa.walks.greeted"
        static let ticked = "fa.walks.ticked"
    }

    /// A walk is over once this many minutes brought no more of it, and too old to greet after three hours.
    static let settled = 10
    static let latest = 180

    init(wearables: WearableService, members: MemberService, habits: HabitsService, notifications: NotificationService, defaults: UserDefaults = .standard) {
        self.wearables = wearables
        self.members = members
        self.habits = habits
        self.notifications = notifications
        self.defaults = defaults
        wearables.onNewData = { [weak self] in await self?.refresh() }
    }

    /// The member's meals of the day, kept for the times iOS wakes the app without its screens.
    func setMeals(_ day: DialDay) {
        let meals: [WalkFinder.MealTime] = day.moments.compactMap { moment in
            guard let slot = moment.slot, FoundWalk.Meal(rawValue: slot.rawValue) != nil else { return nil }
            return WalkFinder.MealTime(meal: slot.rawValue, minute: moment.start)
        }
        guard !meals.isEmpty, meals != usual else { return }
        defaults.set(try? JSONEncoder().encode(meals), forKey: Key.meals)
        Task { await refresh() }
    }

    /// A meal logged today says when it really was: it takes the place of the usual one.
    func setLogged(_ meals: [MealLog], day: String) {
        let times = meals.compactMap { meal in
            meal.mealType.flatMap { FoundWalk.Meal(rawValue: $0.rawValue) }.map { WalkFinder.MealTime(meal: $0.rawValue, minute: YourDay.minute(of: meal.loggedAt)) }
        }
        let kept = Logged(day: day, meals: times)
        guard kept != logged else { return }
        defaults.set(try? JSONEncoder().encode(kept), forKey: Key.logged)
        Task { await refresh() }
    }

    func refresh(now: Date = Date()) async {
        guard !running else { return }
        running = true
        // iOS may have woken the app for a few seconds only.
        let work = UIApplication.shared.beginBackgroundTask(withName: "walks")
        defer {
            running = false
            if work != .invalid { UIApplication.shared.endBackgroundTask(work) }
        }
        let steps = await wearables.stepsToday(now: now)
        if wearables.isConnected, steps == nil { return }   // the phone is locked: what was found stays
        var recorded = await wearables.workoutsToday(now: now)
        if let patientId = try? await members.patientId() { recorded += await wearables.vendorActivitiesToday(patientId: patientId, now: now) }
        let found = WalkFinder.day(steps ?? [], recorded: recorded, meals: meals(on: PlanLogic.dayKey(now)))
        if found != walks { walks = found }
        let day = PlanLogic.dayKey(now)
        let minute = YourDay.minute(of: now)
        if YourDayStore.show(found, on: day) { WidgetCenter.shared.reloadTimelines(ofKind: "YourDay") }
        await tick(found, day: day)
        await greet(found, day: day, minute: minute)
    }

    /// The member signed out.
    func reset() {
        walks = []
        for key in [Key.meals, Key.logged, Key.greeted, Key.ticked] { defaults.removeObject(forKey: key) }
    }

    private struct Logged: Codable, Equatable {
        let day: String
        let meals: [WalkFinder.MealTime]
    }

    private var logged: Logged? { defaults.data(forKey: Key.logged).flatMap { try? JSONDecoder().decode(Logged.self, from: $0) } }

    private func meals(on day: String) -> [WalkFinder.MealTime] {
        let real = logged.flatMap { $0.day == day ? $0.meals : nil } ?? []
        return usual.filter { one in !real.contains { $0.meal == one.meal } } + real
    }

    private var usual: [WalkFinder.MealTime] {
        defaults.data(forKey: Key.meals).flatMap { try? JSONDecoder().decode([WalkFinder.MealTime].self, from: $0) } ?? []
    }

    /// Ticks the member's own walking action, once: taken back by hand, it stays taken back.
    private func tick(_ found: [FoundWalk], day: String) async {
        guard case .loaded(let plan) = habits.phase, plan.day == day else { return }
        let answered = found.reduce(into: Set<String>()) { $0.formUnion(WalkFinder.answers($1)) }
        let actions = HabitSlot.order.flatMap { HabitEngine.routineNow(plan, hour: HomeRoutine.hour(of: $0, now: HomeClock.hour()), band: nil, whole: true).actions }
        for habit in plan.habits {
            guard let bank = habit.habitBankId?.lowercased(), answered.contains(bank), let action = actions.first(where: { $0.id == habit.id }) else { continue }
            guard remember(day + "." + habit.id, in: Key.ticked, day: day), !action.done else { continue }
            await habits.toggle(action)
        }
    }

    private func greet(_ found: [FoundWalk], day: String, minute: Int) async {
        guard let walk = found.last(where: { $0.after != nil || $0.isLong || $0.kind == .hike }) else { return }
        let since = minute - walk.end
        guard since >= Self.settled, since <= Self.latest else { return }
        let mark = walk.after?.rawValue ?? "long"
        guard remember(day + "." + mark, in: Key.greeted, day: day) else { return }
        await notifications.walked(walk, mark: mark)
    }

    /// True the first time today.
    private func remember(_ mark: String, in key: String, day: String) -> Bool {
        let kept = (defaults.stringArray(forKey: key) ?? []).filter { $0.hasPrefix(day) }
        guard !kept.contains(mark) else { return false }
        defaults.set(kept + [mark], forKey: key)
        return true
    }
}

extension DialDay {
    /// The same day with the walks the watch counted, each in the orange of movement. One that was planned at that hour is not drawn twice.
    func adding(_ walks: [FoundWalk]) -> DialDay {
        let known = moments.filter { $0.kind == .training }
        let new: [Moment] = walks.filter { walk in
            !known.contains { $0.start < walk.end && walk.start < $0.start + $0.length }
        }.map { walk in
            Moment(kind: .training, start: walk.start, length: max(DialClock.step, walk.minutes), minutes: walk.minutes, sport: walk.onFoot && !walk.isLong ? .walk : nil, title: WalkWords.name(walk), counted: true)
        }
        return new.isEmpty ? self : DialDay(self, adding: new)
    }
}

extension YourDayStore {
    /// The walks counted since the app last wrote the day, put on the widget's own copy (iOS can wake the app without its screens).
    /// True when that changed something.
    static func show(_ walks: [FoundWalk], on day: String) -> Bool {
        guard let kept = read(), kept.date == day else { return false }
        let planned = kept.stops.filter { $0.done != true }
        let new: [YourDaySnapshot.Stop] = walks.filter { walk in
            !planned.contains { $0.kind == .move && $0.minute < walk.end && walk.start < $0.minute + $0.length }
        }.map { YourDaySnapshot.Stop(kind: .move, name: WalkWords.name($0), minute: $0.start, length: max(15, $0.minutes), done: true, art: $0.onFoot ? .walk : nil) }
        let stops = (planned + new).sorted { $0.minute < $1.minute }
        guard stops != kept.stops else { return false }
        write(YourDaySnapshot(date: kept.date, wake: kept.wake, bed: kept.bed, stops: stops, actions: kept.actions, plan: kept.plan))
        return true
    }
}
