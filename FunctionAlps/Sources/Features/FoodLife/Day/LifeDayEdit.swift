import Foundation

/// One time of a day the member can move. Meals, sessions and small moments are named by their place in the day's own lists, which are
/// never sorted while they are being edited.
enum LifeDayPart: Hashable, Sendable {
    case wake, bed, workStart, workEnd
    case meal(Int), training(Int), moment(Int)
}

/// Changes to one ordinary day, without a view: move a time, add or drop a meal or a session, copy it to the other work days.
enum LifeDayEdit {
    static let maxSnacks = 2
    static let maxTraining = 3
    static let shortestTraining = 15
    static let longestTraining = 300

    static func isWorkDay(_ day: LifeDay) -> Bool {
        guard let work = day.work else { return false }
        return work.kind != .off
    }

    static func minute(of part: LifeDayPart, in day: LifeDay) -> Int? {
        switch part {
        case .wake: return DialClock.minutes(day.wake)
        case .bed: return DialClock.minutes(day.sleep)
        case .workStart: return isWorkDay(day) ? DialClock.minutes(day.work?.start) : nil
        case .workEnd: return isWorkDay(day) ? DialClock.minutes(day.work?.end) : nil
        case .meal(let i): return day.meals.indices.contains(i) ? DialClock.minutes(day.meals[i].at) : nil
        case .training(let i): return day.training.indices.contains(i) ? DialClock.minutes(day.training[i].at) : nil
        case .moment(let i): return day.small(i).flatMap { DialClock.minutes($0.at) }
        }
    }

    static func move(_ part: LifeDayPart, to minute: Int, in day: LifeDay) -> LifeDay {
        var day = day
        let time = DialClock.text(minute)
        switch part {
        case .wake: day.wake = time
        case .bed: day.sleep = time
        case .workStart: day.work?.start = time
        case .workEnd: day.work?.end = time
        case .meal(let i): if day.meals.indices.contains(i) { day.meals[i].at = time }
        case .training(let i): if day.training.indices.contains(i) { day.training[i].at = time }
        case .moment(let i): if day.small(i) != nil { day.moments?[i].at = time }
        }
        return day
    }

    /// The day from waking to bed.
    static func parts(_ day: LifeDay) -> [LifeDayPart] {
        var all: [LifeDayPart] = [.wake]
        all += day.meals.indices.map { LifeDayPart.meal($0) }
        all += [.workStart, .workEnd]
        all += day.training.indices.map { LifeDayPart.training($0) }
        all += (day.moments ?? []).indices.map { LifeDayPart.moment($0) }
        all.append(.bed)
        let start = DialClock.minutes(day.wake) ?? 0
        let timed: [(part: LifeDayPart, after: Int, place: Int)] = all.enumerated().compactMap { place, part in
            guard let minute = minute(of: part, in: day) else { return nil }
            return (part, DialClock.span(from: start, to: minute), place)
        }
        return timed.sorted { $0.after == $1.after ? $0.place < $1.place : $0.after < $1.after }.map(\.part)
    }

    /// What a tap on the ring opens: the meal or session there, else the nearest edge of the night or of work.
    static func part(at minute: Int, in day: LifeDay) -> LifeDayPart? {
        let dial = DialDay(day)
        let bar = DialMath.bar(of: minute)
        for (i, session) in day.training.enumerated() {
            guard let start = DialClock.minutes(session.at) else { continue }
            if DialMath.covers(.init(kind: .training, start: start, length: max(DialClock.step, session.minutes)), bar: bar) { return .training(i) }
        }
        // A meal is two bars wide and a break only one: a finger beside it still means it.
        var near: [(part: LifeDayPart, away: Int)] = []
        for (i, meal) in day.meals.enumerated() {
            guard let start = DialClock.minutes(meal.at) else { continue }
            near.append((.meal(i), DialClock.distance(minute, start + DialClock.step)))
        }
        for (i, moment) in (day.moments ?? []).enumerated() {
            guard let start = DialClock.minutes(moment.at) else { continue }
            near.append((.moment(i), DialClock.distance(minute, start + DialMath.drawn(moment) / 2)))
        }
        if let closest = near.filter({ $0.away <= 30 }).min(by: { $0.away < $1.away }) { return closest.part }

        var edges: [LifeDayPart] = [.wake, .bed]
        switch dial.bars[bar].kind {
        case .sleep: break
        default: if dial.bars[bar].working { edges = [.workStart, .workEnd] } else { edges += [.workStart, .workEnd] }
        }
        let timed: [(LifeDayPart, Int)] = edges.compactMap { edge in
            guard let at = self.minute(of: edge, in: day) else { return nil }
            return (edge, DialClock.distance(minute, at))
        }
        guard let closest = timed.min(by: { $0.1 < $1.1 }) else { return nil }
        let within = dial.bars[bar].asleep || dial.bars[bar].working
        return within || closest.1 <= 45 ? closest.0 : nil
    }

