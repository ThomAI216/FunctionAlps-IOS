import CoreGraphics
import Foundation

/// Where the floating molecules rest: the same place every time for the same field, none on another, all inside.
/// Pure, so a test can hold it to that.
enum MoleculeDriftLayout {
    /// How near the reader it floats: near ones are larger, brighter and move more.
    enum Depth: Int, Sendable, Comparable {
        case far, mid, near
        static func < (a: Depth, b: Depth) -> Bool { a.rawValue < b.rawValue }

        var scale: Double {
            switch self {
            case .near: 1
            case .mid: 0.8
            case .far: 0.62
            }
        }

        var opacity: Double {
            switch self {
            case .near: 0.72
            case .mid: 0.58
            case .far: 0.44
            }
        }

        /// How far it wanders from its place, in points.
        var reach: Double {
            switch self {
            case .near: 7
            case .mid: 5
            case .far: 3.5
            }
        }
    }

    struct Item: Sendable, Equatable {
        let key: String
        let depth: Depth
        /// Its size against the others at the same depth, and its width over its height.
        let width: Double
        let aspect: Double
        var isElement = false
    }

    struct Spot: Sendable, Equatable {
        let key: String
        let depth: Depth
        let center: CGPoint
        let size: CGSize
        /// In radians: how it lies, and how far it sways either way.
        let tilt: Double
        let sway: Double
        let opacity: Double
        /// 0 to 1, so that no two move together.
        let phase: Double
    }

    /// The whole field, the clear part of it where the large ones float, and the words they stay away from.
    struct Field: Sendable, Equatable {
        let size: CGSize
        let clear: CGRect
        var words: [CGRect] = []
    }

    /// The gap kept between two of them on top of what both wander.
    static let gap: Double = 5
    /// Beside the words nothing is brighter than this: with large text they can grow over it.
    static let faint: Double = 0.36

    static func arrange(_ items: [Item], in field: Field, seed: UInt64 = 7) -> [Spot] {
        guard !items.isEmpty, field.size.width > 60, field.clear.height > 40 else { return [] }
        let ordered = items.enumerated().sorted { a, b in
            a.element.depth == b.element.depth ? a.offset < b.offset : a.element.depth > b.element.depth
        }.map(\.element)
        var unit: Double = startUnit(ordered, in: field)
        var round: UInt64 = 0
        // Smaller until everything has its place.
        while unit > 12 {
            for attempt in 0..<40 {
                var random = Seeded(state: seed &+ round &* 97 &+ UInt64(attempt) &* 7919)
                if let spots = place(ordered, unit: unit, in: field, random: &random) { return spots }
            }
            unit *= 0.96
            round += 1
        }
        return []
    }

    /// Many small ones in the room the others leave, each in its own size. One that finds no place stays out: nothing moves for it.
    static func sprinkle(_ crowd: [Item], among spots: [Spot], in field: Field, seed: UInt64 = 41) -> [Spot] {
        guard field.size.width > 60, field.clear.height > 40 else { return [] }
        var random = Seeded(state: seed)
        var taken: [(center: CGPoint, radius: Double)] = []
        for spot in spots { for circle in circles(spot) { taken.append((circle.center, circle.radius + spot.depth.reach)) } }
        var added: [Spot] = []
        for item in crowd {
            let width: Double = (item.isElement ? 16 : 23) + random.next() * (item.isElement ? 9 : 17)
            guard let found = best(item, width: width, height: width / max(0.5, item.aspect), in: field, taken: taken, random: &random) else { continue }
            added.append(found)
            for circle in circles(found) { taken.append((circle.center, circle.radius + item.depth.reach)) }
        }
        return added
    }

    /// What one item covers while it sways, as circles along its length: a chain is long and thin, a box around it would waste the room.
    static func circles(_ spot: Spot) -> [(center: CGPoint, radius: Double)] {
        circles(center: spot.center, width: Double(spot.size.width), height: Double(spot.size.height), tilt: spot.tilt, sway: spot.sway)
    }

