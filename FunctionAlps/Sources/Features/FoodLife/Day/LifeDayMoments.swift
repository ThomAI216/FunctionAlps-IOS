import Foundation

extension LifeDay {
    func small(_ i: Int) -> LifeMoment? {
        guard let moments, moments.indices.contains(i) else { return nil }
        return moments[i]
    }
}

/// The small moments of an ordinary day: what the switches on the day page add and take away, and where a new one goes.
/// They are the member's own usual day, never a record that somebody did something.
enum SmallMoment: String, CaseIterable, Sendable, Hashable {
    case breaks, walk, breath, mindful, journal

    /// A walk is a training for the food day, so it lives there.
    var kind: LifeMoment.Kind? {
        switch self {
        case .breaks: return .move
        case .walk: return nil
        case .breath: return .breath
        case .mindful: return .mindful
        case .journal: return .journal
        }
    }

    var minutes: Int {
        switch self {
        case .breaks, .breath: return 5
        case .mindful: return 10
        case .journal: return 20
        case .walk: return 30
        }
    }
}

enum LifeDayMoments {
    /// As many as the server keeps.
    static let most = 12
    static let breaks = 4
    static let lengths = [1, 2, 3, 5, 10, 15, 20, 25, 30, 40, 45, 50, 60, 75, 90, 105, 120]

    static func isOn(_ moment: SmallMoment, in day: LifeDay) -> Bool { !times(moment, in: day).isEmpty }

    static func times(_ moment: SmallMoment, in day: LifeDay) -> [Int] {
        let all: [String]
        if let kind = moment.kind {
            all = (day.moments ?? []).filter { $0.kind == kind }.map(\.at)
        } else {
            all = day.training.filter { $0.kind == .walk }.map(\.at)
        }
        let start = DialClock.minutes(day.wake) ?? 0
        return all.compactMap { DialClock.minutes($0) }.sorted { DialClock.span(from: start, to: $0) < DialClock.span(from: start, to: $1) }
    }

    /// Is there room for one more?
    static func canAdd(_ moment: SmallMoment, to day: LifeDay) -> Bool {
        moment == .walk ? day.training.count < LifeDayEdit.maxTraining : (day.moments ?? []).count < most
    }

    static func set(_ moment: SmallMoment, on: Bool, in day: LifeDay) -> LifeDay {
        guard on != isOn(moment, in: day) else { return day }
        if on {
            var next = day
            for _ in 0..<(moment == .breaks ? breaks : 1) { next = add(moment, to: next) }
            return next
        }
        var next = day
        if let kind = moment.kind {
            let left = (day.moments ?? []).filter { $0.kind != kind }
            next.moments = left.isEmpty ? nil : left
        } else {
            next.training = day.training.filter { $0.kind != .walk }
        }
        return next
    }

    /// One more, at the free time closest to where such a moment usually fits. No free time = the day stays as it is.
    static func add(_ moment: SmallMoment, to day: LifeDay) -> LifeDay {
        guard canAdd(moment, to: day), let minute = place(moment, in: day) else { return day }
        var next = day
        if let kind = moment.kind {
            next.moments = (day.moments ?? []) + [LifeMoment(kind: kind, at: DialClock.text(minute), minutes: moment.minutes)]
        } else {
            next.training.append(LifeTraining(kind: .walk, at: DialClock.text(minute), minutes: moment.minutes, effort: .easy))
        }
        return next
    }

    /// The next length up or down, in steps that fit a short moment.
    static func length(_ minutes: Int, longer: Bool) -> Int {
        longer ? (lengths.first { $0 > minutes } ?? minutes) : (lengths.last { $0 < minutes } ?? minutes)
    }

    // MARK: Where a new one goes. Everything is counted from waking up, so a late shift works the same.

    private struct Taken { let from: Int; let to: Int; let small: LifeMoment.Kind? }

    private static func place(_ moment: SmallMoment, in day: LifeDay) -> Int? {
        guard let wake = DialClock.minutes(day.wake), let bed = DialClock.minutes(day.sleep) else { return nil }
        let awake = DialClock.span(from: wake, to: bed)
        let taken = busy(day, wake: wake)
        let length = moment.kind.map { DialMath.drawn(LifeMoment(kind: $0, at: "00:00", minutes: moment.minutes)) } ?? moment.minutes
        let first = (DialClock.step - wake % DialClock.step) % DialClock.step
        guard awake - length >= first else { return nil }

        let free = stride(from: first, through: awake - length, by: DialClock.step).filter { start in
            taken.allSatisfy { clear($0, start: start, length: length, for: moment) }
        }
        let wished = wishes(moment, day: day, wake: wake, awake: awake)
        // The first wish nobody has filled yet: the breaks spread over the day.
        let own = taken.filter { $0.small != nil && $0.small == moment.kind }
        let open = wished.first { wish in !own.contains { abs($0.from - wish) <= 60 } } ?? wished.first
        guard let open else { return nil }
        return free.min { abs($0 - open) < abs($1 - open) }.map { DialClock.wrap(wake + $0) }
    }

    /// A break keeps half an hour from a meal or a session and an hour from the next break; the others only need the room.
    private static func clear(_ taken: Taken, start: Int, length: Int, for moment: SmallMoment) -> Bool {
        var room = 0
        if moment == .breaks { room = taken.small == .move ? 60 : 30 }
        return start >= taken.to + room || start + length + room <= taken.from
    }

    private static func busy(_ day: LifeDay, wake: Int) -> [Taken] {
        DialDay(day).moments.map { moment in
            let from = DialClock.span(from: wake, to: moment.start)
            return Taken(from: from, to: from + moment.length, small: moment.small)
        }
    }

    /// After waking, after lunch, in the middle of the afternoon, before bed; the breaks inside the working hours.
    private static func wishes(_ moment: SmallMoment, day: LifeDay, wake: Int, awake: Int) -> [Int] {
        switch moment {
        case .breath: return [0, awake / 2, awake - 60]
        case .mindful: return [awake / 2]
        case .journal: return [awake - 75]
        case .walk:
            let lunch = day.meals.first { $0.slot == .lunch }.flatMap { DialClock.minutes($0.at) }
            return [lunch.map { DialClock.span(from: wake, to: $0) + DialMath.mealMinutes } ?? awake * 2 / 5]
        case .breaks:
            var from = min(120, awake / 4), to = min(11 * 60, awake * 3 / 4)
            if LifeDayEdit.isWorkDay(day), let start = DialClock.minutes(day.work?.start), let end = DialClock.minutes(day.work?.end) {
                let begins = DialClock.span(from: wake, to: start), ends = DialClock.span(from: wake, to: end)
                if begins < ends, ends <= awake { from = begins + 30; to = ends }
            }
            let part: Double = Double(to - from) / Double(breaks)
            return (0..<breaks).map { from + Int((Double($0) + 0.5) * part) }
        }
    }
}
