import Foundation

/// The three food scores. The ring around every drawing is the score itself: its parts are as long as they weigh in
/// `supabase/functions/_shared/meals/meal-scores.ts`, and each beat fills the part it speaks about, for one example meal.
struct ExplainScoreRing: Sendable, Equatable {
    /// What each part weighs; together 1.
    let weights: [Double]
    /// How much of each part the example meal earns.
    let earned: [Double]

    static let plants = ExplainScoreRing(weights: [0.45, 0.35, 0.2], earned: [0.78, 0.86, 0.7])
    static let fat = ExplainScoreRing(weights: [0.55, 0.35, 0.1], earned: [0.86, 0.92, 0.8])
    static let carbs = ExplainScoreRing(weights: [0.4, 0.35, 0.25], earned: [0.62, 0.8, 0.7])
}

extension ExplainPen {
    private typealias M = ExplainMath

    /// A hundred ticks in three stretches; `filled` says how far each part has come, 0 to 1 of what it earns.
    mutating func scoreRing(_ ring: ExplainScoreRing, filled: [Double], active: Int?, time: Double) {
        let own = fade
        // The ring stands still while the drawings inside it change.
        fade = 1
        var start: Double = 0
        for (part, weight) in ring.weights.enumerated() {
            let ticks: Int = Int((weight * 100).rounded())
            let lit: Double = ring.earned[part] * filled[part] * Double(ticks)
            for i in 0..<ticks {
                let share: Double = start + (Double(i) + 0.5) / 100 * 0.955 + 0.0075
                let a: Double = share * 2 * Double.pi - Double.pi / 2
                let on: Double = min(1, max(0, lit - Double(i)))
                let long: Double = 11 + (active == part ? 5 : 0) + on * 2 * sin(time * 1.4 + Double(i) * 0.5)
                line([M.at(180 + cos(a) * 172, 180 + sin(a) * 172), M.at(180 + cos(a) * (172 - long), 180 + sin(a) * (172 - long))], 0.28 + 0.7 * on, 2.1)
            }
            start += weight
        }
        fade = own
    }

    // MARK: Plants and fibre

    mutating func plantsScore(_ beat: Int, _ t: Double) {
        let grow: Double = M.ease(t, 0.8, 3.6)
        scoreRing(.plants, filled: [0, 1, 2].map { part in beat - 1 > part ? 1 : (beat - 1 == part ? grow : 0) }, active: (1...3).contains(beat) ? beat - 1 : nil, time: t)
        switch beat {
        case 1: fibreGathers(t)
        case 2: plantsArrive(t)
        case 3: plateShare(t)
        default: plate(t, foods: [(.leaf, 140, 136, 48, -0.4), (.carrot, 232, 150, 44, 0.7), (.pod, 172, 228, 50, -0.1)], drawn: beat == 0 ? M.ease(t, 0, 2.6) : 1)
        }
    }

    /// A plate from above.
    private mutating func plate(_ t: Double, foods: [(food: ExplainFood, x: Double, y: Double, size: Double, turn: Double)], drawn: Double) {
        trace(M.ellipse(180, 180, 134, 134, steps: 72), drawn * 1.6, 0.85, 1.8)
        trace(M.ellipse(180, 180, 106, 106, steps: 72), drawn * 1.6 - 0.3, 0.4, 1.2)
        for (i, item) in foods.enumerated() {
            food(item.food, item.x, item.y + sin(t + Double(i) * 2) * 1.6, item.size, turn: item.turn, drawn: min(1, max(0, drawn * 2 - 0.4 - Double(i) * 0.25)))
        }
    }

    /// Fibres leave the foods and lie together: the more there are, the further the ring fills.
    private mutating func fibreGathers(_ t: Double) {
        let foods: [(ExplainFood, Double, Double, Double)] = [(.carrot, 92, 110, 30), (.pod, 180, 82, 34), (.leaf, 266, 114, 34)]
        for item in foods { food(item.0, item.1, item.2, item.3, turn: item.0 == .leaf ? 0.3 : -0.1, alpha: 0.7, width: 1.4) }
        for k in 0..<14 {
            let q: Double = M.ease(t, 0.6 + Double(k) * 0.18, 1.6 + Double(k) * 0.18)
            guard q > 0 else { continue }
            let source = foods[k % 3]
            let y: Double = 246 - Double(k) * 6.2
            let half: Double = M.mix(10, 98 - abs(Double(k) - 6) * 3, q)
            let cx: Double = M.mix(source.1, 180, q), cy: Double = M.mix(source.2, y + 14, q)
            let points: [CGPoint] = (0...30).map { i in
                let along: Double = Double(i) / 30 * 2 - 1
                return M.at(cx + along * half, cy + sin(along * 5 + Double(k) * 1.3 + t * 0.7) * 6 * q)
            }
            line(points, 0.95 - 0.06 * Double(k % 4), 1.7)
        }
    }