    // MARK: Placing

    private static func startUnit(_ items: [Item], in field: Field) -> Double {
        var share: Double = 0
        for item in items {
            let width = item.width * item.depth.scale
            share += width * width / max(0.5, item.aspect)
        }
        let room = Double(field.size.width) * Double(field.size.height)
        return min(210, (room * 0.36 / max(0.1, share)).squareRoot())
    }

    private static func place(_ items: [Item], unit: Double, in field: Field, random: inout Seeded) -> [Spot]? {
        var spots: [Spot] = []
        var taken: [(center: CGPoint, radius: Double)] = []
        for item in items {
            let width: Double = unit * item.width * item.depth.scale
            let height: Double = width / max(0.5, item.aspect)
            guard let found = best(item, width: width, height: height, in: field, taken: taken, random: &random) else { return nil }
            spots.append(found)
            for circle in circles(found) { taken.append((circle.center, circle.radius + item.depth.reach)) }
        }
        return spots
    }

    /// Of many chance places, the one that leaves the most room around it.
    private static func best(_ item: Item, width: Double, height: Double, in field: Field,
                             taken: [(center: CGPoint, radius: Double)], random: inout Seeded) -> Spot? {
        let area: CGRect = item.depth == .near ? field.clear : CGRect(origin: .zero, size: field.size)
        let lean: Double = item.isElement ? 0.16 : 0.5
        let sway: Double = item.isElement ? 0.05 : 0.09
        var winner: Spot?
        var most: Double = 0
        for _ in 0..<70 {
            let x = Double(area.minX) + random.next() * Double(area.width)
            let y = Double(area.minY) + random.next() * Double(area.height)
            let tilt = (random.next() * 2 - 1) * lean
            let center = CGPoint(x: x, y: y)
            let own = circles(center: center, width: width, height: height, tilt: tilt, sway: sway)
            guard let room = clearance(own, reach: item.depth.reach, area: area, taken: taken) else { continue }
            guard !own.contains(where: { circle in field.words.contains { distance(circle.center, $0) < circle.radius } }) else { continue }
            let score: Double = min(room, 60)
            guard winner == nil || score > most else { continue }
            most = score
            let opacity: Double = field.clear.contains(center) ? item.depth.opacity : min(item.depth.opacity, faint)
            winner = Spot(key: item.key, depth: item.depth, center: center, size: CGSize(width: width, height: height),
                          tilt: tilt, sway: sway, opacity: opacity, phase: random.next())
        }
        return winner
    }

    /// The smallest gap to the others and to the edge; nil when it touches either.
    private static func clearance(_ own: [(center: CGPoint, radius: Double)], reach: Double, area: CGRect,
                                  taken: [(center: CGPoint, radius: Double)]) -> Double? {
        var room = Double.greatestFiniteMagnitude
        for circle in own {
            let x = Double(circle.center.x), y = Double(circle.center.y)
            let side: Double = min(x - Double(area.minX), Double(area.maxX) - x)
            let end: Double = min(y - Double(area.minY), Double(area.maxY) - y)
            let edge: Double = min(side, end) - circle.radius - reach
            if edge < 0 { return nil }
            // An edge asks for less room than a neighbour, so they spread to the sides.
            room = min(room, edge * 2)
            for other in taken {
                let dx = x - Double(other.center.x), dy = y - Double(other.center.y)
                let between: Double = (dx * dx + dy * dy).squareRoot() - circle.radius - reach - other.radius - gap
                if between < 0 { return nil }
                room = min(room, between)
            }
        }
        return room
    }

