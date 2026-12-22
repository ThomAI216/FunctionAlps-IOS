import Foundation

/// When the member eats lunch and dinner, for the two "not logged yet" reminders. A date the server worked out wins over the
/// usual weekday; a meal nobody told us about has no time here and its reminder keeps the fixed one.
struct MealReminderTimes: Equatable, Sendable {
    struct Day: Equatable, Sendable {
        /// Minutes of the day.
        var wake: Int
        var sleep: Int
        var lunch: Int?
        var dinner: Int?
    }

    /// 1 = Monday … 7 = Sunday.
    var usual: [Int: Day] = [:]
    var dates: [String: Day] = [:]

    static let wait = 60
    /// The least time between a meal and its reminder.
    static let least = 15

    /// Nil until the member's own meal times are known: the standard week is nobody's.
    init?(read: FoodLifeRead?, days: [FoodDay]) {
        guard let read, read.tellsMeals else { return nil }
        for day in read.life.days { usual[day.weekday] = Self.day(wake: day.wake, sleep: day.sleep, meals: day.meals.map { ($0.slot, $0.at) }) }
        for day in days { dates[day.date] = Self.day(wake: day.wake, sleep: day.sleep, meals: day.meals.map { ($0.slot, $0.at) }) }
    }

    init(usual: [Int: Day] = [:], dates: [String: Day] = [:]) {
        self.usual = usual
        self.dates = dates
    }

    func day(_ date: String, weekday: Int) -> Day? { dates[date] ?? usual[weekday] }

    /// An hour after the meal, before bed and before quiet hours. Nil when that leaves no room: the fixed time then stays.
    static func reminder(after meal: Int?, on day: Day, prefs: NotificationPrefs) -> Int? {
        guard let meal, meal >= day.wake else { return nil }
        let bed = day.sleep <= day.wake ? day.sleep + DialClock.day : day.sleep
        // Never past midnight: the reminder belongs to its own day.
        var minute = min(meal + wait, bed - least, DialClock.day - least)
        if prefs.quietHoursEnabled, let start = DialClock.minutes(prefs.quietStart), let end = DialClock.minutes(prefs.quietEnd), start != end {
            let quiet = DialClock.span(from: start, to: end)
            if DialClock.holds(minute, start: start, length: quiet) { minute = minute >= start ? start - least : -1 }
        }
        return minute >= meal + least ? minute : nil
    }

    private static func day(wake: String, sleep: String, meals: [(LifeMeal.Slot, String)]) -> Day? {
        guard let up = DialClock.minutes(wake), let down = DialClock.minutes(sleep) else { return nil }
        return Day(wake: up, sleep: down, lunch: meals.first { $0.0 == .lunch }.flatMap { DialClock.minutes($0.1) },
                   dinner: meals.last { $0.0 == .dinner }.flatMap { DialClock.minutes($0.1) })
    }
}
