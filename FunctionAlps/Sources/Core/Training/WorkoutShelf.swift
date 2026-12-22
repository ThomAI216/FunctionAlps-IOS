import Foundation

/// How the workout library is laid out: which workout stands first, and the words on a card. Pure, so it is tested.
enum WorkoutShelf {
    /// The workout at the top of the page.
    struct Lead: Equatable, Sendable {
        let item: WorkoutLibraryItem
        /// The calendar entry it comes from; nil when nobody planned one and the page simply starts somewhere.
        let entry: ScheduledWorkout?
        let isToday: Bool
    }

    /// The next workout the practice planned (today's first, then the days after) when it is in the library. Without one: a
    /// full-body beginner workout made for everyone, else the first of the list.
    static func lead(_ items: [WorkoutLibraryItem], entries: [ScheduledWorkout], now: Date, calendar: Calendar = .current) -> Lead? {
        let today = ISO8601.dayString(now, calendar: calendar)
        func item(for entry: ScheduledWorkout) -> WorkoutLibraryItem? {
            items.first { $0.id.lowercased() == entry.sessionId.lowercased() }
        }
        if let entry = ScheduleLogic.nextToday(entries, now: now, calendar: calendar), let found = item(for: entry) {
            return Lead(item: found, entry: entry, isToday: true)
        }
        let later = entries.filter { $0.isOpen && $0.scheduledOn > today }.sorted { $0.scheduledOn < $1.scheduledOn }
        for entry in later {
            if let found = item(for: entry) { return Lead(item: found, entry: entry, isToday: false) }
        }
        let start = items.first { $0.level == TrainingLevel.beginner.rawValue && $0.audience == "all" && $0.focus.contains("full_body") }
        return (start ?? items.first).map { Lead(item: $0, entry: nil, isToday: false) }
    }

    /// The title without its closing length ("Core for beginners · 10 min" → "Core for beginners"): the card says it below.
    static func title(_ raw: String) -> String {
        guard let cut = raw.range(of: #"\s*·\s*\d+\s*min\.?\s*$"#, options: .regularExpression) else { return raw }
        let short = String(raw[..<cut.lowerBound])
        return short.isEmpty ? raw : short
    }

    /// "20 min · Beginner", then who it was made for when it is not for everyone.
    static func detail(_ item: WorkoutLibraryItem) -> String {
        var parts: [String] = []
        if let minutes = item.estMinutes, minutes > 0 { parts.append(String(localized: "action.minutes", defaultValue: "\(minutes) min")) }
        if let raw = item.level, let level = TrainingLevel(rawValue: raw) { parts.append(level.title) }
        if item.audience != "all" { parts.append(TrainingLogic.audienceTitle(item.audience)) }
        return parts.joined(separator: " · ")
    }

    /// What a card lights: the area the focus tags name (it stands for the workout at a glance), else the known muscles.
    static func light(_ item: WorkoutLibraryItem) -> WorkoutLight {
        let named = TrainingLogic.light(focus: item.focus)
        return named.isEmpty ? WorkoutLight(primary: BodyMap.known(item.primaryMuscles), secondary: [], fromFocus: false) : named
    }

    /// One area is shown close up; more than one, or none, needs the whole figure (a crop between two areas has no head).
    static func showsWholeBody(_ light: WorkoutLight) -> Bool { light.areas.count != 1 }
}
