import Foundation

/// Which supplements Home puts forward now: those whose moment is within the hour, or came earlier today, and are not ticked.
enum SupplementDue {
    /// Minutes before its time that a moment counts as near.
    static let before = 60
    /// A night that begins after midnight still belongs to the evening before.
    private static let smallHours = 5 * 60

    struct Card: Equatable, Sendable {
        /// The latest moment that has come: the card speaks of this one.
        let moment: SupplementMoment
        /// Minutes after midnight.
        let minute: Int
        /// In the order of the day.
        let rows: [SupplementLogic.Row]

        var open: [SupplementLogic.Row] { rows.filter { !$0.taken } }
        var isDone: Bool { open.isEmpty }
    }

    /// A time as minutes since this morning's midnight: a bedtime of 00:15 is 24:15.
    static func along(_ minute: Int, _ moment: SupplementMoment) -> Int {
        let late = moment == .evening || moment == .bedtime || moment == .day
        return late && minute < smallHours ? minute + DialClock.day : minute
    }

    /// The time of one row: from the member's day when it is known, else the time of its reminder.
    static func minute(_ row: SupplementLogic.Row, day: SupplementDay?, times: SupplementTimes) -> Int {
        let known = day?.taken.first { $0.id == row.id && !$0.ticked }?.minute
        let usual = DialClock.minutes(times.time(for: row.moment)) ?? 0
        return along(known ?? usual, row.moment)
    }

    /// `now`: minutes after midnight. `kept`: rows ticked on the card itself, which stay on it until it leaves.
    /// Nil = nothing near, nothing open, nothing just ticked.
    static func card(_ rows: [SupplementLogic.Row], day: SupplementDay?, times: SupplementTimes, now: Int, kept: Set<String> = []) -> Card? {
        let timed = rows.map { (row: $0, minute: minute($0, day: day, times: times)) }
        let open = timed.filter { !$0.row.taken && $0.minute - before <= now }
        let shown = timed.filter { item in item.row.taken ? kept.contains(item.row.id) : item.minute - before <= now }
        guard let lead = (open.isEmpty ? shown : open).max(by: { $0.minute < $1.minute }) else { return nil }
        let same = (open.isEmpty ? shown : open).filter { $0.row.moment == lead.row.moment }
        let first = same.map(\.minute).min() ?? lead.minute
        let ordered = shown.enumerated().sorted { a, b in
            a.element.row.moment.rank == b.element.row.moment.rank ? a.offset < b.offset : a.element.row.moment.rank < b.element.row.moment.rank
        }
        return Card(moment: lead.row.moment, minute: DialClock.wrap(first), rows: ordered.map(\.element.row))
    }
}
