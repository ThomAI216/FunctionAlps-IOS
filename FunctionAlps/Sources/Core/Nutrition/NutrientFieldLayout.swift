import CoreGraphics
import Foundation

/// Where the members of a field float: the same place every time for the same size, none on another, none under the words, none cut.
/// Pure, so a test can hold it to that. All of them are placed: the whole field is made smaller until the last one has its room.
enum NutrientFieldLayout {
    typealias Spot = MoleculeDriftLayout.Spot

    struct Field: Hashable, Sendable {
        let width: Double
        let height: Double
        /// Kept clear: the title, the figures.
        let words: [CGRect]
        /// Words that stand on the field itself, as on a card: what floats under them is faint.
        var faint: [CGRect] = []

        func hash(into hasher: inout Hasher) {
            hasher.combine(width)
            hasher.combine(height)
            hasher.combine(words.count)
            hasher.combine(faint.count)
        }
    }

    /// One of them before it has its place: its width against its height, and its longer side against the others'.
    struct Shape: Sendable {
        let item: NutrientFieldCast.Item
        let width: Double
        let height: Double
        let isElement: Bool

        var room: Double { width * height }
    }

    /// Under words: white on every ground keeps 4.5 to 1 against a line this strong (checked in `NutrientFieldTests`).
    static let faintest: Double = 0.08

    /// Between two of them, on top of what both wander.
    static let gap: Double = 3

    /// The long ones are longer than the small ones, but not ten times, as beta-carotene is beside glycine.
    static func shape(_ item: NutrientFieldCast.Item) -> Shape {
        let scale: Double = switch item.depth {
        case .near: 1.1
        case .mid: 0.94
        case .far: 0.8
        }
        switch NutrientStructures.drawing(for: item.key) {
        case .skeleton(let skeleton):
            // As the model is drawn: from ball to ball (`NutrientModel.extent`).
            let wide: Double = span(skeleton.atoms.map(\.point.x)) + 50
            let tall: Double = span(skeleton.atoms.map(\.point.y)) + 50
            let long: Double = max(wide, tall)
            let side: Double = pow(long / 700, 0.62) * scale
            return Shape(item: item, width: side * wide / long, height: side * tall / long, isElement: false)
        case .element, .mark:
            return Shape(item: item, width: 0.72 * scale, height: 0.72 * scale, isElement: true)
        }
    }

    private static func span(_ values: [CGFloat]) -> Double {
        guard let least = values.min(), let most = values.max() else { return 0 }
        return Double(most - least)
    }

    static func place(_ items: [NutrientFieldCast.Item], in field: Field, seed: UInt64 = 5) -> [Spot] {
        guard !items.isEmpty, field.width > 60, field.height > 40 else { return [] }
        let shapes = items.map(shape).enumerated().sorted { a, b in
            a.element.room == b.element.room ? a.offset < b.offset : a.element.room > b.element.room
        }.map(\.element)
        var free: Double = field.width * field.height
        for word in field.words { free -= Double(word.width * word.height) }
        var share: Double = 0.01
        for shape in shapes { share += shape.room }
        // On a card they are smaller, so that several find room beside the words.
        let full: Double = max(2_000, free) * (field.faint.isEmpty ? 0.9 : 0.3) / share
        var unit: Double = min(field.width * 0.42, full.squareRoot())
        for round in 0..<40 {
            var random = MoleculeDriftLayout.Seeded(state: seed &+ UInt64(round) &* 7919)
            if let spots = attempt(shapes, unit: unit, in: field, random: &random) { return spots }
            unit *= 0.95
        }
        return []
    }

    private typealias Circle = (center: CGPoint, radius: Double)

    private static func attempt(_ shapes: [Shape], unit: Double, in field: Field, random: inout MoleculeDriftLayout.Seeded) -> [Spot]? {
        var spots: [Spot] = []
        var taken: [Circle] = []
        for shape in shapes {
            var found: Spot?
            // One that finds no room may be a little smaller than the others.
            for shrink in [1, 0.88, 0.76] where found == nil {
                found = best(shape, unit: unit * shrink, in: field, taken: taken, random: &random)
            }
            guard let found else { return nil }
            spots.append(found)
            for circle in MoleculeDriftLayout.circles(found) { taken.append((circle.center, circle.radius + found.depth.reach)) }
        }
        return spots
    }

    /// Of many chance places, the one with the most room around it.
    private static func best(_ shape: Shape, unit: Double, in field: Field, taken: [Circle], random: inout MoleculeDriftLayout.Seeded) -> Spot? {
        let size = CGSize(width: shape.width * unit, height: shape.height * unit)
        let lean: Double = shape.isElement ? 0 : 0.6
        let sway: Double = shape.isElement ? 0 : 0.08
        var winner: Spot?
        var most: Double = -1_000
        for _ in 0..<110 {
            let center = CGPoint(x: random.next() * field.width, y: random.next() * field.height)
            let spot = Spot(key: shape.item.key, depth: shape.item.depth, center: center, size: size, tilt: (random.next() * 2 - 1) * lean, sway: sway,
                            opacity: opacity(shape.item.depth), phase: random.next())
            guard let room = clearance(spot, in: field, taken: taken) else { continue }
            let covered = field.faint.contains { touches(spot, $0) }
            // Beside the words first, where it is seen; under them what is left.
            let score: Double = covered ? room - 80 : room
            guard score > most else { continue }
            most = score
            winner = covered ? faded(spot) : spot
        }
        return winner
    }

    private static func opacity(_ depth: MoleculeDriftLayout.Depth) -> Double {
        switch depth {
        case .near: 0.95
        case .mid: 0.72
        case .far: 0.58
        }
    }

    private static func faded(_ spot: Spot) -> Spot {
        Spot(key: spot.key, depth: spot.depth, center: spot.center, size: spot.size, tilt: spot.tilt, sway: spot.sway, opacity: faintest, phase: spot.phase)
    }

    /// Whether any of it comes over these words while it wanders.
    static func touches(_ spot: Spot, _ words: CGRect) -> Bool {
        MoleculeDriftLayout.circles(spot).contains { circle in
            let x = Double(circle.center.x), y = Double(circle.center.y), reach: Double = circle.radius + spot.depth.reach
            let dx = max(Double(words.minX) - x, 0, x - Double(words.maxX)), dy = max(Double(words.minY) - y, 0, y - Double(words.maxY))
            return dx * dx + dy * dy < reach * reach
        }
    }

    /// The smallest gap to the others and the edge; nil when it touches one of them or the words.
    private static func clearance(_ spot: Spot, in field: Field, taken: [Circle]) -> Double? {
        if field.words.contains(where: { touches(spot, $0) }) { return nil }
        var room = 60.0
        for own in MoleculeDriftLayout.circles(spot) {
            let x = Double(own.center.x), y = Double(own.center.y), reach: Double = own.radius + spot.depth.reach
            let edge: Double = min(x, field.width - x, y, field.height - y) - reach
            if edge < 1 { return nil }
            // An edge asks for less room than a neighbour, so they spread to the sides.
            room = min(room, edge * 3)
            for other in taken {
                let dx = x - Double(other.center.x), dy = y - Double(other.center.y), least: Double = reach + other.radius + gap
                let far = dx * dx + dy * dy
                if far < least * least { return nil }
                room = min(room, far.squareRoot() - least)
            }
        }
        return room
    }
}
