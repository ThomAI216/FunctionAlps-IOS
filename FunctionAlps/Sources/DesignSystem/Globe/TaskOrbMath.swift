import Foundation

/// The mark of something to do (owner, 2026-12-28, approved moving mockup): loose dots until it is done, the weave once it is. The share of
/// dots already woven says how much of it is done; the nearer its hour, the livelier and brighter the loose ones; done is calm. Pure.
enum TaskOrbMath {
    struct Dot: Equatable, Sendable {
        /// From the middle, in shares of the orb's radius.
        var x: Double
        var y: Double
        /// In points on an orb 48 points wide.
        var radius: Double
        var alpha: Double
        /// 0: the loose colour, 1: the woven one.
        var woven: Double
    }

    struct Seed: Sendable {
        let x: Double
        let y: Double
        let group: Double
        let phase: Double
        let pace: Double
        let near: Double
    }

    static let detail: FAOrbMath.Detail = .small
    static let seeds: [Seed] = makeSeeds()

    /// The website's scattered orb, small.
    private static let groups: [SIMD2<Double>] = [
        [0.68, -0.53], [-1.03, -0.41], [0.59, 0.61], [-0.36, 0.75], [-0.92, 0.56], [0.39, -0.95], [1.06, 0.26], [-0.91, 0], [0.17, 1.01], [1.11, -0.18], [-0.19, -0.84],
    ]

    private static func makeSeeds() -> [Seed] {
        var state = 23
        func next() -> Double {
            state = (state * 16807) % 2147483647
            return Double(state) / 2147483647
        }
        let (lanes, segments, _) = FAOrbMath.lanes(detail)
        return (0..<(lanes * segments)).map { i in
            let g = i % groups.count
            let turn: Double = next() * FineMath.tau
            let spread: Double = (-2 * log(next() + 1e-6)).squareRoot() * 0.17
            let alone = next() < 0.3, far: Double = next() * 1.1
            let away = SIMD2<Double>(cos(turn), sin(turn))
            let place: SIMD2<Double> = alone ? away * far : groups[g] * 0.92 + away * spread
            return Seed(x: place.x, y: place.y, group: Double(g) * 1.7, phase: next() * FineMath.tau, pace: 0.6 + next() * 0.8, near: next())
        }
    }

    /// `share` 0…1: how much is done. `rush` 0…1: how near its hour is. `clock`: seconds, the same for every orb on screen. `hole`: the part
    /// of the radius the loose dots leave free, for a sign in the middle.
    static func dots(clock: Double, share: Double, rush: Double, seed: Double, hole: Double = 0) -> [Dot] {
        let share = FineMath.clamp(share), rush = FineMath.clamp(rush)
        let ribbon = FAOrbMath.ribbon(t: FAOrbMath.moment(clock) + seed, detail: detail)
        let whole: Double = FineMath.smooth(FineMath.clamp((share - 0.97) / 0.03))
        // Slow enough to be calm, and faster as its hour comes. The clock itself never jumps when `rush` changes: only the sway grows.
        let wake: Double = clock * 0.9 + seed * 7, spread: Double = FineMath.lerp(0.92, 1.14, rush), sway: Double = FineMath.lerp(0.05, 0.13, rush)
        return zip(seeds, ribbon).enumerated().map { i, pair in
            let (loose, woven) = pair
            let order: Double = Double(i) / Double(seeds.count)
            let k: Double = ease(FineMath.clamp((share * 1.06 - order) / 0.06))
            var sx: Double = loose.x * spread + sway * (sin(wake * 0.6 + loose.group) + 0.6 * sin(wake * loose.pace + loose.phase))
            var sy: Double = loose.y * spread + sway * (cos(wake * 0.5 + loose.group) + 0.6 * cos(wake * loose.pace * 1.1 + loose.phase))
            // Room for the sign in the middle, and nobody strays into the words beside it.
            let far: Double = max(0.001, hypot(sx, sy))
            var place: Double = hole > 0 ? max(far, hole + far * 0.3) : far
            if place > 1.1 { place = 1.1 + (place - 1.1) * 0.25 }
            sx *= place / far
            sy *= place / far
            let depth: Double = FineMath.clamp((woven.z + 1) / 2)
            let vx: Double = FineMath.lerp(sx, woven.x / FAOrbMath.radius, k), vy: Double = FineMath.lerp(sy, woven.y / FAOrbMath.radius, k)
            let turn: Double = sin(Double.pi * k) * 0.9
            let bright: Double = FineMath.lerp(0.62, 1, rush) * (0.45 + 0.55 * loose.near)
            let calm: Double = (0.3 + 0.7 * depth) * FineMath.lerp(1, 0.86, whole)
            return Dot(x: vx * cos(turn) - vy * sin(turn), y: vx * sin(turn) + vy * cos(turn),
                       radius: FineMath.lerp((0.8 + 0.75 * loose.near) * FineMath.lerp(0.92, 1.2, rush), 0.55 + 0.85 * depth, k),
                       alpha: FineMath.lerp(bright, calm, k), woven: k)
        }
    }

    /// Slow, quick, slow.
    private static func ease(_ u: Double) -> Double {
        if u < 0.5 { return 4 * u * u * u }
        let back: Double = 2 - 2 * u
        return 1 - back * back * back / 2
    }

    /// How near the hour of something is: nothing until four hours before, everything at its time and after. What knows only its part of the
    /// day comes up more quietly, towards the end of that part.
    static func rush(clock: Int?, partEnds: Int, minute: Int) -> Double {
        let due = clock ?? partEnds
        let near: Double = FineMath.smooth(FineMath.clamp(Double(minute - due + 240) / 240))
        return near * (clock == nil ? 0.7 : 1)
    }
}
