import Foundation

/// The day as the member reads it: "Thursday 12 Nov" (the order and the words follow the app's language).
enum CheckinDayLabel {
    /// `dayString` is `YYYY-MM-DD`. Nil when it is not a day.
    static func text(forDay dayString: String, locale: Locale = .current, calendar: Calendar = .current) -> String? {
        let parts = dayString.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var components = DateComponents()
        components.year = parts[0]
        components.month = parts[1]
        components.day = parts[2]
        components.hour = 12
        guard let date = calendar.date(from: components) else { return nil }
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.setLocalizedDateFormatFromTemplate("EEEEdMMM")
        return formatter.string(from: date)
    }

    /// The day before `dayString`, as `YYYY-MM-DD`.
    static func previousDay(of dayString: String, calendar: Calendar = .current) -> String? {
        let parts = dayString.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var components = DateComponents()
        components.year = parts[0]
        components.month = parts[1]
        components.day = parts[2]
        components.hour = 12
        guard let date = calendar.date(from: components), let previous = calendar.date(byAdding: .day, value: -1, to: date) else { return nil }
        return ISO8601.dayString(previous, calendar: calendar)
    }
}
