import SwiftUI

/// The fifteen drawings of the actions: one idea each, made to be told apart at 44 points. A port of the approved board (same maths, same
/// opacities; the line grows with the root of the size). Everything is placed from -1 to 1 around the middle.
struct ActionPen {
    let pen: CoverPen
    /// The usual line.
    let line: Double

    init(context: GraphicsContext, tint: Color, size: CGSize, t: Double) {
        pen = CoverPen(context: context, tint: tint, size: size, t: t, place: CoverPlace())
        line = 1.3 * (Double(size.width) / 44).squareRoot()
    }

    var t: Double { pen.t }

    func at(_ p: CGPoint) -> CGPoint { CGPoint(x: pen.cx + Double(p.x) * pen.r, y: pen.cy + Double(p.y) * pen.r) }

    /// `weight`: how many usual lines thick.
    func segment(_ ax: Double, _ ay: Double, _ bx: Double, _ by: Double, _ alpha: Double, _ weight: Double = 1) {
        let r = pen.r
        pen.segment(pen.cx + ax * r, pen.cy + ay * r, pen.cx + bx * r, pen.cy + by * r, alpha, line * weight)
    }

    func segment(_ a: CGPoint, _ b: CGPoint, _ alpha: Double, _ weight: Double = 1) {
        segment(Double(a.x), Double(a.y), Double(b.x), Double(b.y), alpha, weight)
    }

    func dot(_ x: Double, _ y: Double, _ radius: Double, _ alpha: Double) {
        pen.dot(pen.cx + x * pen.r, pen.cy + y * pen.r, radius * pen.r, alpha)
    }

    func dot(_ p: CGPoint, _ radius: Double, _ alpha: Double) { dot(Double(p.x), Double(p.y), radius, alpha) }

    func ring(_ x: Double, _ y: Double, _ radius: Double, _ alpha: Double, _ weight: Double = 1) {
        pen.ring(pen.cx + x * pen.r, pen.cy + y * pen.r, radius * pen.r, alpha, line * weight)
    }

    func curve(_ steps: Int, _ alpha: Double, _ weight: Double = 1, _ point: (Double) -> CGPoint) {
        pen.line(steps, alpha, line * weight) { at(point($0)) }
    }
}

enum ActionSignScene {
    static func draw(_ sign: ActionSign, _ pen: ActionPen) {
        switch sign {
        case .light: light(pen)
        case .walk: walk(pen)
        case .breath: breath(pen)
        case .water: water(pen)
        case .strength: strength(pen)
        case .stretch: stretch(pen)
        case .meal: meal(pen)
        case .protein: protein(pen)
        case .screen: screen(pen)
        case .bedtime: bedtime(pen)
        case .cold: cold(pen)
        case .heat: heat(pen)
        case .writing: writing(pen)
        case .focus: focus(pen)
        case .bond: bond(pen)
        }
    }

    /// The sun over the horizon, its rays and its reflection.
    private static func light(_ pen: ActionPen) {
        let t = pen.t
        let foot: Double = 0.34
        let up: Double = 0.05 * sin(t * 0.5)
        pen.segment(-0.95, foot, 0.95, foot, 1)
        pen.curve(40, 1, 1.2) { q in
            let a: Double = Double.pi * (1 + q)
            return CGPoint(x: 0.4 * cos(a), y: foot + (0.4 + up) * sin(a))
        }
        for i in 0..<7 {
            let n = Double(i)
            let a: Double = Double.pi + (n + 0.5) / 7 * Double.pi
            let far: Double = 0.76 + 0.05 * sin(t * 1.1 + n * 1.4)
            pen.segment(0.6 * cos(a), foot + 0.6 * sin(a), far * cos(a), foot + far * sin(a), 0.9)
        }
        for (i, line) in [(0.5, 0.56), (0.24, 0.76)].enumerated() {
            let wide: Double = line.0 + 0.05 * sin(t + Double(i))
            pen.segment(-wide, line.1, wide, line.1, 0.6)
        }
    }

    /// Two legs from the hip, and the ground going by.
    private static func walk(_ pen: ActionPen) {
        let swing: Double = 0.35 + 0.3 * sin(pen.t * 0.8 + 6)
        leg(pen, swing + Double.pi, 0.6, 1)
        leg(pen, swing, 1, 1.3)
        pen.dot(0, -0.62, 0.13, 1)
        for i in 0..<6 {
            pen.dot(-0.85 + FineMath.frac(Double(i) / 6 - pen.t * 0.05) * 1.7, 0.82, 0.035, 0.7)
        }
    }

