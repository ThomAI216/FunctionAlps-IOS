import Foundation

/// The notification map — what the phone schedules, from the member's preferences and today's state.
/// Pure and tested: the scheduler only turns this plan into UNNotificationRequests.
///
/// Local (this file) · Server (`push-send` on CM OS: practitioner message · approved report · care-plan
/// change · a meal that needs input). Rule: a reminder is never scheduled for something already done.
enum NotificationPlanner {
    enum Kind: String, Sendable, CaseIterable {
        /// Retired 2026-09-30 (one check-in a day, in the evening) — never planned; kept, like midday, so
        /// `apply()` still recognises and clears the morning requests a previous build left pending.
        case morningCheckin = "checkin.morning"
        /// Retired — never planned. The case stays so `apply()` still recognises (and clears) the
        /// midday requests a previous build left pending on the phone.
        case middayCheckin = "checkin.midday"
        case eveningCheckin = "checkin.evening"
        case lunchNotLogged = "meal.lunch"
        case dinnerNotLogged = "meal.dinner"
        case mealReaction = "meal.reaction"
        case weeklySummary = "weekly"
        case wearableStale = "wearable.stale"
        /// The Foundation Track's three daily texts (days 1–14), at the member's own times.
        case trackMorning = "track.morning"
        case trackMidday = "track.midday"
        case trackEvening = "track.evening"
        /// One grouped reminder per supplement moment (`SupplementReminders`), with a "Taken" button.
        case supplements = "supp"
        /// A walk after a meal, counted by the phone or a watch: said once, right away; never planned ahead.
        case walk = "walk"
        /// Orbi has a question (docs/orbi-coach.md): only once they allowed it, one at a time, and it says nothing of what it is about.
        case orbiCoach = "orbi.coach"

        /// Its card and its buttons.
        var family: NoteFamily {
            switch self {
            case .morningCheckin, .middayCheckin, .eveningCheckin: .evening
            case .lunchNotLogged, .dinnerNotLogged: .meal
            case .mealReaction: .felt
            case .weeklySummary: .week
            case .wearableStale: .health
            case .supplements: .supplements
            case .walk: .walk
            case .orbiCoach: .orbi
            case .trackMorning, .trackMidday, .trackEvening: .words
            }
        }

        /// No sound and the screen stays dark: what nobody chose an hour for.
        var isQuiet: Bool {
            switch self {
            case .lunchNotLogged, .dinnerNotLogged, .mealReaction, .weeklySummary, .wearableStale, .orbiCoach, .walk: true
            default: false
            }
        }
    }

    struct Planned: Sendable, Equatable, Identifiable {
        let id: String            // stable: "<kind>.<day>" or "meal.reaction.<mealId>"
        let kind: Kind
        let fireAt: Date
        let title: String
        let body: String
        let route: String         // functionalps://…
        let threadId: String
        /// Extra string payload for the notification's `userInfo` (the supplement group's moment, day and ids).
        var extra: [String: String] = [:]
    }

    /// What the plan needs to know about today (and the recent days).
    struct State: Sendable, Equatable {
        var now: Date
        var momentsDone: Set<MomentSlot> = []
        /// Meals logged today, by logged-at.
        var mealsToday: [Date] = []
        /// Meals logged in the last 4 hours that have no reaction yet: (id, loggedAt).
        var unratedRecentMeals: [(id: String, loggedAt: Date)] = []
        var appleHealthConnected = false
        var appleHealthLastSync: Date?
        /// "Apple Health" in Settings.
        var healthReminder = true
        /// The Foundation Track while the member is on it (days 1–14); nil otherwise.
        var track: TrackReminderPlan?
        /// The member's supplements as last read (`member_supplements`); empty = no supplement reminders.
        var supplements: [Supplement] = []
        /// When the member eats, from their food life; nil = the fixed times.
        var mealTimes: MealReminderTimes?
        /// The day Orbi will have a question ("yyyy-MM-dd"); nil = none, or not allowed.
        var coachDay: String?

        static func == (a: State, b: State) -> Bool {
            a.now == b.now && a.momentsDone == b.momentsDone && a.mealsToday == b.mealsToday && a.appleHealthConnected == b.appleHealthConnected
                && a.appleHealthLastSync == b.appleHealthLastSync && a.unratedRecentMeals.map(\.id) == b.unratedRecentMeals.map(\.id)
                && a.track == b.track && a.supplements == b.supplements && a.mealTimes == b.mealTimes && a.coachDay == b.coachDay
        }
    }

    static let reactionDelay: TimeInterval = 2.5 * 3600
    static let horizonDays = 7

