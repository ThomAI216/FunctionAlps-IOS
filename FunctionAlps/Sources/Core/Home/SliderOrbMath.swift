import Foundation

/// The check-in slider's orb, as dots on a unit ball. It weaves like the brand's orb while it waits or moves; let go, the same dots
/// settle into an even ball and a band of light runs down it (the fourth state of the website's orb).
enum SliderOrbMath {
    struct Point: Equatable, Sendable {
        var x: Double, y: Double, z: Double
        var length: Double { (x * x + y * y + z * z).squareRoot() }
    }

    /// A dot's place on the settled ball, and its strand and angle in the wave.
    struct Seat: Equatable, Sendable {
        let rest: Point
        let strand: Double
        let angle: Double
    }

    /// What is drawn: across, up, towards the eye, and the height it holds on the settled ball.
    struct Dot: Equatable, Sendable { let x: Double, y: Double, z: Double, height: Double }

    static let sweep = 2.0
    static let cycle = 3.0
    private static let t0 = 1.54

    static let seats: [Seat] = {
        var free: [(strand: Double, angle: Double)] = []
        for j in 0..<6 { for i in 0..<25 { free.append((Double(j) / 5, Double(i) / 25 * 2 * Double.pi)) } }
        var seats: [Seat] = []
        let rings = 11
        for j in 0..<rings {
            let latitude: Double = -Double.pi / 2 + Double.pi * (Double(j) + 0.5) / Double(rings)
            let count = max(3, Int((21 * cos(latitude)).rounded()))
            for k in 0..<count {
                let turn: Double = (Double(k) + (j % 2 == 0 ? 0 : 0.5)) / Double(count) * 2 * Double.pi
                let rest = Point(x: cos(latitude) * cos(turn), y: sin(latitude), z: cos(latitude) * sin(turn))
                // Each dot travels to the nearest free place of the wave, so the change reads as one movement.
                var best = -1
                var nearest = Double.infinity
                for (i, place) in free.enumerated() {
                    let w = weave(strand: place.strand, angle: place.angle, t: t0)
                    let gap: Double = Point(x: w.x - rest.x, y: w.y - rest.y, z: w.z - rest.z).length
                    if gap < nearest { nearest = gap; best = i }
                }
                guard best >= 0 else { continue }
                let place = free.remove(at: best)
                seats.append(Seat(rest: rest, strand: place.strand, angle: place.angle))
            }
        }
        return seats
    }()

    static func weave(strand f: Double, angle b: Double, t: Double) -> Point {
        let tiltSin: Double = sin(0.55), tiltCos: Double = cos(0.55), s: Double = sin(b)
        let ripple: Double = 0.16 * sin(b * 3 - t * 1.7 + f * 2.2) + 0.07 * sin(b * 5 + t * 1.1)
        let lift: Double = (f - 0.5) * 0.75 + 0.2 + ripple * 1.25
        let raw = Point(x: cos(b), y: tiltCos * s - tiltSin * lift, z: tiltSin * s + tiltCos * lift)
        let n: Double = raw.length
        return Point(x: raw.x / n, y: raw.y / n, z: raw.z / n)
    }

    /// Back to front. `settled` runs from 0, the wave, to 1, the even ball.
    static func dots(time: Double, settled m: Double) -> [Dot] {
        let c: Double = cos(0.3), s: Double = sin(0.3)
        let drawn: [Dot] = seats.map { seat in
            let w = weave(strand: seat.strand, angle: seat.angle, t: t0 + time)
            let x: Double = w.x + (seat.rest.x - w.x) * m
            let y: Double = w.y + (seat.rest.y - w.y) * m
            let z: Double = w.z + (seat.rest.z - w.z) * m
            return Dot(x: x, y: y * c - z * s, z: y * s + z * c, height: seat.rest.y)
        }
        return drawn.sorted { $0.z < $1.z }
    }

    /// How lit a dot is `age` seconds after the ball settled: the light goes from the top to the bottom, rests, and comes again.
    static func light(height: Double, age: Double) -> Double {
        let phase: Double = max(0, age).truncatingRemainder(dividingBy: cycle)
        guard phase <= sweep else { return 0 }
        let band: Double = 1.35 - 2.7 * phase / sweep
        let away: Double = (height - band) / 0.24
        return exp(-away * away)
    }
}
