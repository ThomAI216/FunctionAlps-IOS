import Foundation

/// The one question about food after a short night. The night is judged by the server's own focus cell, never here.
enum ShortNight {
    /// The matrix cells of the short / poor night row (`_shared/focus/matrix.ts`: P1 to P5, PX when the feeling was skipped).
    static let cells: Set<String> = ["P1", "P2", "P3", "P4", "P5", "PX"]

    /// The morning is checked in and the server read its night as a poor one.
    static func isRead(_ focus: TodayFocus?) -> Bool {
        guard let focus, !focus.needsCheckin, let cell = focus.cell else { return false }
        return cells.contains(cell.id)
    }

    /// Ask only while it can still change something, on a saved week, on a day nobody changed, and once a day.
    static func asks(focus: TodayFocus?, saved: Bool, day: FoodDay?, answered: String?, hour: Int) -> Bool {
        guard isRead(focus), saved, hour < HomeLayout.eveningHour, let day, day.date == focus?.day, day.change == nil else { return false }
        return answered != day.date
    }
}
