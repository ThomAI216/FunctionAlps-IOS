import Foundation

/// When Home asks for the check-in with a card of its own (owner, 2026-12-25): the morning's from the start of the day, the evening's from
/// six, each until it is done. In between Home stays quiet: Orbi and the six signals are always a way in.
struct HomeCheckin: Sendable, Equatable {
    static let dayStarts = 4
    static let eveningFrom = 18

    /// How much of a day has been told.
    enum Told: Sendable, Equatable { case nothing, part, whole }
    struct Day: Sendable, Equatable, Identifiable {
        let id: String
        let told: Told
    }

    let slot: MomentSlot
    /// The last seven days, today at the end.
    let week: [Day]
    /// Days in a row with a check-in: today counts once it has one.
    let streak: Int
    let toldToday: Bool

    /// The check-in to ask for at this hour; nil when it is done, or when it is not the time for one.
    static func due(hour: Int, done: (MomentSlot) -> Bool) -> MomentSlot? {
        switch hour {
        case dayStarts..<MomentSlot.dailyFromHour: done(.morning) || done(.evening) ? nil : .morning
        case eveningFrom...: done(.evening) ? nil : .evening
        default: nil
        }
    }

    init?(today: TodaySnapshot, hour: Int, calendar: Calendar = .current) {
        guard let slot = Self.due(hour: hour, done: today.isDone) else { return nil }
        self.slot = slot
        toldToday = MomentSlot.order.contains(where: today.isDone)
        streak = CheckinStreak.days(history: today.history, todayDone: toldToday, today: today.day, calendar: calendar)
        let done = Set(today.history.filter(\.isFunctionalDone).map(\.day))
        guard let now = CheckinStreak.date(today.day, calendar: calendar) else { return nil }
        let told: Told = toldToday ? .part : .nothing
        week = (0..<7).reversed().compactMap { ago in
            guard let date = calendar.date(byAdding: .day, value: -ago, to: now) else { return nil }
            let day = ISO8601.dayString(date, calendar: calendar)
            return Day(id: day, told: ago == 0 ? told : done.contains(day) ? .whole : .nothing)
        }
    }

    // MARK: Its words

    var title: String {
        slot == .morning ? String(localized: "home.checkinCard.morning", defaultValue: "Morning check-in")
            : String(localized: "home.checkinCard.evening", defaultValue: "Evening check-in")
    }

    var line: String {
        if slot == .morning { return String(localized: "home.checkinCard.morning.line", defaultValue: "A few answers, and your day has its starting point.") }
        return toldToday ? String(localized: "home.checkinCard.evening.half", defaultValue: "This morning is noted. A few answers complete the day.")
            : String(localized: "home.checkinCard.evening.line", defaultValue: "A few answers before the day ends.")
    }

    /// Home reads fourteen days: a longer row is not counted, only said.
    static let counted = 13

    var row: String {
        if streak >= Self.counted { return String(localized: "home.checkinCard.row.long", defaultValue: "Day after day: keep it going") }
        if toldToday {
            return streak > 1 ? String(localized: "home.checkinCard.row.days", defaultValue: "\(streak) days in a row")
                : String(localized: "home.checkinCard.row.today", defaultValue: "Today is on its way")
        }
        switch streak {
        case 0: return String(localized: "home.checkinCard.row.start", defaultValue: "Start a new row today")
        case 1: return String(localized: "home.checkinCard.row.second", defaultValue: "Yesterday is in, make it two")
        default: return String(localized: "home.checkinCard.row.next", defaultValue: "\(streak) days in a row, make it \(streak + 1)")
        }
    }
}
