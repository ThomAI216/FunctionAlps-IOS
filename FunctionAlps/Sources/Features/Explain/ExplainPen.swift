import Foundation

// The films are drawn as plain marks on a 360 by 360 stage: white lines, dots and a few letters. The view only paints them, so the
// same frames can be looked at and tested without a phone.

/// Everything is white, except what has a colour of its own on the food pages: the four lines, a meal and its digestion.
enum ExplainInk: Sendable, Equatable { case white, protein, carbs, fat, fibre, meal, digestion }

struct ExplainMark: Sendable, Equatable {
    enum Shape: Sendable, Equatable {
        case line([CGPoint], closed: Bool)
        case circle(CGPoint, Double)
        case word(String, CGPoint, size: Double, serif: Bool)
    }

    enum Paint: Sendable, Equatable {
        case stroke(Double), fill
        /// Wipes what lies under the shape, so a thing can stand in front of another on a moving colour.
        case hole
        /// The same along a line of this width.
        case cut(Double)
    }

    let shape: Shape
    let paint: Paint
    let alpha: Double
    let ink: ExplainInk
}

struct ExplainPen {
    static let side: Double = 360
    private(set) var marks: [ExplainMark] = []
    /// A beat comes in and goes out through this.
    var fade: Double = 1
    var ink: ExplainInk = .white

    init(fade: Double = 1) { self.fade = fade }

    private mutating func add(_ shape: ExplainMark.Shape, _ paint: ExplainMark.Paint, _ alpha: Double) {
        // In steps of 1/40, so neighbours of one strength are painted together.
        let shown: Double = (min(1, max(0, alpha)) * fade * 40).rounded() / 40
        guard shown > 0 else { return }
        marks.append(ExplainMark(shape: shape, paint: paint, alpha: shown, ink: ink))
    }

    mutating func line(_ points: [CGPoint], _ alpha: Double, _ width: Double = 1.5) {
        guard points.count > 1 else { return }
        add(.line(points, closed: false), .stroke(width), alpha)
    }

    mutating func loop(_ points: [CGPoint], _ alpha: Double, _ width: Double = 1.5) {
        guard points.count > 2 else { return }
        add(.line(points, closed: true), .stroke(width), alpha)
    }

    mutating func area(_ points: [CGPoint], _ alpha: Double) {
        guard points.count > 2 else { return }
        add(.line(points, closed: true), .fill, alpha)
    }

    mutating func dot(_ x: Double, _ y: Double, _ radius: Double, _ alpha: Double) {
        guard radius > 0 else { return }
        add(.circle(CGPoint(x: x, y: y), radius), .fill, alpha)
    }

    mutating func ring(_ x: Double, _ y: Double, _ radius: Double, _ alpha: Double, _ width: Double = 1.5) {
        guard radius > 0 else { return }
        add(.circle(CGPoint(x: x, y: y), radius), .stroke(width), alpha)
    }

    mutating func word(_ text: String, _ x: Double, _ y: Double, size: Double, _ alpha: Double, serif: Bool = true) {
        add(.word(text, CGPoint(x: x, y: y), size: size, serif: serif), .fill, alpha)
    }

    mutating func hole(_ points: [CGPoint]) {
        guard points.count > 2 else { return }
        add(.line(points, closed: true), .hole, 1)
    }

    mutating func hole(_ x: Double, _ y: Double, _ radius: Double) {
        guard radius > 0 else { return }
        add(.circle(CGPoint(x: x, y: y), radius), .hole, 1)
    }

    mutating func cut(_ points: [CGPoint], _ width: Double) {
        guard points.count > 1 else { return }
        add(.line(points, closed: false), .cut(width), 1)
    }

    /// The first `drawn` (0 to 1) of a line, as a hand would draw it.
    mutating func trace(_ points: [CGPoint], _ drawn: Double, _ alpha: Double, _ width: Double = 1.5) {
        if drawn >= 1 { line(points, alpha, width) } else if drawn > 0 { line(ExplainMath.start(of: points, share: drawn), alpha, width) }
    }
}

