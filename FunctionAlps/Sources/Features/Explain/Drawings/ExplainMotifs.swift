import Foundation

/// What food is made of, drawn the same way in every film: an amino acid, a sugar, a fatty acid, a fibre.
extension ExplainPen {
    private typealias M = ExplainMath

    /// One amino acid. There are twenty kinds; five marks are enough to see that they differ.
    mutating func amino(_ kind: Int, _ x: Double, _ y: Double, _ radius: Double, _ alpha: Double = 1) {
        hole(x, y, radius)
        switch ((kind % 5) + 5) % 5 {
        case 0: dot(x, y, radius, alpha)
        case 1: ring(x, y, radius * 0.92, alpha, max(1, radius * 0.2))
        case 2:
            ring(x, y, radius * 0.92, alpha, max(1, radius * 0.16))
            dot(x, y, radius * 0.42, alpha)
        case 3:
            dot(x, y, radius, alpha * 0.34)
            ring(x, y, radius * 0.92, alpha, max(1, radius * 0.14))
        default:
            ring(x, y, radius * 0.92, alpha, max(1, radius * 0.16))
            line([M.at(x - radius * 0.62, y + radius * 0.62), M.at(x + radius * 0.62, y - radius * 0.62)], alpha, max(1, radius * 0.16))
        }
    }

    /// One sugar: the ring of glucose, five carbons and an oxygen.
    mutating func sugar(_ x: Double, _ y: Double, _ radius: Double, turn: Double = 0, _ alpha: Double = 1, full: Bool = false) {
        let edge = M.hexagon(x, y, radius, turn: turn)
        hole(edge)
        if full { area(edge, alpha * 0.3) }
        loop(edge, alpha, max(1.1, radius * 0.12))
        dot(Double(edge[5].x), Double(edge[5].y), max(1.6, radius * 0.24), alpha)
    }

    /// Sugars linked along a line.
    mutating func starch(_ places: [CGPoint], _ radius: Double, _ alpha: Double = 1) {
        line(places, alpha * 0.8, max(1, radius * 0.13))
        for (i, place) in places.enumerated() { sugar(Double(place.x), Double(place.y), radius, turn: Double(i) * 0.5, alpha) }
    }

    /// Fibres as fine strands between two places.
    mutating func strands(from a: CGPoint, to b: CGPoint, count: Int, spread: Double, time: Double, _ alpha: Double = 0.9, width: Double = 1.4, drawn: Double = 1) {
        let long: Double = M.gap(a, b)
        guard long > 1, count > 0 else { return }
        let dx: Double = Double(b.x - a.x) / long, dy: Double = Double(b.y - a.y) / long
        let steps: Int = max(8, Int(long / 5))
        for k in 0..<count {
            let lane: Double = count == 1 ? 0 : Double(k) / Double(count - 1) - 0.5
            let way: Double = k % 2 == 0 ? 1 : -1
            let points: [CGPoint] = (0...steps).map { i in
                let q: Double = Double(i) / Double(steps)
                let belly: Double = 0.45 + 0.55 * sin(q * Double.pi)
                let wave: Double = sin(q * long / 26 + Double(k) * 1.1 + time * 0.6 * way) * spread * 0.3 * belly
                let off: Double = lane * spread + wave
                return M.at(Double(a.x) + dx * q * long - dy * off, Double(a.y) + dy * q * long + dx * off)
            }
            trace(points, drawn, alpha * (1 - 0.09 * Double(k % 4)), width)
        }
    }
}

/// A fatty acid as chemists draw it: every corner a carbon. A straight chain zigzags; a `kink` (a cis double bond) turns it.
struct ExplainAcid: Sendable {
    let carbons: Int
    /// The bonds that are double, counted from the head.
    var kinks: [Int] = []

    static let straight = ExplainAcid(carbons: 16)
    static let olive = ExplainAcid(carbons: 18, kinks: [9])
    /// ALA, the omega-3 of plants: the last kink is three steps from the end.
    static let omega3 = ExplainAcid(carbons: 18, kinks: [9, 12, 15])

    /// The corners, starting at (0, 0) and going on average to the right. `sway` bends it a little, as heat does.
    func corners(step: Double, sway: Double = 0, phase: Double = 0) -> [CGPoint] {
        var points: [CGPoint] = [.zero]
        var heading: Double = -Double.pi / 6
        var side: Double = 1
        for bond in 1..<carbons {
            let last = points[points.count - 1]
            points.append(CGPoint(x: Double(last.x) + cos(heading) * step, y: Double(last.y) + sin(heading) * step))
            // At a double bond of the cis kind the chain turns twice the same way; elsewhere left, then right.
            heading += side * Double.pi / 3 + sway * sin(phase + Double(bond) * 0.5)
            if !kinks.contains(bond + 1) { side = -side }
        }
        return points
    }
}

extension ExplainPen {
    /// The chain through its placed corners: the head, the bonds, the second line of a double bond.
    mutating func acid(_ acid: ExplainAcid, corners: [CGPoint], _ alpha: Double = 1, width: Double = 1.7, head: Double = 4, drawn: Double = 1) {
        trace(corners, drawn, alpha, width)
        guard let first = corners.first else { return }
        dot(Double(first.x), Double(first.y), head, alpha)
        for kink in acid.kinks where kink < corners.count && Double(kink) / Double(acid.carbons) < drawn {
            let a = corners[kink - 1], b = corners[kink]
            let long: Double = max(0.1, ExplainMath.gap(a, b))
            let nx: Double = -Double(b.y - a.y) / long * width * 2, ny: Double = Double(b.x - a.x) / long * width * 2
            let c = ExplainMath.mix(a, b, 0.14), d = ExplainMath.mix(a, b, 0.86)
            line([CGPoint(x: Double(c.x) + nx, y: Double(c.y) + ny), CGPoint(x: Double(d.x) + nx, y: Double(d.y) + ny)], alpha, width)
        }
    }

    /// The same, placed so that the middle of the chain lies at `x`, `y`.
    mutating func acid(_ acid: ExplainAcid, _ x: Double, _ y: Double, step: Double, turn: Double, sway: Double = 0, phase: Double = 0, _ alpha: Double = 1, width: Double = 1.7, head: Double = 4, drawn: Double = 1) {
        let raw = acid.corners(step: step, sway: sway, phase: phase)
        let cx: Double = raw.reduce(0) { $0 + Double($1.x) } / Double(raw.count), cy: Double = raw.reduce(0) { $0 + Double($1.y) } / Double(raw.count)
        let centred = raw.map { CGPoint(x: Double($0.x) - cx, y: Double($0.y) - cy) }
        self.acid(acid, corners: ExplainMath.place(centred, x, y, 1, turn: turn), alpha, width: width, head: head, drawn: drawn)
    }
}
