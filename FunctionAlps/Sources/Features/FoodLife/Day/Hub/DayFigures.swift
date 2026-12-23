import Foundation

/// One line of "Your 24 hours": a kind of time, how much of it, and how long its ticks are lit.
struct DayShare: Identifiable, Equatable, Sendable {
    enum Kind: String, CaseIterable, Sendable { case sleep, meals, digesting, work, movement, forYou }

    let kind: Kind
    /// Minutes; meals are counted by the half hour they are drawn with.
    let minutes: Int
    let amount: String
    /// 0 to 1, against the longest line of the day.
    let share: Double

    var id: String { kind.rawValue }

    static func all(_ day: DialDay) -> [DayShare] {
        let figures: [(Kind, Int)] = [
            (.sleep, day.minutes(.sleep)),
            (.meals, day.mealCount * DialMath.mealMinutes),
            (.digesting, day.minutes(.digesting)),
            (.work, day.minutes(.work)),
            (.movement, day.minutes(.training)),
            (.forYou, day.minutes(.calm) + day.minutes(.writing)),
        ]
        let longest = max(1, figures.map { $0.1 }.max() ?? 1)
        return figures.map { kind, minutes in
            let amount = kind == .meals ? String(day.mealCount) : DialWords.duration(minutes)
            return DayShare(kind: kind, minutes: minutes, amount: amount, share: Double(minutes) / Double(longest))
        }
    }
}

/// What a tap on the circle chose, in words.
struct DayDetail: Equatable, Sendable {
    let title: String
    let hours: String
    /// The day's action this is, when it is one: it can be ticked here.
    let actionId: String?

    static func of(_ stop: DialStop, rows: [HomeActionRow]) -> DayDetail {
        let time = DialClock.text(stop.minute)
        var hours = time
        switch stop.kind {
        case .sleep?, .work?: hours = span(stop.minute, DialClock.wrap(stop.minute + stop.length))
        case .training?, .calm?, .writing?: hours = time + ", " + DialWords.duration(stop.length)
        case .meal?, .awake?, .digesting?, nil: break
        }
        return DayDetail(title: stop.name, hours: hours, actionId: action(for: stop, rows: rows)?.id)
    }

    private static func span(_ from: Int, _ to: Int) -> String {
        String(localized: "hub.detail.span", defaultValue: "\(DialClock.text(from)) to \(DialClock.text(to))")
    }

    /// An action of the same sort whose own time is that of the thing.
    static func action(for stop: DialStop, rows: [HomeActionRow]) -> HomeActionRow? {
        let looks: [HomeActionLook]
        switch stop.kind {
        case .meal?: looks = [.food]
        case .training?: looks = [.movement, .strength]
        case .calm?: looks = [.breath, .mind]
        case .writing?: looks = [.writing]
        case .sleep?, .awake?, .work?, .digesting?, nil: return nil
        }
        return rows.first { row in
            guard looks.contains(row.look), let clock = row.clock else { return false }
            return DialClock.distance(clock, stop.minute) <= DialClock.step
        }
    }
}