/// The small sums behind the drawings.
enum ExplainMath {
    static func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x, y: y) }

    /// 0 before `from`, 1 after `to`, soft at both ends.
    static func ease(_ time: Double, _ from: Double, _ to: Double) -> Double {
        guard to > from else { return time < from ? 0 : 1 }
        let q: Double = min(1, max(0, (time - from) / (to - from)))
        return q * q * (3 - 2 * q)
    }

    static func mix(_ a: Double, _ b: Double, _ q: Double) -> Double { a + (b - a) * q }

    static func mix(_ a: CGPoint, _ b: CGPoint, _ q: Double) -> CGPoint {
        at(mix(Double(a.x), Double(b.x), q), mix(Double(a.y), Double(b.y), q))
    }

    /// Always the same "random" number for the same pair, 0 to 1.
    static func chance(_ i: Int, _ salt: Int = 0) -> Double {
        var bits: UInt64 = UInt64(truncatingIfNeeded: i) &* 0x9E37_79B9_7F4A_7C15 &+ UInt64(truncatingIfNeeded: salt) &* 0xBF58_476D_1CE4_E5B9
        bits = (bits ^ (bits >> 30)) &* 0xBF58_476D_1CE4_E5B9
        bits = (bits ^ (bits >> 27)) &* 0x94D0_49BB_1331_11EB
        return Double((bits ^ (bits >> 31)) >> 11) / 9_007_199_254_740_992
    }

    /// Places that are spread out evenly instead of falling in heaps, both 0 to 1.
    static func scatter(_ i: Int, _ salt: Int = 0) -> (x: Double, y: Double) {
        let n: Double = Double(i) + Double(salt) * 0.37 + 0.5
        return (wrap(n * 0.754_877, 1), wrap(n * 0.569_840, 1))
    }

    /// The rest of a division, never negative: a thing that leaves on one side comes back on the other.
    static func wrap(_ value: Double, _ size: Double) -> Double {
        let rest: Double = value.truncatingRemainder(dividingBy: size)
        return rest < 0 ? rest + size : rest
    }

    static func ellipse(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double, turn: Double = 0, from: Double = 0, to: Double = 2 * Double.pi, steps: Int = 36) -> [CGPoint] {
        (0...steps).map { i in
            let a: Double = mix(from, to, Double(i) / Double(steps))
            let px: Double = cos(a) * rx, py: Double = sin(a) * ry
            return at(x + px * cos(turn) - py * sin(turn), y + px * sin(turn) + py * cos(turn))
        }
    }

    static func hexagon(_ x: Double, _ y: Double, _ radius: Double, turn: Double = 0) -> [CGPoint] {
        (0..<6).map { i in
            let a: Double = turn + Double(i) * Double.pi / 3
            return at(x + cos(a) * radius, y + sin(a) * radius)
        }
    }

    /// A soft line through the points.
    static func smooth(_ points: [CGPoint], closed: Bool = false, steps: Int = 8) -> [CGPoint] {
        let n: Int = points.count
        guard n > 2 else { return points }
        func pick(_ i: Int) -> CGPoint { closed ? points[((i % n) + n) % n] : points[min(n - 1, max(0, i))] }
        var out: [CGPoint] = []
        for i in 0..<(closed ? n : n - 1) {
            let a = pick(i - 1), b = pick(i), c = pick(i + 1), d = pick(i + 2)
            for s in 0..<steps {
                let q: Double = Double(s) / Double(steps)
                out.append(at(bend(Double(a.x), Double(b.x), Double(c.x), Double(d.x), q), bend(Double(a.y), Double(b.y), Double(c.y), Double(d.y), q)))
            }
        }
        out.append(closed ? points[0] : points[n - 1])
        return out
    }

    private static func bend(_ a: Double, _ b: Double, _ c: Double, _ d: Double, _ q: Double) -> Double {
        let one: Double = 2 * b + (c - a) * q
        let two: Double = (2 * a - 5 * b + 4 * c - d) * q * q
        let three: Double = (3 * b - a - 3 * c + d) * q * q * q
        return 0.5 * (one + two + three)
    }

    static func length(_ points: [CGPoint]) -> Double {
        guard points.count > 1 else { return 0 }
        return (1..<points.count).reduce(0) { $0 + gap(points[$1 - 1], points[$1]) }
    }

    static func gap(_ a: CGPoint, _ b: CGPoint) -> Double { hypot(Double(b.x - a.x), Double(b.y - a.y)) }

    static func start(of points: [CGPoint], share: Double) -> [CGPoint] {
        guard points.count > 1, share < 1 else { return points }
        var left: Double = length(points) * max(0, share)
        var out: [CGPoint] = [points[0]]
        for i in 1..<points.count {
            let step: Double = gap(points[i - 1], points[i])
            if step >= left {
                out.append(mix(points[i - 1], points[i], step > 0 ? left / step : 0))
                return out
            }
            left -= step
            out.append(points[i])
        }
        return out
    }

    /// The place at `share` (0 to 1) of a line, and the way it runs there.
    static func along(_ points: [CGPoint], _ share: Double) -> (point: CGPoint, way: Double) {
        guard points.count > 1 else { return (points.first ?? at(0, 0), 0) }
        let part = start(of: points, share: min(1, max(0.0001, share)))
        let a = part[max(0, part.count - 2)], b = part[part.count - 1]
        return (b, atan2(Double(b.y - a.y), Double(b.x - a.x)))
    }

    /// Points given around (0, 0), moved, turned and sized.
    static func place(_ points: [CGPoint], _ x: Double, _ y: Double, _ size: Double, turn: Double = 0) -> [CGPoint] {
        points.map { p in
            let px: Double = Double(p.x) * size, py: Double = Double(p.y) * size
            return at(x + px * cos(turn) - py * sin(turn), y + px * sin(turn) + py * cos(turn))
        }
    }
}
