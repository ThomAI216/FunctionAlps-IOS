import Foundation

/// A workout next to the food day of its date: is it in there, and which meals did the server put around it. Pure.
enum WorkoutFood {
    struct Around: Equatable, Sendable {
        var before: FoodDayMeal?
        var after: FoodDayMeal?
        var isEmpty: Bool { before == nil && after == nil }
    }

    /// The practice's own workout by its title, else whatever training starts at the same time. Nil when the day does not hold it.
    static func training(title: String, at time: String?, in day: FoodDay) -> LifeTraining? {
        let start = DialClock.minutes(time)
        let wanted = key(title)
        let named = day.training.filter { session in session.practiceTitle.map { key($0) == wanted } ?? false }
        if let same = named.first(where: { start != nil && DialClock.minutes($0.at) == start }) ?? named.first { return same }
        guard let start else { return nil }
        return day.training.first { DialClock.minutes($0.at) == start }
    }

    /// The last meal before it and the first one after it, as the server marked them. A meal that sits on the far side of
    /// another training belongs to that one.
    static func around(_ training: LifeTraining, in day: FoodDay) -> Around {
        guard let wake = DialClock.minutes(day.wake), let start = after(wake, training.at) else { return Around() }
        let others = day.training.filter { $0 != training }.compactMap { after(wake, $0.at) }
        let meals: [(meal: FoodDayMeal, at: Int)] = day.meals.compactMap { meal in after(wake, meal.at).map { (meal, $0) } }.sorted { $0.at < $1.at }
        let before = meals.last { found in
            found.meal.role == .before && found.at <= start && !others.contains { $0 > found.at && $0 < start }
        }
        let next = meals.first { found in
            found.meal.role == .after && found.at >= start && !others.contains { $0 > start && $0 < found.at }
        }
        return Around(before: before?.meal, after: next?.meal)
    }

    /// For the workout's own page.
    static func planned(title: String, at time: String?, in day: FoodDay) -> Around? {
        guard let training = training(title: title, at: time, in: day) else { return nil }
        let around = around(training, in: day)
        return around.isEmpty ? nil : around
    }

    /// Once it is done, only the meal still to come: today, and not past. `now` in minutes of the day.
    static func next(title: String, at time: String?, in day: FoodDay, today: String, now: Int) -> Around? {
        guard day.date == today, let wake = DialClock.minutes(day.wake), let meal = planned(title: title, at: time, in: day)?.after,
              let at = after(wake, meal.at), at >= DialClock.span(from: wake, to: now) else { return nil }
        return Around(before: nil, after: meal)
    }

    /// "Before: lunch at 12:30 · After: dinner at 19:45"
    static func line(_ around: Around) -> String {
        var parts: [String] = []
        if let meal = around.before { parts.append(String(localized: "workout.food.before", defaultValue: "Before: \(name(meal)) at \(meal.at)")) }
        if let meal = around.after { parts.append(String(localized: "workout.food.after", defaultValue: "After: \(name(meal)) at \(meal.at)")) }
        return parts.joined(separator: " · ")
    }

    private static func name(_ meal: FoodDayMeal) -> String { DayWords.meal(meal.slot).lowercased(with: .current) }

    /// Minutes since waking: a dinner after midnight still comes last.
    private static func after(_ wake: Int, _ time: String) -> Int? { DialClock.minutes(time).map { DialClock.span(from: wake, to: $0) } }

    /// The server keeps the first 80 characters of a title.
    private static func key(_ title: String) -> String {
        String(title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80)).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}
