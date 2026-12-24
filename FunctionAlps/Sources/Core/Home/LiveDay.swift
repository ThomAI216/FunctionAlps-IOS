import Foundation

/// What is known of this one day, beside the plan of it: last night, what was eaten, what was trained.
struct DayFacts: Equatable, Sendable {
    struct Meal: Equatable, Sendable, Identifiable {
        let id: String
        /// Nil = the log does not say which meal it was.
        let slot: LifeMeal.Slot?
        let minute: Int
        /// Minutes until it is digested, from the server's estimate; 0 = nothing to digest (a black coffee). Nil = no estimate.
        var digests: Int? = nil
    }

    struct Workout: Equatable, Sendable {
        /// Nil = done, at an hour nobody said.
        var minute: Int?
        var minutes: Int?
        let title: String
        var sport: LifeTraining.Kind?
    }

    /// "yyyy-MM-dd": facts belong to their day only.
    var day = ""
    var told: [LastNight.Word] = []
    var device: LastNight.Word?
    var meals: [Meal] = []
    var workouts: [Workout] = []

    func on(_ date: String) -> DayFacts { day == date ? self : DayFacts(day: date) }
}

/// The day as it really goes (owner, 2026-12-24: "the thing needs to adapt to what I am doing"): the member's plan of it, corrected by what
/// is known. Last night stands where it was, what happened at its real hour, what is still to come as ahead. A meal whose hour is over
/// without having been logged leaves nothing (`MealTruth`); anything else leaves a trace that claims nothing. Pure.
enum LiveDay {
    /// Something of the plan the member ticked as an action.
    struct Tick: Equatable, Sendable {
        let kind: DialKind
        let minute: Int
    }

    /// A session found this long before or after its planned hour is still that session.
    static let sameSession = 240

    /// `usual`: the usual day, when today was changed by hand; what only today has, was put there by the member and counts as told once
    /// its hour has come. `now`: minutes after midnight.
    static func day(_ planned: DialDay, facts: DayFacts, walks: [FoundWalk] = [], ticks: [Tick] = [], usual: DialDay? = nil, now: Int) -> DialDay {
        var rhythm: (bed: Int, wake: Int)?
        if let bed = planned.bed, let wake = planned.wake { rhythm = (bed, wake) }
        let last = LastNight.pick(told: facts.told, device: facts.device, usual: rhythm)
        let night = last.map { NightRing(start: $0.bed, end: $0.wake, bed: planned.bed ?? $0.bed).at(now) }

        let list = follow(planned.moments, from: planned.wake, to: last?.wake)
        let up = last?.wake ?? planned.wake
        var others = list.filter { $0.kind != .meal }
        for i in others.indices where happened(others[i], ticks: ticks, usual: usual, now: now) { others[i].counted = true }
        for workout in facts.workouts { take(workout, into: &others) }
        for walk in walks { take(walk, into: &others) }
        // Counted from waking: before it, the whole day is still ahead.
        let gone = DialMath.passed(now: now, wake: up, bed: planned.bed)
        for i in others.indices where !others[i].counted {
            others[i].passed = gone > DialClock.span(from: up ?? 0, to: others[i].start) + max(YourDayNow.grace, others[i].length)
        }
        let first = min(planned.wake ?? 0, up ?? 0)
        return DialDay(planned, night: night, moments: meals(list.filter { $0.kind == .meal }, facts: facts, from: first, now: now) + others)
    }

    // MARK: Meals

    private static func meals(_ planned: [DialDay.Moment], facts: DayFacts, from first: Int, now: Int) -> [DialDay.Moment] {
        let table: [MealTruth.Planned] = planned.enumerated().compactMap { i, meal in
            meal.slot.map { MealTruth.Planned(id: String(i), slot: $0, minute: meal.start < first ? meal.start + DialClock.day : meal.start) }
        }
        // One minute of grace: the page's clock may be a little behind the log.
        let logged = facts.meals.filter { $0.minute <= now + 2 }
        let truth = MealTruth(logged: logged.map { MealTruth.Logged(id: $0.id, slot: $0.slot, minute: $0.minute) }, planned: table, now: now)
        let eaten: [DialDay.Moment] = truth.eaten.map { one in
            let slot = one.meal.slot ?? one.instead?.slot
            return DialDay.Moment(kind: .meal, start: one.meal.minute, length: slot == .snack ? DialMath.snackMinutes : DialMath.mealMinutes, slot: slot,
                                  title: slot == nil ? String(localized: "meal.type.other", defaultValue: "Meal") : nil, counted: true, own: true,
                                  digests: logged.first { $0.id == one.meal.id }?.digests)
        }
        return eaten + truth.ahead.compactMap { Int($0.id).map { planned[$0] } }
    }

    // MARK: The waking

