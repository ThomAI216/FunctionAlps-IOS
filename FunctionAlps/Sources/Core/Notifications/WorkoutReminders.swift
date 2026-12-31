import Foundation

/// Local reminders for the workouts on the member's calendar: pure planning (which requests to hold, which pending ones
/// to drop). `LocalNotifications.applyWorkouts` turns the result into UNNotificationRequests. Their ids are
/// `workout-<entry id>`; the `fa.`-prefixed planner never touches them, and this never touches those.
enum WorkoutReminders {
    static let idPrefix = "workout-"
    /// A workout with no set time reminds at 08:00 that morning.
    static let defaultHour = 8
    static let horizonDays = 14

    struct Request: Sendable, Equatable, Identifiable {
        let id: String
        let entryId: String
        let sessionId: String
        let fireAt: Date
        let title: String
        let body: String
        /// `functionalps://training/<session>?entry=<entry>`.
        let route: String
    }

    struct Plan: Sendable, Equatable {
        /// Every reminder that should be pending (adding an id that exists replaces it, so a moved time follows).
        let add: [Request]
        /// Pending `workout-*` ids that are no longer wanted (done, skipped, moved away, deleted, past horizon).
        let removeIds: [String]
    }

    /// "In an hour" on a reminder. Its own prefix: the plan above must not take it away, unless the workout is no longer to do.
    static let laterPrefix = "later.workout."

    static func laterToDrop(entries: [ScheduledWorkout], pendingIds: [String]) -> [String] {
        let open = Set(entries.filter(\.isOpen).map { laterPrefix + $0.id.lowercased() })
        return pendingIds.filter { $0.hasPrefix(laterPrefix) && !open.contains($0) }
    }

    static func identifier(entryId: String) -> String { idPrefix + entryId.lowercased() }

    /// When an entry reminds: its day at its time, else 08:00. Nil for a junk day.
    static func fireDate(_ w: ScheduledWorkout, calendar: Calendar = .current) -> Date? {
        let parts = w.scheduledOn.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        let minutes = ScheduleLogic.minutes(ofTime: w.startTime) ?? defaultHour * 60
        var c = DateComponents()
        c.year = parts[0]; c.month = parts[1]; c.day = parts[2]; c.hour = minutes / 60; c.minute = minutes % 60
        return calendar.date(from: c)
    }

    static func body(_ w: ScheduledWorkout) -> String {
        guard let m = w.estMinutes, m > 0 else { return w.title }
        let minutes = String(localized: "action.minutes", defaultValue: "\(m) min")
        return (w.title.isEmpty ? minutes : "\(w.title), \(minutes)") + "."
    }

    /// The reminders wanted for `entries` at `now`: open entries only, never in the past, within 14 days.
    static func requests(entries: [ScheduledWorkout], now: Date, calendar: Calendar = .current) -> [Request] {
        let limit = now.addingTimeInterval(TimeInterval(horizonDays) * 86_400)
        var seen = Set<String>()
        return entries.compactMap { w -> Request? in
            guard w.isOpen, let route = ScheduleLogic.route(for: w), let fire = fireDate(w, calendar: calendar),
                  fire > now, fire <= limit, seen.insert(w.id.lowercased()).inserted else { return nil }
            return Request(id: identifier(entryId: w.id), entryId: w.id, sessionId: w.sessionId, fireAt: fire,
                           title: String(localized: "workout.reminder.title", defaultValue: "Your workout is ready"),
                           body: body(w), route: route.absoluteString)
        }.sorted { $0.fireAt < $1.fireAt }
    }

    /// Wanted set plus what to remove from `pendingIds` (only ids with our prefix are ever removed).
    static func plan(entries: [ScheduledWorkout], pendingIds: [String], now: Date, calendar: Calendar = .current) -> Plan {
        let wanted = requests(entries: entries, now: now, calendar: calendar)
        let keep = Set(wanted.map(\.id))
        let stale = pendingIds.filter { $0.hasPrefix(idPrefix) && !keep.contains($0) }
        return Plan(add: wanted, removeIds: stale)
    }
}
