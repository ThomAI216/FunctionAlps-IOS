import Foundation

/// Fats: three chains on one holder, straight against kinked, the skin of a cell, omega-3, the foods.
extension ExplainPen {
    private typealias M = ExplainMath

    mutating func fats(_ beat: Int, _ t: Double) {
        switch beat {
        case 0: fatsThree(t)
        case 1: fatsPacking(t)
        case 2: fatsMembrane(t)
        case 3: fatsOmega(t)
        default: fatsFoods(t)
        }
    }

    /// One fat as it is in food: three fatty acids held by a small piece at one end.
    private mutating func fatsThree(_ t: Double) {
        let lanes: [Double] = [158, 206, 254]
        let kinds: [ExplainAcid] = [.olive, .straight, .straight]
        for i in 0..<3 {
            let start: Double = 0.4 + Double(i) * 0.5
            let slide: Double = (1 - M.ease(t, start, start + 1.3)) * 330
            let raw = kinds[i].corners(step: i == 0 ? 17.5 : 18.5, sway: 0.028, phase: t * 1.1 + Double(i) * 2)
            let corners = M.place(raw, 62 + slide, lanes[i], 1, turn: 0)
            acid(kinds[i], corners: corners, 1, width: 2.2, head: 5.5)
            line([M.at(34, lanes[i]), M.at(62, lanes[i])], M.ease(t, start + 1.2, start + 1.5), 2.2)
        }
        line(lanes.map { M.at(34, $0) }, 1, 2.6)
        for lane in lanes { dot(34, lane, 7.5, 1) }
        // Others like it, far behind.
        for i in 0..<4 {
            let x: Double = M.wrap(M.chance(i, 61) * 420 + t * 5, 440) - 40
            let y: Double = i % 2 == 0 ? 34 + M.chance(i, 62) * 22 : 306 + M.chance(i, 62) * 20
            for k in 0..<3 { acid(kinds[k], x, y + Double(k) * 10, step: 6, turn: 0.1, sway: 0.03, phase: t + Double(i + k), 0.3, width: 1, head: 1.8) }
        }
    }

    /// Left: straight chains lie side by side, like butter. Right: kinked ones cannot, and stay liquid.
    private mutating func fatsPacking(_ t: Double) {
        let packed: Double = M.ease(t, 0.4, 2.4)
        for i in 0..<9 {
            let home: Double = 34 + Double(i) * 14.5
            let x: Double = M.mix(26 + M.chance(i, 71) * 130, home, packed)
            let turn: Double = Double.pi / 2 + (M.chance(i, 72) - 0.5) * 1.7 * (1 - packed)
            acid(.straight, x, M.mix(60 + M.chance(i, 73) * 130, 122, packed), step: 11.5, turn: turn, sway: 0.03 * (1 - packed), phase: t, 1, width: 1.9, head: 4)
        }
        for i in 0..<6 {
            let x: Double = 234 + Double(i % 2) * 76 + sin(t * 0.7 + Double(i) * 2) * 9
            let y: Double = 66 + Double(i / 2) * 62 + cos(t * 0.6 + Double(i) * 1.4) * 8
            let spin: Double = t * 0.24 * (i % 2 == 0 ? 1 : -1)
            acidAround(.olive, x, y, step: 7, turn: Double(i) * 1.9 + spin, time: t * 2 + Double(i), 1, width: 1.8, head: 3.6)
        }
        line([M.at(186, 34), M.at(186, 330)], 0.22, 1)
        food(.butter, 92, 284, 54, drawn: M.ease(t, 1.6, 2.8))
        oilBowl(268, 284, t, M.ease(t, 1.8, 3))
    }

    /// The same chain, `x`, `y` being its middle.
    mutating func acidAround(_ kind: ExplainAcid, _ x: Double, _ y: Double, step: Double, turn: Double, time: Double, _ alpha: Double, width: Double, head: Double) {
        acid(kind, corners: Self.around(kind, x, y, step: step, turn: turn, time: time), alpha, width: width, head: head)
    }

    static func around(_ kind: ExplainAcid, _ x: Double, _ y: Double, step: Double, turn: Double, time: Double, sway: Double = 0.04) -> [CGPoint] {
        let raw = kind.corners(step: step, sway: sway, phase: time)
        let n: Double = Double(raw.count)
        let cx: Double = raw.reduce(0) { $0 + Double($1.x) } / n
        let cy: Double = raw.reduce(0) { $0 + Double($1.y) } / n
        return M.place(raw.map { M.at(Double($0.x) - cx, Double($0.y) - cy) }, x, y, 1, turn: turn)
    }

    /// Oil finds its level while the dish rocks.
    private mutating func oilBowl(_ x: Double, _ y: Double, _ t: Double, _ drawn: Double) {
        let tilt: Double = sin(t * 1.3) * 0.13
        let dish = M.smooth([M.at(-56, -20), M.at(-42, 22), M.at(0, 34), M.at(42, 22), M.at(56, -20)])
        trace(M.place(dish, x, y, 1, turn: tilt), drawn, 0.95, 1.8)
        guard drawn >= 1 else { return }
        let level: [CGPoint] = (0...20).map { i in
            let q: Double = Double(i) / 20 * 2 - 1
            return M.at(x + q * 47, y - 1 + sin(q * 3 + t * 2.6) * 2.4)
        }
        let under: [CGPoint] = M.place(Array(dish.dropFirst(5).dropLast(5).reversed()), x, y, 1, turn: tilt)
        area(level + under, 0.26)
        line(level, 0.95, 1.8)
    }

