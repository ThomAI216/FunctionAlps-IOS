import Foundation

/// Two films. The Food page: the picture of a plate, the drawing of the day, its three lines, the plan. Today: the day that fills,
/// the targets, the week behind a line.
extension ExplainPen {
    private typealias M = ExplainMath

    mutating func foodDay(_ beat: Int, _ t: Double) {
        switch beat {
        case 0: todayScan(t)
        case 1: dayRises(t)
        case 2: dayLines(t)
        default: todayPlan(t)
        }
    }

    mutating func today(_ beat: Int, _ t: Double) {
        switch beat {
        case 0: todayFills(t)
        case 1: todayTargets(t, opens: false)
        default: todayTargets(t + 1.6, opens: true)
        }
    }

    // MARK: The drawing of the food day

    private static let meals: [Double] = [0.14, 0.44, 0.76]

    /// A meal as a hill: up quickly, down slowly. `late` and `long` tell the three lines apart.
    private static func hill(_ x: Double, _ height: Double, late: Double = 0, long: Double = 1) -> Double {
        var sum: Double = 0
        for (i, meal) in meals.enumerated() {
            let q: Double = (x - meal - late + 0.05) / (0.055 * long)
            guard q > 0 else { continue }
            let size: Double = i == 1 ? 1 : (i == 0 ? 0.74 : 0.86)
            sum += size * q * exp(1 - q)
        }
        return sum * height
    }

    /// The hours under the drawing, and the plate of each meal once the day has come to it.
    private mutating func dayGround(_ t: Double, now: Double, from: Double = 24, wide: Double = 312) {
        for i in 0...24 {
            let x: Double = from + Double(i) * wide / 24
            line([M.at(x, 288), M.at(x, i % 6 == 0 ? 300 : 294)], i % 6 == 0 ? 0.8 : 0.4, 1.4)
        }
        for meal in Self.meals {
            let come: Double = M.ease(now, meal - 0.06, meal)
            let x: Double = from + meal * wide
            ring(x, 322, 11 * come, come, 1.6)
            dot(x, 322, 4.5 * come, come)
        }
    }

    /// The day goes by: every meal rises in orange, digestion comes down after it and fades.
    private mutating func dayRises(_ t: Double) {
        let now: Double = M.mix(0, 1, min(1, t / 3.9))
        dayGround(t, now: now)
        let steps: Int = 156
        func place(_ i: Int) -> CGPoint {
            let q: Double = Double(i) / Double(steps)
            return M.at(24 + q * 312, 272 - Self.hill(q, 168) + sin(q * 16 - t * 1.6) * 2)
        }
        let seen: Int = Int(now * Double(steps))
        for i in stride(from: 0, to: max(0, seen), by: 2) {
            let q: Double = Double(i) / Double(steps)
            let last: Double = Self.meals.last { $0 - 0.065 <= q } ?? -1
            let since: Double = last < 0 ? 1 : max(0, q - last + 0.05) / 0.3
            let points: [CGPoint] = [place(i), place(i + 1), place(i + 2)]
            let foot: [CGPoint] = [M.at(Double(points[2].x), 280), M.at(Double(points[0].x), 280)]
            // Orange turns to green a little after the top.
            let green: Double = last < 0 ? 1 : M.ease(since, 0.2, 0.42)
            let strong: Double = last < 0 ? 0.4 : M.mix(1, 0.45, M.ease(since, 0.4, 1))
            ink = .meal
            area(points + foot, 0.3 * strong * (1 - green))
            line(points, strong * (1 - green), 4)
            ink = .digestion
            area(points + foot, 0.22 * strong * green)
            line(points, strong * green, 4)
            ink = .white
        }
        let tip = place(min(steps, seen))
        dot(Double(tip.x), Double(tip.y), 6.5, 1)
        ring(Double(tip.x), Double(tip.y), 12 + sin(t * 3) * 1.5, 0.5, 1.4)
    }

    /// Protein, carbs and fats, each with its own small sign, and the points that travel along them.
    private mutating func dayLines(_ t: Double) {
        dayGround(t, now: 1, from: 66, wide: 276)
        let lines: [(ink: ExplainInk, base: Double, height: Double, late: Double, long: Double)] = [
            (.protein, 128, 62, 0.012, 1.25), (.carbs, 196, 76, 0, 0.85), (.fat, 262, 48, 0.03, 1.7),
        ]
        for (k, item) in lines.enumerated() {
            let points: [CGPoint] = (0...120).map { i in
                let q: Double = Double(i) / 120
                let rise: Double = Self.hill(q, item.height, late: item.late, long: item.long)
                return M.at(66 + q * 276, item.base - rise + sin(q * 13 - t * 1.4 + Double(k) * 2) * 1.8)
            }
            let start: Double = 0.2 + Double(k) * 0.7
            let drawn: Double = M.ease(t, start, start + 1.9)
            ink = item.ink
            trace(points, drawn, 1, 3.4)
            ink = .white
            for n in 0..<3 {
                let share: Double = M.wrap(t * 0.11 + Double(n) / 3 + Double(k) * 0.13, 1)
                guard share < drawn else { continue }
                let spot = M.along(points, share).point
                dot(Double(spot.x), Double(spot.y), 4.6, min(1, share * 12) * min(1, (1 - share) * 12))
            }
            let come: Double = M.ease(t, start - 0.2, start + 0.5)
            switch k {
            case 0: for i in 0..<3 { amino(i + 1, 18 + Double(i) * 14, item.base - (i == 1 ? 6 : -2), 6, come) }
            case 1: for i in 0..<2 { sugar(22 + Double(i) * 20, item.base - Double(i) * 5, 9, turn: 0.2, come) }
            default: acidAround(.olive, 32, item.base, step: 3.1, turn: -0.1, time: t, come, width: 1.5, head: 2.6)
            }
        }
    }

