#if DEBUG
import Foundation

/// A made-up squat set for the movement review's screenshot (`-FAShowcase movement-review`): five reps, run through the real
/// session, so the page shows what the engine really measures. No camera, no person.
enum ShowcaseMotion {
    static let track: MotionTrack = {
        var session = MotionSession(detector: KneeBendDetector(.squat), config: .init(prescribedReps: 5))
        let fps = 30.0
        var frame = 0
        func feed(_ share: Double) {
            let time = Double(frame) / fps
            session.process(PoseFrame(timestamp: time, pose: pose(share, at: time)))
            frame += 1
        }
        for _ in 0..<140 { feed(0) }
        for rep in 0..<5 {
            let down = 2.2 + 0.15 * Double(rep % 3), up = 1.3 + 0.1 * Double(rep % 2), depth = 1 - 0.04 * Double(rep)
            for i in 0..<Int((down + 0.4 + up + 0.7) * fps) {
                let t = Double(i) / fps
                let share: Double = t < down ? ease(t / down) : t < down + 0.4 ? 1 : 1 - ease((t - down - 0.4) / up)
                feed(share * depth)
            }
        }
        for _ in 0..<45 { feed(0) }
        return session.track() ?? MotionTrack(exerciseId: "squat", detectorVersion: "", trackingMode: "", imageAspect: 0.75, flank: .left, poses: [], samples: [], reps: [])
    }()

    private static func ease(_ x: Double) -> Double { x >= 1 ? 1 : x <= 0 ? 0 : (1 - cos(.pi * x)) / 2 }

    private static func pose(_ share: Double, at time: TimeInterval) -> NormalizedPose {
        let r = Double.pi / 180, bend = 6 + 92 * share, lean = (4 + 36 * share) * r
        let ankle = (x: 0.36, y: 0.9)
        let knee = (x: ankle.x + sin(bend * 0.4 * r) * 0.21, y: ankle.y - cos(bend * 0.4 * r) * 0.21)
        let hip = (x: knee.x - sin(bend * 0.6 * r) * 0.21, y: knee.y - cos(bend * 0.6 * r) * 0.21)
        let shoulder = (x: hip.x + sin(lean) * 0.23, y: hip.y - cos(lean) * 0.23)
        let reach = (10 + 80 * share) * r
        let elbow = (x: shoulder.x + sin(reach) * 0.14, y: shoulder.y + cos(reach) * 0.14)
        let wrist = (x: elbow.x + sin(reach + 0.1) * 0.13, y: elbow.y + cos(reach + 0.1) * 0.13)
        let neck = (x: shoulder.x + sin(lean) * 0.03, y: shoulder.y - 0.03), nose = (x: neck.x + 0.05, y: neck.y - 0.08)
        var points: [BodyJoint: PosePoint] = [:]
        func put(_ near: BodyJoint, _ far: BodyJoint?, _ p: (x: Double, y: Double)) {
            points[near] = PosePoint(x: p.x / 0.75, y: p.y, confidence: 0.9)
            if let far { points[far] = PosePoint(x: (p.x + 0.018) / 0.75, y: p.y - 0.004, confidence: 0.5) }
        }
        put(.leftAnkle, .rightAnkle, ankle); put(.leftKnee, .rightKnee, knee); put(.leftHip, .rightHip, hip)
        put(.leftShoulder, .rightShoulder, shoulder); put(.leftElbow, .rightElbow, elbow); put(.leftWrist, .rightWrist, wrist)
        put(.neck, nil, neck); put(.nose, nil, nose)
        return NormalizedPose(timestamp: time, points: points, imageAspect: 0.75)
    }
}
#endif
