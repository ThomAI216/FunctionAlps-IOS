import Foundation

/// Vitamins and minerals: what they are, how little is needed, what they do in an enzyme, iron and oxygen, where they come from.
extension ExplainPen {
    private typealias M = ExplainMath

    mutating func micros(_ beat: Int, _ t: Double) {
        switch beat {
        case 0: microsWhat(t)
        case 1: microsTraces(t)
        case 2: microsEnzyme(t)
        case 3: microsIron(t)
        default: microsFoods(t)
        }
    }

    /// The real vitamin C beside four elements with their numbers.
    private mutating func microsWhat(_ t: Double) {
        for i in 0..<14 {
            let a: Double = Double(i) * 2.4 + t * 0.05
            dot(180 + cos(a) * (140 + 34 * M.chance(i, 121)), 180 + sin(a) * (134 + 30 * M.chance(i, 122)), 1.8 + 1.6 * M.chance(i, 123), 0.5)
        }
        let y: Double = 150 + sin(t * 0.8) * 4
        molecule("vitamin_c", x: 106, y: y + 28, width: 184, drawn: M.ease(t, 0.1, 2.2))
        let elements: [(key: String, x: Double, y: Double)] = [("iron", 252, 140), ("zinc", 316, 140), ("calcium", 252, 214), ("magnesium", 316, 214)]
        for (i, item) in elements.enumerated() {
            let come: Double = M.ease(t, 1 + Double(i) * 0.35, 1.8 + Double(i) * 0.35)
            tile(item.key, item.x, item.y + sin(t * 0.9 + Double(i)) * 2.5, 28, come)
        }
    }

    private mutating func tile(_ key: String, _ x: Double, _ y: Double, _ half: Double, _ shown: Double) {
        guard let element = NutrientCatalog.elements[key] else { return }
        let r: Double = half * 0.3
        let corners: [(Double, Double, Double)] = [(1, 1, 0), (-1, 1, 1), (-1, -1, 2), (1, -1, 3)]
        let edge: [CGPoint] = corners.flatMap { c in
            M.ellipse(x + c.0 * (half - r), y + c.1 * (half - r), r, r, from: c.2 * Double.pi / 2, to: (c.2 + 1) * Double.pi / 2, steps: 5)
        }
        hole(edge)
        loop(edge, shown * 0.8, 1.5)
        word(element.symbol, x - half * 0.06, y + half * 0.1, size: half * 1.16, shown)
        word("\(element.number)", x + half * 0.62, y - half * 0.6, size: half * 0.32, shown * 0.8, serif: false)
    }

    /// The structure the vitamin page shows, `x`, `y` being its middle.
    private mutating func molecule(_ key: String, x: Double, y: Double, width: Double, drawn: Double) {
        guard let data = MoleculeData.of(key) else { return }
        let box = data.bounds
        let scale: Double = width / Double(box.width)
        func place(_ p: CGPoint) -> CGPoint { M.at(x + (Double(p.x) - Double(box.midX)) * scale, y + (Double(p.y) - Double(box.midY)) * scale) }
        for stroke in data.strokes { for points in Self.lines(stroke.d) { trace(points.map(place), drawn, 1, max(1.5, stroke.w * scale)) } }
        let letters: Double = M.ease(drawn, 0.6, 1)
        var last = CGRect.null
        for points in Self.lines(data.fill) {
            let placed = points.map(place)
            let box = Self.box(placed)
            // The inside of a letter O is cut out again.
            if last.contains(box) { hole(placed) } else { area(placed, letters); last = box }
        }
    }

    private static func box(_ points: [CGPoint]) -> CGRect {
        let xs = points.map(\.x), ys = points.map(\.y)
        guard let x = xs.min(), let y = ys.min(), let right = xs.max(), let low = ys.max() else { return .null }
        return CGRect(x: x, y: y, width: right - x, height: low - y)
    }

    private static func lines(_ d: String) -> [[CGPoint]] {
        var out: [[CGPoint]] = [], open: [CGPoint] = []
        for step in MoleculePath.steps(d) {
            switch step {
            case .move(let p):
                if open.count > 1 { out.append(open) }
                open = [p]
            case .line(let p): open.append(p)
            case .quad(let p, let c):
                let a = open.last ?? p
                for s in 1...4 {
                    let q: Double = Double(s) / 4
                    open.append(M.mix(M.mix(a, c, q), M.mix(c, p, q), q))
                }
            case .close: if let first = open.first { open.append(first) }
            }
        }
        if open.count > 1 { out.append(open) }
        return out
    }