    /// What was planned for hours that were slept through follows the real waking, as far from it as usual: a breakfast at 8 after a night
    /// until 9:30 stands at 10:30. When the next meal is too near it is gone, and so is a session nobody can have done asleep.
    static func follow(_ list: [DialDay.Moment], from usual: Int?, to real: Int?) -> [DialDay.Moment] {
        guard let usual, let real else { return list }
        let late = DialClock.span(from: usual, to: real)
        // More than half a day later is really an earlier waking: nothing was slept through.
        guard late > 0, late < DialClock.day / 2 else { return list }
        func along(_ moment: DialDay.Moment) -> Int { DialClock.span(from: usual, to: moment.start) }
        let next = list.filter { $0.kind == .meal && along($0) >= late }.map(along).min() ?? Int.max
        return list.compactMap { moment in
            let place = along(moment)
            guard place < late else { return moment }
            guard moment.kind != .training, moment.kind != .meal || late + place + between <= next else { return nil }
            var moved = moment
            moved.start = DialClock.wrap(real + place)
            return moved
        }
    }

    /// Two meals of one day stand at least this far apart.
    private static let between = 90

    // MARK: Movement and quiet moments

    private static func happened(_ moment: DialDay.Moment, ticks: [Tick], usual: DialDay?, now: Int) -> Bool {
        if ticks.contains(where: { $0.kind == moment.kind && DialClock.distance($0.minute, moment.start) <= DialClock.step }) { return true }
        // The practice's workout has its own tick: being on the calendar says nothing.
        guard let usual, moment.title == nil, moment.start <= now else { return false }
        return !usual.moments.contains { $0.kind == moment.kind && $0.start == moment.start && $0.sport == moment.sport && $0.small == moment.small }
    }

    private static func take(_ workout: DayFacts.Workout, into list: inout [DialDay.Moment]) {
        let title = workout.title.trimmingCharacters(in: .whitespacesAndNewlines)
        func near(_ moment: DialDay.Moment) -> Bool { workout.minute.map { DialClock.distance($0, moment.start) <= sameSession } ?? true }
        let open = list.indices.filter { list[$0].kind == .training && list[$0].small == nil && near(list[$0]) }
        let same = open.first { !title.isEmpty && list[$0].title?.caseInsensitiveCompare(title) == .orderedSame }
            ?? open.first { workout.minute != nil && workout.sport != nil && list[$0].sport == workout.sport }
        if let same {
            set(&list[same], minute: workout.minute, minutes: workout.minutes)
        } else if let minute = workout.minute {
            let length = workout.minutes ?? OrbiDayEntry.workoutMinutes
            list.append(DialDay.Moment(kind: .training, start: minute, length: max(DialClock.step, length), minutes: length, sport: workout.sport ?? .strength,
                                       title: title.isEmpty ? nil : title, counted: true, own: true))
        }
    }

    /// Movement a watch or the phone counted. The planned session it stands for takes its hour, and is not drawn twice.
    private static func take(_ walk: FoundWalk, into list: inout [DialDay.Moment]) {
        func meets(_ moment: DialDay.Moment) -> Bool { moment.start < walk.end && walk.start < moment.start + moment.length }
        let trained = list.indices.filter { list[$0].kind == .training && list[$0].small == nil }
        // Said or ticked already: the same outing.
        if trained.contains(where: { list[$0].counted && meets(list[$0]) }) { return }
        let open = trained.filter { i in
            guard !list[i].counted, let sport = list[i].sport, (sport == .walk) == walk.onFoot || (walk.isLong && sport == .endurance) else { return false }
            return meets(list[i]) || (isSame(walk.kind, sport) && DialClock.distance(walk.start, list[i].start) <= sameSession)
        }
        if let same = open.min(by: { DialClock.distance(walk.start, list[$0].start) < DialClock.distance(walk.start, list[$1].start) }) {
            set(&list[same], minute: walk.start, minutes: walk.minutes)
            return
        }
        list.append(DialDay.Moment(kind: .training, start: walk.start, length: max(DialClock.step, walk.minutes), minutes: walk.minutes,
                                   sport: walk.onFoot && !walk.isLong ? .walk : nil, title: WalkWords.name(walk), counted: true, own: true))
    }

    private static func isSame(_ found: FoundWalk.Kind, _ sport: LifeTraining.Kind) -> Bool {
        switch found {
        case .walk: sport == .walk
        case .hike: sport == .walk || sport == .endurance
        case .run, .ride, .swim: sport == .endurance || sport == .intervals
        case .strength: sport == .strength
        case .yoga: sport == .yoga
        case .other: false
        }
    }

    private static func set(_ moment: inout DialDay.Moment, minute: Int?, minutes: Int?) {
        moment = DialDay.Moment(kind: moment.kind, start: minute ?? moment.start, length: minutes.map { max(DialClock.step, $0) } ?? moment.length,
                                minutes: minutes ?? moment.minutes, slot: moment.slot, sport: moment.sport, title: moment.title, small: moment.small, counted: true, own: moment.own)
    }
}
