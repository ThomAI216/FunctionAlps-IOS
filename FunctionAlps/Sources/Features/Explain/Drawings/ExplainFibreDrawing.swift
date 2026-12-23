import Foundation

/// Fibre: what it is in a plant, its way through, the bacteria it feeds, the short chains they make, and why plants differ.
extension ExplainPen {
    private typealias M = ExplainMath

    mutating func fibre(_ beat: Int, _ t: Double) {
        switch beat {
        case 0: fibrePlant(t)
        case 1: fibrePassage(t)
        case 2: fibreBacteria(t)
        case 3: fibreShortChains(t)
        default: fibreKinds(t)
        }
    }

    /// A leaf, and through a lens the strands that hold it up.
    private mutating func fibrePlant(_ t: Double) {
        food(.leaf, 150, 176, 138, turn: -0.12, drawn: M.ease(t, 0, 1.6), width: 2)
        let open: Double = M.ease(t, 1.3, 2.3)
        guard open > 0 else { return }
        let x: Double = M.mix(150, 246, open), y: Double = M.mix(170, 190, open), r: Double = 82 * open
        hole(x, y, r)
        // Strands woven two ways, cut by the edge of the lens.
        for k in 0..<13 {
            let lane: Double = (Double(k) - 6) / 6.6
            let half: Double = sqrt(max(0, 1 - lane * lane))
            let across: Bool = k % 2 == 1
            let points: [CGPoint] = (0...26).map { i in
                let along: Double = (Double(i) / 26 * 2 - 1) * half
                let off: Double = lane + sin(along * 5 + Double(k) * 1.7 + t * 0.7) * 0.045
                let px: Double = across ? along : off, py: Double = across ? off : along
                let turn: Double = -0.5
                return M.at(x + (px * cos(turn) - py * sin(turn)) * r, y + (px * sin(turn) + py * cos(turn)) * r)
            }
            line(points, across ? 0.95 : 0.6, across ? 2.4 : 1.6)
        }
        ring(x, y, r, 1, 2.4)
        line([M.at(x + r * 0.71, y + r * 0.71), M.at(x + r * 1.06, y + r * 1.06)], open, 5)
    }

    /// Four lanes joined by round turns.
    private static let gut: [CGPoint] = {
        let turns: [(x: Double, y: Double, side: Double)] = [(280, 101, 1), (80, 181, -1), (280, 261, 1)]
        var points: [CGPoint] = (0..<20).map { M.at(-30 + Double($0) * 15.5, 61) }
        for (n, turn) in turns.enumerated() {
            points += (0...12).map { i in
                let a: Double = -Double.pi / 2 + Double(i) * Double.pi / 12
                return M.at(turn.x + cos(a) * 40 * turn.side, turn.y + sin(a) * 40)
            }
            let to: Double = n == 2 ? -30 : (turn.side > 0 ? 80 : 280)
            let steps: Int = Int(abs(turn.x - to) / 15)
            points += (1..<steps).map { i in M.at(M.mix(turn.x, to, Double(i) / Double(steps)), turn.y + 40) }
        }
        return points
    }()

    /// The small intestine: the rest of the meal leaves through the wall, the strands go on.
    private mutating func fibrePassage(_ t: Double) {
        let path = Self.gut, wide: Double = 26
        for side in [-1.0, 1.0] {
            let wall: [CGPoint] = path.indices.map { i in
                let a = path[max(0, i - 1)], b = path[min(path.count - 1, i + 1)]
                let long: Double = max(0.1, M.gap(a, b))
                let push: Double = wide + sin(Double(i) * 0.32 - t * 2.2) * 2.4
                return M.at(Double(path[i].x) - Double(b.y - a.y) / long * push * side, Double(path[i].y) + Double(b.x - a.x) / long * push * side)
            }
            line(wall, 0.72, 1.8)
        }
        let long: Double = M.length(path)
        let front: Double = M.mix(0.12, 0.97, min(1, t / 5))
        // The meal around the strands gets thinner on the way.
        for i in 0..<34 {
            let share: Double = front - 0.02 - M.chance(i, 91) * 0.17
            guard share > 0 else { continue }
            let leaves: Double = 0.2 + M.chance(i, 92) * 0.6
            let place = M.along(path, share)
            let off: Double = (M.chance(i, 93) - 0.5) * 34
            if share < leaves {
                dot(Double(place.point.x) - sin(place.way) * off, Double(place.point.y) + cos(place.way) * off, 3.4, 0.95)
            } else {
                let exit = M.along(path, leaves), away: Double = min(1, (share - leaves) * 9)
                let far: Double = M.mix(off, off < 0 ? -48 : 48, away)
                dot(Double(exit.point.x) - sin(exit.way) * far, Double(exit.point.y) + cos(exit.way) * far, 3.4, 0.95 * (1 - M.ease(away, 0.55, 1)))
            }
        }
        for k in 0..<5 {
            let points: [CGPoint] = (0...26).compactMap { i in
                let share: Double = front - Double(i) / 26 * 112 / long
                guard share > 0 else { return nil }
                let place = M.along(path, share)
                let lane: Double = (Double(k) - 2) * 5.4
                let off: Double = lane + sin(Double(i) * 0.6 + Double(k) * 1.4 - t * 2) * 3
                return M.at(Double(place.point.x) - sin(place.way) * off, Double(place.point.y) + cos(place.way) * off)
            }
            line(points, 1, 2)
        }
    }