    /// From the whole cell to its skin: two rows of fats, heads out, tails in.
    private mutating func fatsMembrane(_ t: Double) {
        let zoom: Double = M.ease(t, 0.9, 3)
        let size: Double = M.mix(0.3, 1.9, zoom)
        let radius: Double = 104 * pow(20, zoom)
        let top: Double = M.mix(76, 180, zoom)
        let middle: Double = top + radius
        let gap: Double = 15 * size
        let all: Int = Int((2 * Double.pi * radius / gap).rounded(.down))
        let reach: Int = min(all / 2, Int(340 / gap) + 1)
        for i in -reach...reach {
            let a: Double = Double(i) * 2 * Double.pi / Double(all)
            let swell: Double = sin(a * radius / 62 + t * 1.1) * 7 * zoom
            for side in [-1.0, 1.0] {
                let far: Double = radius + swell + side * 25 * size
                let hx: Double = 180 + sin(a) * far, hy: Double = middle - cos(a) * far
                guard hx > -12, hx < 372, hy > -12, hy < 372 else { continue }
                for tail in [-1.0, 1.0] {
                    let points: [CGPoint] = (0...4).map { s in
                        let q: Double = Double(s) / 4
                        let r: Double = far - side * q * 21 * size
                        let wag: Double = sin(q * 4 + t * 2.4 + Double(i) * 1.3 + tail)
                        let bend: Double = (tail * 3.1 + wag * 1.7 * q) * size
                        return M.at(180 + sin(a) * r + cos(a) * bend, middle - cos(a) * r + sin(a) * bend)
                    }
                    line(points, 0.6, max(0.7, 1.4 * size))
                }
                dot(hx, hy, 5.2 * size, 1)
            }
        }
        let inside: Double = 1 - M.ease(t, 1.1, 1.9)
        if inside > 0 {
            ring(196, 190, 30, 0.7 * inside, 1.6)
            dot(202, 186, 8, 0.6 * inside)
            for i in 0..<5 { line(M.ellipse(130 + Double(i % 2) * 90 + M.chance(i, 81) * 22, 140 + Double(i) * 24, 11, 5, turn: Double(i)), 0.5 * inside, 1.2) }
        }
    }

    /// The last kink of an omega-3 is three steps from the end: a light counts them.
    private mutating func fatsOmega(_ t: Double) {
        let kind = ExplainAcid.omega3
        let corners = Self.around(kind, 180, 176, step: 32, turn: 0.95, time: t * 1.2, sway: 0.012)
        acid(kind, corners: corners, 0.85, width: 2.6, head: 7, drawn: M.ease(t, 0, 1.6))
        let last: Int = corners.count - 1
        for step in 0..<3 {
            let on: Double = M.ease(t, 1.9 + Double(step) * 0.5, 2.2 + Double(step) * 0.5)
            guard on > 0 else { continue }
            let spot = corners[last - step]
            let middleX: Double = 180, middleY: Double = 176
            let out: Double = atan2(Double(spot.y) - middleY, Double(spot.x) - middleX)
            dot(Double(spot.x), Double(spot.y), 6.5 * on, 1)
            let off: Double = step == 2 ? 40 : 24
            word("\(step + 1)", Double(spot.x) + cos(out) * off, Double(spot.y) + sin(out) * off, size: 25, on)
        }
        let found: Double = M.ease(t, 3.4, 3.9)
        guard found > 0 else { return }
        let a = corners[last - 3], b = corners[last - 2]
        line([a, b], found, 5)
        let centre = M.mix(a, b, 0.5)
        ring(Double(centre.x), Double(centre.y), 25 + sin(t * 2) * 1.5, 0.9 * found, 1.6)
    }

    private mutating func fatsFoods(_ t: Double) {
        let spots: [(food: ExplainFood, x: Double, y: Double, size: Double, turn: Double)] = [
            (.olive, 100, 104, 70, 0), (.walnut, 258, 100, 62, 0.2), (.avocado, 96, 262, 70, -0.2), (.fish, 252, 262, 86, 0.1),
        ]
        for (i, spot) in spots.enumerated() {
            let come: Double = M.ease(t, Double(i) * 0.35, 1.5 + Double(i) * 0.35)
            let y: Double = spot.y + sin(t * 0.9 + Double(i) * 1.7) * 3
            food(spot.food, spot.x, y, spot.size, turn: spot.turn, drawn: come)
        }
        // A drop of oil falls from the olive.
        let fall: Double = M.wrap(t * 0.5, 1)
        if t > 1.6 { drop(80, 156 + fall * 34, 6.5, (1 - fall) * 0.95) }
        let inside: Double = M.ease(t, 2, 3)
        acidAround(.omega3, 256, 262, step: 6, turn: 0.95, time: t * 2, inside, width: 1.5, head: 2.6)
    }

    /// A drop, `radius` being its round half.
    mutating func drop(_ x: Double, _ y: Double, _ radius: Double, _ alpha: Double, full: Bool = true) {
        let edge = M.smooth([M.at(0, -1.9), M.at(0.55, -0.72), M.at(0.98, 0.1), M.at(0.7, 0.72), M.at(0, 1), M.at(-0.7, 0.72), M.at(-0.98, 0.1), M.at(-0.55, -0.72)], closed: true)
        let placed = M.place(edge, x, y, radius)
        if full { area(placed, alpha) } else { loop(placed, alpha, 1.8) }
    }
}
