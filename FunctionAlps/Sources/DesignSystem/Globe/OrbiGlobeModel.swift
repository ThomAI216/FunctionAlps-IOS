import Foundation

/// The states of the website's orb, in Orbi: drifting apart, joined by threads, solving like a cube, flowing as the wave.
enum OrbiGlobeMode: String, CaseIterable, Sendable {
    case scattered, connecting, solving, wave
}

/// The globe at one moment: every point, always in the same order, and how strong the threads between them are.
struct OrbiGlobeFrame: Equatable, Sendable {
    var dots: [FAOrbMath.Dot]
    var threads: Double
}

/// A group of points that drifts together while the globe is scattered.
struct OrbiGlobeCluster: Equatable, Sendable {
    /// Where the group sits on the globe.
    let home: SIMD3<Double>
    /// Where it drifts when scattered.
    let place: SIMD3<Double>
    let phase: SIMD3<Double>
}

/// Two points that can hold a thread.
struct OrbiGlobeThread: Equatable, Sendable {
    let from: Int
    let to: Int
}

/// The points of Orbi's globe and what is known of them before anything moves: the website's hero orb (`public/landing/index.html`,
/// `makeOrb`), with fewer points for a phone. Everything is worked out once, on first use.
enum OrbiGlobeModel {
    typealias Point = SIMD3<Double>

    static let lattice: [Point] = FineOrbMath.makeLattice(rings: 22, perRing: 46)
    static let seeds: [FineOrbSeed] = FineOrbMath.makeSeeds(count: lattice.count)
    static let clusters: [OrbiGlobeCluster] = makeClusters()
    /// The group of each point, nil at the back.
    static let clusterOf: [Int?] = lattice.map(nearestCluster)
    static let threads: [OrbiGlobeThread] = makeThreads()
    /// The dot of the wave each point becomes; nil = it goes out, the wave has fewer.
    static let ribbonOf: [Int?] = makeRibbon()
    /// The cube's twelve moves: where each point of the turning slice lands, as a point of the lattice; -1 = it stays.
    static let plans: [[Int]] = (0..<12).map { makePlan(FineOrbMath.turn($0)) }

    /// Works everything out beside the main thread, before the first turn asks for it.
    static func warm() {
        Task.detached(priority: .utility) {
            _ = plans.count + threads.count + ribbonOf.count + clusterOf.count
        }
    }

    static func gap(_ a: Point, _ b: Point) -> Double {
        let d = a - b
        return FineOrbMath.dot(d, d)
    }

    // MARK: Scattered

    private static func makeClusters() -> [OrbiGlobeCluster] {
        // Latitude, bearing, and the place while scattered: the website's eleven.
        let rows: [[Double]] = [
            [0.66, 54, 0.68, -0.53, 0.3], [0.66, 18, -1.03, -0.41, 0.1], [0.66, -18, 0.59, 0.61, -0.1], [0.66, -54, -0.36, 0.75, 0.3],
            [0, 75, -0.92, 0.56, 0.2], [0, 35, 0.39, -0.95, 0], [0, -55, 1.06, 0.26, 0.2],
            [-0.66, 54, -0.91, 0, -0.2], [-0.66, 18, 0.17, 1.01, 0.4], [-0.66, -18, 1.11, -0.18, 0.1], [-0.66, -54, -0.19, -0.84, 0.2],
        ]
        return rows.enumerated().map { index, row in
            let lat: Double = row[0]
            let lon: Double = Double.pi / 2 + row[1] * Double.pi / 180
            let home = Point(cos(lat) * cos(lon), sin(lat), cos(lat) * sin(lon))
            let c = Double(index)
            return OrbiGlobeCluster(home: home, place: Point(row[2], row[3], row[4]), phase: Point(c * 1.7, c * 2.3 + 1, c * 2.9 + 2))
        }
    }

