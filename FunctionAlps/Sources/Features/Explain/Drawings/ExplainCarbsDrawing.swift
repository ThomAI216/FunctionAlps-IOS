import Foundation

/// Carbohydrates: sugars alone and in chains, the two speeds into the blood, brain and muscle, the foods.
extension ExplainPen {
    private typealias M = ExplainMath

    mutating func carbs(_ beat: Int, _ t: Double) {
        switch beat {
        case 0: carbsChain(t)
        case 1: carbsUptake(t, wrapped: false)
        case 2: carbsUptake(t, wrapped: true)
        case 3: carbsFuel(t)
        default: carbsFoods(t)
        }
    }

    private mutating func carbsChain(_ t: Double) {
        for i in 0..<16 {
            let spot = M.scatter(i, 1)
            let x: Double = M.wrap(spot.x * 420 + t * (3 + 5 * M.chance(i, 4)), 420) - 30
            let y: Double = 26 + spot.y * 308 + sin(t * 0.6 + Double(i)) * 7
            guard abs(y - 180) > 58 else { continue }
            sugar(x, y, 11 + 4 * M.chance(i, 3), turn: t * 0.3 + Double(i), 0.42)
        }
        let count = 9
        var places: [CGPoint] = [], landed: [Double] = []
        for i in 0..<count {
            let side: Double = i % 2 == 0 ? -11 : 11
            let home = M.at(24 + Double(i) * 39, 180 + side + sin(t * 0.7 + Double(i) * 0.6) * 9)
            let q: Double = M.ease(t, 0.2 + Double(i) * 0.22, 1.2 + Double(i) * 0.22)
            places.append(M.mix(M.at(Double(home.x) + (M.chance(i, 6) - 0.5) * 120, i % 2 == 0 ? -40 : 400), home, q))
            landed.append(q)
        }
        for i in 1..<count where landed[i] > 0.96 { line([places[i - 1], places[i]], 0.9, 2.2) }
        for i in 0..<count { sugar(Double(places[i].x), Double(places[i].y), 16, turn: landed[i] * 0.5 + sin(t * 0.5 + Double(i)) * 0.12) }
    }

    /// The gut above, its wall, the blood below; under it, how the sugar arrives over time.
    private mutating func carbsUptake(_ t: Double, wrapped: Bool) {
        let wall: Double = 168
        for i in 0..<15 {
            let x: Double = -4 + Double(i) * 26.3
            let cell = M.smooth([M.at(x - 11.5, wall + 20), M.at(x - 11.5, wall - 8), M.at(x, wall - 20), M.at(x + 11.5, wall - 8), M.at(x + 11.5, wall + 20)])
            line(cell + [cell[0]], 0.6, 1.3)
            dot(x, wall + 7, 2.6, 0.45)
        }
        // The blood runs under the wall.
        for k in 0..<2 {
            let y: Double = k == 0 ? wall + 32 : wall + 84
            line(stride(from: -5.0, through: 365, by: 8).map { M.at($0, y + sin($0 / 60 + t * 0.5) * 2) }, 0.36, 1.2)
        }
        let seen: Double = min(t, 5)
        if wrapped { chainUptake(seen, wall: wall) } else { looseUptake(seen, wall: wall) }
        curve(seen, wrapped: wrapped)
    }

    private mutating func looseUptake(_ t: Double, wall: Double) {
        for i in 0..<13 {
            let start: Double = 0.1 + Double(i) * 0.12
            let x: Double = 26 + Double((i * 5) % 13) * 25.6
            let fall: Double = M.ease(t, start, start + 1.5)
            guard fall < 1 else {
                let gone: Double = t - start - 1.5
                sugar(x + gone * 44, wall + 58 + sin(Double(i) * 2 + t) * 11, 9, turn: t * 0.5 + Double(i), max(0, 1 - gone * 0.24))
                continue
            }
            sugar(x, M.mix(18 + M.chance(i, 9) * 60, wall + 58, fall), 9, turn: t * 0.5 + Double(i))
        }
    }