    private static func leg(_ pen: ActionPen, _ phase: Double, _ alpha: Double, _ weight: Double) {
        let a: Double = 0.55 * cos(phase)
        let bend: Double = 0.08 + 1.05 * pow(max(0, -sin(phase - 0.3)), 1.2)
        let c: Double = a - bend
        let knee = CGPoint(x: 0.62 * sin(a), y: -0.62 + 0.62 * cos(a))
        let ankle = CGPoint(x: Double(knee.x) + 0.62 * sin(c), y: Double(knee.y) + 0.62 * cos(c))
        let toe = CGPoint(x: Double(ankle.x) + 0.2 * cos(c * 0.7), y: Double(ankle.y) - 0.2 * sin(c * 0.7))
        pen.segment(CGPoint(x: 0, y: -0.62), knee, alpha, weight)
        pen.segment(knee, ankle, alpha, weight)
        pen.segment(ankle, toe, alpha, weight)
        pen.dot(knee, 0.075, alpha)
        pen.dot(ankle, 0.065, alpha)
    }

    /// Circles resting on one point, opening and closing.
    private static func breath(_ pen: ActionPen) {
        let open: Double = 0.9 + 0.1 * sin(pen.t * 0.8)
        for (i, radius) in [0.26, 0.5, 0.78].enumerated() {
            let n = Double(i)
            let r: Double = i == 0 ? radius : radius * open
            pen.ring(0, 0.8 - r, r, 1 - n * 0.16, 1.15 - n * 0.1)
        }
        pen.dot(0, 0.8, 0.11, 1)
    }

    /// A drop, and its water moving.
    private static func water(_ pen: ActionPen) {
        func edge(_ a: Double) -> Double { 0.68 * sin(a) * pow(abs(sin(a / 2)), 1.5) }
        pen.curve(80, 1, 1.15) { q in
            let a: Double = q * FineMath.tau
            return CGPoint(x: edge(a), y: -0.86 * cos(a))
        }
        for (i, y) in [0.16, 0.42].enumerated() {
            let n = Double(i)
            let wide: Double = edge(acos(-y / 0.86)) * 0.84
            pen.curve(30, 1 - n * 0.4) { q in
                let wave: Double = 0.084 * sin(q * 7 + pen.t * (1 - n * 0.3) + n * 2) * sin(q * Double.pi)
                return CGPoint(x: -wide + 2 * wide * q, y: y + wave)
            }
        }
    }

