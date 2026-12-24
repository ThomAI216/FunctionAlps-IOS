import Foundation

/// A small line icon outside the ring, at the hour of what it stands for.
struct DialIcon: Equatable, Sendable, Identifiable {
    let id: Int
    let symbol: String
    /// The time it stands for.
    let minute: Int
    /// Where it is drawn: moved aside when another one is in the way.
    var place: Double
    var kind: DialKind
    /// Still to come, on the day as it really goes.
    var ahead = false
}

enum DialIcons {
    /// The points one icon needs on its circle.
    static let width = 14.0

    static func symbol(_ moment: DialDay.Moment) -> String? {
        switch moment.kind {
        case .meal:
            return "fork.knife"
        case .training:
            if moment.sport == .walk || (moment.counted && moment.sport == nil && moment.small == nil) { return "figure.walk" }
            if moment.small == .move { return "bolt" }
            if moment.sport == .yoga { return "figure.yoga" }
            return "dumbbell"
        case .calm:
            return "wind"
        case .sleep, .awake, .work, .digesting, .writing:
            return nil
        }
    }

    /// The sun at waking, the moon in the middle of last night, a bed where tonight's begins when the two are apart, and one for each meal, movement and breath. What passed
    /// without happening has none. `radius`: of the circle
    /// they stand on, in points.
    static func all(_ day: DialDay, radius: Double) -> [DialIcon] {
        var found: [(symbol: String, minute: Int, kind: DialKind, ahead: Bool)] = []
        if let wake = day.wake { found.append(("sun.max", wake, .awake, false)) }
        if let from = day.asleepFrom, let asleep = day.asleepMinutes { found.append(("moon", DialClock.wrap(from + asleep / 2), .sleep, false)) }
        if let night = day.night, night.gap != (0, 0) { found.append(("bed.double", night.bed, .sleep, true)) }
        for moment in day.moments where !moment.passed {
            guard let symbol = symbol(moment) else { continue }
            found.append((symbol, DialClock.wrap(moment.start + moment.length / 2), moment.kind, day.live && !moment.counted))
        }
        let room: Double = width / (max(1, radius) * 2 * .pi) * Double(DialClock.day)
        let places = DialMath.apart(found.map { Double($0.minute) }, room: room)
        return found.indices.map { i in
            DialIcon(id: i, symbol: found[i].symbol, minute: found[i].minute, place: places[i], kind: found[i].kind, ahead: found[i].ahead)
        }
    }
}
