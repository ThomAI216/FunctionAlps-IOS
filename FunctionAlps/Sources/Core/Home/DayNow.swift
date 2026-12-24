import Foundation

/// The moment of the member's day: which drawing stands in the middle of the circle, which colour is behind it and what Orbi says
/// (owner, 2026-12-23). Pure: their day, the minute and the day's actions in, the answer out. It says nothing about health.
/// Only what is so (owner, 2026-12-24): a meal is the moment, and digestion after it, once it was logged. One still to come is announced;
/// when its hour is there and nothing was logged, the quiet drawing of the hour stays.
struct DayNow: Equatable, Sendable {
    enum Moment: String, Sendable { case daylight, meal, digesting, walk, work, sport, quiet, slowingDown, night, nothing }

    let moment: Moment
    /// Nil: Orbi stands there.
    let art: FineArtKind?
    let look: FuelGround.Look
    /// One short line of Orbi.
    let line: String

    /// How long before its time a thing is already spoken of.
    static let soon = 30
    static let slowingBefore = 75
    static let waking = 90
    /// How long an action with a time of its own is due.
    static let rowMinutes = 30

    /// Something with its own time: a thing of the day, or an open action that has one.
    private struct Due {
        let moment: Moment
        let art: FineArtKind
        let start: Int
        let length: Int
        let rank: Int
        let name: String
        /// Spoken of before its hour, never as if it were happening: a meal nobody logged.
        var announced = false
    }

    static func pick(day: DialDay, minute: Int, rows: [HomeActionRow]) -> DayNow {
        let wake = day.wake ?? 7 * 60
        let bed = day.bed ?? 23 * 60
        if DialClock.span(from: bed, to: minute) < DialClock.span(from: bed, to: wake) { return make(.night, .sleep) }

        let due = things(day, rows)
        let current = due.filter { !$0.announced && DialClock.span(from: $0.start, to: minute) < $0.length }
        if let top = current.max(by: { $0.rank < $1.rank }) { return make(top.moment, top.art, name: top.name) }
        func wait(_ thing: Due) -> Int { DialClock.span(from: minute, to: thing.start) }
        let ahead = due.filter { wait($0) > 0 && wait($0) <= soon }
        if let next = ahead.min(by: { wait($0) == wait($1) ? $0.rank > $1.rank : wait($0) < wait($1) }) {
            return make(next.moment, next.art, name: next.name, wait: wait(next))
        }

        if DialClock.span(from: minute, to: bed) <= slowingBefore { return make(.slowingDown, .sleep) }
        let ate = day.moments.contains { $0.kind == .meal && $0.counted && DialClock.span(from: $0.start, to: minute) < $0.digested }
        if ate { return make(.digesting, .gut) }
        if DialClock.span(from: wake, to: minute) < waking { return make(.daylight, .sun) }
        if let start = day.workStart, let end = day.workEnd, DialClock.span(from: start, to: minute) < DialClock.span(from: start, to: end) {
            return make(.work, .deep)
        }
        return make(.nothing, nil)
    }

    /// Orbi's line breaks after its first sentence.
    static func broken(_ line: String) -> String {
        guard let end = line.range(of: #"[.?!] "#, options: .regularExpression) else { return line }
        return String(line[..<end.lowerBound]) + String(line[end.lowerBound]) + "\n" + String(line[end.upperBound...])
    }

    private static func things(_ day: DialDay, _ rows: [HomeActionRow]) -> [Due] {
        var list: [Due] = day.moments.compactMap { thing in
            // It happened. Only a meal that has just been logged is still the moment.
            guard !thing.counted || (thing.kind == .meal && thing.digests != 0) else { return nil }
            let name = thing.title ?? DialWords.name(thing)
            func due(_ moment: Moment, _ art: FineArtKind, _ rank: Int) -> Due {
                Due(moment: moment, art: art, start: thing.start, length: max(DialClock.step, thing.length), rank: rank, name: name)
            }
            switch thing.kind {
            case .meal:
                var meal = due(.meal, .cloud, 3)
                meal.announced = !thing.counted
                return meal
            case .training: return thing.sport == .walk ? due(.walk, .mind, 4) : due(.sport, .move, 5)
            case .calm: return due(.quiet, .breath, 2)
            case .writing: return due(.quiet, .mind, 2)
            case .sleep, .awake, .work, .digesting: return nil
            }
        }
        for row in rows where !row.done && !row.opensPage {
            guard let clock = row.clock else { continue }
            let name = HomeDay.shortName(row.title)
            func add(_ moment: Moment, _ art: FineArtKind, _ rank: Int) {
                list.append(Due(moment: moment, art: art, start: clock, length: rowMinutes, rank: rank, name: name))
            }
            switch row.look {
            case .light: add(.daylight, .sun, 1)
            case .movement: add(.walk, .mind, 4)
            case .strength: add(.sport, .move, 5)
            case .food: add(.meal, .cloud, 3)
            case .breath: add(.quiet, .breath, 2)
            case .mind, .writing: add(.quiet, .mind, 2)
            case .checkin, .water, .night, .reading, .other: break
            }
        }
        return list
    }

    private static func make(_ moment: Moment, _ art: FineArtKind?, name: String = "", wait: Int = 0) -> DayNow {
        DayNow(moment: moment, art: art, look: look(moment), line: line(moment, name: name, wait: wait))
    }

    static func look(_ moment: Moment) -> FuelGround.Look {
        switch moment {
        case .daylight: .sun
        case .meal, .nothing: .green
        case .digesting: .digest
        case .walk: .walk
        case .work: .focus
        case .sport: .sport
        case .quiet: .indigo
        case .slowingDown, .night: .violet
        }
    }

    private static func line(_ moment: Moment, name: String, wait: Int) -> String {
        if wait > 0 {
            switch moment {
            case .sport: return String(localized: "dayNow.soon.sport", defaultValue: "\(name) in \(wait) minutes. Ready?")
            case .walk: return String(localized: "dayNow.soon.walk", defaultValue: "A walk in \(wait) minutes.")
            default: return String(localized: "dayNow.soon", defaultValue: "\(name) in \(wait) minutes.")
            }
        }
        switch moment {
        case .daylight: return String(localized: "dayNow.daylight", defaultValue: "Good light outside. Shall we?")
        case .meal: return String(localized: "dayNow.meal", defaultValue: "\(name), now. Enjoy.")
        case .digesting: return String(localized: "dayNow.digesting", defaultValue: "Digesting. An easy moment.")
        case .walk: return String(localized: "dayNow.walk", defaultValue: "Time for a walk?")
        case .work: return String(localized: "dayNow.work", defaultValue: "Work time. I'm here.")
        case .sport: return String(localized: "dayNow.sport", defaultValue: "\(name). How is your body?")
        case .quiet: return String(localized: "dayNow.quiet", defaultValue: "A quiet moment. Shall we?")
        case .slowingDown: return String(localized: "dayNow.slowing", defaultValue: "How was your day?")
        case .night: return String(localized: "dayNow.night", defaultValue: "Sleep well.")
        case .nothing: return String(localized: "home.orbi.midday", defaultValue: "How is your day going?")
        }
    }
}