    /// A bar and its weights.
    private static func strength(_ pen: ActionPen) {
        let a: Double = -0.42 + 0.06 * sin(pen.t * 0.6)
        func turned(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x * cos(a) - y * sin(a), y: x * sin(a) + y * cos(a)) }
        pen.segment(turned(-0.98, 0), turned(0.98, 0), 1, 1.1)
        for (i, plate) in [(0.46, 0.52), (0.64, 0.38), (0.8, 0.22)].enumerated() {
            for side in [-1.0, 1.0] {
                pen.segment(turned(plate.0 * side, -plate.1), turned(plate.0 * side, plate.1), 1 - Double(i) * 0.15, 1.35)
            }
        }
    }

    /// A side bend: two feet, the back and the arm in one long curve, and where it began.
    private static func stretch(_ pen: ActionPen) {
        let more: Double = 0.5 + 0.5 * sin(pen.t * 0.5)
        let hip = CGPoint(x: -0.3, y: 0.24)
        func bow(_ turn: Double, _ length: Double, _ q: Double) -> CGPoint {
            let a: Double = q * turn
            return CGPoint(x: -0.3 + length / turn * (1 - cos(a)), y: 0.24 - length / turn * sin(a))
        }
        let turn: Double = 1.62 + 0.12 * more
        for x in [-0.62, 0.02] {
            pen.segment(hip, CGPoint(x: x, y: 0.88), 1, 1.2)
            pen.dot(x, 0.88, 0.06, 1)
        }
        pen.curve(30, 0.45, 0.85) { bow(0.8, 1.3, $0) }
        pen.curve(40, 1, 1.35) { bow(turn, 1.62, $0) }
        let neck = bow(turn, 1.62, 0.52)
        pen.dot(Double(neck.x) + 0.2 * cos(0.758), Double(neck.y) + 0.24 * sin(0.858), 0.125, 1)
        pen.dot(bow(turn, 1.62, 1), 0.085, 1)
        pen.dot(hip, 0.08, 1)
    }

    /// A plate: half of leaves, a quarter of grains, a quarter of the rest.
    private static func meal(_ pen: ActionPen) {
        let t = pen.t
        pen.ring(0, 0, 0.86, 1, 1.1)
        pen.segment(0, -0.86, 0, 0.86, 0.9)
        pen.segment(0, 0, 0.86, 0, 0.9)
        for i in 0..<5 {
            let n = Double(i)
            let y: Double = -0.56 + n * 0.28
            let wide: Double = (0.4356 - y * y).squareRoot() - 0.14
            pen.curve(16, 0.95) { q in CGPoint(x: -0.14 - wide * q, y: y + 0.02 * sin(q * 3.2 + t * 0.9 + n)) }
        }
        for (i, grain) in [(0.24, -0.5), (0.52, -0.4), (0.3, -0.22)].enumerated() {
            pen.dot(grain.0, grain.1, 0.075 + 0.012 * sin(t + Double(i) * 2), 1)
        }
        for radius in [0.26, 0.44, 0.62] {
            pen.curve(16, 0.8) { q in CGPoint(x: radius * cos(0.24 + q * 1.1), y: radius * sin(0.24 + q * 1.1)) }
        }
    }

    /// A chain folding on itself, a light passing along it.
    private static func protein(_ pen: ActionPen) {
        let t = pen.t
        let fold: Double = 0.33 * (1 + 0.08 * sin(t * 0.8))
        let tall: Double = 0.34 * (1 + 0.06 * sin(t * 0.8))
        func at(_ q: Double) -> CGPoint {
            let a: Double = Double.pi * (1 + 4 * q)
            let x: Double = -0.86 + 0.137 * (a - Double.pi) - fold * sin(a)
            let y: Double = tall * cos(a) - 0.02
            return CGPoint(x: 0.9 * (x * cos(0.42) + y * sin(0.42)), y: 0.9 * (y * cos(0.42) - x * sin(0.42)))
        }
        pen.curve(120, 0.85, 1.15, at)
        for i in 0...16 {
            let q: Double = Double(i) / 16
            let away: Double = (FineMath.frac(q - t * 0.16) - 0.5) / 0.12
            let shine: Double = exp(-away * away)
            pen.dot(at(q), 0.072 + 0.018 * shine, 0.8 + 0.2 * shine)
        }
    }

    /// A phone whose picture shrinks to a point.
    private static func screen(_ pen: ActionPen) {
        let corner: Double = 0.17 * pen.pen.r
        let a = pen.at(CGPoint(x: -0.5, y: -0.88)), b = pen.at(CGPoint(x: 0.5, y: 0.88))
        var body = Path()
        body.addRoundedRect(in: CGRect(x: a.x, y: a.y, width: b.x - a.x, height: b.y - a.y), cornerSize: CGSize(width: corner, height: corner))
        pen.pen.stroke(body, 1, pen.line * 1.15)
        let lit: Double = 0.5 + 0.5 * cos(pen.t * 0.55)
        let wide: Double = 0.06 + 0.24 * lit
        pen.segment(-wide, 0, wide, 0, 1, 1.4)
        pen.dot(0, 0, 0.085, 1)
        for y in [-0.3, -0.18, 0.18, 0.3] { pen.segment(-wide * 0.75, y, wide * 0.75, y, 0.22 + 0.4 * lit) }
        pen.segment(-0.12, 0.72, 0.12, 0.72, 0.8)
    }

    /// The moon inside the twelve hours, one of them lit.
    private static func bedtime(_ pen: ActionPen) {
        let lean: Double = -0.5 + 0.05 * sin(pen.t * 0.4)
        let near: Double = 0.3, big: Double = 0.56, small: Double = 0.47
        let gap: Double = acos((near * near + big * big - small * small) / (2 * near * big))
        let middle = CGPoint(x: near * cos(lean), y: near * sin(lean))
        func outer(_ q: Double) -> CGPoint {
            let a: Double = lean + gap + q * (FineMath.tau - 2 * gap)
            return CGPoint(x: big * cos(a), y: big * sin(a))
        }
        let start = outer(1), end = outer(0)
        let from: Double = atan2(Double(start.y - middle.y), Double(start.x - middle.x))
        var to: Double = atan2(Double(end.y - middle.y), Double(end.x - middle.x))
        while to > from { to -= FineMath.tau }
        func inner(_ q: Double) -> CGPoint {
            let a: Double = from + (to - from) * q
            return CGPoint(x: Double(middle.x) + small * cos(a), y: Double(middle.y) + small * sin(a))
        }
        pen.curve(50, 1, 1.15, outer)
        pen.curve(40, 1, 1.15, inner)
        for (i, share) in [0.3, 0.62].enumerated() {
            pen.curve(40, 0.5 - Double(i) * 0.12, 0.8) { q in
                let a = outer(q), b = inner(1 - q)
                return CGPoint(x: Double(a.x) + Double(b.x - a.x) * share, y: Double(a.y) + Double(b.y - a.y) * share)
            }
        }
        for i in 0..<12 {
            let a: Double = Double(i) / 12 * FineMath.tau - Double.pi / 2
            let lit = i == 10
            pen.dot(0.9 * cos(a), 0.9 * sin(a), lit ? 0.115 + 0.012 * sin(pen.t * 1.2) : 0.045, lit ? 1 : 0.6)
        }
    }

    /// A flake.
    private static func cold(_ pen: ActionPen) {
        let lean: Double = 0.06 * sin(pen.t * 0.3) - Double.pi / 2
        for i in 0..<6 {
            let a: Double = lean + Double(i) * Double.pi / 3
            pen.segment(0, 0, 0.88 * cos(a), 0.88 * sin(a), 1, 1.1)
            for (m, twig) in [(0.42, 0.2), (0.66, 0.22)].enumerated() {
                let x: Double = twig.0 * cos(a), y: Double = twig.0 * sin(a)
                for side in [-0.95, 0.95] {
                    pen.segment(x, y, x + twig.1 * cos(a + side), y + twig.1 * sin(a + side), m == 0 ? 0.7 : 1)
                }
            }
        }
        pen.dot(0, 0, 0.1, 1)
    }

    /// Three warm currents rising.
    private static func heat(_ pen: ActionPen) {
        for (i, x) in [-0.5, 0, 0.5].enumerated() {
            let n = Double(i)
            let tall: Double = i == 1 ? 1.4 : 1.1
            func at(_ q: Double) -> CGPoint {
                CGPoint(x: x + 0.13 * sin(q * 6.6 - pen.t * 0.9 + n * 0.8) * (0.5 + 0.6 * q), y: 0.5 - tall * q)
            }
            pen.curve(40, i == 1 ? 1 : 0.8, 1.25, at)
            pen.dot(at(1), 0.065, 1)
        }
        pen.curve(24, 1, 1.1) { q in CGPoint(x: -0.8 + 1.6 * q, y: 0.74 + 0.1 * sin(q * Double.pi)) }
    }

    /// A line being written, and the pen at its end.
    private static func writing(_ pen: ActionPen) {
        let far: Double = (0.72 + 0.2 * sin(pen.t * 0.35)) * 4 * FineMath.tau
        func at(_ q: Double) -> CGPoint {
            let a: Double = q * far
            let y: Double = 0.12 - 0.3 * cos(a)
            return CGPoint(x: -0.9 + a * 0.062 - 0.13 * sin(a) - y * 0.28, y: y - 0.04)
        }
        pen.segment(-0.92, 0.56, 0.92, 0.56, 0.55)
        pen.segment(-0.92, 0.84, 0.34, 0.84, 0.4)
        pen.curve(160, 1, 1.2, at)
        let tip = at(1)
        let x = Double(tip.x), y = Double(tip.y)
        pen.dot(tip, 0.07, 1)
        pen.segment(x, y, x + 0.3, y - 0.62, 1, 1.5)
        pen.segment(x + 0.2, y - 0.66, x + 0.4, y - 0.56, 0.8)
    }

    /// Seven lines that become one point.
    private static func focus(_ pen: ActionPen) {
        for i in 0..<7 {
            let q: Double = Double(i - 3) / 3
            let shine: Double = 0.5 + 0.5 * sin(pen.t * 0.9 - abs(q) * 2)
            pen.curve(24, 0.6 + 0.4 * shine) { z in CGPoint(x: -0.92 + 1.5 * z, y: q * 0.8 * pow(1 - z, 1.5)) }
            pen.dot(-0.92, q * 0.8, 0.05, 0.9)
        }
        pen.dot(0.6, 0, 0.15, 1)
        pen.ring(0.6, 0, 0.3 + 0.025 * sin(pen.t * 1.2), 0.75, 0.9)
    }

    /// Two people, and what goes from one to the other.
    private static func bond(_ pen: ActionPen) {
        func way(_ side: Double, _ q: Double) -> CGPoint {
            let bow: Double = side * 0.52 * sin(q * Double.pi)
            return CGPoint(x: -0.6 + 1.2 * q + bow * 0.49, y: 0.34 - 0.68 * q + bow * 0.87)
        }
        // The two lines begin at the circles' edges.
        let first: Double = 0.13
        for side in [-1.0, 1.0] { pen.curve(40, 0.85) { way(side, first + (1 - 2 * first) * $0) } }
        for (x, y) in [(-0.6, 0.34), (0.6, -0.34)] {
            pen.ring(x, y, 0.25, 1, 1.1)
            pen.dot(x, y, 0.1, 1)
        }
        let there: Double = FineMath.frac(pen.t * 0.09), back: Double = 1 - FineMath.frac(pen.t * 0.09 + 0.5)
        for (side, q) in [(1.0, there), (-1.0, back)] where q > 0.2 && q < 0.8 { pen.dot(way(side, q), 0.085, 1) }
    }
}