    private static func circles(center: CGPoint, width: Double, height: Double, tilt: Double, sway: Double) -> [(center: CGPoint, radius: Double)] {
        let long = max(width, height), short = min(width, height)
        // Two circles more than would touch, so the corners of a wide one are covered too.
        let count = max(1, Int((long / short).rounded(.up)) + (long > short * 1.3 ? 1 : 0))
        let radius: Double = short / 2 * (count == 1 ? 1.2 : 1.08)
        let run: Double = max(0, long / 2 - short / 2)
        let turn: Double = width >= height ? tilt : tilt + .pi / 2
        return (0..<count).map { i in
            let along: Double = count == 1 ? 0 : -run + 2 * run * Double(i) / Double(count - 1)
            return (CGPoint(x: Double(center.x) + cos(turn) * along, y: Double(center.y) + sin(turn) * along), radius + abs(along) * sway)
        }
    }

    private static func distance(_ point: CGPoint, _ rect: CGRect) -> Double {
        let dx = max(Double(rect.minX - point.x), 0, Double(point.x - rect.maxX))
        let dy = max(Double(rect.minY - point.y), 0, Double(point.y - rect.maxY))
        return (dx * dx + dy * dy).squareRoot()
    }

    /// A small repeatable generator (SplitMix64): the field looks the same each time it opens.
    struct Seeded {
        var state: UInt64

        mutating func next() -> Double {
            state = state &+ 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            z ^= z >> 31
            return Double(z >> 11) / Double(UInt64(1) << 53)
        }
    }
}

/// Who floats on which page.
enum MoleculeDriftCast: Sendable, Equatable {
    case everything
    case group(NutrientCatalog.GroupKey)
    /// A family the catalogue pages never had: amino acids, carotenoids, the other compounds, the sugars.
    case family(NutrientFamily)
    /// The supplement pages: what they really contain in front, the first ones largest, then a few quiet ones far behind.
    case supplements([String])
    /// One supplement's page: only what is in it, several times over.
    case inside([String])

    /// Omega-3 has EPA's drawing: one of the two is enough.
    var items: [MoleculeDriftLayout.Item] {
        switch self {
        case .everything:
            Self.items(near: ["folate", "magnesium", "epa", "iron"],
                       mid: ["vitamin_d3", "vitamin_b12", "zinc", "vitamin_c", "calcium", "choline"],
                       far: ["dha", "vitamin_a", "biotin", "vitamin_e", "selenium", "potassium", "tryptophan_g", "leucine_g", "beta_carotene_mcg", "lycopene_mcg", "caffeine_mg", "betaine_mg"])
        case .group(.vitamins):
            Self.items(near: ["vitamin_d3", "vitamin_b12", "vitamin_c"], mid: ["folate", "biotin", "vitamin_a"], far: ["vitamin_e", "vitamin_k2"])
        case .group(.minerals):
            Self.items(near: ["magnesium", "iron", "zinc"], mid: ["calcium", "selenium", "potassium"], far: ["iodine", "phosphorus"])
        case .group(.fattyAcids):
            Self.items(near: ["dha", "epa"], mid: ["ala", "choline"], far: [])
        case .family(let family):
            Self.family(family)
        case .supplements(let keys):
            Self.mix(keys)
        case .inside(let keys):
            Self.only(keys)
        }
    }

    /// The many small ones a supplement's pill lets out besides: of all of them, or only of what is in this one.
    var crowd: [MoleculeDriftLayout.Item] {
        let keys: [String] = switch self {
        case .supplements(let keys): Self.drawn(keys) + Self.quiet.filter { !keys.contains($0) }
        case .inside(let keys): Self.drawn(keys)
        default: []
        }
        guard !keys.isEmpty else { return [] }
        return (0..<Self.crowded).compactMap { Self.item(keys[$0 % keys.count], .far) }
    }

    static let crowded = 46

    private static func drawn(_ keys: [String]) -> [String] {
        var own: [String] = []
        for key in keys.map({ $0 == "omega3" ? "epa" : $0 }) where !own.contains(key) && item(key, .near) != nil { own.append(key) }
        return own
    }

