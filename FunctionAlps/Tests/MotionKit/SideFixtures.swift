import Foundation
@testable import FunctionAlps

/// A synthetic member seen from their left side, built from the angles up: the tests know the true answer.
enum SideFixtures {
    static let fps = 30.0
    static let aspect = 0.75

    /// `kneeBend` and `trunkLean` in degrees. The foot stays put; the shin takes 40 % of the bend.
    static func pose(kneeBend: Double, trunkLean: Double, at time: TimeInterval, confidence: Double = 0.9,
                     scale: Double = 1, shoulders: Double = 0.03, noise: (Int) -> Double = { _ in 0 }) -> NormalizedPose {
        let r = Double.pi / 180
        let shin = 0.21 * scale, thigh = 0.21 * scale, trunk = 0.22 * scale
        let ankle = (x: 0.38, y: 0.9)
        let shinTilt = kneeBend * 0.4 * r, thighTilt = kneeBend * 0.6 * r, lean = trunkLean * r
        let knee = (x: ankle.x + sin(shinTilt) * shin, y: ankle.y - cos(shinTilt) * shin)
        let hip = (x: knee.x - sin(thighTilt) * thigh, y: knee.y - cos(thighTilt) * thigh)
        let shoulder = (x: hip.x + sin(lean) * trunk, y: hip.y - cos(lean) * trunk)
        var points: [BodyJoint: PosePoint] = [:]
        func put(_ joint: BodyJoint, _ p: (x: Double, y: Double), _ c: Double, _ k: Int) {
            points[joint] = PosePoint(x: (p.x + noise(k)) / aspect, y: p.y + noise(k + 1), confidence: c)
        }
        put(.leftShoulder, shoulder, confidence, 0); put(.leftHip, hip, confidence, 2)
        put(.leftKnee, knee, confidence, 4); put(.leftAnkle, ankle, confidence, 6)
        let far = confidence * 0.5   // the far side: a little off, and less sure
        put(.rightShoulder, (shoulder.x + shoulders, shoulder.y), far, 8); put(.rightHip, (hip.x + 0.01, hip.y), far, 10)
        put(.rightKnee, (knee.x + 0.02, knee.y), far, 12); put(.rightAnkle, (ankle.x + 0.02, ankle.y), far, 14)
        return NormalizedPose(timestamp: time, points: points, imageAspect: aspect)
    }

    /// A rep as a function of time: `out` seconds there, `hold` at the far end, `back` seconds, then `rest`.
    struct Tempo { var out = 2.0, hold = 0.5, back = 1.0, rest = 1.0; var total: Double { out + hold + back + rest } }

    /// 0…1 through a tempo; `steady` moves at constant speed, otherwise it eases in and out.
    static func share(_ t: Double, _ p: Tempo, steady: Bool = false) -> Double {
        func ease(_ x: Double) -> Double { steady ? x : (1 - cos(.pi * x)) / 2 }
        if t < p.out { return ease(t / p.out) }
        if t < p.out + p.hold { return 1 }
        if t < p.out + p.hold + p.back { return 1 - ease((t - p.out - p.hold) / p.back) }
        return 0
    }

    /// A repeatable stream of joint jitter, about `size` frame heights (Vision at 3 m: 0.002–0.004).
    struct Jitter {
        var state: UInt64 = 0x9E37_79B9_7F4A_7C15
        let size: Double
        init(_ size: Double) { self.size = size }
        mutating func next() -> Double {
            var sum = 0.0
            for _ in 0..<6 {
                state ^= state << 13; state ^= state >> 7; state ^= state << 17
                sum += Double(state % 10_000) / 10_000 - 0.5
            }
            return sum * size * 1.41
        }
        mutating func row() -> [Double] { (0..<16).map { _ in next() } }
    }

    /// Runs a whole set through a session: ready position, countdown, `reps` repetitions. Returns the finished session.
    static func run(_ movement: KneeBendDetector.Movement, reps: Int, tempo: Tempo = Tempo(), bend: Double = 95,
                    lean: Double = 35, jitter size: Double = 0, steady: Bool = false) -> MotionSession {
        var session = MotionSession(detector: KneeBendDetector(movement), config: .init(prescribedReps: reps))
        var jitter = Jitter(size), time = 100.0
        func feed(_ share: Double) {
            let rested = movement == .squat ? 6.0 : bend, worked = movement == .squat ? bend : 6.0
            let row = jitter.row()
            let p = pose(kneeBend: rested + (worked - rested) * share,
                         trunkLean: 5 + (movement == .squat ? lean * share : lean * sin(.pi * share)), at: time, noise: { row[$0] })
            session.process(PoseFrame(timestamp: time, pose: p))
            time += 1 / fps
        }
        for _ in 0..<Int(4.6 * fps) { feed(0) }
        for _ in 0..<reps { for i in 0..<Int(tempo.total * fps) { feed(share(Double(i) / fps, tempo, steady: steady)) } }
        for _ in 0..<Int(1.5 * fps) { feed(0) }
        return session
    }
}
