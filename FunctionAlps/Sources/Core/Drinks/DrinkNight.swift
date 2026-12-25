import Foundation

/// The day a drink belongs to runs from four in the morning to four in the morning (owner, 2026-12-25): a glass at 00:24 is of the evening before.
/// The phone says the day, for reading and for writing; the server takes it as it is, within a day of the clock (docs/FOOD_LIFE.md, "Drinks").
enum DrinkNight {
    static let start = 240
    /// Minutes of a drink's day: from 04:00 to 04:00 the next morning.
    static let whole = start..<(start + 1440)

    static func day(of date: Date, calendar: Calendar = .current) -> String {
        let early = calendar.component(.hour, from: date) * 60 < start
        return PlanLogic.dayKey(early ? calendar.date(byAdding: .day, value: -1, to: date) ?? date : date, calendar: calendar)
    }

    /// 00:24 is minute 1464 of the day it belongs to.
    static func minute(of date: Date, calendar: Calendar = .current) -> Int {
        let clock = DrinkLogic.minute(of: date, calendar: calendar)
        return clock < start ? clock + 1440 : clock
    }

    /// Hours after that day's midnight. One that an older app wrote under the new day (00:24 as 0.4) keeps its place there, at the left edge.
    static func hours(_ date: Date, on day: String, calendar: Calendar = .current) -> Double {
        let clock = Double(DrinkLogic.minute(of: date, calendar: calendar)) / 60
        guard let from = PlanLogic.date(from: day, calendar: calendar), let to = PlanLogic.date(from: PlanLogic.dayKey(date, calendar: calendar), calendar: calendar) else { return clock }
        return clock + Double(calendar.dateComponents([.day], from: from, to: to).day ?? 0) * 24
    }

    /// The moment a minute of that day names, never later than now.
    static func date(day: String, minute: Int, now: Date, calendar: Calendar = .current) -> Date {
        guard let noon = PlanLogic.date(from: day, calendar: calendar), let that = calendar.date(byAdding: .day, value: minute / 1440, to: noon) else { return now }
        return min(now, calendar.date(bySettingHour: minute % 1440 / 60, minute: minute % 60, second: 0, of: that) ?? now)
    }
}
