import Foundation

/// One point's own character: how far out it sits, where its drift starts and how fast it goes.
struct FineOrbSeed: Sendable, Equatable {
    let rr: Double
    let phase: SIMD3<Double>
    let speed: SIMD3<Double>
    let node: Bool
}

/// A quarter turn of one slice: `axis` 0 turns a horizontal slice around y, 1 a vertical slice around x.
struct FineOrbTurn: Sendable, Equatable {
    let axis: Int
    let centre: Double
    let direction: Double

    func contains(_ p: SIMD3<Double>) -> Bool {
        abs((axis == 1 ? p.x : p.y) - centre) < 0.25
    }

    func rotate(_ p: SIMD3<Double>, by angle: Double) -> SIMD3<Double> {
        let cs: Double = cos(angle)
        let sn: Double = sin(angle)
        if axis == 1 {
            return SIMD3<Double>(p.x, p.y * cs - p.z * sn, p.y * sn + p.z * cs)
        }
        return SIMD3<Double>(p.x * cs - p.z * sn, p.y, p.x * sn + p.z * cs)
    }
}

/// The website's orb model (`public/network/assets/orb.js`): a sphere of latitude rings, the same random seeds, the
/// eleven anchor points that always carry a thread, and the cube's moves.
enum FineOrbMath {
    static let rings = 26
    static let perRing = 64
    /// Seconds for one move of the cube; the turn itself takes the first 70%.
    static let movePeriod: Double = 1.45

    static let lattice: [SIMD3<Double>] = makeLattice()
    static let seeds: [FineOrbSeed] = makeSeeds(count: lattice.count)
    static let anchors: Set<Int> = makeAnchors(lattice)

    static func makeLattice(rings: Int = FineOrbMath.rings, perRing: Int = FineOrbMath.perRing) -> [SIMD3<Double>] {
        var points: [SIMD3<Double>] = []
        for j in 0..<rings {
            let row: Double = (Double(j) + 0.5) / Double(rings)
            let lat: Double = -Double.pi / 2 + Double.pi * row
            let count = max(1, Int((Double(perRing) * cos(lat)).rounded()))
            let offset: Double = Double(j % 2) * 0.5
            for k in 0..<count {
                let lon: Double = (Double(k) + offset) / Double(count) * Double.pi * 2
                points.append(SIMD3<Double>(cos(lat) * cos(lon), sin(lat), cos(lat) * sin(lon)))
            }
        }
        return points
    }

    static func makeSeeds(count: Int) -> [FineOrbSeed] {
        var seed = 11
        func random() -> Double {
            seed = (seed * 16807) % 2147483647
            return Double(seed) / 2147483647
        }
        // The website draws three numbers for each of its eleven tools before the first point.
        for _ in 0..<33 { _ = random() }
        var result: [FineOrbSeed] = []
        result.reserveCapacity(count)
        for _ in 0..<count {
            let rr: Double = 0.5 + random() * 0.55
            let p0: Double = random() * 6.28
            let p1: Double = random() * 6.28
            let p2: Double = random() * 6.28
            let s0: Double = 0.6 + random() * 0.8
            let s1: Double = 0.6 + random() * 0.8
            let s2: Double = 0.6 + random() * 0.8
            _ = random() // the website's stagger between states, unused here
            let node = random() < 0.17
            result.append(FineOrbSeed(rr: rr, phase: SIMD3<Double>(p0, p1, p2), speed: SIMD3<Double>(s0, s1, s2), node: node))
        }
        return result
    }

    /// For each tool of the website's orb (its tier and bearing), the front point nearest to it.
    static func makeAnchors(_ points: [SIMD3<Double>]) -> Set<Int> {
        let tools: [(tier: Int, bearing: Double)] = [
            (2, 54), (2, 18), (2, -18), (2, -54), (1, 75), (1, 35), (1, -55), (0, 54), (0, 18), (0, -18), (0, -54),
        ]
        let latitudes: [Double] = [-0.66, 0, 0.66]
        let directions: [SIMD3<Double>] = tools.map { tool in
            let lat: Double = latitudes[tool.tier]
            let lon: Double = Double.pi / 2 + tool.bearing * Double.pi / 180
            return SIMD3<Double>(cos(lat) * cos(lon), sin(lat), cos(lat) * sin(lon))
        }
        var best = [Double](repeating: -2, count: tools.count)
        var chosen = [Int](repeating: -1, count: tools.count)
        for (i, p) in points.enumerated() where p.z > -0.15 {
            let tier = p.y > 0.27 ? 2 : (p.y < -0.27 ? 0 : 1)
            var nearest = -1
            var reach: Double = -2
            for (c, tool) in tools.enumerated() where tool.tier == tier {
                let d: Double = dot(p, directions[c])
                if d > reach {
                    reach = d
                    nearest = c
                }
            }
            if nearest >= 0, reach > best[nearest] {
                best[nearest] = reach
                chosen[nearest] = i
            }
        }
        return Set(chosen.filter { $0 >= 0 })
    }

    static func dot(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Double {
        a.x * b.x + a.y * b.y + a.z * b.z
    }

    // MARK: The cube

    /// Moves alternate horizontal and vertical, each axis going through its three layers. They repeat every twelve.
    static func turn(_ move: Int) -> FineOrbTurn {
        let k = move / 2
        let centres: [Double] = [0, 0.5, -0.5, 0, -0.5, 0.5]
        return FineOrbTurn(axis: move % 2, centre: centres[k % 6], direction: k % 2 == 1 ? 1 : -1)
    }

    /// Every move lands back on the lattice: each dot of the turning slice is paired with the free ring position of
    /// that slice nearest to where the quarter turn takes it. Keyed by point index.
    static func plan(_ turn: FineOrbTurn, on points: [SIMD3<Double>]) -> [Int: SIMD3<Double>] {
        let slice: [Int] = points.indices.filter { turn.contains(points[$0]) }
        let targets: [SIMD3<Double>] = slice.map { points[$0] }
        var used = [Bool](repeating: false, count: targets.count)
        var result: [Int: SIMD3<Double>] = [:]
        for i in slice {
            let landed = turn.rotate(points[i], by: turn.direction * Double.pi / 2)
            var best = -1
            var bestDistance: Double = 1e9
            for (j, target) in targets.enumerated() where !used[j] {
                let gap = target - landed
                let d: Double = dot(gap, gap)
                if d < bestDistance {
                    bestDistance = d
                    best = j
                }
            }
            if best >= 0 {
                used[best] = true
                result[i] = targets[best]
            }
        }
        return result
    }

    /// The dots are all alike and each move ends on the lattice, so the twelve moves are worked out once.
    static let plans: [[Int: SIMD3<Double>]] = (0..<12).map { plan(turn($0), on: lattice) }
}
