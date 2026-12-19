import Foundation

/// Plain values the Home view model fills from what it already loads. No app model types, so it stays Sendable + Equatable.
struct HomeTilesInput: Sendable, Equatable {
    /// One `patient_daily_checkins` row, markers 0–100 as stored (Models/Today.swift `DailyCheckin`).
    struct Day: Sendable, Equatable {
        let day: String            // YYYY-MM-DD
        let energy: Int?           // 0–100
        let gut: Int?              // 0–100
    }
    /// One supplement tick today.
    struct SupplementTick: Sendable, Equatable {
        let momentId: String       // SupplementMoment.rawValue
        let label: String          // "Morning"
        let taken: Bool
    }

    var today: String
    /// Last 14 daily rows, oldest first (today included when it exists).
    var checkinHistory: [Day] = []
    var routineDone: Int? = nil
    var routineTotal: Int? = nil
    var routineStreak: Int? = nil
    var supplements: [SupplementTick] = []
    var stepsToday: Double? = nil
    /// Mon…Sun; empty or not 7 long = no week chart.
    var stepsWeek: [Double?] = []
    /// Hours per night, oldest first.
    var sleepNights: [Double] = []
    var lastNightSleepHours: Double? = nil
    /// 0 = Monday … 6 = Sunday.
    var weekdayIndex: Int = 0
}

// MARK: App-type mapping

extension HomeTilesInput {
    /// History rows, with today's check-in appended when the history does not carry it yet.
    static func days(from history: [DailyCheckin], today: DailyCheckin? = nil) -> [Day] {
        var rows = history.map { Day(day: $0.day, energy: $0.energy, gut: $0.gutOverall) }
        if let today, !rows.contains(where: { $0.day == today.day }) {
            rows.append(Day(day: today.day, energy: today.energy, gut: today.gutOverall))
        }
        return rows.sorted { $0.day < $1.day }
    }

    static func supplements(from rows: [SupplementLogic.Row]) -> [SupplementTick] {
        rows.map { SupplementTick(momentId: $0.moment.rawValue, label: $0.moment.displayName, taken: $0.taken) }
    }

    /// 0 = Monday … 6 = Sunday for a date.
    static func weekdayIndex(of date: Date, calendar: Calendar = .current) -> Int {
        (calendar.component(.weekday, from: date) + 5) % 7   // Calendar: 1 = Sunday
    }
}

// MARK: Builder

enum HomeTiles {
    static let maxDots = 12
    static let maxPoints = 14

    static func build(_ input: HomeTilesInput, locale: Locale = .current) -> [HomeTile] {
        [energy(input), sleep(input, locale: locale), digestion(input), actions(input), supplements(input), steps(input, locale: locale)]
    }

    private static func tile(_ kind: HomeTile.Kind, title: String, value: String?, unit: String?, caption: String,
                             chart: MetricChart?, spoken: String?) -> HomeTile {
        let a11y = (value != nil ? spoken : nil)
            ?? String(localized: "home.tile.a11y.empty", defaultValue: "\(title), no data. \(caption)")
        return HomeTile(kind: kind, title: title, value: value, unit: unit, caption: caption, chart: chart, accessibilityLabel: a11y)
    }

    private static func todayRow(_ input: HomeTilesInput) -> HomeTilesInput.Day? {
        input.checkinHistory.first { $0.day == input.today }
    }

    // MARK: energy
    static func energy(_ i: HomeTilesInput) -> HomeTile {
        let title = String(localized: "home.tile.energy.title", defaultValue: "Energy")
        let points = i.checkinHistory.suffix(maxPoints).compactMap { $0.energy.map { Double($0) / 10 } }
        let chart: MetricChart? = points.count >= 2 ? .line(points: points, range: 0...10) : nil
        guard let raw = todayRow(i)?.energy else {
            return tile(.energy, title: title, value: nil, unit: nil,
                        caption: String(localized: "home.tile.noCheckin", defaultValue: "No check-in yet"), chart: chart, spoken: nil)
        }
        let v = Int((Double(raw) / 10).rounded())
        let caption = String(localized: "home.tile.energy.caption", defaultValue: "Last 14 days of check-ins")
        return tile(.energy, title: title, value: "\(v)", unit: "/10", caption: caption, chart: chart,
                    spoken: String(localized: "home.tile.energy.a11y", defaultValue: "\(title), \(v) out of 10. \(caption)"))
    }

    // MARK: sleep
    static func sleep(_ i: HomeTilesInput, locale: Locale) -> HomeTile {
        let title = String(localized: "home.tile.sleep.title", defaultValue: "Sleep")
        let nights = Array(i.sleepNights.suffix(maxPoints))
        let chart: MetricChart? = nights.count >= 2 ? .bars(values: nights, highlight: nights.count - 1) : nil
        guard let h = i.lastNightSleepHours, h > 0 else {
            return tile(.sleep, title: title, value: nil, unit: nil,
                        caption: String(localized: "home.tile.sleep.empty", defaultValue: "No sleep recorded yet"), chart: chart, spoken: nil)
        }
        let text = h.formatted(.number.precision(.fractionLength(1)).locale(locale))
        let caption = String(localized: "home.tile.sleep.caption", defaultValue: "Last 14 nights")
        return tile(.sleep, title: title, value: text, unit: String(localized: "home.tile.sleep.unit", defaultValue: " h"),
                    caption: caption, chart: chart,
                    spoken: String(localized: "home.tile.sleep.a11y", defaultValue: "\(title), \(text) hours. \(caption)"))
    }