    /// One plant after the other. The first brings the most to the ring, the sixth the least.
    private mutating func plantsArrive(_ t: Double) {
        let plants: [(ExplainFood, Double)] = [(.leaf, 38), (.carrot, 36), (.pod, 38), (.apple, 32), (.almond, 30), (.wheat, 36)]
        for (i, plant) in plants.enumerated() {
            let a: Double = Double(i) * Double.pi / 3 - Double.pi / 2
            let come: Double = M.ease(t, 0.4 + Double(i) * 0.5, 1.3 + Double(i) * 0.5)
            let far: Double = M.mix(30, 90, come)
            food(plant.0, 180 + cos(a) * far, 180 + sin(a) * far, plant.1 * (0.6 + 0.4 * come), turn: sin(t * 0.8 + Double(i)) * 0.08, drawn: come)
        }
        let seen: Int = plants.indices.filter { t > 0.9 + Double($0) * 0.5 }.count
        if seen > 0 { word("\(seen)", 180, 180, size: 50, 1) }
    }

    /// The plate as grains: the bright ones are plants, their part grows.
    private mutating func plateShare(_ t: Double) {
        ring(180, 180, 134, 0.85, 1.8)
        let share: Double = M.mix(0.12, 0.7, M.ease(t, 0.7, 3.4))
        for i in 0..<230 {
            let r: Double = 122 * sqrt((Double(i) + 0.5) / 230), a: Double = Double(i) * 2.39996
            let x: Double = 180 + cos(a) * r, y: Double = 180 + sin(a) * r
            var angle: Double = atan2(y - 180, x - 180) + Double.pi / 2
            if angle < 0 { angle += 2 * Double.pi }
            if angle / (2 * Double.pi) < share {
                let turn: Double = a + sin(t + Double(i)) * 0.2
                let long: Double = 5.4
                let leaf: [CGPoint] = [M.at(-long, 0), M.at(0, -2.6), M.at(long, 0), M.at(0, 2.6)]
                area(M.place(leaf, x, y, 1, turn: turn), 0.95)
            } else {
                ring(x, y, 2.2, 0.42, 1.1)
            }
        }
        for a in [-Double.pi / 2, share * 2 * Double.pi - Double.pi / 2] { line([M.at(180, 180), M.at(180 + cos(a) * 134, 180 + sin(a) * 134)], 0.85, 1.6) }
    }

    // MARK: Fat quality

    mutating func fatScore(_ beat: Int, _ t: Double) {
        let grow: Double = M.ease(t, 0.8, 3.4)
        scoreRing(.fat, filled: [0, 1, 2].map { part in beat - 1 > part ? 1 : (beat - 1 == part ? grow : 0) }, active: (1...3).contains(beat) ? beat - 1 : nil, time: t)
        switch beat {
        case 0: sourceNotAmount(t)
        case 1: fatSources(t)
        case 2: fatShares(t)
        case 3: omegaExtra(t)
        default: plate(t, foods: [(.fish, 170, 142, 62, -0.15), (.olive, 224, 220, 38, 0), (.walnut, 134, 222, 32, 0.2)], drawn: 1)
        }
    }