    // MARK: The pages

    /// The light passes over the plate; what it has seen is drawn bright and marked with small points.
    private mutating func todayScan(_ t: Double) {
        let run: Double = M.ease(t, 0.5, 3)
        // After the picture the light comes back now and then.
        let x: Double = t < 3.4 ? M.mix(34, 326, run) : M.mix(34, 326, 0.5 - 0.5 * cos((t - 3.4) * 0.8 + Double.pi))
        ring(180, 180, 134, 0.85, 1.9)
        ring(180, 180, 104, 0.4, 1.2)
        let foods: [(food: ExplainFood, x: Double, y: Double, size: Double, turn: Double)] = [(.fish, 158, 146, 66, -0.25), (.carrot, 246, 166, 42, 0.5), (.pod, 166, 226, 54, -0.05)]
        for item in foods {
            let seen: Double = t > 3 ? 1 : M.ease(M.mix(34, 326, run), item.x - 30, item.x + 40)
            food(item.food, item.x, item.y, item.size, turn: item.turn, alpha: 0.38 + 0.6 * seen, width: 1.9)
        }
        for i in 0..<34 {
            let a: Double = Double(i) * 2.39996, r: Double = 98 * sqrt((Double(i) + 0.5) / 34)
            let px: Double = 180 + cos(a) * r, py: Double = 184 + sin(a) * r * 0.86
            let since: Double = x - px
            let on: Double = t < 3.4 ? (since > 0 ? 1 : 0) : 1
            dot(px, py, 2.1, on * (0.55 + 0.45 * exp(-pow(since / 40, 2))))
        }
        for k in 0..<9 { line([M.at(x - Double(k) * 4.5, 40), M.at(x - Double(k) * 4.5, 320)], k == 0 ? 1 : 0.3 - Double(k) * 0.032, k == 0 ? 2.4 : 3.4) }
        for (sx, sy) in [(-1.0, -1.0), (1.0, -1.0), (1.0, 1.0), (-1.0, 1.0)] {
            let cx: Double = 180 + sx * 162, cy: Double = 180 + sy * 162
            line([M.at(cx, cy - sy * 34), M.at(cx, cy - sy * 10), M.at(cx - sx * 3, cy - sy * 3), M.at(cx - sx * 10, cy), M.at(cx - sx * 34, cy)], 1, 2.6)
        }
    }

    private static let inks: [ExplainInk] = [.protein, .carbs, .fat, .fibre]

    /// Three plates go into the ring, one after the other, and the four lines grow with each.
    private mutating func todayFills(_ t: Double) {
        let meals: [Double] = (0..<3).map { M.ease(t, 1 + Double($0) * 1.05, 1.8 + Double($0) * 1.05) }
        let share: Double = meals[0] * 0.24 + meals[1] * 0.32 + meals[2] * 0.2
        for i in 0..<60 {
            let q: Double = Double(i) / 60, a: Double = q * 2 * Double.pi - Double.pi / 2
            let on: Bool = q < share
            let long: Double = on ? 16 + 2 * sin(t * 1.4 + Double(i) * 0.5) : 12
            line([M.at(180 + cos(a) * 92, 122 + sin(a) * 92), M.at(180 + cos(a) * (92 - long), 122 + sin(a) * (92 - long))], on ? 1 : 0.34, 2.6)
        }
        for i in 0..<3 {
            let q: Double = M.ease(t, 0.2 + Double(i) * 1.05, 1.3 + Double(i) * 1.05)
            let from = M.at(i == 1 ? 390 : -30, 60 + Double(i) * 60)
            let place = M.mix(from, M.at(180 + (Double(i) - 1) * 40, 122 + (i == 1 ? -8 : 8)), q)
            let x: Double = Double(place.x), y: Double = Double(place.y), size: Double = M.mix(30, 17, q)
            hole(x, y, size)
            ring(x, y, size, 1, 1.8)
            ring(x, y, size * 0.72, 0.5, 1.1)
            dot(x - size * 0.2, y, size * 0.26, 0.9)
            dot(x + size * 0.26, y + size * 0.14, size * 0.16, 0.9)
        }
        let parts: [[Double]] = [[0.2, 0.34, 0.24], [0.3, 0.28, 0.1], [0.14, 0.3, 0.2], [0.16, 0.2, 0.26]]
        for (k, part) in parts.enumerated() {
            let y: Double = 252 + Double(k) * 29
            let filled: Double = zip(part, meals).reduce(0) { $0 + $1.0 * $1.1 }
            line([M.at(46, y), M.at(314, y)], 0.24, 7)
            ink = Self.inks[k]
            line([M.at(46, y), M.at(46 + max(1, 268 * filled), y)], 1, 7)
            ink = .white
        }
    }