    /// The full plan for the next `horizonDays` days (today's already-done items dropped, past times dropped).
    static func plan(prefs: NotificationPrefs, state: State, calendar: Calendar = .current) -> [Planned] {
        var out: [Planned] = []
        let now = state.now
        let today = calendar.startOfDay(for: now)

        for offset in 0..<horizonDays {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today) else { continue }
            let dayKey = ISO8601.dayString(day, calendar: calendar)
            let isToday = offset == 0

            func at(_ hhmm: String) -> Date? {
                guard let p = NotificationPrefs.parse(hhmm) else { return nil }
                return calendar.date(bySettingHour: p.hour, minute: p.minute, second: 0, of: day)
            }
            func add(_ kind: Kind, _ fireAt: Date?, _ title: String, _ body: String, _ route: String) {
                guard let fireAt, fireAt > now else { return }
                out.append(Planned(id: "\(kind.rawValue).\(dayKey)", kind: kind, fireAt: fireAt, title: title, body: body, route: route, threadId: kind.rawValue))
            }

            // The Foundation Track (days 1–14): the day's texts at the member's own times — morning = wake + 15,
            // midday = lunch + 45, evening = bedtime − 45 (`TrackLogic.pushMinute`), quiet hours respected
            // (`TrackLogic.quietAdjusted`). The evening one follows the evening switch and, that day, REPLACES
            // the evening check-in reminder (its texts end with the check-in). A tap opens Home, where the day is.
            var trackEvening = false
            if let track = state.track, (1...max(track.days, 1)).contains(track.today + offset), let pushes = track.pushes[track.today + offset] {
                let moments: [(TrackMoment, Kind)] = [(.morning, .trackMorning), (.midday, .trackMidday), (.evening, .trackEvening)]
                for (moment, kind) in moments {
                    guard let push = pushes[moment], TrackLogic.pushApplies(push, reviewUnlocked: track.reviewUnlocked),
                          moment != .evening || prefs.eveningEnabled,
                          let minute = TrackLogic.pushMinute(moment, wake: track.wake, lunch: track.lunch, bedtime: track.bedtime) else { continue }
                    if moment == .evening { trackEvening = true }
                    let adjusted = TrackLogic.quietAdjusted(minute, moment: moment, prefs: prefs)
                    add(kind, calendar.date(byAdding: .minute, value: adjusted, to: day),
                        String(localized: "notif.track.title", defaultValue: "Your Foundation Track"),
                        TrackLogic.pushBody(push, plan: track), "functionalps://foundation")
                }
            }

            // ONE check-in a day, in the evening: the day you lived, digestion included. Skipped today when
            // it is already done. Morning and midday are never planned (retired), whatever the stored prefs say.
            if prefs.eveningEnabled, !trackEvening, !(isToday && state.momentsDone.contains(.evening)) {
                add(.eveningCheckin, at(prefs.eveningTime),
                    String(localized: "notif.evening.title", defaultValue: "How was your day?"),
                    String(localized: "notif.evening.body", defaultValue: "Tell Orbi, or tap your answers."),
                    "functionalps://checkin/evening")
            }

            // Meals not logged — an hour after the member's own lunch and dinner when their food life tells them, else lunch 13:30
            // (window 11:00–13:30) and dinner 20:15 (window 17:30–20:15); skipped when a meal fell in the window.
            // Three days ahead only: when the app is not opened any more, they rest (`NotificationRhythm.mealDays`).
            if prefs.mealRemindersEnabled, offset < NotificationRhythm.mealDays {
                func logged(from start: String, to end: String) -> Bool {
                    guard isToday, let from = at(start), let to = at(end) else { return false }
                    return state.mealsToday.contains { $0 >= from && $0 <= to }
                }
                let own = state.mealTimes?.day(dayKey, weekday: (calendar.component(.weekday, from: day) + 5) % 7 + 1)
                /// The reminder's time, and from when a logged meal counts as this one.
                func times(_ meal: Int?, fixed: String, from: String) -> (from: String, at: String) {
                    guard let own, let meal, let minute = MealReminderTimes.reminder(after: meal, on: own, prefs: prefs) else { return (from, fixed) }
                    let early = min(DialClock.minutes(from) ?? 0, max(0, meal - MealReminderTimes.wait))
                    return (DialClock.text(early), DialClock.text(minute))
                }
                let lunch = times(own?.lunch, fixed: "13:30", from: "11:00")
                let dinner = times(own?.dinner, fixed: "20:15", from: "17:30")
                if !logged(from: lunch.from, to: lunch.at) {
                    add(.lunchNotLogged, at(lunch.at),
                        String(localized: "notif.lunch.title", defaultValue: "And lunch?"),
                        String(localized: "notif.lunch.body", defaultValue: "A photo or a few words is enough."), NotePage.mealPhoto)
                }
                if !logged(from: dinner.from, to: dinner.at) {
                    add(.dinnerNotLogged, at(dinner.at),
                        String(localized: "notif.dinner.title", defaultValue: "And dinner?"),
                        String(localized: "notif.dinner.body", defaultValue: "A photo or a few words is enough."), NotePage.mealPhoto)
                }
            }

            if state.coachDay == dayKey {
                add(.orbiCoach, at("18:30"),
                    String(localized: "notif.orbi.title", defaultValue: "I have a question for you"),
                    String(localized: "notif.orbi.body", defaultValue: "Whenever you like."),
                    NotePage.orbi)
            }

            // Weekly summary — Sunday 18:00.
            if prefs.weeklySummaryEnabled, calendar.component(.weekday, from: day) == 1 {
                add(.weeklySummary, at("18:00"),
                    String(localized: "notif.weekly.title", defaultValue: "Your week is here"),
                    String(localized: "notif.weekly.body", defaultValue: "Seven days, at a glance."),
                    "functionalps://trends")
            }
        }