    /// The drop grows and shrinks and the ring does not care; a thread leads back to the food it came from.
    private mutating func sourceNotAmount(_ t: Double) {
        let size: Double = 30 + 13 * sin(t * 1.7)
        let foods: [(ExplainFood, Double, Double, Double)] = [(.olive, 100, 110, 44), (.walnut, 262, 112, 38), (.fish, 180, 278, 54)]
        for (i, item) in foods.enumerated() {
            let come: Double = M.ease(t, 0.3 + Double(i) * 0.5, 1.6 + Double(i) * 0.5)
            let from: CGPoint = [M.at(112, 144), M.at(248, 142), M.at(180, 254)][i]
            let link = M.smooth([from, M.at(i == 2 ? 172 : (Double(from.x) + 180) / 2, (Double(from.y) + 184) / 2 + 8), M.at(180, 184)])
            trace(link, M.ease(t, 1.4 + Double(i) * 0.4, 2.4 + Double(i) * 0.4), 0.7, 1.4)
            food(item.0, item.1, item.2, item.3, drawn: come)
        }
        let edge: Double = size
        hole(M.place(M.smooth([M.at(0, -1.9), M.at(0.98, 0.1), M.at(0, 1), M.at(-0.98, 0.1)], closed: true), 180, 190, edge))
        drop(180, 190, edge, 0.3)
        drop(180, 190, edge, 1, full: false)
    }

    /// The foods part: the ones that count most rise and shine, the others sink.
    private mutating func fatSources(_ t: Double) {
        let q: Double = M.ease(t, 0.6, 2.8)
        let up: [(ExplainFood, Double, Double)] = [(.walnut, 98, 34), (.olive, 180, 40), (.fish, 264, 44)]
        let down: [(ExplainFood, Double, Double)] = [(.sausage, 128, 40), (.fries, 232, 34)]
        for (i, item) in up.enumerated() { food(item.0, item.1, M.mix(180, i == 1 ? 98 : 134, q) + sin(t + Double(i)) * 2, item.2 * M.mix(0.8, 1.06, q), alpha: M.mix(0.6, 1, q), width: 1.9) }
        for (i, item) in down.enumerated() { food(item.0, item.1, M.mix(180, 262, q) + sin(t * 0.8 + Double(i)) * 1.5, item.2 * M.mix(1, 0.86, q), alpha: M.mix(0.6, 0.42, q)) }
        for k in 0..<3 {
            let x: Double = 98 + Double(k) * 83
            line(M.smooth([M.at(x - 9, 200), M.at(x, 190), M.at(x + 9, 200)], steps: 3), 0.6 * q, 1.8)
        }
    }

    /// The chains of a meal, sorted: the kinked ones make the bright side.
    private mutating func fatShares(_ t: Double) {
        let q: Double = M.ease(t, 0.7, 2.8)
        for i in 0..<11 {
            let kinked: Bool = i % 4 != 3
            let slot: Int = kinked ? i - i / 4 : i / 4
            let mixed = M.at(100 + M.chance(i, 111) * 160, 90 + M.chance(i, 112) * 180)
            let home = kinked ? M.at(130 + Double(slot % 2) * 58 - Double(slot / 2) * 2, 92 + Double(slot / 2) * 48 + Double(slot % 2) * 14) : M.at(276 + Double(slot) * 17, 180)
            let place = M.mix(mixed, home, q)
            let turn: Double = M.mix(M.chance(i, 113) * 6, kinked ? 0.35 : Double.pi / 2, q)
            acid(kinked ? .olive : .straight, Double(place.x), Double(place.y), step: kinked ? 6 : 7.6, turn: turn, sway: 0.04, phase: t * 1.6 + Double(i), kinked ? 1 : M.mix(1, 0.5, q), width: 1.8, head: 3.2)
        }
    }

    private mutating func omegaExtra(_ t: Double) {
        food(.fish, 180, 116, 66, turn: -0.08, drawn: M.ease(t, 0, 1.2), alpha: 0.9)
        let kind = ExplainAcid.omega3
        let corners = Self.around(kind, 180, 230, step: 17, turn: 0.95, time: t * 1.4, sway: 0.02)
        acid(kind, corners: corners, 1, width: 2.2, head: 4.5, drawn: M.ease(t, 0.6, 2))
        let on: Double = M.ease(t, 1.9, 2.4)
        guard on > 0 else { return }
        line([corners[14], corners[15]], on, 4.4)
        for step in 0..<3 { dot(Double(corners[17 - step].x), Double(corners[17 - step].y), 4.6 * on, on) }
    }

    // MARK: Carb quality