    /// A bacterium: a rod with its nucleoid, or a round one.
    private mutating func bacterium(_ i: Int, _ x: Double, _ y: Double, turn: Double, size: Double = 1, _ alpha: Double = 1, time: Double) {
        if i % 4 == 3 {
            hole(x, y, 9 * size)
            ring(x, y, 9 * size, alpha, 1.8)
            dot(x + 2, y - 1, 3 * size, alpha * 0.7)
            return
        }
        let long: Double = (15 + 5 * M.chance(i, 95)) * size, r: Double = 7.5 * size
        let right = M.ellipse(long, 0, r, r, from: -Double.pi / 2, to: Double.pi / 2, steps: 10)
        let left = M.ellipse(-long, 0, r, r, from: Double.pi / 2, to: Double.pi * 1.5, steps: 10)
        let edge = M.place(right + left, x, y, 1, turn: turn)
        hole(edge)
        area(edge, alpha * 0.16)
        loop(edge, alpha, 1.8)
        line(M.place(M.smooth([M.at(-long * 0.6, 1), M.at(-long * 0.2, -2.5), M.at(long * 0.2, 2.5), M.at(long * 0.6, -1)]), x, y, 1, turn: turn), alpha * 0.8, 1.3)
        let tail: [CGPoint] = (0...8).map { s in M.at(-long - r - Double(s) * 2.6 * size, sin(Double(s) * 1.1 - time * 6 + Double(i)) * 2.6 * size) }
        line(M.place(tail, x, y, 1, turn: turn), alpha * 0.65, 1.1)
    }

    /// They come to the strands and eat them, bite by bite.
    private mutating func fibreBacteria(_ t: Double) {
        let left: Double = 1 - 0.55 * M.ease(t, 1.8, 5)
        for k in 0..<7 {
            let y: Double = 180 + (Double(k) - 3) * 13
            let bites: Int = 5
            for part in 0...bites {
                // Each strand is eaten from the places where the bacteria sit.
                let from: Double = 16 + Double(part) * 66 + M.chance(k * 7 + part, 96) * 16
                let long: Double = 66 * M.mix(1.1, left * (0.4 + 0.7 * M.chance(k * 5 + part, 97)), M.ease(t, 1.6, 5))
                let points: [CGPoint] = stride(from: from, through: min(350, from + long), by: 5).map { x in
                    M.at(x, y + sin(x / 30 + Double(k) * 1.2 + t * 0.7) * 6)
                }
                line(points, 0.9 - 0.08 * Double(k % 3), 1.9)
            }
        }
        for i in 0..<13 {
            let above: Bool = i % 2 == 0
            let home = M.at(28 + Double(i) * 25.5, 180 + (above ? -1 : 1) * (26 + 28 * M.chance(i, 98)))
            let start = M.at(M.chance(i, 99) * 360, above ? -40 : 400)
            let q: Double = M.ease(t, 0.1 + Double(i) * 0.1, 1.7 + Double(i) * 0.12)
            let place = M.mix(start, home, q)
            let wiggle: Double = sin(t * 3 + Double(i)) * 1.6
            bacterium(i, Double(place.x) + wiggle, Double(place.y) + wiggle * 0.6, turn: (M.chance(i, 94) - 0.5) * 1.5 + sin(t + Double(i)) * 0.12, time: t)
        }
    }

