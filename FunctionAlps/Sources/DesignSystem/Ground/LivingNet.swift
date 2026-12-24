import Foundation

/// The Library's drawing: the points of a sheet, each tied to its three nearest, seen in perspective. The sheet itself never changes;
/// a slow wave runs through it. Pure: `LivingBrush` paints what it gives.
struct LivingNet: Sendable, Equatable {
    struct Point: Sendable, Equatable {
        /// Across, about -1 to 1, and into the depth, 0 far to 1 near.
        let x: Double
        let z: Double
        let chance: Double
    }

    struct Link: Sendable, Hashable {
        let a: Int
        let b: Int
    }

    /// A point of the sheet at one moment, on a page 390 wide.
    struct Place: Sendable {
        let x: Double
        let y: Double
        /// How near: its size on the page.
        let near: Double
        let wave: Double
        let strength: Double
    }

    static let columns = 21, rows = 20
    static let height: Double = 580

    let points: [Point]
    let links: [Link]

    /// Worked out once for the whole app.
    static let sheet = LivingNet()

    init() {
        var points: [Point] = []
        for j in 0..<Self.rows {
            for i in 0..<Self.columns {
                let n = j * Self.columns + i
                let across: Double = (Double(i) + Double(j % 2) * 0.5 - 10.25) / 9.4 + (LivingDice.at(n) - 0.5) * 0.07
                let deep: Double = (Double(j) + 0.5) / Double(Self.rows) + (LivingDice.at(n + 900) - 0.5) * 0.05
                points.append(Point(x: across, z: deep, chance: LivingDice.at(n + 300)))
            }
        }
        self.points = points
        links = Self.tied(points)
    }

    /// Each to its three nearest; two that chose each other are tied once.
    private static func tied(_ points: [Point]) -> [Link] {
        var seen: Set<Link> = []
        var out: [Link] = []
        for (i, a) in points.enumerated() {
            var near: [(index: Int, far: Double)] = []
            for (j, b) in points.enumerated() where j != i {
                let dx: Double = a.x - b.x, dz: Double = (a.z - b.z) * 1.75
                let far: Double = dx * dx + dz * dz
                if near.count == 3, far >= near[2].far { continue }
                let at = near.firstIndex { far < $0.far } ?? near.count
                near.insert((j, far), at: at)
                if near.count > 3 { near.removeLast() }
            }
            for other in near {
                let link = Link(a: min(i, other.index), b: max(i, other.index))
                if seen.insert(link).inserted { out.append(link) }
            }
        }
        return out
    }

    /// Every point at `time`. `titled`: quieter behind the page's title.
    func places(at time: Double, strength: Double, seed: Double, titled: Bool) -> [Place] {
        let top: Double = 16, high: Double = 440
        return points.map { p in
            let near: Double = 0.52 + 1.02 * p.z * p.z + 0.25 * p.z
            let first: Double = 0.5 * sin(p.x * 2.6 + time * 0.42 + seed)
            let second: Double = 0.34 * sin(p.z * 7.2 - time * 0.55 + p.x * 1.4 + seed)
            let third: Double = 0.16 * sin((p.x + p.z) * 6 + time * 0.8)
            let wave: Double = first + second + third
            let x: Double = LivingPlan.width / 2 + p.x * LivingPlan.width * 0.82 * near + 7 * sin(time * 0.23 + p.chance * 6)
            let y: Double = top + high * (0.04 + 0.96 * pow(p.z, 1.45)) - wave * high * 0.17 * near
            let ends: Double = LivingMath.smooth(0, 0.22, p.z) * (1 - LivingMath.smooth(0.74, 1, p.z))
            let quiet: Double = titled ? 1 - 0.8 * LivingMath.box(x, y, x0: 130, y0: 232, rx: 150, ry: 46) : 1
            return Place(x: x, y: y, near: near, wave: wave, strength: ends * strength * quiet)
        }
    }
}

/// The tide of Trends: a sea of points in perspective, brighter where it is high.
enum LivingSea {
    /// A tide that comes back; the one under the score is drawn at its own height (`LivingTide`).
    static let height: Double = 420
    /// What the score's tide takes at its usual size: beyond it, it has faded out.
    static let scoreHeight: Double = 270
    /// How many points stand across a row as far as the picture's own 1.48 screens reach; a far row, drawn smaller, goes on past them.
    static let across = 44
    /// Every row runs this far past both edges of the screen: a tide has no end at the sides (owner, 2026-12-24).
    static let spill: Double = 40

    /// The columns of a row, as many as it takes to pass both edges. `near`: how large the row is drawn.
    static func columns(near: Double) -> ClosedRange<Int> {
        let step: Double = LivingPlan.width * 0.74 * near * 2 / Double(across - 1)
        let middle: Double = Double(across - 1) / 2
        let reach: Double = (LivingPlan.width / 2 + spill) / step
        return Int((middle - reach).rounded(.up))...Int((middle + reach).rounded(.down))
    }

    struct Dot: Sendable {
        let x: Double
        let y: Double
        let radius: Double
        let strength: Double
        /// The few on a crest have a halo this strong.
        let halo: Double
    }

    /// `returning`: the fainter ones down the page, which reach further before they fade.
    static func dots(at time: Double, seed: Double, returning: Bool, strength: Double) -> [Dot] {
        let t: Double = time + seed, deep: Int = returning ? 26 : 34
        let fades: (Double, Double) = returning ? (0.55, 0.95) : (0.36, 0.62)
        var out: [Dot] = []
        out.reserveCapacity(deep * across * 3 / 2)
        for j in 0..<deep {
            let z: Double = Double(j) / Double(deep - 1)
            let shown: Double = strength * LivingMath.smooth(0, 0.16, z) * (1 - LivingMath.smooth(fades.0, fades.1, z))
            guard shown > 0.01 else { continue }
            let near: Double = 0.5 + 1.35 * z * z
            let base: Double = 46 + 330 * pow(z, 1.25)
            for i in columns(near: near) {
                let u: Double = (Double(i) / Double(across - 1) - 0.5) * 2
                let x: Double = LivingPlan.width / 2 + u * LivingPlan.width * 0.74 * near
                let first: Double = sin(u * 2.9 + t * 0.42) * 0.5
                let second: Double = sin(z * 8.5 - t * 0.62 + u * 1.2) * 0.34
                let third: Double = sin((u - z) * 5.4 + t * 0.3) * 0.2
                let wave: Double = first + second + third
                let light: Double = min(1, max(0, 0.5 + 0.5 * wave))
                out.append(Dot(x: x, y: base - wave * 40 * (0.6 + near), radius: (0.65 + 1.5 * light) * near,
                               strength: shown * (0.16 + 0.84 * light * light), halo: light > 0.86 && z > 0.2 ? shown * 0.1 : 0))
            }
        }
        return out
    }
}