    private mutating func chainUptake(_ t: Double, wall: Double) {
        let count = 9
        var held: [CGPoint] = []
        for i in 0..<count {
            let home = M.at(42 + Double(i) * 35, 78 + (i % 2 == 0 ? -8 : 8) + sin(t * 0.8 + Double(i) * 0.7) * 5)
            // The chain is cut from its end, one sugar after the other.
            let start: Double = 1 + Double(count - 1 - i) * 0.52
            let fall: Double = M.ease(t, start, start + 1.3)
            if fall <= 0 { held.append(home); continue }
            let gone: Double = max(0, t - start - 1.3)
            sugar(Double(home.x) + gone * 26, M.mix(Double(home.y), wall + 58, fall), 9, turn: Double(i) + t * 0.4 * fall)
        }
        starch(held, 12)
        strands(from: M.at(20, 78), to: M.at(342, 78), count: 4, spread: 52, time: t, 0.8, width: 1.3)
    }

    /// High and short, or low and long. The first one stays behind the second as a faint line.
    private mutating func curve(_ t: Double, wrapped: Bool) {
        let left: Double = 20, floor: Double = 344
        func fast(_ q: Double) -> Double { 66 * exp(-pow((q - 0.27) / 0.13, 2)) }
        func slow(_ q: Double) -> Double { 27 * M.ease(q, 0.08, 0.42) * (1 - M.ease(q, 0.62, 1.12)) }
        line([M.at(left, floor), M.at(340, floor)], 0.3, 1)
        let points: (_ shape: (Double) -> Double) -> [CGPoint] = { shape in (0...70).map { i in M.at(left + Double(i) / 70 * 320, floor - 3 - shape(Double(i) / 70)) } }
        if wrapped { line(points(fast), 0.28, 1.3) }
        let drawn: Double = min(1, max(0, (t - 0.5) / 3.7))
        let shape: (Double) -> Double = wrapped ? slow : fast
        let shown: [CGPoint] = Array(points(shape).prefix(max(1, Int(drawn * 70) + 1)))
        line(shown, 1, 2.6)
        if let end = shown.last { dot(Double(end.x), Double(end.y), 4.4, 1) }
    }

    /// A nerve cell of the brain and, at the end of its long thread, a muscle: sugar in, light out.
    private mutating func carbsFuel(_ t: Double) {
        let soma = M.at(104, 104)
        let body: [CGPoint] = (0...36).map { i in
            let a: Double = Double(i) / 36 * 2 * Double.pi
            let r: Double = 33 + 6 * sin(a * 3 + 0.6) + 1.5 * sin(t * 2)
            return M.at(Double(soma.x) + cos(a) * r, Double(soma.y) + sin(a) * r)
        }
        for i in 0..<6 {
            let a: Double = 2.3 + Double(i) * 0.66
            let reach: Double = 62 + 26 * M.chance(i, 41)
            let foot = M.at(Double(soma.x) + cos(a) * 34, Double(soma.y) + sin(a) * 34)
            let tip = M.at(Double(soma.x) + cos(a + 0.16) * reach, Double(soma.y) + sin(a + 0.16) * reach)
            line(M.smooth([foot, M.at(Double(foot.x) * 0.5 + Double(tip.x) * 0.5 + 4, Double(foot.y) * 0.5 + Double(tip.y) * 0.5 - 4), tip]), 0.8, 1.8)
            for s in [-0.42, 0.42] { line([tip, M.at(Double(tip.x) + cos(a + s) * 20, Double(tip.y) + sin(a + s) * 20)], 0.7, 1.2) }
        }
        let thread = M.smooth([M.at(132, 124), M.at(176, 150), M.at(196, 198), M.at(236, 232)], steps: 12)
        line(thread, 0.85, 2.2)
        // The muscle, pulled a little each time a light arrives.
        let beat: Double = M.wrap(t - 1.6, 1.3)
        let pull: Double = t > 2.4 ? exp(-pow((beat - 0.95) * 5, 2)) : 0
        for k in 0..<8 {
            let lane: Double = Double(k) - 3.5
            let points: [CGPoint] = (0...26).map { i in
                let q: Double = Double(i) / 26
                let wide: Double = 7 + 7 * sin(q * Double.pi) * (1 + 0.3 * pull)
                let along: Double = M.mix(-118 + 12 * pull, 118 - 12 * pull, q)
                return M.at(254 + along * 0.78 - lane * wide * 0.62, 264 + along * 0.5 + lane * wide * 0.78)
            }
            line(points, 0.72 + 0.28 * pull, 1.8)
        }
        for i in 0..<3 { line([thread[thread.count - 1], M.at(236 + Double(i - 1) * 16, 254 + Double(i) * 3)], 0.8, 1.5) }
        hole(body)
        loop(body, 0.95, 2)
        dot(Double(soma.x), Double(soma.y), 9 + 2 * exp(-pow((beat - 0.1) * 6, 2)), 0.85)
        // Sugar goes into the cell and into the muscle.
        for i in 0..<4 {
            let run: Double = M.wrap(t * 0.42 + Double(i) * 0.25, 1)
            let from = i % 2 == 0 ? M.at(-10, 214) : M.at(350, 120)
            let to = i % 2 == 0 ? M.at(94, 128) : M.at(276, 244)
            let place = M.mix(from, to, run)
            sugar(Double(place.x), Double(place.y) - sin(run * Double.pi) * 16, 10 * (1 - 0.5 * M.ease(run, 0.8, 1)), turn: t + Double(i), min(1, run * 5) * (1 - M.ease(run, 0.86, 1)))
        }
        if t > 1.6, beat < 0.95 {
            let spot = M.along(thread, beat / 0.95).point
            dot(Double(spot.x), Double(spot.y), 5, 1)
            dot(Double(spot.x), Double(spot.y), 10, 0.25)
        }
    }

