import Foundation

/// Small lookups on the track's habits, kept out of the views.
enum TrackHabits {
    static func streak(key: String, days: [TrackDay], activity: Set<TrackActivityItem>, today: Int) -> Int {
        guard let span = HabitStreak.span(of: key, in: days) else { return 0 }
        return HabitStreak.current(done: HabitStreak.doneDays(key: key, activity: activity), first: span.first,
                                   last: span.last >= 14 ? nil : span.last, today: today)
    }
}
