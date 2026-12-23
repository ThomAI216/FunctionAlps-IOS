import Foundation

/// One amount of "Your 24 hours": a kind of time and how much of it.
struct DayShare: Identifiable, Equatable, Sendable {
    enum Kind: String, CaseIterable, Sendable { case sleep, forYou, meals, digesting, work, movement }

    let kind: Kind
    let amount: String

    var id: String { kind.rawValue }

    /// The card's lines: two amounts side by side, work and movement on their own.
    static let lines: [[Kind]] = [[.sleep, .forYou], [.meals, .digesting], [.work], [.movement]]

    static func of(_ kind: Kind, _ day: DialDay) -> DayShare {
        let amount: String
        switch kind {
        case .sleep: amount = DialWords.duration(day.minutes(.sleep))
        case .forYou: amount = DialWords.duration(day.minutes(.calm) + day.minutes(.writing))
        case .meals: amount = String(day.mealCount)
        case .digesting: amount = DialWords.duration(day.minutes(.digesting))
        case .work: amount = DialWords.duration(day.minutes(.work))
        case .movement: amount = DialWords.duration(day.minutes(.training))
        }
        return DayShare(kind: kind, amount: amount)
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