    /// Four lines on their way to the same mark. Then a finger opens one, and its week stands up.
    private mutating func todayTargets(_ t: Double, opens: Bool) {
        let open: Double = opens ? M.ease(t, 2.9, 3.7) : 0
        let filled: [Double] = [0.78, 0.62, 0.86, 0.5]
        for k in 0..<4 {
            let chosen: Bool = k == 1
            let y: Double = M.mix(76 + Double(k) * 58, chosen ? 318 : 76 + Double(k) * 58, open)
            let strong: Double = chosen ? 1 : 1 - open
            guard strong > 0 else { continue }
            let grown: Double = filled[k] * (opens ? 1 : M.ease(t, 0.3 + Double(k) * 0.35, 2.1 + Double(k) * 0.35))
            line([M.at(30, y), M.at(306, y)], 0.24 * strong, 9)
            ink = Self.inks[k]
            line([M.at(30, y), M.at(30 + max(1, 276 * grown), y)], strong, 9)
            ink = .white
            // What the day still has room for, up to the mark.
            for d in stride(from: 30 + 276 * grown + 14, to: 300, by: 11) { dot(d, y, 1.6, 0.8 * strong) }
            line([M.at(320, y - 15), M.at(320, y + 15)], strong, 2.6)
        }
        let tap: Double = opens ? M.ease(t, 1.9, 2.4) * (1 - M.ease(t, 3.1, 3.5)) : 0
        if tap > 0 {
            ring(202, 134, 21, tap, 2)
            ring(202, 134, 21 + 24 * M.ease(t, 2.5, 3.1), tap * 0.5, 1.5)
        }
        guard open > 0 else { return }
        let week: [Double] = [0.72, 0.94, 0.6, 1.06, 0.84, 0.98, 0.62]
        for (i, day) in week.enumerated() {
            let x: Double = 54 + Double(i) * 42
            let up: Double = M.ease(t, 3.2 + Double(i) * 0.1, 4.2 + Double(i) * 0.1)
            line([M.at(x, 270), M.at(x, 70)], 0.2 * open, 15)
            if up > 0 { ink = .carbs; line([M.at(x, 270), M.at(x, 270 - 180 * day * up)], i == 6 ? 1 : 0.72, 15); ink = .white }
        }
        line([M.at(30, 90), M.at(330, 90)], open, 1.8)
    }

    /// A week of plates; today's next one opens into its recipe, and the list ticks itself off.
    private mutating func todayPlan(_ t: Double) {
        let open: Double = M.ease(t, 1.5, 2.7)
        for d in 0..<7 {
            for m in 0..<3 {
                let x: Double = 42 + Double(d) * 46, y: Double = 54 + Double(m) * 46
                let come: Double = M.ease(t, Double(d) * 0.1 + Double(m) * 0.08, 0.7 + Double(d) * 0.1 + Double(m) * 0.08)
                let next: Bool = d == 2 && m == 1
                let past: Bool = d < 2 || (d == 2 && m == 0)
                guard !next else { continue }
                ring(x, y, 15 * come, past ? 0.95 : 0.5, 1.6)
                if past { dot(x, y, 8 * come, 0.8) }
            }
        }
        let x: Double = M.mix(134, 98, open), y: Double = M.mix(100, 262, open), size: Double = M.mix(15, 66, open) * M.ease(t, 0.2, 0.9)
        line(M.smooth([M.at(134, 116), M.at(134, 160), M.at(108, 190)]), 0.5 * open, 1.4)
        ring(134, 100, 15, open * 0.8, 1.6)
        hole(x, y, size)
        ring(x, y, size, 1, 2.2)
        ring(x, y, size * 0.78, 0.45 * open, 1.2)
        if open > 0.5 {
            food(.fish, x - 4, y - 14, 36 * open, turn: -0.2, drawn: M.ease(t, 2.3, 3.1))
            food(.leaf, x + 6, y + 22, 26 * open, turn: 0.2, drawn: M.ease(t, 2.5, 3.3))
        }
        for k in 0..<4 {
            let ly: Double = 214 + Double(k) * 32
            let come: Double = M.ease(t, 2.5 + Double(k) * 0.18, 3.2 + Double(k) * 0.18)
            guard come > 0 else { continue }
            ring(200, ly, 8, come, 1.6)
            line([M.at(220, ly), M.at(220 + (84 + 34 * M.chance(k, 141)) * come, ly)], 0.8, 2.2)
            let ticked: Double = M.ease(t, 3.5 + Double(k) * 0.45, 3.8 + Double(k) * 0.45)
            if ticked > 0, k < 3 { dot(200, ly, 8 * ticked, 1) }
        }
    }
}