    // MARK: Work

    /// Office, home or a day off. Hours come from the day itself, then from another work day of the week.
    static func setWork(_ kind: LifeWork.Kind, weekday: Int, in life: FoodLife) -> FoodLife {
        change(weekday, in: life) { day in
            if kind == .off { day.work = LifeWork(kind: .off, start: nil, end: nil); return }
            let known = day.work?.start != nil && day.work?.end != nil ? day.work : life.days.first { isWorkDay($0) && $0.work?.start != nil && $0.work?.end != nil }?.work
            day.work = LifeWork(kind: kind, start: known?.start ?? "08:30", end: known?.end ?? "17:30")
        }
    }

    // MARK: Meals and training

    /// The meals this day does not have yet.
    static func missingMeals(_ day: LifeDay) -> [LifeMeal.Slot] {
        LifeMeal.Slot.allCases.filter { slot in
            let count = day.meals.filter { $0.slot == slot }.count
            return slot == .snack ? count < maxSnacks : count == 0
        }
    }

    static func add(_ slot: LifeMeal.Slot, to day: LifeDay) -> LifeDay {
        var day = day
        let time: String
        switch slot {
        case .breakfast: time = DialClock.text((DialClock.minutes(day.wake) ?? 420) + 30)
        case .lunch: time = "12:30"
        case .snack: time = day.meals.contains { $0.slot == .snack } ? "10:30" : "16:30"
        case .dinner: time = "19:30"
        }
        day.meals.append(LifeMeal(slot: slot, at: time, place: nil))
        return day
    }

    static func addTraining(_ kind: LifeTraining.Kind, to day: LifeDay) -> LifeDay {
        guard day.training.count < maxTraining else { return day }
        var day = day
        day.training.append(LifeTraining(kind: kind, at: "18:00", minutes: kind == .walk ? 30 : 45, effort: kind == .walk || kind == .yoga ? .easy : .medium))
        return day
    }

    /// A day keeps at least one meal; the times of waking, bed and work cannot be dropped here.
    static func canRemove(_ part: LifeDayPart, from day: LifeDay) -> Bool {
        switch part {
        case .meal: return day.meals.count > 1
        case .training, .moment: return true
        default: return false
        }
    }

    static func remove(_ part: LifeDayPart, from day: LifeDay) -> LifeDay {
        guard canRemove(part, from: day) else { return day }
        var day = day
        switch part {
        case .meal(let i): if day.meals.indices.contains(i) { day.meals.remove(at: i) }
        case .training(let i): if day.training.indices.contains(i) { day.training.remove(at: i) }
        case .moment(let i):
            if day.small(i) != nil { day.moments?.remove(at: i) }
            if day.moments?.isEmpty == true { day.moments = nil }
        default: break
        }
        return day
    }

    // MARK: The week

    static func change(_ weekday: Int, in life: FoodLife, _ edit: (inout LifeDay) -> Void) -> FoodLife {
        var life = life
        var day = life.day(weekday: weekday)
        edit(&day)
        if let i = life.days.firstIndex(where: { $0.weekday == weekday }) { life.days[i] = day } else { life.days.append(day) }
        return life
    }

    /// This day's times on every other work day. Where they work, where they eat and what they train stay as they were.
    static func sameForWorkDays(_ weekday: Int, in life: FoodLife) -> FoodLife {
        let source = life.day(weekday: weekday)
        guard isWorkDay(source) else { return life }
        var life = life
        for i in life.days.indices where life.days[i].weekday != weekday && isWorkDay(life.days[i]) {
            let old = life.days[i]
            life.days[i].wake = source.wake
            life.days[i].sleep = source.sleep
            life.days[i].work?.start = source.work?.start
            life.days[i].work?.end = source.work?.end
            life.days[i].meals = source.meals.map { meal in
                var copy = meal
                if let same = old.meals.first(where: { $0.slot == meal.slot }) { copy.place = same.place }
                return copy
            }
            // A day without small moments has none to give: the other days keep theirs.
            if let moments = source.moments { life.days[i].moments = moments }
        }
        return life
    }

    /// A worked-out date as a day that can be moved by hand. The practice's workout stays in it as a plain session: a day
    /// changed by hand stands alone, so leaving it out would leave the meals around nothing.
    static func editable(_ day: FoodDay) -> LifeDay {
        LifeDay(weekday: day.weekday, wake: day.wake, sleep: day.sleep, meals: day.meals.map { LifeMeal(slot: $0.slot, at: $0.at, place: $0.place) }, work: day.work,
                training: day.training.map(\.plain), moments: day.moments)
    }
}
