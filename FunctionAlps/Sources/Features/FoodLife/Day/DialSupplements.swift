import CoreGraphics
import Foundation

/// Today's supplements as a layer of the dial: a small sign outside the ring at the time each one is taken. How long one acts is a
/// light inside the ring, only for the one that is chosen. The light's shape is drawn, not measured: it rises and fades out.
struct DialSupplements: Equatable, Sendable {
    struct Item: Equatable, Sendable, Identifiable {
        let id: String
        let name: String
        let sign: SupplementSign
        let minute: Int
        let ticked: Bool
        /// Nil = nothing to light.
        let course: SupplementEffect.Course?
        /// Not taken, and its hour is well over: its sign steps back.
        var late = false
    }

    /// One sign; several of the same kind taken together share it.
    struct Mark: Equatable, Sendable {
        let minute: Int
        let ticked: Bool
        let sign: SupplementSign
        var ids: [String]
        var late = false
    }

    /// Taken within a quarter of an hour is taken together.
    static let together = 15
    static let empty = DialSupplements(SupplementDay(day: "", taken: []), now: 0)

    let items: [Item]
    let marks: [Mark]

    /// `now`, in minutes after midnight: something still to take shows what it will do only until its time has passed.
    init(_ day: SupplementDay, now: Int) {
        let list: [Item] = day.taken.compactMap { taken in
            guard let minute = taken.minute else { return nil }
            let along = SupplementDue.along(minute, taken.moment)
            let ahead = along >= now
            return Item(id: taken.id, name: taken.name, sign: SupplementSign.of(taken), minute: minute, ticked: taken.ticked,
                        course: taken.ticked || ahead ? taken.effect?.course : nil, late: !taken.ticked && now > along + YourDayNow.grace)
        }
        items = list.enumerated().sorted { a, b in a.element.minute == b.element.minute ? a.offset < b.offset : a.element.minute < b.element.minute }.map(\.element)

        var groups: [Mark] = []
        for item in items {
            let same = groups.firstIndex { $0.ticked == item.ticked && $0.late == item.late && $0.sign == item.sign && DialClock.distance($0.minute, item.minute) <= Self.together }
            if let same {
                groups[same].ids.append(item.id)
            } else {
                groups.append(Mark(minute: item.minute, ticked: item.ticked, sign: item.sign, ids: [item.id], late: item.late))
            }
        }
        marks = groups
    }

    var tickedCount: Int { items.filter(\.ticked).count }

    func item(_ id: String?) -> Item? { items.first { $0.id == id } }

    /// Where each sign stands on a track of this radius, `width` points for each; two at the same time stand side by side.
    func places(track: Double, width: Double) -> [Double] {
        DialMath.apart(marks.map { Double($0.minute) }, room: width / (track * 2 * .pi) * Double(DialClock.day))
    }

    // MARK: Under a finger

    /// How far from a sign a finger still means it.
    private static let near = 45

    /// The supplements of the sign a finger is on.
    func hits(_ minute: Int) -> [String] {
        let least = marks.map { DialClock.distance($0.minute, minute) }.min() ?? Int.max
        guard least <= Self.near else { return [] }
        // Two signs of the same minute are both meant.
        return marks.filter { DialClock.distance($0.minute, minute) <= least + Self.together }.flatMap(\.ids)
    }

    /// A tap goes through the supplements that stand together, then lets go.
    func tapped(_ minute: Int, chosen: String?) -> String? {
        let ids = hits(minute)
        guard let chosen, let at = ids.firstIndex(of: chosen) else { return ids.first }
        return at + 1 < ids.count ? ids[at + 1] : nil
    }
}

/// The light of one supplement, as the hours where it is at least so strong: laid over each other they rise and fade without a seam.
enum DialLight {
    static let fade = 1.25

    /// Minutes on the ring, counted on over midnight. `level` 0 = the whole course, 1 = the strongest moment.
    static func reach(_ level: Double, minute: Int, course: SupplementEffect.Course) -> (from: Double, to: Double) {
        let taken = Double(minute)
        let starts: Double = taken + Double(course.from), peaks: Double = taken + Double(course.peaks), ends: Double = taken + Double(course.to)
        let eased: Double = 0.5 * level + 0.5 * level * level * (3 - 2 * level)
        let kept: Double = pow(level, 1 / fade)
        return (starts + (peaks - starts) * eased, ends - (ends - peaks) * kept)
    }
}
