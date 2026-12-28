import Foundation

/// Where every point of the globe stands in each mode, at any second of the clock. Pure: the same second gives the same picture.
/// Lengths are the orb's box units (`FAOrbMath.box`), so the wave is the very globe `FAOrbMark` draws.
enum OrbiGlobeMath {
    typealias Dot = FAOrbMath.Dot
    typealias Point = SIMD3<Double>
    typealias Points = OrbiGlobePoints

    /// The share of a move the quarter turn takes; the rest of it, the cube stands still.
    static let turning: Double = 0.7
    /// How far two points may be on the picture and still hold a thread.
    static let threadReach: Double = 140
    /// How long the points take to find each other once they connect.
    static let gathering: Double = 2.4

    // MARK: The modes

    /// `age`: seconds since this mode began. `moves`: quarter turns since the cube stood. `level`: the voice, 0…1.
    static func frame(_ mode: OrbiGlobeMode, at t: Double, age: Double, moves: Double, level: Double, points: Points = .full) -> OrbiGlobeFrame {
        switch mode {
        case .scattered: scattered(t, points)
        case .connecting: connecting(t, age: age, level: FineMath.clamp(level), points)
        case .solving: solving(t, moves: max(0, moves), points)
        case .wave: wave(t, points)
        }
    }

    /// The picture of a mode that stands still, for Reduce Motion.
    static func still(_ mode: OrbiGlobeMode, points: Points = .full) -> OrbiGlobeFrame {
        frame(mode, at: 0, age: 60, moves: 1.3, level: 0, points: points)
    }

    private static func wave(_ t: Double, _ points: Points) -> OrbiGlobeFrame {
        let ribbon: [Dot] = FAOrbMath.ribbon(t: FAOrbMath.moment(t), detail: points.detail)
        let camera = Camera(yaw: 0, weight: points.weight)
        let dots: [Dot] = points.lattice.indices.map { i in
            if let own = points.ribbonOf[i] { return ribbon[own] }
            // The wave has no dot for it: it goes out where it is.
            return camera.dot(points.lattice[i], reach: 265, size: 0.6, alpha: 0)
        }
        return OrbiGlobeFrame(dots: dots, threads: 0)
    }

    private static func scattered(_ t: Double, _ points: Points) -> OrbiGlobeFrame {
        let camera = Camera(yaw: 0.28 * sin(t * 0.1), weight: points.weight)
        let dots: [Dot] = points.lattice.indices.map { i in
            let grouped = points.clusterOf[i] != nil
            return camera.dot(drift(i, t, points), reach: 236, size: grouped ? 1.15 : 0.95, alpha: grouped ? 1.2 : 0.5)
        }
        return OrbiGlobeFrame(dots: dots, threads: 0)
    }

    private static func connecting(_ t: Double, age: Double, level: Double, _ points: Points) -> OrbiGlobeFrame {
        let yaw: Double = 0.3 * sin(t * 0.22)
        let camera = Camera(yaw: yaw, weight: points.weight)
        // A little scattered at first, then together.
        let loose: Double = 0.5 * (1 - FineMath.smooth(FineMath.clamp((age - 0.2) / (gathering - 0.2))))
        let dots: [Dot] = points.lattice.indices.map { i in
            let home = points.lattice[i]
            let seed = points.seeds[i]
            var p: Point = together(home, seed, t, level: level)
            if loose > 0 {
                let away: Point = drift(i, t, points) - p
                p += away * loose
            }
            // The voice carries the points a little further out, each at its own rhythm.
            let beat: Double = 0.09 + 0.07 * sin(t * 3 * seed.speed.x + seed.phase.y)
            p *= 1 + level * beat
            let facing: Double = -home.x * camera.sinYaw + home.z * camera.cosYaw
            let front: Double = FineMath.smooth(FineMath.clamp((facing + 0.25) / 0.2))
            let node: Double = seed.node ? 1.3 : 1
            let size: Double = (0.85 + 0.15 * front) * node * (1 + 0.25 * level)
            let alpha: Double = 0.45 + 0.55 * front + 0.3 * level
            return camera.dot(p, reach: 240, size: size, alpha: alpha)
        }
        let joined: Double = FineMath.smooth(FineMath.clamp((age - 0.5) / 1.4))
        return OrbiGlobeFrame(dots: dots, threads: joined * (0.95 + 0.6 * level))
    }

    private static func solving(_ t: Double, moves: Double, _ points: Points) -> OrbiGlobeFrame {
        let camera = Camera(yaw: 0.04 * sin(t * 0.13), weight: points.weight)
        let move = Int(moves.rounded(.down).truncatingRemainder(dividingBy: 12))
        let turn = FineOrbMath.turn(move)
        let plan: [Int] = points.plans[move]
        let u: Double = FineMath.clamp(FineMath.frac(moves) / turning)
        let angle: Double = turn.direction * Double.pi / 2 * FineMath.smooth(u)
        let settle: Double = FineMath.smooth(FineMath.clamp((u - 0.55) / 0.45))
        let glow: Double = sin(Double.pi * u)
        let dots: [Dot] = points.lattice.indices.map { i in
            let home = points.lattice[i]
            // Before and after the turn every point stands on the lattice. The points are all alike, so the picture stays the same when
            // each takes its own place again.
            guard u > 0, u < 1, plan[i] >= 0 else { return camera.dot(home, reach: 250, size: 1, alpha: 1) }
            let turned: Point = turn.rotate(home, by: angle)
            let target: Point = points.lattice[plan[i]]
            let p: Point = turned + (target - turned) * settle
            // The turning slice shows itself with light and dark stripes that travel with it.
            let alpha: Double = striped(home, axis: turn.axis) ? 1 - 0.6 * glow : 1 + 0.3 * glow
            return camera.dot(p, reach: 250, size: 1 + 0.28 * glow, alpha: alpha)
        }
        return OrbiGlobeFrame(dots: dots, threads: 0)
    }