    /// Two, three or four carbons long, they drift down like a wave; the wall lights up where they land.
    private mutating func fibreShortChains(_ t: Double) {
        for i in 0..<6 { bacterium(i, 34 + Double(i) * 59, 48 + 20 * M.chance(i, 101) + sin(t * 1.4 + Double(i)) * 4, turn: (M.chance(i, 102) - 0.5) * 1.1, size: 1.12, time: t) }
        let floor: Double = 276
        for c in 0..<9 {
            let x: Double = -2 + Double(c) * 45.5
            let arrival: Double = 2.3 + abs(Double(c) - 3) * 0.16
            let lit: Double = M.ease(t, arrival, arrival + 0.9) * (0.75 + 0.25 * sin(t * 2.4 - Double(c) * 0.6))
            let body = M.smooth([M.at(x - 20, floor + 66), M.at(x - 20, floor + 12), M.at(x - 13, floor + 2), M.at(x + 13, floor + 2), M.at(x + 20, floor + 12), M.at(x + 20, floor + 66), M.at(x + 13, floor + 76), M.at(x - 13, floor + 76)], closed: true, steps: 5)
            area(body, 0.3 * lit)
            loop(body, 0.85, 1.7)
            for h in 0..<6 { let hx: Double = x - 12.5 + Double(h) * 5; line([M.at(hx, floor + 1), M.at(hx, floor - 9)], 0.75, 1.3) }
            dot(x, floor + 50, 8.5, 0.35 + 0.6 * lit)
        }
        for i in 0..<21 {
            let carbons: Int = 2 + i % 3
            let start: Double = 0.2 + Double(i % 7) * 0.34 + Double(i / 7) * 0.3
            let run: Double = t < start ? 0 : M.wrap((t - start) * 0.36, 1)
            guard t > start else { continue }
            let x: Double = 20 + M.scatter(i, 2).x * 320 + sin(run * 6 + Double(i)) * 12
            let y: Double = M.mix(78, floor - 6, run)
            let shown: Double = min(1, run * 8) * (1 - M.ease(run, 0.9, 1))
            let turn: Double = sin(t * 0.9 + Double(i)) * 0.7
            let points: [CGPoint] = (0..<carbons).map { c in M.at((Double(c) - Double(carbons - 1) / 2) * 11, c % 2 == 0 ? 3.6 : -3.6) }
            let placed = M.place(points, x, y, 1, turn: turn)
            line(placed, shown, 2.2)
            for (c, p) in placed.enumerated() { dot(Double(p.x), Double(p.y), c == 0 ? 4 : 2.8, shown) }
        }
    }

    /// Every plant has strands of its own: long, wavy, short, curled.
    private mutating func fibreKinds(_ t: Double) {
        let spots: [(food: ExplainFood, x: Double, y: Double, size: Double, turn: Double)] = [
            (.carrot, 68, 92, 56, 0.5), (.apple, 180, 88, 48, 0), (.pod, 292, 92, 54, -0.15), (.wheat, 116, 262, 56, 0.2), (.almond, 244, 262, 46, 0.3),
        ]
        for (i, spot) in spots.enumerated() {
            let come: Double = M.ease(t, Double(i) * 0.3, 1.2 + Double(i) * 0.3)
            food(spot.food, spot.x, spot.y + sin(t * 0.9 + Double(i) * 1.7) * 2.5, spot.size, turn: spot.turn, drawn: come)
            let grown: Double = M.ease(t, 1 + Double(i) * 0.3, 2.6 + Double(i) * 0.3)
            for k in 0..<4 {
                let base: Double = spot.y + 62 + (i > 2 ? 4 : 0) + Double(k) * 6.5
                let points: [CGPoint] = (0...40).map { s in
                    let q: Double = Double(s) / 40 * 2 - 1
                    let phase: Double = Double(k) * 0.9 + t * 0.8
                    switch i {
                    case 0: return M.at(spot.x + q * 44, base + sin(q * 3 + phase) * 1.6)
                    case 1: return M.at(spot.x + q * 40, base + sin(q * 10 + phase) * 3.2)
                    case 2: return M.at(spot.x + q * 38 + cos(q * 22) * 4, base + sin(q * 22 + phase * 0.3) * 4)
                    case 3: return M.at(spot.x + q * 46, base + (abs(M.wrap(q * 6 + Double(k) * 0.5, 2) - 1) - 0.5) * 6)
                    default: return M.at(spot.x + q * 34, base + sin(q * 5 + phase) * 3.4)
                    }
                }
                trace(points, grown, 0.95 - 0.1 * Double(k), 1.5)
            }
        }
    }
}