    private mutating func carbsFoods(_ t: Double) {
        let spots: [(food: ExplainFood, x: Double, y: Double, size: Double, turn: Double)] = [
            (.wheat, 84, 118, 84, 0.28), (.pod, 246, 98, 80, -0.15), (.apple, 252, 256, 70, 0.08), (.yoghurt, 104, 282, 66, 0),
        ]
        for (i, spot) in spots.enumerated() {
            let come: Double = M.ease(t, Double(i) * 0.3, 1.4 + Double(i) * 0.3)
            let y: Double = spot.y + sin(t * 0.9 + Double(i) * 1.7) * 3
            if spot.food == .yoghurt { grainBowl(spot.x, y, spot.size, come); continue }
            food(spot.food, spot.x, y, spot.size, turn: spot.turn, drawn: come)
            guard spot.food == .apple else { continue }
            let inside: Double = M.ease(t, 1.8, 2.8)
            if inside > 0 { starch((0..<3).map { M.at(spot.x + (Double($0) - 1) * 26, y + 10 + ($0 == 1 ? 8 : -4)) }, 11 * inside, inside) }
            strands(from: M.at(spot.x - 46, y + 8), to: M.at(spot.x + 46, y + 8), count: 3, spread: 36, time: t, 0.75 * inside, width: 1.1)
        }
    }

    /// A bowl of whole grains.
    private mutating func grainBowl(_ x: Double, _ y: Double, _ size: Double, _ drawn: Double) {
        let edge = M.place(ExplainFood.yoghurt.sketch.outline, x, y, size)
        for i in 0..<22 where drawn > 0.5 {
            let row: Int = i / 8
            let gx: Double = x + (Double(i % 8) - 3.5) * 14 * (1 - 0.2 * Double(row)) + (M.chance(i, 51) - 0.5) * 6
            let gy: Double = y - size * 0.3 - Double(row) * 9 + abs(Double(i % 8) - 3.5) * 2.6
            loop(M.ellipse(gx, gy, 7, 4.2, turn: M.chance(i, 52) * 3, steps: 12), 0.8 * M.ease(drawn, 0.5, 1), 1.2)
        }
        trace(edge, drawn, 0.95, 1.6)
        line(M.place([CGPoint(x: -0.3, y: 0.64), CGPoint(x: -0.32, y: 0.74), CGPoint(x: 0.32, y: 0.74), CGPoint(x: 0.3, y: 0.64)], x, y, size), 0.7 * drawn, 1.3)
    }
}
