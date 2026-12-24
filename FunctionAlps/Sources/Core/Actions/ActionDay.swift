import Foundation

/// The page of the day's actions, apart from the view: its parts, its count, and what comes after the one just ticked.
enum ActionDay {
    struct Part: Identifiable {
        let slot: HabitSlot
        let rows: [HomeActionRow]
        var id: HabitSlot { slot }
    }

    /// Morning, day, evening; a part without actions is left out. Inside a part the order it was given.
    static func parts(_ rows: [HomeActionRow]) -> [Part] {
        HabitSlot.order.compactMap { slot in
            let own = rows.filter { $0.part == slot }
            return own.isEmpty ? nil : Part(slot: slot, rows: own)
        }
    }

    static func done(_ rows: [HomeActionRow]) -> Int { rows.filter(\.done).count }

    /// The next one to do from now on, in the order of the day. What a past part of the day left open is not brought back
    /// (owner, 2026-09-30): it stays in the list.
    static func next(_ rows: [HomeActionRow], now: HabitSlot, after id: String) -> HomeActionRow? {
        let open = parts(rows).flatMap(\.rows).filter { !$0.done && $0.id != id && !$0.opensPage }
        return open.first { $0.part.rank >= now.rank }
    }

    /// The first sentence of a longer text, for the card opened in place; the action's own page has all of it.
    static func opening(_ text: String?) -> String? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        var from = text.startIndex
        while let stop = text[from...].firstIndex(where: { ".!?…".contains($0) }) {
            let after = text.index(after: stop)
            guard after < text.endIndex else { break }
            let far = text.distance(from: text.startIndex, to: stop) >= 24
            // "e.g. this" and "3.5" are not the end of a sentence.
            let rest = text[after...].drop { $0.isWhitespace }
            if far, text[after].isWhitespace, rest.first?.isUppercase == true { return String(text[..<after]) }
            from = after
        }
        return text
    }

    /// The longest an action is counted down for: past it, nobody holds the phone.
    static let longestTimer = 30

    /// The minutes "Start" counts, nil when there is nothing to count: a breathing card always has a circle (3 minutes when it says
    /// nothing, as before), food and reading have none.
    static func timer(_ content: ActionCardContent) -> Int? {
        switch content.kind {
        case .breath: min(longestTimer, content.durationMin ?? 3)
        case .nutrition, .learn, nil: nil
        case .movement, .mind, .routine: content.durationMin.flatMap { $0 >= 2 && $0 <= longestTimer ? $0 : nil }
        }
    }
}

/// Four weeks of one action, Monday first, this week on top.
struct ActionWeeks: Equatable, Sendable {
    enum Mark: Equatable, Sendable {
        case done, missed
        /// Not due, before the action began, still to come, or today before the tick.
        case none
    }

    struct Week: Equatable, Sendable, Identifiable {
        /// 0 = this week.
        let ago: Int
        let marks: [Mark]
        var id: Int { ago }
        var done: Int { marks.filter { $0 == .done }.count }
        var due: Int { marks.filter { $0 != .none }.count }
    }

    let weeks: [Week]
    /// Today's place in this week, 0 = Monday.
    let today: Int

    var done: Int { weeks.reduce(0) { $0 + $1.done } }
    var due: Int { weeks.reduce(0) { $0 + $1.due } }

    static func make(_ habit: HabitRow, completions: [HabitCompletionRow], today: String) -> ActionWeeks {
        let ticked = Set(completions.filter { $0.habitId == habit.id }.map(\.day))
        let place = ((HabitEngine.weekday(today) ?? 1) + 6) % 7
        let weeks = (0..<4).map { ago in
            let marks = (0..<7).map { index -> Mark in
                let day = HabitEngine.shift(today, by: index - place - ago * 7)
                if ticked.contains(day) { return .done }
                guard day < today, HabitEngine.isDue(habit.frequencyRule, on: day, start: habit.createdDay) else { return .none }
                return .missed
            }
            return Week(ago: ago, marks: marks)
        }
        return ActionWeeks(weeks: weeks, today: place)
    }
}