    // MARK: One point

    private static func sway(_ seed: FineOrbSeed, _ t: Double, _ amount: Double) -> Point {
        let x: Double = sin(t * seed.speed.x + seed.phase.x)
        let y: Double = sin(t * seed.speed.y + seed.phase.y)
        let z: Double = sin(t * seed.speed.z + seed.phase.z)
        return Point(x, y, z) * amount
    }

    /// One loose sphere, every point alive around its place.
    private static func together(_ home: Point, _ seed: FineOrbSeed, _ t: Double, level: Double) -> Point {
        let rr: Double = 0.9 + seed.rr * 0.12
        let base = Point(home.x * rr, home.y * rr * 0.96, home.z * rr)
        return base + sway(seed, t * 0.8, 0.06 * (1 + level))
    }

    /// Scattered: the groups drift each on their own, the points of the back float between them.
    private static func drift(_ i: Int, _ t: Double, _ points: Points) -> Point {
        let home = points.lattice[i]
        let seed = points.seeds[i]
        let clock: Double = t * 1.1
        guard let index = points.clusterOf[i] else {
            let floating: Point = home * seed.rr
            return floating + sway(seed, clock, 0.2)
        }
        let cluster = OrbiGlobeModel.clusters[index]
        let dx: Double = 0.09 * sin(clock * 0.35 + cluster.phase.x)
        let dy: Double = 0.09 * sin(clock * 0.42 + cluster.phase.y)
        let dz: Double = 0.09 * sin(clock * 0.3 + cluster.phase.z)
        var place: Point = cluster.place
        place += Point(dx, dy, dz)
        place += (home - cluster.home) * 0.5
        place += sway(seed, clock, 0.045)
        return place * 0.88
    }

    private static func striped(_ p: Point, axis: Int) -> Bool {
        let around: Double = axis == 1 ? atan2(p.y, p.z) : atan2(p.z, p.x)
        let band: Double = (around + Double.pi) / FineMath.tau * 14
        return Int(band) % 2 == 1
    }

    /// How strong the thread between two points is where they stand now; 0 = none.
    static func thread(_ a: Dot, _ b: Dot, strength: Double) -> Double {
        let d: Double = hypot(a.x - b.x, a.y - b.y)
        guard d < threadReach else { return 0 }
        let presence: Double = min(1, min(a.a, b.a) * 1.4)
        return FineMath.clamp(strength * (1 - d / threadReach) * presence)
    }

    // MARK: On the way

    /// Each point's own part of a passage, 0…1: they leave one after another, and into the wave from the bottom up.
    static func share(_ i: Int, of progress: Double, to mode: OrbiGlobeMode, points: Points = .full) -> Double {
        let wait: Double
        let span: Double
        if mode == .wave {
            wait = 0.25 * (points.lattice[i].y + 1)
            span = 0.5
        } else {
            wait = 0.2 * FineMath.frac(Double(i) * 0.618034)
            span = 0.8
        }
        return ease(FineMath.clamp((progress - wait) / span))
    }

    static func ease(_ u: Double) -> Double {
        if u < 0.5 { return 4 * u * u * u }
        let back: Double = 2 - 2 * u
        return 1 - back * back * back / 2
    }

    static func between(_ a: Dot, _ b: Dot, _ u: Double) -> Dot {
        if u <= 0 { return a }
        if u >= 1 { return b }
        return Dot(
            x: FineMath.lerp(a.x, b.x, u),
            y: FineMath.lerp(a.y, b.y, u),
            z: FineMath.lerp(a.z, b.z, u),
            r: FineMath.lerp(a.r, b.r, u),
            w: FineMath.lerp(a.w, b.w, u),
            a: FineMath.lerp(a.a, b.a, u)
        )
    }

    /// The website's camera: a turn around the upright axis, then the tilt the wave has too.
    private struct Camera {
        let cosYaw: Double
        let sinYaw: Double
        static let cosTilt: Double = cos(0.3)
        static let sinTilt: Double = sin(0.3)

        let weight: Double

        init(yaw: Double, weight: Double) {
            self.weight = weight
            cosYaw = cos(yaw)
            sinYaw = sin(yaw)
        }

        func dot(_ p: Point, reach: Double, size: Double, alpha: Double) -> Dot {
            let x: Double = p.x * cosYaw + p.z * sinYaw
            let z1: Double = -p.x * sinYaw + p.z * cosYaw
            let up: Double = p.y * Self.cosTilt - z1 * Self.sinTilt
            let z: Double = p.y * Self.sinTilt + z1 * Self.cosTilt
            let depth: Double = FineMath.clamp((z + 1) / 2)
            let r: Double = weight * size * (2.2 + 3.6 * depth)
            let w: Double = FineMath.clamp(0.48 - 0.42 * depth)
            let a: Double = FineMath.clamp(alpha * (0.3 + 0.7 * depth))
            return Dot(x: x * reach, y: -up * reach, z: z, r: r, w: w, a: a)
        }
    }
}
