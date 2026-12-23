import Foundation

/// What can be put into a day from "Your 24 hours" (owner, 2026-12-23). Each is something the member's week already has: a workout
/// and a walk are sessions, a meal is a meal, the others are small moments.
enum DayPreset: String, CaseIterable, Identifiable, Sendable {
    case workout, snack, walk, breath, quiet, journal, meal

    var id: String { rawValue }

    /// Nil: a session (`LifeTraining`) or a meal, not a small moment.
    var moment: LifeMoment.Kind? {
        switch self {
        case .snack: .move
        case .breath: .breath
        case .quiet: .mindful
        case .journal: .journal
        case .workout, .walk, .meal: nil
        }
    }

    var usualMinutes: Int {
        switch self {
        case .walk, .meal: 30
        case .snack, .breath: 5
        case .quiet, .journal: 10
        case .workout: 45
        }
    }

    /// The lengths the wheel offers. A session is never shorter than a quarter of an hour; a meal has no length.
    var lengths: [Int] {
        switch self {
        case .meal: []
        case .workout, .walk: LifeDayMoments.lengths.filter { $0 >= LifeDayEdit.shortestTraining }
        case .snack, .breath, .quiet, .journal: LifeDayMoments.lengths.filter { $0 <= 60 }
        }
    }

    /// The offered length closest to this one.
    func length(near minutes: Int) -> Int { lengths.min { abs($0 - minutes) < abs($1 - minutes) } ?? usualMinutes }
}

/// One thing to put into a day.
struct DayAddition: Equatable, Sendable {
    var preset: DayPreset
    /// Only for `.workout`.
    var sport: LifeTraining.Kind = .strength
    /// Only for `.meal`.
    var slot: LifeMeal.Slot = .snack
    var minute: Int
    var minutes: Int

    private var session: LifeTraining.Kind { preset == .walk ? .walk : sport }

    /// The day already has exactly this.
    func isIn(_ day: LifeDay) -> Bool {
        let at = DialClock.text(minute)
        if preset == .meal { return day.meals.contains { $0.slot == slot && $0.at == at } }
        if let kind = preset.moment { return (day.moments ?? []).contains { $0.kind == kind && $0.at == at } }
        return day.training.contains { $0.kind == session && $0.at == at }
    }

    /// A day keeps only so many of each.
    func fits(_ day: LifeDay) -> Bool {
        if isIn(day) { return true }
        if preset == .meal { return LifeDayEdit.missingMeals(day).contains(slot) }
        if preset.moment != nil { return (day.moments ?? []).count < LifeDayMoments.most }
        return day.training.count < LifeDayEdit.maxTraining
    }

    func added(to day: LifeDay) -> LifeDay {
        guard !isIn(day), fits(day) else { return day }
        var next = day
        let at = DialClock.text(minute)
        if preset == .meal {
            next.meals.append(LifeMeal(slot: slot, at: at, place: nil))
        } else if let kind = preset.moment {
            next.moments = (day.moments ?? []) + [LifeMoment(kind: kind, at: at, minutes: minutes)]
        } else {
            let easy = session == .walk || session == .yoga
            next.training.append(LifeTraining(kind: session, at: at, minutes: max(LifeDayEdit.shortestTraining, minutes), effort: easy ? .easy : .medium))
        }
        return next
    }
}

/// One of the workouts the app already lists. The member's week keeps only its sort and its length, not which one it was.
struct WorkoutChoice: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let minutes: Int?
    let kind: LifeTraining.Kind

    /// The calendar's first (the practice planned them), then the library's, each once.
    static func list(entries: [ScheduledWorkout], library: [WorkoutLibraryItem]) -> [WorkoutChoice] {
        var seen: Set<String> = []
        var out: [WorkoutChoice] = []
        for entry in entries where !entry.title.isEmpty && seen.insert(entry.sessionId.lowercased()).inserted {
            let item = library.first { $0.id.lowercased() == entry.sessionId.lowercased() }
            out.append(WorkoutChoice(id: entry.sessionId.lowercased(), title: WorkoutShelf.title(entry.title), minutes: entry.estMinutes,
                                     kind: kind(item?.focus ?? [])))
        }
        for item in library where seen.insert(item.id.lowercased()).inserted {
            out.append(WorkoutChoice(id: item.id.lowercased(), title: WorkoutShelf.title(item.title), minutes: item.estMinutes, kind: kind(item.focus)))
        }
        return out
    }

    /// From the practice's focus tags: cardio is endurance, mobility and stretching alone are yoga, the rest is strength.
    static func kind(_ focus: [String]) -> LifeTraining.Kind {
        if focus.contains("cardio") { return .endurance }
        let soft: Set<String> = ["mobility", "stretching"]
        return !focus.isEmpty && focus.allSatisfy { soft.contains($0) } ? .yoga : .strength
    }
}

enum DayAdd {
    /// The next quarter of an hour.
    static func nextQuarter(_ minute: Int) -> Int { DialClock.wrap((minute / DialClock.step + 1) * DialClock.step) }

    static func add(_ item: DayAddition, on weekdays: [Int], in life: FoodLife) -> FoodLife {
        weekdays.reduce(life) { life, weekday in
            LifeDayEdit.change(weekday, in: life) { day in day = item.added(to: day) }
        }
    }

    /// One day's times and things on other weekdays. Where each of them eats stays as it was.
    static func copy(_ weekday: Int, to weekdays: [Int], in life: FoodLife) -> FoodLife {
        let source = life.day(weekday: weekday)
        return weekdays.filter { $0 != weekday }.reduce(life) { life, target in
            LifeDayEdit.change(target, in: life) { day in
                let old = day
                day = source
                day.weekday = target
                day.meals = source.meals.map { meal in
                    var copy = meal
                    if let same = old.meals.first(where: { $0.slot == meal.slot }) { copy.place = same.place }
                    return copy
                }
            }
        }
    }
}
