import Foundation

/// Last night as it really was, on a ring of 24 hours that also shows tonight (owner, 2026-12-24: "I slept just from 5 to 9:30"). Compiled
/// into the widget too, so both draw one night.
struct NightRing: Codable, Equatable, Sendable {
    enum Part: Equatable, Sendable {
        /// Last night.
        case asleep
        /// The night still ahead, from tonight's usual bed.
        case tonight
        /// Already lived: awake before last night began.
        case lived
    }

    /// Minutes after midnight: when they fell asleep, when they got up, and tonight's usual bed.
    let start: Int
    let end: Int
    let bed: Int
    /// This evening's clock, once it has come back to the hours at which last night began: from there on the evening counts.
    var reached: Int? = nil

    /// A bed after midnight lies on this morning's hours: only so much of tonight is shown there.
    static let shown = 60

    var minutes: Int { Self.span(start, end) }

    static func span(_ from: Int, _ to: Int) -> Int { ((to - from) % 1440 + 1440) % 1440 }

    /// From tonight's bed on: how long the ring shows tonight, and how long the member was still up this morning. Midnight parts the two.
    var gap: (tonight: Int, lived: Int) {
        let awake = Self.span(end, bed), began = Self.span(end, start)
        guard began > awake else { return (0, 0) }
        let whole = began - awake
        let midnight = Self.span(bed, 0)
        let tonight = midnight < whole ? midnight : min(whole, Self.shown)
        return (tonight, whole - tonight)
    }

    /// What lies at this minute. Nil = the day itself, from getting up to tonight's bed.
    func part(at minute: Int) -> Part? {
        let awake = Self.span(end, bed), began = Self.span(end, start), place = Self.span(end, minute)
        if place >= began {
            if place < awake, let reached, Self.span(end, reached) > place { return nil }
            return .asleep
        }
        if place < awake { return nil }
        return place - awake < gap.tonight ? .tonight : .lived
    }

    /// The same night while the clock is at `now`.
    func at(_ now: Int) -> NightRing {
        let passed = Self.span(end, now)
        var ring = self
        ring.reached = passed > Self.span(end, start) && passed < Self.span(end, bed) ? now / 15 * 15 : nil
        return ring
    }
}