    // MARK: digestion
    static func digestion(_ i: HomeTilesInput) -> HomeTile {
        let title = String(localized: "home.tile.digestion.title", defaultValue: "Digestion")
        guard let raw = todayRow(i)?.gut else {
            return tile(.digestion, title: title, value: nil, unit: nil,
                        caption: String(localized: "home.tile.noCheckin", defaultValue: "No check-in yet"), chart: nil, spoken: nil)
        }
        let v = min(max(raw, 0), 100)
        let caption = String(localized: "home.tile.digestion.caption", defaultValue: "Gut score today")
        return tile(.digestion, title: title, value: "\(v)", unit: "/100", caption: caption,
                    chart: .gauge(fraction: Double(v) / 100),
                    spoken: String(localized: "home.tile.digestion.a11y", defaultValue: "\(title), \(v) out of 100. \(caption)"))
    }

    // MARK: actions
    static func actions(_ i: HomeTilesInput) -> HomeTile {
        let title = String(localized: "home.tile.actions.title", defaultValue: "Today's actions")
        guard let total = i.routineTotal, total > 0, let rawDone = i.routineDone else {
            return tile(.actions, title: title, value: nil, unit: nil,
                        caption: String(localized: "home.tile.actions.empty", defaultValue: "No actions today"), chart: nil, spoken: nil)
        }
        let done = min(max(rawDone, 0), total)
        let caption: String
        if let streak = i.routineStreak, streak >= 2 {
            caption = String(localized: "home.tile.actions.streak", defaultValue: "\(streak)-day streak")
        } else {
            caption = String(localized: "home.tile.actions.today", defaultValue: "Today's routine")
        }
        let drawnTotal = min(total, maxDots)
        return tile(.actions, title: title, value: "\(done)", unit: "/\(total)", caption: caption,
                    chart: .dots(filled: min(done, drawnTotal), total: drawnTotal),
                    spoken: String(localized: "home.tile.actions.a11y", defaultValue: "\(title), \(done) of \(total) done. \(caption)"))
    }

    // MARK: supplements
    static func supplements(_ i: HomeTilesInput) -> HomeTile {
        let title = String(localized: "home.tile.supplements.title", defaultValue: "Supplements")
        let due = i.supplements.count
        guard due > 0 else {
            return tile(.supplements, title: title, value: nil, unit: nil,
                        caption: String(localized: "home.tile.supplements.empty", defaultValue: "Nothing to take today"), chart: nil, spoken: nil)
        }
        let taken = i.supplements.filter(\.taken).count
        // One pill per moment, in the given order; done when everything due at that moment is taken.
        var order: [String] = []
        var byMoment: [String: (label: String, all: Bool)] = [:]
        for t in i.supplements {
            if let cur = byMoment[t.momentId] { byMoment[t.momentId] = (cur.label, cur.all && t.taken) }
            else { order.append(t.momentId); byMoment[t.momentId] = (t.label, t.taken) }
        }
        let pills = order.compactMap { id in byMoment[id].map { MetricPill(id: id, label: $0.label, done: $0.all) } }
        let caption = String(localized: "home.tile.supplements.caption", defaultValue: "Taken today")
        return tile(.supplements, title: title, value: "\(taken)", unit: "/\(due)", caption: caption, chart: .pills(pills),
                    spoken: String(localized: "home.tile.supplements.a11y", defaultValue: "\(title), \(taken) of \(due) taken. \(caption)"))
    }

    // MARK: steps
    static func steps(_ i: HomeTilesInput, locale: Locale) -> HomeTile {
        let title = String(localized: "home.tile.steps.title", defaultValue: "Steps")
        var chart: MetricChart?
        if i.stepsWeek.count == 7 {
            chart = .week(values: i.stepsWeek.map { $0 ?? 0 }, labels: weekdayLabels(locale: locale), highlight: (0..<7).contains(i.weekdayIndex) ? i.weekdayIndex : nil)
        }
        guard let s = i.stepsToday, s >= 0 else {
            return tile(.steps, title: title, value: nil, unit: nil,
                        caption: String(localized: "home.tile.steps.empty", defaultValue: "Connect Apple Health"), chart: chart, spoken: nil)
        }
        let text = s.formatted(.number.grouping(.automatic).precision(.fractionLength(0)).locale(locale))
        let caption = String(localized: "home.tile.steps.caption", defaultValue: "Apple Health")
        return tile(.steps, title: title, value: text, unit: nil, caption: caption, chart: chart,
                    spoken: String(localized: "home.tile.steps.a11y", defaultValue: "\(title), \(text). \(caption)"))
    }

    /// One-letter weekday labels, Monday first.
    static func weekdayLabels(locale: Locale) -> [String] {
        var cal = Calendar(identifier: .gregorian)
        cal.locale = locale
        let s = cal.veryShortStandaloneWeekdaySymbols   // Sunday first
        guard s.count == 7 else { return ["M", "T", "W", "T", "F", "S", "S"] }
        return Array(s[1...6]) + [s[0]]
    }
}
