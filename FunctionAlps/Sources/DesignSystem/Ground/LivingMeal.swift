import Foundation

/// Food's drawing: Orbi's points let loose. They drift, gather here and there, thin out elsewhere, and between them float real molecules
/// of food. One tile of the page at a time; the places never change, only the drifting does.
enum LivingMeal {
    static let tile: Double = 560
    /// A cluster near the edge of a tile reaches this far into the next one.
    static let margin: Double = 150

    struct Cluster: Sendable, Equatable {
        /// Across, 0 to 1, and down the page.
        let x: Double
        let y: Double
        let radius: Double
    }

    struct Molecule: Sendable, Equatable {
        let key: String
        let x: Double
        let y: Double
        let width: Double
        let tilt: Double
        let strength: Double
    }

    /// A point and how it moves.
    struct Speck: Sendable, Equatable {
        /// The middle of its cluster, or its own place.
        let x: Double
        let y: Double
        /// 0 for a loose one.
        let reach: Double
        let turn: Double
        let pace: Double
        let radius: Double
        let strength: Double
        let chance: Double
    }

    struct Dot: Sendable {
        let x: Double
        let y: Double
        let radius: Double
        let strength: Double
    }

    // MARK: Places

    private static let first = [Cluster(x: 0.86, y: 96, radius: 74), Cluster(x: 0.12, y: 212, radius: 58), Cluster(x: 0.92, y: 640, radius: 88), Cluster(x: 0.06, y: 930, radius: 80)]

    /// The first four stand as in the picture, the others take turns at the two edges, mostly on the right: headings begin at the left.
    static func cluster(_ i: Int) -> Cluster {
        if i < first.count { return first[i] }
        let right = i % 2 == 0
        return Cluster(x: right ? 0.84 + 0.1 * LivingDice.at(i + 40) : 0.04 + 0.06 * LivingDice.at(i + 40), y: 1240 + Double(i - first.count) * 300,
                       radius: right ? 94 : 80)
    }

    private static let shown = [
        Molecule(key: "vitamin_c", x: 0.75, y: 150, width: 96, tilt: -0.2, strength: 0.5),
        Molecule(key: "epa", x: 0.27, y: 206, width: 150, tilt: 0.16, strength: 0.32),
        Molecule(key: "folate", x: 0.9, y: 508, width: 150, tilt: -0.5, strength: 0.38),
        Molecule(key: "choline", x: 0.08, y: 540, width: 84, tilt: 0.5, strength: 0.32),
        Molecule(key: "vitamin_d3", x: 0.88, y: 1052, width: 150, tilt: 0.4, strength: 0.38),
        Molecule(key: "biotin", x: 0.86, y: 1392, width: 110, tilt: -0.2, strength: 0.42),
        Molecule(key: "folate", x: 0.1, y: 1650, width: 150, tilt: 0.3, strength: 0.28),
    ]
    private static let turns = ["epa", "vitamin_c", "choline", "vitamin_d3", "folate", "biotin"]

    static func molecule(_ i: Int) -> Molecule {
        if i < shown.count { return shown[i] }
        let n = i - shown.count, right = n % 3 != 2
        return Molecule(key: turns[n % turns.count], x: right ? 0.88 : 0.08, y: 1930 + Double(n) * 290, width: 104 + 46 * LivingDice.at(n + 60),
                        tilt: LivingDice.at(n + 80) - 0.5, strength: right ? 0.38 : 0.28)
    }

    /// Those whose middle stands on this tile, their `y` counted from the tile's own top, `margin` included.
    static func molecules(tile index: Int) -> [Molecule] {
        let from: Double = Double(index) * tile
        return (0..<160).map(molecule).filter { $0.y >= from && $0.y < from + tile }
            .map { Molecule(key: $0.key, x: $0.x, y: $0.y - from + margin, width: $0.width, tilt: $0.tilt, strength: $0.strength) }
    }

    static func clusters(tile index: Int) -> [Cluster] {
        let from: Double = Double(index) * tile
        return (0..<160).map(cluster).filter { $0.y >= from && $0.y < from + tile }
    }

    static let gathered = 130, loose = 136

    static func specks(tile index: Int) -> [Speck] {
        let from: Double = Double(index) * tile, seed = index * 5_000
        var out: [Speck] = []
        for (n, cluster) in clusters(tile: index).enumerated() {
            for i in 0..<gathered {
                let k = seed + n * gathered + i
                let b: Double = LivingDice.at(k + 700), depth: Double = 0.35 + 0.65 * LivingDice.at(k + 2_100)
                out.append(Speck(x: cluster.x * LivingPlan.width, y: cluster.y - from + margin, reach: cluster.radius * 1.15 * pow(b, 0.62),
                                 turn: LivingDice.at(k) * 2 * .pi, pace: 0.03 + 0.05 * (b - 0.5), radius: 0.7 + 1.75 * depth * depth, strength: depth,
                                 chance: LivingDice.at(k + 1_400)))
            }
        }
        for i in 0..<loose {
            let k = seed + 3_000 + i
            let depth: Double = 0.35 + 0.65 * LivingDice.at(k + 2_100)
            out.append(Speck(x: LivingDice.at(k) * (LivingPlan.width + 30) - 15, y: LivingDice.at(k + 700) * tile + margin, reach: 0,
                             turn: Double(i), pace: 0.09 + 0.12 * LivingDice.at(k + 700), radius: 0.7 + 1.75 * depth * depth, strength: depth,
                             chance: LivingDice.at(k + 1_400)))
        }
        return out
    }

    // MARK: One moment

    static func dots(_ specks: [Speck], tile index: Int, at time: Double) -> [Dot] {
        specks.enumerated().map { i, speck in
            let own: Double = Double(i)
            var x: Double = speck.x, y: Double = speck.y
            if speck.reach > 0 {
                let angle: Double = speck.turn + time * speck.pace
                let reach: Double = speck.reach * (1 + 0.1 * sin(time * 0.35 + speck.y))
                x += reach * cos(angle) * 1.15 + 5 * sin(time * 0.3 + own)
                y += reach * sin(angle) + 6 * cos(time * 0.26 + own * 1.3)
            } else {
                x += 14 * sin(time * speck.pace + own)
                y += 16 * sin(time * (0.19 - speck.pace / 2) + own * 2.1)
            }
            let glint: Double = 0.55 + 0.45 * sin(time * (0.35 + 0.5 * speck.chance) + own * 1.7)
            let quiet: Double = calm(x, y + Double(index) * tile - margin)
            return Dot(x: x, y: y, radius: speck.radius, strength: (0.2 + 0.62 * speck.strength * glint) * quiet)
        }
    }

    /// Quiet behind the title, half as strong along the left where every heading begins.
    static func calm(_ x: Double, _ y: Double) -> Double {
        let title: Double = LivingMath.smooth(268, 232, x) * LivingMath.smooth(48, 66, y) * LivingMath.smooth(196, 178, y)
        let words: Double = LivingMath.smooth(10, 24, x) * LivingMath.smooth(280, 240, x)
        return (1 - 0.85 * title) * (1 - 0.5 * words)
    }
}
