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

/// What a tap on the circle found.
struct DayDetail: Equatable, Sendable {
    let title: String
    let hours: String
    let kind: DialKind
    let minute: Int
    /// The day's action this is, when it is one: it can be ticked here.
    let actionId: String?

    static func at(_ minute: Int, day: DialDay, rows: [HomeActionRow]) -> DayDetail {
        if let thing = day.moment(at: minute) {
            let time = DialClock.text(thing.start)
            let hours = thing.kind == .meal ? time : time + ", " + DialWords.duration(thing.minutes ?? thing.length)
            return DayDetail(title: thing.title ?? DialWords.name(thing), hours: hours, kind: thing.kind, minute: thing.start, actionId: action(for: thing, rows: rows)?.id)
        }
        let kind = day.kind(at: minute)
        var hours = DialClock.text(minute / DialClock.step * DialClock.step)
        if kind == .sleep, let bed = day.bed, let wake = day.wake { hours = span(bed, wake) }
        if kind == .work, let start = day.workStart, let end = day.workEnd { hours = span(start, end) }
        return DayDetail(title: DialWords.kind(kind), hours: hours, kind: kind, minute: minute, actionId: nil)
    }

    private static func span(_ from: Int, _ to: Int) -> String {
        String(localized: "hub.detail.span", defaultValue: "\(DialClock.text(from)) to \(DialClock.text(to))")
    }

    /// An action of the same sort whose own time is that of the thing.
    static func action(for thing: DialDay.Moment, rows: [HomeActionRow]) -> HomeActionRow? {
        let looks: [HomeActionLook]
        switch thing.kind {
        case .meal: looks = [.food]
        case .training: looks = [.movement, .strength]
        case .calm: looks = [.breath, .mind]
        case .writing: looks = [.writing]
        case .sleep, .awake, .work, .digesting: return nil
        }
        return rows.first { row in
            guard looks.contains(row.look), let clock = row.clock else { return false }
            return DialClock.distance(clock, thing.start) <= DialClock.step
        }
    }
}
