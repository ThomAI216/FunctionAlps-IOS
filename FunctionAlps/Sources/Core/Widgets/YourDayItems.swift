import Foundation

extension YourDaySnapshot {
    /// One line of the widget's list.
    struct Item: Equatable, Sendable, Identifiable {
        let id: String
        let name: String
        /// Nil: it has no time of its own.
        let minute: Int?
        /// Where it stands in the day, for something without a time.
        let place: Int
        let done: Bool

        var canTick: Bool { id.hasPrefix("habit.") || id.hasPrefix("track.") }
    }

    /// What the list shows: the thing of the moment, then what comes, then what is still open from earlier, then what is done, the last one
    /// first. So the member's own actions are all there, as in Orbi's widget and in the app.
    func items(at minute: Int, limit: Int) -> [Item] {
        let now = YourDayNow(self, at: minute)
        guard now.part != .night else { return [] }
        let open: [YourDayNow.Row] = (now.headRow.map { [$0] } ?? []) + now.rows
        var list: [Item] = open.map { row in
            Item(id: row.id, name: row.name, minute: row.minute, place: actions.first { $0.id == row.id }?.minute ?? row.minute ?? minute, done: false)
        }
        let passed = YourDayNow.span(wake, minute)
        let earlier = actions.filter { action in !action.done && !list.contains { $0.id == action.id } && YourDayNow.span(wake, action.minute) <= passed }
            .sorted { YourDayNow.span(wake, $0.minute) > YourDayNow.span(wake, $1.minute) }
        let finished = actions.filter(\.done).sorted { YourDayNow.span(wake, $0.minute) > YourDayNow.span(wake, $1.minute) }
        list += (earlier + finished).map { Item(id: $0.id, name: $0.name, minute: $0.timed && !$0.done ? $0.minute : nil, place: $0.minute, done: $0.done) }
        return Array(list.prefix(limit))
    }

    /// How much of the day's own actions is done; nil on a day without any.
    var share: Double? { actions.isEmpty ? nil : Double(actions.filter(\.done).count) / Double(actions.count) }
}
