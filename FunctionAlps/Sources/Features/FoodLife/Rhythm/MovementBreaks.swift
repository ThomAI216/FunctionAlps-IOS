import Foundation

/// Short movement breaks ("exercise snacks") through the day: `moments` of kind `.move`. They never change an amount of food.
enum MovementBreaks {
    static let most = 6
    static let minutes = 5
    /// Moments a day can hold (`BOUNDS.moments` on the server).
    private static let roomInDay = 12
    /// Two breaks never come closer than this.
    private static let apart = 30

    /// `count` breaks spread over the working hours, or over the waking day without them, beside meals, sessions and the
    /// day's other moments. Fewer when the day has no room for all.
    static func times(_ count: Int, on day: LifeDay) -> [String] {
        let axis = LifeAxis(day)
        let (start, end) = hours(day, axis)
        guard count > 0, end - start >= apart else { return [] }
        let taken = busy(day, axis)
        let share = Double(end - start) / Double(count)
        var chosen: [Int] = []
        for i in 0..<min(count, most) {
            let middle = Double(start) + (Double(i) + 0.5) * share
            let target = Int((middle / 15).rounded()) * 15
            let reach = max(apart, Int(share))
            let around = stride(from: 0, through: reach, by: 15).flatMap { $0 == 0 ? [0] : [-$0, $0] }
            let free = around.lazy.map { target + $0 }.first { minute in
                minute >= start && minute + minutes <= end && !taken.contains { $0.overlaps(minute..<(minute + minutes)) } && chosen.allSatisfy { abs($0 - minute) >= apart }
            }
            if let free { chosen.append(free) }
        }
        return chosen.sorted().map(RhythmClock.text)
    }

    private static func hours(_ day: LifeDay, _ axis: LifeAxis) -> (Int, Int) {
        if day.works, let from = day.work?.start.flatMap(axis.minute), let to = day.work?.end.flatMap(axis.minute) {
            return (from, to > from ? to : to + RhythmClock.day)
        }
        return (axis.wake + 60, axis.bed - 120)
    }

    /// Around each meal, session and other moment, a little room.
    private static func busy(_ day: LifeDay, _ axis: LifeAxis) -> [Range<Int>] {
        let meals: [Range<Int>] = day.meals.compactMap { meal in
            axis.minute(meal.at).map { $0 - 15 ..< $0 + (meal.slot == .snack ? 15 : 45) }
        }
        let sessions: [Range<Int>] = day.training.compactMap { session in
            axis.minute(session.at).map { $0 - 30 ..< $0 + max(0, session.minutes) + 30 }
        }
        let others: [Range<Int>] = (day.moments ?? []).filter { $0.kind != .move }.compactMap { moment in
            axis.minute(moment.at).map { $0 ..< $0 + max(1, moment.minutes) }
        }
        return meals + sessions + others
    }

    // MARK: The week

    static func breaks(on day: LifeDay) -> [String] { (day.moments ?? []).filter { $0.kind == .move }.map(\.at) }

    static func weekdays(in life: FoodLife) -> [Int] { (1...7).filter { !breaks(on: life.day(weekday: $0)).isEmpty } }

    /// How many a day: the most any day has.
    static func perDay(_ life: FoodLife) -> Int { life.days.map { breaks(on: $0).count }.max() ?? 0 }

    /// `count` breaks on these days, freshly spread; the other days are not touched. 0 takes them off.
    static func setting(_ count: Int, on weekdays: [Int], in life: FoodLife) -> FoodLife {
        var next = life
        next.editDays(weekdays) { spread(count, on: &$0) }
        return next
    }

    private static func spread(_ count: Int, on day: inout LifeDay) {
        let others = (day.moments ?? []).filter { $0.kind != .move }
        let fresh = times(count, on: day).prefix(max(0, roomInDay - others.count)).map { LifeMoment(kind: .move, at: $0, minutes: minutes) }
        let all = others + fresh
        day.moments = all.isEmpty ? nil : all
    }

    /// Breaks nobody moved by hand follow when the meals or sessions around them change.
    static func following(from old: FoodLife, to new: FoodLife) -> FoodLife {
        var next = new
        next.editDays(Array(1...7)) { day in
            let before = old.day(weekday: day.weekday), own = breaks(on: before)
            guard !own.isEmpty, day.moments == before.moments, day != before, own == times(own.count, on: before) else { return }
            spread(own.count, on: &day)
        }
        return next
    }
}
