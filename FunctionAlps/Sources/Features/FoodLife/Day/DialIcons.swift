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
}

enum DialIcons {
    /// The points one icon needs on its circle.
    static let width = 14.0

    static func symbol(_ moment: DialDay.Moment) -> String? {
        switch moment.kind {
        case .meal:
            return "fork.knife"
        case .training:
            if moment.counted || moment.sport == .walk { return "figure.walk" }
            if moment.small == .move { return "bolt" }
            if moment.sport == .yoga { return "figure.yoga" }
            return "dumbbell"
        case .calm:
            return "wind"
        case .sleep, .awake, .work, .digesting, .writing:
            return nil
        }
    }

    /// The sun at waking, the moon in the middle of the night, and one for each meal, movement and breath. `radius`: of the circle
    /// they stand on, in points.
    static func all(_ day: DialDay, radius: Double) -> [DialIcon] {
        var found: [(symbol: String, minute: Int, kind: DialKind)] = []
        if let wake = day.wake { found.append(("sun.max", wake, .awake)) }
        if let bed = day.bed, let asleep = day.asleepMinutes { found.append(("moon", DialClock.wrap(bed + asleep / 2), .sleep)) }
        for moment in day.moments {
            guard let symbol = symbol(moment) else { continue }
            found.append((symbol, DialClock.wrap(moment.start + moment.length / 2), moment.kind))
        }
        let room: Double = width / (max(1, radius) * 2 * .pi) * Double(DialClock.day)
        let places = DialMath.apart(found.map { Double($0.minute) }, room: room)
        return found.indices.map { i in
            DialIcon(id: i, symbol: found[i].symbol, minute: found[i].minute, place: places[i], kind: found[i].kind)
        }
    }
}