    private static func family(_ family: NutrientFamily) -> [MoleculeDriftLayout.Item] {
        switch family {
        case .aminoAcids: items(near: ["tryptophan_g", "leucine_g", "tyrosine_g"], mid: ["histidine_g", "glutamine_g", "phenylalanine_g"], far: ["glycine_g", "lysine_g", "methionine_g", "proline_g"])
        case .carotenoids: items(near: ["beta_carotene_mcg", "lutein_mcg"], mid: ["lycopene_mcg", "zeaxanthin_mcg"], far: ["alpha_carotene_mcg", "beta_cryptoxanthin_mcg"])
        case .compounds: items(near: ["caffeine_mg", "theobromine_mg"], mid: ["betaine_mg", "starch_g"], far: ["choline", "alcohol_g"])
        case .carbs: items(near: ["glucose_g", "sucrose_g"], mid: ["fructose_g", "lactose_g"], far: ["galactose_g", "maltose_g"])
        case .fats: items(near: ["cholesterol_mg"], mid: ["mufa_18_1_g", "la_g"], far: ["sfa_16_0_g", "ala_g"])
        // Fibre, energy: many kinds of long chains counted together. Nothing to float that would be true.
        case .fibre, .energy, .omegas: []
        case .vitamins: Self.group(.vitamins).items
        case .minerals: Self.group(.minerals).items
        case .fattyAcids: Self.group(.fattyAcids).items
        }
    }

    private static let quiet = ["vitamin_b12", "magnesium", "vitamin_c", "epa", "zinc", "vitamin_d3", "iron", "folate", "calcium", "dha", "selenium"]

    /// Twelve at most. One drawing each: omega-3 is EPA's, and a key without a drawing is left out.
    private static func mix(_ keys: [String]) -> [MoleculeDriftLayout.Item] {
        let own = Array(drawn(keys).prefix(9))
        let around = quiet.filter { !own.contains($0) }.prefix(own.isEmpty ? 9 : max(3, 11 - own.count))
        return items(near: Array(own.prefix(3)), mid: Array(own.dropFirst(3)), far: Array(around))
    }

    private static func only(_ keys: [String]) -> [MoleculeDriftLayout.Item] {
        let own = drawn(keys)
        guard !own.isEmpty else { return [] }
        let near = Array(own.prefix(2)), rest = Array(own.dropFirst(2).prefix(4))
        let around = (0..<max(0, 9 - near.count - rest.count)).map { own[$0 % own.count] }
        return items(near: near, mid: rest + around.prefix(2), far: Array(around.dropFirst(2)))
    }

    private static func items(near: [String], mid: [String], far: [String]) -> [MoleculeDriftLayout.Item] {
        near.compactMap { item($0, .near) } + mid.compactMap { item($0, .mid) } + far.compactMap { item($0, .far) }
    }

    private static func item(_ key: String, _ depth: MoleculeDriftLayout.Depth) -> MoleculeDriftLayout.Item? {
        if NutrientCatalog.elements[key] != nil {
            return MoleculeDriftLayout.Item(key: key, depth: depth, width: 0.44, aspect: 1 / 1.14, isElement: true)
        }
        if let box = NutrientStructures.skeletons[key]?.box, box.height > 0 {
            // A bond is 100 units long: drawn to one scale, within what the field can hold.
            return MoleculeDriftLayout.Item(key: key, depth: depth, width: min(1.3, max(0.5, Double(box.width) / 750)), aspect: Double(box.width / box.height))
        }
        guard let bounds = MoleculeData.of(key)?.bounds, bounds.height > 0 else { return nil }
        return MoleculeDriftLayout.Item(key: key, depth: depth, width: width(key), aspect: Double(bounds.width / bounds.height))
    }

    /// The drawings all have one width; a small molecule is really small beside a long one.
    private static func width(_ key: String) -> Double {
        switch key {
        case "vitamin_b12": 1.25
        case "folate", "vitamin_k2": 1.2
        case "vitamin_c": 0.66
        case "biotin": 0.72
        case "choline": 0.56
        case "ala", "epa": 0.95
        default: 1.05
        }
    }
}
