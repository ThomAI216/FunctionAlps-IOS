import Foundation

/// The six things that can be put into a day from "Your 24 hours" (owner, 2026-12-23). Each is one the member's week already has: a
/// walk and a sport are sessions, the others are small moments.
enum DayPreset: String, CaseIterable, Identifiable, Sendable {
    case walk, snack, breath, quiet, journal, sport

    var id: String { rawValue }

    /// Nil: it is a session (`LifeTraining`), not a small moment.
    var moment: LifeMoment.Kind? {
        switch self {
        case .snack: .move
        case .breath: .breath
        case .quiet: .mindful
        case .journal: .journal
        case .walk, .sport: nil
        }
    }

    var usualMinutes: Int {
        switch self {
        case .walk: 30
        case .snack, .breath: 5
        case .quiet, .journal: 10
        case .sport: 45
        }
    }

    /// The lengths the wheel offers. A session is never shorter than a quarter of an hour.
    var lengths: [Int] {
        moment == nil ? LifeDayMoments.lengths.filter { $0 >= LifeDayEdit.shortestTraining } : LifeDayMoments.lengths.filter { $0 <= 60 }
    }
}

/// One thing to put into a day.
struct DayAddition: Equatable, Sendable {
    var preset: DayPreset
    /// Only for `.sport`.
    var sport: LifeTraining.Kind = .strength
    var minute: Int
    var minutes: Int

    private var session: LifeTraining.Kind { preset == .walk ? .walk : sport }

    /// The day already has exactly this.
    func isIn(_ day: LifeDay) -> Bool {
        let at = DialClock.text(minute)
        if let kind = preset.moment { return (day.moments ?? []).contains { $0.kind == kind && $0.at == at } }
        return day.training.contains { $0.kind == session && $0.at == at }
    }

    /// A day keeps only so many of each.
    func fits(_ day: LifeDay) -> Bool {
        if isIn(day) { return true }
        if preset.moment != nil { return (day.moments ?? []).count < LifeDayMoments.most }
        return day.training.count < LifeDayEdit.maxTraining
    }

    func added(to day: LifeDay) -> LifeDay {
        guard !isIn(day), fits(day) else { return day }
        var next = day
        let at = DialClock.text(minute)
        if let kind = preset.moment {
            next.moments = (day.moments ?? []) + [LifeMoment(kind: kind, at: at, minutes: minutes)]
        } else {
            let easy = session == .walk || session == .yoga
            next.training.append(LifeTraining(kind: session, at: at, minutes: max(LifeDayEdit.shortestTraining, minutes), effort: easy ? .easy : .medium))
        }
        return next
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