    /// A field of everything else, and the few grains that count here.
    private mutating func microsTraces(_ t: Double) {
        let bright: Set<Int> = [52, 95, 141, 188, 233, 270, 331]
        for i in 0..<400 {
            let r: Double = 172 * sqrt((Double(i) + 0.5) / 400), a: Double = Double(i) * 2.39996 + t * 0.03
            let x: Double = 180 + cos(a) * r, y: Double = 180 + sin(a) * r
            if bright.contains(i) {
                let on: Double = M.ease(t, 0.9 + Double(i % 7) * 0.28, 1.6 + Double(i % 7) * 0.28)
                let glow: Double = 0.75 + 0.25 * sin(t * 2 + Double(i))
                ring(x, y, 6, 0.35 * (1 - on), 1.3)
                hole(x, y, 13 * on)
                dot(x, y, 6 * on, 1)
                ring(x, y, (10.5 + glow * 1.5) * on, 0.7 * glow, 1.3)
            } else {
                ring(x, y, 6, 0.35, 1.3)
            }
        }
    }

    /// An enzyme waits; the small piece clicks in, and what comes to it leaves changed.
    private mutating func microsEnzyme(_ t: Double) {
        let fit: Double = M.ease(t, 0.7, 1.7)
        let shut: Double = fit * (0.5 + 0.5 * sin((t - 1.7) * 2.1))
        let edge: [CGPoint] = (0...200).map { i in
            let a: Double = Double(i) / 200 * 2 * Double.pi
            var r: Double = 108 + 7 * sin(a * 3 + 0.7) + 5 * sin(a * 5 + t * 0.8)
            // The pocket on the right, for the work; the notch on top, for the vitamin.
            let pocket: Double = abs(atan2(sin(a), cos(a)))
            r -= (62 - 14 * shut) * exp(-pow(pocket / 0.27, 2.6))
            let notch: Double = abs(atan2(sin(a + Double.pi / 2), cos(a + Double.pi / 2)))
            r -= 34 * exp(-pow(notch / 0.22, 2.6))
            return M.at(160 + cos(a) * r, 194 + sin(a) * r)
        }
        area(edge, 0.12 + 0.1 * fit)
        loop(edge, 0.95, 2.2)
        for k in 0..<4 {
            let points: [CGPoint] = (0...24).map { i in
                let q: Double = Double(i) / 24 * 2 - 1
                let wave: Double = sin(q * 7 + Double(k) * 1.8 + t * 0.6) * 9
                return M.at(136 + q * 62, 176 + Double(k) * 24 + wave)
            }
            line(points, 0.3, 1.3)
        }
        let px: Double = M.mix(262, 160, fit), py: Double = M.mix(10, 104, fit)
        dot(px, py, 19, 1)
        ring(px, py, 25 + sin(t * 2) * 1.5, 0.6 * fit, 1.5)
        // Two halves come in, one piece goes out.
        guard t > 1.7 else { return }
        for i in 0..<3 {
            let run: Double = M.wrap((t - 1.7) * 0.42 + Double(i) / 3, 1)
            guard (t - 1.7) * 0.42 + Double(i) / 3 >= 1 || i == 0 else { continue }
            let inward: Double = M.ease(run, 0, 0.45), outward: Double = M.ease(run, 0.58, 1)
            let shown: Double = min(1, run * 6) * (1 - M.ease(run, 0.88, 1))
            let gap: Double = 16 * (1 - M.ease(run, 0.42, 0.52))
            let x: Double = M.mix(M.mix(370, 232, inward), 370, outward)
            let y: Double = M.mix(M.mix(120, 194, inward), 292, outward)
            let joined: Bool = run > 0.5
            for side in [-1.0, 1.0] { loop(M.ellipse(x, y + side * (9 + gap), 13, 9, steps: 20), shown, 2) }
            if joined { dot(x, y, 4, shown) }
        }
    }

