import Foundation

/// How much Orbi may say (owner, 2026-12-31): three a day of his own, and the evening always has its place. What the member chose (supplements,
/// workouts, the track) and what a person sent are not his, and are not counted.
enum NotificationRhythm {
    static let most = 3
    /// The meal reminders stop when the app was not opened for three days. Every opening plans again.
    static let mealDays = 3

    /// The ones that come of his own, the first to keep first.
    static let own: [NotificationPlanner.Kind] = [.eveningCheckin, .orbiCoach, .weeklySummary, .wearableStale, .mealReaction, .lunchNotLogged, .dinnerNotLogged]

    /// What of his was already said or stands planned: id → when.
    typealias Said = [String: Date]

    /// The plan with three of his own a day at most, those already said today counted, and one question about a meal a day.
    static func calm(_ plan: [NotificationPlanner.Planned], said: Said = [:], calendar: Calendar = .current) -> [NotificationPlanner.Planned] {
        let mine = plan.filter { own.contains($0.kind) }
        var kept = Set<String>()
        for (day, group) in Dictionary(grouping: mine, by: { calendar.startOfDay(for: $0.fireAt) }) {
            let before = said.filter { calendar.isDate($0.value, inSameDayAs: day) }
            var room = most - before.count
            var asked = before.keys.contains { $0.hasPrefix(NotificationPlanner.Kind.mealReaction.rawValue) }
            let ordered = group.sorted { (rank($0.kind), $0.fireAt, $0.id) < (rank($1.kind), $1.fireAt, $1.id) }
            for p in ordered where room > 0 {
                if p.kind == .mealReaction {
                    if asked { continue }
                    asked = true
                }
                kept.insert(p.id)
                room -= 1
            }
        }
        return plan.filter { !own.contains($0.kind) || kept.contains($0.id) }
    }

    /// Something said at once (a walk): only while the evening keeps its place.
    static func mayAdd(said: Said, now: Date, calendar: Calendar = .current) -> Bool {
        said.values.filter { calendar.isDate($0, inSameDayAs: now) && $0 <= now }.count < most - 1
    }

    /// What was said today, out of what was planned: the ones whose hour has passed.
    static func passed(_ planned: Said, now: Date, calendar: Calendar = .current) -> Said {
        planned.filter { $0.value <= now && calendar.isDate($0.value, inSameDayAs: now) }
    }

    private static func rank(_ kind: NotificationPlanner.Kind) -> Int { own.firstIndex(of: kind) ?? own.count }
}
