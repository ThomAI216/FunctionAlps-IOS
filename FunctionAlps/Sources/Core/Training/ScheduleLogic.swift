import Foundation

/// The member's workout calendar, as pure functions: which workout is "next", the week grouped by day, past / today /
/// upcoming, time text. No clock, no network — `now` and the calendar come in, so it is tested.
enum ScheduleLogic {
    enum Relation: Sendable, Equatable { case past, today, upcoming }

    struct DaySection: Sendable, Equatable, Identifiable {
        let day: String           // YYYY-MM-DD
        let date: Date            // start of that day
        let offset: Int           // days from today (0 = today)
        let entries: [ScheduledWorkout]
        var id: String { day }
    }

    /// How many days back and forward the service reads: yesterday … today + 13.
    static let daysBack = 1
    static let daysForward = 13

    /// The `from`/`to` day strings for a load around `now`.
    static func range(now: Date, calendar: Calendar = .current) -> (from: String, to: String) {
        let today = calendar.startOfDay(for: now)
        let from = calendar.date(byAdding: .day, value: -daysBack, to: today) ?? today
        let to = calendar.date(byAdding: .day, value: daysForward, to: today) ?? today
        return (ISO8601.dayString(from, calendar: calendar), ISO8601.dayString(to, calendar: calendar))
    }

    /// Minutes after midnight for `HH:mm` (seconds ignored); nil for no time or junk.
    static func minutes(ofTime time: String?) -> Int? {
        guard let time, let p = NotificationPrefs.parse(String(time.prefix(5))) else { return nil }
        return p.hour * 60 + p.minute
    }

    /// "18:00", or nil when the entry has no set time (the view then says "Today" / the day).
    static func timeText(_ w: ScheduledWorkout) -> String? {
        minutes(ofTime: w.startTime).map { String(format: "%02d:%02d", $0 / 60, $0 % 60) }
    }

    static func relation(ofDay day: String, today: String) -> Relation {
        day < today ? .past : (day == today ? .today : .upcoming)   // ISO days sort as text
    }

    /// Earliest first by time; entries without a time go last; ties keep the server's order.
    static func sortedByTime(_ entries: [ScheduledWorkout]) -> [ScheduledWorkout] {
        entries.enumerated().sorted { a, b in
            let ma = minutes(ofTime: a.element.startTime), mb = minutes(ofTime: b.element.startTime)
            switch (ma, mb) {
            case let (x?, y?): return x != y ? x < y : a.offset < b.offset
            case (_?, nil): return true
            case (nil, _?): return false
            case (nil, nil): return a.offset < b.offset
            }
        }.map(\.element)
    }

    /// Today's workout the Home card shows: among today's open (sent) entries, the earliest whose time has not passed
    /// (no set time never passes); when every timed one has passed, the first of the day. Nil when nothing is open today.
    static func nextToday(_ entries: [ScheduledWorkout], now: Date, calendar: Calendar = .current) -> ScheduledWorkout? {
        let today = ISO8601.dayString(now, calendar: calendar)
        let open = sortedByTime(entries.filter { $0.scheduledOn == today && $0.isOpen })
        guard !open.isEmpty else { return nil }
        let c = calendar.dateComponents([.hour, .minute], from: now)
        let nowMinutes = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        return open.first { entry in
            guard let m = minutes(ofTime: entry.startTime) else { return true }
            return m >= nowMinutes
        } ?? open.first
    }

    /// The next `days` days from today (today included), one section per day that has something to show, in order.
    /// Skipped entries are left out; done ones stay (with their check).
    static func week(_ entries: [ScheduledWorkout], now: Date, days: Int = 7, calendar: Calendar = .current) -> [DaySection] {
        let today = calendar.startOfDay(for: now)
        var out: [DaySection] = []
        for offset in 0..<max(0, days) {
            guard let date = calendar.date(byAdding: .day, value: offset, to: today) else { continue }
            let day = ISO8601.dayString(date, calendar: calendar)
            let items = sortedByTime(entries.filter { $0.scheduledOn == day && $0.status != .skipped && $0.status != .other })
            if !items.isEmpty { out.append(DaySection(day: day, date: date, offset: offset, entries: items)) }
        }
        return out
    }

    /// The deep link a workout opens: the session with the calendar entry carried along (`?entry=<id>`).
    static func route(for w: ScheduledWorkout) -> URL? {
        guard UUID(uuidString: w.sessionId) != nil, UUID(uuidString: w.id) != nil else { return nil }
        return URL(string: "functionalps://training/\(w.sessionId.lowercased())?entry=\(w.id.lowercased())")
    }

    /// The `entry` of a `training/<id>?entry=<uuid>` link; nil when absent or not a UUID.
    static func entryId(in url: URL) -> String? {
        let value = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "entry" }?.value
        return value.flatMap { UUID(uuidString: $0) != nil ? $0.lowercased() : nil }
    }
}
