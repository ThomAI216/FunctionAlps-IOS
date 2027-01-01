import Foundation

/// The woven Orbi (owner, 2027-01-01): fourteen threads, one for each day of the trial. Each is a great circle of the same ball, and at every
/// crossing one passes over and the other under, in turn, so that the ball holds like a real weave. Pure: the same second, the same picture.
enum OrbiWeaveMath {
    typealias Point = SIMD3<Double>

    static let count = 14
    static let steps = 208
    /// The axis of each thread, in the order of the days. Searched once so that no three threads ever meet in a point.
    static let axes: [Point] = [
        SIMD3(-0.97143, -0.23726, 0.00548),
        SIMD3(0.03556, -0.2507, 0.96741),
        SIMD3(-0.28043, 0.94754, 0.15339),
        SIMD3(-0.60845, -0.50786, 0.60981),
        SIMD3(-0.31771, 0.76438, -0.56105),
        SIMD3(-0.79383, 0.14466, 0.59068),
        SIMD3(-0.12088, -0.40564, -0.90601),
        SIMD3(-0.59624, -0.80177, 0.04068),
        SIMD3(-0.76031, 0.625, -0.17692),
        SIMD3(-0.52451, 0.66985, 0.52553),
        SIMD3(0.78576, 0.52461, 0.32766),
        SIMD3(0.44327, -0.26181, 0.8573),
        SIMD3(0.08138, -0.93296, 0.35065),
        SIMD3(-0.9243, -0.21712, 0.31388),
    ]

    struct Crossing: Equatable, Sendable {
        let angle: Double
        let over: Bool
    }

    struct Thread: Sendable {
        let axis: Point
        /// Once round, the first point again at the end. It begins at the ball's left edge and comes round the front first.
        let points: [Point]
        /// How high it lies at each point: 1 over, -1 under.
        let lift: [Double]
        let crossings: [Crossing]
    }

    static let threads: [Thread] = axes.indices.map(makeThread)
    /// The dots of the days not woven yet; each belongs to the thread of its index, modulo fourteen.
    static let loose: [(place: Point, phase: Double, wait: Double)] = makeLoose(count * 34)

    // MARK: Made once

    static func cross(_ a: Point, _ b: Point) -> Point { Point(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x) }
    static func dot(_ a: Point, _ b: Point) -> Double { a.x * b.x + a.y * b.y + a.z * b.z }
    static func unit(_ a: Point) -> Point { a / dot(a, a).squareRoot() }

    private static func makeThread(_ i: Int) -> Thread {
        let axis = unit(axes[i])
        var u = unit(cross(axis, abs(axis.z) < 0.98 ? Point(0, 0, 1) : Point(1, 0, 0)))
        if u.x > 0 { u = -u }
        var v = cross(axis, u)
        if v.z < 0 { v = -v }
        var crossings: [Crossing] = []
        for j in axes.indices where j != i {
            let meeting = unit(cross(axis, axes[j]))
            for p in [meeting, -meeting] {
                // Over or under follows from how many of the other circles have this point on their side: along a thread it changes at
                // every crossing, and the two threads of a crossing always answer the opposite.
                var side = 0
                for k in axes.indices where k != i && k != j { if dot(axes[k], p) > 0 { side += 1 } }
                if dot(cross(axis, p), axes[j]) > 0 { side += 1 }
                let angle: Double = atan2(dot(p, v), dot(p, u))
                crossings.append(Crossing(angle: angle < 0 ? angle + 2 * .pi : angle, over: side % 2 == 1))
            }
        }
        crossings.sort { $0.angle < $1.angle }
        let points: [Point] = (0...steps).map { k in
            let a: Double = Double(k) / Double(steps) * 2 * .pi
            return u * cos(a) + v * sin(a)
        }
        let lift: [Double] = (0...steps).map { height(at: Double($0 % steps) / Double(steps) * 2 * .pi, crossings) }
        return Thread(axis: axis, points: points, lift: lift, crossings: crossings)
    }

