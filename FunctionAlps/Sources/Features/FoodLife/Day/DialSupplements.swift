import CoreGraphics
import Foundation

/// Today's supplements as a layer of the dial: a small capsule when each one is taken, and a light for as long as it acts.
/// The bars know nothing of it. The light's shape is drawn, not measured: it rises to the strongest time and fades out.
struct DialSupplements: Equatable, Sendable {
    struct Item: Equatable, Sendable, Identifiable {
        let id: String
        let name: String
        let minute: Int
        let ticked: Bool
        let course: SupplementEffect.Course?
        /// The fine ring its light lies on. Nil = no light, or no ring left for it.
        var lane: Int? = nil
    }

    /// One capsule; several supplements taken together share it.
    struct Mark: Equatable, Sendable {
        let minute: Int
        let ticked: Bool
        var ids: [String]
    }

    static let lanes = 3
    /// Two lights on one ring keep this much apart.
    static let gap = 30
    /// Taken within a quarter of an hour is taken together.
    static let together = 15

    let items: [Item]
    let marks: [Mark]

    /// `now`, in minutes after midnight: something still to take shows what it will do only until its time has passed.
    init(_ day: SupplementDay, now: Int) {
        var list: [Item] = day.taken.compactMap { taken in
            guard let minute = taken.minute else { return nil }
            let ahead = SupplementDue.along(minute, taken.moment) >= now
            return Item(id: taken.id, name: taken.name, minute: minute, ticked: taken.ticked, course: taken.ticked || ahead ? taken.effect?.course : nil)
        }
        list = list.enumerated().sorted { a, b in a.element.minute == b.element.minute ? a.offset < b.offset : a.element.minute < b.element.minute }.map(\.element)

        // What was really taken gets its ring first.
        let lit = list.indices.filter { list[$0].course != nil }
        let order = lit.filter { list[$0].ticked } + lit.filter { !list[$0].ticked }
        let spans: [(start: Int, length: Int)] = order.map { i in
            let course = list[i].course
            let from = course?.from ?? 0, to = course?.to ?? 0
            return (DialClock.wrap(list[i].minute + from), to - from)
        }
        for (place, lane) in Self.pack(spans).enumerated() { list[order[place]].lane = lane }

        var groups: [Mark] = []
        for item in list {
            if let i = groups.firstIndex(where: { $0.ticked == item.ticked && DialClock.distance($0.minute, item.minute) <= Self.together }) {
                groups[i].ids.append(item.id)
            } else {
                groups.append(Mark(minute: item.minute, ticked: item.ticked, ids: [item.id]))
            }
        }
        items = list
        marks = groups
    }

    /// Each span on the first ring where it is free, over midnight too; nil when all rings are taken.
    static func pack(_ spans: [(start: Int, length: Int)]) -> [Int?] {
        var rings: [[(start: Int, length: Int)]] = Array(repeating: [], count: lanes)
        return spans.map { span in
            let free = rings.firstIndex { ring in ring.allSatisfy { !meets($0, span) } }
            if let free { rings[free].append(span) }
            return free
        }
    }

    private static func meets(_ a: (start: Int, length: Int), _ b: (start: Int, length: Int)) -> Bool {
        DialClock.span(from: a.start, to: b.start) < a.length + gap || DialClock.span(from: b.start, to: a.start) < b.length + gap
    }

    var tickedCount: Int { items.filter(\.ticked).count }

    func item(_ id: String?) -> Item? { items.first { $0.id == id } }

    /// Acting, but without a ring of their own.
    var undrawn: [Item] { items.filter { $0.course != nil && $0.lane == nil } }

    // MARK: Under a finger

    /// How far from a capsule a finger still means it.
    private static let near = 40

    /// What a finger at this time means: the capsule beside it, else the light that is strongest there.
    func hits(_ minute: Int) -> [String] {
        let close = marks.min { DialClock.distance($0.minute, minute) < DialClock.distance($1.minute, minute) }
        if let close, DialClock.distance(close.minute, minute) <= Self.near { return close.ids }
        let lights = items.filter { $0.lane != nil }.map { (id: $0.id, light: $0.light(at: minute)) }.filter { $0.light > 0 }
        return lights.max { $0.light < $1.light }.map { [$0.id] } ?? []
    }

    /// A tap goes through the supplements of one capsule, then lets go.
    func tapped(_ minute: Int, chosen: String?) -> String? {
        let ids = hits(minute)
        guard let chosen, let at = ids.firstIndex(of: chosen) else { return ids.first }
        return at + 1 < ids.count ? ids[at + 1] : nil
    }
}

extension DialSupplements.Item {
    /// 0 to 1.
    func light(at minute: Int) -> Double {
        guard let course else { return 0 }
        let along = DialClock.span(from: DialClock.wrap(self.minute + course.from), to: minute)
        let rise = course.peaks - course.from, fall = course.to - course.peaks
        if along <= rise { return rise == 0 ? 1 : Double(along) / Double(rise) }
        guard along < rise + fall else { return 0 }
        return pow(1 - Double(along - rise) / Double(fall), DialLight.fade)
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
