import Foundation

/// The small molecules that float with Food's dots (owner, 2027-01-02: "more molecules moving … in the cloud … a bit more faded …
/// glowing, up and down, flickering, just like the dots … different types of fades"). Real molecules of food, in thin lines. Those of a
/// cluster go round with its dots; the loose ones bob between. The places never change, only the floating and the light do.
extension LivingMeal {
    /// How one comes and goes. Neighbours never have the same.
    enum Fade: Int, CaseIterable, Sendable {
        /// Up and down, slowly, never out.
        case breathe
        /// Quick and uneven, as the dots are.
        case flicker
        /// Away for a while, then back.
        case comeAndGo
        /// Faint, and now and then bright for a moment.
        case shine

        /// 0 to 1. `chance` gives each its own pace and its own start.
        func light(at time: Double, chance: Double) -> Double {
            let start: Double = chance * 40
            switch self {
            case .breathe:
                return 0.62 + 0.38 * sin(time * (0.5 + 0.3 * chance) + start)
            case .flicker:
                let slow: Double = sin(time * (0.6 + 0.5 * chance) + start), quick: Double = sin(time * (2.1 + 0.8 * chance) + start * 1.7)
                return 0.56 + 0.3 * slow + 0.14 * quick
            case .comeAndGo:
                return LivingMath.smooth(-0.5, 0.75, sin(time * (0.24 + 0.14 * chance) + start))
            case .shine:
                let wave: Double = 0.5 + 0.5 * sin(time * (0.42 + 0.2 * chance) + start)
                return 0.34 + 0.66 * pow(wave, 7)
            }
        }
    }

    struct Floater: Sendable, Equatable {
        let key: String
        /// The middle of its cluster, or its own place.
        let x: Double
        let y: Double
        /// 0 for a loose one.
        let reach: Double
        let turn: Double
        let pace: Double
        /// Of the longer side.
        let size: Double
        let tilt: Double
        /// What is near is larger, clearer and moves more.
        let near: Double
        let fade: Fade
        let chance: Double
    }

    /// One of them at one moment.
    struct Floating: Sendable, Equatable {
        let x: Double
        let y: Double
        let angle: Double
        let strength: Double
        /// The soft light around it, only while it is bright.
        let glow: Double
    }

    /// Molecules that are still read when small: rings, short chains, the ones of every plate.
    static let small = [
        "glucose_g", "vitamin_c_mg", "caffeine_mg", "ala_g", "b6_mg", "niacin_mg", "tryptophan_g", "citric_acid", "fructose_g", "leucine_g",
        "thiamin_mg", "sfa_8_0_g", "pantothenic_mg", "theobromine_mg", "tyrosine_g", "epa_g", "glycine_g", "histidine_g", "sucrose_g", "choline_mg",
    ]

    static let perCluster = 9
    private static let columns = 4, rows = 4

    static func floaters(tile index: Int) -> [Floater] {
        let from: Double = Double(index) * tile, seed = 60_000 + index * 400
        var out: [Floater] = []
        func add(_ k: Int, x: Double, y: Double, reach: Double, turn: Double, pace: Double) {
            let near: Double = LivingDice.at(k + 31)
            out.append(Floater(key: small[(out.count * 7 + index * 3) % small.count], x: x, y: y, reach: reach, turn: turn, pace: pace,
                               size: 24 + 30 * near * near + 8 * LivingDice.at(k + 47), tilt: (LivingDice.at(k + 59) - 0.5) * 2.4, near: near,
                               fade: Fade.allCases[out.count % Fade.allCases.count], chance: LivingDice.at(k + 73)))
        }
        for (n, cluster) in clusters(tile: index).enumerated() {
            // All of one cluster at one pace, evenly round it: they never run into each other.
            let pace: Double = (n % 2 == 0 ? 1 : -1) * 0.024, first: Double = LivingDice.at(seed + n) * 2 * .pi
            for i in 0..<perCluster {
                let k = seed + 20 + n * 20 + i
                let inner: Bool = i % 3 == 0
                add(k, x: cluster.x * LivingPlan.width, y: cluster.y - from + margin, reach: cluster.radius * (inner ? 0.5 : 1.02 + 0.4 * LivingDice.at(k)),
                    turn: first + Double(i) / Double(perCluster) * 2 * .pi, pace: pace)
            }
        }
        // One to a field of a loose grid, and none where a cluster or a large molecule stands.
        let wide: Double = LivingPlan.width / Double(columns), high: Double = tile / Double(rows)
        let large = largeAround(tile: index), dense = clusters(tile: index)
        for i in 0..<(columns * rows) {
            let k = seed + 200 + i
            let x: Double = (Double(i % columns) + 0.2 + 0.6 * LivingDice.at(k)) * wide
            let y: Double = (Double(i / columns) + 0.2 + 0.6 * LivingDice.at(k + 90)) * high + margin
            let taken: Bool = large.contains { hypot($0.x * LivingPlan.width - x, $0.y - y) < $0.width * 0.5 + 26 }
                || dense.contains { hypot($0.x * LivingPlan.width - x, $0.y - from + margin - y) < $0.radius + 22 }
            if !taken { add(k, x: x, y: y, reach: 0, turn: 0, pace: 0) }
        }
        return out
    }

    /// The large molecules of a tile and of the two beside it, seen from this one: a cluster near its edge reaches into the next.
    static func largeAround(tile index: Int) -> [Molecule] {
        (max(0, index - 1)...(index + 1)).flatMap { other in
            molecules(tile: other).map { Molecule(key: $0.key, x: $0.x, y: $0.y + Double(other - index) * tile, width: $0.width, tilt: $0.tilt, strength: $0.strength) }
        }
    }

    /// `large`: from `largeAround`. One that passes them steps back, so no two are drawn over each other.
    static func float(_ one: Floater, tile index: Int, among large: [Molecule], at time: Double) -> Floating {
        let own: Double = one.chance * 50
        let far: Double = 0.6 + 0.6 * one.near
        var x: Double = one.x, y: Double = one.y
        if one.reach > 0 {
            let angle: Double = one.turn + time * one.pace
            let reach: Double = one.reach * (1 + 0.07 * sin(time * 0.35 + one.y))
            x += reach * cos(angle) * 1.1
            y += reach * sin(angle)
        } else {
            x += 13 * far * sin(time * (0.13 + 0.06 * one.chance) + own)
        }
        // Up and down.
        y += (one.reach > 0 ? 8 : 17) * far * sin(time * (0.3 + 0.16 * one.chance) + own * 1.3)
        let light: Double = one.fade.light(at: time, chance: one.chance)
        let quiet: Double = calm(x, y + Double(index) * tile - margin)
        var room: Double = 1
        for molecule in large {
            let away: Double = hypot(molecule.x * LivingPlan.width - x, molecule.y - y)
            room = min(room, LivingMath.smooth(molecule.width * 0.3, molecule.width * 0.3 + 36, away))
        }
        let strength: Double = (0.27 + 0.33 * one.near) * light * quiet * (0.12 + 0.88 * room)
        return Floating(x: x, y: y, angle: one.tilt + 0.22 * sin(time * (0.17 + 0.1 * one.chance) + own), strength: strength,
                     glow: strength * LivingMath.smooth(0.62, 1, light))
    }

    /// The large ones breathe too, never below two thirds.
    static func breath(_ i: Int, at time: Double) -> Double {
        0.83 + 0.17 * sin(time * (0.42 + 0.12 * LivingDice.at(i + 300)) + Double(i) * 2.3)
    }
}