    private static func height(at angle: Double, _ crossings: [Crossing]) -> Double {
        let after = crossings.firstIndex { $0.angle > angle }
        let next = crossings[after ?? 0]
        let last = crossings[((after ?? crossings.count) + crossings.count - 1) % crossings.count]
        var end = next.angle, a = angle
        if end <= last.angle { end += 2 * .pi }
        if a < last.angle { a += 2 * .pi }
        let t: Double = (a - last.angle) / max(end - last.angle, 1e-9)
        let from: Double = last.over ? 1 : -1, to: Double = next.over ? 1 : -1
        return from + (to - from) * (0.5 - 0.5 * cos(.pi * t))
    }

    private static func makeLoose(_ n: Int) -> [(place: Point, phase: Double, wait: Double)] {
        (0..<n).map { i in
            let z: Double = 1 - 2 * (Double(i) + 0.5) / Double(n)
            let a: Double = Double(i) * 2.399963
            let far: Double = 0.5 + 0.5 * frac(Double(i) * 0.7548777)
            let ring: Double = (1 - z * z).squareRoot()
            return (Point(ring * cos(a), ring * sin(a), z) * far, frac(Double(i) * 0.5698403) * 2 * .pi, frac(Double(i) * 0.3819660))
        }
    }

    private static func frac(_ x: Double) -> Double { x - x.rounded(.down) }

    // MARK: One moment

    /// A short piece of a thread as it is seen, in units of the ball's radius.
    struct Piece: Sendable {
        let thread: Int
        let points: [SIMD2<Double>]
        /// Depth, with what lies over in front: pieces are drawn from the lowest up.
        let z: Double
        /// Toward the thread's own edge, on the picture.
        let side: SIMD2<Double>
        /// How wide the thread is seen here, 0 on its edge … 1 flat.
        let seen: Double
        /// The end of a thread still being woven.
        let tip: Bool
    }

    /// The ball sways a little; it does not spin, so that the first thread stays in front.
    struct Turn: Sendable {
        let cy: Double, sy: Double
        static let ct = cos(0.42), st = sin(0.42)

        init(at t: Double) {
            let yaw: Double = 0.55 * sin(t * 0.23)
            cy = cos(yaw)
            sy = sin(yaw)
        }

        func callAsFunction(_ p: Point) -> Point {
            let x: Double = p.x * cy + p.z * sy
            let z: Double = -p.x * sy + p.z * cy
            return Point(x, p.y * Self.ct - z * Self.st, p.y * Self.st + z * Self.ct)
        }
    }

    /// How far thread i has gone round when woven threads are done: 5.4 is five days whole and a part of the sixth.
    static func share(_ i: Int, of woven: Double) -> Double { min(1, max(0, woven - Double(i))) }

    static func pieces(at t: Double, share: (Int) -> Double, step: Int = 4) -> [Piece] {
        let turn = Turn(at: t)
        var out: [Piece] = []
        for (i, thread) in threads.enumerated() {
            let part = share(i)
            guard part > 0 else { continue }
            let end = Int((part * Double(steps)).rounded(.up))
            let axis = turn(thread.axis)
            let side = SIMD2(axis.x, -axis.y)
            var k = 0
            while k < end {
                let to = min(k + step, end)
                let seen3: [Point] = (k...to).map { turn(thread.points[$0]) * (1 + 0.012 * thread.lift[$0]) }
                let mid = (k + to) / 2
                let flat = seen3.map { SIMD2($0.x, -$0.y) }
                let run = flat[flat.count - 1] - flat[0]
                let length: Double = max((run.x * run.x + run.y * run.y).squareRoot(), 1e-9)
                out.append(Piece(thread: i, points: flat, z: seen3[mid - k].z + 0.16 * thread.lift[mid], side: side,
                                 seen: min(1, abs(side.x * run.y - side.y * run.x) / length), tip: to == end && part < 1))
                k = to
            }
        }
        return out.sorted { $0.z < $1.z }
    }
}