        // Supplements: one grouped reminder per moment that has something due, quiet hours respected.
        out += SupplementReminders.plan(supplements: state.supplements, prefs: prefs, now: now, calendar: calendar)

        // 2.5 h after each recent meal with no reaction yet.
        if prefs.postMealFollowupEnabled {
            for meal in state.unratedRecentMeals {
                let fireAt = meal.loggedAt.addingTimeInterval(reactionDelay)
                guard fireAt > now else { continue }
                out.append(Planned(id: "\(Kind.mealReaction.rawValue).\(meal.id)", kind: .mealReaction, fireAt: fireAt,
                                   title: String(localized: "notif.reaction.title", defaultValue: "How do you feel?"),
                                   body: reactionWords(of: meal.loggedAt, calendar: calendar),
                                   route: "functionalps://meal/\(meal.id)?rate=1", threadId: Kind.mealReaction.rawValue))
            }
        }

        // Apple Health silent for 3 days.
        if state.healthReminder, state.appleHealthConnected, let last = state.appleHealthLastSync {
            let fireAt = last.addingTimeInterval(3 * 86_400)
            if fireAt > now {
                out.append(Planned(id: "\(Kind.wearableStale.rawValue).\(ISO8601.dayString(fireAt, calendar: calendar))", kind: .wearableStale, fireAt: fireAt,
                                   title: String(localized: "notif.stale.title", defaultValue: "Your nights no longer reach me"),
                                   body: String(localized: "notif.stale.body", defaultValue: "Open the app once and everything catches up."),
                                   route: "functionalps://devices", threadId: Kind.wearableStale.rawValue))
            }
        }

        return out.sorted { $0.fireAt < $1.fireAt }
    }

    /// "It was your meal of 12:40."
    static func reactionWords(of meal: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.hour, .minute], from: meal)
        let clock = String(format: "%d:%02d", c.hour ?? 0, c.minute ?? 0)
        return String(localized: "notif.reaction.body", defaultValue: "It was your meal of \(clock).")
    }

    /// Quiet hours: a reminder that would fire inside them moves to the end of the window (same day, or next morning).
    static func respectingQuietHours(_ plan: [Planned], prefs: NotificationPrefs, calendar: Calendar = .current) -> [Planned] {
        guard prefs.quietHoursEnabled, let start = NotificationPrefs.parse(prefs.quietStart), let end = NotificationPrefs.parse(prefs.quietEnd) else { return plan }
        let startMin = start.hour * 60 + start.minute, endMin = end.hour * 60 + end.minute
        return plan.map { p in
            let m = calendar.component(.hour, from: p.fireAt) * 60 + calendar.component(.minute, from: p.fireAt)
            let inside = startMin <= endMin ? (m >= startMin && m < endMin) : (m >= startMin || m < endMin)
            guard inside else { return p }
            var day = calendar.startOfDay(for: p.fireAt)
            if startMin > endMin, m >= startMin, let next = calendar.date(byAdding: .day, value: 1, to: day) { day = next }
            guard let moved = calendar.date(bySettingHour: end.hour, minute: end.minute, second: 0, of: day) else { return p }
            return Planned(id: p.id, kind: p.kind, fireAt: moved, title: p.title, body: p.body, route: p.route, threadId: p.threadId, extra: p.extra)
        }
    }
}