    private static func nearestCluster(_ p: Point) -> Int? {
        guard p.z > -0.15 else { return nil }
        let band: Double = p.y > 0.27 ? 1 : (p.y < -0.27 ? -1 : 0)
        var best: Int?
        var reach: Double = -2
        for (i, cluster) in clusters.enumerated() {
            let own: Double = cluster.home.y > 0.1 ? 1 : (cluster.home.y < -0.1 ? -1 : 0)
            guard own == band else { continue }
            let d: Double = FineOrbMath.dot(p, cluster.home)
            if d > reach { reach = d; best = i }
        }
        return best
    }

    // MARK: Connecting

    /// Each point that carries threads, with the four nearest of those after it.
    private static func makeThreads() -> [OrbiGlobeThread] {
        let nodes: [Int] = seeds.indices.filter { seeds[$0].node }
        var result: [OrbiGlobeThread] = []
        for (n, i) in nodes.enumerated() {
            var near: [(index: Int, away: Double)] = []
            for j in nodes.dropFirst(n + 1) {
                let away: Double = gap(lattice[i], lattice[j])
                if away < 0.64 { near.append((index: j, away: away)) }
            }
            near.sort { $0.away < $1.away }
            for other in near.prefix(4) { result.append(OrbiGlobeThread(from: i, to: other.index)) }
        }
        return result
    }

    // MARK: Solving

    /// `FineOrbMath.plan` pairs each point with a free place greedily, which leaves the last few to cross the whole globe; those
    /// exchange places until every point lands beside where the quarter turn takes it.
    static func makePlan(_ turn: FineOrbTurn) -> [Int] {
        let slice: [Int] = lattice.indices.filter { turn.contains(lattice[$0]) }
        let turned: [Point] = slice.map { turn.rotate(lattice[$0], by: turn.direction * Double.pi / 2) }
        var landing: [Int] = greedy(turned, onto: slice)
        var rounds = 0
        while rounds < 12, exchange(&landing, turned) { rounds += 1 }
        var plan = [Int](repeating: -1, count: lattice.count)
        for (k, i) in slice.enumerated() { plan[i] = landing[k] }
        return plan
    }

    private static func greedy(_ turned: [Point], onto slice: [Int]) -> [Int] {
        var free = [Bool](repeating: true, count: slice.count)
        var landing: [Int] = []
        landing.reserveCapacity(slice.count)
        for p in turned {
            var best = -1
            var bestGap = Double.infinity
            for (k, i) in slice.enumerated() where free[k] {
                let d: Double = gap(lattice[i], p)
                if d < bestGap { bestGap = d; best = k }
            }
            free[best] = false
            landing.append(slice[best])
        }
        return landing
    }

    /// One round; false when nobody gained by it.
    private static func exchange(_ landing: inout [Int], _ turned: [Point]) -> Bool {
        var gained = false
        for a in turned.indices where gap(turned[a], lattice[landing[a]]) > 0.02 {
            for b in turned.indices where b != a {
                let now: Double = gap(turned[a], lattice[landing[a]]) + gap(turned[b], lattice[landing[b]])
                let swapped: Double = gap(turned[a], lattice[landing[b]]) + gap(turned[b], lattice[landing[a]])
                if swapped < now - 1e-9 {
                    landing.swapAt(a, b)
                    gained = true
                }
            }
        }
        return gained
    }

    // MARK: Wave

    private static func makeRibbon() -> [Int?] {
        let (laneCount, segments, _) = FAOrbMath.lanes(.medium)
        var result = [Int?](repeating: nil, count: lattice.count)
        for lane in 0..<laneCount {
            for segment in 0..<segments {
                let p = FAOrbMath.point(lane: lane, of: laneCount, segment: segment, of: segments, t: 0, flowing: 0)
                var best: Int?
                var bestGap = Double.infinity
                for i in lattice.indices where result[i] == nil {
                    let d: Double = gap(lattice[i], p)
                    if d < bestGap { bestGap = d; best = i }
                }
                if let best { result[best] = lane * segments + segment }
            }
        }
        return result
    }
}