    mutating func carbScore(_ beat: Int, _ t: Double) {
        let grow: Double = M.ease(t, 0.8, 3.4)
        var filled: [Double] = [0, 1, 2].map { part in beat - 1 > part ? 1 : (beat - 1 == part ? grow : 0) }
        // This part starts full and goes down with every spoon of sugar in the glass.
        if beat == 3 { filled[2] = M.mix(1 / ExplainScoreRing.carbs.earned[2], 1, M.ease(t, 1, 3.8)) * M.ease(t, 0, 0.6) }
        scoreRing(.carbs, filled: filled, active: (1...3).contains(beat) ? beat - 1 : nil, time: t)
        switch beat {
        case 0: wrappedChain(t)
        case 1: fibreForCarbs(t)
        case 2: wholeSources(t)
        case 3: sweetened(t)
        default: plate(t, foods: [(.wheat, 142, 150, 44, 0.3), (.apple, 224, 150, 38, 0), (.pod, 182, 232, 50, -0.1)], drawn: 1)
        }
    }

    private mutating func wrappedChain(_ t: Double) {
        let places: [CGPoint] = (0..<7).map { i in
            let step: Double = i % 2 == 0 ? -9 : 9
            let sway: Double = sin(t * 0.8 + Double(i) * 0.7) * 6
            return M.at(72 + Double(i) * 36, 180 + step + sway)
        }
        starch(places, 15)
        strands(from: M.at(48, 180), to: M.at(312, 180), count: 6, spread: 88, time: t, 0.95, width: 1.8, drawn: M.ease(t, 0.7, 2.8))
    }

    /// The chains lie there; strand after strand comes to them.
    private mutating func fibreForCarbs(_ t: Double) {
        for row in 0..<3 {
            let y: Double = 112 + Double(row) * 68
            let half: Int = row == 1 ? 4 : 3
            let places: [CGPoint] = (-half...half).map { i in
                let step: Double = i % 2 == 0 ? -6 : 6
                let sway: Double = sin(t * 0.7 + Double(i + row * 3)) * 3
                return M.at(180 + Double(i) * 28, y + step + sway)
            }
            starch(places, 11.5, 0.8)
            let wide: Double = Double(half) * 28 + 26
            strands(from: M.at(180 - wide, y), to: M.at(180 + wide, y), count: 4, spread: 50, time: t + Double(row), 1, width: 1.8, drawn: M.ease(t, 0.7 + Double(row) * 0.8, 2 + Double(row) * 0.8))
        }
    }

    private mutating func wholeSources(_ t: Double) {
        let foods: [(food: ExplainFood, x: Double, y: Double, size: Double, turn: Double)] = [(.wheat, 122, 118, 48, 0.2), (.pod, 236, 114, 52, -0.15), (.carrot, 124, 236, 46, 0.4), (.apple, 236, 238, 44, 0)]
        for (i, item) in foods.enumerated() { food(item.food, item.x, item.y + sin(t + Double(i) * 1.6) * 2, item.size, turn: item.turn, drawn: M.ease(t, 0.3 + Double(i) * 0.6, 1.6 + Double(i) * 0.6), width: 1.9) }
    }

    /// Sugar pours into the drink; the sugar of the apple stays in the apple and is left out.
    private mutating func sweetened(_ t: Double) {
        food(.soda, 126, 186, 84, width: 1.9)
        for i in 0..<9 {
            let start: Double = 0.7 + Double(i) * 0.32
            let fall: Double = M.ease(t, start, start + 0.8)
            guard fall > 0 else { continue }
            let row: Int = i / 3, odd: Double = row % 2 == 0 ? 0 : 6
            let homeX: Double = 106 + Double(i % 3) * 17 + odd
            let home = M.at(homeX, 246 - Double(row) * 21)
            sugar(Double(home.x), M.mix(66, Double(home.y), fall), 9.5, turn: Double(i) * 0.7 + fall * 2, min(1, fall * 4), full: true)
        }
        food(.apple, 252, 192, 54, alpha: 0.6)
        for i in 0..<3 { sugar(230 + Double(i) * 22, 200 + (i == 1 ? 14 : 0), 9, turn: Double(i) + sin(t) * 0.1, 0.45) }
        strands(from: M.at(214, 204), to: M.at(290, 204), count: 3, spread: 38, time: t, 0.5, width: 1.2)
    }
}