    /// Iron in the middle of its ring, oxygen landing on it, red blood cells passing behind.
    private mutating func microsIron(_ t: Double) {
        for i in 0..<7 {
            let x: Double = M.wrap(M.chance(i, 131) * 480 + t * (26 + 16 * M.chance(i, 132)), 480) - 60
            let y: Double = i % 2 == 0 ? 36 + M.chance(i, 133) * 26 : 304 + M.chance(i, 133) * 26
            let turn: Double = sin(t * 0.6 + Double(i)) * 0.5
            loop(M.ellipse(x, y, 30, 17, turn: turn), 0.55, 1.6)
            loop(M.ellipse(x, y, 15, 6.5, turn: turn), 0.35, 1.2)
        }
        let turn: Double = Double.pi / 4 + sin(t * 0.5) * 0.06
        for k in 0..<4 {
            let a: Double = turn + Double(k) * Double.pi / 2
            let five = ringOfHaem(a)
            loop(five, 0.95, 2.2)
            let next: Double = a + Double.pi / 4
            let bridge = M.at(180 + cos(next) * 78, 180 + sin(next) * 78)
            line([nearest(five, bridge), bridge, nearest(ringOfHaem(a + Double.pi / 2), bridge)], 0.95, 2.2)
            line([five[0], M.at(180 + cos(a) * 27, 180 + sin(a) * 27)], 0.6, 1.3)
        }
        hole(180, 180, 25)
        dot(180, 180, 25, 0.24)
        ring(180, 180, 25, 1, 2.2)
        word("Fe", 180, 181, size: 27, 1)
        // Oxygen travels in pairs.
        let land: Double = M.ease(t, 1, 2.4)
        for i in 0..<3 {
            let start = M.at(60 + Double(i) * 130, -30)
            let home = i == 1 ? M.at(180, 132) : M.at(60 + Double(i) * 130 + sin(t * 0.7 + Double(i)) * 8, 112 + Double(i) * 8)
            let place = M.mix(start, home, i == 1 ? land : M.ease(t, 0.3 + Double(i) * 0.3, 2 + Double(i) * 0.3))
            let tilt: Double = i == 1 ? M.mix(1, -0.5, land) : t * 0.5 + Double(i)
            for side in [-1.0, 1.0] {
                let x: Double = Double(place.x) + cos(tilt) * 9 * side, y: Double = Double(place.y) + sin(tilt) * 9 * side
                hole(x, y, 11)
                dot(x, y, 11, i == 1 ? 1 : 0.55)
            }
        }
    }

    /// One of the four small rings of haem: a nitrogen towards the iron, then four carbons.
    private func ringOfHaem(_ a: Double) -> [CGPoint] {
        let cx: Double = 180 + cos(a) * 66, cy: Double = 180 + sin(a) * 66
        return (0..<5).map { i in
            let b: Double = a + Double.pi + Double(i) * 2 * Double.pi / 5
            return M.at(cx + cos(b) * 23, cy + sin(b) * 23)
        }
    }

    private func nearest(_ points: [CGPoint], _ to: CGPoint) -> CGPoint { points.min { M.gap($0, to) < M.gap($1, to) } ?? to }

    /// Each food with something it is known for in the catalogue's own food lists.
    private mutating func microsFoods(_ t: Double) {
        let spots: [(food: ExplainFood, x: Double, y: Double, size: Double, turn: Double, mark: String)] = [
            (.citrus, 82, 92, 52, 0.1, "C"), (.fish, 254, 88, 78, -0.1, "D"), (.leaf, 88, 256, 66, -0.4, "Mg"), (.almond, 194, 262, 44, 0.2, "E"), (.pod, 294, 238, 52, -0.2, "Fe"),
        ]
        for (i, spot) in spots.enumerated() {
            let come: Double = M.ease(t, Double(i) * 0.3, 1.3 + Double(i) * 0.3)
            let y: Double = spot.y + sin(t * 0.9 + Double(i) * 1.7) * 3
            food(spot.food, spot.x, y, spot.size, turn: spot.turn, drawn: come)
            let on: Double = M.ease(t, 1.3 + Double(i) * 0.3, 2 + Double(i) * 0.3)
            let wx: Double = spot.x + spot.size * 0.62, wy: Double = y + spot.size * 0.6 + 27
            word(spot.mark, wx, wy + (1 - on) * 10, size: 30, on)
        }
    }
}
